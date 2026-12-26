const apiBase=import.meta.env.VITE_API_URL?.replace(/\/$/,'')
export type CapabilityReview={id:string;capability_code:string;evidence_summary:string;created_at:string;email:string;first_name:string|null;last_name:string|null}
export type OrganisationReview={id:string;legal_name:string;display_name:string;website_url:string|null;created_at:string;owner_email:string|null;verification_status:string}
async function request<T>(path:string,method='GET',body?:unknown):Promise<T>{
  const token=localStorage.getItem('talentra.accessToken')
  if(!apiBase||!token)throw new Error('Sign in with a platform administrator account.')
  const response=await fetch(`${apiBase}${path}`,{method,headers:{Authorization:`Bearer ${token}`,...(body?{'Content-Type':'application/json'}:{})},...(body?{body:JSON.stringify(body)}:{})})
  const result=await response.json().catch(()=>({})) as {data?:T;error?:{message?:string}}
  if(!response.ok)throw new Error(result.error?.message??`Review request failed (${response.status})`)
  return result.data as T
}
export const adminRepository={
  capabilityRequests:()=>request<CapabilityReview[]>('/capabilities/admin/requests'),
  organisationRequests:()=>request<OrganisationReview[]>('/capabilities/admin/organisations'),
  reviewCapability:(id:string,decision:'APPROVED'|'DECLINED',reason:string)=>request(`/capabilities/admin/requests/${id}`,'PATCH',{decision,reason}),
  reviewOrganisation:(id:string,decision:'VERIFIED'|'REJECTED',reason:string)=>request(`/capabilities/admin/organisations/${id}`,'PATCH',{decision,reason}),
}
