-- Premium Seller business-document verification.

alter table public.users
  add column if not exists verified_business boolean not null default false,
  add column if not exists verified_until timestamptz;

grant select (verified_business, verified_until)
  on public.users to authenticated, anon;

-- Existing badges receive a six-month grace period from this migration.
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
  verified_business,
  verified_until
from public.users;

alter view public.public_profiles owner to postgres;
grant select on public.public_profiles to authenticated, anon;

create table if not exists public.seller_verifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users (id) on delete cascade,
  doc_type text not null,
  document_path text not null,
  status text not null default 'pending',
  admin_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint seller_verifications_status_check
    check (status in ('pending', 'approved', 'rejected'))
);

alter table public.seller_verifications
  add column if not exists doc_type text,
  add column if not exists document_path text,
  add column if not exists status text,
  add column if not exists admin_note text,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

create index if not exists seller_verifications_user_created_idx
  on public.seller_verifications (user_id, created_at desc);

create or replace function public.seller_verifications_touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists seller_verifications_touch_updated_at
  on public.seller_verifications;
create trigger seller_verifications_touch_updated_at
  before update on public.seller_verifications
  for each row
  execute function public.seller_verifications_touch_updated_at();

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

drop trigger if exists seller_verifications_sync_verified_business
  on public.seller_verifications;
create trigger seller_verifications_sync_verified_business
  after insert or update of status on public.seller_verifications
  for each row
  execute function public.sync_verified_business();

alter table public.seller_verifications enable row level security;

drop policy if exists "seller_verifications_select_own"
  on public.seller_verifications;
create policy "seller_verifications_select_own"
  on public.seller_verifications
  for select
  to authenticated
  using (user_id = auth.uid());

drop policy if exists "seller_verifications_insert_own"
  on public.seller_verifications;
create policy "seller_verifications_insert_own"
  on public.seller_verifications
  for insert
  to authenticated
  with check (user_id = auth.uid() and status = 'pending');

drop policy if exists "seller_verifications_select_admin"
  on public.seller_verifications;
create policy "seller_verifications_select_admin"
  on public.seller_verifications
  for select
  to authenticated
  using (exists (select 1 from public.admins a where a.id = auth.uid()));

drop policy if exists "seller_verifications_update_admin"
  on public.seller_verifications;
create policy "seller_verifications_update_admin"
  on public.seller_verifications
  for update
  to authenticated
  using (exists (select 1 from public.admins a where a.id = auth.uid()))
  with check (exists (select 1 from public.admins a where a.id = auth.uid()));

insert into storage.buckets
  (id, name, public, file_size_limit, allowed_mime_types)
values (
  'verification-docs',
  'verification-docs',
  false,
  5 * 1024 * 1024,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "verification_docs_upload_own"
  on storage.objects;
create policy "verification_docs_upload_own"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'verification-docs'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "verification_docs_read_own"
  on storage.objects;
create policy "verification_docs_read_own"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'verification-docs'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or exists (select 1 from public.admins a where a.id = auth.uid())
    )
  );

notify pgrst, 'reload schema';
