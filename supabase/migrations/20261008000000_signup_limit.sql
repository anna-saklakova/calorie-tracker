-- Daily cap on new accounts: at most 20 sign-ups per day (UTC), counted for every way of signing up
-- (email + password and Google). Over the cap, sign-up fails and the app says sign-ups are paused for today.
-- Existing users can still sign in. The counter is kept in its own table, so deleting accounts doesn't free places.
--
-- To change the cap, edit the number 20 below and run this file again. Safe to run more than once.

create table if not exists public.signup_usage (
  day date primary key,
  count integer not null default 0
);

alter table public.signup_usage enable row level security;
revoke all on table public.signup_usage from anon, authenticated;

create or replace function public.limit_daily_signups()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  today date := (now() at time zone 'utc')::date;
  used integer;
begin
  insert into public.signup_usage as s (day, count)
  values (today, 1)
  on conflict (day) do update set count = s.count + 1
  returning s.count into used;

  if used > 20 then
    raise exception 'signups_paused_today' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

-- Same transaction as the insert: if the sign-up fails for another reason, the counter rolls back too.
drop trigger if exists limit_daily_signups on auth.users;
create trigger limit_daily_signups
  before insert on auth.users
  for each row execute function public.limit_daily_signups();
