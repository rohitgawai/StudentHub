-- Add post view tracking columns for notices/posts/galleries
alter table public.posts add column if not exists view_count integer not null default 0;
alter table public.posts add column if not exists viewed_user_ids jsonb not null default '[]'::jsonb;
