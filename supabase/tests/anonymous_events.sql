-- Exercise both roles with anonymous, own and forged identities.
begin;
insert into auth.users(id,aud,role,created_at,updated_at) values
 ('97000000-0000-4000-8000-000000000001','authenticated','authenticated',now(),now()),
 ('97000000-0000-4000-8000-000000000002','authenticated','authenticated',now(),now());
insert into public.profiles(id,full_name) values
 ('97000000-0000-4000-8000-000000000001','Test Caller'),
 ('97000000-0000-4000-8000-000000000002','Test Other');
create function pg_temp.expect_denied(statement text) returns void language plpgsql as $$
begin
  begin execute statement; exception when insufficient_privilege then return; end;
  raise exception 'forged identity unexpectedly permitted';
end $$;
set local role anon;
insert into public.ad_events(ad_id,profile_id,event_type)
 values ('60000000-0000-4000-8000-000000000001',null,'impression');
insert into public.analytics_events(user_id,name) values (null,'ad_impression');
select pg_temp.expect_denied($q$insert into public.ad_events(ad_id,profile_id,event_type)
 values ('60000000-0000-4000-8000-000000000001','97000000-0000-4000-8000-000000000001','impression')$q$);
select pg_temp.expect_denied($q$insert into public.analytics_events(user_id,name)
 values ('97000000-0000-4000-8000-000000000001','ad_impression')$q$);
reset role;
select set_config('request.jwt.claim.sub','97000000-0000-4000-8000-000000000001',true);
set local role authenticated;
insert into public.ad_events(ad_id,profile_id,event_type) values
 ('60000000-0000-4000-8000-000000000001',null,'click'),
 ('60000000-0000-4000-8000-000000000001','97000000-0000-4000-8000-000000000001','click');
insert into public.analytics_events(user_id,name) values
 (null,'ad_click'),('97000000-0000-4000-8000-000000000001','ad_click');
select pg_temp.expect_denied($q$insert into public.ad_events(ad_id,profile_id,event_type)
 values ('60000000-0000-4000-8000-000000000001','97000000-0000-4000-8000-000000000002','click')$q$);
select pg_temp.expect_denied($q$insert into public.analytics_events(user_id,name)
 values ('97000000-0000-4000-8000-000000000002','ad_click')$q$);
select pg_temp.expect_denied($q$insert into public.ad_events(ad_id,profile_id,event_type)
 values ('67000000-0000-4000-8000-000000000001',null,'click')$q$);
reset role;
do $$ begin
 if (select count(*) from public.ad_events where ad_id='60000000-0000-4000-8000-000000000001') <> 3 then
   raise exception 'unexpected ad event count'; end if;
 if (select count(*) from public.analytics_events where name in ('ad_click','ad_impression')) <> 3 then
   raise exception 'unexpected analytics event count'; end if;
end $$;
rollback;
