import { Router } from 'express'
import { z } from 'zod'
import { pool } from '../db.js'
import { requireAuth, requireCandidate } from '../middleware/auth.js'
import type { AuthRequest } from '../types.js'
import { HttpError } from '../types.js'

export const capabilitiesRouter = Router()
capabilitiesRouter.use(requireAuth)

async function requirePlatformAdmin(userId:string) {
  const result=await pool.query(`SELECT 1 FROM administration.user_role ur
    JOIN administration.role r ON r.id=ur.role_id AND r.code='PLATFORM_ADMIN' AND r.is_active AND r.deleted_at IS NULL
    WHERE ur.user_account_id=$1 AND ur.is_active AND (ur.expires_at IS NULL OR ur.expires_at>NOW()) LIMIT 1`,[userId])
  if(!result.rowCount)throw new HttpError(403,'Platform administrator access is required','ADMIN_ACCESS_REQUIRED')
}

capabilitiesRouter.get('/me',requireCandidate,async(req:AuthRequest,res,next)=>{
  try{
    const result=await pool.query(`SELECT id::text,capability_code,status,evidence_summary,review_reason,created_at,reviewed_at
      FROM talentra_api.account_capability_request WHERE user_account_id=$1
      ORDER BY created_at DESC,id DESC`,[req.auth!.id])
    res.json({data:result.rows})
  }catch(error){next(error)}
})

capabilitiesRouter.post('/me',requireCandidate,async(req:AuthRequest,res,next)=>{
  try{
    const input=z.object({capability:z.literal('CONSULTANT'),evidenceSummary:z.string().trim().min(40).max(4000)}).strict().parse(req.body)
    const result=await pool.query<{id:string}>(`INSERT INTO talentra_api.account_capability_request(user_account_id,capability_code,evidence_summary)
      VALUES ($1,$2,$3) RETURNING id::text`,[req.auth!.id,input.capability,input.evidenceSummary])
    res.status(201).json({data:{id:result.rows[0].id,capability:input.capability,status:'PENDING'}})
  }catch(error){next(error)}
})

capabilitiesRouter.get('/admin/requests',async(req:AuthRequest,res,next)=>{
  try{
    await requirePlatformAdmin(req.auth!.id)
    const result=await pool.query(`SELECT r.id::text,r.capability_code,r.evidence_summary,r.status,r.created_at,
        ua.email,c.first_name,c.last_name
      FROM talentra_api.account_capability_request r
      JOIN administration.user_account ua ON ua.id=r.user_account_id
      LEFT JOIN profile.candidate c ON c.user_account_id=ua.id AND c.deleted_at IS NULL
      WHERE r.status='PENDING' ORDER BY r.created_at,r.id`)
    res.json({data:result.rows})
  }catch(error){next(error)}
})

capabilitiesRouter.patch('/admin/requests/:requestId',async(req:AuthRequest,res,next)=>{
  try{
    await requirePlatformAdmin(req.auth!.id)
    const requestId=z.string().regex(/^\d+$/).parse(req.params.requestId)
    const input=z.object({decision:z.enum(['APPROVED','DECLINED']),reason:z.string().trim().min(25).max(1200)}).strict().parse(req.body)
    const result=await pool.query<{done:boolean}>('SELECT talentra_api.fn_review_capability($1,$2,$3) AS done',[requestId,input.decision,input.reason])
    if(!result.rows[0].done)throw new HttpError(404,'Pending capability request not found','CAPABILITY_REQUEST_NOT_FOUND')
    res.json({data:{id:requestId,decision:input.decision}})
  }catch(error){next(error)}
})

capabilitiesRouter.get('/admin/organisations',async(req:AuthRequest,res,next)=>{
  try{
    await requirePlatformAdmin(req.auth!.id)
    const result=await pool.query(`SELECT o.id::text,o.legal_name,o.display_name,o.website_url,o.created_at,
        ua.email AS owner_email,status.code AS verification_status
      FROM organisation.organisation o
      JOIN master_data.lookup_value status ON status.id=o.verification_status_lookup_value_id
      LEFT JOIN organisation.organisation_member m ON m.organisation_id=o.id AND m.is_primary_admin AND m.is_active AND m.unassigned_at IS NULL
      LEFT JOIN administration.user_account ua ON ua.id=m.user_account_id
      WHERE status.code='PENDING' AND o.deleted_at IS NULL ORDER BY o.created_at,o.id`)
    res.json({data:result.rows})
  }catch(error){next(error)}
})

capabilitiesRouter.patch('/admin/organisations/:organisationId',async(req:AuthRequest,res,next)=>{
  try{
    await requirePlatformAdmin(req.auth!.id)
    const organisationId=z.string().regex(/^\d+$/).parse(req.params.organisationId)
    const input=z.object({decision:z.enum(['VERIFIED','REJECTED']),reason:z.string().trim().min(25).max(1200)}).strict().parse(req.body)
    const result=await pool.query<{done:boolean}>('SELECT talentra_api.fn_review_organisation($1,$2,$3) AS done',[organisationId,input.decision,input.reason])
    if(!result.rows[0].done)throw new HttpError(404,'Pending organisation verification request not found','ORG_VERIFICATION_NOT_FOUND')
    res.json({data:{organisationId,verificationStatus:input.decision}})
  }catch(error){next(error)}
})
