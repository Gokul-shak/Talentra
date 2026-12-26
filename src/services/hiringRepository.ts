const apiBase=import.meta.env.VITE_API_URL?.replace(/\/$/,'')
export type SelectItem={id:string;name:string;code?:string}
export type HiringMeta={organisationTypes:{code:string;label:string}[];industries:SelectItem[];cities:SelectItem[];jobRoles:SelectItem[];employmentTypes:SelectItem[];workTypes:SelectItem[];skills:SelectItem[]}
export type Organisation={id:string;legal_name:string;display_name:string;verification_status:string;is_primary_admin:boolean;can_post_jobs:boolean;can_manage_billing:boolean}
export type HiringJob={id:string;title:string;reference_code:string;status:string;application_count:number}
export type Applicant={id:string;candidate_id:string;first_name:string;last_name:string;headline:string|null;total_experience_months:number;status:string;applied_at:string;cover_note:string|null;interview_rounds:number}
export type TeamMember={id:string;user_account_id:string;email:string;role:string;is_primary_admin:boolean;can_post_jobs:boolean;can_manage_billing:boolean}

async function request<T>(path:string,method='GET',body?:unknown):Promise<T>{
  if(!apiBase)throw new Error('Connect the Talentra API before opening employer tools.')
  const token=localStorage.getItem('talentra.accessToken')
  if(!token)throw new Error('Sign in to open employer tools.')
  const response=await fetch(`${apiBase}${path}`,{method,headers:{Authorization:`Bearer ${token}`,...(body?{'Content-Type':'application/json'}:{})},...(body?{body:JSON.stringify(body)}:{})})
  const result=await response.json().catch(()=>({})) as {data?:T;error?:{message?:string}}
  if(!response.ok)throw new Error(result.error?.message??`Hiring request failed (${response.status})`)
  return result.data as T
}

export const hiringRepository={
  meta:()=>request<HiringMeta>('/organisations/meta'),
  organisations:()=>request<Organisation[]>('/organisations'),
  createOrganisation:(body:unknown)=>request<{id:string;verificationStatus:string}>('/organisations','POST',body),
  jobs:(organisationId:string)=>request<HiringJob[]>(`/organisations/${organisationId}/jobs`),
  createJob:(organisationId:string,body:unknown)=>request<{id:string;status:string}>(`/organisations/${organisationId}/jobs`,'POST',body),
  publish:(organisationId:string,jobId:string,publish:boolean)=>request<{id:string;status:string}>(`/organisations/${organisationId}/jobs/${jobId}/publish`,'PATCH',{publish}),
  applicants:(organisationId:string,jobId:string)=>request<Applicant[]>(`/organisations/${organisationId}/jobs/${jobId}/applications`),
  members:(organisationId:string)=>request<TeamMember[]>(`/organisations/${organisationId}/members`),
  addMember:(organisationId:string,email:string,canPostJobs:boolean)=>request(`/organisations/${organisationId}/members`,'POST',{email,role:'RECRUITER',canPostJobs,canManageBilling:false}),
  updateApplicant:(organisationId:string,applicationId:string,body:unknown)=>request<{id:string;status:string}>(`/organisations/${organisationId}/applications/${applicationId}/status`,'PATCH',body),
  scheduleInterview:(organisationId:string,applicationId:string,body:unknown)=>request<{id:string;round:number;status:string}>(`/organisations/${organisationId}/applications/${applicationId}/interviews`,'POST',body),
}
