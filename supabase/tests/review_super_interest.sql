begin;
insert into auth.users(id,aud,role,created_at,updated_at) values
 ('91000000-0000-4000-8000-000000000001','authenticated','authenticated',now(),now()),
 ('91000000-0000-4000-8000-000000000002','authenticated','authenticated',now(),now()),
 ('91000000-0000-4000-8000-000000000003','authenticated','authenticated',now(),now());
insert into public.profiles(id,full_name) values
 ('91000000-0000-4000-8000-000000000001','Limit One'),('91000000-0000-4000-8000-000000000002','Limit Two'),('91000000-0000-4000-8000-000000000003','Limit Three');
create function pg_temp.check_value(v boolean,msg text) returns void language plpgsql as $$begin if not coalesce(v,false) then raise exception '%',msg; end if; end$$;
create function pg_temp.must_limit(sql text) returns void language plpgsql as $$begin
 begin execute sql; exception when raise_exception then if sqlerrm='super_interest_limit' then return; end if; raise; end;
 raise exception 'limit bypass'; end$$;
select set_config('request.jwt.claim.sub','91000000-0000-4000-8000-000000000003',true);
set local role authenticated;
select pg_temp.must_limit($q$insert into public.contact_requests(student_id,coach_id,is_super_interest) values
 ('91000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000001',true),
 ('91000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000002',true),
 ('91000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000004',true)$q$);
select pg_temp.check_value((select count(*) from public.contact_requests where student_id=auth.uid())=0,'multi-insert rollback');
reset role;
select set_config('request.jwt.claim.sub','91000000-0000-4000-8000-000000000001',true);
set local role authenticated;
insert into public.contact_requests(student_id,coach_id,is_super_interest) values
 ('91000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001',true);
select pg_temp.check_value((public.get_swipe_limits('s')->>'super_interests_used_today')::int=1,'direct request consumes budget');
select pg_temp.must_limit($q$insert into public.contact_requests(student_id,coach_id,is_super_interest) values ('91000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002',true)$q$);
select pg_temp.must_limit($q$select public.record_swipe('20000000-0000-4000-8000-000000000004','super_interest','s')$q$);
update public.contact_requests set status='cancelled' where student_id='91000000-0000-4000-8000-000000000001';
select pg_temp.must_limit($q$insert into public.contact_requests(student_id,coach_id,is_super_interest) values ('91000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002',true)$q$);
reset role;
select set_config('request.jwt.claim.sub','91000000-0000-4000-8000-000000000002',true);
set local role authenticated;
insert into public.contact_requests(student_id,coach_id) values ('91000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001');
select pg_temp.check_value((public.record_swipe('20000000-0000-4000-8000-000000000001','super_interest','pending')->>'is_match')::boolean=false,'pending stays pending');
select pg_temp.check_value((select not is_super_interest from public.contact_requests where student_id=auth.uid() and status='pending'),'existing pending request remains unchanged');
select public.undo_last_swipe('pending');
select pg_temp.check_value((public.get_swipe_limits('pending')->>'super_interests_used_today')::int=0,'undo refunds swipe usage');
reset role;
update public.contact_requests set status='accepted' where student_id='91000000-0000-4000-8000-000000000002' and status='pending';
set local role authenticated;
select pg_temp.check_value((public.record_swipe('20000000-0000-4000-8000-000000000001','super_interest','accepted')->>'is_match')::boolean=true,'accepted is match');
select pg_temp.check_value((select not is_super_interest from public.contact_requests where student_id=auth.uid() and status='accepted'),'existing accepted request remains unchanged');
select pg_temp.must_limit($q$insert into public.contact_requests(student_id,coach_id,is_super_interest) values ('91000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000002',true)$q$);
reset role;
select pg_temp.check_value(not has_column_privilege('authenticated','public.coaches','is_verified','UPDATE'),'verification server owned');
select pg_temp.check_value(not has_column_privilege('authenticated','public.student_profiles','ad_free','UPDATE'),'ad-free server owned');
select pg_temp.check_value(not has_column_privilege('authenticated','public.plans','is_popular','UPDATE'),'popular server controlled');
select pg_temp.check_value(not has_column_privilege('authenticated','public.messages','id','INSERT'),'message id server owned');
select pg_temp.check_value(not has_table_privilege('authenticated','public.swipes','INSERT'),'swipes rpc only');
select pg_temp.check_value(not has_table_privilege('authenticated','private.super_interest_usage','INSERT') and not has_table_privilege('authenticated','private.super_interest_usage','DELETE'),'quota server owned');
select pg_temp.check_value(not has_table_privilege('authenticated','public.coach_stats','UPDATE'),'stats view read only');
select pg_temp.check_value(not has_table_privilege('authenticated','public.coach_stats','INSERT') and not has_table_privilege('anon','public.coach_stats','DELETE'),'stats view grants revoked');
rollback;
