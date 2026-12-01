begin;
\ir _assertions.sql

select pg_temp.check_value(jsonb_array_length(pg_temp.get(null,'coaches/getDiscoveryCoaches'))=4,'cuatro fichas de catálogo');
select pg_temp.check_value(jsonb_array_length(pg_temp.get(null,'ads/getActiveAds'))=1,'anuncio activo');
select pg_temp.check_value(bool_and(
  c.experience_years>0 and cardinality(c.specialties) between 1 and 5 and length(btrim(c.bio)) between 1 and 300
  and cardinality(c.languages)>0 and (select count(*) from public.coach_media where coach_id=c.id)>=3
  and (select count(*) from public.plans where coach_id=c.id and status='active' and is_popular)=1
  and exists(select 1 from public.coach_certifications where coach_id=c.id)
),'fichas completas y planes demo') from public.coaches c;
select pg_temp.err(:'owner','coach-profile/reorderGallery',pg_temp.coach_args(:'coach')||'{"ordered_urls":["file:///tmp/x"]}','invalid_gallery');
select pg_temp.check_value(jsonb_array_length(pg_temp.get(:'owner','coach-profile/getCoachProfile',pg_temp.coach_args(:'coach'))->'gallery')=3,
  'galería anterior intacta');
rollback;
