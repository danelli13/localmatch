-- Little Ditty's Marketplace: enable authenticated seller posting and image uploads.
-- Preserves the existing moderated marketplace_listings table.
grant select on public.marketplace_listings to anon, authenticated;
grant insert, update, delete on public.marketplace_listings to authenticated;

drop policy if exists "Authenticated sellers can submit their own pending listings" on public.marketplace_listings;
create policy "Authenticated sellers can submit their own pending listings"
on public.marketplace_listings for insert to authenticated
with check (seller_user_id = (select auth.uid()) and status = 'pending' and available = true);

drop policy if exists "Owners can delete their own marketplace listings" on public.marketplace_listings;
create policy "Owners can delete their own marketplace listings"
on public.marketplace_listings for delete to authenticated
using (seller_user_id = (select auth.uid()));

drop policy if exists "Public can submit pending marketplace listings" on public.marketplace_listings;
create policy "Public can submit pending marketplace listings"
on public.marketplace_listings for insert to anon
with check (status = 'pending' and available = true and seller_user_id is null);

drop policy if exists "Public can view published marketplace listings" on public.marketplace_listings;
create policy "Public can view published marketplace listings"
on public.marketplace_listings for select to anon
using (status = 'published' and available = true);

drop policy if exists "Owners can view their marketplace submissions" on public.marketplace_listings;
create policy "Owners can view their marketplace submissions"
on public.marketplace_listings for select to authenticated
using (seller_user_id = (select auth.uid()) or (status = 'published' and available = true));

create index if not exists marketplace_listings_seller_user_id_idx
on public.marketplace_listings (seller_user_id);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('marketplace-images','marketplace-images',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update
set public=true,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];

drop policy if exists "Marketplace images are publicly viewable" on storage.objects;
create policy "Marketplace images are publicly viewable"
on storage.objects for select to anon, authenticated
using (bucket_id='marketplace-images');

drop policy if exists "Sellers upload images to their own folder" on storage.objects;
create policy "Sellers upload images to their own folder"
on storage.objects for insert to authenticated
with check (bucket_id='marketplace-images' and (storage.foldername(name))[1]=(select auth.uid())::text);

drop policy if exists "Sellers update images in their own folder" on storage.objects;
create policy "Sellers update images in their own folder"
on storage.objects for update to authenticated
using (bucket_id='marketplace-images' and (storage.foldername(name))[1]=(select auth.uid())::text)
with check (bucket_id='marketplace-images' and (storage.foldername(name))[1]=(select auth.uid())::text);

drop policy if exists "Sellers delete images in their own folder" on storage.objects;
create policy "Sellers delete images in their own folder"
on storage.objects for delete to authenticated
using (bucket_id='marketplace-images' and (storage.foldername(name))[1]=(select auth.uid())::text);
