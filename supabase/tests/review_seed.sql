begin;
do $$ declare c record; n integer:=0; begin
 for c in select * from public.coaches where id in ('20000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000005') loop
  n:=n+1;
  if not (c.status='active' and c.visible and not c.is_paused and c.city is not null and c.experience_years>0
    and cardinality(c.specialties) between 1 and 5 and length(btrim(c.bio)) between 1 and 300
    and cardinality(c.languages)>0 and (select count(*) from public.coach_media where coach_id=c.id)>=3
    and exists(select 1 from public.profiles p where p.id=c.profile_id and p.role='coach' and btrim(p.full_name) <> '')
    and exists(select 1 from public.coach_certifications x where x.coach_id=c.id)
    and (select count(*) from public.plans where coach_id=c.id and status='active' and is_popular)=1) then
    raise exception 'seed coach % is not eligible',c.id;
  end if;
 end loop;
 if n<>4 then raise exception 'missing seeded coaches'; end if;
 if not exists(select 1 from public.ads where status='active') then raise exception 'missing active ad'; end if;
 if (select count(*) from storage.buckets where id in ('avatars','coach-gallery') and public and file_size_limit is not null and allowed_mime_types is not null)<>2 then raise exception 'public bucket configuration'; end if;
 if (select count(*) from storage.buckets where id in ('chat-media','verification-docs') and not public and file_size_limit is not null and allowed_mime_types is not null)<>2 then raise exception 'private bucket configuration'; end if;
end $$;
set local role anon;
do $$begin if (select count(*) from public.coaches where id in ('20000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000005'))<>4 then raise exception 'seed coaches not publicly listed'; end if; end$$;
reset role;
rollback;
