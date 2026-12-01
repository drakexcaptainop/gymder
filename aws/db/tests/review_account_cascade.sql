begin;
\ir _assertions.sql

select pg_temp.get(:'student','swipes/recordSwipe',pg_temp.pair_args(:'student',:'coach')||'{"type":"favorite","session_id":"s"}')
  #>>'{contact_request,id}' as request_id \gset
select pg_temp.get(:'owner','contact-requests/resolveRequest',pg_temp.coach_args(:'coach')||
  jsonb_build_object('status','accepted','request_id',:'request_id'))->>'conversation_id' as chat \gset
select pg_temp.get(:'student','chat/sendMessage',jsonb_build_object('sender_id',:'student'::uuid,'conversation_id',:'chat','text','Hola'));
select pg_temp.get(:'student','reviews/createReview',pg_temp.pair_args(:'student',:'coach')||'{"rating":4}');
select pg_temp.get(:'student','analytics/track',jsonb_build_object('name','swipe','user_id',:'student'::uuid));
select pg_temp.get(:'student','ads/trackEvent',jsonb_build_object(
  'ad_id',pg_temp.get(null,'ads/getActiveAds')->0->>'id','type','click','profile_id',:'student'::uuid));
select pg_temp.get(:'student','push/registerToken',jsonb_build_object('user_id',:'student'::uuid,'token','token','platform','android'));
select pg_temp.get(:'student','consent/updateConsent',jsonb_build_object('user_id',:'student'::uuid));
select pg_temp.get(:'student','account/deleteAccount');
select pg_temp.get(:'student','account/deleteAccount');
select pg_temp.check_value(not exists(select 1 from public.profiles where id=:'student'),'borra perfil');
select pg_temp.check_value(not exists(select 1 from public.messages where sender_id=:'student'),'borra mensajes');
select pg_temp.check_value(not exists(select 1 from public.conversations where student_id=:'student'),'borra conversaciones');
select pg_temp.check_value(not exists(select 1 from public.contact_requests where student_id=:'student'),'borra solicitudes');
select pg_temp.check_value(not exists(select 1 from public.reviews where student_id=:'student'),'borra reseñas');
select pg_temp.check_value(not exists(select 1 from public.notifications where recipient_id=:'student' or contact_request_id=:'request_id'),'borra avisos asociados');
select pg_temp.check_value(not exists(select 1 from public.favorites where profile_id=:'student'),'borra favoritos');
select pg_temp.check_value(not exists(select 1 from public.swipes where student_id=:'student'),'borra swipes');
select pg_temp.check_value(not exists(select 1 from public.user_consents where user_id=:'student'),'borra consentimientos');
select pg_temp.check_value(not exists(select 1 from public.device_push_tokens where user_id=:'student'),'borra tokens de dispositivo');
select pg_temp.check_value((select count(*) from public.analytics_events where user_id is null and name='swipe')=1,'anonimiza analítica');
select pg_temp.check_value((select count(*) from public.ad_events where profile_id is null and event_type='click')=1,'anonimiza clics');
select pg_temp.err(:'student','account/getProfile','{}','authentication_required');
select pg_temp.check_value(private.deleted_media_owner('avatars',:'student'),'retira subidas tardías de la cuenta');
select pg_temp.get(:'owner','media/presignAuth',jsonb_build_object('owner',:'coach'::uuid));
select pg_temp.get(:'owner','coach-profile/deleteCoachProfile',pg_temp.coach_args(:'coach'));
select pg_temp.check_value(pg_temp.get(:'owner','account/deleteAccount') @> jsonb_build_array(:'coach'::uuid),'recuerda galería de ficha eliminada');
select pg_temp.check_value(private.deleted_media_owner('gallery',:'coach'),'retira subidas tardías de galería');
rollback;
