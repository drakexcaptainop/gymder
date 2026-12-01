create function private.connections_rpc(p_actor uuid,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
  coach uuid := (p->>'coach_id')::uuid;
  request_id uuid := (p->>'request_id')::uuid;
  session_id_in text := p->>'session_id';
  swipe_type text := p->>'type';
  contact public.contact_requests;
  swipe public.swipes;
  favorite record;
  result jsonb;
begin
  case p_route
  when 'favorites/addFavorite' then
    perform private.save_favorite(p_actor,coach,null,null,null);
  when 'favorites/removeFavorite' then
    perform 1 from public.profiles where id=p_actor for update;
    delete from public.favorites where profile_id=p_actor and coach_id=coach;
    -- El deshacer de un swipe anterior no debe quitar un favorito agregado después.
    update public.swipes set created_favorite=false where student_id=p_actor and coach_id=coach and created_favorite;
  when 'favorites/isFavorite' then
    return to_jsonb(exists(select 1 from public.favorites where profile_id=p_actor and coach_id=coach
      and private.pair_unblocked(p_actor,coach)));
  when 'favorites/getFavoriteCoaches' then
    return (select coalesce(jsonb_agg(private.coach_json(p_actor,c) order by f.created_at desc,c.id desc),'[]')
      from public.favorites f join public.coaches c on c.id=f.coach_id
      where f.profile_id=p_actor and private.can_read_coach(p_actor,c.id));
  when 'contact-requests/createRequest' then
    perform private.require_listed(p_actor,coach);
    perform 1 from public.profiles where id=p_actor for update;
    insert into public.contact_requests(student_id,coach_id,message,inquired_plan_id,inquired_plan_title,student_goal)
    values(p_actor,coach,p->>'message',(p->>'inquired_plan_id')::uuid,p->>'inquired_plan_title',p->>'student_goal')
    returning * into contact;
    return private.request_json(contact);
  when 'contact-requests/getStudentRequests','contact-requests/getCoachRequests' then
    if p_route='contact-requests/getCoachRequests' then perform private.require_coach(p_actor,coach); end if;
    return (select coalesce(jsonb_agg(private.request_json(r) order by r.created_at desc,r.id desc),'[]')
      from public.contact_requests r where private.pair_unblocked(r.student_id,r.coach_id) and
      case when p_route='contact-requests/getStudentRequests' then r.student_id=p_actor else r.coach_id=coach end);
  when 'contact-requests/resolveRequest','contact-requests/cancelRequest' then
    if p_route='contact-requests/resolveRequest' then
      perform private.require_coach(p_actor,coach);
      if p->>'status' is null or p->>'status' not in ('accepted','declined') then
        raise exception using errcode='22023',message='invalid_arguments';
      end if;
      select * into contact from public.contact_requests where id=request_id and coach_id=coach for update;
    else
      select * into contact from public.contact_requests where id=request_id and student_id=p_actor for update;
    end if;
    if not found or contact.status<>'pending' then
      raise exception using errcode='P0001',message='request_not_pending';
    end if;
    if not private.pair_unblocked(contact.student_id,contact.coach_id) then
      raise exception using errcode='P0001',message='blocked_pair';
    end if;
    update public.contact_requests set status=
      case when p_route='contact-requests/cancelRequest' then 'cancelled'::public.contact_request_status
        else (p->>'status')::public.contact_request_status end
      where id=request_id returning * into contact;
    return private.request_json(contact);
  when 'contact-requests/deleteRequestsForCoach' then
    perform private.require_coach(p_actor,coach);
    delete from public.contact_requests r where r.coach_id=coach and private.pair_unblocked(r.student_id,coach);
  when 'swipes/recordSwipe' then
    perform private.validate_session(session_id_in);
    if swipe_type not in ('favorite','pass') or swipe_type is null then
      raise exception using errcode='22023',message='invalid_swipe';
    end if;
    perform private.require_listed(p_actor,coach);
    perform 1 from public.profiles where id=p_actor for update;
    if private.owns_coach(p_actor,coach) then
      raise exception using errcode='P0001',message='invalid_contact_participants';
    end if;
    if swipe_type='favorite' then
      select * into favorite from private.save_favorite(p_actor,coach,p->>'message',(p->>'inquired_plan_id')::uuid,p->>'inquired_plan_title');
      select * into contact from public.contact_requests where id=favorite.contact_id;
      insert into public.swipes(student_id,coach_id,type,session_id,created_favorite,created_contact_request_id)
        values(p_actor,coach,swipe_type,session_id_in,favorite.favorite_created,favorite.request_created) returning * into swipe;
    else
      insert into public.swipes(student_id,coach_id,type,session_id) values(p_actor,coach,swipe_type,session_id_in)
        returning * into swipe;
    end if;
    return jsonb_build_object('swipe',to_jsonb(swipe),'contact_request',private.request_json(contact),
      'is_match',coalesce(contact.status='accepted',false),'limits',public.get_swipe_limits(p_actor,session_id_in));
  when 'swipes/undoLastSwipe' then
    return to_jsonb(public.undo_last_swipe(p_actor,session_id_in));
  when 'swipes/getSwipeLimits' then
    return public.get_swipe_limits(p_actor,session_id_in);
  when 'swipes/getSessionSwipes' then
    perform private.validate_session(session_id_in);
    return (select coalesce(jsonb_agg(to_jsonb(s) order by created_at,id),'[]') from public.swipes s
      where student_id=p_actor and session_id=session_id_in and private.pair_unblocked(p_actor,coach_id));
  when 'swipes/getSeenCoachIds' then
    perform private.validate_session(session_id_in);
    return (select coalesce(jsonb_agg(distinct coach_id order by coach_id),'[]') from public.swipes
      where student_id=p_actor and (session_id=session_id_in or type='favorite') and private.pair_unblocked(p_actor,coach_id));
  when 'swipes/getPassedCoaches' then
    with latest as (
      select distinct on (coach_id) coach_id,type,created_at,id from public.swipes
      where student_id=p_actor order by coach_id,created_at desc,id desc
    )
    select jsonb_agg(private.coach_json(p_actor,c) order by s.created_at desc,s.id desc) into result
      from latest s join public.coaches c on c.id=s.coach_id where s.type='pass' and private.is_listed_coach(p_actor,c.id);
    return coalesce(result,'[]');
  when 'swipes/resetPassedCoaches' then
    perform private.validate_session(session_id_in);
    perform public.reset_passed_coaches(p_actor);
  else
    raise exception using errcode='P0002',message='route_not_found';
  end case;
  return null;
end $$;
