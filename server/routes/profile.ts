import { Router } from 'express'
import { z } from 'zod'
import { pool, inTransaction, lookupId } from '../db.js'
import { requireAuth, requireCandidate } from '../middleware/auth.js'
import type { AuthRequest } from '../types.js'
import { HttpError } from '../types.js'

export const profileRouter = Router()
profileRouter.use(requireAuth,requireCandidate)

profileRouter.get('/me', async (req: AuthRequest, res, next) => {
  try {
    const result = await pool.query(
      `SELECT ua.id::text AS user_id, ua.email, ua.phone_e164, ua.is_email_verified,
              persona.code AS persona,
              c.id::text AS candidate_id, c.first_name, c.last_name, c.headline, c.bio,
              c.total_experience_months, c.expected_salary_amount, c.expected_salary_currency,
              c.is_open_to_work, c.profile_completion_score, c.created_at,
              city.name AS city, vis.code AS visibility, avail.code AS availability,
              COALESCE((SELECT json_agg(json_build_object('id',s.id::text,'name',s.name,'years',cs.years_of_experience)
                        ORDER BY cs.is_primary DESC, s.name)
                        FROM profile.candidate_skill cs JOIN master_data.skill s ON s.id=cs.skill_id
                        WHERE cs.candidate_id=c.id), '[]'::json) AS skills,
              COALESCE((SELECT json_agg(json_build_object('id',r.id::text,'title',r.title,'version',r.version_number,'isDefault',r.is_default)
                        ORDER BY r.is_default DESC,r.created_at DESC)
                        FROM profile.candidate_resume r WHERE r.candidate_id=c.id AND r.deleted_at IS NULL AND r.is_active), '[]'::json) AS resumes
       FROM administration.user_account ua
       JOIN profile.candidate c ON c.user_account_id=ua.id AND c.deleted_at IS NULL
       JOIN master_data.lookup_value persona ON persona.id=ua.primary_role_lookup_value_id
       LEFT JOIN master_data.city city ON city.id=c.current_city_id
       JOIN master_data.lookup_value vis ON vis.id=c.profile_visibility_lookup_value_id
       JOIN master_data.lookup_value avail ON avail.id=c.availability_status_lookup_value_id
       WHERE ua.id=$1 AND ua.deleted_at IS NULL`, [req.auth!.id],
    )
    if (!result.rows[0]) throw new HttpError(404, 'Candidate profile not found', 'PROFILE_NOT_FOUND')
    res.json({ data: result.rows[0] })
  } catch (error) { next(error) }
})

profileRouter.patch('/me', async (req: AuthRequest, res, next) => {
  try {
    const input = z.object({
      firstName: z.string().trim().min(1).max(80).optional(),
      lastName: z.string().trim().min(1).max(80).optional(),
      headline: z.string().trim().max(220).nullable().optional(),
      bio: z.string().trim().max(5000).nullable().optional(),
      totalExperienceMonths: z.number().int().min(0).max(720).optional(),
      expectedSalaryAmount: z.number().finite().min(0).nullable().optional(),
      expectedSalaryCurrency: z.string().regex(/^[A-Z]{3}$/).nullable().optional(),
      isOpenToWork: z.boolean().optional(),
    }).strict().refine((value) => Object.keys(value).length > 0, 'Provide at least one field').parse(req.body)
    if ((input.expectedSalaryAmount !== undefined) !== (input.expectedSalaryCurrency !== undefined)) {
      throw new HttpError(400, 'Expected salary amount and currency must be supplied or cleared together', 'SALARY_PAIR_REQUIRED')
    }
    await inTransaction(async (client) => {
      const result = await client.query(
        `UPDATE profile.candidate c SET
         first_name=COALESCE($2,c.first_name), last_name=COALESCE($3,c.last_name),
         headline=CASE WHEN $4 THEN $5 ELSE c.headline END,
         bio=CASE WHEN $6 THEN $7 ELSE c.bio END,
         total_experience_months=COALESCE($8,c.total_experience_months),
         expected_salary_amount=CASE WHEN $9 THEN $10 ELSE c.expected_salary_amount END,
         expected_salary_currency=CASE WHEN $11 THEN $12 ELSE c.expected_salary_currency END,
         is_open_to_work=COALESCE($13,c.is_open_to_work), updated_by=$1
       WHERE c.user_account_id=$1 AND c.deleted_at IS NULL RETURNING c.id::text`,
        [req.auth!.id, input.firstName ?? null, input.lastName ?? null,
       input.headline !== undefined, input.headline ?? null, input.bio !== undefined, input.bio ?? null,
       input.totalExperienceMonths ?? null, input.expectedSalaryAmount !== undefined, input.expectedSalaryAmount ?? null,
         input.expectedSalaryCurrency !== undefined, input.expectedSalaryCurrency ?? null, input.isOpenToWork ?? null],
      )
      if (!result.rowCount) throw new HttpError(404, 'Candidate profile not found', 'PROFILE_NOT_FOUND')
      const action = await lookupId(client, 'AUDIT_ACTION', 'PROFILE_UPDATED')
      await client.query(
        `INSERT INTO administration.audit_log (actor_user_account_id,action_lookup_value_id,target_schema_name,target_table_name,target_record_id,after_snapshot)
         VALUES ($1,$2,'profile','candidate',$3,$4::jsonb)`,
        [req.auth!.id, action, result.rows[0].id, JSON.stringify(input)],
      )
      return result.rows[0].id
    })
    res.json({ data: { candidateId: req.auth!.candidateId } })
  } catch (error) { next(error) }
})

profileRouter.get('/me/consents',async(req:AuthRequest,res,next)=>{
  try{
    const result=await pool.query(`SELECT c.id::text,t.code AS type,c.policy_version,c.is_granted,c.granted_at,c.withdrawn_at
      FROM administration.consent_record c JOIN master_data.lookup_value t ON t.id=c.consent_type_lookup_value_id
      WHERE c.user_account_id=$1 ORDER BY c.granted_at DESC`,[req.auth!.id])
    res.json({data:result.rows})
  }catch(error){next(error)}
})

profileRouter.put('/me/consents/:type',async(req:AuthRequest,res,next)=>{
  try{
    const type=z.enum(['TERMS','DATA_PROCESSING','MARKETING']).parse(z.string().parse(req.params.type).toUpperCase())
    const input=z.object({granted:z.boolean(),policyVersion:z.string().trim().min(1).max(32)}).strict().parse(req.body)
    await inTransaction(async(client)=>{
      const consent=await lookupId(client,'CONSENT_TYPE',type),channel=await lookupId(client,'CONSENT_CHANNEL','WEB')
      if(input.granted){
        await client.query(`INSERT INTO administration.consent_record(user_account_id,consent_type_lookup_value_id,policy_version,is_granted,source_channel_lookup_value_id) VALUES ($1,$2,$3,TRUE,$4)`,[req.auth!.id,consent,input.policyVersion,channel])
      }else{
        if(type==='TERMS')throw new HttpError(400,'Terms consent cannot be withdrawn while the account is active','TERMS_REQUIRED')
        const changed=await client.query(`UPDATE administration.consent_record SET is_granted=FALSE,withdrawn_at=NOW(),updated_at=NOW() WHERE id=(SELECT id FROM administration.consent_record WHERE user_account_id=$1 AND consent_type_lookup_value_id=$2 AND is_granted AND withdrawn_at IS NULL ORDER BY granted_at DESC LIMIT 1 FOR UPDATE)`,[req.auth!.id,consent])
        if(!changed.rowCount)throw new HttpError(409,'There is no active consent to withdraw','CONSENT_NOT_ACTIVE')
      }
    })
    res.json({message:input.granted?'Consent recorded':'Consent withdrawn'})
  }catch(error){next(error)}
})

profileRouter.post('/me/blocks',async(req:AuthRequest,res,next)=>{
  try{
    const input=z.object({userId:z.string().regex(/^\d+$/).optional(),organisationId:z.string().regex(/^\d+$/).optional(),reason:z.string().max(500).optional(),expiresAt:z.iso.datetime().optional()}).strict().refine(x=>Boolean(x.userId)!==Boolean(x.organisationId),'Choose exactly one block target').parse(req.body)
    if(input.userId===req.auth!.id)throw new HttpError(400,'You cannot block your own account','SELF_BLOCK_NOT_ALLOWED')
    if(input.expiresAt&&new Date(input.expiresAt)<=new Date())throw new HttpError(400,'Block expiry must be in the future','INVALID_BLOCK_EXPIRY')
    const scope=await lookupId(pool as never,'BLOCK_SCOPE',input.userId?'USER':'ORGANISATION')
    const result=await pool.query<{id:string}>(`INSERT INTO administration.user_block(blocker_user_account_id,blocked_user_account_id,blocked_organisation_id,block_scope_lookup_value_id,reason,expires_at,created_by)
      VALUES ($1,$2,$3,$4,$5,$6,$1) ON CONFLICT DO NOTHING RETURNING id::text`,[req.auth!.id,input.userId??null,input.organisationId??null,scope,input.reason??null,input.expiresAt??null])
    if(!result.rows[0])throw new HttpError(409,'This target is already blocked','ALREADY_BLOCKED')
    res.status(201).json({data:{id:result.rows[0].id}})
  }catch(error){next(error)}
})

profileRouter.get('/me/export',async(req:AuthRequest,res,next)=>{
  try{
    const profile=await pool.query(`SELECT c.id::text,c.first_name,c.middle_name,c.last_name,c.headline,c.bio,c.total_experience_months,c.expected_salary_amount,c.expected_salary_currency,c.is_open_to_work,c.profile_completion_score,ua.email,ua.phone_e164
      FROM profile.candidate c JOIN administration.user_account ua ON ua.id=c.user_account_id WHERE c.user_account_id=$1 AND c.deleted_at IS NULL`,[req.auth!.id])
    if(!profile.rows[0])throw new HttpError(404,'Candidate profile not found','PROFILE_NOT_FOUND')
    const [skills,education,experience,resumes,applications,consents]=await Promise.all([
      pool.query(`SELECT s.name,cs.years_of_experience FROM profile.candidate_skill cs JOIN master_data.skill s ON s.id=cs.skill_id WHERE cs.candidate_id=$1`,[req.auth!.candidateId]),
      pool.query(`SELECT institution_name,field_of_study,start_date,end_date,grade_value FROM profile.candidate_education WHERE candidate_id=$1 AND deleted_at IS NULL`,[req.auth!.candidateId]),
      pool.query(`SELECT company_name,job_title,start_date,end_date,is_current,description FROM profile.candidate_experience WHERE candidate_id=$1 AND deleted_at IS NULL`,[req.auth!.candidateId]),
      pool.query(`SELECT title,version_number,file_mime_type,file_size_bytes,is_default,created_at FROM profile.candidate_resume WHERE candidate_id=$1 AND deleted_at IS NULL`,[req.auth!.candidateId]),
      pool.query(`SELECT jp.title,app.applied_at,status.code AS status FROM jobs_applications.application app JOIN jobs_applications.job_posting jp ON jp.id=app.job_posting_id JOIN master_data.lookup_value status ON status.id=app.current_status_lookup_value_id WHERE app.candidate_id=$1 AND app.deleted_at IS NULL`,[req.auth!.candidateId]),
      pool.query(`SELECT t.code AS type,c.policy_version,c.is_granted,c.granted_at,c.withdrawn_at FROM administration.consent_record c JOIN master_data.lookup_value t ON t.id=c.consent_type_lookup_value_id WHERE c.user_account_id=$1`,[req.auth!.id]),
    ])
    res.json({data:{profile:profile.rows[0],skills:skills.rows,education:education.rows,experience:experience.rows,resumes:resumes.rows,applications:applications.rows,consents:consents.rows},excluded:['password hashes','verification tokens','stored resume contents']})
  }catch(error){next(error)}
})

profileRouter.delete('/me',async(req:AuthRequest,res,next)=>{
  try{
    const scheduledPurgeAt=await inTransaction(async(client)=>{
      const memberships=await client.query(`SELECT 1 FROM organisation.organisation_member WHERE user_account_id=$1 AND is_active AND unassigned_at IS NULL LIMIT 1`,[req.auth!.id])
      if(memberships.rowCount)throw new HttpError(409,'Leave active organisations before requesting account deletion','ACTIVE_ORGANISATION_MEMBERSHIP')
      const result=await client.query<{scheduled_purge_at:Date}>(`UPDATE profile.candidate SET deletion_requested_at=COALESCE(deletion_requested_at,NOW()),scheduled_purge_at=COALESCE(scheduled_purge_at,NOW()+INTERVAL '30 days'),updated_by=$1 WHERE user_account_id=$1 AND deleted_at IS NULL RETURNING scheduled_purge_at`,[req.auth!.id])
      if(!result.rows[0])throw new HttpError(404,'Candidate profile not found','PROFILE_NOT_FOUND')
      const reason=await lookupId(client,'SESSION_REVOCATION_REASON','ACCOUNT_DELETION')
      const revoked=await client.query<{id:string}>(`UPDATE licences.user_session SET is_active=FALSE,revoked_at=NOW(),revoked_by_user_account_id=$2,revocation_reason_lookup_value_id=$3,updated_by=$2
        WHERE user_account_id=$1 AND is_active AND revoked_at IS NULL RETURNING id::text`,[req.auth!.id,req.auth!.id,reason])
      if(revoked.rows.length)await client.query(`INSERT INTO licences.session_revocation_event(user_session_id,revoked_by_user_account_id,revocation_reason_lookup_value_id,notes,created_by)
        SELECT revoked.id,$2,$3,'Account deletion requested',$2 FROM UNNEST($1::bigint[]) AS revoked(id)`,[revoked.rows.map(row=>row.id),req.auth!.id,reason])
      const action=await lookupId(client,'AUDIT_ACTION','ACCOUNT_DELETION_REQUESTED')
      await client.query(`INSERT INTO administration.audit_log(actor_user_account_id,action_lookup_value_id,target_schema_name,target_table_name,target_record_id,after_snapshot)
        SELECT $1,$2,'profile','candidate',c.id,jsonb_build_object('scheduled_purge_at',$3::timestamptz,'revoked_sessions',$4::integer)
        FROM profile.candidate c WHERE c.user_account_id=$1 AND c.deleted_at IS NULL`,[req.auth!.id,action,result.rows[0].scheduled_purge_at,revoked.rows.length])
      return result.rows[0].scheduled_purge_at
    })
    res.status(202).json({message:'Deletion requested. Sign-in is disabled immediately and active sessions were revoked.',scheduledPurgeAt})
  }catch(error){next(error)}
})

profileRouter.get('/me/views',async(req:AuthRequest,res,next)=>{
  try{
    const result=await pool.query(`SELECT v.id::text,v.viewed_at,v.viewer_user_account_id::text,ua.email AS viewer_email,o.display_name AS organisation,source.code AS source
      FROM profile.profile_view_history v JOIN profile.candidate c ON c.id=v.candidate_id AND c.user_account_id=$1
      JOIN talentra_api.fn_viewer_emails() ua ON ua.id=v.viewer_user_account_id LEFT JOIN organisation.organisation o ON o.id=v.viewer_organisation_id
      JOIN master_data.lookup_value source ON source.id=v.view_source_lookup_value_id ORDER BY v.viewed_at DESC LIMIT 200`,[req.auth!.id])
    res.json({data:result.rows})
  }catch(error){next(error)}
})
