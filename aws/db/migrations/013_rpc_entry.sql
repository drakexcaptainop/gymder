-- Único punto de entrada al SQL de las rutas. Los parámetros de identidad
-- proceden del token, separados del JSON que controla el cliente.
create function private.rpc(p_actor uuid,p_name text,p_role text,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' set timezone='UTC' as $$
declare
  response jsonb;
  identity_key text;
  err_code text;
  err_message text;
  err_constraint text;
begin
  if p_route='account/deleteAccount' then
    if p_actor is null then raise exception using errcode='P0001',message='authentication_required'; end if;
    return jsonb_build_object('data',private.begin_delete_account(p_actor));
  end if;

  if p_actor is not null then
    perform private.provision_profile(p_actor,p_name,p_role);
    perform private.require_profile(p_actor);
  elsif p_route not in (
    'coaches/getDiscoveryCoaches','coaches/getCoachById','coaches/getCoachesBySpecialty',
    'coach-profile/getCoachProfile','plans/getCoachPlans','plans/getPlanById','reviews/getCoachReviews',
    'ads/getActiveAds','ads/trackEvent','analytics/track','coach-analytics/recordProfileView'
  ) then
    raise exception using errcode='P0001',message='authentication_required';
  end if;

  identity_key := case p_route
    when 'coach-profile/ensureCoachProfile' then 'profile_id'
    when 'chat/getConversationSummaries' then 'profile_id'
    when 'chat/sendMessage' then 'sender_id'
    when 'chat/getConversation' then 'reader_id'
    when 'chat/getMessages' then 'reader_id'
    when 'chat/watchMessages' then 'reader_id'
    when 'chat/markMessagesAsRead' then 'reader_id'
    when 'analytics/track' then 'user_id'
    when 'ads/trackEvent' then 'profile_id'
    when 'coach-analytics/recordProfileView' then 'viewer_id'
    when 'moderation/reportContent' then 'reporter_id'
    when 'moderation/getReportsByUser' then 'reporter_id'
    when 'moderation/getMutuallyBlockedUserIds' then 'user_id'
    else case
      when p_route like 'consent/%' or p_route like 'push/%' then 'user_id'
      when p_route like 'notifications/%' then 'recipient_id'
      when p_route like 'moderation/%' then 'blocker_id'
      when p_route like 'favorites/%' or p_route like 'swipes/%' or p_route in (
        'chat/getConversations','chat/openDirectConversation','reviews/createReview',
        'contact-requests/createRequest','contact-requests/getStudentRequests'
      ) then 'student_id'
    end
  end;
  if (p->>identity_key is not null and (p->>identity_key)::uuid is distinct from p_actor)
    or (p_route='student-profile/updateStudentProfile' and (p#>>'{profile,user_id}')::uuid is distinct from p_actor)
    or (p_route='coach-profile/updateCoachProfile' and (p#>>'{profile,profile_id}')::uuid is distinct from p_actor)
  then
    raise exception using errcode='P0001',message='actor_mismatch';
  end if;

  response := case split_part(p_route,'/',1)
    when 'coaches' then private.catalog_rpc(p_actor,p_route,p)
    when 'coach-profile' then private.catalog_rpc(p_actor,p_route,p)
    when 'student-profile' then private.catalog_rpc(p_actor,p_route,p)
    when 'plans' then private.plans_rpc(p_actor,p_route,p)
    when 'contact-requests' then private.connections_rpc(p_actor,p_route,p)
    when 'favorites' then private.connections_rpc(p_actor,p_route,p)
    when 'swipes' then private.connections_rpc(p_actor,p_route,p)
    when 'chat' then private.chat_rpc(p_actor,p_route,p)
    when 'reviews' then private.reviews_notifications_rpc(p_actor,p_route,p)
    when 'notifications' then private.reviews_notifications_rpc(p_actor,p_route,p)
    when 'quick-replies' then private.quick_replies_rpc(p_actor,p_route,p)
    when 'moderation' then private.moderation_rpc(p_actor,p_route,p)
    when 'consent' then private.consent_rpc(p_actor,p_route,p)
    when 'account' then private.account_rpc(p_actor,p_route,p)
    when 'media' then private.media_rpc(p_actor,p_route,p)
    else private.events_rpc(p_actor,p_route,p)
  end;
  return jsonb_build_object('data',response);
exception when others then
  get stacked diagnostics err_code=returned_sqlstate, err_message=message_text, err_constraint=constraint_name;
  -- Mensajes arbitrarios pueden contener datos privados. Devuelve solo detalles conocidos.
  return jsonb_build_object('db_error',jsonb_build_object('code',err_code,'message',
    case when err_message ~ '^[a-z][a-z0-9_]{1,80}$' then err_message end,'constraint',nullif(err_constraint,'')));
end $$;
