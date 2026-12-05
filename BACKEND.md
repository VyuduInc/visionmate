# Visionmate backend

Stack: **Supabase free tier** (Postgres + Auth + Storage + Realtime + Edge Functions) + **Stripe** + frontend on **GitHub Pages**. $0/month until real traction.

## 1. Create the Supabase project (needs Jeremy — 5 min)

1. https://supabase.com → sign in with GitHub → **New project** (free tier)
2. Copy the project URL + `anon` key + `service_role` key from **Settings → API**
3. Put URL + anon key in `config.js` (safe to commit — RLS protects everything)
4. Run the schema: **SQL Editor** → paste `supabase/schema.sql` → Run
   (or `supabase link && supabase db push` if you install the CLI)

Auth: enable **Email** provider now; Apple/Google providers go in **Authentication → Providers** when we wire the onboarding buttons.

## 2. Deploy the edge functions

```sh
brew install supabase/tap/supabase
supabase login
supabase link --project-ref YOUR_REF
supabase functions deploy create-checkout
supabase functions deploy stripe-webhook
supabase secrets set STRIPE_SECRET_KEY=sk_test_... SUPABASE_SERVICE_ROLE_KEY=eyJ...
```

## 3. Stripe (blocked on one decision: pricing)

The prototype's open question — *"Free with paid boosts, a subscription, or something else?"* — is still unanswered, so **no Stripe products exist yet**. That's intentional: products go in your live account, and pricing is your call.

Once you decide, create them with:

```sh
stripe products create --name "Visionmate Plus" --description "..."
stripe prices create --product prod_... --unit-amount 999 --currency usd --recurring interval=month
```

then set `STRIPE_PRICE_ID` in the app and the webhook secret:

```sh
supabase secrets set STRIPE_WEBHOOK_SECRET=whsec_...
```

Webhook endpoint to add in the Stripe dashboard:
`https://YOUR_REF.supabase.co/functions/v1/stripe-webhook`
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
| Board minimums before Discover | `board_is_complete()` + `discoverable_profiles` view (2 headshots, 2 room photos, 5 pins, 2 milestones per track) |

## 5. Still to do (next milestones)

- Swap the frontend's localStorage state for Supabase queries (schema is built to mirror the seed data 1:1)
- Auth screens → `supabase.auth` (email magic link first, then Apple/Google)
- Realtime chat via Supabase Realtime on `messages`
- Photo upload → Storage + a review queue (open question: human, automated, or both)
- Decide the business model, then the Stripe wiring above goes live
