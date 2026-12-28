import {useEffect,useState} from 'react'
import {ArrowRight,Building2,Check,Plus,RefreshCw,ShieldCheck} from 'lucide-react'
import {hiringRepository,type Applicant,type HiringJob,type HiringMeta,type Organisation,type TeamMember} from './services/hiringRepository'

const nextStages:Record<string,string[]>={
  SUBMITTED:['SCREENING','SHORTLISTED','REJECTED'],
  SCREENING:['SHORTLISTED','REJECTED'],
  SHORTLISTED:['INTERVIEW_SCHEDULED','REJECTED'],
  INTERVIEW_SCHEDULED:['INTERVIEW_SCHEDULED','INTERVIEW_COMPLETED','REJECTED'],
  INTERVIEW_COMPLETED:['REJECTED'],
}

export function HiringWorkspace({onSignIn,refreshKey}:{onSignIn:()=>void;refreshKey:number}){
  const [meta,setMeta]=useState<HiringMeta|null>(null)
  const [organisations,setOrganisations]=useState<Organisation[]>([])
  const [organisationId,setOrganisationId]=useState('')
  const [jobs,setJobs]=useState<HiringJob[]>([])
  const [jobId,setJobId]=useState('')
  const [applicants,setApplicants]=useState<Applicant[]>([])
  const [members,setMembers]=useState<TeamMember[]>([])
  const [memberEmail,setMemberEmail]=useState('')
  const [canMemberPost,setCanMemberPost]=useState(false)
  const [busy,setBusy]=useState(false)
  const [message,setMessage]=useState('')
  const [legalName,setLegalName]=useState('')
  const [displayName,setDisplayName]=useState('')
  const [websiteUrl,setWebsiteUrl]=useState('')
  const [address,setAddress]=useState('')
  const [cityId,setCityId]=useState('')
  const [industryId,setIndustryId]=useState('')
  const [orgType,setOrgType]=useState('COMPANY')
  const [jobTitle,setJobTitle]=useState('')
  const [jobDescription,setJobDescription]=useState('')
  const [jobRoleId,setJobRoleId]=useState('')
  const [employmentTypeId,setEmploymentTypeId]=useState('')
  const [workTypeId,setWorkTypeId]=useState('')
  const [stage,setStage]=useState<Record<string,string>>({})
  const [reason,setReason]=useState<Record<string,string>>({})
  const [reasonCode,setReasonCode]=useState<Record<string,string>>({})
  const [interviewStart,setInterviewStart]=useState<Record<string,string>>({})
  const [interviewEnd,setInterviewEnd]=useState<Record<string,string>>({})
  const [interviewType,setInterviewType]=useState<Record<string,string>>({})
  const [interviewLocation,setInterviewLocation]=useState<Record<string,string>>({})
  const [panelMember,setPanelMember]=useState<Record<string,string>>({})

  const load=async()=>{
    setBusy(true);setMessage('')
    try{
      if(localStorage.getItem('talentra.demoToken')){
        const lookups:HiringMeta={organisationTypes:[{code:'COMPANY',label:'Company'}],industries:[{id:'demo-industry',name:'Technology'}],cities:[{id:'demo-city',name:'Bengaluru'}],jobRoles:[{id:'demo-role',name:'Product & Design'}],employmentTypes:[{id:'demo-employment',name:'Full-time'}],workTypes:[{id:'demo-work',name:'Hybrid'}],skills:[{id:'demo-skill',name:'Product design'}]}
        const orgs:Organisation[]=[{id:'demo-org',legal_name:'Northstar Labs Private Limited',display_name:'Northstar Labs',verification_status:'VERIFIED',is_primary_admin:true,can_post_jobs:true,can_manage_billing:true}]
        setMeta(lookups);setOrganisations(orgs);setOrganisationId('demo-org')
        setJobs([{id:'demo-job-1',title:'Senior Product Designer',reference_code:'TAL-1042',status:'PUBLISHED',application_count:18},{id:'demo-job-2',title:'Frontend Engineer',reference_code:'TAL-1048',status:'DRAFT',application_count:0},{id:'demo-job-3',title:'Product Marketing Lead',reference_code:'TAL-1051',status:'PUBLISHED',application_count:7}])
        setMembers([{id:'demo-member-1',user_account_id:'demo-employer',email:'company@talentra.demo',role:'OWNER',is_primary_admin:true,can_post_jobs:true,can_manage_billing:true},{id:'demo-member-2',user_account_id:'demo-recruiter',email:'recruiter@talentra.demo',role:'RECRUITER',is_primary_admin:false,can_post_jobs:true,can_manage_billing:false}])
        setCityId('demo-city');setIndustryId('demo-industry');setOrgType('COMPANY');setJobRoleId('demo-role');setEmploymentTypeId('demo-employment');setWorkTypeId('demo-work')
        return
      }
      const [lookups,orgs]=await Promise.all([hiringRepository.meta(),hiringRepository.organisations()])
      setMeta(lookups);setOrganisations(orgs)
      setOrganisationId((current)=>orgs.some((org)=>org.id===current)?current:orgs[0]?.id??'')
      if(lookups.cities[0])setCityId((current)=>current||lookups.cities[0].id)
      if(lookups.industries[0])setIndustryId((current)=>current||lookups.industries[0].id)
      if(lookups.organisationTypes[0])setOrgType((current)=>current||lookups.organisationTypes[0].code)
      if(lookups.jobRoles[0])setJobRoleId((current)=>current||lookups.jobRoles[0].id)
      if(lookups.employmentTypes[0])setEmploymentTypeId((current)=>current||lookups.employmentTypes[0].id)
      if(lookups.workTypes[0])setWorkTypeId((current)=>current||lookups.workTypes[0].id)
    }catch(error){setMessage(error instanceof Error?error.message:'Could not load employer workspace.')}
    finally{setBusy(false)}
  }
  useEffect(()=>{if(localStorage.getItem('talentra.accessToken'))void load();else {setMeta(null);setOrganisations([]);setJobs([]);setMembers([]);setApplicants([]);setOrganisationId('');setJobId('')}},[refreshKey])
  useEffect(()=>{if(!organisationId)return;setJobId('');setApplicants([]);if(localStorage.getItem('talentra.demoToken')){setJobs([{id:'demo-job-1',title:'Senior Product Designer',reference_code:'TAL-1042',status:'PUBLISHED',application_count:18},{id:'demo-job-2',title:'Frontend Engineer',reference_code:'TAL-1048',status:'DRAFT',application_count:0},{id:'demo-job-3',title:'Product Marketing Lead',reference_code:'TAL-1051',status:'PUBLISHED',application_count:7}]);setMembers([{id:'demo-member-1',user_account_id:'demo-employer',email:'company@talentra.demo',role:'OWNER',is_primary_admin:true,can_post_jobs:true,can_manage_billing:true},{id:'demo-member-2',user_account_id:'demo-recruiter',email:'recruiter@talentra.demo',role:'RECRUITER',is_primary_admin:false,can_post_jobs:true,can_manage_billing:false}]);return}void hiringRepository.jobs(organisationId).then(setJobs).catch((error)=>setMessage(error instanceof Error?error.message:'Could not load jobs.'));void hiringRepository.members(organisationId).then(setMembers).catch((error)=>setMessage(error instanceof Error?error.message:'Could not load team.'))},[organisationId])
  useEffect(()=>{if(!organisationId||!jobId)return;if(localStorage.getItem('talentra.demoToken')){setApplicants([{id:'demo-applicant-1',candidate_id:'demo-candidate-1',first_name:'Maya',last_name:'Kapoor',headline:'Senior Product Designer',total_experience_months:84,status:'INTERVIEW_SCHEDULED',applied_at:'2026-12-24T09:00:00Z',cover_note:'Strong portfolio across B2B collaboration tools and design systems.',interview_rounds:1},{id:'demo-applicant-2',candidate_id:'demo-candidate-2',first_name:'Arjun',last_name:'Mehta',headline:'Product Designer',total_experience_months:60,status:'SHORTLISTED',applied_at:'2026-12-26T11:30:00Z',cover_note:'Interested in building thoughtful fintech experiences.',interview_rounds:0}]);return}void hiringRepository.applicants(organisationId,jobId).then(setApplicants).catch((error)=>setMessage(error instanceof Error?error.message:'Could not load applicants.'))},[organisationId,jobId])

  const createOrganisation=async(event:React.FormEvent<HTMLFormElement>)=>{
    event.preventDefault();if(!meta)return;setBusy(true);setMessage('')
    try{const created=await hiringRepository.createOrganisation({legalName,displayName,organisationType:orgType,industryId,websiteUrl:websiteUrl||undefined,cityId,addressLine1:address});setMessage(`Organisation created. Verification status: ${created.verificationStatus}. Job publishing unlocks after platform verification.`);await load()}
    catch(error){setMessage(error instanceof Error?error.message:'Could not register organisation.')}
    finally{setBusy(false)}
  }
  const createJob=async(event:React.FormEvent<HTMLFormElement>)=>{
    event.preventDefault();if(!organisationId)return;setBusy(true);setMessage('')
    try{const created=await hiringRepository.createJob(organisationId,{title:jobTitle,referenceCode:`TAL-${Date.now()}`,jobRoleId,industryId,employmentTypeId,cityId,workTypeId,summary:jobDescription.slice(0,480),description:jobDescription,requiredSkillIds:[],disclosed:false,openToConsultants:false});setMessage('Draft saved. Verify the employer before publishing it.');setJobTitle('');setJobDescription('');setJobId(created.id);setJobs(await hiringRepository.jobs(organisationId))}
    catch(error){setMessage(error instanceof Error?error.message:'Could not save job draft.')}
    finally{setBusy(false)}
  }
  const publish=async(job:HiringJob)=>{
    if(!organisationId)return;setBusy(true);setMessage('')
    try{await hiringRepository.publish(organisationId,job.id,job.status!=='PUBLISHED');setJobs(await hiringRepository.jobs(organisationId));setMessage(job.status==='PUBLISHED'?'Job closed.':'Job published.')}
    catch(error){setMessage(error instanceof Error?error.message:'Could not update job.')}
    finally{setBusy(false)}
  }
  const updateStage=async(applicant:Applicant)=>{
    if(!organisationId)return
    const next=stage[applicant.id]
    if(!next){setMessage('Choose a next stage first.');return}
    setBusy(true);setMessage('')
    try{
      if(next==='INTERVIEW_SCHEDULED'){
        const starts=interviewStart[applicant.id],ends=interviewEnd[applicant.id],panel=panelMember[applicant.id]
        if(!starts||!ends||!panel){setMessage('Add an interview time and an active team interviewer.');return}
        await hiringRepository.scheduleInterview(organisationId,applicant.id,{round:(applicant.interview_rounds??0)+1,type:interviewType[applicant.id]??'VIDEO',startAt:new Date(starts).toISOString(),endAt:new Date(ends).toISOString(),location:interviewLocation[applicant.id]||undefined,panelUserIds:[panel]})
        setApplicants(await hiringRepository.applicants(organisationId,jobId));setMessage('Interview scheduled. Its time and details are visible in the candidate timeline.');return
      }
      await hiringRepository.updateApplicant(organisationId,applicant.id,{status:next,reason:reason[applicant.id]??'',...(next==='REJECTED'?{reasonCode:reasonCode[applicant.id]}:{})})
      setApplicants(await hiringRepository.applicants(organisationId,jobId));setMessage('Stage updated. The candidate can see the status and your explanation in their application timeline.')
    }
    catch(error){setMessage(error instanceof Error?error.message:'Could not update candidate stage.')}
    finally{setBusy(false)}
  }
  const inviteMember=async(event:React.FormEvent<HTMLFormElement>)=>{
    event.preventDefault();if(!organisationId)return;setBusy(true);setMessage('')
    try{await hiringRepository.addMember(organisationId,memberEmail,canMemberPost);setMembers(await hiringRepository.members(organisationId));setMemberEmail('');setMessage('Recruiter added to the organisation. They must already have a verified Talentra account.')}
    catch(error){setMessage(error instanceof Error?error.message:'Could not add recruiter.')}
    finally{setBusy(false)}
  }

  if(!localStorage.getItem('talentra.accessToken'))return <section className="hiring-empty"><Building2 size={28}/><h2>Build a trusted hiring workspace.</h2><p>Register your organisation, verify it, post roles, and keep every applicant informed from one pipeline.</p><button className="apply-button" onClick={onSignIn}>Sign in or create an account <ArrowRight size={15}/></button></section>
  const organisation=organisations.find((item)=>item.id===organisationId)
  return <section className="hiring-workspace">
    <div className="hiring-heading"><div><div className="eyebrow results-eyebrow">EMPLOYER WORKSPACE</div><h2>Hire with clear signals.</h2><p>Verified organisations can publish. Applicants see every stage and its explanation.</p></div><button className="icon-button" onClick={()=>void load()} aria-label="Refresh hiring workspace"><RefreshCw size={16}/></button></div>
    {message&&<div className="hiring-message">{message}</div>}
    {!meta&&<p>{busy?'Loading organisation details…':'Organisation metadata is unavailable.'}</p>}
    {meta&&organisations.length===0&&<form className="hiring-form" onSubmit={createOrganisation}><h3>Register your organisation</h3><p>Employer accounts begin in pending review. Only approved organisations can publish jobs.</p><label>Legal name<input required minLength={2} maxLength={200} value={legalName} onChange={(event)=>setLegalName(event.target.value)}/></label><label>Public company name<input required minLength={2} maxLength={160} value={displayName} onChange={(event)=>setDisplayName(event.target.value)}/></label><div className="hiring-form-row"><label>Organisation type<select value={orgType} onChange={(event)=>setOrgType(event.target.value)}>{meta.organisationTypes.map((item)=><option value={item.code} key={item.code}>{item.label}</option>)}</select></label><label>Industry<select value={industryId} onChange={(event)=>setIndustryId(event.target.value)}>{meta.industries.map((item)=><option value={item.id} key={item.id}>{item.name}</option>)}</select></label></div><label>Website (optional)<input type="url" value={websiteUrl} onChange={(event)=>setWebsiteUrl(event.target.value)} placeholder="https://company.example"/></label><div className="hiring-form-row"><label>Primary city<select value={cityId} onChange={(event)=>setCityId(event.target.value)}>{meta.cities.map((item)=><option value={item.id} key={item.id}>{item.name}</option>)}</select></label><label>Address<input required minLength={3} maxLength={200} value={address} onChange={(event)=>setAddress(event.target.value)}/></label></div><button className="apply-button" disabled={busy}>{busy?'Submitting…':'Submit for verification'} <ArrowRight size={15}/></button></form>}
    {meta&&organisation&&<><div className="organisation-banner"><div className="company-mark">{organisation.display_name[0]?.toUpperCase()}</div><div><strong>{organisation.display_name}</strong><span>Employer verification: {organisation.verification_status.toLowerCase()}</span></div>{organisations.length>1&&<select value={organisationId} onChange={(event)=>setOrganisationId(event.target.value)} aria-label="Choose organisation">{organisations.map((item)=><option key={item.id} value={item.id}>{item.display_name}</option>)}</select>}<span className={`verification-pill ${organisation.verification_status==='VERIFIED'?'approved':'pending'}`}>{organisation.verification_status==='VERIFIED'?<ShieldCheck size={13}/>:null}{organisation.verification_status}</span></div>
      <section className="hiring-panel team-panel"><div className="hiring-applicants-head"><h3>Recruiting team <span>{members.length}</span></h3>{organisation.is_primary_admin&&<form className="team-invite" onSubmit={inviteMember}><input required type="email" value={memberEmail} onChange={(event)=>setMemberEmail(event.target.value)} placeholder="Existing user email"/><label><input type="checkbox" checked={canMemberPost} onChange={(event)=>setCanMemberPost(event.target.checked)}/> Can post jobs</label><button className="publish-button" disabled={busy}>Add recruiter</button></form>}</div><div className="team-list">{members.map((member)=><div key={member.id}><span><strong>{member.email}</strong><small>{member.is_primary_admin?'Owner':member.role.toLowerCase().replace(/_/g,' ')}{member.can_post_jobs?' · Can post jobs':''}</small></span>{member.is_primary_admin&&<span className="application-status">Owner</span>}</div>)}</div><p className="activity-footnote">Team members are existing, email-verified Talentra accounts. Access follows this organisation's membership and job permissions.</p></section>
      <div className="hiring-columns"><section className="hiring-panel"><h3>Your jobs <span>{jobs.length}</span></h3><div className="hiring-job-list">{jobs.map((job)=><button className={`hiring-job ${jobId===job.id?'selected':''}`} key={job.id} onClick={()=>setJobId(job.id)}><span><strong>{job.title}</strong><small>{job.application_count} applicants · {job.reference_code}</small></span><span className="application-status">{job.status}</span></button>)}</div><form className="hiring-form compact" onSubmit={createJob}><h3><Plus size={15}/> Create a job draft</h3><label>Job title<input required minLength={3} maxLength={180} value={jobTitle} onChange={(event)=>setJobTitle(event.target.value)}/></label><label>Role description<textarea required minLength={10} maxLength={20000} rows={4} value={jobDescription} onChange={(event)=>setJobDescription(event.target.value)}/></label><div className="hiring-form-row"><label>Job family<select value={jobRoleId} onChange={(event)=>setJobRoleId(event.target.value)}>{meta.jobRoles.map((item)=><option key={item.id} value={item.id}>{item.name}</option>)}</select></label><label>Employment<select value={employmentTypeId} onChange={(event)=>setEmploymentTypeId(event.target.value)}>{meta.employmentTypes.map((item)=><option key={item.id} value={item.id}>{item.name}</option>)}</select></label></div><div className="hiring-form-row"><label>Work mode<select value={workTypeId} onChange={(event)=>setWorkTypeId(event.target.value)}>{meta.workTypes.map((item)=><option key={item.id} value={item.id}>{item.name}</option>)}</select></label><label>City<select value={cityId} onChange={(event)=>setCityId(event.target.value)}>{meta.cities.map((item)=><option key={item.id} value={item.id}>{item.name}</option>)}</select></label></div><button className="apply-button" disabled={busy}>{busy?'Saving…':'Save draft'} <ArrowRight size={15}/></button></form></section>
      <section className="hiring-panel"><div className="hiring-applicants-head"><h3>Applicants {jobId&&jobs.find((item)=>item.id===jobId)?.title?`· ${jobs.find((item)=>item.id===jobId)?.title}`:''}</h3>{jobId&&<button className="publish-button" disabled={busy||!organisation.is_primary_admin&&!organisation.can_post_jobs} onClick={()=>void publish(jobs.find((item)=>item.id===jobId)!)}>{jobs.find((item)=>item.id===jobId)?.status==='PUBLISHED'?'Close job':'Publish job'}</button>}</div>{!jobId?<p className="hiring-empty-note">Choose a job to review its applicants.</p>:applicants.length===0?<p className="hiring-empty-note">No applicants yet. Applicants appear here after applying.</p>:<div className="applicant-list">{applicants.map((applicant)=><article className="applicant-card" key={applicant.id}><div className="applicant-card-head"><div><strong>{applicant.first_name} {applicant.last_name}</strong><span>{applicant.headline||`${Math.floor(applicant.total_experience_months/12)} years of experience`}</span></div><span className="application-status">{applicant.status.replace(/_/g,' ')}</span></div>{applicant.cover_note&&<p className="applicant-note">{applicant.cover_note}</p>}<div className="hiring-form-row"><label>Move to<select value={stage[applicant.id]??''} onChange={(event)=>setStage({...stage,[applicant.id]:event.target.value})}><option value="">Select stage</option>{(nextStages[applicant.status]??[]).map((status)=><option key={status} value={status}>{status.replace(/_/g,' ')}</option>)}</select></label>{stage[applicant.id]==='REJECTED'&&<label>Reason category<select value={reasonCode[applicant.id]??''} onChange={(event)=>setReasonCode({...reasonCode,[applicant.id]:event.target.value})}><option value="">Choose a reason</option>{[['SKILL_GAP','Skills needed'],['EXPERIENCE_GAP','Experience needed'],['QUALIFICATION_GAP','Qualification needed'],['LOCATION_OR_WORK_AUTH','Location or work authorization'],['COMPENSATION_MISMATCH','Compensation mismatch'],['ROLE_CLOSED','Role closed'],['INTERVIEW_EVIDENCE','Interview evidence'],['OTHER','Other']].map(([code,label])=><option key={code} value={code}>{label}</option>)}</select></label>}</div>{stage[applicant.id]==='INTERVIEW_SCHEDULED'&&<div className="interview-fields"><label>Starts<input required type="datetime-local" value={interviewStart[applicant.id]??''} onChange={(event)=>setInterviewStart({...interviewStart,[applicant.id]:event.target.value})}/></label><label>Ends<input required type="datetime-local" value={interviewEnd[applicant.id]??''} onChange={(event)=>setInterviewEnd({...interviewEnd,[applicant.id]:event.target.value})}/></label><label>Interview type<select value={interviewType[applicant.id]??'VIDEO'} onChange={(event)=>setInterviewType({...interviewType,[applicant.id]:event.target.value})}><option value="VIDEO">Video</option><option value="PHONE">Phone</option><option value="ONSITE">On-site</option></select></label><label>Interviewer<select value={panelMember[applicant.id]??''} onChange={(event)=>setPanelMember({...panelMember,[applicant.id]:event.target.value})}><option value="">Select team member</option>{members.map((member)=><option key={member.user_account_id} value={member.user_account_id}>{member.email}</option>)}</select></label><label>Meeting link or location<input value={interviewLocation[applicant.id]??''} onChange={(event)=>setInterviewLocation({...interviewLocation,[applicant.id]:event.target.value})} placeholder="https://... or office address"/></label></div>}{stage[applicant.id]!=='INTERVIEW_SCHEDULED'&&<label className="feedback-label">Candidate-visible explanation<textarea minLength={stage[applicant.id]==='REJECTED'?30:12} maxLength={1000} rows={2} value={reason[applicant.id]??''} onChange={(event)=>setReason({...reason,[applicant.id]:event.target.value})} placeholder="Share specific, respectful feedback. The candidate can read this in their timeline."/></label>}<button className="publish-button" disabled={busy||!stage[applicant.id]||(stage[applicant.id]==='INTERVIEW_SCHEDULED'?!(interviewStart[applicant.id]&&interviewEnd[applicant.id]&&panelMember[applicant.id]):!reason[applicant.id]||(stage[applicant.id]==='REJECTED'&&!reasonCode[applicant.id]))} onClick={()=>void updateStage(applicant)}>{stage[applicant.id]==='INTERVIEW_SCHEDULED'?'Schedule interview':'Save stage and feedback'} <Check size={14}/></button></article>)}</div>}</section></div>
    </>}
  </section>
}
