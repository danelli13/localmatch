-- Little Ditty's Search: self-service business partner registration.
-- New registrations remain pending and their provider record stays inactive until admin approval.

alter table public.businesses
  add column if not exists contact_name text,
  add column if not exists requested_plan_id text references public.billing_plans(id);

create index if not exists businesses_status_created_at_idx
  on public.businesses(status, created_at desc);

create index if not exists providers_service_zips_idx
  on public.providers(service_zips);

create or replace function public.match_lead_to_providers(p_lead_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  insert into public.provider_leads (lead_id, provider_id, status)
  select distinct l.id, p.id, 'new'
  from public.leads l
  join public.providers p on p.active = true
  left join public.zip_centroids lz
    on lz.zip = left(regexp_replace(coalesce(l.zip,''), '[^0-9]', '', 'g'), 5)
  left join public.zip_centroids pz
    on pz.zip = left(regexp_replace(coalesce(p.zip,''), '[^0-9]', '', 'g'), 5)
  where l.id = p_lead_id
    and (
      lower(regexp_replace(trim(coalesce(p.category,'')), '[^a-z0-9]+', '-', 'g')) =
      lower(regexp_replace(trim(coalesce(l.category,'')), '[^a-z0-9]+', '-', 'g'))
      or lower(coalesce(l.category,'')) like '%' || lower(trim(coalesce(p.category,''))) || '%'
      or lower(coalesce(p.category,'')) like '%' || lower(trim(coalesce(l.category,''))) || '%'
      or (
        length(trim(coalesce(p.services,''))) > 0
        and exists (
          select 1
          from regexp_split_to_table(lower(coalesce(p.services,'')), '[,;|/]+') s(term)
          where length(trim(s.term)) >= 3
            and (
              lower(coalesce(l.request,'')) like '%' || trim(s.term) || '%'
              or lower(coalesce(l.category,'')) like '%' || trim(s.term) || '%'
            )
        )
      )
    )
    and (
      exists (
        select 1
        from regexp_split_to_table(
          regexp_replace(coalesce(p.service_zips,''), '[^0-9,]', '', 'g'),
          ','
        ) z(zip)
        where length(trim(z.zip)) = 5
          and trim(z.zip) = left(regexp_replace(coalesce(l.zip,''), '[^0-9]', '', 'g'), 5)
      )
      or (
        lz.latitude is not null
        and lz.longitude is not null
        and pz.latitude is not null
        and pz.longitude is not null
        and 3958.7613 * 2 * asin(sqrt(
          power(sin(radians(pz.latitude-lz.latitude)/2),2) +
          cos(radians(lz.latitude))*cos(radians(pz.latitude))*
          power(sin(radians(pz.longitude-lz.longitude)/2),2)
        )) <= coalesce(p.service_radius_miles, 15)
      )
    )
  on conflict (lead_id, provider_id) do nothing;
end;
$$;

revoke execute on function public.match_lead_to_providers(uuid) from public, anon, authenticated;
