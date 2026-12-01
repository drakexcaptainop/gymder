-- Definer helpers inspect both sides of a block without exposing block records.
create function private.blocked_between(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.blocked_users where (blocker_id=a and blocked_id=b) or (blocker_id=b and blocked_id=a));
$$;
create function private.coach_unblocked(target uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select not private.blocked_between((select auth.uid()), c.profile_id) from public.coaches c where c.id=target),false);
$$;
create function private.pair_unblocked(student uuid, coach uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select not private.blocked_between(student, c.profile_id) from public.coaches c where c.id=coach),false);
$$;
revoke execute on function private.blocked_between(uuid,uuid), private.coach_unblocked(uuid), private.pair_unblocked(uuid,uuid) from public, anon, authenticated;
grant execute on function private.coach_unblocked(uuid), private.pair_unblocked(uuid,uuid) to anon, authenticated;
create or replace function private.is_participant(target_conversation uuid)
returns boolean language sql stable security definer set search_path = '' as $$
 select exists(select 1 from public.conversations cv join public.coaches c on c.id=cv.coach_id
   where cv.id=target_conversation and (select auth.uid()) in (cv.student_id,c.profile_id)
   and not private.blocked_between(cv.student_id,c.profile_id));
$$;
create or replace function private.is_listed_coach(target_coach uuid)
returns boolean language sql stable security definer set search_path = '' as $$
 select exists(select 1 from public.coaches c join public.profiles p on p.id=c.profile_id
   where c.id=target_coach and c.status='active' and c.visible and not c.is_paused and p.role='coach'
     and not private.blocked_between((select auth.uid()),c.profile_id));
$$;
create policy no_blocked_profiles on public.profiles as restrictive for select to anon, authenticated
 using (not private.blocked_between((select auth.uid()),id));
-- A policy invokes the helper directly, so its boolean result must be executable.
grant execute on function private.blocked_between(uuid,uuid) to anon, authenticated;
create policy no_blocked_coaches on public.coaches as restrictive for select to anon, authenticated using (private.coach_unblocked(id));
create policy no_blocked_plans on public.plans as restrictive for select to anon, authenticated using (private.coach_unblocked(coach_id));
create policy no_blocked_media on public.coach_media as restrictive for select to anon, authenticated using (private.coach_unblocked(coach_id));
create policy no_blocked_favorites on public.favorites as restrictive for all to authenticated using (private.coach_unblocked(coach_id)) with check (private.coach_unblocked(coach_id));
create policy no_blocked_requests on public.contact_requests as restrictive for all to authenticated
 using (private.pair_unblocked(student_id,coach_id))
 with check (private.pair_unblocked(student_id,coach_id));
create policy no_blocked_conversations on public.conversations as restrictive for select to authenticated
 using (private.pair_unblocked(student_id,coach_id));
create policy no_blocked_reviews on public.reviews as restrictive for all to anon, authenticated
 using (private.coach_unblocked(coach_id) and not private.blocked_between((select auth.uid()),student_id))
 with check (private.coach_unblocked(coach_id) and not private.blocked_between((select auth.uid()),student_id));
-- Roles are switchable; participation is based on session identity, not current role.
create or replace function public.check_contact_request_participants() returns trigger language plpgsql security definer set search_path = '' as $$
begin
 if new.student_id = (select profile_id from public.coaches where id=new.coach_id) or not exists(select 1 from public.profiles where id=new.student_id)
    or not exists(select 1 from public.coaches where id=new.coach_id and status='active') then
   raise exception using errcode='P0001',message='invalid_contact_participants';
 end if;
 if not private.coach_unblocked(new.coach_id) then raise exception using errcode='P0001',message='blocked_pair'; end if;
 if new.inquired_plan_id is not null and not exists(select 1 from public.plans where id=new.inquired_plan_id and coach_id=new.coach_id) then
   raise exception using errcode='23514',message='invalid_inquired_plan';
 end if;
 return new;
end $$;
create or replace function public.check_favorite_is_student() returns trigger language plpgsql security definer set search_path = '' as $$
begin
 if not exists(select 1 from public.profiles where id=new.profile_id) then raise exception using errcode='P0001',message='profile_not_found'; end if;
 return new;
end $$;
-- Images are immutable just like text.
create function private.reject_message_image_change() returns trigger language plpgsql set search_path='' as $$
begin if new.image_url is distinct from old.image_url then raise exception 'Messages are immutable'; end if; return new; end $$;
create trigger message_image_immutable before update on public.messages for each row execute function private.reject_message_image_change();

alter table public.student_profiles enable row level security;
alter table public.coach_certifications enable row level security;
alter table public.coach_verifications enable row level security;
alter table public.coach_quick_replies enable row level security;
alter table public.blocked_users enable row level security;
alter table public.swipes enable row level security;
alter table public.coach_profile_views enable row level security;
alter table public.moderation_reports enable row level security;
alter table public.device_push_tokens enable row level security;
alter table public.user_consents enable row level security;
alter table public.analytics_events enable row level security;
revoke all on public.student_profiles, public.coach_certifications, public.coach_verifications, public.coach_quick_replies,
 public.blocked_users,public.swipes,public.coach_profile_views,public.moderation_reports,public.device_push_tokens,
 public.user_consents,public.analytics_events from anon,authenticated;
grant select on public.student_profiles,public.coach_certifications,public.coach_verifications,public.coach_quick_replies,
 public.blocked_users,public.swipes,public.coach_profile_views,public.moderation_reports,public.device_push_tokens,
 public.user_consents,public.analytics_events to authenticated;
grant select on public.coach_certifications to anon;
grant insert(user_id,goals,level,modality,radius_km,budget_min,budget_max,currency_code,age,gender,city,photo_url,onboarding_completed) on public.student_profiles to authenticated;
grant update(goals,level,modality,radius_km,budget_min,budget_max,currency_code,age,gender,city,photo_url,onboarding_completed) on public.student_profiles to authenticated;
grant insert(coach_id,name,institution,year,sort_order), update(name,institution,year,sort_order), delete on public.coach_certifications to authenticated;
grant insert(coach_id,title,body,sort_order), update(title,body,sort_order), delete on public.coach_quick_replies to authenticated;
grant insert(blocker_id,blocked_id),delete on public.blocked_users to authenticated;
grant insert(coach_id,viewer_id) on public.coach_profile_views to anon,authenticated;
grant insert(reporter_id,target_id,target_type,reason,details) on public.moderation_reports to authenticated;
grant insert(user_id,token,platform),update(platform),delete on public.device_push_tokens to authenticated;
grant insert(user_id,data_processing_accepted,personalized_ads_accepted,tracking_status,policy_version),
 update(data_processing_accepted,personalized_ads_accepted,tracking_status,policy_version),delete on public.user_consents to authenticated;
grant insert(user_id,name,properties) on public.analytics_events to anon,authenticated;
create policy student_own on public.student_profiles for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
create policy certifications_read on public.coach_certifications for select to anon,authenticated using(private.is_listed_coach(coach_id) or private.owns_coach(coach_id));
create policy certifications_write on public.coach_certifications for all to authenticated using(private.owns_coach(coach_id)) with check(private.owns_coach(coach_id));
create policy verification_read on public.coach_verifications for select to authenticated using(private.owns_coach(coach_id));
create policy quick_replies_own on public.coach_quick_replies for all to authenticated using(private.owns_coach(coach_id)) with check(private.owns_coach(coach_id));
create policy blocks_own on public.blocked_users for all to authenticated using(blocker_id=(select auth.uid())) with check(blocker_id=(select auth.uid()));
create policy swipes_read_own on public.swipes for select to authenticated using(student_id=(select auth.uid()) and private.coach_unblocked(coach_id));
create policy views_read_owner on public.coach_profile_views for select to authenticated using(private.owns_coach(coach_id));
create policy views_create on public.coach_profile_views for insert to anon,authenticated with check(viewer_id is not distinct from (select auth.uid()) and private.is_listed_coach(coach_id));
create policy reports_own on public.moderation_reports for select to authenticated using(reporter_id=(select auth.uid()));
create policy reports_create on public.moderation_reports for insert to authenticated with check(reporter_id=(select auth.uid()) and target_id <> (select auth.uid()));
create policy tokens_own on public.device_push_tokens for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
create policy consents_own on public.user_consents for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
create policy analytics_read_own on public.analytics_events for select to authenticated using(user_id=(select auth.uid()));
create policy analytics_create on public.analytics_events for insert to anon,authenticated with check(user_id is not distinct from (select auth.uid()));
