import { jobs, type Job } from '../data/jobs'

// UI components depend on this contract so the demo and API implementations
// can be switched with VITE_API_URL.
export type JobSearch = { query?: string; location?: string; mode?: string; type?: string; page?: number }
export type Application = { id:string; jobId:string; role:string; company:string; status:string; appliedAt:string; location:string; type:string }
export type ApplicationTimeline = { applicationId:string; role:string; company:string; status:string; events:{changedAt:string;fromStatus:string|null;toStatus:string;reason:string|null}[];interviews:{round:number;type:string;status:string;starts_at:string;ends_at:string;location:string|null}[] }

export interface JobRepository {
  list(filters?: JobSearch): Promise<Job[]>
  apply(jobId: string): Promise<void>
  savedIds?(): Promise<string[]>
  applicationJobIds?(): Promise<string[]>
  applications?(): Promise<Application[]>
  applicationTimeline?(applicationId:string): Promise<ApplicationTimeline>
  setSaved?(jobId: string, saved: boolean): Promise<void>
}

type ApiJobPage = { data: Job[] }

class HttpJobRepository implements JobRepository {
  constructor(private readonly baseUrl: string) {}

  async list(filters: JobSearch = {}) {
    const params = new URLSearchParams()
    if (filters.query?.trim()) params.set('q', filters.query.trim())
    if (filters.location?.trim()) params.set('location', filters.location.trim())
    if (filters.mode) params.set('mode', filters.mode)
    if (filters.type) params.set('type', filters.type)
    if (filters.page && filters.page > 1) params.set('page', String(filters.page))
    const query = params.toString()
    const response = await fetch(`${this.baseUrl}/jobs${query ? `?${query}` : ''}`)
    if (!response.ok) throw new Error(`Job search failed (${response.status})`)
    const result = await response.json() as ApiJobPage
    return result.data
  }

  async apply(jobId: string) {
    const accessToken = this.token()
    const response = await fetch(`${this.baseUrl}/jobs/${encodeURIComponent(jobId)}/applications`, {
      method: 'POST', headers: { Authorization: `Bearer ${accessToken}`, 'Content-Type': 'application/json' }, body: '{}',
    })
    if (!response.ok) {
      const body = await response.json().catch(() => ({})) as { error?: { message?: string } }
      throw new Error(body.error?.message ?? `Application failed (${response.status})`)
    }
  }

  private token() {
    const accessToken=localStorage.getItem('talentra.accessToken')
    if(!accessToken)throw new Error('Sign in before continuing')
    return accessToken
  }

  async savedIds() {
    const accessToken=localStorage.getItem('talentra.accessToken')
    if(!accessToken)return []
    const response=await fetch(`${this.baseUrl}/jobs/saved`,{headers:{Authorization:`Bearer ${accessToken}`}})
    if(!response.ok)throw new Error(`Saved jobs failed (${response.status})`)
    return (await response.json() as {data:string[]}).data
  }

  async applicationJobIds() {
    const accessToken=localStorage.getItem('talentra.accessToken')
    if(!accessToken)return []
    const response=await fetch(`${this.baseUrl}/jobs/applications`,{headers:{Authorization:`Bearer ${accessToken}`}})
    if(!response.ok)throw new Error(`Applications failed (${response.status})`)
    return ((await response.json()) as {data:{jobId:string}[]}).data.map(item=>item.jobId)
  }

  async applications() {
    const response=await fetch(`${this.baseUrl}/jobs/applications`,{headers:{Authorization:`Bearer ${this.token()}`}})
    if(!response.ok)throw new Error(`Applications failed (${response.status})`)
    return (await response.json() as {data:Application[]}).data
  }

  async applicationTimeline(applicationId:string) {
    const response=await fetch(`${this.baseUrl}/jobs/applications/${encodeURIComponent(applicationId)}/timeline`,{headers:{Authorization:`Bearer ${this.token()}`}})
    const body=await response.json().catch(()=>({})) as {data?:ApplicationTimeline;error?:{message?:string}}
    if(!response.ok||!body.data)throw new Error(body.error?.message??`Application timeline failed (${response.status})`)
    return body.data
  }

  async setSaved(jobId:string,saved:boolean) {
    const response=await fetch(`${this.baseUrl}/jobs/${encodeURIComponent(jobId)}/bookmark`,{method:saved?'PUT':'DELETE',headers:{Authorization:`Bearer ${this.token()}`}})
    if(!response.ok)throw new Error(`Could not update saved job (${response.status})`)
  }
}

export const demoJobRepository: JobRepository = {
  async list(filters = {}) {
    const query = filters.query?.trim().toLowerCase()
    const location = filters.location?.trim().toLowerCase()
    const matching = jobs.filter((job) => {
      const text = `${job.role} ${job.company} ${job.tags.join(' ')}`.toLowerCase()
      return (!query || text.includes(query))
        && (!location || job.location.toLowerCase().includes(location))
        && (!filters.mode || job.mode.toUpperCase().replace('-', '_') === filters.mode)
        && (!filters.type || job.type.toUpperCase().replace('-', '_') === filters.type)
    })
    const page = filters.page ?? 1
    return matching.slice((page - 1) * 20, page * 20).map((job)=>({...job,synthetic:true}))
  },
  async apply(jobId) {
    if (!jobs.some((job) => job.id === jobId)) throw new Error('Job not found')
  },
  async savedIds(){return []},
  async applicationJobIds(){return []},
  async applications(){return []},
  async applicationTimeline(){throw new Error('Application tracking is available after connecting the API.')},
  async setSaved(){},
}

export const jobRepository: JobRepository = import.meta.env.VITE_API_URL
  ? new HttpJobRepository(import.meta.env.VITE_API_URL.replace(/\/$/, ''))
  : import.meta.env.PROD
    ? {
      async list(){throw new Error('The live job service is not configured. Please try again later.')},
      async apply(){throw new Error('The live job service is not configured.')},
      async savedIds(){return []},
      async applicationJobIds(){return []},
      async applications(){return []},
      async applicationTimeline(){throw new Error('The live job service is not configured.')},
      async setSaved(){throw new Error('The live job service is not configured.')},
    }
    : demoJobRepository
