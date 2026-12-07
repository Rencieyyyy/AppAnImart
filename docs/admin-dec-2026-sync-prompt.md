# Prompt for the admin website: sync with the Nov–Dec 2026 app changes

Copy everything below the line into a session on the admin website project.

---

The AgriMart mobile app (formerly AniMart) shares its Supabase database with
this admin website. Between 24 Nov and 7 Dec 2026 the app changed its plans,
added Premium Seller business verification, replaced the marketplace
categories and renamed the brand. The database migrations live in the app repo
and are applied to the shared database from there. **Do not create or re-run
them here.** Before changing any code, query the live schema (columns,
constraints, policies) for every table named below and work from what is
actually there.

Please update the admin website to match. For each section: find every place
in this codebase that touches it, update it, and list what you changed.

## 1. Subscription plans: new names, weekly billing

Migration `20260728000000_subscription_plan_restructure.sql`:

- `subscriptions.plan` and `users.plan` now only allow
  `'Animart Basic' | 'Animart Essential' | 'Animart Pro' | 'Animart Elite'`
  (default `'Animart Basic'`). Old rows were converted: Free → Animart Basic,
  Premium → Animart Pro, Super Premium → Animart Elite.
- `subscriptions.billing_cycle` now allows `'weekly'` as well as
  `'monthly'` and `'yearly'`.
- New function `seller_tiers(uuid[])` returns each seller's current tier, used
  by the app to rank the feed and show badges.

The plans as the app defines them:

| Plan | Default price | Billing cycle | Duration | Max active listings | Benefits |
|---|---|---|---|---|---|
| Animart Basic | ₱0 | monthly | 30 days (free trial) | 3 | none |
| Animart Essential | ₱99 | weekly | 7 days | 10 | Verified badge, basic analytics, priority placement, chat support |
| Animart Pro | ₱299 | monthly | 30 days | unlimited | Verified badge, full analytics, priority placement, chat support |
| Animart Elite | ₱2,999 | yearly | 365 days | unlimited | Verified + Super Premium badge, full analytics, **top** placement, chat support, homepage banner |

How the app reads and writes plan data:

- It reads `prices` (`plan, price, discount_percent, promo_deadline,
  listing_capacity`) and matches the `plan` column to the new names first,
  then falls back to the old ones (Free / Premium / Super Premium). A
  `promo_deadline` in the past turns the discount off. A non-null
  `listing_capacity` overrides the listing limit.
- A plan request inserts into `subscriptions`: `user_id, plan` (new name),
  `price` (after discount), `billing_cycle, status = 'pending', requested_at,
  receipt_url, reference_number`. A user can only have one pending request
  at a time.
- It reads `app_settings` keys `premium_payment_instructions`,
  `support_phone` and `support_email`.

Update the admin website:

1. **Prices / plan management**: show and edit rows for the four new plan
   names, including `discount_percent`, `promo_deadline` and
   `listing_capacity`. If `prices` still has rows under the old names, show
   them as legacy or offer to rename them. Don't silently drop them.
2. **Pending requests and approval**: show the new plan names and a
   Weekly / Monthly / Yearly label. When approving, set `expires_at` from the
   cycle: `weekly` = +7 days, `monthly` = +30 days, `yearly` = +365 days.
3. **Everywhere plans appear** (member lists, member detail, filters,
   dropdowns, badges, CSV exports, revenue and analytics charts): replace the
   hard-coded Free / Premium / Super Premium names with the four new ones,
   and count `weekly` correctly in any revenue normalisation (for example
   monthly-equivalent revenue).
4. **Plan cards show Elite as "₱2,999 / month". That's wrong.** Animart
   Elite is **yearly** (₱2,999 / year, 365 days). Derive each card's period
   suffix from the plan's billing cycle (Essential "/ week", Basic and Pro
   "/ month", Elite "/ year") rather than hard-coding "/ month".
5. Any form that writes `plan` or `billing_cycle` must use only the allowed
   values above, or the insert will fail the check constraints.

## 2. New: Premium Seller business verification (admin review queue)

Migrations `20261203000000_seller_business_verification.sql` and
`20261204000000_seller_verification_expiry.sql`:

- New table `seller_verifications`: `id, user_id, doc_type, document_path,
  status ('pending' | 'approved' | 'rejected'), admin_note, created_at,
  updated_at`.
- `doc_type` values: `'barangay_clearance'` (Barangay Clearance),
  `'dti'` (DTI Registration), `'bir'` (BIR Certificate).
- Documents are JPEG images in the **private** storage bucket
  `verification-docs`, at `document_path` (`<user_id>/<timestamp>_<doc_type>.jpg`).
  Admins can read them under the existing RLS policies. Use a signed URL to
  display them.
- New columns `users.verified_business boolean` and
  `users.verified_until timestamptz`.
- A trigger does the badge bookkeeping. When an admin sets `status =
  'approved'`, it sets `verified_business = true` and `verified_until = now()
  + 6 months`. Any other status clears both. **Only update `status` and
  `admin_note`.** Don't write `verified_business` or `verified_until`
  directly.
- The `public_profiles` view only reports `verified_business` as true while
  `verified_until` is in the future.
- Row-level security: rows in `admins` can select and update every
  verification. Sellers can only insert and read their own.

Build:

1. A **Seller Verifications** page: a list filterable by status (default:
   pending, oldest first) showing seller name, shop name, document type,
   submitted date and the document image (opens full size).
2. **Approve** and **Reject** actions. Reject requires an `admin_note`, which
   the app shows to the seller. Approve takes an optional note.
3. On member and seller detail pages: a "Verified business" badge with
   "valid until <date>" (expired if past), plus that seller's verification
   history.
4. A pending-count badge in the navigation, if the site has one for other
   queues.

## 3. Marketplace categories replaced

Migrations `20261204010000_expand_marketplace_categories.sql` and
`20261207000000_retire_old_categories.sql`.

`listings.category` now only accepts these 11 values (check constraint is
`NOT VALID`, so older rows aren't re-checked):

1. Crops and Vegetables
2. Fruits
3. Poultry
4. Small Livestock
5. Large Livestock
6. Aquaculture Products
7. Seeds, Seedlings & Planting Materials
8. Feeds & Animal Nutrition
9. Fertilizers & Crop Protection
10. YFC & Value Added Products
11. Farm Fresh & Natural Products

What changed:

- Removed: Aquaculture, Aquatics, Ornamental Fish (moved into **Aquaculture
  Products**), Livestock (now Small or Large Livestock) and
  **Hatching & Breeding Products** (dropped).
- `listings.subcategory` holds the type within a category:
  - **Poultry**: Chicken, Gamefowl, Duck, Turkey, Peacock, Pigeon, Quail,
    Guinea Fowl, Ostrich, Dove, Goose
  - **Large Livestock**: Pig, Goat, Cattle, Water Buffalo, Sheep, Horse
  - **Small Livestock**: Rabbit, Guinea Pig, Hamster, Hedgehog
  - **Aquaculture Products**: Tilapia, Milkfish (Bangus), Catfish (Hito),
    Carp, Gourami, Eel, Mudfish, Mud Crab (Alimango), Oyster, Mussel, Clam,
    Sea Cucumber, Seaweed Seedlings, Lobster, Prawn, Shrimp, Koi, Goldfish,
    Betta, Guppy, Molly, Platy, Swordtail, Flowerhorn, Arowana, Discus,
    Angelfish, Oscar, Cichlids, Tetra, Stingray, Pleco, Dragon Fish,
    Aquarium Shrimp, Aquarium snails
  - All other categories have no subcategory.
- `listings.breed`, `age` and `weight` are required only for Poultry, Small
  Livestock, Large Livestock and Aquaculture Products. Other listings save
  them as empty strings.
- `users.shop_category` (a seller's main shop category) now allows the 11
  categories plus `'Mixed / All'`. Old values were renamed (Aquatics /
  Aquaculture / Ornamental Fish → Aquaculture Products) or set to null.

Update the admin website:

1. Replace every hard-coded category list (listing filters, moderation
   views, edit-listing forms, charts grouped by category, shop-category
   displays, exports) with the 11 categories above, in that order. Put them
   in **one** shared constant so they can't drift apart.
2. Add a subcategory filter or column where listings are filtered by
   category.
3. Rows still stored under a removed category (most likely "Hatching &
   Breeding Products") should still display. Show them under an "Other /
   legacy" group rather than crashing or hiding them. Report how many such
   rows exist.

## 4. Brand rename: AniMart → AgriMart

The app is now **AgriMart**, with new logo and icon artwork. Replace
user-visible "AniMart" text on the admin site (page titles, headers,
emails, notification text) with "AgriMart". Leave database names, table
names, URLs, project IDs and the plan names (`Animart Basic` and so on)
unchanged. If the admin site shows the logo, tell me which files need
replacing rather than guessing. I'll supply the new artwork.

## 5. `payment_methods` is unchanged, plus a new `user_payment_methods` table

`public.payment_methods` is still the admin-managed GCash accounts table
(the app reads `id, account_name, account_number, qr_url` where
`is_active = true`, ordered by `sort_order`). **Keep managing it as before.**

Migration `20261207010000_user_payment_methods.sql` adds a separate table,
`user_payment_methods` (`id, user_id, method ('gcash' | 'maya' | 'bank' |
'cash' | 'other'), account_name, account_number, qr_url, created_at`), and a
public storage bucket, `user-payment-qr`. These hold the payment details users
send each other in chat. The admin site doesn't need to manage them. Just
make sure nothing here confuses the two tables, and only add a read-only view
of a member's payment methods if it helps with dispute handling.

## When you're done

Give me a short summary:
- Files changed, grouped by the five sections above.
- Anything you couldn't do or needed a decision on.
- Anything in the live schema that differs from what this prompt describes.
