-- Each plan has one billing period, matching the admin website's plan cards:
--   Animart Basic     -> monthly (free 1-month trial)
--   Animart Essential -> weekly
--   Animart Pro       -> monthly
--   Animart Elite     -> yearly
--
-- A trigger sets subscriptions.billing_cycle from the plan on every new
-- request and whenever the plan changes, so neither the app nor the admin
-- site can store, e.g., a monthly Elite. Existing rows are left as they were
-- billed.

create or replace function public.subscriptions_set_billing_cycle()
returns trigger
language plpgsql
as $$
begin
  new.billing_cycle := case new.plan
    when 'Animart Essential' then 'weekly'
    when 'Animart Elite' then 'yearly'
    else 'monthly'
  end;
  return new;
end;
$$;

drop trigger if exists subscriptions_set_billing_cycle on public.subscriptions;
create trigger subscriptions_set_billing_cycle
  before insert or update of plan, billing_cycle on public.subscriptions
  for each row
  execute function public.subscriptions_set_billing_cycle();
