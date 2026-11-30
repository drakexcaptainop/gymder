create function public.replace_coach_gallery(p_coach_id uuid,p_gallery text[]) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not private.owns_coach(p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
 if coalesce(cardinality(p_gallery),0)>6 then raise exception using errcode='22023',message='invalid_gallery'; end if;
 perform 1 from public.coaches where id=p_coach_id for update;
 delete from public.coach_media where coach_id=p_coach_id;
 insert into public.coach_media(coach_id,image_url,sort_order)
 select p_coach_id,url,ordinality-1 from unnest(coalesce(p_gallery,'{}'::text[])) with ordinality as x(url,ordinality);
end $$;
create function public.save_coach_profile(p_coach_id uuid,p_profile jsonb) returns public.coaches
language plpgsql security definer set search_path='' as $$
declare result public.coaches; item jsonb; i integer:=0; gallery text[];
begin
 if not private.owns_coach(p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
 if nullif(btrim(p_profile->>'public_name'),'') is null then raise exception using errcode='22023',message='invalid_public_name'; end if;
 perform 1 from public.coaches where id=p_coach_id for update;
 select coalesce(array_agg(x),'{}'::text[]) into gallery from jsonb_array_elements_text(coalesce(p_profile->'gallery','[]'::jsonb)) x;
 update public.profiles set full_name=btrim(p_profile->>'public_name'),avatar_path=p_profile->>'avatar_url' where id=auth.uid();
 update public.coaches set bio=p_profile->>'bio',experience_years=coalesce((p_profile->>'experience_years')::integer,0),
 specialties=array(select jsonb_array_elements_text(coalesce(p_profile->'specialties','[]'::jsonb))),
 languages=array(select jsonb_array_elements_text(coalesce(p_profile->'languages','[]'::jsonb))),
 modality=(p_profile->>'modality')::public.coaching_modality,city=p_profile->>'city',zone=p_profile->>'zone',schedule=p_profile->>'schedule',
 starting_price=(p_profile->>'starting_price')::numeric,currency_code=p_profile->>'currency_code',short_video_url=p_profile->>'short_video_url',
 visible=coalesce((p_profile->>'visible')::boolean,true),is_paused=coalesce((p_profile->>'is_paused')::boolean,false),
 open_messages=coalesce((p_profile->>'open_messages')::boolean,false)
 where id=p_coach_id returning * into result;
 delete from public.coach_certifications where coach_id=p_coach_id;
 for item in select value from jsonb_array_elements(coalesce(p_profile->'certifications','[]'::jsonb)) loop
  insert into public.coach_certifications(coach_id,name,institution,year,sort_order) values(p_coach_id,item->>'name',item->>'institution',(item->>'year')::integer,i);
  i:=i+1;
 end loop;
 perform public.replace_coach_gallery(p_coach_id,gallery);
 return result;
end $$;
revoke execute on function public.replace_coach_gallery(uuid,text[]),public.save_coach_profile(uuid,jsonb) from public,anon,authenticated;
grant execute on function public.replace_coach_gallery(uuid,text[]),public.save_coach_profile(uuid,jsonb) to authenticated;
