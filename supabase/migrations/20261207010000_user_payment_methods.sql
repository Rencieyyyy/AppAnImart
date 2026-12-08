-- Users' own payment details (GCash / Maya / bank QR and numbers) that they
-- can send to the other person in a chat.
--
-- Kept apart from `public.payment_methods`, which already exists and holds
-- the admin-managed GCash accounts that sellers pay their subscription to
-- (columns is_active / sort_order, no user_id). Reusing that name made
-- `create table if not exists` silently skip, and the index on user_id then
-- failed with "column user_id does not exist".

begin;

-- ── Payment methods (one user can have many) ────────────────────────────────
create table if not exists public.user_payment_methods (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users(id) on delete cascade,
  method         text not null check (method in ('gcash','maya','bank','cash','other')),
  account_name   text not null default '',
  account_number text not null default '',
  qr_url         text not null default '',
  created_at     timestamptz not null default now()
);

create index if not exists user_payment_methods_user_idx
  on public.user_payment_methods(user_id);

alter table public.user_payment_methods enable row level security;

-- Signed-in users can view payment details (buyers need them to pay).
drop policy if exists "upm_select" on public.user_payment_methods;
create policy "upm_select" on public.user_payment_methods
  for select to authenticated using (true);

-- Only the owner can add / edit / delete their own.
drop policy if exists "upm_insert" on public.user_payment_methods;
create policy "upm_insert" on public.user_payment_methods
  for insert to authenticated with check (user_id = auth.uid());

drop policy if exists "upm_update" on public.user_payment_methods;
create policy "upm_update" on public.user_payment_methods
  for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "upm_delete" on public.user_payment_methods;
create policy "upm_delete" on public.user_payment_methods
  for delete to authenticated using (user_id = auth.uid());

-- ── Storage bucket for users' QR images ─────────────────────────────────────
-- Its own bucket and policy names, so nothing the admin site set up for its
-- GCash QR images is touched. Files live under <user_id>/.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'user-payment-qr',
  'user-payment-qr',
  true,
  5 * 1024 * 1024,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do nothing;

drop policy if exists "user_payment_qr_read" on storage.objects;
create policy "user_payment_qr_read" on storage.objects
  for select using (bucket_id = 'user-payment-qr');

drop policy if exists "user_payment_qr_insert" on storage.objects;
create policy "user_payment_qr_insert" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'user-payment-qr'
              and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "user_payment_qr_update" on storage.objects;
create policy "user_payment_qr_update" on storage.objects
  for update to authenticated
  using (bucket_id = 'user-payment-qr'
         and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "user_payment_qr_delete" on storage.objects;
create policy "user_payment_qr_delete" on storage.objects
  for delete to authenticated
  using (bucket_id = 'user-payment-qr'
         and (storage.foldername(name))[1] = auth.uid()::text);

commit;

notify pgrst, 'reload schema';
