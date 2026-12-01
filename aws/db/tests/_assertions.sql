\set ON_ERROR_STOP on

create function pg_temp.check_value(ok boolean,label text) returns void language plpgsql as $$
begin
  if not coalesce(ok,false) then raise exception 'Prueba fallida: %',label; end if;
end $$;

create function pg_temp.call(actor uuid,route text,args jsonb default '{}') returns jsonb language sql as $$
  select private.rpc(actor,'Perfil de prueba','student',route,args);
$$;

create function pg_temp.get(actor uuid,route text,args jsonb default '{}') returns jsonb language plpgsql as $$
declare response jsonb := pg_temp.call(actor,route,args);
begin
  if response ? 'db_error' then raise exception '% falló: %',route,response->'db_error'; end if;
  return response->'data';
end $$;

create function pg_temp.err(actor uuid,route text,args jsonb,expected text) returns void language plpgsql as $$
declare result jsonb := pg_temp.call(actor,route,args)->'db_error';
begin
  perform pg_temp.check_value(result->>'message'=expected or result->>'constraint'=expected or result->>'code'=expected,
    format('%s esperaba %s. Resultado: %s',route,expected,result));
end $$;

\set student 90000000-0000-4000-8000-000000000001
\set alternate 90000000-0000-4000-8000-000000000002
\set owner 10000000-0000-4000-8000-000000000002
\set coach 20000000-0000-4000-8000-000000000001
\set coach2 20000000-0000-4000-8000-000000000002
\set ad 60000000-0000-4000-8000-000000000001
insert into public.profiles(id,full_name) values (:'student','Estudiante'),(:'alternate','Otro estudiante') on conflict do nothing;

create function pg_temp.coach_args(coach uuid) returns jsonb language sql as $$
  select jsonb_build_object('coach_id',coach)
$$;

create function pg_temp.pair_args(student uuid,coach uuid) returns jsonb language sql as $$
  select jsonb_build_object('student_id',student,'coach_id',coach)
$$;
