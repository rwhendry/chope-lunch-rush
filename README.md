# CHOPE! Lunch Rush 🧻

Supabase Builder Day Singapore. Auntie opens the table at 0.000. Fastest tap wins; tap early and you are KIASU.

Postgres is the referee: taps are stamped with server `now()` via RPC, rounds are created atomically with an advisory lock, and every phone syncs over Supabase Realtime.

- `schema.sql`: tables, RLS, RPCs (`next_round`, `tap`, `server_now`), leaderboard view
- `index.html`: the whole app
- Big screen mode: `?screen`
