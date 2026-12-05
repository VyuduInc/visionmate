# Visionmate backend

Stack: **Supabase free tier** (Postgres + Auth + Storage + Realtime + Edge Functions) + **Stripe** + frontend on **GitHub Pages**. $0/month until real traction.

The frontend already speaks Supabase (`db.js`): **empty `config.js` = demo mode** (localStorage, sample people); **keys in `config.js` = live mode** (email-OTP sign-in, real Postgres, polling chat). No other code change needed to go live.

## 1. Create the Supabase project (needs Jeremy — 5 min)

1. https://supabase.com → sign in with GitHub → **New project** (free tier)
2. Copy the project URL + `anon` key + `service_role` key from **Settings → API**
3. Put URL + anon key in `config.js` (safe to commit — RLS protects everything)
4. **SQL Editor** → paste `supabase/schema.sql` → Run
5. **SQL Editor** → paste `supabase/seed.sql` → Run → 8 demo people appear in Discover

## 2. Test the whole product with two accounts

Demo users are real sign-inable accounts — password **`demo1234`** for all
(`maya@`, `daniel@`, `priya@`, `marcus@`, `elena@`, `jasmine@`, `theo@`, `aisha@` `@visionmate.demo`).

Sign-in is email OTP. In the Supabase dashboard, **Authentication → Sign In / Providers**: leave Email on; for demo accounts use password sign-in (`Sign in with password` is enabled by default — the OTP screen also accepts these users via a code if email is configured). For a quick local test, email delivery isn't needed for password accounts — wire a password sign-in button or use the dashboard to log sessions.

Full loop to try:

1. Sign up as yourself → finish onboarding → your board goes live
2. Discover → open Maya → **I'm interested** with a note
3. In a second browser, sign in as `maya@visionmate.demo` → **Subscribers** shows YOU in her Interest column with your note
4. Maya taps **Accept and message** → chat opens on both sides (4s poll)

## 3. Edge functions (Stripe — inactive until pricing is decided)

```sh
brew install supabase/tap/supabase
supabase login
supabase link --project-ref YOUR_REF
supabase functions deploy create-checkout
supabase functions deploy stripe-webhook
supabase secrets set STRIPE_SECRET_KEY=sk_test_... SUPABASE_SERVICE_ROLE_KEY=eyJ...
```

The prototype's open question — *"Free with paid boosts, a subscription, or something else?"* — is still unanswered, so **no Stripe products exist yet**. Once you decide:

```sh
stripe products create --name "Visionmate Plus" --description "..."
stripe prices create --product prod_... --unit-amount 999 --currency usd --recurring interval=month
supabase secrets set STRIPE_WEBHOOK_SECRET=whsec_...
```

Webhook endpoint: `https://YOUR_REF.supabase.co/functions/v1/stripe-webhook`
(events: `checkout.session.completed`, `customer.subscription.updated`, `customer.subscription.deleted`)

## 4. What the schema enforces (product rules → Postgres)

| Rule | Enforcement |
|---|---|
| Support or Interest, one at a time, switchable | `unique(subscriber_id, owner_id)` — upsert flips type |
| Interest note ≤ 200 chars | `char_length` check |
| Support public, Interest private | RLS: support rows readable by all, interest rows only by the two people |
| Only the owner messages first | Only `owner_id` can insert a conversation, and only for someone who marked interest |
| "Not for me" is silent | `passes` readable only by the passer |
| Living photos only to accepted people | private `living` bucket + storage RLS via `is_accepted()` |
| Board minimums before Discover | `board_is_complete()` + `discoverable_profiles` view (2 headshots, 2 rooms, 5 pins, 2 milestones per track) |
| Banned/suspended invisible + read-only | `is_banned()` in write policies + `discoverable_profiles` filter |
| Role changes are super-only; ban fields staff-only | `guard_profile_admin` trigger (owners update their row, but can't self-promote) |
| Staff can approve/reject photos, nothing else | `guard_photo_mod` trigger locks owner/kind/path/caption |

## 5. Moderation console (#admin)

Two staff tiers: **`mod`** (reports queue, photo review, suspend, ban) and
**`super`** (everything a mod does, plus grant/revoke roles). `user` is everyone
else. Make yourself super after first sign-in:

```sql
update public.profiles set role = 'super' where id = 'your-user-uuid';
```

The console (`#admin`, nav link appears for staff) has five tabs:

- **Overview** — member counts, new-this-week, open reports, pending photos, suspensions/bans, plus the last admin actions
- **Reports** — every filed report with reporter/reported names; resolve, dismiss, or ban the reported user in one click
- **Photo review** — pending room photos with Approve/Reject (only approved photos ever render)
- **Members** — searchable user list with role + status badges; suspend 7d/30d, ban, restore, and (super only) role chips
- **Audit log** — `admin_actions` records every moderation action: actor, target, action, timestamp

Password recovery is self-service: "Forgot password?" on the sign-in screen
sends a reset email (`resetPasswordForEmail`). Admin-triggered resets would
need a service-role edge function — skipped deliberately since emails aren't
stored in `profiles` (privacy).

Demo: sign in as `admin@visionmate.demo` / `demo1234`, or browse demo mode —
the demo account is a super so the console is fully clickable.

## 6. How the frontend maps to the DB

`db.js` translates between the app's `S` state object and Postgres on every `save()` (debounced write-through) and at boot:

- `S.me` ↔ `profiles` row; `S.myPins` ↔ `pins`; `S.myTimeline` ↔ `timeline_entries`; `headshots`/`living` ↔ `photos`
- `me.clauses` + `me.clauseNote` ↔ `profiles.clauses` jsonb (`note` key carries the free text);
  `me.showClauses` ↔ `show_clauses`. Clause levels: `talk` | `sessions` | `ladder` per stage
  (`dating`/`engaged`/`marriage`); `fidelity`: `zero` | `repair` | `casebycase`. The clause block
  renders on the public board (with match lines against the viewer's own pledges) plus a seal on
  cards — a commitment signal that can't be quietly dropped, since it's on display. Clauses are
  pledges of effort, never obligations — the feature explicitly does not apply to abuse.
- `S.mySubs` + `S.subNotes` ↔ `subscriptions` (subscriber side); `S.subscribers` ← `subscriptions` (owner side)
- `S.passed` ↔ `passes`; `S.chats` + `S._convs` ↔ `conversations` + `messages`
- `S.people` ← `discoverable_profiles` + related pins/timeline/approved photos
- Photo art descriptors ride in `photos.meta` / `pins.meta` until real uploads land in Storage (then `storage_path` holds `{uid}/{file}` and `art()` renders `{src}`)

## 7. Still to do

- **Apple/Google OAuth** — buttons are wired; enable providers in the dashboard
- **Business model decision** → then the Stripe path above goes live
