export type CandidateProfile = {
  user_id?: string
  email?: string
  persona?: 'CANDIDATE' | 'CONSULTANT' | string
  is_email_verified?: boolean
  profile_completion_score?: number
  skills?: {id:string;name:string;years:number}[]
  resumes?: {id:string;title:string;version:number;isDefault:boolean}[]
  first_name: string
  last_name: string
  headline: string | null
  bio: string | null
  total_experience_months: number
  is_open_to_work: boolean
}
export type PrivacySettings = {show_profile_to_recruiters:boolean;show_salary_expectation:boolean;allow_consultant_outreach:boolean;allow_gig_invitations:boolean;searchable_by_name:boolean}
export type CapabilityRequest = {id:string;capability_code:string;status:'PENDING'|'APPROVED'|'DECLINED';evidence_summary:string;review_reason:string|null;created_at:string;reviewed_at:string|null}

const apiBase = import.meta.env.VITE_API_URL?.replace(/\/$/, '')

async function request<T>(path: string, method = 'GET', body?: unknown): Promise<T> {
  const token = localStorage.getItem('talentra.accessToken')
  if (!apiBase || !token) throw new Error('Sign in to view and update your profile.')
  const response = await fetch(`${apiBase}${path}`, {
    method,
    headers: { Authorization: `Bearer ${token}`, ...(body ? { 'Content-Type': 'application/json' } : {}) },
    ...(body ? { body: JSON.stringify(body) } : {}),
  })
  const result = await response.json().catch(() => ({})) as { data?: T; error?: { message?: string } }
  if (!response.ok) throw new Error(result.error?.message ?? `Profile request failed (${response.status})`)
  return result.data as T
}

export const profileRepository = {
  get: () => request<CandidateProfile>('/profile/me'),
  update: (profile: Partial<CandidateProfile>) => request<{ candidateId: string }>('/profile/me', 'PATCH', {
    firstName: profile.first_name,
    lastName: profile.last_name,
    headline: profile.headline,
    bio: profile.bio,
    totalExperienceMonths: profile.total_experience_months,
    isOpenToWork: profile.is_open_to_work,
  }),
  getPrivacy: () => request<PrivacySettings>('/notifications/privacy'),
  updatePrivacy: (settings:Partial<PrivacySettings>) => request<{message:string}>('/notifications/privacy','PATCH',{
    showProfileToRecruiters:settings.show_profile_to_recruiters,
    showSalaryExpectation:settings.show_salary_expectation,
    allowConsultantOutreach:settings.allow_consultant_outreach,
    allowGigInvitations:settings.allow_gig_invitations,
    searchableByName:settings.searchable_by_name,
  }),
  getCapabilities: () => request<CapabilityRequest[]>('/capabilities/me'),
  requestConsultantCapability: (evidenceSummary:string) => request<{id:string;capability:string;status:string}>('/capabilities/me','POST',{capability:'CONSULTANT',evidenceSummary}),
}
