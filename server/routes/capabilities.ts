import { Router } from 'express'
import { z } from 'zod'
import { inTransaction, pool } from '../db.js'
import { lookupId } from '../db.js'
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
    const result=await inTransaction(async(client)=>{
      const request=await client.query<{id:string;user_account_id:string;capability_code:string}>(`UPDATE talentra_api.account_capability_request
        SET status=$2,reviewer_user_account_id=$3,review_reason=$4,reviewed_at=NOW()
        WHERE id=$1 AND status='PENDING' RETURNING id::text,user_account_id::text,capability_code`,[requestId,input.decision,req.auth!.id,input.reason])
      if(!request.rows[0])throw new HttpError(404,'Pending capability request not found','CAPABILITY_REQUEST_NOT_FOUND')
      if(input.decision==='APPROVED'){
        await client.query(`INSERT INTO administration.user_role(user_account_id,role_id,created_by)
          SELECT $1,r.id,$2 FROM administration.role r WHERE r.code=$3 AND r.deleted_at IS NULL
          AND NOT EXISTS(SELECT 1 FROM administration.user_role ur WHERE ur.user_account_id=$1 AND ur.role_id=r.id AND ur.is_active)`,
          [request.rows[0].user_account_id,req.auth!.id,request.rows[0].capability_code])
      }
      return request.rows[0]
    })
    res.json({data:{id:result.id,decision:input.decision}})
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
    await inTransaction(async(client)=>{
      const previous=await lookupId(client,'VERIFICATION_STATUS','PENDING')
      const nextStatus=await lookupId(client,'VERIFICATION_STATUS',input.decision)
      const changed=await client.query(`UPDATE organisation.organisation SET verification_status_lookup_value_id=$2,
        verified_at=CASE WHEN $3='VERIFIED' THEN NOW() ELSE NULL END,updated_by=$4
        WHERE id=$1 AND verification_status_lookup_value_id=$5 AND deleted_at IS NULL RETURNING id`,
        [organisationId,nextStatus,input.decision,req.auth!.id,previous])
      if(!changed.rowCount)throw new HttpError(404,'Pending organisation verification request not found','ORG_VERIFICATION_NOT_FOUND')
      await client.query(`INSERT INTO organisation.organisation_verification_review(organisation_id,reviewer_user_account_id,
        previous_status_lookup_value_id,new_status_lookup_value_id,review_notes,created_by,updated_by)
        VALUES ($1,$2,$3,$4,$5,$2,$2)`,[organisationId,req.auth!.id,previous,nextStatus,input.reason])
    })
    res.json({data:{organisationId,verificationStatus:input.decision}})
  }catch(error){next(error)}
})
