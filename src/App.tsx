import { useEffect, useMemo, useState } from 'react'
import {
  ArrowRight, Bookmark, BriefcaseBusiness, Building2, Check,
  ChevronDown, CircleHelp, Clock3, Compass, FileText,
  MapPin, Menu, MessageCircle, Bell, Search, Settings2, ShieldCheck, SlidersHorizontal, Sparkles, Users, X,
} from 'lucide-react'
import { jobRepository, type ApplicationTimeline } from './services/jobRepository'
import { authRepository, ApiError, demoMode } from './services/authRepository'
import { profileRepository, type CandidateProfile, type PrivacySettings, type CapabilityRequest } from './services/profileRepository'
import type { Job } from './data/jobs'
import { HiringWorkspace } from './HiringWorkspace'
import { PlatformAdminWorkspace } from './PlatformAdminWorkspace'
import { CommunityWorkspace } from './CommunityWorkspace'

type View = 'Discover' | 'My applications' | 'Saved jobs' | 'Hiring workspace' | 'Platform administration' | 'My network' | 'Messaging' | 'Notifications' | 'Company page'
function App() {
  const [view, setView] = useState<View>('Discover')
  const [jobs, setJobs] = useState<Job[]>([])
  const [query, setQuery] = useState('')
  const [location, setLocation] = useState('')
  const [modeFilter, setModeFilter] = useState('')
  const [typeFilter, setTypeFilter] = useState('')
  const [page, setPage] = useState(1)
  const [hasMore, setHasMore] = useState(true)
  const [jobsLoading, setJobsLoading] = useState(true)
  const [saved, setSaved] = useState<string[]>([])
  const [applied, setApplied] = useState<string[]>([])
  const [applications, setApplications] = useState<{id:string;jobId:string;role:string;company:string;status:string;appliedAt:string;location:string;type:string}[] | null>(null)
  const [timeline, setTimeline] = useState<ApplicationTimeline | null>(null)
  const [settingsOpen, setSettingsOpen] = useState(false)
  const [privacy, setPrivacy] = useState<PrivacySettings | null>(null)
  const [settingsBusy, setSettingsBusy] = useState(false)
  const [settingsMessage, setSettingsMessage] = useState('')
  const [capabilities, setCapabilities] = useState<CapabilityRequest[]>([])
  const [consultantEvidence, setConsultantEvidence] = useState('')
  const [capabilityBusy, setCapabilityBusy] = useState(false)
  const [capabilityMessage, setCapabilityMessage] = useState('')
  const [selected, setSelected] = useState<Job | null>(null)
  const [mobileMenu, setMobileMenu] = useState(false)
  const [notice, setNotice] = useState('')
  const [authOpen, setAuthOpen] = useState(false)
  const [authMode, setAuthMode] = useState<'login' | 'register' | 'verify'>('login')
  const [registerPersona, setRegisterPersona] = useState<'CANDIDATE' | 'CONSULTANT' | 'EMPLOYER' | 'RECRUITER' | 'ADMIN'>('CANDIDATE')
  const [authBusy, setAuthBusy] = useState(false)
  const [authMessage, setAuthMessage] = useState('')
  const [codeFilledIn, setCodeFilledIn] = useState(false)
  const [verifyToken, setVerifyToken] = useState('')
  const [authName, setAuthName] = useState(() => localStorage.getItem('talentra.accessToken') ? 'Your account' : '')
  const [sessionPersona, setSessionPersona] = useState('CANDIDATE')
  const [isPlatformAdmin, setIsPlatformAdmin] = useState(false)
  const [sessionVersion, setSessionVersion] = useState(0)
  const [authEmail, setAuthEmail] = useState('')
  const [authPassword, setAuthPassword] = useState('')
  const [profileOpen, setProfileOpen] = useState(false)
  const [profileBusy, setProfileBusy] = useState(false)
  const [profileMessage, setProfileMessage] = useState('')
  const [profile, setProfile] = useState<CandidateProfile | null>(null)
  const [demoMenuOpen, setDemoMenuOpen] = useState(false)

  const accountName = profile ? `${profile.first_name} ${profile.last_name}`.trim() : authName
  const initials = accountName ? accountName.split(/\s+/).slice(0,2).map((part) => part[0]?.toUpperCase()).join('') : 'T'
  const accountPersona = profile?.persona ?? sessionPersona
  const consultantRequest = capabilities.find((item)=>item.capability_code==='CONSULTANT')
  const personaLabel = consultantRequest?.status === 'APPROVED' ? 'Candidate - consultant access approved' : accountPersona === 'CONSULTANT' ? consultantRequest?.status === 'PENDING' ? 'Consultant review pending' : 'Consultant verification needed' : accountPersona === 'CANDIDATE' ? 'Candidate account' : accountPersona.toLowerCase().replace(/_/g,' ')

  const loadAccount = async () => {
    if (!localStorage.getItem('talentra.accessToken')) { setProfile(null); setApplications(null); setApplied([]); setSaved([]); return }
    try {
      const account=await authRepository.me()
      setSessionPersona(account.persona)
      setIsPlatformAdmin(account.platform_admin)
      setAuthName([account.first_name,account.last_name].filter(Boolean).join(' ') || account.email.split('@')[0])
      try {
        const data=await profileRepository.get()
        setProfile(data)
        setCapabilities(await profileRepository.getCapabilities())
      } catch {
        if (localStorage.getItem('talentra.demoToken')) {
          setProfile({first_name:account.first_name||'Alex',last_name:account.last_name||'Morgan',persona:account.persona,email:account.email,headline:account.headline,is_email_verified:true,profile_completion_score:account.persona==='CANDIDATE'?78:92,skills:[{id:'demo-skill-1',name:'Product strategy',years:5},{id:'demo-skill-2',name:'User experience',years:4}],resumes:account.persona==='CANDIDATE'?[{id:'demo-resume',title:'Alex Morgan Resume',version:1,isDefault:true}]:[],bio:'Demo profile for exploring the Talentra frontend.',total_experience_months:60,is_open_to_work:account.persona==='CANDIDATE'})
        } else { setProfile(null) }
        setCapabilities([])
      }
    } catch (error) {
      if (error instanceof Error) setNotice(error.message)
    }
    try {
      const data=await jobRepository.applications?.() ?? []
      setApplications(data)
      setApplied(data.map((item)=>item.jobId))
      setSaved(await jobRepository.savedIds?.() ?? [])
    } catch { setApplications([]) }
  }

  const openProfile = async () => {
    if (!localStorage.getItem('talentra.accessToken')) {
      setAuthOpen(true); setAuthMode('login'); setAuthMessage('Sign in to manage your profile.'); return
    }
    setProfileBusy(true); setProfileMessage('')
    try {
      if (localStorage.getItem('talentra.demoToken')) {
        await loadAccount(); setProfileOpen(true)
      } else {
        setProfile(await profileRepository.get()); setProfileOpen(true)
      }
    }
    catch (error) { setNotice(error instanceof Error ? error.message : 'Could not load your profile.') }
    finally { setProfileBusy(false) }
  }

  const saveProfile = async (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (!profile) return
    setProfileBusy(true); setProfileMessage('')
    try {
      if (localStorage.getItem('talentra.demoToken')) {
        setProfileOpen(false); setNotice('Demo profile updated in this session.')
      } else {
        await profileRepository.update(profile)
        await loadAccount(); setProfileOpen(false); setNotice('Your profile has been updated.')
      }
    } catch (error) { setProfileMessage(error instanceof Error ? error.message : 'Could not save your profile.') }
    finally { setProfileBusy(false) }
  }

  useEffect(() => {
    const token = new URLSearchParams(window.location.search).get('token')
    if (window.location.pathname === '/verify-email' && token) {
      setAuthOpen(true); setAuthMode('verify'); setVerifyToken(token)
      void authRepository.verify(token).then(async () => {
        await loadAccount()
        setSessionVersion((value)=>value+1)
        setAuthOpen(false); window.history.replaceState({}, '', '/')
        setNotice('Email verified. You’re signed in.')
      }).catch((error: unknown) => setAuthMessage(error instanceof Error ? error.message : 'Verification failed'))
    }
  }, [])

  const submitAuth = async (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault(); setAuthBusy(true); setAuthMessage('')
    try {
      if (authMode === 'login') {
        await authRepository.login(authEmail, authPassword)
        await loadAccount()
        setSessionVersion((value)=>value+1)
        setAuthOpen(false); setNotice('Welcome back. You are signed in.')
      } else if (authMode === 'register') {
        const result = await authRepository.register({ email: authEmail, password: authPassword, firstName: (event.currentTarget.elements.namedItem('firstName') as HTMLInputElement).value, lastName: (event.currentTarget.elements.namedItem('lastName') as HTMLInputElement).value, persona: registerPersona, acceptTerms: true })
        setAuthMessage(result.message)
        setVerifyToken(result.developmentVerificationToken ?? '')
        setCodeFilledIn(Boolean(result.developmentVerificationToken))
        setAuthMode(demoMode ? 'login' : 'verify')
      } else {
        await authRepository.verify(verifyToken)
        await loadAccount()
        setSessionVersion((value)=>value+1)
        setAuthOpen(false); setNotice('Email verified. You are signed in.')
      }
    } catch (error) {
      if (authMode === 'login' && error instanceof ApiError && error.code === 'EMAIL_NOT_VERIFIED') {
        setAuthMode('verify'); setVerifyToken(''); setCodeFilledIn(false)
        setAuthMessage('Your email is not verified yet. Enter your code, or get a new one.')
      } else setAuthMessage(error instanceof Error ? error.message : 'Something went wrong')
    }
    finally { setAuthBusy(false) }
  }

  const resendCode = async () => {
    setAuthBusy(true); setAuthMessage('')
    try {
      const result = await authRepository.resendVerification(authEmail, authPassword)
      setVerifyToken(result.developmentVerificationToken ?? '')
      setCodeFilledIn(Boolean(result.developmentVerificationToken))
      setAuthMessage(result.developmentVerificationToken ? 'New code ready.' : `We sent a new code to ${authEmail}.`)
    } catch (error) { setAuthMessage(error instanceof Error ? error.message : 'Could not send a new code') }
    finally { setAuthBusy(false) }
  }

  useEffect(() => {
    let active = true
    setJobsLoading(true)
    const timer = window.setTimeout(() => {
      void jobRepository.list({ query, location, mode: modeFilter, type: typeFilter, page }).then((data) => {
        if (active) {
          setJobs((current) => page === 1 ? data : [...current, ...data])
          setHasMore(data.length === 20)
        }
      }).catch((error: unknown) => {
        if (active) setNotice(error instanceof Error ? error.message : 'Could not reach the job service. Check that the API is running.')
      }).finally(() => { if (active) setJobsLoading(false) })
    }, 250)
    return () => { active = false; window.clearTimeout(timer) }
  }, [query, location, modeFilter, typeFilter, page])

  useEffect(() => { void loadAccount() }, [])

  const openSettings = async () => {
    if (!localStorage.getItem('talentra.accessToken')) { setAuthOpen(true); setAuthMode('login'); setAuthMessage('Sign in to manage your settings.'); return }
    setSettingsBusy(true); setSettingsMessage('')
    try { setPrivacy(await profileRepository.getPrivacy()); setSettingsOpen(true) }
    catch(error) { setNotice(error instanceof Error ? error.message : 'Could not load settings.') }
    finally { setSettingsBusy(false) }
  }

  const saveSettings = async () => {
    if(!privacy)return
    setSettingsBusy(true);setSettingsMessage('')
    try { await profileRepository.updatePrivacy(privacy); setSettingsMessage('Privacy settings saved.') }
    catch(error) { setSettingsMessage(error instanceof Error ? error.message : 'Could not save settings.') }
    finally { setSettingsBusy(false) }
  }

  const requestConsultantReview = async (event:React.FormEvent<HTMLFormElement>) => {
    event.preventDefault();setCapabilityBusy(true);setCapabilityMessage('')
    try {
      await profileRepository.requestConsultantCapability(consultantEvidence)
      setCapabilities(await profileRepository.getCapabilities())
      setCapabilityMessage('Your request is in the platform review queue.')
      setConsultantEvidence('')
    } catch(error) { setCapabilityMessage(error instanceof Error ? error.message : 'Could not submit your request.') }
    finally { setCapabilityBusy(false) }
  }

  const openTimeline = async (applicationId:string) => {
    try { setTimeline(await jobRepository.applicationTimeline?.(applicationId) ?? null) }
    catch(error) { setNotice(error instanceof Error ? error.message : 'Could not load application progress.') }
  }

  const visible = useMemo(() => jobs.filter((job) => {
    const matchesView = view === 'Saved jobs' ? saved.includes(job.id)
      : view === 'My applications' ? false : true
    return matchesView
  }), [jobs, view, saved, applied])

  const toggleSaved = async (id: string) => {
    if (!localStorage.getItem('talentra.accessToken') && import.meta.env.VITE_API_URL) {
      setAuthOpen(true); setAuthMode('login'); setAuthMessage('Sign in to save this role.'); return
    }
    const nextSaved = !saved.includes(id)
    try {
      await jobRepository.setSaved?.(id, nextSaved)
      setSaved((items) => nextSaved ? [...new Set([...items, id])] : items.filter((item) => item !== id))
    } catch (error) {
      setNotice(error instanceof Error ? error.message : 'Could not update saved job')
    }
  }
  const apply = async (job: Job) => {
    if (!localStorage.getItem('talentra.accessToken') && import.meta.env.VITE_API_URL) {
      setSelected(null); setAuthOpen(true); setAuthMode('login'); setAuthMessage('Sign in to apply for this role.'); return
    }
    if (applied.includes(job.id)) return
    try {
      await jobRepository.apply(job.id)
      setApplied((items) => [...items, job.id])
      setNotice(`Application submitted for ${job.role}`)
      window.setTimeout(() => setNotice(''), 3200)
    } catch (error) { setNotice(error instanceof Error ? error.message : 'Something went wrong. Please try again.') }
  }

  const switchDemoRole = async (persona:'CANDIDATE'|'CONSULTANT'|'EMPLOYER'|'RECRUITER'|'ADMIN') => {
    await authRepository.login(`${persona.toLowerCase()}@talentra.demo`, 'demo-password')
    await loadAccount()
    setSessionVersion((value)=>value+1)
    setDemoMenuOpen(false)
    setAuthOpen(false)
    setView(persona==='EMPLOYER'||persona==='RECRUITER'?'Hiring workspace':persona==='ADMIN'?'Platform administration':persona==='CONSULTANT'? 'My network':'Discover')
    setNotice(`Demo switched to ${persona === 'EMPLOYER' ? 'Company' : persona.toLowerCase()}`)
  }

  const nav = (label: View, Icon: typeof Compass, count?: number) => (
    <button className={`nav-item ${view === label ? 'active' : ''}`} onClick={() => { setView(label); setMobileMenu(false) }}>
      <Icon size={18} strokeWidth={1.8} /><span>{label}</span>{count !== undefined && <span className="nav-count">{count}</span>}
    </button>
  )

  return <div className="app-shell">
    <aside className={`sidebar ${mobileMenu ? 'sidebar-open' : ''}`}>
      <a className="brand" href="#home" onClick={() => setView('Discover')}><span className="brand-mark">t<span>.</span></span><span>talentra</span></a>
      <div className="workspace-label">WORKSPACE <button onClick={()=>void openSettings()} aria-label="Workspace settings"><SlidersHorizontal size={14} /></button></div>
      <button className="profile-switch" onClick={() => accountPersona==='CANDIDATE'||accountPersona==='CONSULTANT'?void openProfile():setView('Hiring workspace')}><span className="avatar avatar-small">{initials}</span><span className="switch-copy"><strong>{accountName || 'Your profile'}</strong><small>{personaLabel}</small></span><ChevronDown size={15} /></button>
      <div className="nav-section"><div className="section-label">YOUR SPACE</div>
        {nav('Discover', Compass)}{nav('My applications', BriefcaseBusiness, applied.length)}{nav('Saved jobs', Bookmark, saved.length)}{nav('My network', Users)}{nav('Messaging', MessageCircle)}{nav('Notifications', Bell)}{nav('Company page', Building2)}{nav('Hiring workspace', Building2)}{isPlatformAdmin&&nav('Platform administration',ShieldCheck)}
      </div>
      <div className="sidebar-bottom">
        <div className="sidebar-promo"><div className="promo-icon"><Sparkles size={17} /></div><strong>Your next move,<br/>made a little easier.</strong><p>Complete your profile to get more relevant matches.</p><button onClick={() => void openProfile()}>Complete profile <ArrowRight size={14} /></button></div>
        <button className="nav-item muted" disabled title="Support center is not connected yet"><CircleHelp size={18} /><span>Help & support</span></button>
        <button className="nav-item muted" onClick={() => void openSettings()} disabled={settingsBusy}><Settings2 size={18} /><span>Settings</span></button>
        <div className="sidebar-foot"><span className="status-dot"/> All systems operational <span>v1.0</span></div>
      </div>
    </aside>

    <main className="main-area">
      <header className="topbar"><button className="mobile-menu-button icon-button" onClick={() => setMobileMenu(!mobileMenu)} aria-label="Open menu"><Menu size={20}/></button><div className="breadcrumb">Workspace <span>/</span> <strong>{view}</strong></div><div className="top-actions">{demoMode && <button className="demo-switch-button" onClick={() => setDemoMenuOpen((open)=>!open)}><span>View as</span><strong>{sessionPersona === 'EMPLOYER' ? 'Company' : sessionPersona.charAt(0)+sessionPersona.slice(1).toLowerCase()}</strong><ChevronDown size={13}/></button>}{demoMode&&demoMenuOpen&&<div className="demo-role-menu">{(['CANDIDATE','CONSULTANT','EMPLOYER','RECRUITER','ADMIN'] as const).map((persona)=><button key={persona} onClick={()=>void switchDemoRole(persona)} className={sessionPersona===persona?'active':''}><span className="avatar avatar-small">{persona==='EMPLOYER'?'C':persona[0]}</span><span><strong>{persona==='EMPLOYER'?'Company':persona.charAt(0)+persona.slice(1).toLowerCase()}</strong><small>{persona==='CANDIDATE'?'Find jobs and apply':persona==='CONSULTANT'?'Network and sourcing':persona==='EMPLOYER'?'Post jobs and hire':persona==='RECRUITER'?'Manage applicants':'Review trust queues'}</small></span></button>)}</div>}<button className="user-chip" onClick={() => { if (localStorage.getItem('talentra.accessToken')) { void authRepository.logout().then(() => { setAuthName(''); setProfile(null); setApplications(null); setApplied([]); setSaved([]); setIsPlatformAdmin(false); setSessionPersona('CANDIDATE'); setSessionVersion((value)=>value+1); setDemoMenuOpen(false); setNotice('You’ve signed out.') }) } else { setAuthOpen(true); setAuthMode('login') } }}><span className="avatar">{initials}</span><span>{accountName || 'Sign in'}</span><ChevronDown size={14}/></button></div></header>

      <div className="content-wrap">
        <section className="welcome-row"><div><div className="eyebrow"><span/> YOUR CAREER, IN MOTION</div><h1>{view === 'Discover' ? <>Make room for<br className="mobile-break"/> <em>what’s next.</em></> : view}</h1><p className="welcome-copy">{view === 'Discover' ? accountName ? `Welcome back, ${accountName.split(' ')[0]}. Here are opportunities to explore.` : 'Explore verified employers and roles that match your next move.' : view === 'Saved jobs' ? 'The roles you’ve bookmarked, all in one place.' : 'Keep an eye on every step of your journey.'}</p></div><div className="date-pill"><span className="date-icon"><Clock3 size={15}/></span> Your next chapter starts today</div></section>

        {view === 'Discover' && <section className="hero-search"><div className="search-intro"><div className="search-sparkle"><Sparkles size={17}/></div><div><strong>A better kind of job search.</strong><span>Find work that fits the way you want to live.</span></div></div><div className="search-fields"><label className="search-input"><Search size={18}/><input value={query} onChange={(e) => { setPage(1); setQuery(e.target.value) }} placeholder="Job title, skill, or company"/><kbd>⌘ K</kbd></label><span className="field-divider"/><label className="search-input location-input"><MapPin size={18}/><input value={location} onChange={(e) => { setPage(1); setLocation(e.target.value) }} placeholder="City or remote"/></label><button className="search-submit" aria-label="Search jobs"><Search size={19}/></button></div></section>}

        {view === 'Platform administration' ? <PlatformAdminWorkspace/> : view === 'Hiring workspace' ? <HiringWorkspace refreshKey={sessionVersion} onSignIn={() => { setAuthMode('login'); setAuthOpen(true) }}/> : view === 'My network' || view === 'Messaging' || view === 'Notifications' || view === 'Company page' ? <CommunityWorkspace initialView={view}/> : <div className="dashboard-grid"><section className="jobs-column"><div className="results-heading"><div><div className="eyebrow results-eyebrow">{jobs.some((job) => job.synthetic) ? 'SYNTHETIC DEMO DATA' : 'CURATED FOR YOU'}</div><h2>{view === 'Discover' ? 'Opportunities to explore' : view === 'Saved jobs' ? 'Your saved roles' : 'Your applications'} <span>{(view === 'My applications' ? applications?.length ?? 0 : visible.length).toString().padStart(2, '0')}</span></h2></div></div>
          {view === 'Discover' && <div className="filter-row"><button className={`filter-chip ${!modeFilter && !typeFilter ? 'selected' : ''}`} onClick={() => { setPage(1); setModeFilter(''); setTypeFilter('') }}><span className="filter-dot"/> All roles</button><button className={`filter-chip ${modeFilter === 'REMOTE' ? 'selected' : ''}`} onClick={() => { setPage(1); setModeFilter(modeFilter === 'REMOTE' ? '' : 'REMOTE') }}>Remote</button><button className={`filter-chip ${typeFilter === 'FULL_TIME' ? 'selected' : ''}`} onClick={() => { setPage(1); setTypeFilter(typeFilter === 'FULL_TIME' ? '' : 'FULL_TIME') }}>Full-time</button><button className={`filter-chip ${query.toLowerCase() === 'design' ? 'selected' : ''}`} onClick={() => { setPage(1); setQuery(query.toLowerCase() === 'design' ? '' : 'Design') }}>Design {query.toLowerCase() === 'design' && <X size={12}/>}</button></div>}
          {view === 'My applications' && <div className="application-list">{applications === null ? <p>Loading your applications...</p> : applications.length === 0 ? <p>You have not applied to a role yet. Your application history will appear here.</p> : applications.map((application) => <article className="application-row" key={application.id}><div><strong>{application.role}</strong><span>{application.company} / {application.location}</span></div><span className="application-status">{application.status.replace(/_/g,' ')}</span><button className="view-job" onClick={() => void openTimeline(application.id)}>See progress <ArrowRight size={14}/></button></article>)}</div>}<div className="job-list">{visible.map((job, index) => <article className={`job-card ${job.featured ? 'featured-card' : ''}`} key={job.id} style={{ animationDelay: `${index * 55}ms` }}>
            <div className="job-card-top"><div className="company-mark" style={{ '--mark-color': job.color } as React.CSSProperties}>{job.mark}</div><button className={`save-button ${saved.includes(job.id) ? 'is-saved' : ''}`} aria-label={saved.includes(job.id) ? 'Remove saved job' : 'Save job'} onClick={() => toggleSaved(job.id)}><Bookmark size={18} fill={saved.includes(job.id) ? 'currentColor' : 'none'}/></button></div>
            <div className="company-name">{job.company}{job.companyVerified && <span className="verified" title="Employer verification completed">Verified</span>}{job.synthetic && <span className="synthetic-badge">Sample data</span>}<span className="posted">{job.posted}</span></div><h3>{job.role}</h3><div className="job-meta"><span><MapPin size={14}/>{job.location}</span><i/><span>{job.mode}</span><i/><span>{job.type}</span></div>
            <div className="job-card-bottom"><div><strong>{job.salary}</strong><span> / year</span></div><button className="view-job" onClick={() => setSelected(job)}>View role <ArrowRight size={15}/></button></div>
          </article>)}</div>
          {view !== 'My applications' && jobsLoading && visible.length === 0 && <div className="empty-state"><div className="empty-icon"><Search size={21}/></div><h3>Finding matching roles…</h3></div>}
          {view !== 'My applications' && !jobsLoading && visible.length === 0 && <div className="empty-state"><div className="empty-icon"><Search size={21}/></div><h3>No roles found just yet</h3><p>Try another search or check back soon. The right opportunity has a way of showing up.</p><button onClick={() => { setPage(1); setQuery(''); setLocation(''); setModeFilter(''); setTypeFilter(''); if (view !== 'Discover') setView('Discover') }}>Clear filters</button></div>}
          {view === 'Discover' && hasMore && visible.length > 0 && <button className="load-more" disabled={jobsLoading} onClick={() => setPage((current) => current + 1)}>{jobsLoading ? 'Loading more roles…' : 'Load more roles'} <ArrowRight size={14}/></button>}
        </section>

        <aside className="right-column"><section className="profile-card"><div className="profile-card-head"><div><div className="eyebrow results-eyebrow">YOUR PROFILE</div><h3>{accountName ? `Welcome, ${accountName.split(' ')[0]}.` : 'Make your profile yours.'}</h3></div><button className="tiny-arrow" aria-label="Edit profile" onClick={() => void openProfile()}><ArrowRight size={15}/></button></div>{profile ? <><div className="profile-progress"><div className="progress-ring"><svg viewBox="0 0 52 52"><circle className="ring-bg" cx="26" cy="26" r="21"/><circle className="ring-value" cx="26" cy="26" r="21"/></svg><span>{Math.round(Number(profile.profile_completion_score ?? 0))}<small>%</small></span></div><div><strong>{profile.headline || 'Add a headline to introduce yourself'}</strong><p>{profile.skills?.length ?? 0} skills and {profile.resumes?.length ?? 0} resumes</p></div></div><div className="progress-track"><span style={{width:`${Math.min(100,Math.max(0,Number(profile.profile_completion_score ?? 0)))}%`}}/></div><div className="profile-checklist"><div className="checkline done"><span><Check size={11}/></span>Basic information</div><div className={profile.skills?.length ? 'checkline done' : 'checkline'}><span>{profile.skills?.length ? <Check size={11}/> : null}</span>Skills & experience</div><div className={profile.resumes?.length ? 'checkline done' : 'checkline'}><span>{profile.resumes?.length ? <Check size={11}/> : null}</span>{profile.resumes?.length ? `${profile.resumes.length} resume record${profile.resumes.length===1?'':'s'}` : 'Resume upload not connected'}</div><div className="checkline"><span>{profile.is_email_verified ? <Check size={11}/> : null}</span>{profile.is_email_verified ? 'Email verified' : 'Verify your email'}</div></div></> : <p className="auth-description">Sign in to see your real profile completion, applications, and saved roles.</p>}<button className="profile-cta" onClick={() => void openProfile()}>{profile ? 'Edit your profile' : 'Sign in to get started'} <ArrowRight size={15}/></button></section><section className="activity-card"><div className="activity-title"><div><div className="eyebrow results-eyebrow">YOUR ACTIVITY</div><h3>Application progress</h3></div></div><div className="activity-stats"><div><strong>{applications?.length ?? 0}</strong><span>Applications</span></div><div><strong>{saved.length}</strong><span>Saved roles</span></div><div><strong>{applications?.filter((item)=>item.status === 'INTERVIEW_SCHEDULED').length ?? 0}</strong><span>Interviews</span></div></div><p className="activity-footnote">Counts are from your account records.</p></section>
          <div className="quote-card"><span className="quote-mark">“</span><p>The secret of getting ahead is getting started.</p><span className="quote-author">MARK TWAIN <i/></span><span className="quote-decoration">✳</span></div>
        </aside></div>}
        <footer className="page-footer"><span>© 2026 Talentra</span><span>Made for wherever you’re headed <span className="footer-heart">✳</span></span><a href="#privacy">Privacy & terms</a></footer>
      </div>
    </main>

    {mobileMenu && <button className="scrim" aria-label="Close menu" onClick={() => setMobileMenu(false)}/>}
    {profileOpen && profile && <div className="modal-backdrop" onClick={() => setProfileOpen(false)}><section className="auth-modal" onClick={(event) => event.stopPropagation()}><button className="modal-close" onClick={() => setProfileOpen(false)} aria-label="Close"><X size={18}/></button><div className="auth-brand"><span className="brand-mark">t<span>.</span></span><span>talentra</span></div><div className="eyebrow results-eyebrow">YOUR PROFILE</div><h2>Edit your profile.</h2><p className="auth-description">Keep the details employers see current.</p><form className="auth-form" onSubmit={saveProfile}><div className="auth-name-row"><label>First name<input required maxLength={80} value={profile.first_name} onChange={(event) => setProfile({ ...profile, first_name: event.target.value })}/></label><label>Last name<input required maxLength={80} value={profile.last_name} onChange={(event) => setProfile({ ...profile, last_name: event.target.value })}/></label></div><label>Headline<input maxLength={220} value={profile.headline ?? ''} onChange={(event) => setProfile({ ...profile, headline: event.target.value || null })} placeholder="What kind of work do you do?"/></label><label>About you<textarea maxLength={5000} rows={4} value={profile.bio ?? ''} onChange={(event) => setProfile({ ...profile, bio: event.target.value || null })}/></label><label>Experience in months<input type="number" min={0} max={720} value={profile.total_experience_months} onChange={(event) => setProfile({ ...profile, total_experience_months: Number(event.target.value) })}/></label><label className="terms-check"><input type="checkbox" checked={profile.is_open_to_work} onChange={(event) => setProfile({ ...profile, is_open_to_work: event.target.checked })}/> Open to work</label><button className="apply-button" disabled={profileBusy}>{profileBusy ? 'Saving…' : 'Save profile'} <ArrowRight size={16}/></button></form>{profileMessage && <div className="auth-message">{profileMessage}</div>}<section className="capability-panel"><div className="eyebrow results-eyebrow">TRUSTED CAPABILITIES</div><h3>Consultant access</h3>{consultantRequest ? <><p>Status: <strong>{consultantRequest.status.toLowerCase()}</strong></p>{consultantRequest.review_reason && <p>Review note: {consultantRequest.review_reason}</p>}</> : <p>Consultant access is self-declared at signup. Share relevant qualifications for a platform review before accepting sourcing mandates.</p>}{consultantRequest?.status !== 'APPROVED' && consultantRequest?.status !== 'PENDING' && <form className="auth-form" onSubmit={requestConsultantReview}><label>Relevant qualifications and consulting experience<textarea required minLength={40} maxLength={4000} rows={4} value={consultantEvidence} onChange={(event)=>setConsultantEvidence(event.target.value)} placeholder="Describe your experience, credentials, and consulting work. Do not include sensitive ID numbers."/></label><button className="apply-button" disabled={capabilityBusy}>{capabilityBusy ? 'Submitting...' : 'Request consultant review'}</button></form>}{capabilityMessage && <div className="auth-message">{capabilityMessage}</div>}</section></section></div>}
    {settingsOpen && privacy && <div className="modal-backdrop" onClick={() => setSettingsOpen(false)}><section className="auth-modal settings-modal" onClick={(event) => event.stopPropagation()}><button className="modal-close" onClick={() => setSettingsOpen(false)} aria-label="Close">X</button><div className="eyebrow results-eyebrow">ACCOUNT SETTINGS</div><h2>Your privacy, your choice.</h2><p className="auth-description">Control how employers and consultants can discover your profile.</p>{([['show_profile_to_recruiters','Show my profile to recruiters'],['searchable_by_name','Allow search by name'],['allow_consultant_outreach','Allow consultant outreach'],['allow_gig_invitations','Allow gig invitations'],['show_salary_expectation','Show my salary expectation']] as const).map(([key,label])=><label className="setting-row" key={key}><span>{label}</span><input type="checkbox" checked={privacy[key]} onChange={(event)=>setPrivacy({...privacy,[key]:event.target.checked})}/></label>)}{settingsMessage && <div className="auth-message">{settingsMessage}</div>}<button className="apply-button" onClick={()=>void saveSettings()} disabled={settingsBusy}>{settingsBusy ? 'Saving...' : 'Save settings'}</button></section></div>}
    {timeline && <div className="modal-backdrop" onClick={() => setTimeline(null)}><section className="auth-modal timeline-modal" onClick={(event) => event.stopPropagation()}><button className="modal-close" onClick={() => setTimeline(null)} aria-label="Close">X</button><div className="eyebrow results-eyebrow">APPLICATION TRANSPARENCY</div><h2>{timeline.role}</h2><p className="auth-description">{timeline.company} ? Current stage: {timeline.status.replace(/_/g,' ')}</p><ol className="timeline-list">{timeline.events.map((event,index)=><li key={`${event.changedAt}-${index}`}><span className="timeline-dot"/><div><strong>{event.toStatus.replace(/_/g,' ')}</strong><time>{new Date(event.changedAt).toLocaleString()}</time>{event.reason && <p>{event.reason}</p>}</div></li>)}</ol>{timeline.interviews.length>0&&<section className="scheduled-interviews"><h3>Interview schedule</h3>{timeline.interviews.map((interview,index)=><article key={`${interview.round}-${index}`}><strong>Round {interview.round} ? {interview.type.toLowerCase()}</strong><span>{new Date(interview.starts_at).toLocaleString()} to {new Date(interview.ends_at).toLocaleTimeString()}</span>{interview.location&&<span>{interview.location}</span>}</article>)}</section>}<p className="auth-description">This history is recorded by the hiring team. If a stage has no explanation, you can ask the employer for clarification.</p></section></div>}
    {authOpen && <div className="modal-backdrop" onClick={() => setAuthOpen(false)}><section className="auth-modal" onClick={(e) => e.stopPropagation()}><button className="modal-close" onClick={() => setAuthOpen(false)} aria-label="Close"><X size={18}/></button><div className="auth-brand"><span className="brand-mark">t<span>.</span></span><span>talentra</span></div><div className="eyebrow results-eyebrow">YOUR NEXT CHAPTER</div><h2>{authMode === 'login' ? 'Welcome back.' : authMode === 'register' ? 'Start with the basics.' : 'Verify your email.'}</h2><p className="auth-description">{authMode === 'login' ? 'Sign in to manage your applications and saved roles.' : authMode === 'register' ? registerPersona === 'CONSULTANT' ? 'Create a consultant account to work with employers.' : 'Create a candidate account to find and apply for roles.' : codeFilledIn ? 'This is a test setup, so no email is sent. Your code is already filled in: just press Verify email.' : 'Enter the code from your email. It works for 30 minutes.'}</p>
      {authMode === 'verify' ? <form onSubmit={submitAuth} className="auth-form"><label>Verification code<input required value={verifyToken} onChange={(e) => setVerifyToken(e.target.value)} placeholder="Paste your code"/></label><button className="apply-button" disabled={authBusy}>{authBusy ? 'Please wait…' : 'Verify email'}</button>{authEmail && authPassword ? <button type="button" className="auth-switch" disabled={authBusy} onClick={() => void resendCode()}>No code, or expired? <strong>Get a new code</strong></button> : <p className="auth-description">Need a new code? Go back and sign in with your email and password.</p>}</form> : <form onSubmit={submitAuth} className="auth-form">{authMode === 'register' && <div className="auth-name-row"><label>First name<input name="firstName" required maxLength={80} placeholder="Alex"/></label><label>Last name<input name="lastName" required maxLength={80} placeholder="Morgan"/></label></div>}{authMode === 'register' && <label>Account type<select name="persona" value={registerPersona} onChange={(event) => setRegisterPersona(event.target.value as 'CANDIDATE' | 'CONSULTANT' | 'EMPLOYER' | 'RECRUITER' | 'ADMIN')}><option value="CANDIDATE">Candidate</option><option value="CONSULTANT">Consultant</option>{demoMode && <><option value="EMPLOYER">Company / employer</option><option value="RECRUITER">Recruiter</option><option value="ADMIN">Platform admin</option></>}</select></label>}{authMode === 'register' && registerPersona === 'CONSULTANT' && <p className="auth-description">This choice is not a professional verification. Consultant access stays limited until Talentra reviews your qualifications.</p>}<label>Email address<input required type="email" value={authEmail} onChange={(e) => setAuthEmail(e.target.value)} placeholder="you@example.com"/></label><label>Password<input required type="password" minLength={authMode === 'register' ? 12 : 1} maxLength={128} value={authPassword} onChange={(e) => setAuthPassword(e.target.value)} placeholder={authMode === 'register' ? 'At least 12 characters' : 'Your password'}/></label>{authMode === 'register' && <label className="terms-check"><input type="checkbox" required/> I agree to the terms and data processing policy.</label>}<button className="apply-button" disabled={authBusy}>{authBusy ? 'Please wait…' : authMode === 'login' ? 'Sign in' : 'Create account'} <ArrowRight size={16}/></button></form>}
      {demoMode && authMode === 'login' && <div className="demo-roles"><span>Open a demo account</span><div>{(['CANDIDATE','CONSULTANT','EMPLOYER','RECRUITER','ADMIN'] as const).map((persona)=><button type="button" key={persona} onClick={() => void switchDemoRole(persona)}>{persona === 'EMPLOYER' ? 'Company' : persona.charAt(0)+persona.slice(1).toLowerCase()}</button>)}</div></div>}
      {authMessage && <div className="auth-message">{authMessage}</div>}{authMode === 'login' ? <button className="auth-switch" onClick={() => { setAuthMode('register'); setAuthMessage('') }}>New to Talentra? <strong>Create an account</strong></button> : authMode === 'register' ? <button className="auth-switch" onClick={() => { setAuthMode('login'); setAuthMessage('') }}>Already have an account? <strong>Sign in</strong></button> : <button className="auth-switch" onClick={() => { setAuthMode('login'); setAuthMessage('') }}>Back to <strong>sign in</strong></button>}</section></div>}
    {notice && <div className="toast"><span className="toast-check"><Check size={14}/></span>{notice}<button aria-label="Dismiss" onClick={() => setNotice('')}><X size={15}/></button></div>}
    {selected && <div className="modal-backdrop" onClick={() => setSelected(null)}><section className="job-modal" onClick={(e) => e.stopPropagation()}><button className="modal-close" onClick={() => setSelected(null)} aria-label="Close"><X size={18}/></button><div className="company-mark modal-mark" style={{ '--mark-color': selected.color } as React.CSSProperties}>{selected.mark}</div><div className="modal-company">{selected.company} {selected.companyVerified && <span className="verified">Verified</span>}{selected.synthetic && <span className="synthetic-badge">Sample data</span>}</div><h2>{selected.role}</h2><div className="job-meta"><span><MapPin size={14}/>{selected.location}</span><i/><span>{selected.mode}</span><i/><span>{selected.type}</span></div><div className="modal-salary">{selected.salary}<span> / year</span></div><div className="modal-tags">{selected.tags.map((tag) => <span key={tag}>{tag}</span>)}</div><h4>About the role</h4><p className="modal-description">{selected.description}</p><div className="modal-foot"><button className={`apply-button ${applied.includes(selected.id) ? 'applied' : ''}`} onClick={() => void apply(selected)}>{applied.includes(selected.id) ? <><Check size={16}/> Application started</> : <>Apply for this role <ArrowRight size={16}/></>}</button><button className={`modal-save ${saved.includes(selected.id) ? 'is-saved' : ''}`} onClick={() => toggleSaved(selected.id)}><Bookmark size={17} fill={saved.includes(selected.id) ? 'currentColor' : 'none'}/></button></div><p className="modal-note"><FileText size={13}/> You can review your application before it’s submitted.</p></section></div>}
  </div>
}

export default App
