begin;

create table public.community_suspensions (
  user_id uuid primary key references auth.users on delete cascade,
  suspended_until timestamptz not null
);
alter table public.community_suspensions enable row level security;
revoke all on public.community_suspensions from public, anon, authenticated;

create function public.open_reporter_count(target_author uuid) returns bigint
language sql stable security definer set search_path = '' as $$
  select count(distinct r.reporter_id)
  from public.reports r
  where r.resolved_at is null
    and r.created_at >= now() - interval '7 days'
    and r.reporter_id <> target_author
    and case r.target_type
      when 'debate' then exists(select 1 from public.debates d where d.id = r.target_id and d.author_id = target_author)
      when 'comment' then exists(select 1 from public.comments c where c.id = r.target_id and c.author_id = target_author)
      when 'poll' then exists(select 1 from public.polls p where p.id = r.target_id and p.author_id = target_author)
      else false
    end
$$;
revoke all on function public.open_reporter_count(uuid) from public, anon, authenticated;

create function public.suspend_reported_contributor(kind text, target uuid, reason_arg text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  account uuid;
  expires timestamptz := now() + interval '24 hours';
begin
  if not public.has_team_role(array['moderator','admin']::public.team_role[]) then
    raise exception 'Forbidden' using errcode='42501';
  end if;
  if coalesce(char_length(trim(reason_arg)),0) not between 1 and 1000 then
    raise exception 'Invalid reason';
  end if;
  case kind
    when 'debate' then select author_id into account from public.debates where id = target;
    when 'comment' then select author_id into account from public.comments where id = target;
    when 'poll' then select author_id into account from public.polls where id = target;
    else return false;
  end case;
  if account is null or account = auth.uid() or public.open_reporter_count(account) < 3 then
    return false;
  end if;
  insert into public.community_suspensions(user_id,suspended_until) values(account,expires)
    on conflict (user_id) do update set suspended_until = excluded.suspended_until
    where public.community_suspensions.suspended_until <= now();
  if not found then return false; end if;
  insert into public.moderation_actions(reviewer_id,target_type,target_id,action,rationale)
    values(auth.uid(),'community_suspension',target,'rejected',trim(reason_arg));
  return true;
end $$;
revoke all on function public.suspend_reported_contributor(text,uuid,text) from public, anon;
grant execute on function public.suspend_reported_contributor(text,uuid,text) to authenticated;

create function public.reject_suspended_submission() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() = new.author_id and exists(
    select 1 from public.community_suspensions s
    where s.user_id = new.author_id and s.suspended_until > now()
  ) then raise exception 'Community suspension' using errcode='42501'; end if;
  return new;
end $$;
revoke all on function public.reject_suspended_submission() from public, anon, authenticated;

create trigger suspended_debate before insert or update on public.debates
  for each row execute function public.reject_suspended_submission();
create trigger suspended_comment before insert or update on public.comments
  for each row execute function public.reject_suspended_submission();
create trigger suspended_poll before insert or update on public.polls
  for each row execute function public.reject_suspended_submission();

drop function public.pending_reviews(integer);
create function public.pending_reviews(page_size integer default 30)
returns table(kind text,id uuid,content text,created_at timestamptz,reporter_count bigint)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.has_team_role(array['moderator','admin']::public.team_role[]) then
    raise exception 'Forbidden' using errcode='42501';
  end if;
  return query
    select candidates.kind,candidates.id,candidates.content,candidates.created_at,public.open_reporter_count(candidates.author_id) from (
      select 'debate'::text as kind,d.id,d.title || E'\n' || d.body as content,d.created_at,d.author_id from public.debates d
      where d.status='pending' or exists(select 1 from public.reports r where r.target_type='debate' and r.target_id=d.id and r.resolved_at is null)
      union all
      select 'comment',c.id,c.body,c.created_at,c.author_id from public.comments c
      where c.status='pending' or exists(select 1 from public.reports r where r.target_type='comment' and r.target_id=c.id and r.resolved_at is null)
      union all
      select 'poll',p.id,p.question,p.created_at,p.author_id from public.polls p
      where p.status='pending' or exists(select 1 from public.reports r where r.target_type='poll' and r.target_id=p.id and r.resolved_at is null)
    ) candidates order by candidates.created_at asc,candidates.id limit greatest(1,least(page_size,100));
end $$;

revoke all on function public.pending_reviews(integer) from public, anon;
grant execute on function public.pending_reviews(integer) to authenticated;

commit;
