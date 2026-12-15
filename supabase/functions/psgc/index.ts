import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Client-Info, Apikey",
};

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function err(message: string, status = 400) {
  return json({ error: message }, status);
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 200, headers: corsHeaders });
  }

  const url = new URL(req.url);
  // path after /psgc, e.g. /regions, /provinces, etc.
  const route = url.pathname.replace(/^\/psgc/, "") || "/";

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
  );

  try {
    // GET /psgc/regions
    if (route === "/regions") {
      const { data, error } = await supabase
        .from("regions")
        .select("id, psgc_code, name")
        .order("name");
      if (error) throw error;
      return json(data);
    }

    // GET /psgc/provinces?region_id=
    if (route === "/provinces") {
      const regionId = url.searchParams.get("region_id");
      if (!regionId) return err("region_id is required");
      const { data, error } = await supabase
        .from("provinces")
        .select("id, psgc_code, name")
        .eq("region_id", regionId)
        .order("name");
      if (error) throw error;
      return json(data);
    }

    // GET /psgc/cities?province_id=
    if (route === "/cities") {
      const provinceId = url.searchParams.get("province_id");
      if (!provinceId) return err("province_id is required");
      const { data, error } = await supabase
        .from("cities")
        .select("id, psgc_code, name, is_city")
        .eq("province_id", provinceId)
        .order("name");
      if (error) throw error;
      return json(data);
    }

    // GET /psgc/barangays?city_id=
    if (route === "/barangays") {
      const cityId = url.searchParams.get("city_id");
      if (!cityId) return err("city_id is required");
      const { data, error } = await supabase
        .from("barangays")
        .select("id, psgc_code, name, postcode, latitude, longitude")
        .eq("city_id", cityId)
        .order("name");
      if (error) throw error;
      return json(data);
    }

    // GET /psgc/address-search?q=&type=barangay|city|province|region
    if (route === "/address-search") {
      const q = url.searchParams.get("q")?.trim();
      if (!q || q.length < 2) return err("q must be at least 2 characters");
      const type = url.searchParams.get("type");
      const results: unknown[] = [];

      if (!type || type === "barangay") {
        const { data } = await supabase
          .from("barangays")
          .select(`
            id, psgc_code, name, postcode, latitude, longitude,
            cities:city_id ( id, psgc_code, name, is_city,
              provinces:province_id ( id, psgc_code, name,
                regions:region_id ( id, psgc_code, name )
              )
            )
          `)
          .or(`name.ilike.%${q}%,psgc_code.ilike.%${q}%,postcode.ilike.%${q}%`)
          .order("name")
          .limit(20);
        if (data) {
          results.push(...data.map((b) => ({ type: "barangay", ...b })));
        }
      }

      if (!type || type === "city") {
        const { data } = await supabase
          .from("cities")
          .select(`
            id, psgc_code, name, is_city,
            provinces:province_id ( id, psgc_code, name,
              regions:region_id ( id, psgc_code, name )
            )
          `)
          .or(`name.ilike.%${q}%,psgc_code.ilike.%${q}%`)
          .order("name")
          .limit(20);
        if (data) {
          results.push(...data.map((c) => ({ type: "city", ...c })));
        }
      }

      if (!type || type === "province") {
        const { data } = await supabase
          .from("provinces")
          .select(`
            id, psgc_code, name,
            regions:region_id ( id, psgc_code, name )
          `)
          .or(`name.ilike.%${q}%,psgc_code.ilike.%${q}%`)
          .order("name")
          .limit(20);
        if (data) {
          results.push(...data.map((p) => ({ type: "province", ...p })));
        }
      }

      if (!type || type === "region") {
        const { data } = await supabase
          .from("regions")
          .select("id, psgc_code, name")
          .or(`name.ilike.%${q}%,psgc_code.ilike.%${q}%`)
          .order("name")
          .limit(10);
        if (data) {
          results.push(...data.map((r) => ({ type: "region", ...r })));
        }
      }

      return json(results);
    }

    // GET /psgc/address-detail?psgc_code=
    if (route === "/address-detail") {
      const psgcCode = url.searchParams.get("psgc_code");
      if (!psgcCode) return err("psgc_code is required");

      // Try barangay first (most specific)
      const { data: barangay } = await supabase
        .from("barangays")
        .select(`
          id, psgc_code, name, postcode, latitude, longitude,
          cities:city_id ( id, psgc_code, name, is_city,
            provinces:province_id ( id, psgc_code, name,
              regions:region_id ( id, psgc_code, name )
            )
          )
        `)
        .eq("psgc_code", psgcCode)
        .maybeSingle();

      if (barangay) {
        const city = (barangay.cities as Record<string, unknown>) ?? {};
        const province = (city.provinces as Record<string, unknown>) ?? {};
        const region = (province.regions as Record<string, unknown>) ?? {};
        return json({
          level: "barangay",
          psgc_code: barangay.psgc_code,
          barangay: { id: barangay.id, psgc_code: barangay.psgc_code, name: barangay.name, postcode: barangay.postcode, latitude: barangay.latitude, longitude: barangay.longitude },
          city: { id: city.id, psgc_code: city.psgc_code, name: city.name, is_city: city.is_city },
          province: { id: province.id, psgc_code: province.psgc_code, name: province.name },
          region: { id: region.id, psgc_code: region.psgc_code, name: region.name },
        });
      }

      // Try city
      const { data: city } = await supabase
        .from("cities")
        .select(`
          id, psgc_code, name, is_city,
          provinces:province_id ( id, psgc_code, name,
            regions:region_id ( id, psgc_code, name )
          )
        `)
        .eq("psgc_code", psgcCode)
        .maybeSingle();

      if (city) {
        const province = (city.provinces as Record<string, unknown>) ?? {};
        const region = (province.regions as Record<string, unknown>) ?? {};
        return json({
          level: "city",
          psgc_code: city.psgc_code,
          barangay: null,
          city: { id: city.id, psgc_code: city.psgc_code, name: city.name, is_city: city.is_city },
          province: { id: province.id, psgc_code: province.psgc_code, name: province.name },
          region: { id: region.id, psgc_code: region.psgc_code, name: region.name },
        });
      }

      // Try province
      const { data: province } = await supabase
        .from("provinces")
        .select(`
          id, psgc_code, name,
          regions:region_id ( id, psgc_code, name )
        `)
        .eq("psgc_code", psgcCode)
        .maybeSingle();

      if (province) {
        const region = (province.regions as Record<string, unknown>) ?? {};
        return json({
          level: "province",
          psgc_code: province.psgc_code,
          barangay: null,
          city: null,
          province: { id: province.id, psgc_code: province.psgc_code, name: province.name },
          region: { id: region.id, psgc_code: region.psgc_code, name: region.name },
        });
      }

      // Try region
      const { data: region } = await supabase
        .from("regions")
        .select("id, psgc_code, name")
        .eq("psgc_code", psgcCode)
        .maybeSingle();

      if (region) {
        return json({
          level: "region",
          psgc_code: region.psgc_code,
          barangay: null,
          city: null,
          province: null,
          region: { id: region.id, psgc_code: region.psgc_code, name: region.name },
        });
      }

      return err("PSGC code not found", 404);
    }

    return err("Not found", 404);
  } catch (e) {
    const message = e instanceof Error ? e.message : "Internal server error";
    return json({ error: message }, 500);
  }
});
