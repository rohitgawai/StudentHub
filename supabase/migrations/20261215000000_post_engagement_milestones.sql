-- Track highest notified engagement milestone per post so creators are
-- notified only once per threshold (10+, 25+, 50+, 100+, etc.).
alter table public.posts add column if not exists notified_like_milestone integer not null default 0;
alter table public.posts add column if not exists notified_save_milestone integer not null default 0;
