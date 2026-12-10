-- CHOPE! Lunch Rush: paste all of this into the Supabase SQL editor and run it once.

create table if not exists rounds (
  id bigserial primary key,
  opens_at timestamptz not null,
  closes_at timestamptz not null
);

create table if not exists taps (
  round_id bigint not null references rounds(id) on delete cascade,
  nick text not null,
  tapped_at timestamptz not null default now(),
  diff_ms int not null,               -- negative = tapped before open (kiasu)
  primary key (round_id, nick)        -- one tap per player per round
);

-- Anyone can read. Writes only go through the functions below, which stamp the server time.
alter table rounds enable row level security;
alter table taps enable row level security;
drop policy if exists "read rounds" on rounds;
drop policy if exists "read taps" on taps;
create policy "read rounds" on rounds for select using (true);
create policy "read taps" on taps for select using (true);

alter publication supabase_realtime add table rounds, taps;

-- Server clock, so every phone can sync its countdown to the database.
create or replace function server_now() returns timestamptz
language sql stable as $$ select now() $$;

-- Start the next round, but only if the current one is over. Any client can call it;
-- the advisory lock makes sure only one new round is created.
create or replace function next_round() returns rounds
language plpgsql security definer set search_path = public as $$
declare r rounds;
begin
  perform pg_advisory_xact_lock(4242);
  select * into r from rounds order by id desc limit 1;
  if r.id is null or r.closes_at < now() then
    insert into rounds (opens_at, closes_at)
    values (now() + interval '7 seconds', now() + interval '10 seconds')
    returning * into r;
  end if;
  return r;
end $$;

-- Record a tap. The server's now() is the official time.
create or replace function tap(p_nick text) returns taps
language plpgsql security definer set search_path = public as $$
declare r rounds; t taps;
begin
  select * into r from rounds order by id desc limit 1;
  if r.id is null or now() > r.closes_at then
    raise exception 'round closed';
  end if;
  insert into taps (round_id, nick, diff_ms)
  values (r.id, left(trim(p_nick), 16),
          round(extract(epoch from (now() - r.opens_at)) * 1000)::int)
  on conflict do nothing
  returning * into t;
  return t;
end $$;

-- Round winners = fastest non-early tap per round.
create or replace view leaderboard as
select nick, count(*) as wins, min(diff_ms) as best_ms
from (
  select distinct on (round_id) round_id, nick, diff_ms
  from taps where diff_ms >= 0
  order by round_id, diff_ms
) w
group by nick
order by wins desc, best_ms asc
limit 10;

grant select on leaderboard to anon, authenticated;
grant execute on function server_now(), next_round(), tap(text) to anon, authenticated;
