begin;

create type public.review_status as enum ('pending', 'published', 'rejected');
create type public.verification_status as enum ('unverified', 'false', 'confirmed', 'caution');
create type public.team_role as enum ('moderator', 'verifier', 'admin');

create table public.profiles (
  user_id uuid primary key references auth.users on delete cascade,
  display_name text not null check (char_length(trim(display_name)) between 1 and 50),
  locale text not null default 'fr' check (locale in ('fr','rn','en')),
  created_at timestamptz not null default now()
);
create table public.team_roles (
  user_id uuid not null references auth.users on delete cascade,
  role public.team_role not null,
  primary key (user_id, role)
);
create table public.alerts (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 5 and 200),
  claim text not null,
  explanation text not null,
  verification public.verification_status not null default 'unverified',
  reviewed_by uuid references auth.users on delete set null,
  published_at timestamptz,
  verified_at timestamptz,
  correction_note text,
  fictional boolean not null default false
);
create table public.alert_sources (
  id uuid primary key default gen_random_uuid(),
  alert_id uuid not null references public.alerts on delete cascade,
  title text not null,
  url text not null check (url ~ '^https?://[^[:space:]]+$'),
  publisher text,
  accessed_at timestamptz not null default now()
);
create table public.debates (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid() references auth.users on delete cascade,
  title text not null check (char_length(trim(title)) between 5 and 200),
  body text not null check (char_length(trim(body)) between 5 and 1500),
  category text not null check (char_length(trim(category)) between 1 and 60),
  anonymous boolean not null default false,
  status public.review_status not null default 'pending',
  created_at timestamptz not null default now()
);
create table public.comments (
  id uuid primary key default gen_random_uuid(),
  debate_id uuid not null references public.debates on delete cascade,
  author_id uuid not null default auth.uid() references auth.users on delete cascade,
  parent_id uuid,
  body text not null check (char_length(trim(body)) between 1 and 500),
  anonymous boolean not null default false,
  status public.review_status not null default 'pending',
  created_at timestamptz not null default now(),
  unique (debate_id,id),
  foreign key (debate_id,parent_id) references public.comments (debate_id,id) on delete cascade
);
create table public.blocks (
  blocker_id uuid not null default auth.uid() references auth.users on delete cascade,
  blocked_id uuid not null references auth.users on delete cascade,
  check (blocker_id <> blocked_id),
  primary key (blocker_id,blocked_id)
);
create table public.polls (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references auth.users on delete cascade,
  question text not null check (char_length(trim(question)) between 5 and 240),
  category text not null check (char_length(trim(category)) between 1 and 60),
  closes_at timestamptz,
  status public.review_status not null default 'pending',
  created_at timestamptz not null default now()
);
create table public.poll_options (
  id uuid primary key default gen_random_uuid(),
  poll_id uuid not null references public.polls on delete cascade,
  label text not null check (char_length(trim(label)) between 1 and 120),
  position smallint not null check (position between 1 and 6),
  unique (poll_id,position),
  unique (poll_id,id)
);
create unique index poll_option_labels on public.poll_options(poll_id, lower(trim(label)));
create table public.poll_votes (
  poll_id uuid not null references public.polls on delete cascade,
  option_id uuid not null,
  voter_id uuid not null references auth.users on delete cascade,
  created_at timestamptz not null default now(),
  primary key (poll_id,voter_id),
  foreign key (poll_id,option_id) references public.poll_options(poll_id,id) on delete cascade
);
create table public.reactions (
  debate_id uuid not null references public.debates on delete cascade,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  primary key (debate_id,user_id)
);
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null default auth.uid() references auth.users on delete cascade,
  target_type text not null check (target_type in ('debate','comment','poll')),
  target_id uuid not null,
  reason text not null check (char_length(trim(reason)) between 1 and 500),
  resolved_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index open_report_once on public.reports(reporter_id,target_type,target_id) where resolved_at is null;
create table public.moderation_actions (
  id uuid primary key default gen_random_uuid(),
  reviewer_id uuid references auth.users on delete set null,
  target_type text not null,
  target_id uuid not null,
  action public.review_status not null,
  rationale text not null,
  created_at timestamptz not null default now()
);
create table public.chat_threads (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users on delete cascade,
  created_at timestamptz not null default now()
);
create table public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  thread_id uuid not null references public.chat_threads on delete cascade,
  role text not null check (role in ('user','assistant')),
  content text not null check (char_length(content) between 1 and 8000),
  citations jsonb not null default '[]',
  created_at timestamptz not null default now()
);
create table public.challenges (
  id uuid primary key default gen_random_uuid(),
  prompt text not null,
  reviewed_answer text not null,
  published_at timestamptz
);
create table public.challenge_attempts (
  challenge_id uuid not null references public.challenges on delete cascade,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  response text not null check (char_length(trim(response)) between 12 and 1500),
  completed_at timestamptz not null default now(),
  primary key (challenge_id,user_id)
);
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient uuid not null references auth.users on delete cascade,
  target_type text not null check (target_type in ('alert','debate','poll')),
  target_id uuid not null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create table public.activity_events (
  user_id uuid not null references auth.users on delete cascade,
  event_type text not null,
  event_key uuid not null,
  created_at timestamptz not null default now(),
  primary key (user_id,event_type,event_key)
);
create table public.rate_windows (
  user_id uuid not null references auth.users on delete cascade,
  action text not null,
  window_start timestamptz not null,
  request_count integer not null,
  primary key (user_id,action,window_start)
);
create index alert_date on public.alerts(published_at desc);
create index debate_feed on public.debates(status,created_at desc,id);
create index comment_feed on public.comments(debate_id,status,created_at,id);
create index poll_feed on public.polls(status,created_at desc,id);
create index poll_option_totals on public.poll_votes(poll_id,option_id);
create index chat_timeline on public.chat_messages(thread_id,created_at,id);
create index notification_inbox on public.notifications(recipient,created_at desc);

do $$
declare relation text;
begin
  foreach relation in array array['profiles','team_roles','alerts','alert_sources','debates','comments','blocks','polls','poll_options','poll_votes','reactions','reports','moderation_actions','chat_threads','chat_messages','challenges','challenge_attempts','notifications','activity_events','rate_windows']
  loop
    execute format('alter table public.%I enable row level security',relation);
    execute format('revoke all on public.%I from anon, authenticated',relation);
  end loop;
end $$;

create function public.has_team_role(allowed public.team_role[]) returns boolean
language sql stable security definer set search_path = ''
as $$ select exists(select 1 from public.team_roles where user_id = auth.uid() and role = any(allowed)) $$;
revoke all on function public.has_team_role(public.team_role[]) from public;
grant execute on function public.has_team_role(public.team_role[]) to authenticated;

create function public.has_block(viewer uuid, author uuid) returns boolean
language sql stable security definer set search_path = ''
as $$ select exists(select 1 from public.blocks b where (b.blocker_id = viewer and b.blocked_id = author) or (b.blocker_id = author and b.blocked_id = viewer)) $$;
revoke all on function public.has_block(uuid,uuid) from public, anon, authenticated;

create function public.consume_limit(actor uuid, operation text, maximum integer) returns boolean
language plpgsql security definer set search_path = ''
as $$
declare n integer;
begin
  if actor is null then return false; end if;
  insert into public.rate_windows(user_id,action,window_start,request_count)
  values (actor,operation,date_trunc('minute',clock_timestamp()),1)
  on conflict (user_id,action,window_start)
  do update set request_count = public.rate_windows.request_count+1
  where public.rate_windows.request_count < maximum
  returning request_count into n;
  return n is not null;
end $$;
revoke all on function public.consume_limit(uuid,text,integer) from public, anon, authenticated;

create function public.consume_truthbot_quota() returns boolean
language sql volatile security definer set search_path = ''
as $$ select public.consume_limit(auth.uid(),'truthbot',6) $$;
revoke all on function public.consume_truthbot_quota() from public;
grant execute on function public.consume_truthbot_quota() to authenticated;

grant select, insert, update, delete on public.profiles to authenticated;
create policy own_profile on public.profiles for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, delete on public.blocks to authenticated;
create policy own_blocks on public.blocks for all to authenticated using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());
grant select(id,title,claim,explanation,verification,published_at,verified_at,correction_note,fictional) on public.alerts to authenticated;
create policy published_alerts on public.alerts for select to authenticated using (published_at <= now());
grant select on public.alert_sources to authenticated;
create policy visible_sources on public.alert_sources for select to authenticated using (
  exists(select 1 from public.alerts a where a.id = alert_id and a.published_at <= now())
);
grant select, insert, delete on public.chat_threads to authenticated;
create policy own_threads on public.chat_threads for all to authenticated using (owner = auth.uid()) with check (owner = auth.uid());
grant select on public.chat_messages to authenticated;
create policy own_messages on public.chat_messages for select to authenticated using (
  exists(select 1 from public.chat_threads t where t.id = thread_id and t.owner = auth.uid())
);
grant select(id,prompt,published_at) on public.challenges to authenticated;
create policy published_challenges on public.challenges for select to authenticated using (published_at <= now());
grant select on public.challenge_attempts to authenticated;
create policy own_attempts on public.challenge_attempts for select to authenticated using (user_id = auth.uid());
grant select, update(read_at) on public.notifications to authenticated;
create policy own_notifications on public.notifications for all to authenticated using (recipient = auth.uid()) with check (recipient = auth.uid());
grant select on public.activity_events to authenticated;
create policy own_activity on public.activity_events for select to authenticated using (user_id = auth.uid());
grant select on public.reports to authenticated;
create policy visible_reports on public.reports for select to authenticated using (
  reporter_id = auth.uid() or public.has_team_role(array['moderator','admin']::public.team_role[])
);
grant select on public.moderation_actions to authenticated;
create policy reviewer_audit on public.moderation_actions for select to authenticated using (
  public.has_team_role(array['moderator','admin']::public.team_role[])
);

create function public.debate_feed(page_size integer default 20, before_at timestamptz default 'infinity', before_id uuid default 'ffffffff-ffff-ffff-ffff-ffffffffffff')
returns table(id uuid,title text,body text,category text,author_name text,own boolean,created_at timestamptz,comment_count bigint,liked boolean)
language sql stable security definer set search_path = ''
as $$
  select d.id,d.title,d.body,d.category,case when d.anonymous then 'Anonyme' else coalesce(p.display_name,'Participant') end,
    d.author_id = auth.uid(),d.created_at,
    (select count(*) from public.comments c where c.debate_id=d.id and c.status='published' and not public.has_block(auth.uid(),c.author_id)),
    exists(select 1 from public.reactions r where r.debate_id=d.id and r.user_id=auth.uid())
  from public.debates d left join public.profiles p on p.user_id=d.author_id
  where auth.uid() is not null and (d.status='published' or d.author_id=auth.uid())
    and not public.has_block(auth.uid(),d.author_id) and (d.created_at,d.id)<(before_at,before_id)
  order by d.created_at desc,d.id desc limit greatest(1,least(page_size,50))
$$;

create function public.debate_comments(debate uuid, page_size integer default 30, before_at timestamptz default 'infinity', before_id uuid default 'ffffffff-ffff-ffff-ffff-ffffffffffff')
returns table(id uuid,parent_id uuid,body text,author_name text,own boolean,created_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select c.id,
    case when exists(select 1 from public.comments parent where parent.id=c.parent_id and parent.status='published' and not public.has_block(auth.uid(),parent.author_id)) then c.parent_id end,
    c.body,case when c.anonymous then 'Anonyme' else coalesce(p.display_name,'Participant') end,c.author_id=auth.uid(),c.created_at
  from public.comments c join public.debates d on d.id=c.debate_id left join public.profiles p on p.user_id=c.author_id
  where auth.uid() is not null and c.debate_id=debate and (d.status='published' or d.author_id=auth.uid())
    and (c.status='published' or c.author_id=auth.uid()) and not public.has_block(auth.uid(),d.author_id)
    and not public.has_block(auth.uid(),c.author_id) and (c.created_at,c.id)<(before_at,before_id)
  order by c.created_at desc,c.id desc limit greatest(1,least(page_size,50))
$$;

create function public.save_debate(title_arg text, body_arg text, category_arg text, anonymous_arg boolean default false, target uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare result uuid;
begin
  if not public.consume_limit(auth.uid(),'debate',4) then raise exception 'Rate limit'; end if;
  if target is null then
    insert into public.debates(author_id,title,body,category,anonymous) values(auth.uid(),trim(title_arg),trim(body_arg),trim(category_arg),anonymous_arg)
    returning id into result;
    insert into public.activity_events(user_id,event_type,event_key) values(auth.uid(),'debate',result);
  else
    update public.debates set title=trim(title_arg),body=trim(body_arg),category=trim(category_arg),anonymous=anonymous_arg,status='pending'
    where id=target and author_id=auth.uid() returning id into result;
    if result is null then raise exception 'Unavailable'; end if;
  end if;
  return result;
end $$;

create function public.save_comment(debate uuid, body_arg text, anonymous_arg boolean default false, parent uuid default null, target uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare result uuid;
begin
  if not public.consume_limit(auth.uid(),'comment',10) then raise exception 'Rate limit'; end if;
  if not exists(select 1 from public.debates d where d.id=debate and d.status='published' and not public.has_block(auth.uid(),d.author_id)) then raise exception 'Unavailable'; end if;
  if parent is not null and not exists(select 1 from public.comments c where c.id=parent and c.debate_id=debate and c.status='published' and not public.has_block(auth.uid(),c.author_id)) then raise exception 'Unavailable'; end if;
  if target is null then
    insert into public.comments(debate_id,author_id,parent_id,body,anonymous) values(debate,auth.uid(),parent,trim(body_arg),anonymous_arg) returning id into result;
    insert into public.activity_events(user_id,event_type,event_key) values(auth.uid(),'comment',result);
  else
    update public.comments set body=trim(body_arg),anonymous=anonymous_arg,status='pending' where id=target and debate_id=debate and author_id=auth.uid() returning id into result;
    if result is null then raise exception 'Unavailable'; end if;
  end if;
  return result;
end $$;

create function public.delete_contribution(kind text, target uuid) returns boolean
language plpgsql security definer set search_path = ''
as $$
begin
  if kind='debate' then delete from public.debates where id=target and author_id=auth.uid();
  elsif kind='comment' then delete from public.comments where id=target and author_id=auth.uid();
  else return false;
  end if;
  return found;
end $$;

create function public.set_debate_like(debate uuid, liked boolean) returns boolean
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.consume_limit(auth.uid(),'reaction',20) then raise exception 'Rate limit'; end if;
  if not exists(select 1 from public.debates d where d.id=debate and d.status='published' and not public.has_block(auth.uid(),d.author_id)) then raise exception 'Unavailable'; end if;
  if liked then insert into public.reactions values(debate,auth.uid()) on conflict do nothing;
  else delete from public.reactions where debate_id=debate and user_id=auth.uid();
  end if;
  return liked;
end $$;

create function public.create_poll(question_arg text, category_arg text, choices text[], closes timestamptz default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare result uuid;
begin
  if not public.consume_limit(auth.uid(),'poll',4) then raise exception 'Rate limit'; end if;
  if coalesce(cardinality(choices),0) not between 2 and 6 or (closes is not null and closes <= now()) then raise exception 'Invalid poll'; end if;
  insert into public.polls(author_id,question,category,closes_at) values(auth.uid(),trim(question_arg),trim(category_arg),closes) returning id into result;
  insert into public.poll_options(poll_id,label,position) select result,trim(choice),position from unnest(choices) with ordinality as o(choice,position);
  insert into public.activity_events(user_id,event_type,event_key) values(auth.uid(),'poll',result);
  return result;
end $$;

create function public.vote_poll(poll uuid, choice uuid) returns boolean
language plpgsql security definer set search_path = ''
as $$
declare target public.polls%rowtype;
begin
  if not public.consume_limit(auth.uid(),'vote',20) then raise exception 'Rate limit'; end if;
  select * into target from public.polls where id=poll for share;
  if not found or target.status <> 'published' or (target.closes_at is not null and target.closes_at <= clock_timestamp())
    or public.has_block(auth.uid(),target.author_id)
    or not exists(select 1 from public.poll_options where poll_id=poll and id=choice) then return false; end if;
  insert into public.poll_votes(poll_id,option_id,voter_id) values(poll,choice,auth.uid()) on conflict do nothing;
  return found;
end $$;

create function public.poll_feed(page_size integer default 20, before_at timestamptz default 'infinity', before_id uuid default 'ffffffff-ffff-ffff-ffff-ffffffffffff')
returns table(id uuid,question text,category text,closes_at timestamptz,created_at timestamptz,options jsonb,own_vote uuid)
language sql stable security definer set search_path = ''
as $$
  select p.id,p.question,p.category,p.closes_at,p.created_at,
    (select jsonb_agg(jsonb_build_object('id',o.id,'label',o.label,'votes',(select count(*) from public.poll_votes v where v.poll_id=p.id and v.option_id=o.id)) order by o.position) from public.poll_options o where o.poll_id=p.id),
    (select v.option_id from public.poll_votes v where v.poll_id=p.id and v.voter_id=auth.uid())
  from public.polls p where auth.uid() is not null and (p.status='published' or p.author_id=auth.uid()) and not public.has_block(auth.uid(),p.author_id)
    and (p.created_at,p.id)<(before_at,before_id)
  order by p.created_at desc,p.id desc limit greatest(1,least(page_size,50))
$$;

create function public.report_content(kind text, target uuid, reason_arg text) returns boolean
language plpgsql security definer set search_path = ''
as $$
declare author uuid;
begin
  if not public.consume_limit(auth.uid(),'report',6) then raise exception 'Rate limit'; end if;
  case kind
    when 'debate' then select d.author_id into author from public.debates d where d.id=target and d.status='published';
    when 'comment' then select c.author_id into author from public.comments c join public.debates d on d.id=c.debate_id where c.id=target and c.status='published' and d.status='published' and not public.has_block(auth.uid(),d.author_id);
    when 'poll' then select p.author_id into author from public.polls p where p.id=target and p.status='published';
    else return false;
  end case;
  if author is null or public.has_block(auth.uid(),author) then return false; end if;
  insert into public.reports(reporter_id,target_type,target_id,reason) values(auth.uid(),kind,target,trim(reason_arg)) on conflict do nothing;
  return found;
end $$;

create function public.review_content(kind text, target uuid, decision public.review_status, rationale_arg text) returns boolean
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.has_team_role(array['moderator','admin']::public.team_role[]) then raise exception 'Forbidden' using errcode='42501'; end if;
  if decision not in ('published','rejected') or coalesce(char_length(trim(rationale_arg)),0) not between 1 and 1000 then raise exception 'Invalid decision'; end if;
  case kind
    when 'debate' then update public.debates set status=decision where id=target;
    when 'comment' then update public.comments set status=decision where id=target;
    when 'poll' then update public.polls set status=decision where id=target;
    else return false;
  end case;
  if not found then return false; end if;
  insert into public.moderation_actions(reviewer_id,target_type,target_id,action,rationale) values(auth.uid(),kind,target,decision,trim(rationale_arg));
  update public.reports set resolved_at=now() where target_type=kind and target_id=target and resolved_at is null;
  return true;
end $$;

create function public.complete_challenge(challenge uuid, response_arg text) returns text
language plpgsql security definer set search_path = ''
as $$
declare answer text;
begin
  if not public.consume_limit(auth.uid(),'challenge',6) then raise exception 'Rate limit'; end if;
  select reviewed_answer into answer from public.challenges where id=challenge and published_at <= now();
  if not found then return null; end if;
  insert into public.challenge_attempts(challenge_id,user_id,response) values(challenge,auth.uid(),trim(response_arg)) on conflict do nothing;
  if found then insert into public.activity_events(user_id,event_type,event_key) values(auth.uid(),'challenge',challenge) on conflict do nothing; end if;
  return answer;
end $$;

do $$
declare signature text;
begin
  foreach signature in array array[
    'debate_feed(integer,timestamptz,uuid)', 'debate_comments(uuid,integer,timestamptz,uuid)',
    'save_debate(text,text,text,boolean,uuid)', 'save_comment(uuid,text,boolean,uuid,uuid)',
    'delete_contribution(text,uuid)', 'set_debate_like(uuid,boolean)', 'create_poll(text,text,text[],timestamptz)',
    'vote_poll(uuid,uuid)', 'poll_feed(integer,timestamptz,uuid)', 'report_content(text,uuid,text)',
    'review_content(text,uuid,public.review_status,text)', 'complete_challenge(uuid,text)'
  ] loop
    execute 'revoke all on function public.' || signature || ' from public, anon';
    execute 'grant execute on function public.' || signature || ' to authenticated';
  end loop;
end $$;
commit;
