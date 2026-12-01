begin;
\ir _assertions.sql
select pg_temp.get(:'owner','plans/deleteAllCoachPlans',pg_temp.coach_args(:'coach'));
select pg_temp.get(:'owner','plans/createPlan',jsonb_build_object('plan',pg_temp.coach_args(:'coach')||
  '{"title":"Activo","price":10,"currency_code":"BOB","is_popular":true}'))->>'id' as active_plan \gset
select pg_temp.get(:'owner','plans/createPlan',jsonb_build_object('plan',pg_temp.coach_args(:'coach')||
  '{"title":"Inactivo","price":10,"currency_code":"BOB","is_popular":true,"status":"inactive"}'))->>'id' as inactive_plan \gset
select pg_temp.check_value((select count(*) from public.plans where coach_id=:'coach' and is_popular)=1,'único plan popular');
select pg_temp.check_value((select is_popular and status='inactive' from public.plans where id=:'inactive_plan'),'inactivo puede ser popular');
select pg_temp.err(:'owner','plans/createPlan',jsonb_build_object('plan',pg_temp.coach_args(:'coach')||
  '{"title":" ","price":10,"currency_code":"BOB","is_popular":true}'),'plans_title_check');
select pg_temp.check_value((select is_popular from public.plans where id=:'inactive_plan'),'un guardado inválido no cambia la selección');
select pg_temp.get(:'owner','plans/setPopularPlan',pg_temp.coach_args(:'coach')||jsonb_build_object('plan_id',:'active_plan'));
select pg_temp.check_value((select is_popular from public.plans where id=:'active_plan'),'reemplaca plan popular');
select pg_temp.err(:'owner','plans/reorderPlans',pg_temp.coach_args(:'coach')||
  jsonb_build_object('ordered_plan_ids',jsonb_build_array(:'active_plan',:'active_plan')),'invalid_plan_order');
select pg_temp.get(:'owner','plans/reorderPlans',pg_temp.coach_args(:'coach')||
  jsonb_build_object('ordered_plan_ids',jsonb_build_array(:'inactive_plan')));
select pg_temp.check_value(pg_temp.get(:'owner','plans/getAllCoachPlans',pg_temp.coach_args(:'coach'))->0->>'id'=:'inactive_plan','orden de planes');
rollback;
