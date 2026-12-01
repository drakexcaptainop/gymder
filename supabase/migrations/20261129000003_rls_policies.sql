-- Gymder: access rules.
-- Product decisions: coaches can be browsed without logging in, and a user can
-- switch between student and coach. A coach is publicly listed only while the
-- coach row is active AND the owner's role is 'coach'.

-- ---------------------------------------------------------------------------
-- Helper functions. They live in "private" (not exposed by the API) and are
-- "security definer" so that policies on different tables can look each other
-- up without recursing.
-- ---------------------------------------------------------------------------
create schema if not exists private;
grant usage on schema private to anon, authenticated;

create function private.is_listed_coach(target_coach uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.coaches c
    join public.profiles p on p.id = c.profile_id
    where c.id = target_coach and c.status = 'active' and p.role = 'coach'
  );
$$;

create function private.owns_coach(target_coach uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.coaches
    where id = target_coach and profile_id = (select auth.uid())
  );
$$;

-- The caller already has a conversation or contact request with this coach.
create function private.dealt_with_coach(target_coach uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.conversations
    where coach_id = target_coach and student_id = (select auth.uid())
  ) or exists (
    select 1 from public.contact_requests
    where coach_id = target_coach and student_id = (select auth.uid())
  );
$$;

create function private.is_participant(target_conversation uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.conversations cv
    join public.coaches c on c.id = cv.coach_id
    where cv.id = target_conversation
      and (select auth.uid()) in (cv.student_id, c.profile_id)
  );
$$;

-- Someone else's profile is visible if they are a listed coach, wrote a review of
-- a listed coach, or share a conversation or contact request with the caller.
create function private.can_see_profile(target_profile uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.coaches c
    where c.profile_id = target_profile and private.is_listed_coach(c.id)
  ) or exists (
    select 1 from public.reviews r
    where r.student_id = target_profile and private.is_listed_coach(r.coach_id)
  ) or exists (
    select 1 from public.conversations cv
    join public.coaches c on c.id = cv.coach_id
    where (cv.student_id = target_profile and c.profile_id = (select auth.uid()))
       or (c.profile_id = target_profile and cv.student_id = (select auth.uid()))
  ) or exists (
    select 1 from public.contact_requests cr
    join public.coaches c on c.id = cr.coach_id
    where (cr.student_id = target_profile and c.profile_id = (select auth.uid()))
       or (c.profile_id = target_profile and cr.student_id = (select auth.uid()))
  );
$$;

-- ---------------------------------------------------------------------------
-- Column privileges. RLS limits rows; these limit which columns can be written.
-- Everything is revoked first, then granted back one by one.
-- ---------------------------------------------------------------------------
revoke insert, update, delete, truncate on
  public.profiles, public.coaches, public.plans, public.coach_media, public.favorites,
  public.contact_requests, public.conversations, public.messages, public.reviews,
  public.notifications, public.ads, public.ad_events
from anon, authenticated;

grant insert (id, full_name, role, avatar_path) on public.profiles to authenticated;
grant update (full_name, role, avatar_path) on public.profiles to authenticated;

-- is_verified, verified_at and verified_by are deliberately absent (admin only).
grant insert (profile_id, specialty, bio, city, modality, starting_price, trial_class_available,
              trial_class_price, currency_code, status) on public.coaches to authenticated;
grant update (specialty, bio, city, modality, starting_price, trial_class_available,
              trial_class_price, currency_code, status) on public.coaches to authenticated;

grant insert (coach_id, tier, title, description, price, currency_code, status) on public.plans to authenticated;
grant update (tier, title, description, price, currency_code, status) on public.plans to authenticated;
grant delete on public.plans to authenticated;

grant insert (coach_id, image_url, sort_order) on public.coach_media to authenticated;
grant update (image_url, sort_order) on public.coach_media to authenticated;
grant delete on public.coach_media to authenticated;

grant insert (profile_id, coach_id) on public.favorites to authenticated;
grant delete on public.favorites to authenticated;

grant insert (student_id, coach_id, message) on public.contact_requests to authenticated;
grant update (status, resolved_at) on public.contact_requests to authenticated;

grant insert (id, conversation_id, sender_id, body) on public.messages to authenticated;
grant update (read_at) on public.messages to authenticated;

grant insert (coach_id, student_id, rating, comment) on public.reviews to authenticated;
grant update (rating, comment) on public.reviews to authenticated;
grant delete on public.reviews to authenticated;

grant update (read_at) on public.notifications to authenticated;

grant insert (ad_id, profile_id, event_type) on public.ad_events to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Policies
-- ---------------------------------------------------------------------------
-- profiles
create policy "Read own or visible profiles" on public.profiles
  for select to anon, authenticated
  using (id = (select auth.uid()) or private.can_see_profile(id));
create policy "Create own profile" on public.profiles
  for insert to authenticated
  with check (id = (select auth.uid()));
create policy "Update own profile" on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- coaches
create policy "Read listed, own or contacted coaches" on public.coaches
  for select to anon, authenticated
  using (profile_id = (select auth.uid())
         or private.is_listed_coach(id)
         or private.dealt_with_coach(id));
create policy "Create own coach profile" on public.coaches
  for insert to authenticated
  with check (
    profile_id = (select auth.uid())
    and exists (select 1 from public.profiles where id = (select auth.uid()) and role = 'coach')
  );
create policy "Update own coach profile" on public.coaches
  for update to authenticated
  using (profile_id = (select auth.uid()))
  with check (profile_id = (select auth.uid()));

-- plans
create policy "Read active plans of listed coaches, or own" on public.plans
  for select to anon, authenticated
  using ((status = 'active' and private.is_listed_coach(coach_id)) or private.owns_coach(coach_id));
create policy "Create own plans" on public.plans
  for insert to authenticated with check (private.owns_coach(coach_id));
create policy "Update own plans" on public.plans
  for update to authenticated
  using (private.owns_coach(coach_id)) with check (private.owns_coach(coach_id));
create policy "Delete own plans" on public.plans
  for delete to authenticated using (private.owns_coach(coach_id));

-- coach_media
create policy "Read gallery of listed coaches, or own" on public.coach_media
  for select to anon, authenticated
  using (private.is_listed_coach(coach_id) or private.owns_coach(coach_id));
create policy "Add own gallery images" on public.coach_media
  for insert to authenticated with check (private.owns_coach(coach_id));
create policy "Update own gallery images" on public.coach_media
  for update to authenticated
  using (private.owns_coach(coach_id)) with check (private.owns_coach(coach_id));
create policy "Delete own gallery images" on public.coach_media
  for delete to authenticated using (private.owns_coach(coach_id));

-- favorites
create policy "Read own favorites" on public.favorites
  for select to authenticated using (profile_id = (select auth.uid()));
create policy "Add own favorites" on public.favorites
  for insert to authenticated
  with check (profile_id = (select auth.uid()) and private.is_listed_coach(coach_id));
create policy "Remove own favorites" on public.favorites
  for delete to authenticated using (profile_id = (select auth.uid()));

-- contact_requests
create policy "Read requests I sent or received" on public.contact_requests
  for select to authenticated
  using (student_id = (select auth.uid()) or private.owns_coach(coach_id));
create policy "Send a request" on public.contact_requests
  for insert to authenticated
  with check (student_id = (select auth.uid()) and private.is_listed_coach(coach_id));
create policy "Student cancels a pending request" on public.contact_requests
  for update to authenticated
  using (student_id = (select auth.uid()) and status = 'pending')
  with check (student_id = (select auth.uid()) and status = 'cancelled');
create policy "Coach answers a pending request" on public.contact_requests
  for update to authenticated
  using (private.owns_coach(coach_id) and status = 'pending')
  with check (private.owns_coach(coach_id) and status in ('accepted', 'declined'));

-- conversations: read only. They are created by the accept trigger, because a
-- conversation is what allows a student to review a coach.
create policy "Participants read conversations" on public.conversations
  for select to authenticated
  using (student_id = (select auth.uid()) or private.owns_coach(coach_id));

-- messages
create policy "Participants read messages" on public.messages
  for select to authenticated using (private.is_participant(conversation_id));
create policy "Participants send as themselves" on public.messages
  for insert to authenticated
  with check (sender_id = (select auth.uid()) and private.is_participant(conversation_id));
create policy "Recipient marks as read" on public.messages
  for update to authenticated
  using (sender_id <> (select auth.uid()) and private.is_participant(conversation_id))
  with check (sender_id <> (select auth.uid()) and private.is_participant(conversation_id));

-- reviews
create policy "Read reviews of listed coaches, or mine" on public.reviews
  for select to anon, authenticated
  using (private.is_listed_coach(coach_id)
         or student_id = (select auth.uid())
         or private.owns_coach(coach_id));
create policy "Write own review" on public.reviews
  for insert to authenticated with check (student_id = (select auth.uid()));
create policy "Update own review" on public.reviews
  for update to authenticated
  using (student_id = (select auth.uid())) with check (student_id = (select auth.uid()));
create policy "Delete own review" on public.reviews
  for delete to authenticated using (student_id = (select auth.uid()));

-- notifications (created only by triggers)
create policy "Read own notifications" on public.notifications
  for select to authenticated using (recipient_id = (select auth.uid()));
create policy "Mark own notifications as read" on public.notifications
  for update to authenticated
  using (recipient_id = (select auth.uid())) with check (recipient_id = (select auth.uid()));

-- ads
create policy "Read running ads" on public.ads
  for select to anon, authenticated
  using (status = 'active'
         and (starts_at is null or starts_at <= now())
         and (ends_at is null or ends_at > now()));
create policy "Record ad events" on public.ad_events
  for insert to anon, authenticated
  with check (profile_id is not distinct from (select auth.uid())
              and exists (select 1 from public.ads where id = ad_id));
