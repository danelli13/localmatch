import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !serviceKey || !anonKey) return reply({ error: "Server configuration missing" }, 500);

  const authorization = req.headers.get("Authorization");
  if (!authorization) return reply({ error: "Please verify your email and sign in first." }, 401);

  const userClient = createClient(url, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: { user }, error: authError } = await userClient.auth.getUser();
  if (authError || !user) return reply({ error: "Your sign-in session could not be verified. Please sign in again." }, 401);
  if (!user.email_confirmed_at) {
    return reply({ error: "Please verify your email address before completing business registration." }, 403);
  }

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return reply({ error: "Invalid registration details." }, 400); }

  const name = String(body.business_name ?? "").trim().slice(0, 160);
  const contactName = String(body.contact_name ?? "").trim().slice(0, 120);
  const email = String(user.email ?? "").trim().toLowerCase();
  const phone = String(body.phone ?? "").trim().slice(0, 40);
  const websiteRaw = String(body.website ?? "").trim().slice(0, 250);
  const category = String(body.category ?? "").trim().slice(0, 100);
  const services = String(body.services ?? "").trim().slice(0, 2000);
  const serviceArea = String(body.service_area ?? "").trim().slice(0, 250);
  const description = String(body.description ?? "").trim().slice(0, 1000);
  const planId = String(body.plan_id ?? "").trim();
  const radiusRaw = Number(body.service_radius_miles ?? 15);
  const radius = Number.isInteger(radiusRaw) && radiusRaw >= 1 && radiusRaw <= 250 ? radiusRaw : 15;
  const zipCodes = [...new Set(
    String(body.zip_codes ?? "").split(/[\\s,;]+/).map((z) => z.replace(/[^0-9]/g, "")).filter((z) => /^\\d{5}$/.test(z))
  )].slice(0, 100);

  if (name.length < 2 || contactName.length < 2 || !email || category.length < 2 || services.length < 2) {
    return reply({ error: "Business name, contact name, category, and services are required." }, 400);
  }
  if (zipCodes.length === 0) return reply({ error: "Enter at least one valid five-digit ZIP code." }, 400);
  if (!["starter", "growth", "premium"].includes(planId)) return reply({ error: "Choose a business plan to continue." }, 400);

  let website: string | null = null;
  if (websiteRaw) {
    try {
      const parsed = new URL(websiteRaw.startsWith("http") ? websiteRaw : "https://" + websiteRaw);
      if (!["http:", "https:"].includes(parsed.protocol)) throw new Error("Invalid website");
      website = parsed.toString();
    } catch {
      return reply({ error: "Enter a valid website address, or leave it blank." }, 400);
    }
  }

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

  const { data: membership, error: membershipError } = await admin
    .from("business_members")
    .select("business_id,businesses(name,status)")
    .eq("user_id", user.id)
    .maybeSingle();
  if (membershipError) return reply({ error: membershipError.message }, 500);
  if (membership?.businesses) {
    return reply({
      error: "This account is already linked to a business.",
      business_name: membership.businesses.name,
      status: membership.businesses.status,
    }, 409);
  }

  const { data: duplicate, error: duplicateError } = await admin
    .from("businesses")
    .select("id,status")
    .eq("email", email)
    .maybeSingle();
  if (duplicateError) return reply({ error: duplicateError.message }, 500);
  if (duplicate) return reply({ error: "A business is already registered with this email address. Please contact Little Ditty's Search for help." }, 409);

  const slugBase = name.toLowerCase().normalize("NFKD").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 48) || "local-business";
  const slug = slugBase + "-" + crypto.randomUUID().slice(0, 8);

  const { data: business, error: businessError } = await admin
    .from("businesses")
    .insert({
      name,
      slug,
      status: "pending",
      website,
      phone: phone || null,
      email,
      description: description || services,
      contact_name: contactName,
      requested_plan_id: planId,
    })
    .select("id,name,status,requested_plan_id")
    .single();

  if (businessError || !business) return reply({ error: businessError?.message ?? "Business registration could not be saved." }, 400);

  const { error: providerError } = await admin.from("providers").insert({
    business_id: business.id,
    auth_user_id: user.id,
    business_name: name,
    contact_name: contactName,
    email,
    phone: phone || null,
    category,
    services,
    zip: zipCodes[0],
    service_zips: zipCodes.join(","),
    service_area: serviceArea || null,
    service_radius_miles: radius,
    active: false,
  });

  if (providerError) {
    await admin.from("businesses").delete().eq("id", business.id);
    return reply({ error: providerError.message }, 400);
  }

  const { error: memberError } = await admin.from("business_members").insert({
    business_id: business.id,
    user_id: user.id,
    role: "owner",
  });

  if (memberError) {
    await admin.from("providers").delete().eq("business_id", business.id);
    await admin.from("businesses").delete().eq("id", business.id);
    return reply({ error: memberError.message }, 400);
  }

  return reply({
    success: true,
    business: { id: business.id, name: business.name, status: "pending" },
    message: "Your business registration has been submitted for review. No payment has been collected.",
  }, 201);
});
