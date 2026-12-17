-- Add saved_user_ids to public.posts and provide atomic, idempotent RPCs
-- for toggling likes and saves without full-row upsert race conditions.
alter table public.posts
  add column if not exists saved_user_ids jsonb not null default '[]'::jsonb;

create or replace function public.toggle_post_like(
  p_post_id text,
  p_user_id text,
  p_liked boolean
)
returns table(like_count integer, liked_user_ids jsonb)
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  update public.posts
  set
    liked_user_ids = case
      when p_liked and not (coalesce(posts.liked_user_ids, '[]'::jsonb) @> to_jsonb(p_user_id))
        then coalesce(posts.liked_user_ids, '[]'::jsonb) || to_jsonb(p_user_id)
      when not p_liked and (coalesce(posts.liked_user_ids, '[]'::jsonb) @> to_jsonb(p_user_id))
        then coalesce((
          select jsonb_agg(elem)
          from jsonb_array_elements(coalesce(posts.liked_user_ids, '[]'::jsonb)) elem
          where elem <> to_jsonb(p_user_id)
        ), '[]'::jsonb)
      else coalesce(posts.liked_user_ids, '[]'::jsonb)
    end,
    like_count = case
      when p_liked and not (coalesce(posts.liked_user_ids, '[]'::jsonb) @> to_jsonb(p_user_id))
        then coalesce(posts.like_count, 0) + 1
      when not p_liked and (coalesce(posts.liked_user_ids, '[]'::jsonb) @> to_jsonb(p_user_id))
        then greatest(0, coalesce(posts.like_count, 0) - 1)
      else coalesce(posts.like_count, 0)
    end
  where id = p_post_id
  returning posts.like_count, posts.liked_user_ids;
end;
$$;

create or replace function public.toggle_post_save(
  p_post_id text,
  p_user_id text,
  p_saved boolean
)
returns table(save_count integer, saved_user_ids jsonb)
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  update public.posts
  set
    saved_user_ids = case
      when p_saved and not (coalesce(posts.saved_user_ids, '[]'::jsonb) @> to_jsonb(p_user_id))
        then coalesce(posts.saved_user_ids, '[]'::jsonb) || to_jsonb(p_user_id)
      when not p_saved and (coalesce(posts.saved_user_ids, '[]'::jsonb) @> to_jsonb(p_user_id))
        then coalesce((
          select jsonb_agg(elem)
          from jsonb_array_elements(coalesce(posts.saved_user_ids, '[]'::jsonb)) elem
          where elem <> to_jsonb(p_user_id)
        ), '[]'::jsonb)
      else coalesce(posts.saved_user_ids, '[]'::jsonb)
    end,
    save_count = case
      when p_saved and not (coalesce(posts.saved_user_ids, '[]'::jsonb) @> to_jsonb(p_user_id))
        then coalesce(posts.save_count, 0) + 1
      when not p_saved and (coalesce(posts.saved_user_ids, '[]'::jsonb) @> to_jsonb(p_user_id))
        then greatest(0, coalesce(posts.save_count, 0) - 1)
      else coalesce(posts.save_count, 0)
    end
  where id = p_post_id
  returning posts.save_count, posts.saved_user_ids;
end;
$$;

grant execute on function public.toggle_post_like(text, text, boolean) to anon, authenticated;
grant execute on function public.toggle_post_save(text, text, boolean) to anon, authenticated;
