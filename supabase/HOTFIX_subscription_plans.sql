-- HOTFIX: run this whole file once in the Supabase SQL Editor.
-- Animart plans: Basic (monthly) / Essential (weekly) / Pro (monthly) / Elite (yearly).
-- Safe to run more than once. Everything runs in one transaction.

begin;

-- 1) Extend billing_cycle to allow weekly requests/rows.
alter table public.subscriptions
  drop constraint if exists subscriptions_billing_cycle_check;

update public.subscriptions
set billing_cycle = case lower(trim(coalesce(billing_cycle, '')))
  when 'weekly' then 'weekly'
  when 'yearly' then 'yearly'
  else 'monthly'
end
where billing_cycle is null
   or billing_cycle not in ('monthly', 'yearly', 'weekly');

alter table public.subscriptions
  add constraint subscriptions_billing_cycle_check
  check (billing_cycle in ('monthly', 'yearly', 'weekly'));

-- 2) Rewrite legacy/current plan labels to the new app labels where possible.
--    Free -> Animart Basic, Premium -> Animart Pro, Super Premium -> Animart Elite.
--    Existing admin-key variants are also normalized.
do $$
declare
  r record;
begin
  for r in
    select conname
    from pg_constraint
    where conrelid = 'public.subscriptions'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%plan%'
  loop
    execute format('alter table public.subscriptions drop constraint %I', r.conname);
  end loop;
end $$;

update public.subscriptions
set plan = case lower(trim(coalesce(plan, '')))
  when 'free' then 'Animart Basic'
  when 'animart basic' then 'Animart Basic'
  when 'basic' then 'Animart Basic'
  when 'essential' then 'Animart Essential'
  when 'animart essential' then 'Animart Essential'
  when 'premium' then 'Animart Pro'
  when 'pro' then 'Animart Pro'
  when 'animart pro' then 'Animart Pro'
  when 'super premium' then 'Animart Elite'
  when 'elite' then 'Animart Elite'
  when 'animart elite' then 'Animart Elite'
  else 'Animart Basic'
end
where plan is null
   or plan not in ('Animart Basic', 'Animart Essential', 'Animart Pro', 'Animart Elite');

alter table public.subscriptions
  alter column plan set default 'Animart Basic';

alter table public.subscriptions
  add constraint subscriptions_plan_check
  check (plan in ('Animart Basic', 'Animart Essential', 'Animart Pro', 'Animart Elite'));

-- Keep users.plan aligned if present.
do $$
declare
  r record;
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'users'
      and column_name = 'plan'
  ) then
    for r in
      select conname
      from pg_constraint
      where conrelid = 'public.users'::regclass
        and contype = 'c'
        and pg_get_constraintdef(oid) ilike '%plan%'
    loop
      execute format('alter table public.users drop constraint %I', r.conname);
    end loop;

    update public.users
    set plan = case lower(trim(coalesce(plan, '')))
      when 'free' then 'Animart Basic'
      when 'animart basic' then 'Animart Basic'
      when 'basic' then 'Animart Basic'
      when 'essential' then 'Animart Essential'
      when 'animart essential' then 'Animart Essential'
      when 'premium' then 'Animart Pro'
      when 'pro' then 'Animart Pro'
      when 'animart pro' then 'Animart Pro'
      when 'super premium' then 'Animart Elite'
      when 'elite' then 'Animart Elite'
      when 'animart elite' then 'Animart Elite'
      else 'Animart Basic'
    end
    where plan is null
       or plan not in ('Animart Basic', 'Animart Essential', 'Animart Pro', 'Animart Elite');

    execute 'alter table public.users alter column plan set default ''Animart Basic''';
    execute 'alter table public.users
      add constraint users_plan_check
      check (plan in (''Animart Basic'', ''Animart Essential'', ''Animart Pro'', ''Animart Elite''))';
  end if;
end $$;

-- 3) Seller tier lookup used by feed ranking/badges.
--    Returns canonical tier labels consumed by the mobile app:
--      'Animart Elite' | 'Animart Pro' | 'Animart Essential' | 'Animart Basic' | 'None'
create or replace function public.seller_tiers(seller_ids uuid[])
returns table(user_id uuid, tier text)
language sql
security definer
set search_path = public
as $$
  select distinct on (s.user_id)
    s.user_id,
    case
      when lower(trim(s.plan)) in ('animart elite', 'elite', 'super premium') then 'Animart Elite'
      when lower(trim(s.plan)) in ('animart pro', 'pro', 'premium') then 'Animart Pro'
      when lower(trim(s.plan)) in ('animart essential', 'essential') then 'Animart Essential'
      when lower(trim(s.plan)) in ('animart basic', 'basic', 'free') then 'Animart Basic'
      else 'None'
    end as tier
  from public.subscriptions s
  where s.user_id = any(seller_ids)
    and lower(trim(s.status)) in ('approved', 'active')
    and (s.expires_at is null or s.expires_at > now())
  order by s.user_id, s.started_at desc
$$;

grant execute on function public.seller_tiers(uuid[]) to anon, authenticated;


-- 4) Each plan has one billing period. Set automatically on every new
--    request and whenever the plan changes.
create or replace function public.subscriptions_set_billing_cycle()
returns trigger
language plpgsql
as $$
begin
  new.billing_cycle := case new.plan
    when 'Animart Essential' then 'weekly'
    when 'Animart Elite' then 'yearly'
    else 'monthly'
  end;
  return new;
end;
$$;

drop trigger if exists subscriptions_set_billing_cycle on public.subscriptions;
create trigger subscriptions_set_billing_cycle
  before insert or update of plan, billing_cycle on public.subscriptions
  for each row
  execute function public.subscriptions_set_billing_cycle();

commit;

notify pgrst, 'reload schema';

-- 5) Check: the four Animart plan names should be listed.
select pg_get_constraintdef(oid) as allowed_plans
from pg_constraint
where conname = 'subscriptions_plan_check';
