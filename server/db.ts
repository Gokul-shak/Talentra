import pg from 'pg'
import { AsyncLocalStorage } from 'node:async_hooks'
import { config } from './config.js'

const { Pool } = pg
type DatabaseIdentity = { userId: string; persona: string; organisationId?: string }
const identityStorage = new AsyncLocalStorage<DatabaseIdentity>()
const rawPool = new Pool({ connectionString: config.databaseUrl, max: 15, idleTimeoutMillis: 30_000 })
rawPool.on('error', (error) => console.error('Unexpected PostgreSQL pool error', error))

export function withDatabaseIdentity<T>(identity: DatabaseIdentity, work: () => T): T {
  return identityStorage.run(identity, work)
}

async function setDatabaseIdentity(client: pg.PoolClient, identity: DatabaseIdentity) {
  await client.query(
    `SELECT set_config('talentra.app_user_id',$1,true),
            set_config('talentra.app_persona',$2,true),
            set_config('talentra.app_organisation_id',$3,true)`,
    [identity.userId, identity.persona, identity.organisationId ?? '0'],
  )
}

// Every standalone query under authenticated middleware gets its own short
// transaction. This keeps SET LOCAL identity bound to the same pooled
// connection and prevents one request's identity leaking to another request.
export const pool = {
  connect: () => rawPool.connect(),
  end: () => rawPool.end(),
  on: rawPool.on.bind(rawPool),
  query: async <R extends pg.QueryResultRow = any>(text: string, values?: unknown[]) => {
    const identity = identityStorage.getStore()
    if (!identity) return rawPool.query<R>(text, values as any[] | undefined)
    const client = await rawPool.connect()
    try {
      await client.query('BEGIN')
      await setDatabaseIdentity(client, identity)
      const result = await client.query<R>(text, values as any[] | undefined)
      await client.query('COMMIT')
      return result
    } catch (error) {
      await client.query('ROLLBACK')
      throw error
    } finally {
      client.release()
    }
  },
}

export async function inTransaction<T>(work: (client: pg.PoolClient) => Promise<T>): Promise<T> {
  const client = await pool.connect()
  try {
    await client.query('BEGIN')
    const identity = identityStorage.getStore()
    if (identity) await setDatabaseIdentity(client, identity)
    const value = await work(client)
    await client.query('COMMIT')
    return value
  } catch (error) {
    await client.query('ROLLBACK')
    throw error
  } finally {
    client.release()
  }
}

export async function lookupId(client: pg.PoolClient, type: string, code: string): Promise<string> {
  const result = await client.query<{ id: string }>(
    `SELECT lv.id FROM master_data.lookup_value lv
     JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
     WHERE lt.code = $1 AND lv.code = $2 AND lt.deleted_at IS NULL AND lv.deleted_at IS NULL
       AND lt.is_active AND lv.is_active LIMIT 1`, [type, code],
  )
  if (!result.rows[0]) throw new Error(`Required lookup value is missing: ${type}/${code}`)
  return result.rows[0].id
}
