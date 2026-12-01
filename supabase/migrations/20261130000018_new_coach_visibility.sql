-- La política anterior buscaba al coach por id con una función; durante el alta
-- la fila todavía no existe para esa consulta y se rechazaba a todo coach nuevo.
-- Se comprueba el bloqueo con el dueño de la propia fila.
drop policy no_blocked_coaches on public.coaches;
create policy no_blocked_coaches on public.coaches
  as restrictive for select to anon, authenticated
  using (not private.blocked_between((select auth.uid()), profile_id));
