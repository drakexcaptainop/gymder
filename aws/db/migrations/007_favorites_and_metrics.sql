create function private.validate_session(p_session text) returns void
language plpgsql set search_path='' as $$
begin
  if nullif(btrim(p_session),'') is null then
    raise exception using errcode='22023',message='invalid_session';
  end if;
end $$;

create function private.save_favorite(
  p_actor uuid,p_coach uuid,p_message text,p_plan uuid,p_title text,
  out favorite_created boolean,out request_created uuid,out contact_id uuid,out matched boolean
) language plpgsql set search_path='' as $$
declare request public.contact_requests;
begin
  perform private.require_listed(p_actor,p_coach);
  perform 1 from public.profiles where id=p_actor for update;
  if private.owns_coach(p_actor,p_coach) then
    raise exception using errcode='P0001',message='invalid_contact_participants';
  end if;
  insert into public.favorites(profile_id,coach_id) values(p_actor,p_coach) on conflict do nothing;
  favorite_created := found;
  select * into request from public.contact_requests
    where student_id=p_actor and coach_id=p_coach and status in ('pending','accepted')
    order by (status='accepted') desc,created_at desc,id desc limit 1;
  if not found then
    insert into public.contact_requests(student_id,coach_id,message,inquired_plan_id,inquired_plan_title)
    values(p_actor,p_coach,p_message,p_plan,p_title) returning * into request;
    request_created := request.id;
  end if;
  contact_id := request.id;
  matched := request.status='accepted';
end $$;

create function public.get_swipe_limits(p_actor uuid,p_session text) returns jsonb
language plpgsql stable set search_path='' as $$
declare undone boolean;
begin
  perform private.validate_session(p_session);
  undone := exists(select 1 from private.swipe_undos where student_id=p_actor and session_id=p_session);
  return jsonb_build_object('undos_used_in_session',undone::integer,
    'has_undoable_swipe',not undone and exists(select 1 from public.swipes
      where student_id=p_actor and session_id=p_session and private.pair_unblocked(p_actor,coach_id)));
end $$;

create function public.get_coach_dashboard_metrics(p_actor uuid,p_coach uuid,p_days integer) returns jsonb
language plpgsql stable set search_path='' set timezone='UTC' as $$
declare current_start timestamptz; previous_start timestamptz; next_day timestamptz; result jsonb;
begin
  perform private.require_coach(p_actor,p_coach);
  if p_days is null or p_days not in (7,30,90) then
    raise exception using errcode='22023',message='invalid_dashboard_range';
  end if;
  current_start := date_trunc('day',now())-(p_days-1)*interval '1 day';
  previous_start := current_start-p_days*interval '1 day';
  next_day := date_trunc('day',now())+interval '1 day';
  with views as (
    select count(*) filter(where created_at>=current_start) as current,
      count(*) filter(where created_at<current_start) as previous
    from public.coach_profile_views where coach_id=p_coach and created_at>=previous_start and created_at<next_day
      and (viewer_id is null or private.pair_unblocked(viewer_id,p_coach))
  ), favorites as (
    select date_trunc('day',created_at) as date, count(*) as total
    from public.favorites where coach_id=p_coach and created_at>=previous_start and created_at<next_day
      and private.pair_unblocked(profile_id,p_coach) group by 1
  ), favorite_totals as (
    select coalesce(sum(total) filter(where date>=current_start),0) as current,
      coalesce(sum(total) filter(where date<current_start),0) as previous from favorites
  ), matches as (
    select count(*) filter(where resolved_at>=current_start) as current,
      count(*) filter(where resolved_at<current_start) as previous
    from public.contact_requests where coach_id=p_coach and status='accepted'
      and resolved_at>=previous_start and resolved_at<next_day and private.pair_unblocked(student_id,p_coach)
  ), inquiries as (
    select count(*) filter(where created_at>=current_start) as current,
      count(*) filter(where created_at<current_start) as previous
    from public.contact_requests where coach_id=p_coach and created_at>=previous_start and created_at<next_day
      and (inquired_plan_id is not null or inquired_plan_title is not null)
      and private.pair_unblocked(student_id,p_coach)
  )
  select jsonb_build_object(
    'profile_views',(select to_jsonb(views) from views),
    'favorites_received',(select to_jsonb(favorite_totals) from favorite_totals),
    'matches',(select to_jsonb(matches) from matches),
    'plan_inquiries',(select to_jsonb(inquiries) from inquiries),
    'daily_favorites',(select jsonb_agg(jsonb_build_object('date',days.day,'count',coalesce(f.total,0)) order by days.day)
      from generate_series(current_start,next_day-interval '1 day',interval '1 day') days(day)
      left join favorites f on f.date=days.day)
  ) into result;
  return result;
end $$;
