create function public.delete_coach_requests(p_coach_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not private.owns_coach(p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
 delete from public.contact_requests where coach_id=p_coach_id;
end $$;
create function public.delete_coach_conversations(p_coach_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not private.owns_coach(p_coach_id) then raise exception using errcode='P0001',message='coach_not_owned'; end if;
 delete from public.conversations where coach_id=p_coach_id;
end $$;
revoke execute on function public.delete_coach_requests(uuid),public.delete_coach_conversations(uuid) from public,anon,authenticated;
grant execute on function public.delete_coach_requests(uuid),public.delete_coach_conversations(uuid) to authenticated;
alter publication supabase_realtime add table public.conversations,public.coaches,public.blocked_users;
