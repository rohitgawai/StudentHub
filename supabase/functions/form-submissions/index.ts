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

interface SubmissionPayload {
  action?: 'upsert' | 'delete' | 'list' | 'analytics'
  admin_user_id?: string
  user_id?: string
  post_id?: string
  id?: string
  form_id?: string
  name?: string
  student_or_employee_id?: string
  department?: string
  year?: string
  mobile_number?: string
  answers?: Record<string, unknown>
  submitted_at?: string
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

  let payload: SubmissionPayload
  try {
    payload = await req.json()
  } catch {
    return corsError('Bad request: invalid JSON', 400)
  }

  const action = payload.action

  if (action === 'upsert') {
    const postId = payload.post_id?.trim()
    const userId = payload.user_id?.trim()
    if (!postId || !userId) {
      return corsError('Missing post_id or user_id', 400)
    }

    const row = {
      id: payload.id?.trim() || `sub_${postId}_${userId}`,
      post_id: postId,
      form_id: payload.form_id ?? '',
      user_id: userId,
      name: payload.name ?? '',
      student_or_employee_id: payload.student_or_employee_id ?? '',
      department: payload.department ?? '',
      year: payload.year ?? '',
      mobile_number: payload.mobile_number ?? '',
      answers: payload.answers ?? {},
      submitted_at: payload.submitted_at ?? new Date().toISOString(),
    }

    const { error } = await supabase
      .from('form_submissions')
      .upsert(row, { onConflict: 'id' })

    if (error) {
      console.error('form-submissions upsert failed', error.message)
      return corsError('Failed to save submission', 500)
    }
    return corsResponse({ ok: true, id: row.id })
  }

  if (action === 'delete') {
    const postId = payload.post_id?.trim()
    const userId = payload.user_id?.trim()
    if (!postId || !userId) {
      return corsError('Missing post_id or user_id', 400)
    }

    const { error } = await supabase
      .from('form_submissions')
      .delete()
      .eq('post_id', postId)
      .eq('user_id', userId)

    if (error) {
      console.error('form-submissions delete failed', error.message)
      return corsError('Failed to delete submission', 500)
    }
    return corsResponse({ ok: true })
  }

  // Admin analytics: returns timestamps/IDs only (no personal fields).
  if (action === 'analytics') {
    const adminUserId = payload.admin_user_id?.trim()
    if (!adminUserId || !(await isAdmin(adminUserId))) {
      return corsError('Forbidden', 403)
    }

    const { data, error } = await supabase
      .from('form_submissions')
      .select('id, submitted_at, updated_at')
      .order('submitted_at', { ascending: false })
      .limit(5000)

    if (error) {
      console.error('form-submissions analytics failed', error.message)
      return corsError('Failed to fetch submission analytics', 500)
    }
    return corsResponse({ submissions: data ?? [] })
  }

  // Regular user list: returns ONLY the caller's own submissions plus
  // submissions for posts authored by the caller. Admins get the latest 500.
  if (action === 'list') {
    const userId = payload.user_id?.trim()
    if (!userId) {
      return corsError('Missing user_id', 400)
    }

    if (await isAdmin(userId)) {
      const { data, error } = await supabase
        .from('form_submissions')
        .select('*')
        .order('submitted_at', { ascending: false })
        .limit(500)
      if (error) {
        console.error('form-submissions admin list failed', error.message)
        return corsError('Failed to fetch submissions', 500)
      }
      return corsResponse({ submissions: data ?? [] })
    }

    const { data: authoredPosts, error: postsErr } = await supabase
      .from('posts')
      .select('id')
      .eq('author_id', userId)

    if (postsErr) {
      console.error('form-submissions authored posts lookup failed', postsErr.message)
      return corsError('Failed to fetch submissions', 500)
    }

    const ownedPostIds = (authoredPosts ?? [])
      .map((p: { id?: string }) => p.id)
      .filter((id): id is string => Boolean(id))

    const byId = new Map<string, Record<string, unknown>>()

    const { data: ownRows, error: ownErr } = await supabase
      .from('form_submissions')
      .select('*')
      .eq('user_id', userId)
      .order('submitted_at', { ascending: false })
      .limit(200)

    if (ownErr) {
      console.error('form-submissions own list failed', ownErr.message)
      return corsError('Failed to fetch submissions', 500)
    }
    for (const row of ownRows ?? []) {
      const id = String((row as Record<string, unknown>).id ?? '')
      if (id) byId.set(id, row as Record<string, unknown>)
    }

    if (ownedPostIds.length > 0) {
      const { data: hostedRows, error: hostedErr } = await supabase
        .from('form_submissions')
        .select('*')
        .in('post_id', ownedPostIds)
        .order('submitted_at', { ascending: false })
        .limit(500)

      if (hostedErr) {
        console.error('form-submissions hosted list failed', hostedErr.message)
        return corsError('Failed to fetch submissions', 500)
      }
      for (const row of hostedRows ?? []) {
        const id = String((row as Record<string, unknown>).id ?? '')
        if (id) byId.set(id, row as Record<string, unknown>)
      }
    }

    const merged = Array.from(byId.values()).sort((a, b) => {
      const ta = Date.parse(String(a.submitted_at ?? '')) || 0
      const tb = Date.parse(String(b.submitted_at ?? '')) || 0
      return tb - ta
    })

    return corsResponse({ submissions: merged })
  }

  return corsError('Unknown action', 400)
})
