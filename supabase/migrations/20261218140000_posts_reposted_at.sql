-- Add reposted_at timestamp so authors can bump a post back to the top of
-- the chronological feed while preserving its original created_at date.
alter table public.posts
  add column if not exists reposted_at timestamptz;
