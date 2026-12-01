-- Proyecciones relacionales para los modelos JSON del contrato.
create function private.coach_gallery(p_coach uuid) returns jsonb
language sql stable set search_path='' as $$
  select coalesce(jsonb_agg(image_url order by sort_order,id),'[]') from public.coach_media where coach_id=p_coach
$$;

create function private.coach_certifications(p_coach uuid) returns jsonb
language sql stable set search_path='' as $$
  select coalesce(jsonb_agg(jsonb_build_object('name',name,'institution',institution,'year',year)
    order by sort_order,id),'[]') from public.coach_certifications where coach_id=p_coach
$$;

create function private.coach_verification(p_actor uuid,p_coach public.coaches) returns text
language sql stable set search_path='' as $$
  select coalesce((select v.status from public.coach_verifications v
    where v.coach_id=p_coach.id and p_actor=p_coach.profile_id),
    case when p_coach.is_verified then 'verified' else 'not_submitted' end)
$$;

create function private.coach_json(p_actor uuid,p_coach public.coaches) returns jsonb
language sql stable set search_path='' as $$
  select to_jsonb(p_coach) || jsonb_build_object(
    'name',p.full_name,'photos',private.coach_gallery(p_coach.id),
    'certifications',private.coach_certifications(p_coach.id),
    'verification_status',private.coach_verification(p_actor,p_coach),
    'rating',stats.rating,'reviews_count',stats.reviews_count,
    'distance_km',null,'recent_activity_score',1)
  from public.profiles p
  cross join lateral (
    select coalesce(round(avg(r.rating),1),0) rating,count(*) reviews_count
    from public.reviews r where r.coach_id=p_coach.id and not private.blocked_between(p_actor,r.student_id)
  ) stats
  where p.id=p_coach.profile_id
$$;

create function private.coach_profile_json(p_actor uuid,p_coach uuid) returns jsonb
language sql stable set search_path='' as $$
  select to_jsonb(c) || jsonb_build_object(
    'coach_id',c.id,'public_name',p.full_name,'avatar_url',p.avatar_path,'currency_code',coalesce(c.currency_code,'BOB'),
    'gallery',private.coach_gallery(c.id),'certifications',private.coach_certifications(c.id),
    'verification_status',private.coach_verification(p_actor,c))
  from public.coaches c join public.profiles p on p.id=c.profile_id
  where c.id=p_coach and private.can_read_coach(p_actor,c.id)
$$;

create function private.student_json(p_actor uuid,p_student uuid) returns jsonb
language sql stable set search_path='' as $$
  select to_jsonb(s) || jsonb_build_object('name',p.full_name)
  from public.student_profiles s join public.profiles p on p.id=s.user_id
  where s.user_id=p_student and private.can_read_student(p_actor,s.user_id)
$$;

create function private.request_json(p_request public.contact_requests) returns jsonb
language sql stable set search_path='' as $$
  select to_jsonb(p_request) || jsonb_build_object(
    'student_name',s.full_name,'student_avatar_path',s.avatar_path,'coach_name',p.full_name,
    'coach_avatar_path',p.avatar_path,'conversation_id',cv.id)
  from public.profiles s
  cross join public.coaches c join public.profiles p on p.id=c.profile_id
  left join public.conversations cv on cv.student_id=p_request.student_id and cv.coach_id=p_request.coach_id
  where s.id=p_request.student_id and c.id=p_request.coach_id
$$;

create function private.review_json(p_review public.reviews) returns jsonb
language sql stable set search_path='' as $$
  select to_jsonb(p_review) || jsonb_build_object('student_name',p.full_name)
  from public.profiles p where p.id=p_review.student_id
$$;

create function private.conversation_summary(p_actor uuid,p_conversation public.conversations) returns jsonb
language sql stable set search_path='' as $$
  select jsonb_build_object('conversation_id',p_conversation.id,'other_profile_id',p.id,
    'other_display_name',p.full_name,'other_avatar_path',p.avatar_path,
    'inquired_plan_id',p_conversation.inquired_plan_id,'inquired_plan_title',p_conversation.inquired_plan_title,
    'last_message',m.item,'unread_count',(select count(*) from public.messages
      where conversation_id=p_conversation.id and sender_id<>p_actor and read_at is null),
    'updated_at',coalesce(m.created_at,p_conversation.created_at))
  from public.coaches c join public.profiles p on
    p.id=case when p_actor=c.profile_id then p_conversation.student_id else c.profile_id end
  left join lateral (
    select to_jsonb(m) item,m.created_at from public.messages m
    where m.conversation_id=p_conversation.id order by m.created_at desc,m.id desc limit 1
  ) m on true
  where c.id=p_conversation.coach_id
$$;
