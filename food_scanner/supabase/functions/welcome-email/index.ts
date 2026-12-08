// Sends the signed-in user a one-time welcome email through Resend (free tier).
// Called by the app right after sign-up (or after a Google user finishes or skips their profile).
// Secrets (Supabase > Edge Functions > Secrets):
//   RESEND_API_KEY  required; without it the function does nothing ("not_configured")
//   WELCOME_FROM    optional, e.g. "Food Scanner <hello@yourdomain.com>" (domain verified in Resend).
//                   Default "Food Scanner <onboarding@resend.dev>" only delivers to the Resend account's own email.
import { createClient } from "npm:@supabase/supabase-js@2";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

const esc = (s: string) =>
  s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));

Deno.serve(async (req) => {
  const auth = req.headers.get("Authorization");
  if (!auth) return json({ error: "not signed in" }, 401);
  const url = Deno.env.get("SUPABASE_URL")!;
  const asUser = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: auth } },
  });
  const { data: { user } } = await asUser.auth.getUser();
  if (!user?.email) return json({ error: "not signed in" }, 401);

  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: profile } = await admin
    .from("profiles")
    .select("first_name, welcome_email_sent_at")
    .eq("id", user.id)
    .maybeSingle();
  if (profile?.welcome_email_sent_at) return json({ status: "already_sent" });

  const key = Deno.env.get("RESEND_API_KEY");
  if (!key) return json({ status: "not_configured" });
  const from = Deno.env.get("WELCOME_FROM") ?? "Food Scanner <onboarding@resend.dev>";
  const name = esc((profile?.first_name ?? "").trim());

  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      from,
      to: [user.email],
      subject: "Welcome to Food Scanner",
      html: `<p>Hi${name ? " " + name : ""},</p>
<p>Welcome to <b>Food Scanner</b>! Your account is ready.</p>
<ul>
  <li>Scan any food barcode to see its ingredients and a health score.</li>
  <li>Get suggestions and healthier alternatives.</li>
  <li>Sort ingredients into your own lists (Vegan, Dairy, Avoid...).</li>
  <li>Your scans are saved to your account.</li>
</ul>
<p>Happy scanning!<br>The Food Scanner team</p>`,
    }),
  });
  if (!res.ok) return json({ status: "failed", detail: await res.text() }, 502);

  await admin.from("profiles").update({ welcome_email_sent_at: new Date().toISOString() }).eq("id", user.id);
  return json({ status: "sent" });
});
