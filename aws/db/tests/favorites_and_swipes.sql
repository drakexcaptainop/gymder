begin;
\ir _assertions.sql

select pg_temp.err(:'student','swipes/recordSwipe',pg_temp.pair_args(:'student',:'coach')||'{"type":"invalid","session_id":"s"}','invalid_swipe');
select pg_temp.err(:'student','swipes/getSwipeLimits',jsonb_build_object('student_id',:'student'::uuid,'session_id',' '),'invalid_session');
select pg_temp.check_value(pg_temp.get(:'student','swipes/undoLastSwipe',jsonb_build_object('student_id',:'student'::uuid,'session_id','empty'))='null','vacío no consume deshacer');
select pg_temp.get(:'student','swipes/recordSwipe',pg_temp.pair_args(:'student',:'coach')||'{"type":"favorite","session_id":"s"}') as sweep \gset
select pg_temp.check_value(:'sweep'::jsonb#>>'{contact_request,status}'='pending','favorito crea contacto normal');
select pg_temp.check_value(:'sweep'::jsonb->'limits'='{"undos_used_in_session":0,"has_undoable_swipe":true}','solo límites de deshacer');
select pg_temp.get(:'student','favorites/addFavorite',pg_temp.pair_args(:'student',:'coach'));
select pg_temp.check_value((select count(*) from public.contact_requests where student_id=:'student' and coach_id=:'coach')=1,'no duplica solicitud');
select pg_temp.check_value(pg_temp.get(:'owner','coach-analytics/getDashboardMetrics',pg_temp.coach_args(:'coach')||'{"range":7}')
  ->'favorites_received'->>'current'='1','un favorito en el panel');
select pg_temp.get(:'student','swipes/undoLastSwipe',jsonb_build_object('student_id',:'student'::uuid,'session_id','s'));
select pg_temp.check_value((select status='cancelled' from public.contact_requests where student_id=:'student' and coach_id=:'coach'),'deshacer cancela su pendiente');
select pg_temp.check_value(not exists(select 1 from public.favorites where profile_id=:'student' and coach_id=:'coach'),'deshacer retira su favorito');
select pg_temp.err(:'student','swipes/undoLastSwipe',jsonb_build_object('student_id',:'student'::uuid,'session_id','s'),'undo_limit');

select pg_temp.get(:'alternate','contact-requests/createRequest',pg_temp.pair_args(:'alternate',:'coach'))->>'id' as existing_request \gset
select pg_temp.get(:'owner','contact-requests/resolveRequest',pg_temp.coach_args(:'coach')||
  jsonb_build_object('status','accepted','request_id',:'existing_request'));
select pg_temp.check_value(pg_temp.get(:'alternate','swipes/recordSwipe',pg_temp.pair_args(:'alternate',:'coach')||
  '{"type":"favorite","session_id":"accepted"}')->>'is_match'='true','solicitud existente ya aceptada');
select pg_temp.get(:'alternate','swipes/undoLastSwipe',jsonb_build_object('student_id',:'alternate'::uuid,'session_id','accepted'));
select pg_temp.check_value((select status='accepted' from public.contact_requests where id=:'existing_request'),'deshacer conserva la aceptación');

select pg_temp.get(:'student','swipes/recordSwipe',pg_temp.pair_args(:'student',:'coach2')||'{"type":"pass","session_id":"passed"}');
select pg_temp.check_value(jsonb_array_length(pg_temp.get(:'student','swipes/getPassedCoaches',jsonb_build_object('student_id',:'student'::uuid)))=1,'listado de descartados');
select pg_temp.get(:'student','swipes/resetPassedCoaches',jsonb_build_object('student_id',:'student'::uuid,'session_id','passed'));
select pg_temp.check_value(pg_temp.get(:'student','swipes/getPassedCoaches',jsonb_build_object('student_id',:'student'::uuid))='[]','restablece descartados');
rollback;
