-- Add device_id to support_queries so logged-out forgot-password requests
-- can still receive OS push replies on the exact requesting device, and
-- repair any previously mis-tagged dm_* rows in broadcasts.

alter table public.support_queries
  add column if not exists device_id text not null default '';

update public.broadcasts
set branch = 'USER:' || target_user_id
where target_user_id is not null
  and target_user_id <> ''
  and branch = 'ALL';
