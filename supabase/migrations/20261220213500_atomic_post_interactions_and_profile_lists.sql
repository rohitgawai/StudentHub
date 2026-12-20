-- Persist cancelled_event_ids and hidden_post_ids on public.profiles, and add
-- atomic, idempotent RPCs for event registrations, congratulations, and views
-- so concurrent updates never overwrite each other via full-row upserts.

alter table public.profiles
  add column if not exists cancelled_event_ids text[] not null default '{}',
  add column if not exists hidden_post_ids text[] not null default '{}';

create or replace function public.toggle_post_registration(
  p_post_id text,
  p_user_id text,
  p_registered boolean
)
returns table(registered_user_ids text[])
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  update public.posts
  set registered_user_ids = case
    when p_registered and not (p_user_id = any(coalesce(posts.registered_user_ids, '{}'::text[])))
      then array_append(coalesce(posts.registered_user_ids, '{}'::text[]), p_user_id)
    when not p_registered and (p_user_id = any(coalesce(posts.registered_user_ids, '{}'::text[])))
      then array_remove(coalesce(posts.registered_user_ids, '{}'::text[]), p_user_id)
    else coalesce(posts.registered_user_ids, '{}'::text[])
  end
  where id = p_post_id
  returning posts.registered_user_ids;
end;
$$;

create or replace function public.toggle_post_congratulate(
  p_post_id text,
  p_user_id text,
  p_congratulated boolean
)
returns table(congratulate_count integer, congratulated_user_ids text[])
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  update public.posts
  set
    congratulated_user_ids = case
      when p_congratulated and not (p_user_id = any(coalesce(posts.congratulated_user_ids, '{}'::text[])))
        then array_append(coalesce(posts.congratulated_user_ids, '{}'::text[]), p_user_id)
      when not p_congratulated and (p_user_id = any(coalesce(posts.congratulated_user_ids, '{}'::text[])))
        then array_remove(coalesce(posts.congratulated_user_ids, '{}'::text[]), p_user_id)
      else coalesce(posts.congratulated_user_ids, '{}'::text[])
    end,
    congratulate_count = case
      when p_congratulated and not (p_user_id = any(coalesce(posts.congratulated_user_ids, '{}'::text[])))
        then coalesce(posts.congratulate_count, 0) + 1
      when not p_congratulated and (p_user_id = any(coalesce(posts.congratulated_user_ids, '{}'::text[])))
        then greatest(0, coalesce(posts.congratulate_count, 0) - 1)
      else coalesce(posts.congratulate_count, 0)
    end
  where id = p_post_id
  returning posts.congratulate_count, posts.congratulated_user_ids;
end;
$$;

create or replace function public.record_post_view(
  p_post_id text,
  p_user_id text
)
returns table(view_count integer, viewed_user_ids jsonb)
language plpgsql
security definer
set search_path = public
as $$
begin
  return query
  update public.posts
  set
    viewed_user_ids = case
      when not (coalesce(posts.viewed_user_ids, '[]'::jsonb) @> to_jsonb(p_user_id))
        then coalesce(posts.viewed_user_ids, '[]'::jsonb) || to_jsonb(p_user_id)
      else coalesce(posts.viewed_user_ids, '[]'::jsonb)
    end,
    view_count = case
      when not (coalesce(posts.viewed_user_ids, '[]'::jsonb) @> to_jsonb(p_user_id))
        then greatest(
          coalesce(posts.view_count, 0) + 1,
          jsonb_array_length(coalesce(posts.viewed_user_ids, '[]'::jsonb)) + 1
        )
      else coalesce(posts.view_count, 0)
    end
  where id = p_post_id
  returning posts.view_count, posts.viewed_user_ids;
end;
$$;

grant execute on function public.toggle_post_registration(text, text, boolean) to anon, authenticated;
grant execute on function public.toggle_post_congratulate(text, text, boolean) to anon, authenticated;
grant execute on function public.record_post_view(text, text) to anon, authenticated;
