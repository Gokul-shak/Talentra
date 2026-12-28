type AuthResponse = { accessToken: string; user: { id: string; candidateId: string; persona: string } }
export type DemoPersona = 'CANDIDATE' | 'CONSULTANT' | 'EMPLOYER' | 'RECRUITER' | 'ADMIN'
export type AccountSummary={id:string;email:string;is_email_verified:boolean;persona:DemoPersona|string;platform_admin:boolean;first_name:string|null;last_name:string|null;headline:string|null;organisations:{id:string;name:string;verificationStatus:string;isPrimaryAdmin:boolean}[]}
const apiBase = import.meta.env.VITE_API_URL?.replace(/\/$/, '')
const demoTokenKey = 'talentra.demoToken'
// Demo accounts exist only when no API is configured. Never fall back to them on an API error.
export const demoMode = !apiBase
export class ApiError extends Error { constructor(message: string, readonly code?: string) { super(message) } }
if (!demoMode && localStorage.getItem(demoTokenKey)) {
  localStorage.removeItem(demoTokenKey)
  localStorage.removeItem('talentra.accessToken')
}

const demoAccounts: Record<DemoPersona, Omit<AccountSummary, 'id'>> = {
  CANDIDATE: { email: 'candidate@talentra.demo', is_email_verified: true, persona: 'CANDIDATE', platform_admin: false, first_name: 'Alex', last_name: 'Morgan', headline: 'Product designer open to thoughtful teams', organisations: [] },
  CONSULTANT: { email: 'consultant@talentra.demo', is_email_verified: true, persona: 'CONSULTANT', platform_admin: false, first_name: 'Sam', last_name: 'Rivera', headline: 'Independent strategy consultant', organisations: [] },
  EMPLOYER: { email: 'company@talentra.demo', is_email_verified: true, persona: 'EMPLOYER', platform_admin: false, first_name: 'Taylor', last_name: 'Chen', headline: 'People lead at Northstar', organisations: [{ id: 'demo-org', name: 'Northstar Labs', verificationStatus: 'VERIFIED', isPrimaryAdmin: true }] },
  RECRUITER: { email: 'recruiter@talentra.demo', is_email_verified: true, persona: 'RECRUITER', platform_admin: false, first_name: 'Jordan', last_name: 'Lee', headline: 'Recruiting at Northstar Labs', organisations: [{ id: 'demo-org', name: 'Northstar Labs', verificationStatus: 'VERIFIED', isPrimaryAdmin: false }] },
  ADMIN: { email: 'admin@talentra.demo', is_email_verified: true, persona: 'ADMIN', platform_admin: true, first_name: 'Morgan', last_name: 'Admin', headline: 'Platform operations', organisations: [] },
}

function demoLogin(persona: DemoPersona, email?: string) {
  const account = { ...demoAccounts[persona], id: `demo-${persona.toLowerCase()}`, email: email || demoAccounts[persona].email }
  localStorage.setItem(demoTokenKey, persona)
  localStorage.setItem('talentra.accessToken', `demo-${persona.toLowerCase()}`)
  return { accessToken: `demo-${persona.toLowerCase()}`, user: { id: account.id, candidateId: account.id, persona } }
}

function inferDemoPersona(email: string): DemoPersona {
  const normalized = email.toLowerCase()
  if (normalized.includes('admin')) return 'ADMIN'
  if (normalized.includes('recruit')) return 'RECRUITER'
  if (normalized.includes('company') || normalized.includes('employer')) return 'EMPLOYER'
  if (normalized.includes('consult')) return 'CONSULTANT'
  return 'CANDIDATE'
}

async function post<T>(path: string, body: unknown): Promise<T> {
  if (!apiBase) throw new Error('Connect the Talentra API before signing in.')
  const response = await fetch(`${apiBase}${path}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  })
  const result = await response.json().catch(() => ({})) as T & { error?: { message?: string; code?: string } }
  if (!response.ok) throw new ApiError(result.error?.message ?? 'Request failed. Please try again.', result.error?.code)
  return result
}

export const authRepository = {
  async me() {
    const token=localStorage.getItem('talentra.accessToken')
    if(!token) throw new Error('Sign in to view your account.')
    const demoPersona=localStorage.getItem(demoTokenKey) as DemoPersona|null
    if(!apiBase&&demoPersona&&demoPersona in demoAccounts) {
      return { ...demoAccounts[demoPersona], id: `demo-${demoPersona.toLowerCase()}` }
    }
    if(!apiBase) throw new Error('Sign in to view your account.')
    const response=await fetch(`${apiBase}/auth/me`,{headers:{Authorization:`Bearer ${token}`}})
    const result=await response.json().catch(()=>({})) as {data?:AccountSummary;error?:{message?:string}}
    if(!response.ok||!result.data)throw new Error(result.error?.message??`Account request failed (${response.status})`)
    return result.data
  },
  async register(input: { email: string; password: string; firstName: string; lastName: string; persona: DemoPersona; acceptTerms: true }) {
    if(!apiBase) {
      const result=demoLogin(input.persona,input.email)
      void result
      return { message: 'Demo account created and signed in.' }
    }
    return post<{ message: string; developmentVerificationToken?: string }>('/auth/register', input)
  },
  async resendVerification(email: string, password: string) {
    return post<{ message: string; developmentVerificationToken?: string }>('/auth/resend-verification', { email, password })
  },
  async verify(token: string) {
    if(!apiBase&&token.startsWith('DEMO-')) {
      const persona=(localStorage.getItem(demoTokenKey)||'CANDIDATE') as DemoPersona
      return demoLogin(persona).user
    }
    const result = await post<AuthResponse>('/auth/verify-email', { token })
    localStorage.setItem('talentra.accessToken', result.accessToken)
    return result.user
  },
  async login(email: string, password: string) {
    if(!apiBase) {
      const persona=inferDemoPersona(email)
      return demoLogin(persona,email).user
    }
    const result = await post<AuthResponse>('/auth/login', { email, password })
    localStorage.setItem('talentra.accessToken', result.accessToken)
    return result.user
  },
  async logout() {
    const token=localStorage.getItem('talentra.accessToken')
    try { if(apiBase&&token)await fetch(`${apiBase}/auth/logout`,{method:'POST',headers:{Authorization:`Bearer ${token}`}}) }
    finally { localStorage.removeItem('talentra.accessToken'); localStorage.removeItem(demoTokenKey) }
  },
}
