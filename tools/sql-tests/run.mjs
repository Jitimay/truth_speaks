// Applies the Supabase migrations, seed and SQL tests to an in-memory
// PostgreSQL (PGlite) with a minimal stand-in for Supabase Auth.
// Usage: npm ci && npm test   (from tools/sql-tests)
import { readdir, readFile } from "node:fs/promises";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { PGlite } from "@electric-sql/pglite";

const root = fileURLToPath(new URL("../../supabase/", import.meta.url));

// Mirrors the parts of a Supabase database the migrations rely on: the auth
// schema, auth.uid() from JWT claims, the API roles and Supabase's default
// grants, which the migrations must revoke explicitly.
const supabaseShim = `
create schema auth;
create table auth.users (id uuid primary key, email text, last_sign_in_at timestamptz);
create function auth.uid() returns uuid language sql stable as
  $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;
grant usage on schema public, auth to anon, authenticated, service_role;
grant execute on function auth.uid() to anon, authenticated;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
`;

async function sqlFiles(directory) {
  const names = (await readdir(join(root, directory))).filter((name) => name.endsWith(".sql")).sort();
  return Promise.all(names.map(async (name) => ({
    name: `${directory}/${name}`,
    sql: await readFile(join(root, directory, name), "utf8"),
  })));
}

const db = await PGlite.create();
await db.exec(supabaseShim);
const steps = [
  ...(await sqlFiles("migrations")),
  { name: "seed.sql", sql: await readFile(join(root, "seed.sql"), "utf8") },
  ...(await sqlFiles("tests")),
];
let failed = false;
for (const step of steps) {
  try {
    await db.exec(step.sql);
    console.log(`ok   ${step.name}`);
  } catch (error) {
    failed = true;
    console.error(`FAIL ${step.name}: ${error.message}`);
    await db.exec("rollback").catch(() => undefined);
    if (step.name.startsWith("migrations/")) break;
  }
}
await db.close();
process.exit(failed ? 1 : 0);
