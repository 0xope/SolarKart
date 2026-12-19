-- Solar Kart inventory (Supabase / Postgres): what each wallet OWNS (shop items, bundles,
-- garage upgrade levels). Written by web/api/shop.js after a payment is checked on-chain.
-- The game takes this list as the truth when the player is signed in, and the race server
-- checks upgrade levels against it, so editing the game's save file gains nothing.
-- Run once AFTER wallet_history.sql: Supabase dashboard > SQL Editor > paste > Run.
-- Safe to run again.

create table if not exists public.owned_items (
  wallet      text not null,
  item        text not null check (item ~ '^[a-z0-9_]{1,48}$'),
  sig         text not null default '',            -- the on-chain payment
  created_at  timestamptz not null default now(),
  primary key (wallet, item)
);

alter table public.owned_items enable row level security;

-- Records one purchase (a repeat is ignored).
create or replace function public.inv_add(p_wallet text, p_item text, p_sig text)
returns void
language sql security definer set search_path = public as $$
  insert into owned_items (wallet, item, sig) values (p_wallet, p_item, coalesce(p_sig, ''))
  on conflict (wallet, item) do nothing;
$$;

-- Every item id the wallet owns. Purchases from before this table existed are read from
-- the wallet history (its text is the item id for kind = 'buy').
create or replace function public.inv_get(p_wallet text)
returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(distinct item order by item), '[]'::jsonb) from (
    select item from owned_items where wallet = p_wallet
    union
    select text as item from wallet_history
     where wallet = p_wallet and kind = 'buy' and text ~ '^[a-z0-9_]{1,48}$'
  ) i;
$$;

revoke all on function public.inv_add(text, text, text) from public, anon, authenticated;
revoke all on function public.inv_get(text) from public, anon, authenticated;
grant execute on function public.inv_add(text, text, text) to service_role;
grant execute on function public.inv_get(text) to service_role;
