-- Solar Kart SGA earnings (Supabase / Postgres): what each wallet has WON in online
-- matches and not claimed yet. The race server reports every match result to
-- web/api/results.js, which credits the winnings here. web/api/claim.js only ever pays
-- out what this table says, so a player can't claim more than they really earned.
-- Run once: Supabase dashboard > SQL Editor > New query > paste this file > Run.
-- Safe to run again.

create table if not exists public.sga_balances (
  wallet      text primary key,
  pending     bigint not null default 0 check (pending >= 0),   -- won, waiting for CLAIM
  earned      bigint not null default 0,                         -- all time won
  claimed     bigint not null default 0,                         -- all time sent to the wallet
  updated_at  timestamptz not null default now()
);

-- One row per (match, wallet): a result sent twice is only paid once.
create table if not exists public.sga_match_credits (
  match       text not null,
  wallet      text not null,
  amount      integer not null check (amount >= 0),
  day         date not null default (now() at time zone 'utc')::date,
  created_at  timestamptz not null default now(),
  primary key (match, wallet)
);
create index if not exists sga_match_credits_wallet_day on public.sga_match_credits (wallet, day);

alter table public.sga_balances enable row level security;
alter table public.sga_match_credits enable row level security;

-- Credits one match. p_rows = [{wallet, amount}]. A wallet past p_daily_cap paid
-- matches today gets nothing more today. Returns {credited, skipped, duplicate}.
create or replace function public.sga_credit_match(p_match text, p_rows jsonb, p_daily_cap integer, p_max integer)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  r jsonb;
  w text;
  amt integer;
  done integer := 0;
  skipped integer := 0;
  dup integer := 0;
  today date := (now() at time zone 'utc')::date;
begin
  for r in select * from jsonb_array_elements(coalesce(p_rows, '[]'::jsonb)) loop
    w := r->>'wallet';
    amt := least(greatest(coalesce((r->>'amount')::integer, 0), 0), p_max);
    if w is null or amt <= 0 then
      skipped := skipped + 1;
      continue;
    end if;
    if exists (select 1 from sga_match_credits where match = p_match and wallet = w) then
      dup := dup + 1;
      continue;
    end if;
    if (select count(*) from sga_match_credits where wallet = w and day = today) >= p_daily_cap then
      skipped := skipped + 1;
      continue;
    end if;
    insert into sga_match_credits (match, wallet, amount, day) values (p_match, w, amt, today);
    insert into sga_balances (wallet, pending, earned) values (w, amt, amt)
      on conflict (wallet) do update set pending = sga_balances.pending + amt,
                                         earned = sga_balances.earned + amt, updated_at = now();
    done := done + 1;
  end loop;
  return jsonb_build_object('credited', done, 'skipped', skipped, 'duplicate', dup);
end;
$$;

-- Takes up to p_max of a wallet's pending winnings for a claim (atomic: two claims at
-- once can't both take the same SGA). Returns the amount taken (0 = nothing).
create or replace function public.sga_take(p_wallet text, p_max bigint)
returns bigint
language plpgsql security definer set search_path = public as $$
declare
  have bigint;
  take bigint;
begin
  select pending into have from sga_balances where wallet = p_wallet for update;
  take := least(coalesce(have, 0), greatest(p_max, 0));
  if take > 0 then
    update sga_balances set pending = pending - take, updated_at = now() where wallet = p_wallet;
  end if;
  return take;
end;
$$;

-- After the transfer: p_ok = true counts it as claimed, false puts it back.
create or replace function public.sga_settle(p_wallet text, p_amount bigint, p_ok boolean)
returns void
language sql security definer set search_path = public as $$
  update sga_balances
     set pending = pending + case when p_ok then 0 else p_amount end,
         claimed = claimed + case when p_ok then p_amount else 0 end,
         updated_at = now()
   where wallet = p_wallet;
$$;

-- {pending, earned, claimed} for one wallet (zeros when it has never won).
create or replace function public.sga_get(p_wallet text)
returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(
    (select jsonb_build_object('pending', pending, 'earned', earned, 'claimed', claimed)
       from sga_balances where wallet = p_wallet),
    jsonb_build_object('pending', 0, 'earned', 0, 'claimed', 0));
$$;

revoke all on function public.sga_credit_match(text, jsonb, integer, integer) from public, anon, authenticated;
revoke all on function public.sga_take(text, bigint) from public, anon, authenticated;
revoke all on function public.sga_settle(text, bigint, boolean) from public, anon, authenticated;
revoke all on function public.sga_get(text) from public, anon, authenticated;
grant execute on function public.sga_credit_match(text, jsonb, integer, integer) to service_role;
grant execute on function public.sga_take(text, bigint) to service_role;
grant execute on function public.sga_settle(text, bigint, boolean) to service_role;
grant execute on function public.sga_get(text) to service_role;
