import nodemailer from 'nodemailer'
import { config } from './config.js'

export async function sendVerification(email: string, token: string) {
  if (!config.smtpHost) return
  const transport = nodemailer.createTransport({
    host: config.smtpHost, port: config.smtpPort, secure: config.smtpPort === 465,
    auth: config.smtpUser ? { user: config.smtpUser, pass: config.smtpPass } : undefined,
  })
  const link = `${config.webOrigin}/verify-email?token=${encodeURIComponent(token)}`
  await transport.sendMail({
    from: config.mailFrom, to: email, subject: 'Verify your Talentra account',
    text: `Verify your Talentra account by opening this link: ${link}\nThis link expires in 30 minutes.`,
    html: `<p>Welcome to Talentra.</p><p><a href="${link}">Verify your email address</a></p><p>This link expires in 30 minutes.</p>`,
  })
}
