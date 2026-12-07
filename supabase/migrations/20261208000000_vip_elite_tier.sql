-- VIP users (users.role = 'vip') get Animart Elite entitlements without a
-- subscription. The app resolves its own plan in SubscriptionService; this
-- makes other users see them as Elite too (feed placement, Elite badge).
--
-- Same as 20260728000000_subscription_plan_restructure, plus the VIP rows,
-- which win over any subscription the user also has.
--
-- Superseded by 20261208010000_vip_tier_label (VIP is reported as 'VIP').

create or replace function public.seller_tiers(seller_ids uuid[])
returns table(user_id uuid, tier text)
language sql
security definer
set search_path = public
as $$
  select u.id as user_id, 'Animart Elite' as tier
  from public.users u
  where u.id = any(seller_ids)
    and u.role = 'vip'

  union all

  select * from (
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
      and not exists (
        select 1 from public.users v
        where v.id = s.user_id and v.role = 'vip'
      )
    order by s.user_id, s.started_at desc
  ) subs
$$;

grant execute on function public.seller_tiers(uuid[]) to anon, authenticated;

notify pgrst, 'reload schema';
