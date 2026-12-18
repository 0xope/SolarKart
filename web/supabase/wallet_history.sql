-- Solar Kart wallet history (Supabase / Postgres): every SGA claim and shop purchase,
-- so the wallet screen's RECENT ACTIVITY and TOTAL CLAIMED follow the wallet to any
-- phone or browser.
-- Run once: Supabase dashboard > SQL Editor > New query > paste this file > Run.
-- Safe to run again.
--
-- Only the website's server code (service role key) can use this. Rows are written by
-- web/api/claim.js and web/api/shop.js after the payment / transfer succeeded.

create table if not exists public.wallet_history (
  id          bigint generated always as identity primary key,
  wallet      text not null,
  kind        text not null,                 -- 'claim' | 'buy'
  text        text not null default '',
  amount      integer not null,              -- + received, - spent (SGA)
  sig         text unique,                   -- on-chain signature: a transfer is logged once
  created_at  timestamptz not null default now()
);

create index if not exists wallet_history_wallet on public.wallet_history (wallet, created_at desc);

alter table public.wallet_history enable row level security;

-- Adds one entry. A repeated signature is ignored.
create or replace function public.wh_add(p_wallet text, p_kind text, p_text text, p_amount integer, p_sig text)
returns void
language sql security definer set search_path = public as $$
  insert into wallet_history (wallet, kind, text, amount, sig)
  values (p_wallet, p_kind, left(p_text, 60), p_amount, nullif(p_sig, ''))
  on conflict (sig) do nothing;
$$;

-- {claimed, spent, activity: [{kind, text, amount, ts, sig}]} (newest first)
create or replace function public.wh_get(p_wallet text, p_limit integer)
returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'claimed', coalesce((select sum(amount) from wallet_history where wallet = p_wallet and kind = 'claim'), 0),
    'spent',   coalesce((select -sum(amount) from wallet_history where wallet = p_wallet and kind = 'buy'), 0),
    'activity', coalesce((
      select jsonb_agg(jsonb_build_object('kind', kind, 'text', text, 'amount', amount,
                                          'ts', extract(epoch from created_at)::bigint, 'sig', coalesce(sig, ''))
                       order by created_at desc)
      from (select * from wallet_history where wallet = p_wallet
            order by created_at desc limit greatest(1, least(p_limit, 50))) h), '[]'::jsonb)
  );
$$;

revoke all on function public.wh_add(text, text, text, integer, text) from public, anon, authenticated;
revoke all on function public.wh_get(text, integer) from public, anon, authenticated;
grant execute on function public.wh_add(text, text, text, integer, text) to service_role;
grant execute on function public.wh_get(text, integer) to service_role;
