-- VIP users (users.role = 'vip') get the Animart Elite plan's perks without
-- being on that plan. seller_tiers reports them as 'VIP', which the app
-- ranks and features like Elite but never labels as an Elite plan. A VIP who
-- really subscribes to Elite is reported as 'Animart Elite'.
--
-- Otherwise the same as 20260728000000_subscription_plan_restructure:
-- sellers with neither a VIP role nor an active subscription get no row.

create or replace function public.seller_tiers(seller_ids uuid[])
returns table(user_id uuid, tier text)
language sql
security definer
set search_path = public
as $$
  with subs as (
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
  )
  select
    u.id as user_id,
    case
      when u.role = 'vip' and coalesce(subs.tier, 'None') <> 'Animart Elite'
        then 'VIP'
      else subs.tier
    end as tier
  from public.users u
  left join subs on subs.user_id = u.id
  where u.id = any(seller_ids)
    and (u.role = 'vip' or subs.user_id is not null)
$$;

grant execute on function public.seller_tiers(uuid[]) to anon, authenticated;

notify pgrst, 'reload schema';
