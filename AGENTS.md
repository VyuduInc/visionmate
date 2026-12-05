# Visionmate — repo guide for AI agents

Anti-swipe dating PWA: meet through vision boards (pins, timelines, money/goals badges), Support/Interest subscriptions, owner-messages-first chat.

## Structure

- `index.html` — the whole frontend (single file, no build step). State lives in `S`; every mutation calls `save()` + `render()`; `save()` also triggers `VM.db.push(S)`.
- `db.js` — Supabase adapter. Translates `S` ↔ Postgres. Enabled only when `config.js` has keys; otherwise the app runs in demo mode on localStorage.
- `config.js` — runtime keys (anon key is public by design). Empty = demo mode.
- `supabase/schema.sql` — tables, RLS (the product rules live HERE, not in JS), storage buckets, helper functions.
- `supabase/seed.sql` — 8 sign-inable demo users (`*@visionmate.demo` / `demo1234`), all board-complete.
- `supabase/test-stubs.sql` — auth/storage stubs so schema+seed run on vanilla Postgres (local + CI). Never run on real Supabase.
- `supabase/checks.sql` — invariant assertions; CI runs it and it must pass.
- `supabase/functions/` — Deno edge functions (Stripe checkout + webhook, inert until pricing is decided).
- `sw.js`, `manifest.webmanifest` — PWA shell. Bump `CACHE` when adding/removing assets in `ASSETS`.

## Verify changes

```sh
# JS syntax
node --check db.js
# inline script in index.html (extract + check)
python3 -c "import re;open('/tmp/i.js','w').write('\n'.join(re.findall(r'<script>(.*?)</script>',open('index.html').read(),re.S)))" && node --check /tmp/i.js

# Full DB validation on local Postgres (supabase stubs included)
initdb -D /tmp/vmdb -U postgres && pg_ctl -D /tmp/vmdb -o "-k /tmp -p 54329" start
psql -h /tmp -p 54329 -U postgres -f supabase/test-stubs.sql
psql -h /tmp -p 54329 -U postgres -v ON_ERROR_STOP=1 -f supabase/schema.sql
psql -h /tmp -p 54329 -U postgres -v ON_ERROR_STOP=1 -f supabase/seed.sql
psql -h /tmp -p 54329 -U postgres -v ON_ERROR_STOP=1 -f supabase/checks.sql   # must print "all checks passed"
```

CI (`.github/workflows/db-check.yml`) runs the same on every push.

## Serve locally

```sh
python3 -m http.server 8765   # then http://localhost:8765/index.html
```

## Conventions

- Product rules (privacy, matching gates) go in Postgres RLS/checks — mirror them in `supabase/checks.sql`.
- Deploy = push to `main` → GitHub Pages (https://vyuduinc.github.io/visionmate/).
- PRs only, never direct commits to main. Conventional Commits.
- No secrets in git — `.env.example` documents required vars.
