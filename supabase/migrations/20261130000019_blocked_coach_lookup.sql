-- Tras un bloqueo la fila del coach queda oculta y la app ya no podía traducir
-- su id a la persona (para consultar o deshacer el bloqueo). Solo responde a
-- quien es parte de ese bloqueo.
create function public.blocked_coach_profile(p_coach_id uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select c.profile_id from public.coaches c
   where c.id = p_coach_id
     and private.blocked_between((select auth.uid()), c.profile_id);
$$;
revoke execute on function public.blocked_coach_profile(uuid) from public, anon;
grant execute on function public.blocked_coach_profile(uuid) to authenticated;
