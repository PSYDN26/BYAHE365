import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, AuthError } from "../_shared/auth.ts";

const ALLOWED_TYPES = ["image/jpeg", "image/png", "image/webp", "application/pdf"];
const MAX_SIZE = 5 * 1024 * 1024;

function extFromMime(mime: string): string {
  if (mime === "application/pdf") return "pdf";
  if (mime === "image/png") return "png";
  if (mime === "image/webp") return "webp";
  return "jpg";
}

Deno.serve(async (req: Request) => {
  const corsResponse = handleCors(req);
  if (corsResponse) return corsResponse;
  if (req.method !== "POST") return err("Method not allowed", 405);

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const payload = await requireAuth(req, supabase, jwtSecret);
    const userId = payload.sub;

    let formData: FormData;
    try {
      formData = await req.formData();
    } catch {
      return err("Expected multipart/form-data", 400);
    }

    const file = formData.get("file") as File | null;
    if (!file) return err("No file provided", 400);
    if (!ALLOWED_TYPES.includes(file.type)) return err("Invalid file type. Allowed: JPEG, PNG, WEBP, PDF", 400);
    if (file.size > MAX_SIZE) return err("File too large. Maximum size is 5 MB.", 400);

    const ext = extFromMime(file.type);
    const path = `${userId}/${Date.now()}.${ext}`;
    const fileData = new Uint8Array(await file.arrayBuffer());

    const { error: uploadError } = await supabase.storage
      .from("kyc-documents")
      .upload(path, fileData, { contentType: file.type, upsert: true });

    if (uploadError) return err(uploadError.message, 500);

    return ok({ success: true, path });
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
