begin;
delete from public.plans where coach_id='20000000-0000-4000-8000-000000000001';
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
set local role authenticated;
select public.save_plan('20000000-0000-4000-8000-000000000001','{"title":"Active","price":10,"currency_code":"BOB","is_popular":true}');
select public.save_plan('20000000-0000-4000-8000-000000000001','{"title":"Inactive","price":10,"currency_code":"BOB","status":"inactive","is_popular":true}');
do $$
begin
 if (select count(*) from public.plans where coach_id='20000000-0000-4000-8000-000000000001' and is_popular) <> 1 then raise exception 'expected one popular plan'; end if;
 if not exists(select 1 from public.plans where title='Inactive' and status='inactive' and is_popular) then raise exception 'inactive plan may be popular'; end if;
 begin
  update public.plans set is_popular=true;
  raise exception 'direct popular flag update allowed';
 exception when insufficient_privilege then null;
 end;
end $$;
select public.set_popular_plan('20000000-0000-4000-8000-000000000001',(select id from public.plans where title='Active'));
do $$
begin
 if not exists(select 1 from public.plans where title='Active' and is_popular) then raise exception 'popular RPC did not select plan'; end if;
 if (select count(*) from public.plans where coach_id='20000000-0000-4000-8000-000000000001' and is_popular) <> 1 then raise exception 'popular RPC created multiple winners'; end if;
end $$;
reset role;
rollback;
