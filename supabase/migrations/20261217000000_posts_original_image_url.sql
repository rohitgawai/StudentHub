-- Add original_image_url to public.posts so fullscreen zoom can display
-- the complete uncropped image while image_url stores the cropped banner.
alter table public.posts
  add column if not exists original_image_url text;
