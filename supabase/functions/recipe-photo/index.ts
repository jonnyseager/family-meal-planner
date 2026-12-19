// POST /functions/v1/recipe-photo, header x-admin-key.
//   { action: "upload", recipe_id, source_url | image_b64 } -> { path: "pending/<id>-<n>.<ext>" }
//   { action: "approve", recipe_id, path }       -> { image_path }
// Deployed with verify_jwt off: the admin key (sha256 in admin_keys) is the guard.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handle } from "./handlers.ts";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const BUCKET = "recipe-photos";

async function sha(s: string) {
  const h = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(h)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve((req) =>
  handle(req, {
    checkKey: async (key) => {
      const { data } = await db.from("admin_keys").select("key_hash").eq("key_hash", await sha(key)).maybeSingle();
      return !!data;
    },
    getRecipe: async (id) => {
      const { data, error } = await db.from("recipes").select("id, household_id").eq("id", id).maybeSingle();
      if (error) throw error;
      return data;
    },
    list: async (prefix) => {
      const [dir, start] = [prefix.slice(0, prefix.lastIndexOf("/")), prefix.slice(prefix.lastIndexOf("/") + 1)];
      const { data, error } = await db.storage.from(BUCKET).list(dir, { search: start, limit: 1000 });
      if (error) throw error;
      return (data ?? []).map((o) => `${dir}/${o.name}`).filter((p) => p.startsWith(prefix));
    },
    put: async (path, bytes, contentType) => {
      const { error } = await db.storage.from(BUCKET).upload(path, bytes, { contentType, upsert: false, cacheControl: "31536000" });
      if (error) throw error;
    },
    setImagePath: async (id, path) => {
      const { error } = await db.from("recipes").update({ image_path: path }).eq("id", id).is("household_id", null);
      if (error) throw error;
    },
    fetch,
  })
);
