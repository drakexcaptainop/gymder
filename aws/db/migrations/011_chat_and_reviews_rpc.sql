create function private.chat_rpc(p_actor uuid,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
  coach uuid := (p->>'coach_id')::uuid;
  student uuid := (p->>'student_id')::uuid;
  conversation uuid := (p->>'conversation_id')::uuid;
  image text := p->>'image_url';
  saved public.messages;
  affected integer;
begin
  case p_route
  when 'chat/getConversations' then
    return (select coalesce(jsonb_agg(to_jsonb(cv) order by created_at desc,id desc),'[]')
      from public.conversations cv where cv.student_id=p_actor and private.pair_unblocked(cv.student_id,cv.coach_id));
  when 'chat/getConversation' then
    return (select to_jsonb(cv) from public.conversations cv where cv.id=conversation and private.is_participant(p_actor,cv.id));
  when 'chat/findConversationBetween' then
    return (select to_jsonb(cv) from public.conversations cv where cv.student_id=student and cv.coach_id=coach
      and private.is_participant(p_actor,cv.id));
  when 'chat/openDirectConversation' then
    return to_jsonb(public.open_direct_conversation(p_actor,coach,(p->>'inquired_plan_id')::uuid,p->>'inquired_plan_title'));
  when 'chat/getConversationSummaries' then
    return (select coalesce(jsonb_agg(summary order by summary->>'updated_at' desc,id desc),'[]')
      from (select cv.id,private.conversation_summary(p_actor,cv) summary from public.conversations cv
        where private.is_participant(p_actor,cv.id)) summaries);
  when 'chat/getMessages','chat/watchMessages' then
    perform private.require_conversation(p_actor,conversation);
    return (select coalesce(jsonb_agg(to_jsonb(m) order by created_at,id),'[]') from public.messages m where conversation_id=conversation);
  when 'chat/sendMessage' then
    perform private.require_conversation(p_actor,conversation);
    if image is not null and (image not like 'storage://chat-media/%'
       or not private.own_media_path(p_actor,'chat',substr(image,length('storage://chat-media/')+1))) then
      raise exception using errcode='22023',message='invalid_document_path';
    end if;
    insert into public.messages(conversation_id,sender_id,body,image_url)
      values(conversation,p_actor,coalesce(p->>'text',''),image) returning * into saved;
    return to_jsonb(saved);
  when 'chat/markMessagesAsRead' then
    perform private.require_conversation(p_actor,conversation);
    update public.messages set read_at=now() where conversation_id=conversation and sender_id<>p_actor and read_at is null;
    get diagnostics affected = row_count;
    return to_jsonb(affected);
  when 'chat/deleteConversationsForCoach' then
    perform private.require_coach(p_actor,coach);
    delete from public.conversations cv where cv.coach_id=coach and private.pair_unblocked(cv.student_id,cv.coach_id);
    return null;
  else
    raise exception using errcode='P0002',message='route_not_found';
  end case;
end $$;

create function private.reviews_notifications_rpc(p_actor uuid,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
  coach uuid := (p->>'coach_id')::uuid;
  target uuid := (p->>'notification_id')::uuid;
  saved public.reviews;
begin
  case p_route
  when 'reviews/getCoachReviews' then
    return (select coalesce(jsonb_agg(private.review_json(r) order by created_at desc,id desc),'[]')
      from public.reviews r where r.coach_id=coach
        and (private.is_listed_coach(p_actor,coach) or private.owns_coach(p_actor,coach) or r.student_id=p_actor)
        and private.pair_unblocked(p_actor,coach) and not private.blocked_between(p_actor,r.student_id));
  when 'reviews/createReview' then
    if exists(select 1 from public.coaches where id=coach) and not private.pair_unblocked(p_actor,coach) then
      raise exception using errcode='P0001',message='blocked_pair';
    end if;
    insert into public.reviews(coach_id,student_id,rating,comment)
      values(coach,p_actor,(p->>'rating')::smallint,p->>'comment') returning * into saved;
    return private.review_json(saved);
  when 'reviews/replyToReview' then
    saved := public.reply_to_review(p_actor,(p->>'review_id')::uuid,coach,p->>'reply');
    return private.review_json(saved);
  when 'notifications/getNotifications' then
    return (select coalesce(jsonb_agg(to_jsonb(n) order by created_at desc,id desc),'[]')
      from public.notifications n where recipient_id=p_actor and private.notification_unblocked(contact_request_id,review_id));
  when 'notifications/getUnreadCount' then
    return (select to_jsonb(count(*)) from public.notifications where recipient_id=p_actor and read_at is null
      and private.notification_unblocked(contact_request_id,review_id));
  when 'notifications/markAsRead' then
    update public.notifications set read_at=now() where recipient_id=p_actor and id=target and read_at is null
      and private.notification_unblocked(contact_request_id,review_id);
    if not found and not exists(select 1 from public.notifications where id=target and recipient_id=p_actor
       and private.notification_unblocked(contact_request_id,review_id)) then
      raise exception using errcode='P0001',message='notification_not_found';
    end if;
    return null;
  else
    raise exception using errcode='P0002',message='route_not_found';
  end case;
end $$;

create function private.quick_replies_rpc(p_actor uuid,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
  coach uuid := (p->>'coach_id')::uuid;
  template uuid := (p->>'template_id')::uuid;
  saved public.coach_quick_replies;
begin
  perform private.require_coach(p_actor,coach);
  case p_route
  when 'quick-replies/getTemplates' then
    return (select coalesce(jsonb_agg(to_jsonb(x) order by sort_order,created_at,id),'[]')
      from public.coach_quick_replies x where coach_id=coach);
  when 'quick-replies/createTemplate' then
    perform 1 from public.coaches where id=coach for update;
    insert into public.coach_quick_replies(coach_id,title,body,sort_order)
      values(coach,btrim(p->>'title'),btrim(p->>'body'),
        (select coalesce(max(sort_order)+1,0) from public.coach_quick_replies where coach_id=coach))
      returning * into saved;
    return to_jsonb(saved);
  when 'quick-replies/updateTemplate' then
    update public.coach_quick_replies set title=btrim(p->>'title'),body=btrim(p->>'body')
      where id=template and coach_id=coach returning * into saved;
    if not found then raise exception using errcode='P0001',message='template_not_found'; end if;
    return to_jsonb(saved);
  when 'quick-replies/deleteTemplate' then
    delete from public.coach_quick_replies where id=template and coach_id=coach;
    if not found then raise exception using errcode='P0001',message='template_not_found'; end if;
  when 'quick-replies/deleteAllTemplates' then
    delete from public.coach_quick_replies where coach_id=coach;
  else
    raise exception using errcode='P0002',message='route_not_found';
  end case;
  return null;
end $$;
