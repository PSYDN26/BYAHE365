import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, checkPermission, logAudit, AuthError } from "../_shared/auth.ts";

Deno.serve(async (req: Request) => {
  const corsResponse = handleCors(req);
  if (corsResponse) return corsResponse;

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const payload = await requireAuth(req, supabase, jwtSecret);
    const callerId = payload.sub;

    if (req.method === "GET") {
      if (!await checkPermission(supabase, payload.roles, "view_kyc")) return err("Forbidden", 403);

      const url = new URL(req.url);
      const userId = url.searchParams.get("user_id");
      if (!userId) return err("user_id is required", 400);

      const [userRes, profileRes] = await Promise.all([
        supabase.from("users").select("id, byahe_id, email, phone").eq("id", userId).single(),
        supabase.from("profiles").select("display_name, kyc_status, kyc_data, kyc_submitted_at, kyc_reviewed_at, kyc_reviewer_note").eq("user_id", userId).maybeSingle(),
      ]);

      if (userRes.error || !userRes.data) return err("User not found", 404);

      const kycData = profileRes.data?.kyc_data as Record<string, string> | null;
      let idImageUrl: string | null = null;
      if (kycData?.id_image_path) {
        const { data: signed } = await supabase.storage.from("kyc-documents").createSignedUrl(kycData.id_image_path, 3600);
        idImageUrl = signed?.signedUrl || null;
      }

      return ok({
        user: { id: userRes.data.id, byahe_id: userRes.data.byahe_id, email: userRes.data.email, display_name: profileRes.data?.display_name || "", phone: userRes.data.phone || "" },
        kyc: { status: profileRes.data?.kyc_status || "none", submitted_at: profileRes.data?.kyc_submitted_at || null, reviewed_at: profileRes.data?.kyc_reviewed_at || null, reviewer_note: profileRes.data?.kyc_reviewer_note || null, data: kycData || null, id_image_url: idImageUrl },
      });
    }

    if (req.method === "POST") {
      if (!await checkPermission(supabase, payload.roles, "approve_kyc")) return err("Forbidden", 403);

      const body = await req.json().catch(() => ({}));
      const { user_id, action, reviewer_note } = body;
      if (!user_id || !action || !["approve", "reject"].includes(action)) return err("user_id and action ('approve'|'reject') are required", 400);

      const { data: profile } = await supabase.from("profiles").select("kyc_status").eq("user_id", user_id).maybeSingle();
      if (!profile) return err("User profile not found", 404);
      if (profile.kyc_status !== "pending") return err(`KYC is already ${profile.kyc_status}`, 409);

      const now = new Date().toISOString();
      const newStatus = action === "approve" ? "verified" : "rejected";

      const { error: updateError } = await supabase.from("profiles").update({
        kyc_status: newStatus, kyc_reviewed_at: now, kyc_reviewed_by: callerId,
        kyc_reviewer_note: reviewer_note || null, updated_at: now,
      }).eq("user_id", user_id);

      if (updateError) return err(updateError.message, 500);

      const [targetUserRes, targetProfileRes] = await Promise.all([
        supabase.from("users").select("byahe_id, phone").eq("id", user_id).maybeSingle(),
        supabase.from("profiles").select("display_name, kyc_data").eq("user_id", user_id).maybeSingle(),
      ]);

      // Auto-create rider profile when KYC is approved for a user with the rider role
      if (action === "approve" && targetUserRes.data?.byahe_id) {
        const { data: riderRole } = await supabase
          .from("user_roles").select("role_name")
          .eq("user_id", user_id).eq("role_name", "delivery_rider").maybeSingle();
        if (riderRole) {
          const kycData = (targetProfileRes.data?.kyc_data as Record<string, string> | null) ?? {};
          await supabase.from("riders").upsert({
            byahe_id: targetUserRes.data.byahe_id,
            display_name: targetProfileRes.data?.display_name || kycData.full_name || "",
            phone: targetUserRes.data.phone || "",
            city_psgc: kycData.city_psgc || "",
            status: "offline",
            updated_at: now,
          }, { onConflict: "byahe_id", ignoreDuplicates: false });
        }
      }

      await logAudit(supabase, {
        actor_id: callerId, actor_byahe_id: payload.byahe_id, actor_name: payload.name,
        action: `kyc.${action}`, target_user_id: user_id,
        target_byahe_id: targetUserRes.data?.byahe_id || null,
        target_name: targetProfileRes.data?.display_name || null,
        details: { reviewer_note: reviewer_note || null },
      });

      return ok({ success: true, kyc_status: newStatus });
    }

    return err("Method not allowed", 405);
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
