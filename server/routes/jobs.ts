import { Router } from 'express'
import { z } from 'zod'
import { pool } from '../db.js'
import { requireAuth, requireCandidate } from '../middleware/auth.js'
import type { AuthRequest } from '../types.js'
import { HttpError } from '../types.js'

export const jobsRouter = Router()
const idParam = z.string().regex(/^\d+$/)

jobsRouter.get('/', async (req, res, next) => {
  try {
    const search = z.string().trim().max(120).optional().parse(req.query.q)
    const location = z.string().trim().max(120).optional().parse(req.query.location)
    const mode = z.string().trim().max(32).optional().parse(req.query.mode)
    const employmentType = z.string().trim().max(32).optional().parse(req.query.type)?.toUpperCase()
    const page = z.coerce.number().int().min(1).max(10000).default(1).parse(req.query.page)
    const pageSize = z.coerce.number().int().min(1).max(50).default(20).parse(req.query.pageSize)
    const filterValues: string[] = []
    const filters = [
      'jp.deleted_at IS NULL',
      'status.code=\'PUBLISHED\'',
      '(jp.published_at IS NULL OR jp.published_at <= NOW())',
      '(jp.application_deadline IS NULL OR jp.application_deadline > NOW())',
      'jp.closed_at IS NULL',
      "o.verification_status_lookup_value_id IN (SELECT verified.id FROM master_data.lookup_value verified WHERE verified.code='VERIFIED')",
      ...(process.env.NODE_ENV === 'production' ? ["o.display_name NOT LIKE 'Synthetic Test Employer %'"] : []),
    ]
    const addFilterValue = (value: string) => { filterValues.push(value); return `$${filterValues.length}` }
    if (search) {
      const parameter = addFilterValue(`%${search}%`)
      filters.push(`(jp.title ILIKE ${parameter} OR o.display_name ILIKE ${parameter} OR jp.description ILIKE ${parameter}
        OR EXISTS (SELECT 1 FROM jobs_applications.job_required_skill js JOIN master_data.skill s ON s.id=js.skill_id AND s.deleted_at IS NULL WHERE js.job_posting_id=jp.id AND s.name ILIKE ${parameter}))`)
    }
    const needsWorkType = Boolean(location || mode)
    if (location) {
      const parameter = addFilterValue(`%${location}%`)
      filters.push(`(COALESCE(c.name, '') ILIKE ${parameter} OR (UPPER(${parameter}) LIKE '%REMOTE%' AND wt.code='REMOTE'))`)
    }
    if (mode) filters.push(`wt.code=${addFilterValue(mode.toUpperCase())}`)
    if (employmentType) filters.push(`et.code=${addFilterValue(employmentType)}`)
    const filterClause = filters.join('\n         AND ')
    const countResult = await pool.query<{ total: number }>(
      `SELECT COUNT(*)::int AS total
       FROM jobs_applications.job_posting jp
       JOIN organisation.organisation o ON o.id=jp.organisation_id AND o.deleted_at IS NULL
       JOIN master_data.lookup_value status ON status.id=jp.publishing_status_lookup_value_id
       JOIN master_data.lookup_type status_type ON status_type.id=status.lookup_type_id AND status_type.code='PUBLISHING_STATUS'
       ${employmentType ? 'JOIN master_data.employment_type et ON et.id=jp.employment_type_id' : ''}
       ${location ? 'LEFT JOIN master_data.city c ON c.id=jp.primary_city_id' : ''}
       ${needsWorkType ? `LEFT JOIN LATERAL (
         SELECT w.code FROM jobs_applications.job_work_type jwt
         JOIN master_data.work_type w ON w.id=jwt.work_type_id
         WHERE jwt.job_posting_id=jp.id ORDER BY jwt.is_primary DESC, jwt.id LIMIT 1
       ) wt ON TRUE` : ''}
       WHERE ${filterClause}`, filterValues,
    )
    const values = [...filterValues, pageSize, (page - 1) * pageSize]
    const result = await pool.query(
      `SELECT jp.id::text, jp.title, jp.summary, jp.description, jp.is_salary_disclosed,
              jp.min_salary_amount, jp.max_salary_amount, jp.salary_currency, jp.published_at,
              o.display_name AS company, c.name AS city, et.code AS employment_type,
              verification.code AS company_verification_status,
              COALESCE(wt.code, 'ON_SITE') AS work_mode,
              COALESCE((SELECT json_agg(s.name ORDER BY s.name)
                        FROM jobs_applications.job_required_skill jrs
                        JOIN master_data.skill s ON s.id=jrs.skill_id AND s.deleted_at IS NULL
                        WHERE jrs.job_posting_id=jp.id), '[]'::json) AS skills
       FROM jobs_applications.job_posting jp
       JOIN organisation.organisation o ON o.id=jp.organisation_id AND o.deleted_at IS NULL
       JOIN master_data.lookup_value verification ON verification.id=o.verification_status_lookup_value_id
       JOIN master_data.lookup_value status ON status.id=jp.publishing_status_lookup_value_id
       JOIN master_data.lookup_type status_type ON status_type.id=status.lookup_type_id AND status_type.code='PUBLISHING_STATUS'
       JOIN master_data.employment_type et ON et.id=jp.employment_type_id
       LEFT JOIN master_data.city c ON c.id=jp.primary_city_id
       LEFT JOIN LATERAL (
         SELECT w.code FROM jobs_applications.job_work_type jwt
         JOIN master_data.work_type w ON w.id=jwt.work_type_id
         WHERE jwt.job_posting_id=jp.id ORDER BY jwt.is_primary DESC, jwt.id LIMIT 1
       ) wt ON TRUE
       WHERE ${filterClause}
       ORDER BY jp.published_at DESC NULLS LAST, jp.created_at DESC, jp.id DESC
       LIMIT $${filterValues.length + 1} OFFSET $${filterValues.length + 2}`, values,
    )
    const jobs = result.rows.map((row) => {
      const currency = (row.salary_currency as string | null)?.trim()
      const salary = row.is_salary_disclosed && (row.min_salary_amount || row.max_salary_amount)
        ? `${currency ?? ''} ${row.min_salary_amount ? Number(row.min_salary_amount).toLocaleString('en-IN') : '—'} – ${row.max_salary_amount ? Number(row.max_salary_amount).toLocaleString('en-IN') : '—'}`.trim()
        : 'Not disclosed'
      const modeValue = String(row.work_mode).toUpperCase()
      const modeLabel = modeValue === 'REMOTE' ? 'Remote' : modeValue === 'HYBRID' ? 'Hybrid' : 'On-site'
      const synthetic = String(row.company).startsWith('Synthetic Test Employer ')
      return {
        id: row.id, company: row.company, role: row.title,
        location: modeLabel === 'Remote' && !row.city ? 'Remote' : `${row.city ?? 'Location not specified'}`,
        mode: modeLabel, type: String(row.employment_type).toLowerCase().replaceAll('_', '-'),
        salary, posted: row.published_at ? relativeTime(new Date(String(row.published_at))) : 'Recently',
        companyVerified: row.company_verification_status === 'VERIFIED' && !synthetic,
        synthetic,
        color: '#635bdb', mark: String(row.company).trim().charAt(0).toUpperCase(), tags: row.skills,
        description: row.description || row.summary || '',
      }
    })
    res.json({ data: jobs, page, pageSize, total: Number(countResult.rows[0]?.total ?? 0) })
  } catch (error) { next(error) }
})

jobsRouter.get('/applications', requireAuth, requireCandidate, async (req: AuthRequest, res, next) => {
  try {
    const result = await pool.query(
      `SELECT a.id::text, a.job_posting_id::text AS job_id, jp.title AS role,
              o.display_name AS company, a.applied_at, status.code AS status,
              city.name AS city, et.code AS employment_type
       FROM jobs_applications.application a
       JOIN profile.candidate c ON c.id=a.candidate_id AND c.user_account_id=$1
       JOIN jobs_applications.job_posting jp ON jp.id=a.job_posting_id
       JOIN organisation.organisation o ON o.id=jp.organisation_id
       JOIN master_data.lookup_value status ON status.id=a.current_status_lookup_value_id
       LEFT JOIN master_data.city city ON city.id=jp.primary_city_id
       JOIN master_data.employment_type et ON et.id=jp.employment_type_id
       WHERE a.deleted_at IS NULL ORDER BY a.applied_at DESC`, [req.auth!.id],
    )
    res.json({ data: result.rows.map((row) => ({
      id: row.id, jobId: row.job_id, role: row.role, company: row.company,
      status: row.status, appliedAt: row.applied_at, location: row.city ?? 'Remote',
      type: String(row.employment_type).toLowerCase().replaceAll('_', '-'),
    })) })
  } catch (error) { next(error) }
})

jobsRouter.get('/applications/:applicationId/timeline', requireAuth, requireCandidate, async (req: AuthRequest, res, next) => {
  try {
    const applicationId=idParam.parse(req.params.applicationId)
    const result=await pool.query(
      `SELECT a.id::text, jp.title AS role, o.display_name AS company,
              current_status.code AS status, history.changed_at,
              previous_status.code AS from_status, next_status.code AS to_status,
              history.change_reason AS reason
       FROM jobs_applications.application a
       JOIN profile.candidate c ON c.id=a.candidate_id AND c.user_account_id=$2
       JOIN jobs_applications.job_posting jp ON jp.id=a.job_posting_id
       JOIN organisation.organisation o ON o.id=jp.organisation_id
       JOIN master_data.lookup_value current_status ON current_status.id=a.current_status_lookup_value_id
       JOIN jobs_applications.application_status_history history ON history.application_id=a.id
       LEFT JOIN master_data.lookup_value previous_status ON previous_status.id=history.from_status_lookup_value_id
       JOIN master_data.lookup_value next_status ON next_status.id=history.to_status_lookup_value_id
       WHERE a.id=$1 AND a.deleted_at IS NULL
       ORDER BY history.changed_at ASC, history.id ASC`, [applicationId,req.auth!.id],
    )
    if(!result.rowCount)throw new HttpError(404,'Application not found','APPLICATION_NOT_FOUND')
    const interviews=await pool.query(`SELECT i.round_number AS round,type.code AS type,status.code AS status,
        i.scheduled_start_at AS starts_at,i.scheduled_end_at AS ends_at,i.meeting_link_or_location AS location
      FROM jobs_applications.interview i
      JOIN jobs_applications.application a ON a.id=i.application_id
      JOIN profile.candidate c ON c.id=a.candidate_id AND c.user_account_id=$2
      JOIN master_data.lookup_value type ON type.id=i.interview_type_lookup_value_id
      JOIN master_data.lookup_value status ON status.id=i.interview_status_lookup_value_id
      WHERE i.application_id=$1 AND a.deleted_at IS NULL ORDER BY i.scheduled_start_at`,[applicationId,req.auth!.id])
    res.json({data:{applicationId,role:result.rows[0].role,company:result.rows[0].company,status:result.rows[0].status,events:result.rows.map(({changed_at,from_status,to_status,reason})=>({changedAt:changed_at,fromStatus:from_status,toStatus:to_status,reason})),interviews:interviews.rows}})
  } catch(error){next(error)}
})

jobsRouter.patch('/applications/:applicationId/withdraw', requireAuth, requireCandidate, async (req: AuthRequest, res, next) => {
  try {
    const applicationId=idParam.parse(req.params.applicationId)
    const reason=z.object({reason:z.string().trim().max(500).optional()}).strict().parse(req.body ?? {}).reason ?? null
    const result=await pool.query(
      `WITH current AS (
         SELECT a.id,a.current_status_lookup_value_id AS from_status
         FROM jobs_applications.application a JOIN profile.candidate c ON c.id=a.candidate_id
         WHERE a.id=$1 AND c.user_account_id=$2 AND a.deleted_at IS NULL FOR UPDATE OF a
       ), withdrawn AS (
         SELECT lv.id FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id=lv.lookup_type_id
         WHERE lt.code='APPLICATION_STATUS' AND lv.code='WITHDRAWN' AND lt.deleted_at IS NULL AND lv.deleted_at IS NULL
       ), changed AS (
         UPDATE jobs_applications.application a SET current_status_lookup_value_id=withdrawn.id,last_status_changed_at=NOW(),updated_by=$2
         FROM current,withdrawn,master_data.lookup_value old_status
         WHERE a.id=current.id AND old_status.id=current.from_status
           AND old_status.code IN ('SUBMITTED','SCREENING','SHORTLISTED','INTERVIEW_SCHEDULED','INTERVIEW_COMPLETED','OFFER_EXTENDED')
         RETURNING a.id,current.from_status,withdrawn.id AS to_status
       ), history AS (
         INSERT INTO jobs_applications.application_status_history
          (application_id,from_status_lookup_value_id,to_status_lookup_value_id,changed_by_user_account_id,change_reason,created_by)
         SELECT id,from_status,to_status,$2,$3,$2 FROM changed RETURNING application_id
       ) SELECT changed.id::text FROM changed JOIN history ON history.application_id=changed.id`,[applicationId,req.auth!.id,reason],
    )
    if(!result.rowCount) throw new HttpError(409,'This application cannot be withdrawn from its current state','APPLICATION_NOT_WITHDRAWABLE')
    res.json({data:{id:result.rows[0].id,status:'WITHDRAWN'}})
  } catch(error){next(error)}
})

jobsRouter.post('/applications/:applicationId/offers/:offerId/accept', requireAuth, requireCandidate, async (req: AuthRequest, res, next) => {
  try {
    const applicationId=idParam.parse(req.params.applicationId),offerId=idParam.parse(req.params.offerId)
    const result=await pool.query(
      `WITH owned AS (
        SELECT a.id,a.current_status_lookup_value_id AS from_status,o.id AS offer_id,o.offer_status_lookup_value_id AS offer_from
        FROM jobs_applications.application a JOIN profile.candidate c ON c.id=a.candidate_id
        JOIN jobs_applications.job_offer o ON o.application_id=a.id AND o.id=$2 AND o.deleted_at IS NULL
        WHERE a.id=$1 AND c.user_account_id=$3 AND a.deleted_at IS NULL FOR UPDATE OF a,o
      ), accepted AS (
        SELECT lv.id FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id=lv.lookup_type_id
        WHERE lt.code='OFFER_STATUS' AND lv.code='ACCEPTED' LIMIT 1
      ), app_status AS (
        SELECT lv.id FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id=lv.lookup_type_id
        WHERE lt.code='APPLICATION_STATUS' AND lv.code='OFFER_ACCEPTED' LIMIT 1
      ), changed_offer AS (
        UPDATE jobs_applications.job_offer o SET offer_status_lookup_value_id=accepted.id,responded_at=NOW(),updated_by=$3
        FROM owned,accepted,master_data.lookup_value old_offer
        WHERE o.id=owned.offer_id AND old_offer.id=owned.offer_from AND old_offer.code='EXTENDED'
          AND o.offer_expiry_at>NOW() RETURNING o.application_id,owned.from_status
      ), changed_app AS (
        UPDATE jobs_applications.application a SET current_status_lookup_value_id=app_status.id,last_status_changed_at=NOW(),updated_by=$3
        FROM changed_offer,app_status,master_data.lookup_value app_old
        WHERE a.id=changed_offer.application_id AND a.current_status_lookup_value_id=changed_offer.from_status
          AND app_old.id=changed_offer.from_status AND app_old.code='OFFER_EXTENDED'
        RETURNING a.id,changed_offer.from_status,app_status.id AS to_status
      ), history AS (
        INSERT INTO jobs_applications.application_status_history(application_id,from_status_lookup_value_id,to_status_lookup_value_id,changed_by_user_account_id,change_reason,created_by)
        SELECT id,from_status,to_status,$3,'Candidate accepted offer',$3 FROM changed_app RETURNING application_id
      ) SELECT changed_app.id::text FROM changed_app JOIN history ON history.application_id=changed_app.id`,
      [applicationId,offerId,req.auth!.id],
    )
    if(!result.rowCount) throw new HttpError(409,'Offer is expired, unavailable, or cannot be accepted','OFFER_NOT_ACCEPTABLE')
    res.json({data:{applicationId,status:'OFFER_ACCEPTED'}})
  } catch(error){next(error)}
})

jobsRouter.get('/saved', requireAuth, requireCandidate, async (req: AuthRequest, res, next) => {
  try {
    const result = await pool.query(
      `SELECT target_entity_id::text AS job_id FROM profile.candidate_bookmark
       WHERE candidate_id=$1 AND target_entity_type='JOB_POSTING' AND deleted_at IS NULL
       ORDER BY created_at DESC`, [req.auth!.candidateId],
    )
    res.json({ data: result.rows.map((row) => row.job_id) })
  } catch (error) { next(error) }
})

jobsRouter.put('/:jobId/bookmark', requireAuth, requireCandidate, async (req: AuthRequest, res, next) => {
  try {
    const jobId = idParam.parse(req.params.jobId)
    const job = await pool.query(`SELECT 1 FROM jobs_applications.job_posting WHERE id=$1 AND deleted_at IS NULL`, [jobId])
    if (!job.rowCount) throw new HttpError(404, 'Job not found', 'JOB_NOT_FOUND')
    await pool.query(
      `INSERT INTO profile.candidate_bookmark (candidate_id,target_entity_type,target_entity_id,created_by)
       SELECT $1,'JOB_POSTING',$2,$3 WHERE NOT EXISTS (
         SELECT 1 FROM profile.candidate_bookmark WHERE candidate_id=$1 AND target_entity_type='JOB_POSTING'
           AND target_entity_id=$2 AND deleted_at IS NULL
       ) ON CONFLICT (candidate_id,target_entity_type,target_entity_id) WHERE deleted_at IS NULL DO NOTHING`, [req.auth!.candidateId, jobId, req.auth!.id],
    )
    res.status(204).end()
  } catch (error) { next(error) }
})

jobsRouter.delete('/:jobId/bookmark', requireAuth, requireCandidate, async (req: AuthRequest, res, next) => {
  try {
    const jobId = idParam.parse(req.params.jobId)
    await pool.query(
      `UPDATE profile.candidate_bookmark SET deleted_at=NOW(), updated_by=$3
       WHERE candidate_id=$1 AND target_entity_type='JOB_POSTING' AND target_entity_id=$2 AND deleted_at IS NULL`,
      [req.auth!.candidateId, jobId, req.auth!.id],
    )
    res.status(204).end()
  } catch (error) { next(error) }
})

jobsRouter.post('/:jobId/applications', requireAuth, requireCandidate, async (req: AuthRequest, res, next) => {
  try {
    const jobId = idParam.parse(req.params.jobId)
    const input = z.object({ coverNote: z.string().trim().max(5000).optional(), resumeId: idParam.optional() }).strict().parse(req.body ?? {})
    const result = await pool.query<{ id: string; status: string }>(
      `WITH job AS (
         SELECT jp.id FROM jobs_applications.job_posting jp
         JOIN master_data.lookup_value status ON status.id=jp.publishing_status_lookup_value_id
         JOIN master_data.lookup_type st ON st.id=status.lookup_type_id AND st.code='PUBLISHING_STATUS'
         WHERE jp.id=$1 AND jp.deleted_at IS NULL AND jp.closed_at IS NULL
           AND status.code='PUBLISHED' AND (jp.published_at IS NULL OR jp.published_at<=NOW())
           AND (jp.application_deadline IS NULL OR jp.application_deadline>NOW())
       ), candidate AS (
         SELECT id FROM profile.candidate WHERE id=$2 AND user_account_id=$3 AND deleted_at IS NULL
       ), resume AS (
         SELECT id FROM profile.candidate_resume WHERE id=$4 AND candidate_id=$2 AND is_active AND deleted_at IS NULL
       ), inserted AS (
         INSERT INTO jobs_applications.application
           (job_posting_id,candidate_id,candidate_resume_id,application_source_lookup_value_id,
            current_status_lookup_value_id,cover_note,created_by)
         SELECT job.id,candidate.id,CASE WHEN $4::bigint IS NULL THEN NULL ELSE resume.id END,
                source.id,status.id,$5,$3
         FROM job CROSS JOIN candidate
         CROSS JOIN LATERAL (
           SELECT lv.id FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id=lv.lookup_type_id
           WHERE lt.code='APPLICATION_SOURCE' AND lv.code='DIRECT' AND lv.deleted_at IS NULL AND lt.deleted_at IS NULL LIMIT 1
         ) source
         CROSS JOIN LATERAL (
           SELECT lv.id FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id=lv.lookup_type_id
           WHERE lt.code='APPLICATION_STATUS' AND lv.code='SUBMITTED' AND lv.deleted_at IS NULL AND lt.deleted_at IS NULL LIMIT 1
         ) status
         LEFT JOIN resume ON $4::bigint IS NOT NULL
         WHERE ($4::bigint IS NULL OR resume.id IS NOT NULL)
         ON CONFLICT (job_posting_id,candidate_id) WHERE deleted_at IS NULL DO NOTHING
         RETURNING id,current_status_lookup_value_id
       ), history AS (
         INSERT INTO jobs_applications.application_status_history
           (application_id,from_status_lookup_value_id,to_status_lookup_value_id,changed_by_user_account_id,change_reason,created_by)
         SELECT id,NULL,current_status_lookup_value_id,$3,'Application submitted by candidate',$3 FROM inserted
         RETURNING application_id
       ) SELECT inserted.id::text, lv.code AS status FROM inserted
         JOIN history ON history.application_id=inserted.id
         JOIN master_data.lookup_value lv ON lv.id=inserted.current_status_lookup_value_id`,
      [jobId, req.auth!.candidateId, req.auth!.id, input.resumeId ?? null, input.coverNote ?? null],
    )
    if (result.rows[0]) return res.status(201).json({ data: { id: result.rows[0].id, status: result.rows[0].status } })
    const checks = await pool.query<{ job: boolean; candidate: boolean; resume: boolean; duplicate: boolean }>(
      `SELECT EXISTS(SELECT 1 FROM jobs_applications.job_posting jp JOIN master_data.lookup_value lv ON lv.id=jp.publishing_status_lookup_value_id JOIN master_data.lookup_type lt ON lt.id=lv.lookup_type_id AND lt.code='PUBLISHING_STATUS' WHERE jp.id=$1 AND jp.deleted_at IS NULL AND jp.closed_at IS NULL AND lv.code='PUBLISHED' AND (jp.application_deadline IS NULL OR jp.application_deadline>NOW())) AS job,
        EXISTS(SELECT 1 FROM profile.candidate WHERE id=$2 AND user_account_id=$3 AND deleted_at IS NULL) AS candidate,
        ($4::bigint IS NULL OR EXISTS(SELECT 1 FROM profile.candidate_resume WHERE id=$4 AND candidate_id=$2 AND is_active AND deleted_at IS NULL)) AS resume,
        EXISTS(SELECT 1 FROM jobs_applications.application WHERE job_posting_id=$1 AND candidate_id=$2 AND deleted_at IS NULL) AS duplicate`,
      [jobId, req.auth!.candidateId, req.auth!.id, input.resumeId ?? null],
    )
    const check = checks.rows[0]
    if (!check?.job) throw new HttpError(409, 'This role is no longer accepting applications', 'JOB_CLOSED')
    if (!check.candidate) throw new HttpError(403, 'Candidate profile is unavailable', 'PROFILE_UNAVAILABLE')
    if (!check.resume) throw new HttpError(400, 'Choose a resume that belongs to your profile', 'INVALID_RESUME')
    if (check.duplicate) throw new HttpError(409, 'You have already applied to this role', 'ALREADY_APPLIED')
    throw new HttpError(400, 'Application could not be created. Check the database workflow lookups.', 'APPLICATION_FAILED')
  } catch (error) { next(error) }
})

function relativeTime(date: Date) {
  const hours = Math.max(0, Math.floor((Date.now() - date.getTime()) / 3_600_000))
  if (hours < 1) return 'Just now'
  if (hours < 24) return `${hours}h ago`
  const days = Math.floor(hours / 24)
  return `${days}d ago`
}
