-- Allow sellers to choose how buyers can receive a listing.

alter table public.listings
  add column if not exists selling_method text;

alter table public.listings
  drop constraint if exists listings_selling_method_check;

alter table public.listings
  add constraint listings_selling_method_check
  check (
    selling_method is null
    or selling_method in (
      'Walk-in',
      'Meet-up',
      'Delivery',
      'Walk-in or Meet-up'
    )
  );
