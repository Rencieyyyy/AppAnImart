-- ── Payment methods (one user can have many) ────────────────────────────────
create table if not exists public.payment_methods (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users(id) on delete cascade,
  method         text not null check (method in ('gcash','maya','bank','cash','other')),
  account_name   text not null default '',
  account_number text not null default '',
  qr_url         text not null default '',
  created_at     timestamptz not null default now()
);

create index if not exists payment_methods_user_idx
  on public.payment_methods(user_id);

alter table public.payment_methods enable row level security;

-- Signed-in users can view payment details (buyers need them to pay)
drop policy if exists "pm_select" on public.payment_methods;
create policy "pm_select" on public.payment_methods
  for select to authenticated using (true);

-- Only the owner can add / edit / delete their own
drop policy if exists "pm_insert" on public.payment_methods;
create policy "pm_insert" on public.payment_methods
  for insert to authenticated with check (user_id = auth.uid());

drop policy if exists "pm_update" on public.payment_methods;
create policy "pm_update" on public.payment_methods
  for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "pm_delete" on public.payment_methods;
create policy "pm_delete" on public.payment_methods
  for delete to authenticated using (user_id = auth.uid());

-- ── Storage bucket for QR images ────────────────────────────────────────────
insert into storage.buckets (id, name, public)
values ('payment-qr', 'payment-qr', true)
on conflict (id) do nothing;

drop policy if exists "qr_read" on storage.objects;
create policy "qr_read" on storage.objects
  for select using (bucket_id = 'payment-qr');

drop policy if exists "qr_insert" on storage.objects;
create policy "qr_insert" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'payment-qr'
              and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "qr_update" on storage.objects;
create policy "qr_update" on storage.objects
  for update to authenticated
  using (bucket_id = 'payment-qr'
         and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "qr_delete" on storage.objects;
create policy "qr_delete" on storage.objects
  for delete to authenticated
  using (bucket_id = 'payment-qr'
         and (storage.foldername(name))[1] = auth.uid()::text);