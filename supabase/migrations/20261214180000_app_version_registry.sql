-- =================================================================
-- Migration: App Version Registry, Storage Cross-Check & User Versions
-- =================================================================

-- 1. Extend app_updates with storage tracking and active flag
ALTER TABLE public.app_updates
    ADD COLUMN IF NOT EXISTS storage_path TEXT,
    ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;

-- Backfill storage_path for existing releases
UPDATE public.app_updates
SET storage_path = 'StudentHub-v' || version_name || '-' || version_code || '.apk'
WHERE storage_path IS NULL;

-- Index for fast lookup of active releases
CREATE INDEX IF NOT EXISTS idx_app_updates_active_version
    ON public.app_updates (is_active, version_code DESC);

-- Allow updating app_updates (to mark older releases is_active = false)
DROP POLICY IF EXISTS "Allow update modify" ON public.app_updates;
CREATE POLICY "Allow update modify" ON public.app_updates
    FOR UPDATE
    USING (true)
    WITH CHECK (true);

-- Allow deleting old APK files from app_releases bucket
DROP POLICY IF EXISTS "Allow delete from app_releases bucket" ON storage.objects;
CREATE POLICY "Allow delete from app_releases bucket" ON storage.objects
    FOR DELETE
    USING (bucket_id = 'app_releases');

-- 2. Cross-check view: joins app_updates with storage.objects
CREATE OR REPLACE VIEW public.app_release_storage_status AS
SELECT
    u.id,
    u.version_name,
    u.version_code,
    u.storage_path,
    u.is_active,
    u.file_size_bytes,
    u.created_at,
    (o.id IS NOT NULL) AS exists_in_storage,
    o.created_at AS storage_uploaded_at
FROM public.app_updates u
LEFT JOIN storage.objects o
    ON o.bucket_id = 'app_releases'
   AND o.name = COALESCE(u.storage_path, 'StudentHub-v' || u.version_name || '-' || u.version_code || '.apk')
ORDER BY u.version_code DESC;

-- Restrict view to dashboard / service_role only (not exposed via public API)
REVOKE ALL ON public.app_release_storage_status FROM anon, authenticated;

-- 3. Track which app version each user currently has installed
CREATE TABLE IF NOT EXISTS public.user_app_versions (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    version_code INTEGER NOT NULL,
    version_name TEXT NOT NULL,
    platform TEXT NOT NULL DEFAULT 'android',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_user_app_versions_code
    ON public.user_app_versions (version_code DESC);

ALTER TABLE public.user_app_versions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can upsert own app version" ON public.user_app_versions;
CREATE POLICY "Users can upsert own app version" ON public.user_app_versions
    FOR ALL
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);
