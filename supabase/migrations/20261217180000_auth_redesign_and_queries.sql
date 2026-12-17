-- Auth Redesign, Default Password Backfill, Uniqueness, Device Recovery & Support Queries

create extension if not exists pgcrypto with schema extensions;

-- 1. Soft-mark any duplicate email/mobile stub rows before adding unique indexes
--    (preserves the most complete profile: MIT ID > completed onboarding > verified > newest).
alter table public.profiles disable trigger guard_profiles_roles;

with ranked_email as (
  select
    user_id,
    row_number() over (
      partition by lower(trim(email))
      order by
        (case when coalesce(student_or_employee_id, '') <> '' then 4 else 0 end) +
        (case when coalesce(has_completed_progressive_form, false) then 2 else 0 end) +
        (case when coalesce(is_verified, false) then 1 else 0 end) desc,
        updated_at desc
    ) as rn
  from public.profiles
  where coalesce(trim(email), '') <> ''
    and not ('deleted' = any(coalesce(roles, '{}')))
)
update public.profiles p
set roles = ARRAY['deleted'],
    name = '[DELETED USER]',
    updated_at = now()
from ranked_email r
where p.user_id = r.user_id
  and r.rn > 1;

with ranked_mobile as (
  select
    user_id,
    row_number() over (
      partition by right(regexp_replace(mobile_number, '\D', '', 'g'), 10)
      order by
        (case when coalesce(student_or_employee_id, '') <> '' then 4 else 0 end) +
        (case when coalesce(has_completed_progressive_form, false) then 2 else 0 end) +
        (case when coalesce(is_verified, false) then 1 else 0 end) desc,
        updated_at desc
    ) as rn
  from public.profiles
  where length(regexp_replace(coalesce(mobile_number, ''), '\D', '', 'g')) >= 10
    and not ('deleted' = any(coalesce(roles, '{}')))
)
update public.profiles p
set roles = ARRAY['deleted'],
    name = '[DELETED USER]',
    updated_at = now()
from ranked_mobile r
where p.user_id = r.user_id
  and r.rn > 1;

alter table public.profiles enable trigger guard_profiles_roles;

-- 2. Unique partial indexes preventing duplicate emails and mobile numbers
create unique index if not exists idx_profiles_unique_email
  on public.profiles (lower(trim(email)))
  where coalesce(trim(email), '') <> ''
    and not ('deleted' = any(coalesce(roles, '{}')));

create unique index if not exists idx_profiles_unique_mobile
  on public.profiles (right(regexp_replace(mobile_number, '\D', '', 'g'), 10))
  where length(regexp_replace(coalesce(mobile_number, ''), '\D', '', 'g')) >= 10
    and not ('deleted' = any(coalesce(roles, '{}')));

-- 3. Backfill default 8-char password ('12345678') for any active profile
--    that does not yet have credentials so existing users are never logged out.
insert into public.profile_credentials (user_id, password_hash, created_device_id)
select
  p.user_id,
  extensions.crypt('12345678', extensions.gen_salt('bf', 10)),
  coalesce(nullif(p.active_device_id, ''), '')
from public.profiles p
where not ('deleted' = any(coalesce(p.roles, '{}')))
  and not exists (
    select 1 from public.profile_credentials c where c.user_id = p.user_id
  )
on conflict (user_id) do nothing;

update public.profiles p
set has_password = true
where not ('deleted' = any(coalesce(p.roles, '{}')))
  and coalesce(p.has_password, false) = false
  and exists (
    select 1 from public.profile_credentials c where c.user_id = p.user_id
  );

-- 4. RPC: Check email, mobile, and MIT ID availability before account creation
create or replace function public.check_registration_availability(
  p_email text default '',
  p_mobile text default '',
  p_mit_id text default '',
  p_exclude_user_id text default ''
)
returns jsonb
language plpgsql
security definer
as $$
declare
  v_email text := lower(trim(coalesce(p_email, '')));
  v_mobile text := right(regexp_replace(coalesce(p_mobile, ''), '\D', '', 'g'), 10);
  v_mit_id text := upper(trim(coalesce(p_mit_id, '')));
  v_email_taken boolean := false;
  v_mobile_taken boolean := false;
  v_mit_taken boolean := false;
begin
  if v_email <> '' then
    select exists(
      select 1 from public.profiles
      where lower(trim(email)) = v_email
        and user_id <> coalesce(p_exclude_user_id, '')
        and not ('deleted' = any(coalesce(roles, '{}')))
    ) into v_email_taken;
  end if;

  if length(v_mobile) >= 10 then
    select exists(
      select 1 from public.profiles
      where length(regexp_replace(coalesce(mobile_number, ''), '\D', '', 'g')) >= 10
        and right(regexp_replace(mobile_number, '\D', '', 'g'), 10) = v_mobile
        and user_id <> coalesce(p_exclude_user_id, '')
        and not ('deleted' = any(coalesce(roles, '{}')))
    ) into v_mobile_taken;
  end if;

  if v_mit_id <> '' then
    select exists(
      select 1 from public.profiles
      where upper(trim(student_or_employee_id)) = v_mit_id
        and user_id <> coalesce(p_exclude_user_id, '')
        and not ('deleted' = any(coalesce(roles, '{}')))
    ) into v_mit_taken;
  end if;

  return jsonb_build_object(
    'email_available', not v_email_taken,
    'mobile_available', not v_mobile_taken,
    'mit_id_available', not v_mit_taken
  );
end;
$$;

-- 5. RPC: Lookup profile by Email or Mobile Number for Log In
create or replace function public.lookup_profile_for_login(p_identifier text)
returns setof public.profiles
language plpgsql
security definer
as $$
declare
  v_raw text := trim(coalesce(p_identifier, ''));
  v_lower text := lower(v_raw);
  v_digits text := right(regexp_replace(v_raw, '\D', '', 'g'), 10);
begin
  if v_raw = '' then
    return;
  end if;

  if position('@' in v_lower) > 0 then
    return query
    select *
    from public.profiles
    where lower(trim(email)) = v_lower
      and not ('deleted' = any(coalesce(roles, '{}')))
    order by has_completed_progressive_form desc, updated_at desc
    limit 1;
  elsif length(v_digits) >= 10 then
    return query
    select *
    from public.profiles
    where length(regexp_replace(coalesce(mobile_number, ''), '\D', '', 'g')) >= 10
      and right(regexp_replace(mobile_number, '\D', '', 'g'), 10) = v_digits
      and not ('deleted' = any(coalesce(roles, '{}')))
    order by has_completed_progressive_form desc, updated_at desc
    limit 1;
  end if;
end;
$$;

-- 6. RPC: Recover active session by persistent Android device ID (for reinstalls)
create or replace function public.recover_session_by_device(p_device_id text)
returns setof public.profiles
language plpgsql
security definer
as $$
declare
  v_dev text := trim(coalesce(p_device_id, ''));
begin
  if v_dev = '' then
    return;
  end if;

  return query
  select *
  from public.profiles
  where active_device_id = v_dev
    and coalesce(has_completed_progressive_form, false) = true
    and not ('deleted' = any(coalesce(roles, '{}')))
  order by updated_at desc
  limit 1;
end;
$$;

-- 7. Support Queries table (Forgot Password -> Send to Administration, etc.)
create table if not exists public.support_queries (
  id uuid primary key default gen_random_uuid(),
  query_type text not null default 'forgot_password',
  email text not null default '',
  user_id text not null default '',
  user_name text not null default '',
  student_or_employee_id text not null default '',
  message text not null default '',
  status text not null default 'pending',
  admin_reply text not null default '',
  replied_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_support_queries_status_created
  on public.support_queries (status, created_at desc);

alter table public.support_queries enable row level security;

drop policy if exists "support_queries: read" on public.support_queries;
create policy "support_queries: read"
  on public.support_queries for select to anon, authenticated using (true);

drop policy if exists "support_queries: insert" on public.support_queries;
create policy "support_queries: insert"
  on public.support_queries for insert to anon, authenticated with check (true);

drop policy if exists "support_queries: update" on public.support_queries;
create policy "support_queries: update"
  on public.support_queries for update to anon, authenticated using (true) with check (true);

-- 8. Targeted user messaging support on broadcasts
alter table public.broadcasts
  add column if not exists target_user_id text default null;

create index if not exists idx_broadcasts_target_user
  on public.broadcasts (target_user_id)
  where target_user_id is not null;
