import { Router } from 'express'
import { z } from 'zod'
import { inTransaction, lookupId, pool } from '../db.js'
import { requireAuth } from '../middleware/auth.js'
import type { AuthRequest } from '../types.js'
import { HttpError } from '../types.js'

export const organisationsRouter = Router()
organisationsRouter.use(requireAuth)
const id = z.string().regex(/^\d+$/)

async function requireMember(userId: string, orgId: string, posting = false) {
  const member = await pool.query<{ can_post_jobs: boolean; is_primary_admin: boolean }>(
    `SELECT can_post_jobs,is_primary_admin FROM organisation.organisation_member
     WHERE user_account_id=$1 AND organisation_id=$2 AND is_active AND unassigned_at IS NULL`, [userId, orgId],
  )
  if (!member.rows[0]) throw new HttpError(403, 'You are not an active member of this organisation', 'ORG_ACCESS_DENIED')
  if (posting && !member.rows[0].can_post_jobs && !member.rows[0].is_primary_admin) throw new HttpError(403, 'Your organisation role cannot post jobs', 'JOB_POSTING_FORBIDDEN')
  return member.rows[0]
}

async function requireJobAccess(userId:string,orgId:string,jobId:string){
  const access=await pool.query(`SELECT 1 FROM organisation.organisation_member m
    JOIN jobs_applications.job_posting j ON j.organisation_id=m.organisation_id AND j.id=$3 AND j.deleted_at IS NULL
    LEFT JOIN jobs_applications.job_recruiter_assignment a ON a.job_posting_id=j.id AND a.organisation_member_id=m.id AND a.is_active AND a.unassigned_at IS NULL
    WHERE m.user_account_id=$1 AND m.organisation_id=$2 AND m.is_active AND m.unassigned_at IS NULL
      AND (m.is_primary_admin OR m.can_post_jobs OR a.id IS NOT NULL)`,[userId,orgId,jobId])
  if(!access.rowCount)throw new HttpError(403,'An active job assignment or organisation hiring permission is required','JOB_ACCESS_DENIED')
}

async function requireApplicationAccess(userId:string,orgId:string,applicationId:string){
  const app=await pool.query<{job_id:string}>(`SELECT a.job_posting_id::text AS job_id FROM jobs_applications.application a JOIN jobs_applications.job_posting j ON j.id=a.job_posting_id AND j.organisation_id=$2 WHERE a.id=$1 AND a.deleted_at IS NULL`,[applicationId,orgId])
  if(!app.rows[0])throw new HttpError(404,'Application not found for this organisation','APPLICATION_NOT_FOUND')
  await requireJobAccess(userId,orgId,app.rows[0].job_id)
}

organisationsRouter.get('/', async (req: AuthRequest, res, next) => {
  try {
    const result = await pool.query(
      `SELECT o.id::text,o.legal_name,o.display_name,status.code AS verification_status,
              m.is_primary_admin,m.can_post_jobs,m.can_manage_billing
       FROM organisation.organisation_member m JOIN organisation.organisation o ON o.id=m.organisation_id
       JOIN master_data.lookup_value status ON status.id=o.verification_status_lookup_value_id
       WHERE m.user_account_id=$1 AND m.is_active AND m.unassigned_at IS NULL AND o.deleted_at IS NULL
       ORDER BY o.display_name`, [req.auth!.id],
    )
    res.json({ data: result.rows })
  } catch (error) { next(error) }
})

organisationsRouter.get('/meta',async(_req,res,next)=>{
  try{
    const [organisationTypes,industries,cities,jobRoles,employmentTypes,workTypes,skills]=await Promise.all([
      pool.query(`SELECT code,label FROM (SELECT lv.code,lv.display_name AS label,lv.sort_order FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id=lv.lookup_type_id WHERE lt.code='ORG_TYPE' AND lv.deleted_at IS NULL) q ORDER BY sort_order`),
      pool.query(`SELECT id::text,name FROM master_data.industry WHERE is_active AND deleted_at IS NULL ORDER BY name LIMIT 200`),
      pool.query(`SELECT id::text,name FROM master_data.city WHERE is_active AND deleted_at IS NULL ORDER BY name LIMIT 300`),
      pool.query(`SELECT id::text,name FROM master_data.job_role WHERE is_active AND deleted_at IS NULL ORDER BY name LIMIT 200`),
      pool.query(`SELECT id::text,name FROM master_data.employment_type WHERE is_active AND deleted_at IS NULL ORDER BY name LIMIT 100`),
      pool.query(`SELECT id::text,code,name FROM master_data.work_type WHERE is_active AND deleted_at IS NULL ORDER BY name LIMIT 100`),
      pool.query(`SELECT id::text,name FROM master_data.skill WHERE is_active AND deleted_at IS NULL ORDER BY name LIMIT 300`),
    ])
    res.json({data:{organisationTypes:organisationTypes.rows,industries:industries.rows,cities:cities.rows,jobRoles:jobRoles.rows,employmentTypes:employmentTypes.rows,workTypes:workTypes.rows,skills:skills.rows}})
  }catch(error){next(error)}
})

organisationsRouter.post('/', async (req: AuthRequest, res, next) => {
  try {
    const input = z.object({
      legalName: z.string().trim().min(2).max(200), displayName: z.string().trim().min(2).max(160),
      organisationType: z.string().trim().min(1).max(64), industryId: id.optional(), websiteUrl: z.string().url().max(255).optional(),
      cityId: id, addressLine1: z.string().trim().min(3).max(200), postalCode: z.string().trim().max(20).optional(),
    }).strict().parse(req.body)
    const orgId = await inTransaction(async (client) => {
      const type = await lookupId(client, 'ORG_TYPE', input.organisationType.toUpperCase())
      const pending = await lookupId(client, 'VERIFICATION_STATUS', 'PENDING')
      const active = await lookupId(client, 'ACCOUNT_STATUS', 'ACTIVE')
      const ownerRole = await lookupId(client, 'ORG_MEMBER_ROLE', 'OWNER')
      const primaryLocation = await lookupId(client, 'LOCATION_TYPE', 'PRIMARY')
      const organisation = await client.query<{ id: string }>(
        `INSERT INTO organisation.organisation (legal_name,display_name,organisation_type_lookup_value_id,industry_id,website_url,verification_status_lookup_value_id,account_status_lookup_value_id,created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8) RETURNING id`,
        [input.legalName,input.displayName,type,input.industryId ?? null,input.websiteUrl ?? null,pending,active,req.auth!.id],
      )
      const newId = organisation.rows[0].id
      await client.query(
        `INSERT INTO organisation.organisation_location (organisation_id,location_type_lookup_value_id,address_line_1,city_id,postal_code,is_primary,created_by)
         VALUES ($1,$2,$3,$4,$5,TRUE,$6)`, [newId,primaryLocation,input.addressLine1,input.cityId,input.postalCode ?? null,req.auth!.id],
      )
      await client.query(
        `INSERT INTO organisation.organisation_member (organisation_id,user_account_id,member_role_lookup_value_id,is_primary_admin,can_post_jobs,can_manage_billing,created_by)
         VALUES ($1,$2,$3,TRUE,TRUE,TRUE,$2)`, [newId,req.auth!.id,ownerRole],
      )
      return newId
    })
    res.status(201).json({ data: { id: orgId, verificationStatus: 'PENDING' } })
  } catch (error) { next(error) }
})

organisationsRouter.get('/:orgId/jobs', async (req: AuthRequest, res, next) => {
  try {
    const orgId = id.parse(req.params.orgId)
    await requireMember(req.auth!.id, orgId)
    const result = await pool.query(
      `SELECT jp.id::text,jp.title,jp.reference_code,jp.summary,jp.published_at,jp.application_deadline,
              jp.closed_at,status.code AS status,COUNT(a.id)::int AS application_count
       FROM jobs_applications.job_posting jp
       JOIN master_data.lookup_value status ON status.id=jp.publishing_status_lookup_value_id
       LEFT JOIN jobs_applications.application a ON a.job_posting_id=jp.id AND a.deleted_at IS NULL
       WHERE jp.organisation_id=$1 AND jp.deleted_at IS NULL
       GROUP BY jp.id,status.code ORDER BY jp.created_at DESC`, [orgId],
    )
    res.json({ data: result.rows })
  } catch (error) { next(error) }
})

organisationsRouter.post('/:orgId/jobs', async (req: AuthRequest, res, next) => {
  try {
    const orgId = id.parse(req.params.orgId)
    await requireMember(req.auth!.id, orgId, true)
    const input = z.object({
      title: z.string().trim().min(3).max(180), referenceCode: z.string().trim().min(2).max(64),
      jobRoleId: id, industryId: id, employmentTypeId: id, cityId: id.optional(), workTypeId: id,
      summary: z.string().trim().max(500).optional(), description: z.string().trim().min(10),
      responsibilities: z.string().max(10000).optional(), vacancies: z.number().int().min(1).max(10000).default(1),
      minExperienceMonths: z.number().int().min(0).max(720).default(0), maxExperienceMonths: z.number().int().min(0).max(720).optional(),
      minSalary: z.number().finite().min(0).optional(), maxSalary: z.number().finite().min(0).optional(), currency: z.string().regex(/^[A-Z]{3}$/).optional(),
      requiredSkillIds: z.array(id).max(40).default([]),
      disclosed: z.boolean().default(false), openToConsultants: z.boolean().default(false), deadline: z.iso.datetime().optional(),
    }).strict().parse(req.body)
    if (input.maxExperienceMonths !== undefined && input.maxExperienceMonths < input.minExperienceMonths) throw new HttpError(400,'Maximum experience must be at least minimum experience','INVALID_EXPERIENCE_RANGE')
    if (input.minSalary !== undefined && input.maxSalary !== undefined && input.maxSalary < input.minSalary) throw new HttpError(400,'Maximum salary must be at least minimum salary','INVALID_SALARY_RANGE')
    if ((input.minSalary !== undefined || input.maxSalary !== undefined) !== (input.currency !== undefined)) throw new HttpError(400,'Salary values require a currency','SALARY_CURRENCY_REQUIRED')
    const jobId = await inTransaction(async (client) => {
      const draft = await lookupId(client,'PUBLISHING_STATUS','DRAFT')
      const inserted = await client.query<{ id: string }>(
        `INSERT INTO jobs_applications.job_posting
          (organisation_id,hiring_manager_user_account_id,job_role_id,industry_id,employment_type_id,primary_city_id,title,reference_code,summary,description,responsibilities,vacancy_count,min_experience_months,max_experience_months,min_salary_amount,max_salary_amount,salary_currency,is_salary_disclosed,is_open_to_consultants,publishing_status_lookup_value_id,application_deadline,created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$20,$21,$2) RETURNING id`,
        [orgId,req.auth!.id,input.jobRoleId,input.industryId,input.employmentTypeId,input.cityId ?? null,input.title,input.referenceCode,input.summary ?? null,input.description,input.responsibilities ?? null,input.vacancies,input.minExperienceMonths,input.maxExperienceMonths ?? null,input.minSalary ?? null,input.maxSalary ?? null,input.currency ?? null,input.disclosed,input.openToConsultants,draft,input.deadline ?? null],
      )
      await client.query('INSERT INTO jobs_applications.job_work_type (job_posting_id,work_type_id,is_primary,created_by) VALUES ($1,$2,TRUE,$3)',[inserted.rows[0].id,input.workTypeId,req.auth!.id])
      if (input.cityId) await client.query('INSERT INTO jobs_applications.job_location (job_posting_id,city_id,is_primary,created_by) VALUES ($1,$2,TRUE,$3)',[inserted.rows[0].id,input.cityId,req.auth!.id])
      const required=await lookupId(client,'REQUIREMENT_LEVEL','REQUIRED')
      for(const skillId of new Set(input.requiredSkillIds)) await client.query(
        'INSERT INTO jobs_applications.job_required_skill(job_posting_id,skill_id,requirement_level_lookup_value_id,created_by) VALUES ($1,$2,$3,$4)',
        [inserted.rows[0].id,skillId,required,req.auth!.id],
      )
      return inserted.rows[0].id
    })
    res.status(201).json({ data: { id: jobId, status: 'DRAFT' } })
  } catch (error) { next(error) }
})

organisationsRouter.patch('/:orgId/jobs/:jobId/publish', async (req: AuthRequest, res, next) => {
  try {
    const orgId=id.parse(req.params.orgId), jobId=id.parse(req.params.jobId)
    await requireMember(req.auth!.id,orgId,true)
    const input=z.object({publish:z.boolean()}).strict().parse(req.body)
    if(input.publish){
      const verified=await pool.query(`SELECT 1 FROM organisation.organisation o
        JOIN master_data.lookup_value status ON status.id=o.verification_status_lookup_value_id
        WHERE o.id=$1 AND o.deleted_at IS NULL AND status.code='VERIFIED'`,[orgId])
      if(!verified.rowCount)throw new HttpError(403,'Complete employer verification before publishing a job. Drafts remain available while verification is pending.','ORG_VERIFICATION_REQUIRED')
    }
    const result=await pool.query(
      `UPDATE jobs_applications.job_posting SET publishing_status_lookup_value_id=status.id,
         published_at=CASE WHEN $3 THEN COALESCE(published_at,NOW()) ELSE published_at END,
         closed_at=CASE WHEN $3 THEN NULL ELSE NOW() END,updated_by=$4
       FROM master_data.lookup_value status JOIN master_data.lookup_type st ON st.id=status.lookup_type_id AND st.code='PUBLISHING_STATUS'
       WHERE status.code=CASE WHEN $3 THEN 'PUBLISHED' ELSE 'CLOSED' END
         AND jobs_applications.job_posting.id=$1 AND jobs_applications.job_posting.organisation_id=$2 AND jobs_applications.job_posting.deleted_at IS NULL
       RETURNING jobs_applications.job_posting.id::text`,[jobId,orgId,input.publish,req.auth!.id],
    )
    if(!result.rowCount) throw new HttpError(404,'Job not found for this organisation','JOB_NOT_FOUND')
    res.json({data:{id:result.rows[0].id,status:input.publish?'PUBLISHED':'CLOSED'}})
  } catch(error){next(error)}
})

organisationsRouter.get('/:orgId/jobs/:jobId/applications', async (req: AuthRequest, res, next) => {
  try {
    const orgId=id.parse(req.params.orgId),jobId=id.parse(req.params.jobId)
    await requireJobAccess(req.auth!.id,orgId,jobId)
    const result=await pool.query(
      `SELECT a.id::text,a.job_posting_id::text,c.id::text AS candidate_id,c.first_name,c.last_name,c.headline,c.total_experience_months,c.profile_completion_score,status.code AS status,a.applied_at,a.cover_note,
              COALESCE((SELECT MAX(i.round_number) FROM jobs_applications.interview i WHERE i.application_id=a.id),0)::int AS interview_rounds
       FROM jobs_applications.application a JOIN jobs_applications.job_posting jp ON jp.id=a.job_posting_id AND jp.organisation_id=$1
       JOIN profile.candidate c ON c.id=a.candidate_id AND c.deleted_at IS NULL
       JOIN master_data.lookup_value status ON status.id=a.current_status_lookup_value_id
       WHERE a.job_posting_id=$2 AND a.deleted_at IS NULL ORDER BY a.applied_at DESC`,[orgId,jobId],
    )
    res.json({data:result.rows})
  } catch(error){next(error)}
})

organisationsRouter.patch('/:orgId/applications/:applicationId/status', async (req: AuthRequest, res, next) => {
  try {
    const orgId=id.parse(req.params.orgId),applicationId=id.parse(req.params.applicationId)
    await requireApplicationAccess(req.auth!.id,orgId,applicationId)
    const input=z.object({status:z.enum(['SCREENING','SHORTLISTED','INTERVIEW_SCHEDULED','INTERVIEW_COMPLETED','REJECTED']),reason:z.string().trim().min(12).max(1000),reasonCode:z.enum(['SKILL_GAP','EXPERIENCE_GAP','QUALIFICATION_GAP','LOCATION_OR_WORK_AUTH','COMPENSATION_MISMATCH','ROLE_CLOSED','INTERVIEW_EVIDENCE','OTHER']).optional()}).strict().parse(req.body)
    if(input.status==='REJECTED'&&(!input.reasonCode||input.reason.length<30))throw new HttpError(400,'A rejection needs a reason category and a specific explanation of at least 30 characters','REJECTION_FEEDBACK_REQUIRED')
    const recordedReason=input.status==='REJECTED'?`[${input.reasonCode}] ${input.reason}`:input.reason
    const transitions:Record<string,string[]>={SUBMITTED:['SCREENING','SHORTLISTED','REJECTED'],SCREENING:['SHORTLISTED','REJECTED'],SHORTLISTED:['INTERVIEW_SCHEDULED','REJECTED'],INTERVIEW_SCHEDULED:['INTERVIEW_COMPLETED','REJECTED'],INTERVIEW_COMPLETED:['REJECTED']}
    const result=await inTransaction(async(client)=>{
      const current=await client.query<{id:string;status:string}>(
        `SELECT a.id::text,status.code AS status FROM jobs_applications.application a
         JOIN jobs_applications.job_posting jp ON jp.id=a.job_posting_id AND jp.organisation_id=$1
         JOIN master_data.lookup_value status ON status.id=a.current_status_lookup_value_id
         WHERE a.id=$2 AND a.deleted_at IS NULL FOR UPDATE OF a`,[orgId,applicationId],
      )
      if(!current.rows[0]) throw new HttpError(404,'Application not found for this organisation','APPLICATION_NOT_FOUND')
      const from=current.rows[0].status
      if(!transitions[from]?.includes(input.status)) throw new HttpError(409,`Cannot move an application from ${from} to ${input.status}`,'INVALID_APPLICATION_TRANSITION')
      const target=await lookupId(client,'APPLICATION_STATUS',input.status)
      const source=await lookupId(client,'APPLICATION_STATUS',from)
      await client.query('UPDATE jobs_applications.application SET current_status_lookup_value_id=$2,last_status_changed_at=NOW(),updated_by=$3 WHERE id=$1',[applicationId,target,req.auth!.id])
      await client.query(
        `INSERT INTO jobs_applications.application_status_history(application_id,from_status_lookup_value_id,to_status_lookup_value_id,changed_by_user_account_id,change_reason,created_by)
         VALUES ($1,$2,$3,$4,$5,$4)`,[applicationId,source,target,req.auth!.id,recordedReason],
      )
      return current.rows[0].id
    })
    res.json({data:{id:result,status:input.status}})
  } catch(error){next(error)}
})

organisationsRouter.post('/:orgId/applications/:applicationId/offers', async (req: AuthRequest, res, next) => {
  try {
    const orgId=id.parse(req.params.orgId),applicationId=id.parse(req.params.applicationId)
    await requireApplicationAccess(req.auth!.id,orgId,applicationId)
    const input=z.object({salary:z.number().finite().positive(),currency:z.string().regex(/^[A-Z]{3}$/),variablePay:z.number().finite().min(0).optional(),joiningDate:z.iso.date().optional(),expiresAt:z.iso.datetime()}).strict().parse(req.body)
    if(new Date(input.expiresAt).getTime()<=Date.now()) throw new HttpError(400,'Offer expiry must be in the future','INVALID_OFFER_EXPIRY')
    const created=await inTransaction(async(client)=>{
      const app=await client.query<{id:string;status:string}>(
        `SELECT a.id::text,status.code AS status FROM jobs_applications.application a
         JOIN jobs_applications.job_posting jp ON jp.id=a.job_posting_id AND jp.organisation_id=$1
         JOIN master_data.lookup_value status ON status.id=a.current_status_lookup_value_id
         WHERE a.id=$2 AND a.deleted_at IS NULL FOR UPDATE OF a`,[orgId,applicationId],
      )
      if(!app.rows[0]) throw new HttpError(404,'Application not found for this organisation','APPLICATION_NOT_FOUND')
      if(!['INTERVIEW_COMPLETED','OFFER_EXTENDED'].includes(app.rows[0].status)) throw new HttpError(409,'Complete interviews before extending an offer','APPLICATION_NOT_READY_FOR_OFFER')
      const extended=await lookupId(client,'OFFER_STATUS','EXTENDED')
      const offer=await client.query<{id:string;version:number}>(
        `INSERT INTO jobs_applications.job_offer(application_id,offer_version,offered_salary_amount,offered_salary_currency,variable_pay_amount,offered_joining_date,offer_expiry_at,offer_status_lookup_value_id,issued_at,created_by)
         SELECT $1,COALESCE(MAX(offer_version),0)+1,$2,$3,$4,$5,$6,$7,NOW(),$8
         FROM jobs_applications.job_offer WHERE application_id=$1 AND deleted_at IS NULL RETURNING id::text,offer_version`,
        [applicationId,input.salary,input.currency,input.variablePay??null,input.joiningDate??null,input.expiresAt,extended,req.auth!.id],
      )
      const target=await lookupId(client,'APPLICATION_STATUS','OFFER_EXTENDED')
      const old=await lookupId(client,'APPLICATION_STATUS',app.rows[0].status)
      await client.query('UPDATE jobs_applications.application SET current_status_lookup_value_id=$2,last_status_changed_at=NOW(),updated_by=$3 WHERE id=$1',[applicationId,target,req.auth!.id])
      await client.query(
        `INSERT INTO jobs_applications.application_status_history(application_id,from_status_lookup_value_id,to_status_lookup_value_id,changed_by_user_account_id,change_reason,created_by)
         VALUES ($1,$2,$3,$4,'Offer extended',$4)`,[applicationId,old,target,req.auth!.id],
      )
      return offer.rows[0]
    })
    res.status(201).json({data:{...created,status:'EXTENDED'}})
  } catch(error){next(error)}
})

organisationsRouter.post('/:orgId/applications/:applicationId/outcome', async (req: AuthRequest, res, next) => {
  try {
    const orgId=id.parse(req.params.orgId),applicationId=id.parse(req.params.applicationId)
    await requireApplicationAccess(req.auth!.id,orgId,applicationId)
    const input=z.object({outcome:z.enum(['HIRED','REJECTED']),reason:z.string().trim().min(25).max(1000).optional(),joiningDate:z.iso.date().optional()}).strict().refine((value)=>value.outcome!=='REJECTED'||Boolean(value.reason),'A rejection needs a candidate-visible explanation of at least 25 characters').parse(req.body)
    const result=await inTransaction(async(client)=>{
      const app=await client.query<{id:string;status:string}>(
        `SELECT a.id::text,status.code AS status FROM jobs_applications.application a JOIN jobs_applications.job_posting jp ON jp.id=a.job_posting_id AND jp.organisation_id=$1 JOIN master_data.lookup_value status ON status.id=a.current_status_lookup_value_id WHERE a.id=$2 AND a.deleted_at IS NULL FOR UPDATE OF a`,[orgId,applicationId],
      )
      if(!app.rows[0]) throw new HttpError(404,'Application not found for this organisation','APPLICATION_NOT_FOUND')
      if(input.outcome==='HIRED'&&app.rows[0].status!=='OFFER_ACCEPTED') throw new HttpError(409,'A hired outcome requires an accepted offer','OFFER_NOT_ACCEPTED')
      if(input.outcome==='REJECTED'&&app.rows[0].status==='JOINED') throw new HttpError(409,'A joined application cannot be rejected','APPLICATION_ALREADY_JOINED')
      const outcome=await lookupId(client,'OUTCOME_TYPE',input.outcome)
      await client.query(
        `INSERT INTO jobs_applications.application_outcome(application_id,outcome_type_lookup_value_id,detailed_notes,actual_joining_date,recorded_by_user_account_id,created_by)
         VALUES ($1,$2,$3,$4,$5,$5)`,[applicationId,outcome,input.reason??null,input.joiningDate??null,req.auth!.id],
      )
      const nextStatus=await lookupId(client,'APPLICATION_STATUS',input.outcome==='HIRED'?'JOINED':'REJECTED')
      const from=await lookupId(client,'APPLICATION_STATUS',app.rows[0].status)
      await client.query('UPDATE jobs_applications.application SET current_status_lookup_value_id=$2,last_status_changed_at=NOW(),updated_by=$3 WHERE id=$1',[applicationId,nextStatus,req.auth!.id])
      await client.query(`INSERT INTO jobs_applications.application_status_history(application_id,from_status_lookup_value_id,to_status_lookup_value_id,changed_by_user_account_id,change_reason,created_by) VALUES ($1,$2,$3,$4,$5,$4)`,[applicationId,from,nextStatus,req.auth!.id,input.reason??input.outcome])
      return app.rows[0].id
    })
    res.status(201).json({data:{id:result,outcome:input.outcome}})
  } catch(error){next(error)}
})

organisationsRouter.post('/:orgId/jobs/:jobId/recruiters', async (req: AuthRequest, res, next) => {
  try {
    const orgId=id.parse(req.params.orgId), jobId=id.parse(req.params.jobId)
    await requireMember(req.auth!.id,orgId,true)
    const input=z.object({memberId:id,lead:z.boolean().default(false)}).strict().parse(req.body)
    const assigned=await inTransaction(async(client)=>{
      const valid=await client.query(`SELECT 1 FROM organisation.organisation_member m JOIN jobs_applications.job_posting j ON j.organisation_id=m.organisation_id WHERE m.id=$1 AND m.organisation_id=$2 AND m.is_active AND m.unassigned_at IS NULL AND j.id=$3 AND j.deleted_at IS NULL`,[input.memberId,orgId,jobId])
      if(!valid.rowCount) throw new HttpError(400,'Recruiter and job must be active in this organisation','INVALID_RECRUITER_ASSIGNMENT')
      if(input.lead) await client.query('UPDATE jobs_applications.job_recruiter_assignment SET is_lead_recruiter=FALSE WHERE job_posting_id=$1 AND is_active',[jobId])
      const result=await client.query<{id:string}>(`INSERT INTO jobs_applications.job_recruiter_assignment(job_posting_id,organisation_id,organisation_member_id,is_lead_recruiter,created_by) VALUES ($1,$2,$3,$4,$5) ON CONFLICT (job_posting_id,organisation_member_id) WHERE is_active DO UPDATE SET is_lead_recruiter=EXCLUDED.is_lead_recruiter,updated_by=EXCLUDED.created_by RETURNING id::text`,[jobId,orgId,input.memberId,input.lead,req.auth!.id])
      return result.rows[0].id
    })
    res.status(201).json({data:{id:assigned,jobId,memberId:input.memberId,lead:input.lead}})
  } catch(error){next(error)}
})

organisationsRouter.post('/:orgId/applications/:applicationId/shortlist', async (req: AuthRequest,res,next)=>{
  try {
    const orgId=id.parse(req.params.orgId), applicationId=id.parse(req.params.applicationId)
    await requireApplicationAccess(req.auth!.id,orgId,applicationId)
    const input=z.object({stage:z.enum(['SCREENING','INTERVIEW','OFFER']),rank:z.number().int().min(1).max(100000).optional(),notes:z.string().max(2000).optional()}).strict().parse(req.body)
    const result=await inTransaction(async(client)=>{
      const app=await client.query<{job_id:string}>(`SELECT a.job_posting_id::text AS job_id FROM jobs_applications.application a JOIN jobs_applications.job_posting jp ON jp.id=a.job_posting_id WHERE a.id=$1 AND jp.organisation_id=$2 AND a.deleted_at IS NULL FOR UPDATE OF a`,[applicationId,orgId])
      if(!app.rows[0]) throw new HttpError(404,'Application not found for this organisation','APPLICATION_NOT_FOUND')
      const stage=await lookupId(client,'SHORTLIST_STAGE',input.stage)
      const saved=await client.query<{id:string}>(`INSERT INTO jobs_applications.application_shortlist(application_id,job_posting_id,shortlisted_by_user_account_id,shortlist_stage_lookup_value_id,rank_order,notes,created_by) VALUES ($1,$2,$3,$4,$5,$6,$3) ON CONFLICT (application_id,shortlist_stage_lookup_value_id) DO UPDATE SET rank_order=EXCLUDED.rank_order,notes=EXCLUDED.notes,updated_by=EXCLUDED.shortlisted_by_user_account_id RETURNING id::text`,[applicationId,app.rows[0].job_id,req.auth!.id,stage,input.rank??null,input.notes??null])
      return saved.rows[0].id
    })
    res.status(201).json({data:{id:result,stage:input.stage,rank:input.rank??null}})
  } catch(error){next(error)}
})

organisationsRouter.post('/:orgId/applications/:applicationId/interviews', async (req: AuthRequest,res,next)=>{
  try {
    const orgId=id.parse(req.params.orgId), applicationId=id.parse(req.params.applicationId)
    await requireApplicationAccess(req.auth!.id,orgId,applicationId)
    const input=z.object({round:z.number().int().min(1).max(50),type:z.enum(['VIDEO','PHONE','ONSITE']),startAt:z.iso.datetime(),endAt:z.iso.datetime(),location:z.string().trim().max(500).optional(),panelUserIds:z.array(id).min(1).max(20)}).strict().parse(req.body)
    if(new Date(input.endAt)<=new Date(input.startAt)) throw new HttpError(400,'Interview end must be after its start','INVALID_INTERVIEW_WINDOW')
    const interview=await inTransaction(async(client)=>{
      const app=await client.query<{id:string;status:string}>(`SELECT a.id::text,application_status.code AS status FROM jobs_applications.application a JOIN jobs_applications.job_posting jp ON jp.id=a.job_posting_id JOIN master_data.lookup_value application_status ON application_status.id=a.current_status_lookup_value_id WHERE a.id=$1 AND jp.organisation_id=$2 AND a.deleted_at IS NULL FOR UPDATE OF a`,[applicationId,orgId])
      if(!app.rows[0]) throw new HttpError(404,'Application not found for this organisation','APPLICATION_NOT_FOUND')
      if(!['SHORTLISTED','INTERVIEW_SCHEDULED'].includes(app.rows[0].status))throw new HttpError(409,'Shortlist the candidate before scheduling an interview','APPLICATION_NOT_READY_FOR_INTERVIEW')
      const users=[...new Set(input.panelUserIds)]
      for(const userId of users){const member=await client.query('SELECT 1 FROM organisation.organisation_member WHERE organisation_id=$1 AND user_account_id=$2 AND is_active AND unassigned_at IS NULL',[orgId,userId]);if(!member.rowCount)throw new HttpError(400,'Every panelist must be an active organisation member','INVALID_PANELIST')}
      const [type,status,panelRole]=await Promise.all([lookupId(client,'INTERVIEW_TYPE',input.type),lookupId(client,'INTERVIEW_STATUS','SCHEDULED'),lookupId(client,'INTERVIEW_PANEL_ROLE','INTERVIEWER')])
      const created=await client.query<{id:string}>(`INSERT INTO jobs_applications.interview(application_id,round_number,interview_type_lookup_value_id,interview_status_lookup_value_id,scheduled_start_at,scheduled_end_at,meeting_link_or_location,created_by) VALUES ($1,$2,$3,$4,$5,$6,$7,$8) RETURNING id::text`,[applicationId,input.round,type,status,input.startAt,input.endAt,input.location??null,req.auth!.id])
      for(const userId of users) await client.query('INSERT INTO jobs_applications.interview_panelist(interview_id,user_account_id,role_in_panel_lookup_value_id,created_by) VALUES ($1,$2,$3,$4)',[created.rows[0].id,userId,panelRole,req.auth!.id])
      if(app.rows[0].status==='SHORTLISTED'){
        const [from,to]=await Promise.all([lookupId(client,'APPLICATION_STATUS','SHORTLISTED'),lookupId(client,'APPLICATION_STATUS','INTERVIEW_SCHEDULED')])
        await client.query('UPDATE jobs_applications.application SET current_status_lookup_value_id=$2,last_status_changed_at=NOW(),updated_by=$3 WHERE id=$1',[applicationId,to,req.auth!.id])
        await client.query(`INSERT INTO jobs_applications.application_status_history(application_id,from_status_lookup_value_id,to_status_lookup_value_id,changed_by_user_account_id,change_reason,created_by) VALUES ($1,$2,$3,$4,$5,$4)`,[applicationId,from,to,req.auth!.id,`Interview round ${input.round} scheduled`])
      }
      return created.rows[0].id
    })
    res.status(201).json({data:{id:interview,round:input.round,status:'SCHEDULED'}})
  } catch(error){next(error)}
})

organisationsRouter.get('/:orgId/members',async(req:AuthRequest,res,next)=>{
  try{
    const orgId=id.parse(req.params.orgId);await requireMember(req.auth!.id,orgId)
    const result=await pool.query(`SELECT m.id::text,m.user_account_id::text,ua.email,r.code AS role,m.is_primary_admin,m.can_post_jobs,m.can_manage_billing,m.assigned_at
      FROM organisation.organisation_member m JOIN administration.user_account ua ON ua.id=m.user_account_id JOIN master_data.lookup_value r ON r.id=m.member_role_lookup_value_id
      WHERE m.organisation_id=$1 AND m.is_active AND m.unassigned_at IS NULL ORDER BY m.is_primary_admin DESC,ua.email`,[orgId])
    res.json({data:result.rows})
  }catch(error){next(error)}
})

organisationsRouter.post('/:orgId/members',async(req:AuthRequest,res,next)=>{
  try{
    const orgId=id.parse(req.params.orgId),caller=await requireMember(req.auth!.id,orgId)
    if(!caller.is_primary_admin)throw new HttpError(403,'Only the organisation primary admin can manage members','ORG_ADMIN_REQUIRED')
    const input=z.object({email:z.string().email().max(254),role:z.enum(['RECRUITER','OWNER']).default('RECRUITER'),canPostJobs:z.boolean().default(false),canManageBilling:z.boolean().default(false)}).strict().parse(req.body)
    const result=await inTransaction(async(client)=>{
      const user=await client.query<{id:string}>(`SELECT id::text FROM administration.user_account WHERE email=$1 AND deleted_at IS NULL`,[input.email.toLowerCase()])
      if(!user.rows[0])throw new HttpError(404,'Create the user account before adding them to the team','TEAM_USER_NOT_FOUND')
      const role=await lookupId(client,'ORG_MEMBER_ROLE',input.role)
      const member=await client.query<{id:string}>(`INSERT INTO organisation.organisation_member(organisation_id,user_account_id,member_role_lookup_value_id,can_post_jobs,can_manage_billing,created_by)
        VALUES ($1,$2,$3,$4,$5,$6) RETURNING id::text`,[orgId,user.rows[0].id,role,input.canPostJobs,input.canManageBilling,req.auth!.id])
      return {memberId:member.rows[0].id,userId:user.rows[0].id}
    })
    res.status(201).json({data:result})
  }catch(error){next(error)}
})

organisationsRouter.patch('/:orgId/members/:memberId',async(req:AuthRequest,res,next)=>{
  try{
    const orgId=id.parse(req.params.orgId),memberId=id.parse(req.params.memberId),caller=await requireMember(req.auth!.id,orgId)
    if(!caller.is_primary_admin)throw new HttpError(403,'Only the organisation primary admin can manage members','ORG_ADMIN_REQUIRED')
    const input=z.object({active:z.boolean().optional(),canPostJobs:z.boolean().optional(),canManageBilling:z.boolean().optional(),role:z.enum(['RECRUITER','OWNER']).optional()}).strict().refine(x=>Object.keys(x).length>0).parse(req.body)
    const role=input.role?await lookupId(pool as never,'ORG_MEMBER_ROLE',input.role):null
    const result=await pool.query(`UPDATE organisation.organisation_member SET is_active=COALESCE($3,is_active),unassigned_at=CASE WHEN $3=FALSE THEN NOW() WHEN $3=TRUE THEN NULL ELSE unassigned_at END,can_post_jobs=COALESCE($4,can_post_jobs),can_manage_billing=COALESCE($5,can_manage_billing),member_role_lookup_value_id=COALESCE($6,member_role_lookup_value_id),updated_by=$7 WHERE id=$1 AND organisation_id=$2 AND is_primary_admin=FALSE RETURNING id::text`,[memberId,orgId,input.active??null,input.canPostJobs??null,input.canManageBilling??null,role,req.auth!.id])
    if(!result.rows[0])throw new HttpError(404,'Team member not found or primary admin cannot be removed','TEAM_MEMBER_NOT_FOUND')
    res.json({data:{id:result.rows[0].id}})
  }catch(error){next(error)}
})

organisationsRouter.patch('/:orgId/parent',async(req:AuthRequest,res,next)=>{
  try{
    const orgId=id.parse(req.params.orgId),caller=await requireMember(req.auth!.id,orgId)
    if(!caller.is_primary_admin)throw new HttpError(403,'Only the organisation primary admin can edit its hierarchy','ORG_ADMIN_REQUIRED')
    const parentId=z.string().regex(/^\d+$/).nullable().parse(req.body?.parentId)
    if(parentId===orgId)throw new HttpError(400,'An organisation cannot be its own parent','ORG_SELF_PARENT')
    if(parentId){
      const valid=await pool.query(`WITH RECURSIVE descendants(id) AS (SELECT id FROM organisation.organisation WHERE parent_organisation_id=$1 AND deleted_at IS NULL UNION SELECT o.id FROM organisation.organisation o JOIN descendants d ON o.parent_organisation_id=d.id WHERE o.deleted_at IS NULL) SELECT EXISTS(SELECT 1 FROM organisation.organisation WHERE id=$1 AND deleted_at IS NULL) AND NOT EXISTS(SELECT 1 FROM descendants WHERE id=$2) AS valid`,[orgId,parentId])
      if(!valid.rows[0]?.valid)throw new HttpError(400,'Parent would be invalid or create a company hierarchy cycle','ORG_HIERARCHY_CYCLE')
    }
    await pool.query('UPDATE organisation.organisation SET parent_organisation_id=$2,updated_by=$3 WHERE id=$1',[orgId,parentId,req.auth!.id])
    res.json({message:'Organisation hierarchy updated'})
  }catch(error){next(error)}
})

export { requireMember }
