begin;

alter table public.debates alter column status set default 'published';
alter table public.comments alter column status set default 'published';
alter table public.polls alter column status set default 'published';

-- Edits preserve the current visibility, including moderator removals.
create or replace function public.save_debate(title_arg text, body_arg text, category_arg text, anonymous_arg boolean default false, target uuid default null)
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
    update public.debates set title=trim(title_arg),body=trim(body_arg),category=trim(category_arg),anonymous=anonymous_arg
    where id=target and author_id=auth.uid() returning id into result;
    if result is null then raise exception 'Unavailable'; end if;
  end if;
  return result;
end $$;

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
    update public.comments set body=trim(body_arg),anonymous=anonymous_arg where id=target and debate_id=debate and author_id=auth.uid() returning id into result;
    if result is null then raise exception 'Unavailable'; end if;
  end if;
  return result;
end $$;

commit;
