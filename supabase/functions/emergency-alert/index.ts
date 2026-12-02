const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

// tamatkan promise yang tersangkut (elak 504)
const withTimeout = <T>(p: PromiseLike<T>, ms: number, label: string): Promise<T> =>
  Promise.race([
    p,
    new Promise<T>((_, rej) => setTimeout(() => rej(new Error(`timeout: ${label}`)), ms)),
  ]);

// ambil nilai pertama yang wujud daripada beberapa nama lajur
const pick = (row: any, keys: string[]) => {
  for (const k of keys) if (row?.[k] != null) return row[k];
  return null;
};

Deno.serve(async (req) => {
  // MESTI paling atas supaya OPTIONS tak timeout (punca 504)
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    console.log("[1] POST diterima");
    const body = await req.json().catch(() => ({}));
    if (body.ping) return json({ ok: true, pong: true });

    const message = body.message ?? "Emergency alert from SmartDispense";
    const patientId = body.user_id;

    // muat web-push hanya bila perlu (elak function mati masa boot)
    console.log("[1b] muat web-push");
    const webpush = (await import("npm:web-push@3.6.7")).default;
    webpush.setVapidDetails(
      Deno.env.get("VAPID_SUBJECT")!,
      Deno.env.get("VAPID_PUBLIC_KEY")!,
      Deno.env.get("VAPID_PRIVATE_KEY")!,
    );
    console.log("[1c] web-push siap");

    const { createClient } = await import("npm:@supabase/supabase-js@2");
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );

    // 1. simpan alert (kalau gagal, teruskan hantar push)
    console.log("[2] simpan alert");
    try {
      const ins = await withTimeout(
        supabase.from("emergency_alerts").insert({ user_id: patientId, message }),
        5000,
        "insert emergency_alerts",
      );
      if (ins.error) console.error("insert alert failed:", ins.error.message);
    } catch (e) {
      console.error(String(e));
    }

    // 2. caregiver yang dipautkan kepada pesakit ni
    console.log("[3] cari caregiver");
    const { data: links, error: linkErr } = await withTimeout(
      supabase.from("caregiver_links").select("*"),
      5000,
      "select caregiver_links",
    );
    if (linkErr) throw linkErr;

    const caregiverIds = (links ?? [])
      .filter((l) => pick(l, ["patient_id", "patient_user_id", "elder_id", "user_id"]) === patientId)
      .map((l) => pick(l, ["caregiver_id", "caregiver_user_id", "caretaker_id"]))
      .filter(Boolean);

    // 3. subscription push (caregiver + pesakit sendiri)
    const targetIds = new Set([...caregiverIds, patientId]);
    console.log("[4] cari push_subscriptions");
    const { data: subs, error: subErr } = await withTimeout(
      supabase.from("push_subscriptions").select("*"),
      5000,
      "select push_subscriptions",
    );
    if (subErr) throw subErr;

    const targets = (subs ?? []).filter((s) => targetIds.has(s.user_id));

    // 4. hantar
    const payload = JSON.stringify({ title: "EMERGENCY", body: message });
    let sent = 0;
    const failures: unknown[] = [];

    console.log(`[5] hantar push kepada ${targets.length} peranti`);
    for (const s of targets) {
      try {
        await withTimeout(
          webpush.sendNotification(
            { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
            payload,
            { timeout: 5000, TTL: 60 },
          ),
          8000,
          "sendNotification",
        );
        sent++;
        console.log("[5] push berjaya");
      } catch (e: any) {
        if (e?.statusCode === 404 || e?.statusCode === 410) {
          await supabase.from("push_subscriptions").delete().eq("endpoint", s.endpoint);
        } else {
          console.error("push failed:", e?.statusCode, e?.body ?? String(e));
          failures.push(e?.statusCode ?? String(e));
        }
      }
    }

    console.log(`[6] siap sent=${sent}`);
    return json({
      ok: true,
      sent,
      targets: targets.length,
      caregivers: caregiverIds.length,
      failures,
    });
  } catch (e) {
    return json({ ok: false, error: String(e) }, 500);
  }
});