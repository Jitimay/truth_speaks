begin;

alter table public.debates alter column author_id drop not null;

create table public.daily_bulletins (
  edition date primary key,
  title text not null check (char_length(title) between 5 and 160),
  summary text not null check (char_length(summary) between 5 and 1500),
  sources jsonb not null check (jsonb_typeof(sources) = 'array' and jsonb_array_length(sources) between 2 and 6),
  debate_id uuid not null references public.debates on delete restrict
);
alter table public.daily_bulletins enable row level security;
revoke all on public.daily_bulletins from public, anon, authenticated;
grant select on public.daily_bulletins to authenticated, service_role;
create policy bulletin_read on public.daily_bulletins for select to authenticated using (true);

create function public.publish_daily_bulletin(
  edition_arg date, title_arg text, summary_arg text, sources_arg jsonb, question_arg text
) returns boolean language plpgsql security definer set search_path = '' as $$
declare debate uuid;
begin
  perform pg_catalog.pg_advisory_xact_lock(628234, edition_arg - date '2000-01-01');
  if exists(select 1 from public.daily_bulletins where edition = edition_arg) then return false; end if;
  insert into public.debates(author_id,title,body,category,status)
    values(null, question_arg, left(summary_arg, 1500), 'Actualité du Burundi', 'published')
    returning id into debate;
  insert into public.daily_bulletins(edition,title,summary,sources,debate_id)
    values(edition_arg,title_arg,summary_arg,sources_arg,debate);
  return true;
end $$;
revoke all on function public.publish_daily_bulletin(date,text,text,jsonb,text) from public, anon, authenticated;
grant execute on function public.publish_daily_bulletin(date,text,text,jsonb,text) to service_role;

create or replace function public.debate_feed(page_size integer default 20, before_at timestamptz default 'infinity', before_id uuid default 'ffffffff-ffff-ffff-ffff-ffffffffffff')
returns table(id uuid,title text,body text,category text,author_name text,own boolean,created_at timestamptz,comment_count bigint,liked boolean,blockable boolean)
language sql stable security definer set search_path = ''
as $$
  select d.id,d.title,d.body,d.category,case when d.author_id is null then 'TruthBot' when d.anonymous then 'Anonyme' else coalesce(p.display_name,'Participant') end,
    coalesce(d.author_id = auth.uid(), false),d.created_at,
    (select count(*) from public.comments c where c.debate_id=d.id and c.status='published' and not public.named_block(auth.uid(),c.author_id,c.anonymous)),
    exists(select 1 from public.reactions r where r.debate_id=d.id and r.user_id=auth.uid()),
    not d.anonymous and d.author_id is not null and d.author_id <> auth.uid()
  from public.debates d left join public.profiles p on p.user_id=d.author_id
  where auth.uid() is not null and (d.status='published' or d.author_id=auth.uid())
    and not public.named_block(auth.uid(),d.author_id,d.anonymous) and (d.created_at,d.id)<(before_at,before_id)
  order by d.created_at desc,d.id desc limit greatest(1,least(page_size,50))
$$;

commit;
