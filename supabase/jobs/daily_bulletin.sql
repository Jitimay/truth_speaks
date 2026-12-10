begin;

create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

do $$
begin
  if (select count(*) from vault.secrets
      where name in ('truthspeaks_bulletin_url', 'truthspeaks_bulletin_job_token')) <> 2 then
    raise exception 'Configure the bulletin URL and job token in Vault first';
  end if;
end $$;

-- 06:00 UTC = 08:00 in Burundi.
select cron.schedule(
  'truthspeaks-daily-bulletin',
  '0 6 * * *',
  $job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets
      where name = 'truthspeaks_bulletin_url'),
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets
        where name = 'truthspeaks_bulletin_job_token')
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 35000
  )
  $job$
);

commit;
