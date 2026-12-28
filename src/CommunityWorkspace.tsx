import { useState } from 'react'
import { Bell, Building2, Check, MessageCircle, Search, Send, UserPlus, Users } from 'lucide-react'

const people = [
  { name: 'Maya Kapoor', role: 'Senior Product Designer at Linear', initials: 'MK', color: '#b95f45' },
  { name: 'Arjun Mehta', role: 'Engineering Manager at Razorpay', initials: 'AM', color: '#2f7d6d' },
  { name: 'Nina Shah', role: 'Talent Partner at Figma', initials: 'NS', color: '#6d61c8' },
]

const conversations = [
  { name: 'Maya Kapoor', preview: 'The design leadership role looks promising.', time: '9:42 AM', unread: 2 },
  { name: 'Northstar Labs', preview: 'Thanks for applying. Our team would like to...', time: 'Yesterday', unread: 0 },
]

export function CommunityWorkspace({ initialView }: { initialView: 'My network' | 'Messaging' | 'Notifications' | 'Company page' }) {
  const [tab, setTab] = useState(initialView)
  const [connected, setConnected] = useState<string[]>([])
  const [message, setMessage] = useState('')

  const tabs = [
    { label: 'My network' as const, icon: Users },
    { label: 'Messaging' as const, icon: MessageCircle },
    { label: 'Notifications' as const, icon: Bell },
    { label: 'Company page' as const, icon: Building2 },
  ]

  return <section className="community-workspace">
    <div className="community-tabs">
      {tabs.map(({ label, icon: Icon }) => <button key={label} className={tab === label ? 'active' : ''} onClick={() => setTab(label)}><Icon size={16}/>{label}</button>)}
    </div>

    {tab === 'My network' && <>
      <div className="community-heading"><div><div className="eyebrow results-eyebrow">PROFESSIONAL NETWORK</div><h2>Grow your circle.</h2></div><button className="community-action"><Search size={15}/> Find people</button></div>
      <div className="network-grid">{people.map((person) => <article className="person-card" key={person.name}><div className="person-cover"/><div className="person-avatar" style={{ background: person.color }}>{person.initials}</div><strong>{person.name}</strong><p>{person.role}</p><span className="mutual-copy">12 mutual connections</span><button className={connected.includes(person.name) ? 'connected' : ''} onClick={() => setConnected((current) => current.includes(person.name) ? current.filter((name) => name !== person.name) : [...current, person.name])}>{connected.includes(person.name) ? <Check size={15}/> : <UserPlus size={15}/>}{connected.includes(person.name) ? 'Connected' : 'Connect'}</button></article>)}</div>
    </>}

    {tab === 'Messaging' && <div className="messaging-layout"><aside className="conversation-list"><div className="conversation-search"><Search size={15}/><input placeholder="Search messages"/></div>{conversations.map((conversation) => <button className="conversation" key={conversation.name}><div className="avatar">{conversation.name[0]}</div><span><strong>{conversation.name}</strong><small>{conversation.preview}</small></span><time>{conversation.time}</time>{conversation.unread > 0 && <b>{conversation.unread}</b>}</button>)}</aside><section className="chat-panel"><div className="chat-head"><div className="avatar">MK</div><div><strong>Maya Kapoor</strong><small>Active recently</small></div></div><div className="chat-messages"><div className="chat-bubble incoming">Hi Alex, I saw your portfolio and thought you might be interested in a design leadership role.</div><div className="chat-bubble outgoing">Hi Maya. Thanks for reaching out. I would be happy to learn more.</div><div className="chat-bubble incoming">The design leadership role looks promising. Would you be available for a 20-minute intro next week?</div></div><form className="chat-compose" onSubmit={(event) => { event.preventDefault(); setMessage('') }}><input value={message} onChange={(event) => setMessage(event.target.value)} placeholder="Write a message"/><button aria-label="Send message" disabled={!message.trim()}><Send size={16}/></button></form></section></div>}

    {tab === 'Notifications' && <><div className="community-heading"><div><div className="eyebrow results-eyebrow">UPDATES</div><h2>Your activity.</h2></div></div><div className="notification-list"><article><span className="notification-icon"><UserPlus size={16}/></span><div><strong>Maya Kapoor viewed your profile</strong><p>People in your industry are discovering your experience.</p><small>12 minutes ago</small></div></article><article><span className="notification-icon"><Building2 size={16}/></span><div><strong>Northstar Labs posted a new role</strong><p>Senior Product Designer matches your skills and interests.</p><small>1 hour ago</small></div></article><article><span className="notification-icon"><Check size={16}/></span><div><strong>Application status updated</strong><p>Razorpay moved your application to screening.</p><small>Yesterday</small></div></article></div></>}

    {tab === 'Company page' && <><div className="company-page-cover"/><section className="company-page"><div className="company-page-logo">N</div><div className="company-page-main"><h2>Northstar Labs</h2><p>Technology · 201-500 employees · Bengaluru</p><span>Building thoughtful tools for modern teams.</span></div><button className="community-action"><UserPlus size={15}/> Follow</button></section><div className="company-page-grid"><article><div className="eyebrow results-eyebrow">ABOUT</div><p>Northstar Labs creates accessible collaboration software used by distributed teams across India and the world.</p></article><article><div className="eyebrow results-eyebrow">OPEN ROLES</div><h3>3 roles are open</h3><p>Senior Product Designer · Bengaluru / Remote</p><p>Frontend Engineer · Hybrid</p></article></div></>}
  </section>
}
