-- Run on a disposable database after applying migrations. All fixtures roll back.
begin;

insert into auth.users(id) values
 ('72000000-0000-4000-8000-000000000001'),
 ('72000000-0000-4000-8000-000000000002'),
 ('72000000-0000-4000-8000-000000000003');
insert into public.team_roles(user_id,role) values
 ('72000000-0000-4000-8000-000000000003','moderator'),
 ('72000000-0000-4000-8000-000000000003','verifier');
insert into public.profiles(user_id,display_name) values
 ('72000000-0000-4000-8000-000000000001','Compte privé');
insert into public.debates(id,author_id,title,body,category,anonymous,status)
values ('72000000-0000-4000-8000-000000000010','72000000-0000-4000-8000-000000000001','Débat fictif','Un message fictif.','Dialogue',true,'pending');
insert into public.polls(id,author_id,question,category,closes_at,status) values
 ('72000000-0000-4000-8000-000000000020','72000000-0000-4000-8000-000000000001','Question fictive ?','Dialogue',null,'published'),
 ('72000000-0000-4000-8000-000000000021','72000000-0000-4000-8000-000000000001','Question close ?','Dialogue',now()-interval '1 minute','published');
insert into public.poll_options(id,poll_id,label,position) values
 ('72000000-0000-4000-8000-000000000030','72000000-0000-4000-8000-000000000020','Oui',1),
 ('72000000-0000-4000-8000-000000000031','72000000-0000-4000-8000-000000000020','Non',2),
 ('72000000-0000-4000-8000-000000000032','72000000-0000-4000-8000-000000000021','Peut-être',1);
insert into public.chat_threads(id,owner) values
 ('72000000-0000-4000-8000-000000000040','72000000-0000-4000-8000-000000000001');
insert into public.chat_messages(thread_id,role,content) values
 ('72000000-0000-4000-8000-000000000040','user','Message privé');
insert into public.notifications(recipient,target_type,target_id) values
 ('72000000-0000-4000-8000-000000000001','debate','72000000-0000-4000-8000-000000000010');

set local role authenticated;
select set_config('request.jwt.claim.sub','72000000-0000-4000-8000-000000000002',true);
do $$
begin
  if exists(select 1 from public.debate_feed()) then raise exception 'Pending debate leaked'; end if;
  if exists(select 1 from public.chat_threads) or exists(select 1 from public.chat_messages)
    or exists(select 1 from public.notifications) or exists(select 1 from public.profiles)
    then raise exception 'Private data leaked'; end if;
  if has_table_privilege('authenticated','public.poll_votes','select') or
    has_table_privilege('authenticated','public.team_roles','insert') or
    has_table_privilege('authenticated','public.debates','select')
    then raise exception 'Protected table grants leaked'; end if;
  begin
    perform public.pending_reviews();
    raise exception 'Review queue exposed';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.review_content('debate','72000000-0000-4000-8000-000000000010','published','Bypass');
    raise exception 'Moderator role bypassed';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.publish_alert('Alerte fictive','Affirmation fictive','Explication fictive','confirmed','[]','Bypass');
    raise exception 'Verifier role bypassed';
  exception when insufficient_privilege then null;
  end;
  if public.vote_poll('72000000-0000-4000-8000-000000000020','72000000-0000-4000-8000-000000000032')
    or public.vote_poll('72000000-0000-4000-8000-000000000021','72000000-0000-4000-8000-000000000032')
    then raise exception 'Wrong or closed poll accepted'; end if;
  if not public.vote_poll('72000000-0000-4000-8000-000000000020','72000000-0000-4000-8000-000000000030')
    then raise exception 'Valid vote rejected'; end if;
  if public.vote_poll('72000000-0000-4000-8000-000000000020','72000000-0000-4000-8000-000000000031')
    then raise exception 'Repeat vote accepted'; end if;
end $$;

select set_config('request.jwt.claim.sub','72000000-0000-4000-8000-000000000003',true);
do $$
begin
  if not exists(select 1 from public.pending_reviews()) then raise exception 'Pending content missing from queue'; end if;
  if not public.review_content('debate','72000000-0000-4000-8000-000000000010','published','Exercise reviewed')
    then raise exception 'Moderator review rejected'; end if;
  perform public.publish_alert('Alerte fictive','Affirmation fictive','Explication fictive','confirmed','[]','Exercise reviewed',fictional_arg=>true);
end $$;

select set_config('request.jwt.claim.sub','72000000-0000-4000-8000-000000000002',true);
do $$
begin
  if not exists(select 1 from public.debate_feed() where author_name='Anonyme' and not own)
    or exists(select 1 from public.debate_feed() where author_name='Compte privé')
    then raise exception 'Anonymity failed'; end if;
  -- An anonymous debate cannot be used to block, or to identify, its author.
  if public.block_author('debate','72000000-0000-4000-8000-000000000010')
    then raise exception 'Anonymous author was blockable'; end if;
  if has_table_privilege('authenticated','public.blocks','insert')
    then raise exception 'Direct block insert allowed'; end if;
end $$;

rollback;
