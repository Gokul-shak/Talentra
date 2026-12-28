import type { Request } from 'express'

export type AuthUser = { id: string; candidateId?: string; persona: string; sessionKey?: string }
export type AuthRequest = Request & { auth?: AuthUser }

export class HttpError extends Error {
  constructor(public status: number, message: string, public code = 'REQUEST_ERROR') { super(message) }
}
