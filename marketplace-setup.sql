-- Little Ditty's Marketplace setup
-- Run once in Supabase SQL Editor for project gbhyyvokowulxyqcbqvp.
create table if not exists public.marketplace_listings (
 id uuid primary key default gen_random_uuid(),
 seller_id uuid not null references auth.users(id) on delete cascade,
 title text not null check (char_length(title) between 5 and 100),
 description text not null check (char_length(description) between 10 and 2000),
 category text not null,
 price numeric(10,2) not null check (price >= 0),
 zip text not null check (zip ~ '^[0-9]{5}$'),
 contact_email text not null,
 image_path text,
 status text not null default 'active' check (status in ('active','sold','removed')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists marketplace_listings_active_created_idx on public.marketplace_listings (created_at desc) where status = 'active';
create index if not exists marketplace_listings_category_idx on public.marketplace_listings (category);
create index if not exists marketplace_listings_zip_idx on public.marketplace_listings (zip);
alter table public.marketplace_listings enable row level security;
grant select on public.marketplace_listings to anon, authenticated;
grant insert, update, delete on public.marketplace_listings to authenticated;
drop policy if exists "Anyone can browse active marketplace listings" on public.marketplace_listings;
create policy "Anyone can browse active marketplace listings" on public.marketplace_listings for select to anon, authenticated using (status = 'active' or (select auth.uid()) = seller_id);
drop policy if exists "Sellers can create their own listings" on public.marketplace_listings;
create policy "Sellers can create their own listings" on public.marketplace_listings for insert to authenticated with check ((select auth.uid()) = seller_id);
drop policy if exists "Sellers can update their own listings" on public.marketplace_listings;
create policy "Sellers can update their own listings" on public.marketplace_listings for update to authenticated using ((select auth.uid()) = seller_id) with check ((select auth.uid()) = seller_id);
drop policy if exists "Sellers can delete their own listings" on public.marketplace_listings;
create policy "Sellers can delete their own listings" on public.marketplace_listings for delete to authenticated using ((select auth.uid()) = seller_id);
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('marketplace-images','marketplace-images',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=true,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];
drop policy if exists "Marketplace images are publicly viewable" on storage.objects;
create policy "Marketplace images are publicly viewable" on storage.objects for select to anon, authenticated using (bucket_id='marketplace-images');
drop policy if exists "Sellers upload images to their own folder" on storage.objects;
create policy "Sellers upload images to their own folder" on storage.objects for insert to authenticated with check (bucket_id='marketplace-images' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Sellers update images in their own folder" on storage.objects;
create policy "Sellers update images in their own folder" on storage.objects for update to authenticated using (bucket_id='marketplace-images' and (storage.foldername(name))[1]=(select auth.uid())::text) with check (bucket_id='marketplace-images' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Sellers delete images in their own folder" on storage.objects;
create policy "Sellers delete images in their own folder" on storage.objects for delete to authenticated using (bucket_id='marketplace-images' and (storage.foldername(name))[1]=(select auth.uid())::text);
