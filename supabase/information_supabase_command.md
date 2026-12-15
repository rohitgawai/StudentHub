# Supabase CLI Command Reference (StudentHub)

This guide documents all Supabase CLI commands used to manage database migrations, secrets, and Edge Functions for **StudentHub** (`project-ref: pdcfjkqermynsmezsyyt`), including **what each command does** and **when to use it**.

---

## 1. Login & Project Linking

### `supabase login`
- **What it does:** Authenticates the Supabase CLI with your Supabase account (opens a browser or accepts an access token).
- **When to use:** Once on a new machine, or if CLI commands fail with an authentication/token error.

### `supabase projects list`
- **What it does:** Lists all Supabase projects on your account and shows which one is currently `linked: true`.
- **When to use:** To verify you are logged in and check the project ref (`pdcfjkqermynsmezsyyt` for StudentHub).

### `supabase link --project-ref pdcfjkqermynsmezsyyt`
- **What it does:** Links your local `supabase/` folder to the remote StudentHub project so `db push`, `migration`, and `functions` commands target the right database.
- **When to use:** Once after cloning the repo on a new machine, or if `projects list` shows `"linked": false`.

---

## 2. Database Migrations (SQL)

Supabase tracks which `.sql` files in `supabase/migrations/` have been applied in a remote table called `supabase_migrations.schema_migrations`.

### `supabase migration list`
- **What it does:** Compares local migration files (`supabase/migrations/`) against the remote `schema_migrations` table and prints two columns: `Local` and `Remote`.
- **When to use:** Before pushing migrations, to see which `.sql` files are pending or out of sync with the remote database.

### `supabase db push --dry-run`
- **What it does:** Connects to the remote database and previews which unapplied local `.sql` files **would** be executed—without making any changes.
- **When to use:** Always recommended before running `supabase db push` so you can verify what will run.

### `supabase db push`
- **What it does:** Executes all unapplied local `.sql` files in `supabase/migrations/` (in timestamp order) directly on your remote Supabase Postgres database and records them in `schema_migrations`.
- **When to use:** Whenever you create a new `.sql` migration file locally and want to apply it **directly from your terminal without pasting SQL into the Supabase Dashboard SQL Editor**.

### `supabase db push --include-all`
- **What it does:** Same as `supabase db push`, but also allows applying older-timestamped local `.sql` files that sit *before* a migration already recorded on the remote database.
- **When to use:** When `supabase db push` reports `LegacyDbPushMissingRemoteError` because an older migration file was added or hadn't been pushed before a newer one.

### `supabase migration repair --status applied <TIMESTAMP>`
- **What it does:** Marks a specific migration timestamp (e.g., `20261215000000`) as `applied` in the remote `schema_migrations` table **without** re-running its SQL.
- **When to use:** When you **already ran the SQL manually in the Supabase Dashboard SQL Editor** and want `supabase migration list` / `supabase db push` to know it is already applied.
- **Example:**
  ```powershell
  supabase migration repair --status applied 20261215000000
  ```

---

## 3. Edge Functions & Secrets

> [!NOTE]
> `supabase db push` only applies SQL database migrations. Edge Functions (`supabase/functions/*`) are deployed separately using `supabase functions deploy`.

### `supabase functions deploy <function-name> --no-verify-jwt`
- **What it does:** Bundles and uploads the specified Deno Edge Function from `supabase/functions/<function-name>/index.ts` to Supabase Cloud. `--no-verify-jwt` disables the default Supabase JWT gate when the function handles its own auth (like `X-Push-Secret` or custom checks).
- **When to use:** Whenever you create or edit an Edge Function (for example, `send-push`).
- **Example:**
  ```powershell
  supabase functions deploy send-push --no-verify-jwt
  ```

### `supabase functions logs <function-name>`
- **What it does:** Streams or prints recent runtime logs and errors for a deployed Edge Function.
- **When to use:** When debugging or verifying that a deployed Edge Function (such as `send-push`) is executing properly.

### `supabase secrets set KEY=VALUE`
- **What it does:** Uploads environment secrets (such as `FCM_SERVICE_ACCOUNT_JSON` or `PUSH_SECRET`) to your Supabase project for Edge Functions to read via `Deno.env.get(...)`.
- **When to use:** During initial setup or when rotating API keys/service account credentials (see `tool/deploy_push.ps1`).
