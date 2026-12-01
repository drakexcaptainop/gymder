-- Un coach nuevo puede crear su ficha (upsert, como la app) y el bloqueo sigue ocultándola.
begin;
insert into auth.users(id,aud,role,created_at,updated_at) values
 ('98000000-0000-4000-8000-000000000001','authenticated','authenticated',now(),now()),
 ('98000000-0000-4000-8000-000000000002','authenticated','authenticated',now(),now());
insert into public.profiles(id,full_name,role) values
 ('98000000-0000-4000-8000-000000000001','Coach Nuevo','coach'),
 ('98000000-0000-4000-8000-000000000002','Alumno','student');
select set_config('request.jwt.claim.sub','98000000-0000-4000-8000-000000000001',true);
set local role authenticated;
insert into public.coaches(profile_id,visible) values
 ('98000000-0000-4000-8000-000000000001',false)
 on conflict (profile_id) do nothing;
do $$ begin
 if (select count(*) from public.coaches where profile_id='98000000-0000-4000-8000-000000000001') <> 1 then
   raise exception 'the new coach cannot read their own row'; end if;
end $$;
reset role;
insert into public.blocked_users(blocker_id,blocked_id) values
 ('98000000-0000-4000-8000-000000000002','98000000-0000-4000-8000-000000000001');
select set_config('request.jwt.claim.sub','98000000-0000-4000-8000-000000000002',true);
set local role authenticated;
do $$ begin
 if exists(select 1 from public.coaches where profile_id='98000000-0000-4000-8000-000000000001') then
   raise exception 'a blocked coach is still visible'; end if;
end $$;
reset role;
-- La función de resolución solo responde a quien es parte del bloqueo.
create temp table probe as
 select id from public.coaches where profile_id='98000000-0000-4000-8000-000000000001';
grant select on probe to anon, authenticated;
set local role authenticated;
do $$ begin
 if public.blocked_coach_profile((select id from probe))
    is distinct from '98000000-0000-4000-8000-000000000001'::uuid then
   raise exception 'the blocker cannot resolve the blocked coach'; end if;
end $$;
select set_config('request.jwt.claim.sub','',true);
do $$ begin
 if public.blocked_coach_profile((select id from probe)) is not null then
   raise exception 'someone outside the block resolved the coach'; end if;
end $$;
reset role;
set local role anon;
do $$ begin
 begin perform public.blocked_coach_profile((select id from probe));
 exception when insufficient_privilege then return; end;
 raise exception 'anonymous may execute the block lookup';
end $$;
reset role;
rollback;
