/// <reference path="../deno.d.ts" />
import { createClient } from 'jsr:@supabase/supabase-js@2.45.0'

const supabaseUrl = Deno.env.get('SUPABASE_URL')
const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')

if (!supabaseUrl || !supabaseServiceKey) {
  console.error('Missing required environment variables: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY')
  Deno.exit(1)
}

const supabase = createClient(supabaseUrl, supabaseServiceKey)

const ALLOWED_ORIGIN = Deno.env.get('ALLOWED_ORIGIN') ?? '*'

const corsHeaders = {
  'Access-Control-Allow-Origin': ALLOWED_ORIGIN,
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-push-secret',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Max-Age': '86400',
} as const

function corsResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json', ...corsHeaders },
  })
}

function corsError(message: string, status = 400): Response {
  return corsResponse({ error: message }, status)
}

interface ReportPayload {
  action?: 'submit' | 'list' | 'update_status'
  admin_user_id?: string
  report_id?: string
  status?: 'pending' | 'resolved' | 'dismissed' | 'warned'
  id?: string
  post_id?: string
  post_content?: string
  author_name?: string
  author_id?: string
  reporter_name?: string
  reporter_id?: string
  reason?: string
  created_at?: string
}

async function isAdmin(userId: string): Promise<boolean> {
  const { data, error } = await supabase
    .from('profiles')
    .select('roles')
    .eq('user_id', userId)
    .limit(1)
  if (error || !data || data.length === 0) return false
  const roles = (data[0].roles ?? []) as string[]
  return roles.some((r) => r.toLowerCase() === 'admin')
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  const secret = Deno.env.get('PUSH_SECRET')
  if (!secret || req.headers.get('X-Push-Secret') !== secret) {
    return corsError('Unauthorized', 401)
  }

  if (req.method !== 'POST') {
    return corsError('Method not allowed', 405)
  }

  let payload: ReportPayload
  try {
    payload = await req.json()
  } catch {
    return corsError('Bad request: invalid JSON', 400)
  }

  const action = payload.action

  if (action === 'submit') {
    const postId = payload.post_id?.trim()
    const reporterId = payload.reporter_id?.trim()
    const reason = payload.reason?.trim()
    if (!postId || !reporterId || !reason) {
      return corsError('Missing post_id, reporter_id, or reason', 400)
    }

    const row = {
      id: payload.id?.trim() || `report_${Date.now()}_${postId}`,
      post_id: postId,
      post_content: payload.post_content ?? '',
      author_name: payload.author_name ?? '',
      author_id: payload.author_id ?? '',
      reporter_name: payload.reporter_name ?? '',
      reporter_id: reporterId,
      reason,
      status: 'pending',
      created_at: payload.created_at ?? new Date().toISOString(),
    }

    const { error } = await supabase.from('reported_posts').insert(row)
    if (error) {
      console.error('reported-posts submit failed', error.message)
      return corsError('Failed to submit report', 500)
    }
    return corsResponse({ ok: true, id: row.id })
  }

  if (action === 'list') {
    const adminUserId = payload.admin_user_id?.trim()
    if (!adminUserId || !(await isAdmin(adminUserId))) {
      return corsError('Forbidden', 403)
    }

    const { data, error } = await supabase
      .from('reported_posts')
      .select('*')
      .order('created_at', { ascending: false })
      .limit(500)

    if (error) {
      console.error('reported-posts list failed', error.message)
      return corsError('Failed to fetch reports', 500)
    }
    return corsResponse({ reports: data ?? [] })
  }

  if (action === 'update_status') {
    const adminUserId = payload.admin_user_id?.trim()
    const reportId = payload.report_id?.trim()
    const status = payload.status
    const allowedStatuses = new Set(['pending', 'resolved', 'dismissed', 'warned'])
    if (!adminUserId || !(await isAdmin(adminUserId))) {
      return corsError('Forbidden', 403)
    }
    if (!reportId || !status || !allowedStatuses.has(status)) {
      return corsError('Missing or invalid report_id or status', 400)
    }

    const { error } = await supabase
      .from('reported_posts')
      .update({ status })
      .eq('id', reportId)

    if (error) {
      console.error('reported-posts update_status failed', error.message)
      return corsError('Failed to update report status', 500)
    }
    return corsResponse({ ok: true })
  }

  return corsError('Unknown action', 400)
})
