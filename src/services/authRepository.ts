type AuthResponse = { accessToken: string; user: { id: string; candidateId: string; persona: string } }
export type AccountSummary={id:string;email:string;is_email_verified:boolean;persona:string;platform_admin:boolean;first_name:string|null;last_name:string|null;headline:string|null;organisations:{id:string;name:string;verificationStatus:string;isPrimaryAdmin:boolean}[]}
const apiBase = import.meta.env.VITE_API_URL?.replace(/\/$/, '')

async function post<T>(path: string, body: unknown): Promise<T> {
  if (!apiBase) throw new Error('Connect the Talentra API before signing in.')
  const response = await fetch(`${apiBase}${path}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  })
  const result = await response.json().catch(() => ({})) as T & { error?: { message?: string } }
  if (!response.ok) throw new Error(result.error?.message ?? 'Request failed. Please try again.')
  return result
}

export const authRepository = {
  async me() {
    const token=localStorage.getItem('talentra.accessToken')
    if(!apiBase||!token)throw new Error('Sign in to view your account.')
    const response=await fetch(`${apiBase}/auth/me`,{headers:{Authorization:`Bearer ${token}`}})
    const result=await response.json().catch(()=>({})) as {data?:AccountSummary;error?:{message?:string}}
    if(!response.ok||!result.data)throw new Error(result.error?.message??`Account request failed (${response.status})`)
    return result.data
  },
  async register(input: { email: string; password: string; firstName: string; lastName: string; persona: 'CANDIDATE' | 'CONSULTANT'; acceptTerms: true }) {
    return post<{ message: string; developmentVerificationToken?: string }>('/auth/register', input)
  },
  async verify(token: string) {
    const result = await post<AuthResponse>('/auth/verify-email', { token })
    localStorage.setItem('talentra.accessToken', result.accessToken)
    return result.user
  },
  async login(email: string, password: string) {
    const result = await post<AuthResponse>('/auth/login', { email, password })
    localStorage.setItem('talentra.accessToken', result.accessToken)
    return result.user
  },
  async logout() {
    const token=localStorage.getItem('talentra.accessToken')
    try { if(apiBase&&token)await fetch(`${apiBase}/auth/logout`,{method:'POST',headers:{Authorization:`Bearer ${token}`}}) }
    finally { localStorage.removeItem('talentra.accessToken') }
  },
}
