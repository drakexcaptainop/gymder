-- Server-assigned identifiers and resolution timestamps.
revoke insert(id) on public.messages from authenticated;
revoke update(resolved_at) on public.contact_requests from authenticated;
create function private.set_request_resolution() returns trigger language plpgsql set search_path='' as $$
begin
 if new.status is distinct from old.status then
   if new.status='pending' then new.resolved_at:=null; else new.resolved_at:=now(); end if;
 end if;
 return new;
end $$;
create trigger contact_request_resolution_time before update of status on public.contact_requests for each row execute function private.set_request_resolution();
-- Teardown operations belong to the coach owner, not arbitrary participants.
grant delete on public.coaches,public.contact_requests,public.conversations to authenticated;
create policy delete_own_coach on public.coaches for delete to authenticated using(profile_id=auth.uid());
create policy delete_own_coach_requests on public.contact_requests for delete to authenticated using(private.owns_coach(coach_id));
create policy delete_own_coach_conversations on public.conversations for delete to authenticated using(private.owns_coach(coach_id) and private.pair_unblocked(student_id,coach_id));
revoke delete on public.reviews from authenticated;
-- A coach may read student preferences only where an unblocked request exists.
create function private.can_read_student(p_student uuid) returns boolean language sql stable security definer set search_path='' as $$
 select p_student=auth.uid() or exists(select 1 from public.contact_requests r join public.coaches c on c.id=r.coach_id
 where r.student_id=p_student and c.profile_id=auth.uid() and not private.blocked_between(p_student,c.profile_id));
$$;
revoke execute on function private.can_read_student(uuid) from public,anon,authenticated;
grant execute on function private.can_read_student(uuid) to authenticated;
create policy student_coach_read on public.student_profiles for select to authenticated using(private.can_read_student(user_id));
create function private.notification_unblocked(p_request uuid,p_review uuid) returns boolean language sql stable security definer set search_path='' as $$
 select case when p_request is not null then coalesce((select private.pair_unblocked(student_id,coach_id) from public.contact_requests where id=p_request),false)
 else coalesce((select private.pair_unblocked(student_id,coach_id) from public.reviews where id=p_review),false) end;
$$;
revoke execute on function private.notification_unblocked(uuid,uuid) from public,anon,authenticated;
grant execute on function private.notification_unblocked(uuid,uuid) to authenticated;
create policy notification_blocks on public.notifications as restrictive for all to authenticated
 using(private.notification_unblocked(contact_request_id,review_id)) with check(private.notification_unblocked(contact_request_id,review_id));
