import { randomBytes } from 'node:crypto'
import { Router } from 'express'
import { z } from 'zod'
import { inTransaction, lookupId, pool } from '../db.js'
import { requireAuth } from '../middleware/auth.js'
import type { AuthRequest } from '../types.js'
import { HttpError } from '../types.js'

export const notificationsRouter = Router()
notificationsRouter.use(requireAuth)

notificationsRouter.get('/preferences', async (req: AuthRequest, res, next) => {
  try {
    const result = await pool.query(`SELECT p.id::text,nt.code AS type,ch.code AS channel,p.is_enabled,f.code AS frequency
      FROM notifications.user_notification_preference p JOIN master_data.lookup_value nt ON nt.id=p.notification_type_lookup_value_id
      JOIN master_data.lookup_value ch ON ch.id=p.channel_lookup_value_id LEFT JOIN master_data.lookup_value f ON f.id=p.digest_frequency_lookup_value_id
      WHERE p.user_account_id=$1 ORDER BY nt.code,ch.code`, [req.auth!.id])
    res.json({ data: result.rows })
  } catch (error) { next(error) }
})

notificationsRouter.put('/preferences', async (req: AuthRequest, res, next) => {
  try {
    const input = z.array(z.object({ type:z.string().min(1).max(64), channel:z.string().min(1).max(64), enabled:z.boolean(), frequency:z.enum(['INSTANT','DAILY','WEEKLY']).optional() }).strict()).min(1).max(30).parse(req.body)
    if (new Set(input.map(x => `${x.type}:${x.channel}`)).size !== input.length) throw new HttpError(400,'Each type/channel pair must appear once','DUPLICATE_PREFERENCE')
    await inTransaction(async client => {
      for (const item of input) {
        const type=await lookupId(client,'NOTIFICATION_TYPE',item.type.toUpperCase()), channel=await lookupId(client,'NOTIFICATION_CHANNEL',item.channel.toUpperCase())
        const frequency=item.frequency ? await lookupId(client,'DIGEST_FREQUENCY',item.frequency) : null
        await client.query(`INSERT INTO notifications.user_notification_preference(user_account_id,notification_type_lookup_value_id,channel_lookup_value_id,is_enabled,digest_frequency_lookup_value_id,created_by)
          VALUES ($1,$2,$3,$4,$5,$1) ON CONFLICT (user_account_id,notification_type_lookup_value_id,channel_lookup_value_id) DO UPDATE SET is_enabled=EXCLUDED.is_enabled,digest_frequency_lookup_value_id=EXCLUDED.digest_frequency_lookup_value_id,updated_by=EXCLUDED.user_account_id`,[req.auth!.id,type,channel,item.enabled,frequency])
      }
    })
    res.json({message:'Notification preferences saved'})
  } catch (error) { next(error) }
})

notificationsRouter.get('/privacy', async (req: AuthRequest,res,next) => {
  try {
    const result=await pool.query(`SELECT preferred_ui_language_id::text,show_profile_to_recruiters,show_salary_expectation,allow_consultant_outreach,allow_gig_invitations,searchable_by_name FROM notifications.user_privacy_setting WHERE user_account_id=$1`,[req.auth!.id])
    res.json({data:result.rows[0]??{show_profile_to_recruiters:true,show_salary_expectation:false,allow_consultant_outreach:true,allow_gig_invitations:true,searchable_by_name:true}})
  } catch(error){next(error)}
})

notificationsRouter.patch('/privacy',async(req:AuthRequest,res,next)=>{
  try{
    const input=z.object({preferredLanguageId:z.string().regex(/^\d+$/).nullable().optional(),showProfileToRecruiters:z.boolean().optional(),showSalaryExpectation:z.boolean().optional(),allowConsultantOutreach:z.boolean().optional(),allowGigInvitations:z.boolean().optional(),searchableByName:z.boolean().optional()}).strict().refine(x=>Object.keys(x).length>0).parse(req.body)
    await pool.query(`INSERT INTO notifications.user_privacy_setting(user_account_id,preferred_ui_language_id,show_profile_to_recruiters,show_salary_expectation,allow_consultant_outreach,allow_gig_invitations,searchable_by_name,created_by)
      VALUES ($1,$2,COALESCE($3,TRUE),COALESCE($4,FALSE),COALESCE($5,TRUE),COALESCE($6,TRUE),COALESCE($7,TRUE),$1)
      ON CONFLICT (user_account_id) DO UPDATE SET
       preferred_ui_language_id=CASE WHEN $8 THEN $2 ELSE notifications.user_privacy_setting.preferred_ui_language_id END,
       show_profile_to_recruiters=COALESCE($3,notifications.user_privacy_setting.show_profile_to_recruiters),show_salary_expectation=COALESCE($4,notifications.user_privacy_setting.show_salary_expectation),
       allow_consultant_outreach=COALESCE($5,notifications.user_privacy_setting.allow_consultant_outreach),allow_gig_invitations=COALESCE($6,notifications.user_privacy_setting.allow_gig_invitations),searchable_by_name=COALESCE($7,notifications.user_privacy_setting.searchable_by_name),updated_by=$1`,
      [req.auth!.id,input.preferredLanguageId??null,input.showProfileToRecruiters??null,input.showSalaryExpectation??null,input.allowConsultantOutreach??null,input.allowGigInvitations??null,input.searchableByName??null,input.preferredLanguageId!==undefined])
    res.json({message:'Privacy settings saved'})
  }catch(error){next(error)}
})

notificationsRouter.get('/job-alerts',async(req:AuthRequest,res,next)=>{
  try{
    const result=await pool.query(`SELECT a.id::text,a.alert_name,a.keywords,a.min_salary_amount,a.salary_currency,a.is_active,a.last_sent_at,f.code AS frequency,a.city_id::text,a.work_type_id::text,a.employment_type_id::text
      FROM notifications.job_alert_preference a JOIN master_data.lookup_value f ON f.id=a.frequency_lookup_value_id WHERE a.candidate_id=$1 AND a.deleted_at IS NULL ORDER BY a.created_at DESC`,[req.auth!.candidateId])
    res.json({data:result.rows})
  }catch(error){next(error)}
})

notificationsRouter.post('/job-alerts',async(req:AuthRequest,res,next)=>{
  try{
    const input=z.object({name:z.string().trim().min(2).max(140),keywords:z.string().trim().max(300).optional(),cityId:z.string().regex(/^\d+$/).optional(),workTypeId:z.string().regex(/^\d+$/).optional(),employmentTypeId:z.string().regex(/^\d+$/).optional(),minSalary:z.number().finite().min(0).optional(),currency:z.string().regex(/^[A-Z]{3}$/).optional(),frequency:z.enum(['DAILY','WEEKLY'])}).strict().parse(req.body)
    if((input.minSalary!==undefined)!==(input.currency!==undefined))throw new HttpError(400,'Minimum salary requires currency','SALARY_CURRENCY_REQUIRED')
    const frequency=await lookupId(pool as never,'ALERT_FREQUENCY',input.frequency)
    const result=await pool.query<{id:string}>(`INSERT INTO notifications.job_alert_preference(candidate_id,alert_name,city_id,work_type_id,employment_type_id,keywords,min_salary_amount,salary_currency,frequency_lookup_value_id,created_by) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10) RETURNING id::text`,[req.auth!.candidateId,input.name,input.cityId??null,input.workTypeId??null,input.employmentTypeId??null,input.keywords??null,input.minSalary??null,input.currency??null,frequency,req.auth!.id])
    res.status(201).json({data:{id:result.rows[0].id}})
  }catch(error){next(error)}
})

notificationsRouter.get('/faqs',async(req,res,next)=>{
  try{
    const language=z.string().length(2).default('en').parse(req.query.language)
    const result=await pool.query(`SELECT f.id::text,f.question,f.answer,l.iso_code AS language FROM notifications.faq_entry f JOIN master_data.language l ON l.id=f.language_id WHERE f.is_published AND f.deleted_at IS NULL AND l.iso_code IN ($1,'en') ORDER BY CASE WHEN l.iso_code=$1 THEN 0 ELSE 1 END,f.sort_order LIMIT 100`,[language])
    res.json({data:result.rows})
  }catch(error){next(error)}
})

notificationsRouter.get('/support-tickets',async(req:AuthRequest,res,next)=>{
  try{
    const result=await pool.query(`SELECT t.id::text,t.subject,t.description,t.resolution_summary,t.created_at,t.resolved_at,s.code AS status,p.code AS priority FROM notifications.support_ticket t JOIN master_data.lookup_value s ON s.id=t.status_lookup_value_id JOIN master_data.lookup_value p ON p.id=t.priority_lookup_value_id WHERE t.reporter_user_account_id=$1 AND t.deleted_at IS NULL ORDER BY t.created_at DESC`,[req.auth!.id])
    res.json({data:result.rows})
  }catch(error){next(error)}
})

notificationsRouter.post('/support-tickets',async(req:AuthRequest,res,next)=>{
  try{
    const input=z.object({category:z.enum(['ACCOUNT','JOBS','BILLING']),priority:z.enum(['NORMAL','URGENT']).default('NORMAL'),subject:z.string().trim().min(4).max(220),description:z.string().trim().min(10).max(10000)}).strict().parse(req.body)
    const [category,priority,status]=await Promise.all([lookupId(pool as never,'SUPPORT_CATEGORY',input.category),lookupId(pool as never,'SUPPORT_PRIORITY',input.priority),lookupId(pool as never,'SUPPORT_STATUS','OPEN')])
    const result=await pool.query<{id:string}>(`INSERT INTO notifications.support_ticket(reporter_user_account_id,category_lookup_value_id,priority_lookup_value_id,status_lookup_value_id,subject,description,created_by) VALUES ($1,$2,$3,$4,$5,$6,$1) RETURNING id::text`,[req.auth!.id,category,priority,status,input.subject,input.description])
    res.status(201).json({data:{id:result.rows[0].id,status:'OPEN'}})
  }catch(error){next(error)}
})

notificationsRouter.post('/referrals',async(req:AuthRequest,res,next)=>{
  try{
    const email=z.string().email().max(254).parse(req.body?.email).toLowerCase()
    const profile=await pool.query('SELECT id FROM profile.candidate WHERE user_account_id=$1 AND deleted_at IS NULL',[req.auth!.id])
    if(!profile.rowCount)throw new HttpError(404,'Candidate profile not found','PROFILE_NOT_FOUND')
    const code=randomBytes(9).toString('base64url').toUpperCase()
    const result=await inTransaction(async client=>{
      const status=await lookupId(client,'REFERRAL_STATUS','SHARED'),event=await lookupId(client,'REFERRAL_EVENT_TYPE','SHARED')
      const row=await client.query<{id:string}>(`INSERT INTO profile.candidate_referral(referrer_user_account_id,referred_email,referral_code,referral_status_lookup_value_id) VALUES ($1,$2,$3,$4) RETURNING id::text`,[req.auth!.id,email,code,status])
      await client.query(`INSERT INTO notifications.referral_event(candidate_referral_id,event_type_lookup_value_id,event_metadata,created_by) VALUES ($1,$2,jsonb_build_object('channel','WEB'),$3)`,[row.rows[0].id,event,req.auth!.id])
      return row.rows[0].id
    })
    res.status(201).json({data:{id:result,code}})
  }catch(error){next(error)}
})

notificationsRouter.get('/community',async(_req,res,next)=>{
  try{
    const result=await pool.query(`SELECT p.id::text,p.title,p.body,p.published_at,p.author_user_account_id::text,COUNT(r.id)::int AS reactions FROM notifications.community_post p JOIN master_data.lookup_value m ON m.id=p.moderation_status_lookup_value_id LEFT JOIN notifications.community_reaction r ON r.community_post_id=p.id WHERE m.code='APPROVED' AND p.deleted_at IS NULL GROUP BY p.id ORDER BY p.is_pinned DESC,p.published_at DESC LIMIT 100`)
    res.json({data:result.rows})
  }catch(error){next(error)}
})

notificationsRouter.post('/community',async(req:AuthRequest,res,next)=>{
  try{
    const input=z.object({title:z.string().trim().max(220).optional(),body:z.string().trim().min(8).max(10000),type:z.enum(['DISCUSSION','QUESTION']).default('DISCUSSION')}).strict().parse(req.body)
    const [type,status]=await Promise.all([lookupId(pool as never,'COMMUNITY_POST_TYPE',input.type),lookupId(pool as never,'MODERATION_STATUS','PENDING')])
    const result=await pool.query<{id:string}>(`INSERT INTO notifications.community_post(author_user_account_id,post_type_lookup_value_id,title,body,moderation_status_lookup_value_id,created_by) VALUES ($1,$2,$3,$4,$5,$1) RETURNING id::text`,[req.auth!.id,type,input.title??null,input.body,status])
    res.status(201).json({data:{id:result.rows[0].id,status:'PENDING'}})
  }catch(error){next(error)}
})

notificationsRouter.post('/community/:postId/reactions',async(req:AuthRequest,res,next)=>{
  try{
    const postId=z.string().regex(/^\d+$/).parse(req.params.postId),reaction=z.enum(['LIKE','HELPFUL']).parse(req.body?.type),type=await lookupId(pool as never,'REACTION_TYPE',reaction)
    const result=await pool.query<{id:string}>(`INSERT INTO notifications.community_reaction(community_post_id,user_account_id,reaction_type_lookup_value_id) SELECT p.id,$2,$3 FROM notifications.community_post p JOIN master_data.lookup_value m ON m.id=p.moderation_status_lookup_value_id WHERE p.id=$1 AND p.deleted_at IS NULL AND m.code='APPROVED' ON CONFLICT (community_post_id,user_account_id,reaction_type_lookup_value_id) DO UPDATE SET reacted_at=NOW() RETURNING id::text`,[postId,req.auth!.id,type])
    if(!result.rows[0])throw new HttpError(404,'Published community post not found','POST_NOT_FOUND')
    res.json({data:{id:result.rows[0].id,type:reaction}})
  }catch(error){next(error)}
})
