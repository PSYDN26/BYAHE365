// One small Postgres pool per function instance, using the built-in
// SUPABASE_DB_URL secret. We talk to the "core" schema directly, so it does
// not need to be exposed through the public Data API.
import postgres from "npm:postgres@3.4.5";

let sql: ReturnType<typeof postgres> | undefined;

export function db(): ReturnType<typeof postgres> {
  if (!sql) {
    const url = Deno.env.get("SUPABASE_DB_URL");
    if (!url) throw new Error("Missing secret: SUPABASE_DB_URL");
    sql = postgres(url, { max: 2, prepare: false, idle_timeout: 20 });
  }
  return sql;
}
