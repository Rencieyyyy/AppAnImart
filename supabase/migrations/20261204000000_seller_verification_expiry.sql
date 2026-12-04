-- Limit the Premium Seller business-verification badge to six months.

alter table public.users
  add column if not exists verified_until timestamptz;

grant select (verified_until) on public.users to authenticated, anon;

update public.users
  set verified_until = now() + interval '6 months'
  where verified_business = true and verified_until is null;

create or replace view public.public_profiles
  with (security_invoker = false) as
select
  id,
  name,
  avatar_url,
  is_seller,
  is_verified,
  trust_score,
  sales_count,
  business_name,
  shop_category,
  shop_description,
  location_name,
  member_since,
  created_at,
  contact_phone,
  whatsapp_number,
  viber_number,
  contact_email,
  facebook_url,
  coalesce(
    verified_business and (verified_until is null or verified_until > now()),
    false
  ) as verified_business,
  verified_until
from public.users;

alter view public.public_profiles owner to postgres;
grant select on public.public_profiles to authenticated, anon;

create or replace function public.sync_verified_business()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'approved' then
    update public.users
      set verified_business = true,
          verified_until = now() + interval '6 months'
      where id = new.user_id;
  else
    update public.users
      set verified_business = false,
          verified_until = null
      where id = new.user_id;
  end if;
  return new;
end;
$$;

notify pgrst, 'reload schema';
