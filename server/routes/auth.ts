import { randomBytes, createHash } from 'node:crypto'
import { Router } from 'express'
import bcrypt from 'bcryptjs'
import { z } from 'zod'
import { pool, inTransaction, lookupId, withDatabaseIdentity } from '../db.js'
import { config } from '../config.js'
import { createSession, requireAuth } from '../middleware/auth.js'
import type { AuthRequest } from '../types.js'
import { HttpError } from '../types.js'
import { sendVerification } from '../mail.js'

export const authRouter = Router()
const registerSchema = z.object({
  email: z.string().email().max(254), password: z.string().min(12).max(128),
  firstName: z.string().trim().min(1).max(80), lastName: z.string().trim().min(1).max(80),
  phone: z.string().regex(/^\+[1-9][0-9]{6,14}$/).optional(), persona: z.enum(['CANDIDATE','CONSULTANT']).default('CANDIDATE'), referralCode: z.string().trim().min(6).max(64).optional(), acceptTerms: z.literal(true),
}).strict()
const loginSchema = z.object({ email: z.string().email().max(254), password: z.string().min(1).max(128) }).strict()
const digest = (value: string) => createHash('sha256').update(value).digest('hex')
// Without a mail server, and never in production, the code goes back to the page.
const developmentToken = (token: string) =>
  config.nodeEnv !== 'production' && !config.smtpHost ? { developmentVerificationToken: token } : {}
const authServiceContext = (_req: AuthRequest, _res: import('express').Response, next: import('express').NextFunction) =>
  withDatabaseIdentity({ userId: '', persona: 'SUPER_ADMIN' }, next)

authRouter.post('/register', authServiceContext, async (req, res, next) => {
  try {
    const input = registerSchema.parse(req.body)
    const email = input.email.trim().toLowerCase()
    const passwordHash = await bcrypt.hash(input.password, 12)
    const rawToken = randomBytes(32).toString('base64url')
    const account = await inTransaction(async (client) => {
      await client.query('SELECT pg_advisory_xact_lock(hashtext($1))', [email])
      const exists = await client.query('SELECT 1 FROM administration.user_account WHERE email = $1 AND deleted_at IS NULL', [email])
      if (exists.rowCount) throw new HttpError(409, 'An account with this email already exists', 'EMAIL_IN_USE')
      const [persona, pending, availability, visibility, source, terms, processing, webChannel, registeredAction] = await Promise.all([
        lookupId(client, 'USER_PERSONA', input.persona), lookupId(client, 'ACCOUNT_STATUS', 'PENDING_VERIFICATION'),
        lookupId(client, 'AVAILABILITY_STATUS', 'IMMEDIATELY'), lookupId(client, 'PROFILE_VISIBILITY', 'PUBLIC'),
        lookupId(client, 'REGISTRATION_SOURCE', 'WEB'), lookupId(client, 'CONSENT_TYPE', 'TERMS'),
        lookupId(client, 'CONSENT_TYPE', 'DATA_PROCESSING'), lookupId(client, 'CONSENT_CHANNEL', 'WEB'),
        lookupId(client, 'AUDIT_ACTION', 'ACCOUNT_REGISTERED'),
      ])
      const inserted = await client.query<{ id: string }>(
        `INSERT INTO administration.user_account
          (email, phone_e164, primary_role_lookup_value_id, account_status_lookup_value_id, is_email_verified)
         VALUES ($1, $2, $3, $4, FALSE) RETURNING id`, [email, input.phone ?? null, persona, pending],
      )
      const userId = inserted.rows[0].id
      await client.query(
        `SELECT set_config('talentra.app_user_id',$1,true),set_config('talentra.app_persona',$2,true),set_config('talentra.app_organisation_id','0',true)`,
        [userId, input.persona],
      )
      await client.query('SELECT talentra_api.fn_create_login($1)', [passwordHash])
      const candidate = await client.query<{ id: string }>(
        `INSERT INTO profile.candidate
          (user_account_id, first_name, last_name, availability_status_lookup_value_id,
           profile_visibility_lookup_value_id, registration_source_lookup_value_id)
         VALUES ($1,$2,$3,$4,$5,$6) RETURNING id`,
        [userId, input.firstName, input.lastName, availability, visibility, source],
      )
      if (input.phone) {
        const phoneType = await lookupId(client, 'CONTACT_TYPE', 'PHONE')
        await client.query(
          `INSERT INTO profile.candidate_contact (candidate_id, contact_type_lookup_value_id, contact_value, is_primary)
           VALUES ($1,$2,$3,TRUE)`, [candidate.rows[0].id, phoneType, input.phone],
        )
      }
      await client.query(
        `INSERT INTO administration.consent_record
          (user_account_id, consent_type_lookup_value_id, policy_version, is_granted, source_channel_lookup_value_id)
         VALUES ($1,$2,'2026-01',TRUE,$4),($1,$3,'2026-01',TRUE,$4)`, [userId, terms, processing, webChannel],
      )
      await client.query(`INSERT INTO notifications.user_privacy_setting(user_account_id,show_profile_to_recruiters,show_salary_expectation,allow_consultant_outreach,allow_gig_invitations,searchable_by_name,created_by)
        VALUES ($1,TRUE,FALSE,TRUE,TRUE,TRUE,$1)`,[userId])
      if (input.referralCode) {
        const referral=await client.query<{redeemed:boolean}>('SELECT talentra_api.fn_redeem_referral($1) AS redeemed',[input.referralCode])
        if(!referral.rows[0].redeemed)throw new HttpError(400,'Referral code is invalid, already used, or belongs to a different email','INVALID_REFERRAL_CODE')
      }
      await client.query(
        `INSERT INTO talentra_api.email_verification_token (user_account_id, token_hash, expires_at)
         VALUES ($1,$2,NOW() + INTERVAL '30 minutes')`, [userId, digest(rawToken)],
      )
      await client.query(
        `INSERT INTO administration.audit_log (actor_user_account_id,action_lookup_value_id,target_schema_name,target_table_name,target_record_id,after_snapshot)
         VALUES ($1,$2,'administration','user_account',$1,jsonb_build_object('email', $3::text, 'status', 'PENDING_VERIFICATION'))`,
        [userId, registeredAction, email],
      )
      return { userId, candidateId: candidate.rows[0].id, persona: input.persona }
    })
    await sendVerification(email, rawToken)
    res.status(201).json({
      message: 'Account created. Verify your email to sign in.',
      ...developmentToken(rawToken),
      accountId: account.userId,
    })
  } catch (error) { next(error) }
})

authRouter.post('/verify-email', authServiceContext, async (req, res, next) => {
  try {
    const token = z.string().min(32).max(128).parse(req.body?.token)
    const user = await inTransaction(async (client) => {
      const found = await client.query<{ id: string; candidate_id: string; persona: string }>(
        'SELECT id::text,candidate_id::text,persona FROM talentra_api.fn_verify_email($1)', [digest(token)],
      )
      if (!found.rows[0]) throw new HttpError(400, 'This verification link is invalid or expired', 'INVALID_VERIFICATION_TOKEN')
      const accountId = found.rows[0].id
      await client.query(
        `SELECT set_config('talentra.app_user_id',$1,true),set_config('talentra.app_persona',$2,true),set_config('talentra.app_organisation_id','0',true)`,
        [accountId, found.rows[0].persona],
      )
      const verifiedAction = await lookupId(client, 'AUDIT_ACTION', 'EMAIL_VERIFIED')
      await client.query(
        `INSERT INTO administration.audit_log (actor_user_account_id,action_lookup_value_id,target_schema_name,target_table_name,target_record_id,after_snapshot)
         VALUES ($1,$2,'administration','user_account',$1,jsonb_build_object('email_verified', true))`, [accountId, verifiedAction],
      )
      return { id: accountId, candidateId: found.rows[0].candidate_id, persona: found.rows[0].persona }
    })
    const session=await createSession(user,req as AuthRequest)
    res.json({ ...session, tokenType: 'Bearer', expiresIn: 7200, user })
  } catch (error) { next(error) }
})

// Checks an email and password. A wrong pair is recorded and refused the same way for every caller.
async function checkPassword(req: import('express').Request, email: string, password: string) {
  const result = await pool.query<{ id: string; candidate_id: string | null; candidate_deletion_requested_at:Date|null; persona: string; account_status: string; is_email_verified: boolean; password_hash: string; credential_id:string; failed_attempt_count:number; locked_until:Date|null }>(
    'SELECT * FROM talentra_api.fn_login_lookup($1)', [email],
  )
  const row = result.rows[0]
  const passwordMatches=row?await bcrypt.compare(password,row.password_hash):false
  if (!row || !passwordMatches) {
    if(row&&!passwordMatches)await pool.query('SELECT talentra_api.fn_record_password_check($1,FALSE)',[row.credential_id])
    const failure=await pool.query(`SELECT lv.id FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id=lv.lookup_type_id WHERE lt.code='LOGIN_RESULT' AND lv.code='FAILURE' LIMIT 1`)
    if(failure.rows[0])await pool.query(`INSERT INTO licences.login_history(user_account_id,attempted_email,attempt_result_lookup_value_id,user_agent) VALUES ($1,$2,$3,$4)`,[row?.id??null,email.toLowerCase(),failure.rows[0].id,(req.header('user-agent')??'').slice(0,500)])
    throw new HttpError(401, 'Email or password is incorrect', 'INVALID_CREDENTIALS')
  }
  return row
}

authRouter.post('/login', authServiceContext, async (req, res, next) => {
  try {
    const input = loginSchema.parse(req.body)
    const row = await checkPassword(req, input.email, input.password)
    if (row.account_status !== 'ACTIVE' || !row.is_email_verified) throw new HttpError(403, 'Verify your email before signing in', 'EMAIL_NOT_VERIFIED')
    if (row.candidate_deletion_requested_at) throw new HttpError(403, 'This account is scheduled for deletion and cannot sign in', 'ACCOUNT_DELETION_PENDING')
    if(row.locked_until&&row.locked_until>new Date())throw new HttpError(429,'Too many failed sign-in attempts. Try again later.','ACCOUNT_TEMPORARILY_LOCKED')
    await pool.query('SELECT talentra_api.fn_record_password_check($1,TRUE)',[row.credential_id])
    if(!row.candidate_id&&!['EMPLOYER','RECRUITER','PLACEMENT_OFFICER','GIG_WORKER','ADMIN'].includes(row.persona))throw new HttpError(403,'This account does not have an application profile','PROFILE_UNAVAILABLE')
    const user = { id: row.id, ...(row.candidate_id?{candidateId:row.candidate_id}:{}), persona: row.persona }
    const session=await createSession(user,req as AuthRequest)
    res.json({ ...session, tokenType: 'Bearer', expiresIn: 7200, user })
  } catch (error) { next(error) }
})

// A new code for an account that is not verified yet. The password is required, so
// nobody can request codes for, or learn about, someone else's account.
authRouter.post('/resend-verification', authServiceContext, async (req, res, next) => {
  try {
    const input = loginSchema.parse(req.body)
    const row = await checkPassword(req, input.email, input.password)
    if (row.locked_until && row.locked_until > new Date()) throw new HttpError(429, 'Too many failed sign-in attempts. Try again later.', 'ACCOUNT_TEMPORARILY_LOCKED')
    if (row.is_email_verified) throw new HttpError(409, 'This email is already verified. You can sign in.', 'EMAIL_ALREADY_VERIFIED')
    if (row.account_status !== 'PENDING_VERIFICATION') throw new HttpError(403, 'This account cannot be verified', 'ACCOUNT_UNAVAILABLE')
    const rawToken = randomBytes(32).toString('base64url')
    await pool.query(
      `INSERT INTO talentra_api.email_verification_token (user_account_id, token_hash, expires_at)
       VALUES ($1,$2,NOW() + INTERVAL '30 minutes')`, [row.id, digest(rawToken)],
    )
    await sendVerification(input.email.toLowerCase(), rawToken)
    res.json({ message: 'A new code has been sent.', ...developmentToken(rawToken) })
  } catch (error) { next(error) }
})

authRouter.get('/me',requireAuth,async(req:AuthRequest,res,next)=>{
  try{
    const result=await pool.query(`SELECT ua.id::text,ua.email,ua.is_email_verified,persona.code AS persona,
        c.first_name,c.last_name,c.headline,
        EXISTS(SELECT 1 FROM administration.user_role ur JOIN administration.role r ON r.id=ur.role_id AND r.code='PLATFORM_ADMIN' AND r.is_active AND r.deleted_at IS NULL WHERE ur.user_account_id=ua.id AND ur.is_active AND (ur.expires_at IS NULL OR ur.expires_at>NOW())) AS platform_admin,
        COALESCE((SELECT json_agg(json_build_object('id',o.id::text,'name',o.display_name,'verificationStatus',verification.code,'isPrimaryAdmin',m.is_primary_admin)
          ORDER BY m.is_primary_admin DESC,o.display_name)
          FROM organisation.organisation_member m JOIN organisation.organisation o ON o.id=m.organisation_id AND o.deleted_at IS NULL
          JOIN master_data.lookup_value verification ON verification.id=o.verification_status_lookup_value_id
          WHERE m.user_account_id=ua.id AND m.is_active AND m.unassigned_at IS NULL),'[]'::json) AS organisations
      FROM administration.user_account ua
      JOIN master_data.lookup_value persona ON persona.id=ua.primary_role_lookup_value_id
      LEFT JOIN profile.candidate c ON c.user_account_id=ua.id AND c.deleted_at IS NULL
      WHERE ua.id=$1 AND ua.deleted_at IS NULL`,[req.auth!.id])
    if(!result.rows[0])throw new HttpError(404,'Account not found','ACCOUNT_NOT_FOUND')
    res.json({data:result.rows[0]})
  }catch(error){next(error)}
})

authRouter.post('/logout',requireAuth,async(req:AuthRequest,res,next)=>{
  try{
    const revoked=await inTransaction(async client=>{
      const reason=await lookupId(client,'SESSION_REVOCATION_REASON','USER_LOGOUT')
      const hash=digest(req.auth!.sessionKey!)
      const result=await client.query<{id:string}>('UPDATE licences.user_session SET is_active=FALSE,revoked_at=NOW(),revoked_by_user_account_id=$2,revocation_reason_lookup_value_id=$3 WHERE id=talentra_api.fn_session_id($1) AND user_account_id=$2 AND is_active RETURNING id::text',[hash,req.auth!.id,reason])
      if(result.rows[0])await client.query('INSERT INTO licences.session_revocation_event(user_session_id,revoked_by_user_account_id,revocation_reason_lookup_value_id,created_by) VALUES ($1,$2,$3,$2)',[result.rows[0].id,req.auth!.id,reason])
      return Boolean(result.rows[0])
    })
    res.json({data:{loggedOut:revoked}})
  }catch(error){next(error)}
})

authRouter.get('/sessions',requireAuth,async(req:AuthRequest,res,next)=>{
  try{
    const result=await pool.query(`SELECT id::text,issued_at,expires_at,last_activity_at,user_agent,(id=talentra_api.fn_session_id($2)) AS current
      FROM licences.user_session WHERE user_account_id=$1 AND is_active AND revoked_at IS NULL AND expires_at>NOW() ORDER BY issued_at DESC`,[req.auth!.id,digest(req.auth!.sessionKey!)])
    res.json({data:result.rows})
  }catch(error){next(error)}
})

authRouter.delete('/sessions/:sessionId',requireAuth,async(req:AuthRequest,res,next)=>{
  try{
    const sessionId=z.string().regex(/^\d+$/).parse(req.params.sessionId)
    const result=await inTransaction(async client=>{
      const reason=await lookupId(client,'SESSION_REVOCATION_REASON','USER_REVOKED')
      const changed=await client.query<{id:string}>('UPDATE licences.user_session SET is_active=FALSE,revoked_at=NOW(),revoked_by_user_account_id=$3,revocation_reason_lookup_value_id=$4 WHERE id=$1 AND user_account_id=$2 AND is_active RETURNING id::text',[sessionId,req.auth!.id,req.auth!.id,reason])
      if(changed.rows[0])await client.query('INSERT INTO licences.session_revocation_event(user_session_id,revoked_by_user_account_id,revocation_reason_lookup_value_id,created_by) VALUES ($1,$2,$3,$2)',[sessionId,req.auth!.id,reason])
      return changed.rows[0]
    })
    if(!result)throw new HttpError(404,'Active session not found','SESSION_NOT_FOUND')
    res.status(204).end()
  }catch(error){next(error)}
})
