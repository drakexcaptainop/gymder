begin;
\ir _assertions.sql
select pg_temp.get(null,'ads/getActiveAds')->0->>'id' as ad_id \gset
select pg_temp.get(null,'ads/trackEvent',jsonb_build_object('ad_id',:'ad_id','type','impression'));
select pg_temp.get(:'student','ads/trackEvent',jsonb_build_object('ad_id',:'ad_id','type','click','profile_id',null));
select pg_temp.get(:'student','ads/trackEvent',jsonb_build_object('ad_id',:'ad_id','type','skipped','profile_id',:'student'::uuid));
select pg_temp.err(:'student','ads/trackEvent',jsonb_build_object('ad_id',:'ad_id','type','click','profile_id',:'alternate'::uuid),'actor_mismatch');
select pg_temp.err(null,'ads/trackEvent',jsonb_build_object('ad_id',:'ad_id','type','click','profile_id',:'student'::uuid),'actor_mismatch');
select pg_temp.check_value((select count(*) from public.ad_events where ad_id=:'ad_id' and profile_id is null)=2,'anuncios anónimos con y sin sesión');
select pg_temp.get(null,'analytics/track','{"name":"sign_up"}');
select pg_temp.get(:'student','analytics/track','{"name":"onboarding_completed","user_id":null}');
select pg_temp.get(:'student','analytics/track',jsonb_build_object('name','swipe','user_id',:'student'::uuid,'properties','{"keepMyKey":1}'::jsonb));
select pg_temp.err(null,'analytics/getTrackedEvents','{}','authentication_required');
select pg_temp.err(:'student','analytics/track',jsonb_build_object('name','swipe','user_id',:'alternate'::uuid),'actor_mismatch');
select pg_temp.err(null,'analytics/track',jsonb_build_object('name','swipe','user_id',:'alternate'::uuid),'actor_mismatch');
select pg_temp.check_value(jsonb_array_length(pg_temp.get(:'student','analytics/getTrackedEvents'))=1,'solo eventos propios');
select pg_temp.check_value(pg_temp.get(:'student','analytics/getTrackedEvents')->0->'properties'->>'keepMyKey'='1','propiedades mantienen sus claves');
select pg_temp.get(null,'coach-analytics/recordProfileView',pg_temp.coach_args(:'coach'));
select pg_temp.err(null,'coach-analytics/recordProfileView',pg_temp.coach_args(:'coach')||
  jsonb_build_object('viewer_id',:'student'::uuid),'actor_mismatch');
select pg_temp.check_value(pg_temp.get(:'owner','coach-analytics/getDashboardMetrics',pg_temp.coach_args(:'coach')||'{"range":7}')
  ->'profile_views'->>'current'='1','vista anónima cuenta');
rollback;
