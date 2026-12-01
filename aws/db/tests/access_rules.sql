begin;
\ir _assertions.sql

select pg_temp.check_value(jsonb_array_length(pg_temp.get(null,'coaches/getDiscoveryCoaches'))=4,'catálogo público');
select pg_temp.check_value(jsonb_array_length(pg_temp.get(null,'coaches/getCoachesBySpecialty','{"specialty":"PILATES"}'))=1,'filtro insensible a mayúsculas');
select pg_temp.err(null,'plans/getAllCoachPlans',pg_temp.coach_args(:'coach'),'authentication_required');
select pg_temp.err(:'student','coach-profile/ensureCoachProfile',jsonb_build_object('profile_id',:'owner'::uuid,'display_name','X'),'actor_mismatch');
select pg_temp.err(:'student','plans/deleteAllCoachPlans',pg_temp.coach_args(:'coach'),'coach_not_owned');
select pg_temp.err(:'student','favorites/addFavorite',pg_temp.pair_args(:'alternate',:'coach'),'actor_mismatch');
select pg_temp.err(:'student','quick-replies/createTemplate',pg_temp.coach_args(:'coach')||'{"title":"X","body":"Y"}','coach_not_owned');
select pg_temp.get(:'owner','quick-replies/createTemplate',pg_temp.coach_args(:'coach')||'{"title":" X ","body":" Y "}')->>'title' as title \gset
select pg_temp.check_value(:'title'='X','plantilla propia recortada');
select pg_temp.get(:'student','student-profile/updateStudentProfile',jsonb_build_object('profile',jsonb_build_object(
  'user_id',:'student'::uuid,'goals',jsonb_build_array('fuerza'),'level','beginner','modality','hybrid','radius_km',10,
  'budget_min',0,'budget_max',100,'currency_code','BOB','ad_free',true,'onboarding_completed',true)));
select pg_temp.check_value(not (select ad_free from public.student_profiles where user_id=:'student'),'ad_free administrado por servidor');
select pg_temp.check_value(pg_temp.get(:'owner','student-profile/getStudentProfile',jsonb_build_object('user_id',:'student'::uuid))='null','preferencias sin relación privadas');

select pg_temp.get(:'student','contact-requests/createRequest',pg_temp.pair_args(:'student',:'coach'))->>'id' as request \gset
select pg_temp.err(:'student','contact-requests/createRequest',pg_temp.pair_args(:'student',:'coach'),'uq_contact_requests_pending_pair');
select pg_temp.check_value(pg_temp.get(:'owner','student-profile/getStudentProfile',jsonb_build_object('user_id',:'student'::uuid))->>'level'='beginner','coach con solicitud puede leer preferencias');
select pg_temp.get(:'owner','contact-requests/resolveRequest',
  pg_temp.coach_args(:'coach')||jsonb_build_object('request_id',:'request','status','accepted'))->>'conversation_id' as chat \gset
select pg_temp.check_value(jsonb_array_length(pg_temp.get(:'owner','notifications/getNotifications',jsonb_build_object('recipient_id',:'owner'::uuid)))=1,'aviso de solicitud');
select pg_temp.err(:'alternate','chat/getMessages',jsonb_build_object('conversation_id',:'chat'),'conversation_not_found');
select pg_temp.err(:'alternate','chat/sendMessage',jsonb_build_object('conversation_id',:'chat','sender_id',:'owner'::uuid,'text','X'),'actor_mismatch');

select pg_temp.get(:'owner','moderation/blockUser',jsonb_build_object('blocker_id',:'owner'::uuid,'blocked_user_id',:'student'::uuid));
select pg_temp.check_value(pg_temp.get(:'student','coaches/getCoachById',jsonb_build_object('id',:'coach'::uuid))='null','bloqueo entrante oculta ficha');
select pg_temp.check_value(pg_temp.get(:'student','moderation/isBlockedBetween',jsonb_build_object('user_a',:'student'::uuid,'user_b',:'coach'::uuid))='true','normaliza coach oculto a perfil');
select pg_temp.check_value(pg_temp.get(:'owner','notifications/getUnreadCount',jsonb_build_object('recipient_id',:'owner'::uuid))='0','bloqueo oculta avisos');
select pg_temp.err(:'student','chat/watchMessages',jsonb_build_object('conversation_id',:'chat'),'blocked_pair');
select pg_temp.err(:'student','swipes/recordSwipe',pg_temp.pair_args(:'student',:'coach')||'{"type":"favorite","session_id":"s"}','blocked_pair');
select pg_temp.get(:'owner','moderation/unblockUser',jsonb_build_object('blocker_id',:'owner'::uuid,'blocked_user_id',:'student'::uuid));
select pg_temp.get(:'student','moderation/blockUser',jsonb_build_object('blocker_id',:'student'::uuid,'blocked_user_id',:'coach'::uuid));
select pg_temp.check_value(pg_temp.get(:'owner','chat/getConversation',jsonb_build_object('conversation_id',:'chat'))='null','bloqueo saliente oculta conversación');
select pg_temp.get(:'student','moderation/unblockUser',jsonb_build_object('blocker_id',:'student'::uuid,'blocked_user_id',:'coach'::uuid));
select pg_temp.check_value(pg_temp.get(:'owner','chat/getConversation',jsonb_build_object('conversation_id',:'chat'))->>'id'=:'chat','desbloqueo mediante coachId');

select pg_temp.err(:'student','moderation/reportContent',jsonb_build_object(
  'reporter_id',:'student'::uuid,'target_type','student_profile','target_id',:'student'::uuid,'reason','other'),'invalid_report_target');
select pg_temp.get(:'student','moderation/reportContent',jsonb_build_object(
  'reporter_id',:'student'::uuid,'target_type','coach_profile','target_id',:'coach'::uuid,'reason','other'));
select pg_temp.get(:'student','consent/updateConsent',jsonb_build_object('user_id',:'student'::uuid,'personalized_ads_accepted',true));
select pg_temp.get(:'student','consent/updateConsent',jsonb_build_object('user_id',:'student'::uuid,'tracking_status','authorized'));
select pg_temp.check_value(pg_temp.get(:'student','consent/canShowPersonalizedAds',jsonb_build_object('user_id',:'student'::uuid))='true','consentimiento parcial conserva valores');
select pg_temp.get(:'student','push/registerToken',jsonb_build_object('user_id',:'student'::uuid,'token','device','platform','ios'));
select pg_temp.err(:'alternate','push/getRegisteredToken',jsonb_build_object('user_id',:'student'::uuid),'actor_mismatch');
select pg_temp.check_value(pg_temp.get(:'student','push/getRegisteredToken',jsonb_build_object('user_id',:'student'::uuid))='"device"','token propio');
rollback;
