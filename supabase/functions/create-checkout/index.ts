// Supabase Edge Function: create-checkout
// POST { priceId, successUrl, cancelUrl } with a user bearer token
// -> { url } for Stripe Checkout (subscription mode).
//
// Secrets (supabase secrets set):
//   STRIPE_SECRET_KEY   sk_test_/sk_live_
//   SUPABASE_URL, SUPABASE_ANON_KEY are injected automatically.
import Stripe from "npm:stripe@^17";
import { createClient } from "npm:@supabase/supabase-js@^2";

const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY")!, {
  httpClient: Stripe.createFetchHttpClient(),
});

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST")
    return Response.json({ error: "POST only" }, { status: 405, headers: cors });

  const token = req.headers.get("Authorization")?.replace("Bearer ", "");
  if (!token)
    return Response.json({ error: "auth required" }, { status: 401, headers: cors });

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!
  );
  const { data: { user }, error } = await supabase.auth.getUser(token);
  if (error || !user)
    return Response.json({ error: "bad token" }, { status: 401, headers: cors });

  const { priceId, successUrl, cancelUrl } = await req.json();
  if (!priceId)
    return Response.json({ error: "priceId required" }, { status: 400, headers: cors });

  const session = await stripe.checkout.sessions.create({
    mode: "subscription",
    line_items: [{ price: priceId, quantity: 1 }],
    client_reference_id: user.id,
    customer_email: user.email,
    success_url: successUrl,
    cancel_url: cancelUrl,
    metadata: { user_id: user.id },
  });

  return Response.json({ url: session.url }, { headers: cors });
});
