-- Run after all migrations against a disposable local database; no pgTAP required.
begin;
delete from public.plans where coach_id='20000000-0000-4000-8000-000000000001';
do $$
declare
  coach uuid := '20000000-0000-4000-8000-000000000001';
  student uuid := '90000000-0000-4000-8000-000000000001';
  item uuid;
begin
  insert into auth.users (id, aud, role, created_at, updated_at)
    values (student, 'authenticated', 'authenticated', now(), now());
  insert into public.profiles (id, full_name, role) values (student, 'Test Student', 'student');
  insert into public.conversations (student_id, coach_id) values (student, coach);
  begin
    insert into public.reviews (student_id, coach_id, rating) values (student, coach, 5);
    raise exception 'review without accepted request unexpectedly succeeded';
  exception when raise_exception then
    if sqlerrm <> 'accepted_request_required' then raise; end if;
  end;
  insert into public.contact_requests (student_id, coach_id) values (student, coach)
    returning id into item;
  update public.contact_requests set status = 'accepted', resolved_at = now() where id = item;
  insert into public.reviews (student_id, coach_id, rating) values (student, coach, 5);

  for i in 1..5 loop
    insert into public.plans (coach_id, tier, title, price, currency_code)
      values (coach, 'start', 'Test plan ' || i, 10, 'BOB');
  end loop;
  begin
    insert into public.plans (coach_id, tier, title, price, currency_code)
      values (coach, 'start', 'Sixth plan', 10, 'BOB');
    raise exception 'sixth active plan unexpectedly succeeded';
  exception when raise_exception then
    if sqlerrm <> 'plan_limit_reached' then raise; end if;
  end;
  insert into public.plans (coach_id, tier, title, price, currency_code, status)
    values (coach, 'start', 'Inactive plan', 10, 'BOB', 'inactive') returning id into item;
  begin
    update public.plans set status = 'active' where id = item;
    raise exception 'reactivation unexpectedly succeeded';
  exception when raise_exception then
    if sqlerrm <> 'plan_limit_reached' then raise; end if;
  end;
end;
$$;
rollback;
