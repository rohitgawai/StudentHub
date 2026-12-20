-- Safely add created_at to public.profiles without overwriting any existing data.
-- Existing rows are NOT stamped with now(); only NULL rows are backfilled
-- with their real signup timestamp from auth.users.

alter table public.profiles
  add column if not exists created_at timestamptz;

update public.profiles p
set created_at = u.created_at
from auth.users u
where p.user_id = u.id::text
  and p.created_at is null
  and u.created_at is not null;

-- Set default only for future signups
alter table public.profiles
  alter column created_at set default now();
