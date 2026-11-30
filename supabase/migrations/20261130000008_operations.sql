-- All elevated entry points derive the acting identity from auth.uid().
create function public.open_direct_conversation(p_coach_id uuid, p_inquired_plan_id uuid default null, p_inquired_plan_title text default null)
returns public.conversations language plpgsql security definer set search_path='' as $$
declare actor uuid := auth.uid(); result public.conversations;
begin
 if actor is null then raise exception using errcode='P0001',message='authentication_required'; end if;
 if not private.is_listed_coach(p_coach_id) or not exists(select 1 from public.coaches where id=p_coach_id and open_messages and profile_id<>actor) then
   raise exception using errcode='P0001',message='direct_chat_unavailable'; end if;
 if p_inquired_plan_id is not null and not exists(select 1 from public.plans where id=p_inquired_plan_id and coach_id=p_coach_id) then
   raise exception using errcode='23514',message='invalid_inquired_plan'; end if;
 insert into public.conversations(student_id,coach_id,origin,inquired_plan_id,inquired_plan_title)
 values(actor,p_coach_id,'direct_message',p_inquired_plan_id,p_inquired_plan_title)
 on conflict(student_id,coach_id) do nothing;
 select * into result from public.conversations where student_id=actor and coach_id=p_coach_id;
 return result;
end $$;
create or replace function public.open_conversation_on_accept() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if not private.pair_unblocked(new.student_id,new.coach_id) then raise exception using errcode='P0001',message='blocked_pair'; end if;
 insert into public.conversations(student_id,coach_id,origin,inquired_plan_id,inquired_plan_title)
 values(new.student_id,new.coach_id,'match',new.inquired_plan_id,new.inquired_plan_title)
 on conflict(student_id,coach_id) do nothing;
 return null;
end $$;
create function public.reply_to_review(p_review_id uuid,p_reply text) returns public.reviews
language plpgsql security definer set search_path='' as $$
declare result public.reviews;
begin
 if p_reply is null or char_length(btrim(p_reply)) not between 1 and 1000 then raise exception using errcode='22023',message='invalid_review_reply'; end if;
 update public.reviews r set coach_reply=btrim(p_reply),replied_at=now()
 where r.id=p_review_id and private.owns_coach(r.coach_id) and private.pair_unblocked(r.student_id,r.coach_id) returning * into result;
 if not found then raise exception using errcode='P0001',message='review_not_found'; end if;
 return result;
end $$;
create function public.submit_coach_verification(p_coach_id uuid,p_id_document_path text,p_certification_document_path text)
returns public.coach_verifications language plpgsql security definer set search_path='' as $$
declare result public.coach_verifications;
begin
 if not private.owns_coach(p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
 if nullif(btrim(p_id_document_path),'') is null or nullif(btrim(p_certification_document_path),'') is null then raise exception using errcode='22023',message='verification_documents_required'; end if;
 if split_part(p_id_document_path,'/',1) <> auth.uid()::text or split_part(p_certification_document_path,'/',1) <> auth.uid()::text then raise exception using errcode='22023',message='invalid_document_path'; end if;
 insert into public.coach_verifications(coach_id,id_document_path,certification_document_path)
 values(p_coach_id,p_id_document_path,p_certification_document_path)
 on conflict(coach_id) do update set status='in_review',id_document_path=excluded.id_document_path,
 certification_document_path=excluded.certification_document_path,submitted_at=now(),reviewed_at=null,reviewed_by=null
 returning * into result;
 return result;
end $$;
create function public.get_mutual_blocks() returns table(profile_id uuid) language sql stable security definer set search_path='' as $$
 select case when blocker_id=auth.uid() then blocked_id else blocker_id end from public.blocked_users
 where auth.uid() is not null and auth.uid() in (blocker_id,blocked_id);
$$;
create function public.get_swipe_limits(p_session_id text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid();
begin
 if actor is null then raise exception using errcode='P0001',message='authentication_required'; end if;
 if nullif(btrim(p_session_id),'') is null then raise exception using errcode='22023',message='invalid_session'; end if;
 return jsonb_build_object('super_interests_used_today',(select count(*) from public.swipes where student_id=actor and type='super_interest' and created_at >= date_trunc('day',now() at time zone 'UTC') at time zone 'UTC'),
 'undos_used_in_session',(select count(*) from private.swipe_undos where student_id=actor and session_id=p_session_id),
 'has_undoable_swipe',exists(select 1 from public.swipes where student_id=actor and session_id=p_session_id));
end $$;
create function public.record_swipe(p_coach_id uuid,p_type text,p_session_id text,p_message text default null,p_inquired_plan_id uuid default null,p_inquired_plan_title text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); entry public.swipes; request public.contact_requests; made_favorite boolean:=false; made_request uuid;
begin
 if actor is null then raise exception using errcode='P0001',message='authentication_required'; end if;
 if p_type not in ('like','pass','super_interest') or nullif(btrim(p_session_id),'') is null then raise exception using errcode='22023',message='invalid_swipe'; end if;
 perform 1 from public.profiles where id=actor for update;
 if not private.is_listed_coach(p_coach_id) or exists(select 1 from public.coaches where id=p_coach_id and profile_id=actor) then raise exception using errcode='P0001',message='coach_unavailable'; end if;
 if p_type='super_interest' and exists(select 1 from public.swipes where student_id=actor and type='super_interest' and created_at >= date_trunc('day',now() at time zone 'UTC') at time zone 'UTC') then raise exception using errcode='P0001',message='super_interest_limit'; end if;
 if p_type <> 'pass' then
   insert into public.favorites(profile_id,coach_id) values(actor,p_coach_id) on conflict do nothing;
   made_favorite:=found;
   select * into request from public.contact_requests where student_id=actor and coach_id=p_coach_id and status in ('pending','accepted') order by (status='accepted') desc,created_at desc limit 1;
   if not found then
     insert into public.contact_requests(student_id,coach_id,message,is_super_interest,inquired_plan_id,inquired_plan_title)
     values(actor,p_coach_id,p_message,p_type='super_interest',p_inquired_plan_id,p_inquired_plan_title) returning * into request;
     made_request:=request.id;
   end if;
 end if;
 insert into public.swipes(student_id,coach_id,type,session_id,created_favorite,created_contact_request_id)
 values(actor,p_coach_id,p_type,p_session_id,made_favorite,made_request) returning * into entry;
 return jsonb_build_object('swipe',to_jsonb(entry),'contact_request',case when request.id is null then null else to_jsonb(request) end,
   'is_match',coalesce(request.status='accepted',false),'limits',public.get_swipe_limits(p_session_id));
end $$;
create function public.undo_last_swipe(p_session_id text) returns public.swipes language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); entry public.swipes;
begin
 if actor is null then raise exception using errcode='P0001',message='authentication_required'; end if;
 if nullif(btrim(p_session_id),'') is null then raise exception using errcode='22023',message='invalid_session'; end if;
 perform 1 from public.profiles where id=actor for update;
 if exists(select 1 from private.swipe_undos where student_id=actor and session_id=p_session_id) then raise exception using errcode='P0001',message='undo_limit'; end if;
 select * into entry from public.swipes where student_id=actor and session_id=p_session_id order by created_at desc,id desc limit 1 for update;
 if not found then return null; end if;
 insert into private.swipe_undos(student_id,session_id) values(actor,p_session_id);
 if entry.created_favorite then delete from public.favorites where profile_id=actor and coach_id=entry.coach_id; end if;
 if entry.created_contact_request_id is not null then update public.contact_requests set status='cancelled',resolved_at=now() where id=entry.created_contact_request_id and status='pending'; end if;
 delete from public.swipes where id=entry.id;
 return entry;
end $$;
create function public.reset_passed_coaches() returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception using errcode='P0001',message='authentication_required'; end if;
 perform 1 from public.profiles where id=auth.uid() for update;
 delete from public.swipes where student_id=auth.uid() and type='pass';
end $$;
create function public.get_coach_dashboard_metrics(p_coach_id uuid,p_range_days integer) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare start_day timestamptz; previous_day timestamptz; result jsonb;
begin
 if not private.owns_coach(p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
 if p_range_days not in (7,30,90) then raise exception using errcode='22023',message='invalid_dashboard_range'; end if;
 start_day:=(date_trunc('day',now() at time zone 'UTC')-(p_range_days-1)*interval '1 day') at time zone 'UTC';
 previous_day:=start_day-p_range_days*interval '1 day';
 select jsonb_build_object(
 'profile_views',jsonb_build_object('current',(select count(*) from public.coach_profile_views where coach_id=p_coach_id and (viewer_id is null or private.pair_unblocked(viewer_id,p_coach_id)) and created_at>=start_day),'previous',(select count(*) from public.coach_profile_views where coach_id=p_coach_id and (viewer_id is null or private.pair_unblocked(viewer_id,p_coach_id)) and created_at>=previous_day and created_at<start_day)),
 'interests_received',jsonb_build_object('current',count(*) filter(where created_at>=start_day),'previous',count(*) filter(where created_at>=previous_day and created_at<start_day)),
 'matches',jsonb_build_object('current',count(*) filter(where status='accepted' and resolved_at>=start_day),'previous',count(*) filter(where status='accepted' and resolved_at>=previous_day and resolved_at<start_day)),
 'plan_inquiries',jsonb_build_object('current',count(*) filter(where inquired_plan_id is not null and created_at>=start_day),'previous',count(*) filter(where inquired_plan_id is not null and created_at>=previous_day and created_at<start_day)),
 'daily_interest',(select jsonb_agg(jsonb_build_object('date',d::date,'count',(select count(*) from public.contact_requests r where r.coach_id=p_coach_id and private.pair_unblocked(r.student_id,r.coach_id) and r.created_at>=d and r.created_at<d+interval '1 day')) order by d) from generate_series(start_day,start_day+(p_range_days-1)*interval '1 day',interval '1 day') d))
 into result from public.contact_requests where coach_id=p_coach_id and private.pair_unblocked(student_id,coach_id);
 return result;
end $$;
revoke execute on function public.open_direct_conversation(uuid,uuid,text),public.reply_to_review(uuid,text),public.submit_coach_verification(uuid,text,text),public.get_mutual_blocks(),public.get_swipe_limits(text),public.record_swipe(uuid,text,text,text,uuid,text),public.undo_last_swipe(text),public.reset_passed_coaches(),public.get_coach_dashboard_metrics(uuid,integer) from public,anon,authenticated;
grant execute on function public.open_direct_conversation(uuid,uuid,text),public.reply_to_review(uuid,text),public.submit_coach_verification(uuid,text,text),public.get_mutual_blocks(),public.get_swipe_limits(text),public.record_swipe(uuid,text,text,text,uuid,text),public.undo_last_swipe(text),public.reset_passed_coaches(),public.get_coach_dashboard_metrics(uuid,integer) to authenticated;
-- Save is a single transaction so replacing the popular flag never exposes two winners.
create function public.save_plan(p_coach_id uuid,p_plan jsonb,p_plan_id uuid default null)
returns public.plans language plpgsql security definer set search_path='' as $$
declare result public.plans; popular boolean:=coalesce((p_plan->>'is_popular')::boolean,false);
begin
 if not private.owns_coach(p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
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
create function public.get_interested_students(p_coach_id uuid)
returns table(request_id uuid,student_id uuid,student_name text,student_avatar_path text,age integer,goals text[],level text,modality public.coaching_modality,budget_min numeric,budget_max numeric,currency_code text,is_super_interest boolean,inquired_plan_id uuid,inquired_plan_title text,student_goal text,status public.contact_request_status,created_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not private.owns_coach(p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
 return query select r.id,r.student_id,p.full_name::text,p.avatar_path,s.age,coalesce(s.goals,'{}'::text[]),coalesce(s.level,'beginner'),coalesce(s.modality,'hybrid'::public.coaching_modality),coalesce(s.budget_min,0),coalesce(s.budget_max,300),coalesce(s.currency_code,'BOB'),r.is_super_interest,r.inquired_plan_id,r.inquired_plan_title,r.student_goal,r.status,r.created_at
 from public.contact_requests r join public.profiles p on p.id=r.student_id left join public.student_profiles s on s.user_id=r.student_id
 where r.coach_id=p_coach_id and private.pair_unblocked(r.student_id,r.coach_id) order by r.created_at desc,r.id desc;
end $$;
revoke execute on function public.save_plan(uuid,jsonb,uuid),public.get_interested_students(uuid) from public,anon,authenticated;
grant execute on function public.save_plan(uuid,jsonb,uuid),public.get_interested_students(uuid) to authenticated;
-- Helpers were created in the initial migration: revoke their implicit PUBLIC grant too.
revoke execute on function private.is_listed_coach(uuid),private.owns_coach(uuid),private.dealt_with_coach(uuid),private.is_participant(uuid),private.can_see_profile(uuid) from public,anon,authenticated;
grant execute on function private.is_listed_coach(uuid),private.owns_coach(uuid),private.dealt_with_coach(uuid),private.is_participant(uuid),private.can_see_profile(uuid) to anon,authenticated;
