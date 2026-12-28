import { Router } from 'express'
import { z } from 'zod'
import { inTransaction, lookupId, pool } from '../db.js'
import { requireAuth } from '../middleware/auth.js'
import type { AuthRequest } from '../types.js'
import { HttpError } from '../types.js'

export const gigsRouter=Router()
gigsRouter.use(requireAuth)
const id=z.string().regex(/^\d+$/)

async function workerFor(userId:string){
  const row=await pool.query<{id:string}>('SELECT id::text FROM gig_marketplace.gig_worker_profile WHERE user_account_id=$1 AND is_active AND deleted_at IS NULL',[userId])
  if(!row.rows[0]) throw new HttpError(404,'Create a gig worker profile first','GIG_PROFILE_NOT_FOUND')
  return row.rows[0].id
}

gigsRouter.get('/profile',async(req:AuthRequest,res,next)=>{
  try{
    const profile=await pool.query(`SELECT p.id::text,p.display_title,p.bio,p.base_city_id::text,p.default_hourly_rate,p.currency_code,p.average_rating,p.total_completed_gigs,
      COALESCE(json_agg(json_build_object('id',s.id::text,'title',s.title,'rate',s.charge_rate_amount,'currency',s.currency_code,'rateType',rt.code)) FILTER (WHERE s.id IS NOT NULL),'[]') AS services
      FROM gig_marketplace.gig_worker_profile p LEFT JOIN gig_marketplace.gig_service_offering s ON s.gig_worker_profile_id=p.id AND s.is_active AND s.deleted_at IS NULL
      LEFT JOIN master_data.lookup_value rt ON rt.id=s.rate_type_lookup_value_id
      WHERE p.user_account_id=$1 AND p.is_active AND p.deleted_at IS NULL GROUP BY p.id`,[req.auth!.id])
    res.json({data:profile.rows[0]??null})
  }catch(error){next(error)}
})

gigsRouter.put('/profile',async(req:AuthRequest,res,next)=>{
  try{
    const input=z.object({title:z.string().trim().min(2).max(160),bio:z.string().max(5000).optional(),cityId:id.optional(),hourlyRate:z.number().finite().min(0).optional(),currency:z.string().regex(/^[A-Z]{3}$/).optional()}).strict().parse(req.body)
    if((input.hourlyRate!==undefined)!==(input.currency!==undefined)) throw new HttpError(400,'Hourly rate and currency must be supplied together','RATE_CURRENCY_REQUIRED')
    const result=await pool.query<{id:string}>(
      `INSERT INTO gig_marketplace.gig_worker_profile(user_account_id,display_title,bio,base_city_id,default_hourly_rate,currency_code,availability_status_lookup_value_id,created_by)
       SELECT $1,$2,$3,$4,$5,$6,av.id,$1 FROM LATERAL (
         SELECT lv.id FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id=lv.lookup_type_id WHERE lt.code='AVAILABILITY_STATUS' AND lv.code='IMMEDIATELY' LIMIT 1
       ) av
       ON CONFLICT (user_account_id) WHERE deleted_at IS NULL DO UPDATE SET display_title=EXCLUDED.display_title,bio=EXCLUDED.bio,base_city_id=EXCLUDED.base_city_id,default_hourly_rate=EXCLUDED.default_hourly_rate,currency_code=EXCLUDED.currency_code,updated_by=EXCLUDED.user_account_id
       RETURNING id::text`,[req.auth!.id,input.title,input.bio??null,input.cityId??null,input.hourlyRate??null,input.currency??null],
    )
    if(!result.rows[0]) throw new HttpError(400,'Gig availability reference data is missing','GIG_LOOKUP_MISSING')
    res.json({data:{id:result.rows[0].id}})
  }catch(error){next(error)}
})

gigsRouter.post('/services',async(req:AuthRequest,res,next)=>{
  try{
    const workerId=await workerFor(req.auth!.id)
    const input=z.object({title:z.string().trim().min(2).max(160),description:z.string().max(5000).optional(),skillId:id.optional(),rateType:z.enum(['FIXED','HOURLY','DAILY']),rate:z.number().finite().min(0),currency:z.string().regex(/^[A-Z]{3}$/),estimatedHours:z.number().positive().optional()}).strict().parse(req.body)
    const rateType=await lookupId(pool as never,'RATE_TYPE',input.rateType)
    const result=await pool.query<{id:string}>(`INSERT INTO gig_marketplace.gig_service_offering(gig_worker_profile_id,skill_id,title,description,rate_type_lookup_value_id,charge_rate_amount,currency_code,estimated_duration_hours,created_by) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9) RETURNING id::text`,[workerId,input.skillId??null,input.title,input.description??null,rateType,input.rate,input.currency,input.estimatedHours??null,req.auth!.id])
    res.status(201).json({data:{id:result.rows[0].id}})
  }catch(error){next(error)}
})

gigsRouter.post('/requests',async(req:AuthRequest,res,next)=>{
  try{
    const input=z.object({title:z.string().trim().min(2).max(180),description:z.string().trim().min(10),workTypeId:id,cityId:id.optional(),startAt:z.iso.datetime(),endAt:z.iso.datetime(),pricingModel:z.enum(['FIXED','HOURLY','DAILY']),minBudget:z.number().finite().min(0).optional(),maxBudget:z.number().finite().min(0).optional(),currency:z.string().regex(/^[A-Z]{3}$/),skillIds:z.array(id).max(40).default([])}).strict().parse(req.body)
    if(new Date(input.endAt)<new Date(input.startAt)) throw new HttpError(400,'Gig end must not be before start','INVALID_GIG_WINDOW')
    if(input.minBudget!==undefined&&input.maxBudget!==undefined&&input.maxBudget<input.minBudget) throw new HttpError(400,'Maximum budget must be at least minimum budget','INVALID_BUDGET_RANGE')
    const request=await inTransaction(async(client)=>{
      const [model,status]=await Promise.all([lookupId(client,'PRICING_MODEL',input.pricingModel),lookupId(client,'GIG_STATUS','OPEN')])
      const row=await client.query<{id:string}>(`INSERT INTO gig_marketplace.gig_request(requester_user_account_id,title,description,work_type_id,city_id,start_window_at,end_window_at,pricing_model_lookup_value_id,budget_min_amount,budget_max_amount,currency_code,status_lookup_value_id,created_by) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$1) RETURNING id::text`,[req.auth!.id,input.title,input.description,input.workTypeId,input.cityId??null,input.startAt,input.endAt,model,input.minBudget??null,input.maxBudget??null,input.currency,status])
      for(const skill of new Set(input.skillIds)) await client.query('INSERT INTO gig_marketplace.gig_request_skill(gig_request_id,skill_id,created_by) VALUES ($1,$2,$3)',[row.rows[0].id,skill,req.auth!.id])
      return row.rows[0].id
    })
    res.status(201).json({data:{id:request,status:'OPEN'}})
  }catch(error){next(error)}
})

gigsRouter.get('/requests',async(_req,res,next)=>{
  try{
    const result=await pool.query(`SELECT r.id::text,r.title,r.description,r.start_window_at,r.end_window_at,r.budget_min_amount,r.budget_max_amount,r.currency_code,city.name AS city,model.code AS pricing_model
      FROM gig_marketplace.gig_request r JOIN master_data.lookup_value status ON status.id=r.status_lookup_value_id LEFT JOIN master_data.lookup_value model ON model.id=r.pricing_model_lookup_value_id LEFT JOIN master_data.city city ON city.id=r.city_id
      WHERE status.code='OPEN' AND r.deleted_at IS NULL AND r.end_window_at>=NOW() ORDER BY r.created_at DESC LIMIT 100`)
    res.json({data:result.rows})
  }catch(error){next(error)}
})

gigsRouter.post('/requests/:requestId/applications',async(req:AuthRequest,res,next)=>{
  try{
    const requestId=id.parse(req.params.requestId),workerId=await workerFor(req.auth!.id)
    const input=z.object({rate:z.number().finite().min(0),currency:z.string().regex(/^[A-Z]{3}$/),note:z.string().max(3000).optional()}).strict().parse(req.body)
    const submitted=await lookupId(pool as never,'GIG_APPLICATION_STATUS','SUBMITTED')
    const result=await pool.query<{id:string}>(`INSERT INTO gig_marketplace.gig_application(gig_request_id,gig_worker_profile_id,proposed_rate_amount,currency_code,proposal_note,status_lookup_value_id,created_by)
      SELECT r.id,$2,$3,$4,$5,$6,$7 FROM gig_marketplace.gig_request r JOIN master_data.lookup_value st ON st.id=r.status_lookup_value_id
      WHERE r.id=$1 AND r.deleted_at IS NULL AND r.end_window_at>NOW() AND st.code='OPEN'
      ON CONFLICT DO NOTHING RETURNING id::text`,[requestId,workerId,input.rate,input.currency,input.note??null,submitted,req.auth!.id])
    if(!result.rows[0]) throw new HttpError(409,'Gig request is closed or you have already applied','GIG_APPLICATION_UNAVAILABLE')
    res.status(201).json({data:{id:result.rows[0].id,status:'SUBMITTED'}})
  }catch(error){next(error)}
})

gigsRouter.patch('/applications/:applicationId/decision',async(req:AuthRequest,res,next)=>{
  try{
    const applicationId=id.parse(req.params.applicationId),decision=z.enum(['ACCEPTED','REJECTED']).parse(req.body?.decision)
    const result=await inTransaction(async(client)=>{
      const app=await client.query<{id:string;worker_id:string;request_id:string;request_status:string}>(`SELECT ga.id::text,ga.gig_worker_profile_id::text AS worker_id,ga.gig_request_id::text AS request_id,request_status.code AS request_status FROM gig_marketplace.gig_application ga JOIN gig_marketplace.gig_request gr ON gr.id=ga.gig_request_id JOIN master_data.lookup_value request_status ON request_status.id=gr.status_lookup_value_id WHERE ga.id=$1 AND gr.requester_user_account_id=$2 FOR UPDATE OF ga,gr`,[applicationId,req.auth!.id])
      if(!app.rows[0]) throw new HttpError(404,'Gig application not found','GIG_APPLICATION_NOT_FOUND')
      if(decision==='ACCEPTED'&&app.rows[0].request_status!=='OPEN') throw new HttpError(409,'This gig request already has an assignment','GIG_REQUEST_ALREADY_ASSIGNED')
      const next=await lookupId(client,'GIG_APPLICATION_STATUS',decision)
      const updated=await client.query(`UPDATE gig_marketplace.gig_application SET status_lookup_value_id=$2,updated_by=$3 WHERE id=$1 AND status_lookup_value_id=(SELECT lv.id FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id=lv.lookup_type_id WHERE lt.code='GIG_APPLICATION_STATUS' AND lv.code='SUBMITTED')`,[applicationId,next,req.auth!.id])
      if(!updated.rowCount) throw new HttpError(409,'This application already has a decision','GIG_APPLICATION_DECIDED')
      if(decision==='ACCEPTED'){
        await client.query('SELECT id FROM gig_marketplace.gig_worker_profile WHERE id=$1 FOR UPDATE',[app.rows[0].worker_id])
        const overlap=await client.query(`SELECT 1 FROM gig_marketplace.gig_assignment existing JOIN gig_marketplace.gig_request requested ON requested.id=$2
          JOIN master_data.lookup_value status ON status.id=existing.assignment_status_lookup_value_id
          WHERE existing.gig_worker_profile_id=$1 AND existing.deleted_at IS NULL AND status.code='ACTIVE'
            AND existing.agreed_start_at<requested.end_window_at AND existing.agreed_end_at>requested.start_window_at LIMIT 1`,[app.rows[0].worker_id,app.rows[0].request_id])
        if(overlap.rowCount) throw new HttpError(409,'Worker already has an overlapping active assignment','GIG_ASSIGNMENT_OVERLAP')
        const active=await lookupId(client,'GIG_ASSIGNMENT_STATUS','ACTIVE')
        const assignment=await client.query<{id:string}>(
          `INSERT INTO gig_marketplace.gig_assignment(gig_request_id,gig_application_id,gig_worker_profile_id,agreed_rate_amount,currency_code,agreed_start_at,agreed_end_at,assignment_status_lookup_value_id,created_by)
           SELECT r.id,a.id,a.gig_worker_profile_id,a.proposed_rate_amount,a.currency_code,r.start_window_at,r.end_window_at,$2,$3
           FROM gig_marketplace.gig_application a JOIN gig_marketplace.gig_request r ON r.id=a.gig_request_id
           WHERE a.id=$1 RETURNING id::text`,[applicationId,active,req.auth!.id],
        )
        const inProgress=await lookupId(client,'GIG_STATUS','IN_PROGRESS')
        await client.query('UPDATE gig_marketplace.gig_request SET status_lookup_value_id=$2,updated_by=$3 WHERE id=$1',[app.rows[0].request_id,inProgress,req.auth!.id])
        return {requestId:app.rows[0].request_id,workerId:app.rows[0].worker_id,assignmentId:assignment.rows[0].id}
      }
      return {requestId:app.rows[0].request_id,workerId:app.rows[0].worker_id,assignmentId:''}
    })
    if(decision==='ACCEPTED') res.json({data:{applicationId,status:decision,workerId:result.workerId,assignmentId:result.assignmentId}})
    else res.json({data:{applicationId,status:decision}})
  }catch(error){next(error)}
})

gigsRouter.get('/earnings',async(req:AuthRequest,res,next)=>{
  try{
    const workerId=await workerFor(req.auth!.id)
    const result=await pool.query(`SELECT external_payout_ref,gross_amount,platform_fee_amount,net_amount,currency_code,reconciled_at,status.code AS settlement_status
      FROM gig_marketplace.gig_earning_reference e JOIN master_data.lookup_value status ON status.id=e.settlement_status_lookup_value_id
      WHERE e.gig_worker_profile_id=$1 ORDER BY e.created_at DESC`,[workerId])
    res.json({data:result.rows})
  }catch(error){next(error)}
})

gigsRouter.put('/workers/:workerId/lists/:type',async(req:AuthRequest,res,next)=>{
  try{
    const workerId=id.parse(req.params.workerId),typeCode=z.enum(['FAVOURITE','BLACKLIST']).parse(z.string().parse(req.params.type).toUpperCase())
    const input=z.object({active:z.boolean(),reason:z.string().max(400).optional()}).strict().parse(req.body)
    const type=await lookupId(pool as never,'GIG_LIST_TYPE',typeCode)
    const worker=await pool.query('SELECT 1 FROM gig_marketplace.gig_worker_profile WHERE id=$1 AND user_account_id<>$2 AND is_active AND deleted_at IS NULL',[workerId,req.auth!.id])
    if(!worker.rowCount)throw new HttpError(404,'Gig worker not found','GIG_WORKER_NOT_FOUND')
    const result=await pool.query(`INSERT INTO gig_marketplace.gig_preference_list(owner_user_account_id,gig_worker_profile_id,list_type_lookup_value_id,reason,is_active,created_by)
      VALUES ($1,$2,$3,$4,$5,$1) ON CONFLICT (owner_user_account_id,gig_worker_profile_id) DO UPDATE SET list_type_lookup_value_id=EXCLUDED.list_type_lookup_value_id,reason=EXCLUDED.reason,is_active=EXCLUDED.is_active,updated_by=EXCLUDED.owner_user_account_id RETURNING id::text`,[req.auth!.id,workerId,type,input.reason??null,input.active])
    res.json({data:{id:result.rows[0].id,type:typeCode,active:input.active}})
  }catch(error){next(error)}
})

gigsRouter.post('/workers/availability',async(req:AuthRequest,res,next)=>{
  try{
    const workerId=await workerFor(req.auth!.id),input=z.object({from:z.iso.datetime(),until:z.iso.datetime(),notes:z.string().max(300).optional()}).strict().parse(req.body)
    if(new Date(input.until)<=new Date(input.from))throw new HttpError(400,'Availability end must be after start','INVALID_AVAILABILITY_WINDOW')
    const available=await lookupId(pool as never,'AVAILABILITY_TYPE','AVAILABLE')
    const overlap=await pool.query(`SELECT 1 FROM gig_marketplace.gig_worker_availability WHERE gig_worker_profile_id=$1 AND available_from<$3 AND available_until>$2 LIMIT 1`,[workerId,input.from,input.until])
    if(overlap.rowCount)throw new HttpError(409,'Availability windows cannot overlap','AVAILABILITY_OVERLAP')
    const result=await pool.query<{id:string}>(`INSERT INTO gig_marketplace.gig_worker_availability(gig_worker_profile_id,available_from,available_until,availability_type_lookup_value_id,notes,created_by) VALUES ($1,$2,$3,$4,$5,$6) RETURNING id::text`,[workerId,input.from,input.until,available,input.notes??null,req.auth!.id])
    res.status(201).json({data:{id:result.rows[0].id}})
  }catch(error){next(error)}
})

gigsRouter.post('/assignments/:assignmentId/ratings',async(req:AuthRequest,res,next)=>{
  try{
    const assignmentId=id.parse(req.params.assignmentId),input=z.object({score:z.number().min(1).max(5),comment:z.string().max(3000).optional()}).strict().parse(req.body)
    const result=await pool.query<{id:string}>(`INSERT INTO gig_marketplace.gig_rating(gig_assignment_id,rater_user_account_id,ratee_user_account_id,score,review_comment,created_by)
      SELECT ga.id,$2,p.user_account_id,$3,$4,$2 FROM gig_marketplace.gig_assignment ga JOIN gig_marketplace.gig_worker_profile p ON p.id=ga.gig_worker_profile_id
      JOIN master_data.lookup_value status ON status.id=ga.assignment_status_lookup_value_id
      JOIN gig_marketplace.gig_request rq ON rq.id=ga.gig_request_id
      WHERE ga.id=$1 AND ga.completed_at IS NOT NULL AND rq.requester_user_account_id=$2 AND p.user_account_id<>$2
      RETURNING id::text`,[assignmentId,req.auth!.id,input.score,input.comment??null])
    if(!result.rows[0]) throw new HttpError(409,'Only the requester can rate a completed assignment','GIG_NOT_RATEABLE')
    res.status(201).json({data:{id:result.rows[0].id,score:input.score}})
  }catch(error){next(error)}
})
