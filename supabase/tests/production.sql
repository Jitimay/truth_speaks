-- Run on a disposable database after applying migrations. All fixtures roll back.
-- Covers anonymity-preserving blocks, reserved display names and rate windows.
begin;

insert into auth.users(id) values
 ('73000000-0000-4000-8000-000000000001'),
 ('73000000-0000-4000-8000-000000000002');
insert into public.profiles(user_id,display_name) values
 ('73000000-0000-4000-8000-000000000001','Auteur nommé');
insert into public.debates(id,author_id,title,body,category,anonymous,status) values
 ('73000000-0000-4000-8000-000000000010','73000000-0000-4000-8000-000000000001','Débat nommé','Un message fictif.','Dialogue',false,'published'),
 ('73000000-0000-4000-8000-000000000011','73000000-0000-4000-8000-000000000001','Débat anonyme','Un message fictif.','Dialogue',true,'published');
insert into public.comments(id,debate_id,author_id,body,anonymous,status) values
 ('73000000-0000-4000-8000-000000000020','73000000-0000-4000-8000-000000000011','73000000-0000-4000-8000-000000000001','Commentaire anonyme',true,'published');
insert into public.polls(id,author_id,question,category,status) values
 ('73000000-0000-4000-8000-000000000030','73000000-0000-4000-8000-000000000001','Question fictive ?','Dialogue','published');
insert into public.poll_options(id,poll_id,label,position) values
 ('73000000-0000-4000-8000-000000000031','73000000-0000-4000-8000-000000000030','Oui',1);
insert into public.rate_windows(user_id,action,window_start,request_count) values
 ('73000000-0000-4000-8000-000000000002','debate',now()-interval '3 days',1);

set local role authenticated;
select set_config('request.jwt.claim.sub','73000000-0000-4000-8000-000000000002',true);
do $$
begin
  if has_function_privilege('authenticated','public.consume_window(uuid,text,integer,text)','execute')
    or has_function_privilege('authenticated','public.named_block(uuid,uuid,boolean)','execute')
    then raise exception 'Internal helpers exposed'; end if;

  if (select blockable from public.debate_feed() where id='73000000-0000-4000-8000-000000000011')
    or not (select blockable from public.debate_feed() where id='73000000-0000-4000-8000-000000000010')
    then raise exception 'Blockable flag wrong'; end if;

  if public.block_author('comment','73000000-0000-4000-8000-000000000020')
    then raise exception 'Anonymous comment author was blockable'; end if;
  if not public.block_author('debate','73000000-0000-4000-8000-000000000010')
    then raise exception 'Named author not blockable'; end if;

  -- Named content disappears; anonymous content and polls must not, or the
  -- block would reveal who wrote them.
  if exists(select 1 from public.debate_feed() where id='73000000-0000-4000-8000-000000000010')
    then raise exception 'Block not enforced'; end if;
  if not exists(select 1 from public.debate_feed() where id='73000000-0000-4000-8000-000000000011')
    or not exists(select 1 from public.debate_comments('73000000-0000-4000-8000-000000000011'))
    or not exists(select 1 from public.poll_feed() where id='73000000-0000-4000-8000-000000000030')
    then raise exception 'Block revealed anonymous authorship'; end if;
  perform public.save_comment('73000000-0000-4000-8000-000000000011','Réponse fictive');
  if not public.vote_poll('73000000-0000-4000-8000-000000000030','73000000-0000-4000-8000-000000000031')
    then raise exception 'Block revealed poll authorship'; end if;

  if (select count(*) from public.blocked_accounts() where display_name='Auteur nommé') <> 1
    then raise exception 'Blocked account missing'; end if;
  if not public.unblock_account('73000000-0000-4000-8000-000000000001')
    then raise exception 'Unblock rejected'; end if;
  if not exists(select 1 from public.debate_feed() where id='73000000-0000-4000-8000-000000000010')
    then raise exception 'Unblock failed'; end if;

  -- Expired rate windows are purged on the next call.
  if has_table_privilege('authenticated','public.rate_windows','select')
    then raise exception 'Rate windows readable'; end if;

  for i in 1..6 loop
    if not public.consume_truthbot_quota() then raise exception 'TruthBot quota too strict'; end if;
  end loop;
  if public.consume_truthbot_quota() then raise exception 'TruthBot minute quota not enforced'; end if;

  begin
    insert into public.profiles(user_id,display_name) values (auth.uid(),' Anonyme ');
    raise exception 'Reserved display name accepted';
  exception when check_violation then null;
  end;
end $$;

reset role;
do $$
begin
  if exists(select 1 from public.rate_windows
    where user_id='73000000-0000-4000-8000-000000000002' and window_start < now()-interval '2 days')
    then raise exception 'Expired rate windows kept'; end if;
  if not exists(select 1 from public.rate_windows
    where user_id='73000000-0000-4000-8000-000000000002' and action='truthbot:day' and request_count=6)
    then raise exception 'Daily TruthBot window missing'; end if;
end $$;

rollback;
