-- Solar Kart leaderboard (Supabase / Postgres).
-- Run once: Supabase dashboard > SQL Editor > New query > paste this file > Run.
-- Safe to run again (it only creates what is missing and replaces the two functions).
--
-- Only the website's server code (service role key) can use these tables and functions.
-- The race server reports results through web/api/results.js; players never write here.

create table if not exists public.lb_players (
  wallet      text primary key,
  name        text not null default 'RACER',
  points      integer not null default 0,
  matches     integer not null default 0,
  wins        integer not null default 0,
  podiums     integer not null default 0,
  updated_at  timestamptz not null default now()
);

create table if not exists public.lb_weekly (
  week    date not null,                 -- Monday (UTC) the week starts
  wallet  text not null references public.lb_players(wallet) on delete cascade,
  points  integer not null default 0,
  primary key (week, wallet)
);

create table if not exists public.lb_matches (   -- each match is counted once
  id          text primary key,
  created_at  timestamptz not null default now(),
  result      jsonb
);

create table if not exists public.lb_daily (     -- ranked matches per wallet per day (anti-farming)
  day      date not null,
  wallet   text not null,
  matches  integer not null default 0,
  primary key (day, wallet)
);

create index if not exists lb_players_points on public.lb_players (points desc, updated_at);
create index if not exists lb_weekly_points on public.lb_weekly (week, points desc);

-- Locked down: no access through the public (anon / logged-in) API keys.
alter table public.lb_players enable row level security;
alter table public.lb_weekly  enable row level security;
alter table public.lb_matches enable row level security;
alter table public.lb_daily   enable row level security;

-- Records one match. Returns {duplicate} or {ranked, rows:[{wallet, pts, capped}]}.
-- p_rows: [{wallet, name, place, pts, fin, left, review}]
create or replace function public.lb_record_match(
  p_match text, p_rows jsonb, p_week date, p_day date, p_daily_cap integer, p_max_pts integer
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  r jsonb; w text; nm text; place int; fin boolean; pts int; cnt int; capped boolean;
  out_rows jsonb := '[]'::jsonb;
begin
  insert into lb_matches (id, result) values (p_match, p_rows) on conflict (id) do nothing;
  if not found then
    return jsonb_build_object('duplicate', true);
  end if;
  for r in select * from jsonb_array_elements(p_rows) loop
    w := r->>'wallet';
    continue when w is null or length(w) < 32 or length(w) > 44;
    nm := left(coalesce(nullif(upper(regexp_replace(coalesce(r->>'name', ''), '[^A-Za-z0-9 _-]', '', 'g')), ''), 'RACER'), 12);
    place := coalesce((r->>'place')::int, 0);
    fin := coalesce((r->>'fin')::boolean, false) and not coalesce((r->>'left')::boolean, false);
    insert into lb_daily (day, wallet, matches) values (p_day, w, 1)
      on conflict (day, wallet) do update set matches = lb_daily.matches + 1
      returning matches into cnt;
    capped := cnt > p_daily_cap;
    pts := case when capped or coalesce((r->>'review')::boolean, false) or coalesce((r->>'left')::boolean, false) then 0
                else greatest(0, least(p_max_pts, coalesce((r->>'pts')::int, 0))) end;
    insert into lb_players as p (wallet, name, points, matches, wins, podiums, updated_at)
      values (w, nm, pts, 1, case when fin and place = 1 then 1 else 0 end,
              case when fin and place between 1 and 3 then 1 else 0 end, now())
      on conflict (wallet) do update set
        name = excluded.name,
        points = p.points + excluded.points,
        matches = p.matches + 1,
        wins = p.wins + excluded.wins,
        podiums = p.podiums + excluded.podiums,
        updated_at = now();
    insert into lb_weekly as k (week, wallet, points) values (p_week, w, pts)
      on conflict (week, wallet) do update set points = k.points + excluded.points;
    out_rows := out_rows || jsonb_build_object('wallet', w, 'pts', pts, 'capped', capped);
  end loop;
  delete from lb_daily where day < p_day - 2;                       -- keep the table small
  return jsonb_build_object('ranked', jsonb_array_length(out_rows), 'rows', out_rows);
end $$;

-- One board: {rows:[{name, wallet, points, matches, wins, podiums}], total, me:{position, ...} | {}}
-- p_week null = all time. Ties: whoever got there first ranks higher.
create or replace function public.lb_board(p_week date, p_me text, p_limit integer)
returns jsonb
language sql stable security definer set search_path = public as $$
  with board as (
    select p.wallet, p.name, coalesce(k.points, p.points) as points, p.matches, p.wins, p.podiums,
           row_number() over (order by coalesce(k.points, p.points) desc, p.updated_at asc, p.wallet) as position
    from lb_players p
    left join lb_weekly k on k.wallet = p.wallet and k.week = p_week
    where p_week is null or k.wallet is not null
  )
  select jsonb_build_object(
    'rows', coalesce((select jsonb_agg(to_jsonb(b) - 'position' order by b.position)
                      from (select * from board order by position limit greatest(1, least(p_limit, 100))) b), '[]'::jsonb),
    'total', (select count(*) from board),
    'me', coalesce((select to_jsonb(b) - 'wallet' from board b where b.wallet = p_me), '{}'::jsonb)
  );
$$;

revoke all on function public.lb_record_match(text, jsonb, date, date, integer, integer) from public, anon, authenticated;
revoke all on function public.lb_board(date, text, integer) from public, anon, authenticated;
grant execute on function public.lb_record_match(text, jsonb, date, date, integer, integer) to service_role;
grant execute on function public.lb_board(date, text, integer) to service_role;
