import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, AuthError } from "../_shared/auth.ts";

const RECENT_LIMIT = 5;

Deno.serve(async (req: Request) => {
  const corsResponse = handleCors(req);
  if (corsResponse) return corsResponse;

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const payload = await requireAuth(req, supabase, jwtSecret);
    const userId = payload.sub;

    // ── GET — return home + saved + recent ────────────────────────────────────
    if (req.method === "GET") {
      const [profileRes, savedRes, recentRes] = await Promise.all([
        supabase
          .from("profiles")
          .select("kyc_status, kyc_data")
          .eq("user_id", userId)
          .maybeSingle(),
        supabase
          .from("user_addresses")
          .select("*")
          .eq("user_id", userId)
          .order("is_default", { ascending: false })
          .order("created_at", { ascending: false }),
        supabase
          .from("orders")
          .select("id, delivery_address, created_at")
          .eq("customer_byahe_id", payload.byahe_id)
          .in("status", ["delivered", "on_the_way", "ready", "accepted", "preparing", "pending"])
          .order("created_at", { ascending: false })
          .limit(20),
      ]);

      // Build home address from KYC data
      let home = null;
      const kycData = profileRes.data?.kyc_data;
      if (kycData && kycData.address) {
        const hasPsgc = !!(kycData.barangay_psgc && kycData.city_psgc);
        home = {
          label: "Home",
          street: kycData.address as string,
          region_psgc: (kycData.region_psgc as string) ?? null,
          province_psgc: (kycData.province_psgc as string) ?? null,
          city_psgc: (kycData.city_psgc as string) ?? null,
          barangay_psgc: (kycData.barangay_psgc as string) ?? null,
          latitude: null,
          longitude: null,
          notes: null,
          can_autofill: hasPsgc,
        };
      }

      // Deduplicate recent addresses by barangay_psgc + street
      const seen = new Set<string>();
      const recent: Record<string, unknown>[] = [];
      for (const order of recentRes.data ?? []) {
        const addr = order.delivery_address as Record<string, unknown>;
        if (!addr?.barangay_psgc) continue;
        const key = `${addr.barangay_psgc}|${String(addr.street ?? "").toLowerCase()}`;
        if (seen.has(key)) continue;
        seen.add(key);
        recent.push({
          order_id: order.id,
          used_at: order.created_at,
          ...addr,
        });
        if (recent.length >= RECENT_LIMIT) break;
      }

      return ok({
        home,
        saved: savedRes.data ?? [],
        recent,
      });
    }

    // ── POST — create a saved address ─────────────────────────────────────────
    if (req.method === "POST") {
      const body = await req.json().catch(() => ({}));
      const { label, street, region_psgc, province_psgc, city_psgc, barangay_psgc, latitude, longitude, notes, is_default } = body;

      if (!label || !street || !region_psgc || !province_psgc || !city_psgc || !barangay_psgc) {
        return err("label, street, region_psgc, province_psgc, city_psgc, barangay_psgc are required", 400);
      }

      // If setting as default, unset all others first
      if (is_default) {
        await supabase
          .from("user_addresses")
          .update({ is_default: false })
          .eq("user_id", userId)
          .eq("is_default", true);
      }

      const { data: address, error: insertErr } = await supabase
        .from("user_addresses")
        .insert({
          user_id: userId,
          label: label.trim(),
          street: street.trim(),
          region_psgc,
          province_psgc,
          city_psgc,
          barangay_psgc,
          latitude: latitude ?? null,
          longitude: longitude ?? null,
          notes: notes?.trim() ?? null,
          is_default: is_default ?? false,
        })
        .select()
        .single();

      if (insertErr) return err(insertErr.message, 500);
      return ok({ address });
    }

    // ── PUT — update a saved address ──────────────────────────────────────────
    if (req.method === "PUT") {
      const body = await req.json().catch(() => ({}));
      const { id, label, street, region_psgc, province_psgc, city_psgc, barangay_psgc, latitude, longitude, notes, is_default } = body;

      if (!id) return err("id is required", 400);

      // Verify ownership
      const { data: existing } = await supabase
        .from("user_addresses")
        .select("id")
        .eq("id", id)
        .eq("user_id", userId)
        .maybeSingle();

      if (!existing) return err("Address not found", 404);

      // If setting as default, unset all others first
      if (is_default) {
        await supabase
          .from("user_addresses")
          .update({ is_default: false })
          .eq("user_id", userId)
          .eq("is_default", true)
          .neq("id", id);
      }

      const updates: Record<string, unknown> = { updated_at: new Date().toISOString() };
      if (label !== undefined) updates.label = label.trim();
      if (street !== undefined) updates.street = street.trim();
      if (region_psgc !== undefined) updates.region_psgc = region_psgc;
      if (province_psgc !== undefined) updates.province_psgc = province_psgc;
      if (city_psgc !== undefined) updates.city_psgc = city_psgc;
      if (barangay_psgc !== undefined) updates.barangay_psgc = barangay_psgc;
      if (latitude !== undefined) updates.latitude = latitude;
      if (longitude !== undefined) updates.longitude = longitude;
      if (notes !== undefined) updates.notes = notes?.trim() ?? null;
      if (is_default !== undefined) updates.is_default = is_default;

      const { data: address, error: updateErr } = await supabase
        .from("user_addresses")
        .update(updates)
        .eq("id", id)
        .select()
        .single();

      if (updateErr) return err(updateErr.message, 500);
      return ok({ address });
    }

    // ── DELETE — remove a saved address ───────────────────────────────────────
    if (req.method === "DELETE") {
      const body = await req.json().catch(() => ({}));
      const { id } = body;
      if (!id) return err("id is required", 400);

      const { error: deleteErr } = await supabase
        .from("user_addresses")
        .delete()
        .eq("id", id)
        .eq("user_id", userId);

      if (deleteErr) return err(deleteErr.message, 500);
      return ok({ success: true });
    }

    return err("Method not allowed", 405);
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
