create function public.set_popular_plan(p_actor uuid, p_coach_id uuid, p_plan_id uuid)
returns public.plans language plpgsql set search_path = '' as $$
declare result public.plans;
begin
  if not private.owns_coach(p_actor,p_coach_id) then
    raise exception using errcode = 'P0001', message = 'coach_not_owned';
  end if;
  perform 1 from public.coaches where id = p_coach_id for update;
  if not exists (select 1 from public.plans where id = p_plan_id and coach_id = p_coach_id) then
    raise exception using errcode = 'P0001', message = 'plan_not_found';
  end if;
  update public.plans set is_popular = false where coach_id = p_coach_id and is_popular;
  update public.plans set is_popular = true where id = p_plan_id returning * into result;
  return result;
end;
$$;

create function public.open_direct_conversation(p_actor uuid, p_coach_id uuid, p_inquired_plan_id uuid default null, p_inquired_plan_title text default null)
returns public.conversations language plpgsql set search_path='' as $$
declare actor uuid := p_actor; result public.conversations;
begin
 if actor is null then raise exception using errcode='P0001',message='authentication_required'; end if;
 if exists(select 1 from public.coaches where id=p_coach_id) and not private.pair_unblocked(p_actor,p_coach_id) then raise exception using errcode='P0001',message='blocked_pair'; end if;
 if not private.is_listed_coach(p_actor,p_coach_id) or not exists(select 1 from public.coaches where id=p_coach_id and open_messages) then
   raise exception using errcode='P0001',message='direct_chat_unavailable'; end if;
 if exists(select 1 from public.coaches where id=p_coach_id and profile_id=actor) then raise exception using errcode='P0001',message='invalid_contact_participants'; end if;
 if p_inquired_plan_id is not null and not exists(select 1 from public.plans where id=p_inquired_plan_id and coach_id=p_coach_id) then
   raise exception using errcode='23514',message='invalid_inquired_plan'; end if;
 insert into public.conversations(student_id,coach_id,origin,inquired_plan_id,inquired_plan_title)
 values(actor,p_coach_id,'direct_message',p_inquired_plan_id,p_inquired_plan_title)
 on conflict(student_id,coach_id) do nothing;
 select * into result from public.conversations where student_id=actor and coach_id=p_coach_id;
 return result;
end $$;

create function public.reply_to_review(p_actor uuid, p_review_id uuid,p_coach_id uuid,p_reply text) returns public.reviews
language plpgsql set search_path='' as $$
declare result public.reviews;
begin
 if p_reply is null or char_length(btrim(p_reply)) not between 1 and 1000 then raise exception using errcode='22023',message='invalid_review_reply'; end if;
 perform private.require_coach(p_actor,p_coach_id);
 if exists(select 1 from public.reviews r where r.id=p_review_id and r.coach_id=p_coach_id and not private.pair_unblocked(r.student_id,r.coach_id)) then raise exception using errcode='P0001',message='blocked_pair'; end if;
 update public.reviews r set coach_reply=btrim(p_reply),replied_at=now()
 where r.id=p_review_id and r.coach_id=p_coach_id and private.pair_unblocked(r.student_id,r.coach_id) returning * into result;
 if not found then raise exception using errcode='P0001',message='review_not_found'; end if;
 return result;
end $$;

create function public.submit_coach_verification(p_actor uuid, p_coach_id uuid,p_id_document_path text,p_certification_document_path text)
returns public.coach_verifications language plpgsql set search_path='' as $$
declare result public.coach_verifications;
begin
 if not private.owns_coach(p_actor,p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
 if nullif(btrim(p_id_document_path),'') is null or nullif(btrim(p_certification_document_path),'') is null then raise exception using errcode='22023',message='verification_documents_required'; end if;
 if not private.own_media_path(p_actor,'verification',p_id_document_path) or not private.own_media_path(p_actor,'verification',p_certification_document_path) then raise exception using errcode='22023',message='invalid_document_path'; end if;
 insert into public.coach_verifications(coach_id,id_document_path,certification_document_path)
 values(p_coach_id,p_id_document_path,p_certification_document_path)
 on conflict(coach_id) do update set status='in_review',id_document_path=excluded.id_document_path,
 certification_document_path=excluded.certification_document_path,submitted_at=now(),reviewed_at=null,reviewed_by=null
 returning * into result;
 return result;
end $$;

create function public.save_plan(p_actor uuid, p_coach_id uuid,p_plan jsonb,p_plan_id uuid default null)
returns public.plans language plpgsql set search_path='' as $$
declare result public.plans; popular boolean:=coalesce((p_plan->>'is_popular')::boolean,false);
begin
 if not private.owns_coach(p_actor,p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
 perform 1 from public.coaches where id=p_coach_id for update;
 if p_plan_id is not null and not exists(select 1 from public.plans where id=p_plan_id and coach_id=p_coach_id) then raise exception using errcode='P0001',message='plan_not_found'; end if;
 if popular then update public.plans set is_popular=false where coach_id=p_coach_id and is_popular and id is distinct from p_plan_id; end if;
 if p_plan_id is null then
  insert into public.plans(coach_id,tier,title,description,price,currency_code,status,is_popular,duration_weeks,billing_period,modality,sessions_per_week,includes,target_audience,requirements,cancellation_policy,sort_order)
  values(p_coach_id,coalesce(p_plan->>'tier','start')::public.plan_tier,btrim(p_plan->>'title'),p_plan->>'description',(p_plan->>'price')::numeric,p_plan->>'currency_code',coalesce(p_plan->>'status','active')::public.record_status,popular,
  (p_plan->>'duration_weeks')::integer,coalesce(p_plan->>'billing_period','monthly'),(p_plan->>'modality')::public.coaching_modality,(p_plan->>'sessions_per_week')::integer,
  coalesce(array(select jsonb_array_elements_text(p_plan->'includes')),'{}'::text[]),p_plan->>'target_audience',p_plan->>'requirements',p_plan->>'cancellation_policy',case when coalesce((p_plan->>'sort_order')::integer,0)=0 then coalesce((select max(sort_order)+1 from public.plans where coach_id=p_coach_id),0) else (p_plan->>'sort_order')::integer end) returning * into result;
 else
  update public.plans set tier=coalesce(p_plan->>'tier','start')::public.plan_tier,title=btrim(p_plan->>'title'),description=p_plan->>'description',price=(p_plan->>'price')::numeric,
  currency_code=p_plan->>'currency_code',status=coalesce(p_plan->>'status','active')::public.record_status,is_popular=popular,duration_weeks=(p_plan->>'duration_weeks')::integer,
  billing_period=coalesce(p_plan->>'billing_period','monthly'),modality=(p_plan->>'modality')::public.coaching_modality,sessions_per_week=(p_plan->>'sessions_per_week')::integer,
  includes=coalesce(array(select jsonb_array_elements_text(p_plan->'includes')),'{}'::text[]),target_audience=p_plan->>'target_audience',requirements=p_plan->>'requirements',
  cancellation_policy=p_plan->>'cancellation_policy',sort_order=coalesce((p_plan->>'sort_order')::integer,0) where id=p_plan_id returning * into result;
 end if;
 return result;
end $$;

create function public.undo_last_swipe(p_actor uuid, p_session_id text) returns public.swipes language plpgsql set search_path='' as $$
declare actor uuid:=p_actor; entry public.swipes;
begin
 if actor is null then raise exception using errcode='P0001',message='authentication_required'; end if;
 if nullif(btrim(p_session_id),'') is null then raise exception using errcode='22023',message='invalid_session'; end if;
 perform 1 from public.profiles where id=actor for update;
 if exists(select 1 from private.swipe_undos where student_id=actor and session_id=p_session_id) then raise exception using errcode='P0001',message='undo_limit'; end if;
 select * into entry from public.swipes where student_id=actor and session_id=p_session_id
   and private.pair_unblocked(actor,coach_id) order by created_at desc,id desc limit 1 for update;
 if not found then return null; end if;
 insert into private.swipe_undos(student_id,session_id) values(actor,p_session_id);
 if entry.created_favorite then delete from public.favorites where profile_id=actor and coach_id=entry.coach_id; end if;
 if entry.created_contact_request_id is not null then update public.contact_requests set status='cancelled',resolved_at=now() where id=entry.created_contact_request_id and status='pending'; end if;
 delete from public.swipes where id=entry.id;
 return entry;
end $$;

create function public.reset_passed_coaches(p_actor uuid) returns void language plpgsql set search_path='' as $$
begin
 if p_actor is null then raise exception using errcode='P0001',message='authentication_required'; end if;
 perform 1 from public.profiles where id=p_actor for update;
 delete from public.swipes where student_id=p_actor and type='pass';
end $$;

create function public.replace_coach_gallery(p_actor uuid, p_coach_id uuid,p_gallery text[]) returns void
language plpgsql set search_path='' as $$
begin
 if not private.owns_coach(p_actor,p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
 if coalesce(cardinality(p_gallery),0)>6 or exists(select 1 from unnest(p_gallery) url where url is null or url !~ '^https?://[^[:space:]]+$') then raise exception using errcode='22023',message='invalid_gallery'; end if;
 perform 1 from public.coaches where id=p_coach_id for update;
 delete from public.coach_media where coach_id=p_coach_id;
 insert into public.coach_media(coach_id,image_url,sort_order)
 select p_coach_id,url,ordinality-1 from unnest(coalesce(p_gallery,'{}'::text[])) with ordinality as x(url,ordinality);
end $$;

create function public.save_coach_profile(p_actor uuid, p_coach_id uuid,p_profile jsonb) returns public.coaches
language plpgsql set search_path='' as $$
declare result public.coaches; item jsonb; i integer:=0; gallery text[];
begin
 if not private.owns_coach(p_actor,p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
 if nullif(btrim(p_profile->>'public_name'),'') is null or length(btrim(p_profile->>'public_name'))>150 then raise exception using errcode='22023',message='invalid_public_name'; end if;
 perform 1 from public.coaches where id=p_coach_id for update;
 select coalesce(array_agg(x),'{}'::text[]) into gallery from jsonb_array_elements_text(coalesce(p_profile->'gallery','[]'::jsonb)) x;
 update public.profiles set full_name=btrim(p_profile->>'public_name'),avatar_path=p_profile->>'avatar_url' where id=p_actor;
 update public.coaches set bio=p_profile->>'bio',experience_years=coalesce((p_profile->>'experience_years')::integer,0),
 specialties=array(select jsonb_array_elements_text(coalesce(p_profile->'specialties','[]'::jsonb))),
 languages=array(select jsonb_array_elements_text(coalesce(p_profile->'languages','[]'::jsonb))),
 modality=(p_profile->>'modality')::public.coaching_modality,city=p_profile->>'city',zone=p_profile->>'zone',schedule=p_profile->>'schedule',
 starting_price=(p_profile->>'starting_price')::numeric,currency_code=coalesce(p_profile->>'currency_code','BOB'),short_video_url=p_profile->>'short_video_url',
 visible=coalesce((p_profile->>'visible')::boolean,true),is_paused=coalesce((p_profile->>'is_paused')::boolean,false),
 open_messages=coalesce((p_profile->>'open_messages')::boolean,false)
 where id=p_coach_id returning * into result;
 delete from public.coach_certifications where coach_id=p_coach_id;
 for item in select value from jsonb_array_elements(coalesce(p_profile->'certifications','[]'::jsonb)) loop
  insert into public.coach_certifications(coach_id,name,institution,year,sort_order) values(p_coach_id,item->>'name',item->>'institution',(item->>'year')::integer,i);
  i:=i+1;
 end loop;
 perform public.replace_coach_gallery(p_actor,p_coach_id,gallery);
 return result;
end $$;
