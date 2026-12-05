// Supabase Edge Function: stripe-webhook
// Stripe -> this function -> public.entitlements
//
// Secrets:
//   STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET,
//   SUPABASE_URL (auto), SUPABASE_SERVICE_ROLE_KEY
//
// Stripe CLI for local dev:
//   stripe listen --forward-to <project>/functions/v1/stripe-webhook
// Dashboard endpoint for prod:
//   https://<ref>.supabase.co/functions/v1/stripe-webhook
import Stripe from "npm:stripe@^17";
import { createClient } from "npm:@supabase/supabase-js@^2";

const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY")!, {
  httpClient: Stripe.createFetchHttpClient(),
});

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
);

async function upsertEntitlement(sub: Stripe.Subscription, userId?: string) {
  const uid = userId ?? (sub.metadata?.user_id as string | undefined);
  if (!uid) return;
  const item = sub.items.data[0];
  await admin.from("entitlements").upsert({
    user_id: uid,
    stripe_customer_id: sub.customer as string,
    stripe_subscription_id: sub.id,
    price_id: item?.price.id,
    status: sub.status,
    current_period_end: item?.current_period_end
      ? new Date(item.current_period_end * 1000).toISOString()
      : null,
    updated_at: new Date().toISOString(),
  });
}

Deno.serve(async (req) => {
  const signature = req.headers.get("stripe-signature");
  if (!signature) return new Response("no signature", { status: 400 });

  let event: Stripe.Event;
  try {
    event = await stripe.webhooks.constructEventAsync(
      await req.text(),
      signature,
      Deno.env.get("STRIPE_WEBHOOK_SECRET")!
    );
  } catch (e) {
    return new Response(`bad signature: ${e.message}`, { status: 400 });
  }

  switch (event.type) {
    case "checkout.session.completed": {
      const s = event.data.object as Stripe.Checkout.Session;
      if (s.mode === "subscription" && s.subscription) {
        const sub = await stripe.subscriptions.retrieve(s.subscription as string);
        await upsertEntitlement(sub, s.client_reference_id ?? undefined);
      }
      break;
    }
    case "customer.subscription.updated":
    case "customer.subscription.deleted":
      await upsertEntitlement(event.data.object as Stripe.Subscription);
      break;
  }

  return Response.json({ received: true });
});
