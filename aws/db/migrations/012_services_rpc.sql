create function private.moderation_rpc(p_actor uuid,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
  target uuid := (coalesce(p->>'blocked_user_id',p->>'target_user_id',p->>'target_id'))::uuid;
  target_type_in text := p->>'target_type';
  user_a uuid := (p->>'user_a')::uuid;
  user_b uuid := (p->>'user_b')::uuid;
  report public.moderation_reports;
begin
  case p_route
  when 'moderation/reportContent' then
    perform private.require_report_target(p_actor,target,target_type_in);
    insert into public.moderation_reports(reporter_id,target_id,target_type,reason,details)
      values(p_actor,target,target_type_in,p->>'reason',p->>'details') returning * into report;
    return to_jsonb(report);
  when 'moderation/getReportsByUser' then
    return (select coalesce(jsonb_agg(to_jsonb(r) order by created_at desc,id desc),'[]') from public.moderation_reports r
      where reporter_id=p_actor);
  when 'moderation/getBlockedUserIds' then
    return (select coalesce(jsonb_agg(blocked_id order by blocked_id),'[]') from public.blocked_users where blocker_id=p_actor);
  when 'moderation/getMutuallyBlockedUserIds' then
    return (select coalesce(jsonb_agg(id order by id),'[]') from (
      select blocked_id as id from public.blocked_users where blocker_id=p_actor
      union select blocker_id from public.blocked_users where blocked_id=p_actor
    ) targets);
  when 'moderation/isBlockedBetween' then
    user_a := private.normalize_block_target(p_actor,user_a);
    user_b := private.normalize_block_target(p_actor,user_b);
    if p_actor is distinct from user_a and p_actor is distinct from user_b then
      raise exception using errcode='P0001',message='actor_mismatch';
    end if;
    return to_jsonb(private.blocked_between(user_a,user_b));
  else
    target := private.normalize_block_target(p_actor,target);
  end case;

  case p_route
  when 'moderation/blockUser','moderation/unblockUser' then
    if p_actor=target then raise exception using errcode='22023',message='invalid_block_target'; end if;
    if p_route='moderation/blockUser' then
      if not exists(select 1 from public.profiles where id=target) then
        raise exception using errcode='P0001',message='profile_not_found';
      end if;
      insert into public.blocked_users(blocker_id,blocked_id) values(p_actor,target) on conflict do nothing;
    else
      delete from public.blocked_users where blocker_id=p_actor and blocked_id=target;
    end if;
  when 'moderation/isBlocked' then
    return to_jsonb(exists(select 1 from public.blocked_users where blocker_id=p_actor and blocked_id=target));
  else
    raise exception using errcode='P0002',message='route_not_found';
  end case;
  return null;
end $$;

create function private.consent_rpc(p_actor uuid,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare consent public.user_consents;
begin
  case p_route
  when 'consent/getConsent','consent/canShowPersonalizedAds' then
    select * into consent from public.user_consents where user_id=p_actor;
    if p_route='consent/canShowPersonalizedAds' then
      return to_jsonb(coalesce(consent.personalized_ads_accepted and consent.tracking_status='authorized',false));
    end if;
    return coalesce(to_jsonb(consent),jsonb_build_object('user_id',p_actor,'data_processing_accepted',false,
      'personalized_ads_accepted',false,'tracking_status','not_determined','policy_version','','updated_at',now()));
  when 'consent/updateConsent' then
    insert into public.user_consents(user_id,data_processing_accepted,personalized_ads_accepted,tracking_status,policy_version)
    values(p_actor,coalesce((p->>'data_processing_accepted')::boolean,false),
      coalesce((p->>'personalized_ads_accepted')::boolean,false),coalesce(p->>'tracking_status','not_determined'),
      coalesce(p->>'policy_version',''))
    on conflict(user_id) do update set
      data_processing_accepted=coalesce((p->>'data_processing_accepted')::boolean,user_consents.data_processing_accepted),
      personalized_ads_accepted=coalesce((p->>'personalized_ads_accepted')::boolean,user_consents.personalized_ads_accepted),
      tracking_status=coalesce(p->>'tracking_status',user_consents.tracking_status),
      policy_version=coalesce(p->>'policy_version',user_consents.policy_version)
    returning * into consent;
    return to_jsonb(consent);
  when 'consent/clearConsent' then
    delete from public.user_consents where user_id=p_actor;
    return null;
  else
    raise exception using errcode='P0002',message='route_not_found';
  end case;
end $$;

create function private.events_rpc(p_actor uuid,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
  coach uuid := (p->>'coach_id')::uuid;
  ad uuid := (p->>'ad_id')::uuid;
  token_in text := p->>'token';
begin
  case p_route
  when 'ads/getActiveAds' then
    return (select coalesce(jsonb_agg(to_jsonb(a) order by a.id),'[]') from public.ads a where private.ad_active(a));
  when 'ads/trackEvent' then
    if not exists(select 1 from public.ads a where a.id=ad) then raise exception using errcode='P0001',message='ad_not_found'; end if;
    insert into public.ad_events(ad_id,profile_id,event_type,viewed_seconds,feed_position)
      values(ad,case when p->>'profile_id' is not null then p_actor end,(p->>'type')::public.ad_event_type,
        (p->>'viewed_seconds')::integer,(p->>'feed_position')::integer);
  when 'analytics/track' then
    insert into public.analytics_events(user_id,name,properties)
      values(case when p->>'user_id' is not null then p_actor end,p->>'name',coalesce(p->'properties','{}'));
  when 'analytics/getTrackedEvents' then
    return (select coalesce(jsonb_agg(to_jsonb(e) order by created_at,id),'[]') from public.analytics_events e where user_id=p_actor);
  when 'coach-analytics/recordProfileView' then
    perform private.require_listed(p_actor,coach);
    insert into public.coach_profile_views(coach_id,viewer_id) values(coach,case when p->>'viewer_id' is not null then p_actor end);
  when 'coach-analytics/getDashboardMetrics' then
    return public.get_coach_dashboard_metrics(p_actor,coach,(p->>'range')::integer);
  when 'push/registerToken' then
    insert into public.device_push_tokens(user_id,token,platform) values(p_actor,token_in,p->>'platform')
      on conflict(user_id,token) do update set platform=excluded.platform;
  when 'push/unregisterToken' then
    delete from public.device_push_tokens where user_id=p_actor and token=token_in;
  when 'push/getRegisteredToken' then
    return (select to_jsonb(token) from public.device_push_tokens where user_id=p_actor order by updated_at desc,token limit 1);
  else
    raise exception using errcode='P0002',message='route_not_found';
  end case;
  return null;
end $$;

create function private.account_rpc(p_actor uuid,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' as $$
begin
  case p_route
  when 'account/getProfile' then
    return (select jsonb_build_object('id',id,'name',full_name,'role',role,'created_at',created_at,
      'onboarding_completed',case when role='coach' then onboarding_coach else onboarding_student end)
      from public.profiles where id=p_actor);
  when 'account/setRole' then
    update public.profiles set role=(p->>'role')::public.profile_role where id=p_actor;
  when 'account/markOnboardingCompleted' then
    update public.profiles set onboarding_coach=onboarding_coach or role='coach',
      onboarding_student=onboarding_student or role='student' where id=p_actor;
  else
    raise exception using errcode='P0002',message='route_not_found';
  end case;
  return null;
end $$;

create function private.media_rpc(p_actor uuid,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare owner uuid := (p->>'owner')::uuid;
begin
  case p_route
  when 'media/presignAuth' then
    perform private.require_coach(p_actor,owner);
    insert into private.gallery_owners(coach_id,profile_id) values(owner,p_actor) on conflict do nothing;
  when 'media/deleteAuth' then
    if not private.owns_coach(p_actor,owner) and not exists(
      select 1 from private.gallery_owners where coach_id=owner and profile_id=p_actor
    ) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
  when 'media/readAuth' then
    return to_jsonb(private.can_read_chat_media(p_actor,owner,p->>'reference'));
  when 'media/profileAuth' then
    null;
  else
    raise exception using errcode='P0002',message='route_not_found';
  end case;
  return null;
end $$;
