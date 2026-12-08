-- User role, for the VIP badge.
--
-- `role` is 'user' for everyone, 'vip' for VIP members. Only admins (rows in
-- public.admins) and the service role / postgres may change it: users have
-- table-level UPDATE on their own row, so the guard trigger below keeps a
-- client from promoting itself.

alter table public.users
  add column if not exists role text not null default 'user';

alter table public.users drop constraint if exists users_role_check;
alter table public.users
  add constraint users_role_check check (role in ('user', 'vip'));

grant select (role) on public.users to authenticated, anon;

create or replace function public.users_guard_role()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  -- Accept 'VIP' / ' Vip ' from the admin panel.
  new.role := lower(trim(coalesce(new.role, 'user')));

  -- Service role, postgres and security-definer functions are trusted.
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;
  if exists (select 1 from public.admins a where a.id = auth.uid()) then
    return new;
  end if;

  if tg_op = 'INSERT' then
    new.role := 'user';
  elsif new.role is distinct from old.role then
    new.role := old.role;
  end if;
  return new;
end;
$$;

drop trigger if exists users_guard_role on public.users;
create trigger users_guard_role
  before insert or update on public.users
  for each row
  execute function public.users_guard_role();

-- Same view as 20261204000000_seller_verification_expiry, plus `role`
-- (appended last, as create or replace view requires).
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
  verified_until,
  role
from public.users;

alter view public.public_profiles owner to postgres;
grant select on public.public_profiles to authenticated, anon;

notify pgrst, 'reload schema';
