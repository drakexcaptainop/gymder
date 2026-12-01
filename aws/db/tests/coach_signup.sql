begin;
\ir _assertions.sql
\set new_coach 90000000-0000-4000-8000-000000000003
select private.provision_profile(:'new_coach','Coach de prueba','coach');
select private.provision_profile(:'new_coach','Otro nombre','student');
select pg_temp.get(:'new_coach','coach-profile/ensureCoachProfile',
  jsonb_build_object('profile_id',:'new_coach'::uuid,'display_name','Coach de prueba','city','La Paz'))#>>'{}' as new_coach_id \gset
select pg_temp.check_value(pg_temp.get(null,'coaches/getCoachById',jsonb_build_object('id',:'new_coach_id'))='null','ficha nueva oculta');
select pg_temp.check_value(pg_temp.get(:'new_coach','coach-profile/ensureCoachProfile',
  jsonb_build_object('profile_id',:'new_coach'::uuid,'display_name','Coach de prueba','city','Otro'))#>>'{}'=:'new_coach_id','alta idempotente');
select pg_temp.check_value(pg_temp.get(:'new_coach','coach-profile/getCoachProfile',pg_temp.coach_args(:'new_coach_id'))->>'city'='La Paz','alta idempotente conserva la ficha');
select pg_temp.get(:'new_coach','account/markOnboardingCompleted');
select pg_temp.get(:'new_coach','account/setRole','{"role":"student"}');
select pg_temp.check_value(pg_temp.get(:'new_coach','account/getProfile')->>'onboarding_completed'='false','progreso por rol');
select pg_temp.get(:'new_coach','account/setRole','{"role":"coach"}');
select pg_temp.check_value(pg_temp.get(:'new_coach','account/getProfile')->>'onboarding_completed'='true','regresar al rol restaura el progreso');
select pg_temp.get(:'new_coach','coach-profile/setVisibility',pg_temp.coach_args(:'new_coach_id')||'{"visible":true}');
select pg_temp.check_value(pg_temp.get(null,'coaches/getCoachById',jsonb_build_object('id',:'new_coach_id'))<>'null','visibilidad activada');
select pg_temp.get(:'new_coach','coach-profile/setPaused',pg_temp.coach_args(:'new_coach_id')||'{"is_paused":true}');
select pg_temp.check_value(pg_temp.get(null,'coaches/getCoachById',jsonb_build_object('id',:'new_coach_id'))='null','pausa retira la ficha');
rollback;
