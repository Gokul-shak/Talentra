import type { NextFunction, Response } from 'express'
import jwt from 'jsonwebtoken'
import { createHash, randomBytes } from 'node:crypto'
import { config } from '../config.js'
import { inTransaction, lookupId, pool, withDatabaseIdentity } from '../db.js'
import type { AuthRequest, AuthUser } from '../types.js'
import { HttpError } from '../types.js'

type Claims = AuthUser & { sid:string; iat: number; exp: number }

export function signAccessToken(user: AuthUser, sessionKey:string): string {
  return jwt.sign({...user,sessionKey:undefined,sid:sessionKey}, config.jwtSecret, { expiresIn: '2h', issuer: 'talentra-api', audience: 'talentra-web' })
}

export async function createSession(user:AuthUser,req:AuthRequest){
  const sessionKey=randomBytes(32).toString('base64url')
  const tokenHash=createHash('sha256').update(sessionKey).digest('hex')
  const userAgent=(req.header('user-agent')??'').slice(0,500)
  return inTransaction(async client=>{
    const session=await client.query<{id:string}>(`INSERT INTO licences.user_session(user_account_id,session_token_hash,expires_at,user_agent,created_by)
      VALUES ($1,$2,NOW()+INTERVAL '2 hours',$3,$1) RETURNING id::text`,[user.id,tokenHash,userAgent])
    const success=await lookupId(client,'LOGIN_RESULT','SUCCESS')
    await client.query(`INSERT INTO licences.login_history(user_account_id,attempted_email,user_session_id,attempt_result_lookup_value_id,user_agent,created_by)
      SELECT $1,ua.email,$2,$3,$4,$1 FROM administration.user_account ua WHERE ua.id=$1`,[user.id,session.rows[0].id,success,userAgent])
    await client.query('UPDATE administration.user_account SET last_login_at=NOW(),updated_by=$1 WHERE id=$1',[user.id])
    const action=await lookupId(client,'AUDIT_ACTION','LOGIN_SUCCEEDED')
    await client.query(`INSERT INTO administration.audit_log(actor_user_account_id,action_lookup_value_id,target_schema_name,target_table_name,target_record_id)
      VALUES ($1,$2,'administration','user_account',$1)`,[user.id,action])
    return {accessToken:signAccessToken(user,sessionKey),sessionId:session.rows[0].id}
  })
}

export async function requireAuth(req: AuthRequest, _res: Response, next: NextFunction) {
  const header = req.header('authorization')
  if (!header?.startsWith('Bearer ')) return next(new HttpError(401, 'Sign in to continue', 'AUTH_REQUIRED'))
  try {
    const claims = jwt.verify(header.slice(7), config.jwtSecret, { issuer: 'talentra-api', audience: 'talentra-web' }) as Claims
    const sessionHash=createHash('sha256').update(claims.sid).digest('hex')
    const routeOrganisationId = typeof req.params.orgId === 'string' ? req.params.orgId : undefined
    const organisationId = routeOrganisationId && /^\d+$/.test(routeOrganisationId)
      ? routeOrganisationId
      : req.originalUrl.match(/\/organisations\/(\d+)(?:\/|\?|$)/)?.[1]
    return withDatabaseIdentity({ userId: claims.id, persona: claims.persona, organisationId }, async () => {
      try {
        const session=await pool.query<{active:boolean}>(`SELECT EXISTS(SELECT 1 FROM licences.user_session WHERE session_token_hash=$1 AND is_active AND revoked_at IS NULL AND expires_at>NOW()) AS active`,[sessionHash])
        if(!session.rows[0]?.active)return next(new HttpError(401,'This session has been revoked or expired','SESSION_REVOKED'))
        const account = await pool.query<{ active: boolean }>(
          `SELECT EXISTS(SELECT 1 FROM administration.user_account ua
        JOIN master_data.lookup_value status ON status.id=ua.account_status_lookup_value_id
        JOIN master_data.lookup_type st ON st.id=status.lookup_type_id AND st.code='ACCOUNT_STATUS'
        JOIN master_data.lookup_value persona ON persona.id=ua.primary_role_lookup_value_id
        WHERE ua.id=$1 AND ua.is_email_verified AND ua.deleted_at IS NULL
          AND status.code='ACTIVE'
          AND (($2::bigint IS NOT NULL AND EXISTS(SELECT 1 FROM profile.candidate c WHERE c.user_account_id=ua.id AND c.id=$2 AND c.deleted_at IS NULL AND c.deletion_requested_at IS NULL))
            OR ($2::bigint IS NULL AND persona.code IN ('EMPLOYER','RECRUITER','PLACEMENT_OFFICER','GIG_WORKER','ADMIN')))) AS active`,
          [claims.id, claims.candidateId],
        )
        if (!account.rows[0]?.active) return next(new HttpError(401, 'This account is no longer active', 'ACCOUNT_INACTIVE'))
        req.auth = { id: claims.id, ...(claims.candidateId ? {candidateId:claims.candidateId} : {}), persona: claims.persona, sessionKey:claims.sid }
        next()
      } catch (error) {
        next(error)
      }
    })
  } catch {
    next(new HttpError(401, 'Your session has expired. Sign in again.', 'SESSION_EXPIRED'))
  }
}

export function requireCandidate(req: AuthRequest, _res: Response, next: NextFunction) {
  if (!req.auth?.candidateId) return next(new HttpError(403, 'Candidate profile required', 'CANDIDATE_PROFILE_REQUIRED'))
  next()
}
