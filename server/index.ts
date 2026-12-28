import express, { type ErrorRequestHandler } from 'express'
import cors from 'cors'
import helmet from 'helmet'
import rateLimit from 'express-rate-limit'
import { ZodError } from 'zod'
import { config } from './config.js'
import { pool } from './db.js'
import { authRouter } from './routes/auth.js'
import { jobsRouter } from './routes/jobs.js'
import { profileRouter } from './routes/profile.js'
import { organisationsRouter } from './routes/organisations.js'
import { gigsRouter } from './routes/gigs.js'
import { notificationsRouter } from './routes/notifications.js'
import { sourcingRouter } from './routes/sourcing.js'
import { capabilitiesRouter } from './routes/capabilities.js'
import { HttpError } from './types.js'

const app = express()
app.disable('x-powered-by')
app.use(helmet())
const localWebOrigins = new Set(['http://localhost:5173', 'http://localhost:8083'])
app.use(cors({
  origin(origin, callback) {
    const allowed = !origin || origin === config.webOrigin || (config.nodeEnv !== 'production' && localWebOrigins.has(origin))
    callback(allowed ? null : new Error('Origin is not allowed'), allowed)
  },
  methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'],
  allowedHeaders: ['Content-Type', 'Authorization'],
}))
app.use(express.json({ limit: '32kb' }))
app.use('/api/auth', rateLimit({ windowMs: 15 * 60_000, limit: 20, standardHeaders: 'draft-7', legacyHeaders: false }))
app.get('/api/health', async (_req, res) => {
  try { await pool.query('SELECT 1'); res.json({ status: 'ok', database: 'connected' }) }
  catch { res.status(503).json({ status: 'unavailable', database: 'disconnected' }) }
})
app.use('/api/auth', authRouter)
app.use('/api/jobs', jobsRouter)
app.use('/api/profile', profileRouter)
app.use('/api/organisations', organisationsRouter)
app.use('/api/gigs', gigsRouter)
app.use('/api/notifications', notificationsRouter)
app.use('/api/sourcing', sourcingRouter)
app.use('/api/capabilities', capabilitiesRouter)
app.use((_req, res) => res.status(404).json({ error: { code: 'NOT_FOUND', message: 'Route not found' } }))
const errors: ErrorRequestHandler = (error, _req, res, _next) => {
  if (error instanceof ZodError) return res.status(400).json({ error: { code: 'VALIDATION_ERROR', message: 'Check the request fields', fields: error.issues.map((issue) => ({ path: issue.path.join('.'), message: issue.message })) } })
  if (error instanceof HttpError) return res.status(error.status).json({ error: { code: error.code, message: error.message } })
  if (typeof error === 'object' && error !== null && 'code' in error && ['42501', '42P01', '3F000', '42883'].includes(String((error as { code: string }).code))) console.error('Database refused a request', error)
  if (typeof error === 'object' && error !== null && 'code' in error && ['42501', '42P01', '3F000'].includes(String((error as { code: string }).code))) {
    return res.status(503).json({ error: { code: 'DATABASE_SETUP_REQUIRED', message: 'Database permissions or API migration are incomplete. Apply the API migration as a database administrator.' } })
  }
  if (typeof error === 'object' && error !== null && 'code' in error && (error as { code: string }).code === '23505') {
    return res.status(409).json({ error: { code: 'CONFLICT', message: 'This action conflicts with an existing record' } })
  }
  if (typeof error === 'object' && error !== null && 'code' in error && (error as { code: string }).code === '23P01') {
    return res.status(409).json({ error: { code: 'TIME_OVERLAP', message: 'These times overlap an existing booking' } })
  }
  if (typeof error === 'object' && error !== null && 'code' in error && (error as { code: string }).code === '22003') {
    return res.status(400).json({ error: { code: 'NUMBER_OUT_OF_RANGE', message: 'An ID or number in this request is too large' } })
  }
  console.error('API request failed', error)
  return res.status(500).json({ error: { code: 'INTERNAL_ERROR', message: 'Something went wrong. Please try again.' } })
}
app.use(errors)

const server = app.listen(config.port, () => console.info(`Talentra API listening on http://localhost:${config.port}`))
async function shutdown() {
  server.close(() => { void pool.end().finally(() => process.exit(0)) })
  setTimeout(() => process.exit(1), 10_000).unref()
}
process.on('SIGINT', () => void shutdown())
process.on('SIGTERM', () => void shutdown())
