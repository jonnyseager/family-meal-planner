-- Public bucket for built-in recipe photos. Written only by the recipe-photo
-- edge function (service role). Paths are versioned (pending/<id>-<n>.<ext>)
-- and never overwritten, so a long cache lifetime is safe.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('recipe-photos', 'recipe-photos', true, 8388608, array['image/png', 'image/jpeg', 'image/webp'])
on conflict (id) do nothing;

create policy "recipe photos are public"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'recipe-photos');
