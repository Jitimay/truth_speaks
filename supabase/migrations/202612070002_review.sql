begin;

create function public.pending_reviews(page_size integer default 30)
returns table(kind text,id uuid,content text,created_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.has_team_role(array['moderator','admin']::public.team_role[]) then
    raise exception 'Forbidden' using errcode='42501';
  end if;
  return query
    select candidates.kind,candidates.id,candidates.content,candidates.created_at from (
      select 'debate'::text as kind,d.id,d.title || E'\n' || d.body as content,d.created_at from public.debates d
      where d.status='pending' or exists(select 1 from public.reports r where r.target_type='debate' and r.target_id=d.id and r.resolved_at is null)
      union all
      select 'comment',c.id,c.body,c.created_at from public.comments c
      where c.status='pending' or exists(select 1 from public.reports r where r.target_type='comment' and r.target_id=c.id and r.resolved_at is null)
      union all
      select 'poll',p.id,p.question,p.created_at from public.polls p
      where p.status='pending' or exists(select 1 from public.reports r where r.target_type='poll' and r.target_id=p.id and r.resolved_at is null)
    ) candidates order by candidates.created_at asc,candidates.id limit greatest(1,least(page_size,100));
end $$;

create function public.publish_alert(
  title_arg text, claim_arg text, explanation_arg text, decision public.verification_status,
  source_arg jsonb, rationale_arg text, target uuid default null, correction_arg text default null,
  fictional_arg boolean default false
) returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  result uuid;
  source jsonb;
begin
  if not public.has_team_role(array['verifier','admin']::public.team_role[]) then
    raise exception 'Forbidden' using errcode='42501';
  end if;
  if coalesce(char_length(trim(claim_arg)),0) not between 5 and 4000
    or coalesce(char_length(trim(explanation_arg)),0) not between 5 and 4000
    or coalesce(char_length(trim(rationale_arg)),0) not between 1 and 1000
    or decision is null or fictional_arg is null
    or jsonb_typeof(source_arg) is distinct from 'array' then raise exception 'Invalid alert'; end if;
  if jsonb_array_length(source_arg)>12 or
    (decision in ('false','confirmed') and not fictional_arg and jsonb_array_length(source_arg)=0) then raise exception 'Evidence required'; end if;
  if target is null then
    insert into public.alerts(title,claim,explanation,verification,reviewed_by,published_at,verified_at,correction_note,fictional)
      values(trim(title_arg),trim(claim_arg),trim(explanation_arg),decision,auth.uid(),now(),
        case when decision in ('false','confirmed') then now() end,correction_arg,fictional_arg) returning id into result;
  else
    update public.alerts set title=trim(title_arg),claim=trim(claim_arg),explanation=trim(explanation_arg),verification=decision,
      reviewed_by=auth.uid(),published_at=coalesce(published_at,now()),verified_at=case when decision in ('false','confirmed') then now() end,
      correction_note=correction_arg,fictional=fictional_arg where id=target returning id into result;
    if not found then raise exception 'Unavailable'; end if;
    delete from public.alert_sources where alert_id=result;
  end if;
  for source in select value from jsonb_array_elements(source_arg)
  loop
    if coalesce(char_length(trim(source->>'title')),0) not between 1 and 200
      or coalesce(char_length(source->>'url'),0) not between 8 and 2048 then raise exception 'Invalid source'; end if;
    insert into public.alert_sources(alert_id,title,url,publisher)
      values(result,trim(source->>'title'),source->>'url',left(trim(source->>'publisher'),200));
  end loop;
  insert into public.moderation_actions(reviewer_id,target_type,target_id,action,rationale)
    values(auth.uid(),'alert',result,'published',trim(rationale_arg));
  return result;
end $$;

revoke all on function public.pending_reviews(integer) from public, anon;
revoke all on function public.publish_alert(text,text,text,public.verification_status,jsonb,text,uuid,text,boolean) from public, anon;
grant execute on function public.pending_reviews(integer) to authenticated;
grant execute on function public.publish_alert(text,text,text,public.verification_status,jsonb,text,uuid,text,boolean) to authenticated;
commit;
