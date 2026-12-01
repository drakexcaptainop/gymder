-- Consent may require an anonymous event even when the caller has a session.
-- A non-null identity is always the caller's verified Auth profile.
drop policy "Record ad events" on public.ad_events;
create policy "Record ad events" on public.ad_events
  for insert to anon, authenticated
  with check ((profile_id is null or profile_id = (select auth.uid()))
              and exists (select 1 from public.ads a where a.id = ad_events.ad_id));

drop policy analytics_create on public.analytics_events;
create policy analytics_create on public.analytics_events
  for insert to anon, authenticated
  with check (user_id is null or user_id = (select auth.uid()));
