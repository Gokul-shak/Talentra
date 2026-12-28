import {Router} from 'express'
import {z} from 'zod'
import {inTransaction,lookupId,pool} from '../db.js'
import {requireAuth} from '../middleware/auth.js'
import {requireMember} from './organisations.js'
import type {AuthRequest} from '../types.js'
import {HttpError} from '../types.js'

export const sourcingRouter=Router()
sourcingRouter.use(requireAuth)
const id=z.string().regex(/^\d+$/)

sourcingRouter.put('/consultant/availability',async(req:AuthRequest,res,next)=>{
 try{
  const input=z.object({open:z.boolean(),maxActiveMandates:z.number().int().min(1).max(100).nullable().optional(),notes:z.string().max(2000).optional()}).strict().parse(req.body)
  const verified=await pool.query(`SELECT 1 FROM talentra_api.account_capability_request WHERE user_account_id=$1 AND capability_code='CONSULTANT' AND status='APPROVED' LIMIT 1`,[req.auth!.id])
  if(!verified.rowCount)throw new HttpError(403,'Consultant capability must be approved before accepting sourcing mandates. Request verification from your account profile.','CONSULTANT_VERIFICATION_REQUIRED')
  const result=await pool.query<{id:string}>(`INSERT INTO sourcing.consultant_openness(consultant_user_account_id,is_open_to_requests,max_active_mandates,notes,created_by)
    VALUES ($1,$2,$3,$4,$1) ON CONFLICT (consultant_user_account_id) DO UPDATE SET is_open_to_requests=EXCLUDED.is_open_to_requests,max_active_mandates=EXCLUDED.max_active_mandates,notes=EXCLUDED.notes,updated_status_at=NOW(),updated_by=EXCLUDED.consultant_user_account_id RETURNING id::text`,[req.auth!.id,input.open,input.maxActiveMandates??null,input.notes??null])
  res.json({data:{id:result.rows[0].id,open:input.open,maxActiveMandates:input.maxActiveMandates??null}})
 }catch(error){next(error)}
})

sourcingRouter.get('/organisations/:orgId/candidates',async(req:AuthRequest,res,next)=>{
 try{
  const orgId=id.parse(req.params.orgId);await requireMember(req.auth!.id,orgId)
  const input=z.object({skill:z.string().trim().max(120).optional(),cityId:id.optional(),minExperience:z.coerce.number().int().min(0).max(720).optional(),limit:z.coerce.number().int().min(1).max(50).default(20)}).parse(req.query)
  const result=await pool.query(`SELECT c.id::text,c.first_name,c.last_name,c.headline,c.total_experience_months,city.name AS city,
    COALESCE((SELECT json_agg(s.name ORDER BY s.name) FROM profile.candidate_skill cs JOIN master_data.skill s ON s.id=cs.skill_id WHERE cs.candidate_id=c.id),'[]') AS skills
    FROM profile.candidate c JOIN notifications.user_privacy_setting privacy ON privacy.user_account_id=c.user_account_id
    JOIN master_data.lookup_value visibility ON visibility.id=c.profile_visibility_lookup_value_id LEFT JOIN master_data.city city ON city.id=c.current_city_id
    WHERE c.deleted_at IS NULL AND c.is_open_to_work AND privacy.show_profile_to_recruiters AND privacy.searchable_by_name AND visibility.code IN ('PUBLIC','RECRUITERS_ONLY')
      AND ($1::bigint IS NULL OR c.current_city_id=$1) AND ($2::int IS NULL OR c.total_experience_months>=$2)
      AND ($3::text IS NULL OR EXISTS(SELECT 1 FROM profile.candidate_skill cs JOIN master_data.skill s ON s.id=cs.skill_id WHERE cs.candidate_id=c.id AND s.name ILIKE $3))
      AND NOT EXISTS(SELECT 1 FROM administration.user_block b WHERE b.blocker_user_account_id=c.user_account_id AND b.is_active AND b.deleted_at IS NULL AND (b.expires_at IS NULL OR b.expires_at>NOW()) AND (b.blocked_user_account_id=$4 OR b.blocked_organisation_id=$5))
    ORDER BY c.profile_completion_score DESC,c.last_active_at DESC LIMIT $6`,[input.cityId??null,input.minExperience??null,input.skill?`%${input.skill}%`:null,req.auth!.id,orgId,input.limit])
  res.json({data:result.rows})
 }catch(error){next(error)}
})

sourcingRouter.put('/organisations/:orgId/candidates/:candidateId/shortlist',async(req:AuthRequest,res,next)=>{
 try{
  const orgId=id.parse(req.params.orgId),candidateId=id.parse(req.params.candidateId);await requireMember(req.auth!.id,orgId)
  const input=z.object({name:z.string().trim().min(2).max(120).default('Default'),notes:z.string().max(3000).optional()}).strict().parse(req.body??{})
  const visible=await pool.query(`SELECT 1 FROM profile.candidate c JOIN notifications.user_privacy_setting p ON p.user_account_id=c.user_account_id WHERE c.id=$1 AND c.deleted_at IS NULL AND p.show_profile_to_recruiters AND p.searchable_by_name AND NOT EXISTS(SELECT 1 FROM administration.user_block b WHERE b.blocker_user_account_id=c.user_account_id AND b.blocked_organisation_id=$2 AND b.is_active AND (b.expires_at IS NULL OR b.expires_at>NOW()))`,[candidateId,orgId])
  if(!visible.rowCount)throw new HttpError(404,'Candidate is unavailable for this organisation','CANDIDATE_UNAVAILABLE')
  const result=await pool.query<{id:string}>(`INSERT INTO profile.profile_shortlist(organisation_id,candidate_id,shortlist_name,created_by_user_account_id,notes,created_by) VALUES ($1,$2,$3,$4,$5,$4) ON CONFLICT (organisation_id,candidate_id,shortlist_name) WHERE deleted_at IS NULL DO UPDATE SET notes=EXCLUDED.notes,updated_by=EXCLUDED.created_by_user_account_id RETURNING id::text`,[orgId,candidateId,input.name,req.auth!.id,input.notes??null])
  res.status(201).json({data:{id:result.rows[0].id}})
 }catch(error){next(error)}
})

sourcingRouter.get('/organisations/:orgId/candidates/:candidateId',async(req:AuthRequest,res,next)=>{
 try{
  const orgId=id.parse(req.params.orgId),candidateId=id.parse(req.params.candidateId);await requireMember(req.auth!.id,orgId)
  const result=await inTransaction(async client=>{
   const candidate=await client.query(`SELECT c.id::text,c.first_name,c.last_name,c.headline,c.bio,c.total_experience_months,c.expected_salary_amount,c.expected_salary_currency,p.show_salary_expectation,city.name AS city
    FROM profile.candidate c JOIN notifications.user_privacy_setting p ON p.user_account_id=c.user_account_id JOIN master_data.lookup_value vis ON vis.id=c.profile_visibility_lookup_value_id LEFT JOIN master_data.city city ON city.id=c.current_city_id
    WHERE c.id=$1 AND c.deleted_at IS NULL AND p.show_profile_to_recruiters AND p.searchable_by_name AND vis.code IN ('PUBLIC','RECRUITERS_ONLY') AND NOT EXISTS(SELECT 1 FROM administration.user_block b WHERE b.blocker_user_account_id=c.user_account_id AND b.is_active AND b.deleted_at IS NULL AND (b.expires_at IS NULL OR b.expires_at>NOW()) AND (b.blocked_user_account_id=$2 OR b.blocked_organisation_id=$3))`,[candidateId,req.auth!.id,orgId])
   if(!candidate.rows[0])throw new HttpError(404,'Candidate is unavailable','CANDIDATE_UNAVAILABLE')
   const source=await lookupId(client,'PROFILE_VIEW_SOURCE','SEARCH')
   await client.query(`INSERT INTO profile.profile_view_history(candidate_id,viewer_user_account_id,viewer_organisation_id,view_source_lookup_value_id,created_by) VALUES ($1,$2,$3,$4,$2)`,[candidateId,req.auth!.id,orgId,source])
   const [skills,experience,education]=await Promise.all([
    client.query(`SELECT s.name,cs.years_of_experience FROM profile.candidate_skill cs JOIN master_data.skill s ON s.id=cs.skill_id WHERE cs.candidate_id=$1`,[candidateId]),
    client.query(`SELECT company_name,job_title,start_date,end_date,is_current,description FROM profile.candidate_experience WHERE candidate_id=$1 AND deleted_at IS NULL ORDER BY start_date DESC`,[candidateId]),
    client.query(`SELECT institution_name,field_of_study,start_date,end_date FROM profile.candidate_education WHERE candidate_id=$1 AND deleted_at IS NULL ORDER BY start_date DESC`,[candidateId]),
   ])
   const row=candidate.rows[0] as Record<string,unknown>
   if(!row.show_salary_expectation){delete row.expected_salary_amount;delete row.expected_salary_currency}
   delete row.show_salary_expectation
   return {profile:row,skills:skills.rows,experience:experience.rows,education:education.rows}
  })
  res.json({data:result})
 }catch(error){next(error)}
})

sourcingRouter.post('/organisations/:orgId/requests',async(req:AuthRequest,res,next)=>{
 try{
  const orgId=id.parse(req.params.orgId);await requireMember(req.auth!.id,orgId,true)
  const input=z.object({jobId:id,consultantUserId:id.optional(),commissionTerms:z.string().trim().min(5).max(3000),targetSubmissions:z.number().int().min(1).max(1000).default(5),expiresAt:z.iso.datetime()}).strict().parse(req.body)
  if(new Date(input.expiresAt)<=new Date())throw new HttpError(400,'Sourcing request expiry must be in the future','INVALID_REQUEST_EXPIRY')
  const result=await inTransaction(async client=>{
   const job=await client.query(`SELECT 1 FROM jobs_applications.job_posting WHERE id=$1 AND organisation_id=$2 AND is_open_to_consultants AND deleted_at IS NULL AND closed_at IS NULL`,[input.jobId,orgId])
   if(!job.rowCount)throw new HttpError(409,'Job is unavailable for consultant sourcing','JOB_NOT_OPEN_TO_CONSULTANTS')
   if(input.consultantUserId){const consultant=await client.query(`SELECT 1 FROM sourcing.consultant_openness WHERE consultant_user_account_id=$1 AND is_open_to_requests AND (max_active_mandates IS NULL OR max_active_mandates>(SELECT COUNT(*) FROM sourcing.sourcing_request WHERE consultant_user_account_id=$1 AND request_status_lookup_value_id=(SELECT lv.id FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id=lv.lookup_type_id WHERE lt.code='SOURCING_REQUEST_STATUS' AND lv.code='ACCEPTED') AND deleted_at IS NULL))`,[input.consultantUserId]);if(!consultant.rowCount)throw new HttpError(409,'Consultant is unavailable or at mandate capacity','CONSULTANT_UNAVAILABLE')}
   const status=await lookupId(client,'SOURCING_REQUEST_STATUS','OPEN')
   const created=await client.query<{id:string}>(`INSERT INTO sourcing.sourcing_request(organisation_id,job_posting_id,requested_by_user_account_id,consultant_user_account_id,request_status_lookup_value_id,commission_terms_summary,target_submission_count,expires_at,created_by) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$3) RETURNING id::text`,[orgId,input.jobId,req.auth!.id,input.consultantUserId??null,status,input.commissionTerms,input.targetSubmissions,input.expiresAt])
   return created.rows[0].id
  })
  res.status(201).json({data:{id:result,status:'OPEN'}})
 }catch(error){next(error)}
})

sourcingRouter.get('/consultant/requests',async(req:AuthRequest,res,next)=>{
 try{
  const result=await pool.query(`SELECT r.id::text,r.commission_terms_summary,r.target_submission_count,r.expires_at,jp.title AS job_title,o.display_name AS organisation,status.code AS status
   FROM sourcing.sourcing_request r JOIN jobs_applications.job_posting jp ON jp.id=r.job_posting_id JOIN organisation.organisation o ON o.id=r.organisation_id JOIN master_data.lookup_value status ON status.id=r.request_status_lookup_value_id
   WHERE (r.consultant_user_account_id=$1 OR r.consultant_user_account_id IS NULL) AND status.code IN ('OPEN','ACCEPTED') AND r.deleted_at IS NULL ORDER BY r.created_at DESC`,[req.auth!.id])
  res.json({data:result.rows})
 }catch(error){next(error)}
})

sourcingRouter.put('/consultant/requests/:requestId/response',async(req:AuthRequest,res,next)=>{
 try{
  const requestId=id.parse(req.params.requestId),input=z.object({decision:z.enum(['ACCEPTED','DECLINED']),notes:z.string().max(2000).optional()}).strict().parse(req.body)
  await inTransaction(async client=>{
   const request=await client.query<{id:string;status:string;expires_at:Date|null;assigned:string|null}>(`SELECT r.id::text,r.expires_at,r.consultant_user_account_id::text AS assigned,status.code AS status FROM sourcing.sourcing_request r JOIN master_data.lookup_value status ON status.id=r.request_status_lookup_value_id WHERE r.id=$1 FOR UPDATE OF r`,[requestId])
   const row=request.rows[0];if(!row)throw new HttpError(404,'Sourcing request not found','SOURCING_REQUEST_NOT_FOUND')
   if(row.status!=='OPEN'||(row.expires_at&&row.expires_at<=new Date())||(row.assigned&&row.assigned!==req.auth!.id))throw new HttpError(409,'Request is no longer available','SOURCING_REQUEST_UNAVAILABLE')
   if(input.decision==='ACCEPTED'){
    const active=await client.query(`SELECT COUNT(*)::int AS n FROM sourcing.sourcing_request r JOIN master_data.lookup_value s ON s.id=r.request_status_lookup_value_id WHERE r.consultant_user_account_id=$1 AND s.code='ACCEPTED' AND r.deleted_at IS NULL`,[req.auth!.id])
    const cap=await client.query<{max_active_mandates:number|null}>('SELECT max_active_mandates FROM sourcing.consultant_openness WHERE consultant_user_account_id=$1 AND is_open_to_requests',[req.auth!.id])
    if(!cap.rows[0]||(cap.rows[0].max_active_mandates!==null&&active.rows[0].n>=cap.rows[0].max_active_mandates))throw new HttpError(409,'Consultant is not accepting more mandates','CONSULTANT_AT_CAPACITY')
   }
   const status=await lookupId(client,'SOURCING_REQUEST_STATUS',input.decision)
   await client.query('UPDATE sourcing.sourcing_request SET consultant_user_account_id=$2,request_status_lookup_value_id=$3,responded_at=NOW(),decline_reason=$4,updated_by=$2 WHERE id=$1',[requestId,req.auth!.id,status,input.decision==='DECLINED'?input.notes??null:null])
   const response=await lookupId(client,'SOURCING_REQUEST_STATUS',input.decision)
   await client.query(`INSERT INTO sourcing.sourcing_request_response(sourcing_request_id,consultant_user_account_id,response_status_lookup_value_id,response_notes,responded_at,created_by) VALUES ($1,$2,$3,$4,NOW(),$2)`,[requestId,req.auth!.id,response,input.notes??null])
  })
  res.json({data:{id:requestId,status:input.decision}})
 }catch(error){next(error)}
})

sourcingRouter.post('/requests/:requestId/candidates/:candidateId',async(req:AuthRequest,res,next)=>{
 try{
  const requestId=id.parse(req.params.requestId),candidateId=id.parse(req.params.candidateId),input=z.object({notes:z.string().max(3000).optional()}).strict().parse(req.body??{})
  const result=await inTransaction(async client=>{
   const request=await client.query<{job_id:string;org_id:string;status:string;expires:Date|null;consultant:string|null}>(`SELECT r.job_posting_id::text AS job_id,r.organisation_id::text AS org_id,r.expires_at AS expires,r.consultant_user_account_id::text AS consultant,s.code AS status FROM sourcing.sourcing_request r JOIN master_data.lookup_value s ON s.id=r.request_status_lookup_value_id WHERE r.id=$1 FOR UPDATE OF r`,[requestId])
   const row=request.rows[0];if(!row||row.status!=='ACCEPTED'||row.consultant!==req.auth!.id||row.expires&&row.expires<=new Date())throw new HttpError(403,'Accepted, unexpired consultant access is required','SOURCING_ACCESS_DENIED')
   const visible=await client.query(`SELECT 1 FROM profile.candidate c JOIN notifications.user_privacy_setting p ON p.user_account_id=c.user_account_id JOIN master_data.lookup_value v ON v.id=c.profile_visibility_lookup_value_id WHERE c.id=$1 AND c.deleted_at IS NULL AND p.show_profile_to_recruiters AND p.allow_consultant_outreach AND v.code IN ('PUBLIC','RECRUITERS_ONLY') AND NOT EXISTS(SELECT 1 FROM administration.user_block b WHERE b.blocker_user_account_id=c.user_account_id AND b.is_active AND (b.expires_at IS NULL OR b.expires_at>NOW()) AND (b.blocked_user_account_id=$2 OR b.blocked_organisation_id=$3))`,[candidateId,req.auth!.id,row.org_id])
   if(!visible.rowCount)throw new HttpError(404,'Candidate is unavailable or has blocked this organisation','CANDIDATE_UNAVAILABLE')
   const status=await lookupId(client,'SOURCING_SHORTLIST_STATUS','SUBMITTED')
   const inserted=await client.query<{id:string}>(`INSERT INTO sourcing.sourcing_shortlist(sourcing_request_id,job_posting_id,candidate_id,submitted_by_user_account_id,shortlist_status_lookup_value_id,consultant_notes,created_by) VALUES ($1,$2,$3,$4,$5,$6,$4) RETURNING id::text`,[requestId,row.job_id,candidateId,req.auth!.id,status,input.notes??null])
   return inserted.rows[0].id
  })
  res.status(201).json({data:{id:result,status:'SUBMITTED'}})
 }catch(error){next(error)}
})
