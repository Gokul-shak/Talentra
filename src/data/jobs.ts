export type Job = {
  id: string
  company: string
  role: string
  location: string
  mode: 'Remote' | 'Hybrid' | 'On-site'
  type: string
  salary: string
  posted: string
  featured?: boolean
  companyVerified?: boolean
  synthetic?: boolean
  color: string
  mark: string
  tags: string[]
  description: string
}

export const jobs: Job[] = [
  { id: 'job-01', company: 'Linear', role: 'Product Designer', location: 'Bengaluru, India', mode: 'Remote', type: 'Full-time', salary: '₹24L – ₹36L', posted: '2h ago', featured: true, color: '#5b5bd6', mark: 'L', tags: ['Product design', 'Figma', 'SaaS'], description: 'Help shape the next generation of thoughtful tools for modern teams. You’ll work closely with product and engineering to make complex workflows feel simple.' },
  { id: 'job-02', company: 'Razorpay', role: 'Frontend Engineer', location: 'Bengaluru, India', mode: 'Hybrid', type: 'Full-time', salary: '₹18L – ₹28L', posted: '5h ago', color: '#2a9d8f', mark: 'R', tags: ['React', 'TypeScript', 'Design systems'], description: 'Build fast, accessible experiences used by millions of businesses. Partner with a collaborative product team on our next wave of payments products.' },
  { id: 'job-03', company: 'Notion', role: 'Product Marketing Manager', location: 'India · Remote', mode: 'Remote', type: 'Full-time', salary: '₹22L – ₹32L', posted: '1d ago', color: '#242424', mark: 'N', tags: ['Go-to-market', 'Research', 'Writing'], description: 'Tell the story of products that give people a more connected way to work. Bring customer insight and clear storytelling to every launch.' },
  { id: 'job-04', company: 'CRED', role: 'Senior UX Researcher', location: 'Bengaluru, India', mode: 'On-site', type: 'Full-time', salary: '₹30L – ₹45L', posted: '1d ago', color: '#202020', mark: 'C', tags: ['User research', 'Strategy', 'Fintech'], description: 'Bring clarity to ambiguous problems through research. Partner with designers and product leaders to create experiences members love.' },
  { id: 'job-05', company: 'Figma', role: 'Design Systems Engineer', location: 'India · Remote', mode: 'Remote', type: 'Full-time', salary: '₹28L – ₹40L', posted: '2d ago', color: '#f26752', mark: 'F', tags: ['React', 'Design systems', 'CSS'], description: 'Make the tools designers use every day more expressive and reliable. Work across engineering and design to evolve a shared UI foundation.' },
]
