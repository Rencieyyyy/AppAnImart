-- Expand the marketplace category list and keep previous aquaculture listings
-- available under the combined Aquaculture Products category.

alter table public.listings
  drop constraint if exists listings_category_check;

update public.listings
   set category = 'Aquaculture Products'
 where category in ('Aquaculture', 'Ornamental Fish');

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
    'Farm Fresh & Natural Products',
    'Hatching & Breeding Products'
  )) not valid;
