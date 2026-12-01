create function private.blocked_between(a uuid, b uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists(select 1 from public.blocked_users where (blocker_id=a and blocked_id=b) or (blocker_id=b and blocked_id=a));
$$;

create function private.pair_unblocked(student uuid, coach uuid) returns boolean
language sql stable set search_path = '' as $$
  select coalesce((select not private.blocked_between(student, c.profile_id) from public.coaches c where c.id=coach),false);
$$;

create function private.is_participant(p_actor uuid, target_conversation uuid)
returns boolean language sql stable set search_path = '' as $$
 select exists(select 1 from public.conversations cv join public.coaches c on c.id=cv.coach_id
   where cv.id=target_conversation and (select p_actor) in (cv.student_id,c.profile_id)
   and not private.blocked_between(cv.student_id,c.profile_id));
$$;

create function private.is_listed_coach(p_actor uuid, target_coach uuid)
returns boolean language sql stable set search_path = '' as $$
 select exists(select 1 from public.coaches c join public.profiles p on p.id=c.profile_id
   where c.id=target_coach and c.status='active' and c.visible and not c.is_paused and p.role='coach'
     and not private.blocked_between((select p_actor),c.profile_id));
$$;

create function private.can_read_student(p_actor uuid,p_student uuid) returns boolean language sql stable set search_path='' as $$
 select p_student=p_actor or exists(select 1 from public.contact_requests r join public.coaches c on c.id=r.coach_id
 where r.student_id=p_student and c.profile_id=p_actor and not private.blocked_between(p_student,c.profile_id));
$$;

create function private.notification_unblocked(p_request uuid,p_review uuid) returns boolean language sql stable set search_path='' as $$
 select case when p_request is not null then coalesce((select private.pair_unblocked(student_id,coach_id) from public.contact_requests where id=p_request),false)
 else coalesce((select private.pair_unblocked(student_id,coach_id) from public.reviews where id=p_review),false) end;
$$;

create or replace function public.check_contact_request_participants() returns trigger language plpgsql set search_path = '' as $$
begin
 if new.student_id = (select profile_id from public.coaches where id=new.coach_id) or not exists(select 1 from public.profiles where id=new.student_id)
    or not exists(select 1 from public.coaches where id=new.coach_id and status='active') then
   raise exception using errcode='P0001',message='invalid_contact_participants';
 end if;
 if not private.pair_unblocked(new.student_id,new.coach_id) then raise exception using errcode='P0001',message='blocked_pair'; end if;
 if new.inquired_plan_id is not null and not exists(select 1 from public.plans where id=new.inquired_plan_id and coach_id=new.coach_id) then
   raise exception using errcode='23514',message='invalid_inquired_plan';
 end if;
 return new;
end $$;

create or replace function public.check_favorite_is_student() returns trigger language plpgsql set search_path = '' as $$
begin
 if not exists(select 1 from public.profiles where id=new.profile_id) then raise exception using errcode='P0001',message='profile_not_found'; end if;
 return new;
end $$;

create function private.reject_message_image_change() returns trigger language plpgsql set search_path='' as $$
begin if new.image_url is distinct from old.image_url then raise exception 'Messages are immutable'; end if; return new; end $$;
create trigger message_image_immutable before update on public.messages for each row execute function private.reject_message_image_change();

create or replace function public.open_conversation_on_accept() returns trigger language plpgsql set search_path='' as $$
begin
 if not private.pair_unblocked(new.student_id,new.coach_id) then raise exception using errcode='P0001',message='blocked_pair'; end if;
 insert into public.conversations(student_id,coach_id,origin,inquired_plan_id,inquired_plan_title)
 values(new.student_id,new.coach_id,'match',new.inquired_plan_id,new.inquired_plan_title)
 on conflict(student_id,coach_id) do nothing;
 return null;
end $$;

create function private.set_request_resolution() returns trigger language plpgsql set search_path='' as $$
begin
 if new.status is distinct from old.status then
   if new.status='pending' then new.resolved_at:=null; else new.resolved_at:=now(); end if;
 end if;
 return new;
end $$;
create trigger contact_request_resolution_time before update of status on public.contact_requests for each row execute function private.set_request_resolution();

create function private.enforce_gallery_limit() returns trigger language plpgsql set search_path='' as $$
begin
 perform 1 from public.coaches where id=new.coach_id for update;
 if (select count(*) from public.coach_media where coach_id=new.coach_id and id<>new.id)>=6 then
  raise exception using errcode='P0001',message='gallery_limit_reached';
 end if;
 return new;
end $$;
create trigger coach_media_limit before insert or update of coach_id on public.coach_media for each row execute function private.enforce_gallery_limit();
