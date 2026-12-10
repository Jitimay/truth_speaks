begin;

insert into auth.users(id)
select ('67000000-0000-0000-0000-' || lpad(n::text,12,'0'))::uuid
from generate_series(1,5) n;

insert into public.team_roles(user_id,role)
values ('67000000-0000-0000-0000-000000000005', 'moderator');

do $$
declare
  references_json jsonb := '[{"publisher":"Source A"},{"publisher":"Source B"}]';
begin
  if not public.publish_daily_bulletin('2099-02-01','Bulletin test','Résumé test',references_json,'Quel est le contexte ?') then
    raise exception 'Expected publication';
  end if;
  if public.publish_daily_bulletin('2099-02-01','Bulletin test','Résumé test',references_json,'Quel est le contexte ?') then
    raise exception 'Duplicate edition';
  end if;
end $$;

insert into public.debates(id,author_id,title,body,category,status)
values ('67000000-0000-0000-0000-000000000010','67000000-0000-0000-0000-000000000001',
  'Débat signalé','Texte du débat','Démo','published');
insert into public.reports(reporter_id,target_type,target_id,reason)
select id, 'debate','67000000-0000-0000-0000-000000000010','Signalement test'
from auth.users where id in (
 '67000000-0000-0000-0000-000000000002',
 '67000000-0000-0000-0000-000000000003',
 '67000000-0000-0000-0000-000000000004'
);

select set_config('request.jwt.claim.sub','67000000-0000-0000-0000-000000000005',true);
set local role authenticated;
do $$
declare feed_row record;
begin
  select * into feed_row from public.debate_feed() where author_name = 'TruthBot';
  if not found or feed_row.blockable or feed_row.own then
    raise exception 'Expected a published TruthBot debate';
  end if;
  perform public.save_comment(feed_row.id, 'Un commentaire de test.');
  if not exists(select 1 from public.debate_comments(feed_row.id)) then
    raise exception 'Expected a published comment on the bulletin discussion';
  end if;
  if not public.suspend_reported_contributor('debate','67000000-0000-0000-0000-000000000010','Infraction confirmée') then
    raise exception 'Expected suspension above the threshold';
  end if;
  if public.suspend_reported_contributor('debate','67000000-0000-0000-0000-000000000010','Même signalements') then
    raise exception 'An active suspension must not be extended';
  end if;
end $$;

select set_config('request.jwt.claim.sub','67000000-0000-0000-0000-000000000001',true);
do $$
begin
  begin
    perform public.save_debate('Un autre débat','Contenu du débat','Démo');
    raise exception 'A suspended account published';
  exception when insufficient_privilege then
    if sqlerrm <> 'Community suspension' then raise; end if;
  end;
end $$;
rollback;
