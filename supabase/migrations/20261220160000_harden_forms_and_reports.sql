-- Lock down direct anon access to `reported_posts` and `form_submissions`.
--
-- IMPORTANT DEPLOY ORDER:
--   1. Deploy the new Edge Functions first:
--        supabase functions deploy reported-posts
--        supabase functions deploy form-submissions
--   2. Ship/update the StudentHub app and Admin Panel builds that call them.
--   3. Apply this migration once clients are updated so older APKs don't fail.
--
-- Both tables keep RLS enabled with no anon/authenticated policies, so only
-- server-side Edge Functions using the service_role key can read or write them.

alter table public.reported_posts enable row level security;
drop policy if exists "reported_posts: manage" on public.reported_posts;
drop policy if exists "reported_posts: select" on public.reported_posts;
drop policy if exists "reported_posts: insert" on public.reported_posts;
drop policy if exists "reported_posts: update" on public.reported_posts;
drop policy if exists "reported_posts: delete" on public.reported_posts;

alter table public.form_submissions enable row level security;
drop policy if exists "form_submissions: manage" on public.form_submissions;
drop policy if exists "form_submissions: select" on public.form_submissions;
drop policy if exists "form_submissions: insert" on public.form_submissions;
drop policy if exists "form_submissions: update" on public.form_submissions;
drop policy if exists "form_submissions: delete" on public.form_submissions;
