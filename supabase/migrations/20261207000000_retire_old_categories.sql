-- Retire the pre-December category names everywhere they're still stored.
--
-- 1. `listings.category`: 'Hatching & Breeding Products' was dropped from the
--    app, so it's removed from the allowed list. The constraint stays
--    NOT VALID, so any existing listing still filed under it is left alone.
-- 2. `users.shop_category`: shop settings used an older list (Livestock,
--    Aquaculture, Ornamental Fish, Hatching & Breeding Products). Names with
--    a clear successor are renamed; the rest are cleared so the seller picks
--    again from the current list.

alter table public.listings
  drop constraint if exists listings_category_check;

alter table public.listings
  add constraint listings_category_check
  check (category in (
    'Crops and Vegetables',
    'Fruits',
    'Poultry',
    'Small Livestock',
    'Large Livestock',
    'Aquaculture Products',
    'Seeds, Seedlings & Planting Materials',
    'Feeds & Animal Nutrition',
    'Fertilizers & Crop Protection',
    'YFC & Value Added Products',
    'Farm Fresh & Natural Products'
  )) not valid;

update public.users
   set shop_category = 'Aquaculture Products'
 where shop_category in ('Aquatics', 'Aquaculture', 'Ornamental Fish');

update public.users
   set shop_category = null
 where shop_category is not null
   and shop_category not in (
    'Crops and Vegetables',
    'Fruits',
    'Poultry',
    'Small Livestock',
    'Large Livestock',
    'Aquaculture Products',
    'Seeds, Seedlings & Planting Materials',
    'Feeds & Animal Nutrition',
    'Fertilizers & Crop Protection',
    'YFC & Value Added Products',
    'Farm Fresh & Natural Products',
    'Mixed / All'
  );
