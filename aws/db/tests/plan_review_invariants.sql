begin;
\ir _assertions.sql
select pg_temp.get(:'owner','plans/deleteAllCoachPlans',pg_temp.coach_args(:'coach'));
select pg_temp.get(:'owner','plans/createPlan',jsonb_build_object('plan',pg_temp.coach_args(:'coach')||
  jsonb_build_object('title','Plan '||i,'price',10,'currency_code','BOB'))) from generate_series(1,5) i;
select pg_temp.err(:'owner','plans/createPlan',jsonb_build_object('plan',pg_temp.coach_args(:'coach')||
  '{"title":"Sexto","price":10,"currency_code":"BOB","is_popular":true}'),'plan_limit_reached');
select pg_temp.get(:'owner','plans/createPlan',jsonb_build_object('plan',pg_temp.coach_args(:'coach')||
  '{"title":"Inactivo","price":10,"currency_code":"BOB","status":"inactive"}'))->>'id' as plan_id \gset
select pg_temp.err(:'owner','plans/setPlanActive',pg_temp.coach_args(:'coach')||
  jsonb_build_object('plan_id',:'plan_id','is_active',true),'plan_limit_reached');

select pg_temp.get(:'student','chat/openDirectConversation',pg_temp.pair_args(:'student',:'coach'))->>'id' as conversation_id \gset
select pg_temp.err(:'student','reviews/createReview',pg_temp.pair_args(:'student',:'coach')||'{"rating":5}','accepted_request_required');
select pg_temp.get(:'student','contact-requests/createRequest',pg_temp.pair_args(:'student',:'coach'))->>'id' as request_id \gset
select pg_temp.get(:'owner','contact-requests/resolveRequest',
  pg_temp.coach_args(:'coach')||jsonb_build_object('request_id',:'request_id','status','accepted'));
select pg_temp.err(:'student','reviews/createReview',pg_temp.pair_args(:'student',:'coach')||'{"rating":8}','reviews_rating_check');
select pg_temp.get(:'student','reviews/createReview',pg_temp.pair_args(:'student',:'coach')||'{"rating":5}')->>'id' as review_id \gset
select pg_temp.err(:'student','reviews/createReview',pg_temp.pair_args(:'student',:'coach')||'{"rating":5}','uq_reviews_student_coach');
select pg_temp.err(:'owner','reviews/replyToReview',pg_temp.coach_args(:'coach')||jsonb_build_object('review_id',:'review_id','reply',' '),'invalid_review_reply');
select pg_temp.get(:'owner','reviews/replyToReview',pg_temp.coach_args(:'coach')||jsonb_build_object('review_id',:'review_id','reply','¡Gracias!'));
select pg_temp.check_value(pg_temp.get(null,'reviews/getCoachReviews',pg_temp.coach_args(:'coach'))->0->>'coach_reply'='¡Gracias!','respuesta pública');
rollback;
