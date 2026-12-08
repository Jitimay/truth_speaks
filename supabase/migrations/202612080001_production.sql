begin;

-- ---------------------------------------------------------------------------
-- Rate limits: bounded storage and a daily TruthBot quota.
-- ---------------------------------------------------------------------------

create function public.consume_window(actor uuid, operation text, maximum integer, unit text)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare
  n integer;
  started timestamptz := date_trunc(unit, clock_timestamp());
begin
  if actor is null or unit not in ('minute','hour','day') then return false; end if;
  -- Each call purges the caller's expired windows, so the table stays small
  -- without a scheduled job. The primary key starts with user_id.
  delete from public.rate_windows
  where user_id = actor and window_start < clock_timestamp() - interval '2 days';
  insert into public.rate_windows(user_id,action,window_start,request_count)
  values (actor,operation,started,1)
  on conflict (user_id,action,window_start)
  do update set request_count = public.rate_windows.request_count+1
  where public.rate_windows.request_count < maximum
  returning request_count into n;
  return n is not null;
end $$;
revoke all on function public.consume_window(uuid,text,integer,text) from public, anon, authenticated;

create or replace function public.consume_limit(actor uuid, operation text, maximum integer) returns boolean
language sql security definer set search_path = ''
as $$ select public.consume_window(actor, operation, maximum, 'minute') $$;
revoke all on function public.consume_limit(uuid,text,integer) from public, anon, authenticated;

create or replace function public.consume_truthbot_quota() returns boolean
language plpgsql volatile security definer set search_path = ''
as $$
begin
  if not public.consume_window(auth.uid(),'truthbot',6,'minute') then return false; end if;
  return public.consume_window(auth.uid(),'truthbot:day',100,'day');
end $$;
revoke all on function public.consume_truthbot_quota() from public, anon;
grant execute on function public.consume_truthbot_quota() to authenticated;

-- ---------------------------------------------------------------------------
-- Display names must not impersonate the labels the app shows for
-- anonymous or unnamed authors. NOT VALID keeps existing rows loadable; they
-- are checked again on their next update.
-- ---------------------------------------------------------------------------

alter table public.profiles add constraint profile_name_not_reserved
  check (lower(trim(display_name)) not in ('anonyme','anonymous','participant','truthbot','truthspeaks'))
  not valid;

-- ---------------------------------------------------------------------------
-- Blocking that preserves anonymity.
--
-- A block applies only to content published under a name. Anonymous content
-- and polls (whose authors are never shown) are unaffected in both
-- directions; otherwise the content that disappears after a block would
-- reveal who wrote it. Blocks are created from a named contribution so the
-- client never needs, or learns, an account id it has not already seen.
-- ---------------------------------------------------------------------------

create function public.named_block(viewer uuid, author uuid, anonymous boolean) returns boolean
language sql stable security definer set search_path = ''
as $$ select not anonymous and public.has_block(viewer, author) $$;
revoke all on function public.named_block(uuid,uuid,boolean) from public, anon, authenticated;

revoke all on public.blocks from anon, authenticated;

drop function public.debate_feed(integer,timestamptz,uuid);
create function public.debate_feed(page_size integer default 20, before_at timestamptz default 'infinity', before_id uuid default 'ffffffff-ffff-ffff-ffff-ffffffffffff')
returns table(id uuid,title text,body text,category text,author_name text,own boolean,created_at timestamptz,comment_count bigint,liked boolean,blockable boolean)
language sql stable security definer set search_path = ''
as $$
  select d.id,d.title,d.body,d.category,case when d.anonymous then 'Anonyme' else coalesce(p.display_name,'Participant') end,
    d.author_id = auth.uid(),d.created_at,
    (select count(*) from public.comments c where c.debate_id=d.id and c.status='published' and not public.named_block(auth.uid(),c.author_id,c.anonymous)),
    exists(select 1 from public.reactions r where r.debate_id=d.id and r.user_id=auth.uid()),
    not d.anonymous and d.author_id <> auth.uid()
  from public.debates d left join public.profiles p on p.user_id=d.author_id
  where auth.uid() is not null and (d.status='published' or d.author_id=auth.uid())
    and not public.named_block(auth.uid(),d.author_id,d.anonymous) and (d.created_at,d.id)<(before_at,before_id)
  order by d.created_at desc,d.id desc limit greatest(1,least(page_size,50))
$$;

drop function public.debate_comments(uuid,integer,timestamptz,uuid);
create function public.debate_comments(debate uuid, page_size integer default 30, before_at timestamptz default 'infinity', before_id uuid default 'ffffffff-ffff-ffff-ffff-ffffffffffff')
returns table(id uuid,parent_id uuid,body text,author_name text,own boolean,created_at timestamptz,blockable boolean)
language sql stable security definer set search_path = ''
as $$
  select c.id,
    case when exists(select 1 from public.comments parent where parent.id=c.parent_id and parent.status='published'
      and not public.named_block(auth.uid(),parent.author_id,parent.anonymous)) then c.parent_id end,
    c.body,case when c.anonymous then 'Anonyme' else coalesce(p.display_name,'Participant') end,c.author_id=auth.uid(),c.created_at,
    not c.anonymous and c.author_id <> auth.uid()
  from public.comments c join public.debates d on d.id=c.debate_id left join public.profiles p on p.user_id=c.author_id
  where auth.uid() is not null and c.debate_id=debate and (d.status='published' or d.author_id=auth.uid())
    and (c.status='published' or c.author_id=auth.uid()) and not public.named_block(auth.uid(),d.author_id,d.anonymous)
    and not public.named_block(auth.uid(),c.author_id,c.anonymous) and (c.created_at,c.id)<(before_at,before_id)
  order by c.created_at desc,c.id desc limit greatest(1,least(page_size,50))
$$;

create or replace function public.save_comment(debate uuid, body_arg text, anonymous_arg boolean default false, parent uuid default null, target uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare result uuid;
begin
  if not public.consume_limit(auth.uid(),'comment',10) then raise exception 'Rate limit'; end if;
  if not exists(select 1 from public.debates d where d.id=debate and d.status='published'
    and not public.named_block(auth.uid(),d.author_id,d.anonymous)) then raise exception 'Unavailable'; end if;
  if parent is not null and not exists(select 1 from public.comments c where c.id=parent and c.debate_id=debate and c.status='published'
    and not public.named_block(auth.uid(),c.author_id,c.anonymous)) then raise exception 'Unavailable'; end if;
  if target is null then
    insert into public.comments(debate_id,author_id,parent_id,body,anonymous) values(debate,auth.uid(),parent,trim(body_arg),anonymous_arg) returning id into result;
    insert into public.activity_events(user_id,event_type,event_key) values(auth.uid(),'comment',result);
  else
    update public.comments set body=trim(body_arg),anonymous=anonymous_arg,status='pending' where id=target and debate_id=debate and author_id=auth.uid() returning id into result;
    if result is null then raise exception 'Unavailable'; end if;
  end if;
  return result;
end $$;

create or replace function public.set_debate_like(debate uuid, liked boolean) returns boolean
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.consume_limit(auth.uid(),'reaction',20) then raise exception 'Rate limit'; end if;
  if not exists(select 1 from public.debates d where d.id=debate and d.status='published'
    and not public.named_block(auth.uid(),d.author_id,d.anonymous)) then raise exception 'Unavailable'; end if;
  if liked then insert into public.reactions values(debate,auth.uid()) on conflict do nothing;
  else delete from public.reactions where debate_id=debate and user_id=auth.uid();
  end if;
  return liked;
end $$;

create or replace function public.vote_poll(poll uuid, choice uuid) returns boolean
language plpgsql security definer set search_path = ''
as $$
declare target public.polls%rowtype;
begin
  if not public.consume_limit(auth.uid(),'vote',20) then raise exception 'Rate limit'; end if;
  select * into target from public.polls where id=poll for share;
  if not found or target.status <> 'published' or (target.closes_at is not null and target.closes_at <= clock_timestamp())
    or not exists(select 1 from public.poll_options where poll_id=poll and id=choice) then return false; end if;
  insert into public.poll_votes(poll_id,option_id,voter_id) values(poll,choice,auth.uid()) on conflict do nothing;
  return found;
end $$;

create or replace function public.poll_feed(page_size integer default 20, before_at timestamptz default 'infinity', before_id uuid default 'ffffffff-ffff-ffff-ffff-ffffffffffff')
returns table(id uuid,question text,category text,closes_at timestamptz,created_at timestamptz,options jsonb,own_vote uuid)
language sql stable security definer set search_path = ''
as $$
  select p.id,p.question,p.category,p.closes_at,p.created_at,
    (select jsonb_agg(jsonb_build_object('id',o.id,'label',o.label,'votes',(select count(*) from public.poll_votes v where v.poll_id=p.id and v.option_id=o.id)) order by o.position) from public.poll_options o where o.poll_id=p.id),
    (select v.option_id from public.poll_votes v where v.poll_id=p.id and v.voter_id=auth.uid())
  from public.polls p where auth.uid() is not null and (p.status='published' or p.author_id=auth.uid())
    and (p.created_at,p.id)<(before_at,before_id)
  order by p.created_at desc,p.id desc limit greatest(1,least(page_size,50))
$$;

create or replace function public.report_content(kind text, target uuid, reason_arg text) returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  author uuid;
  hidden boolean := false;
begin
  if not public.consume_limit(auth.uid(),'report',6) then raise exception 'Rate limit'; end if;
  case kind
    when 'debate' then
      select d.author_id, public.named_block(auth.uid(),d.author_id,d.anonymous) into author, hidden
      from public.debates d where d.id=target and d.status='published';
    when 'comment' then
      select c.author_id, public.named_block(auth.uid(),c.author_id,c.anonymous) into author, hidden
      from public.comments c join public.debates d on d.id=c.debate_id
      where c.id=target and c.status='published' and d.status='published'
        and not public.named_block(auth.uid(),d.author_id,d.anonymous);
    when 'poll' then select p.author_id into author from public.polls p where p.id=target and p.status='published';
    else return false;
  end case;
  if author is null or hidden then return false; end if;
  insert into public.reports(reporter_id,target_type,target_id,reason) values(auth.uid(),kind,target,trim(reason_arg)) on conflict do nothing;
  return found;
end $$;

create function public.block_author(kind text, target uuid) returns boolean
language plpgsql security definer set search_path = ''
as $$
declare author uuid;
begin
  if not public.consume_limit(auth.uid(),'block',10) then raise exception 'Rate limit'; end if;
  case kind
    when 'debate' then
      select d.author_id into author from public.debates d
      where d.id=target and d.status='published' and not d.anonymous;
    when 'comment' then
      select c.author_id into author from public.comments c
      where c.id=target and c.status='published' and not c.anonymous;
    else return false;
  end case;
  if author is null or author = auth.uid() then return false; end if;
  insert into public.blocks(blocker_id,blocked_id) values(auth.uid(),author) on conflict do nothing;
  return true;
end $$;

create function public.blocked_accounts()
returns table(account uuid,display_name text)
language sql stable security definer set search_path = ''
as $$
  select b.blocked_id, coalesce(p.display_name,'Participant')
  from public.blocks b left join public.profiles p on p.user_id=b.blocked_id
  where b.blocker_id=auth.uid()
  order by 2, 1
$$;

create function public.unblock_account(account uuid) returns boolean
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.blocks where blocker_id=auth.uid() and blocked_id=account;
  return found;
end $$;

do $$
declare signature text;
begin
  foreach signature in array array[
    'debate_feed(integer,timestamptz,uuid)', 'debate_comments(uuid,integer,timestamptz,uuid)',
    'save_comment(uuid,text,boolean,uuid,uuid)', 'set_debate_like(uuid,boolean)',
    'vote_poll(uuid,uuid)', 'poll_feed(integer,timestamptz,uuid)', 'report_content(text,uuid,text)',
    'block_author(text,uuid)', 'blocked_accounts()', 'unblock_account(uuid)'
  ] loop
    execute 'revoke all on function public.' || signature || ' from public, anon';
    execute 'grant execute on function public.' || signature || ' to authenticated';
  end loop;
end $$;

commit;
