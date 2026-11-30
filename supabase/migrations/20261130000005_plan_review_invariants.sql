-- Keep coach-level invariants in PostgreSQL, including concurrent writers.
drop index public.uq_plans_coach_tier;

alter table public.plans
  add column is_popular boolean not null default false;

create unique index uq_plans_coach_popular
  on public.plans (coach_id) where is_popular;

create function private.enforce_active_plan_limit()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- The parent row serializes all inserts and reactivations for this coach.
  perform 1 from public.coaches where id = new.coach_id for update;
  if new.status = 'active' and
     (select count(*) from public.plans
      where coach_id = new.coach_id and status = 'active'
        and id <> new.id) >= 5 then
    raise exception using errcode = 'P0001', message = 'plan_limit_reached';
  end if;
  return new;
end;
$$;
revoke execute on function private.enforce_active_plan_limit() from public, anon, authenticated;

create trigger plans_active_limit before insert or update of status, coach_id
  on public.plans for each row execute function private.enforce_active_plan_limit();

-- Only the coach may atomically replace the popular plan.
create function public.set_popular_plan(p_coach_id uuid, p_plan_id uuid)
returns public.plans language plpgsql security definer set search_path = '' as $$
declare result public.plans;
begin
  if not private.owns_coach(p_coach_id) then
    raise exception using errcode = 'P0001', message = 'coach_not_owned';
  end if;
  perform 1 from public.coaches where id = p_coach_id for update;
  if not exists (select 1 from public.plans where id = p_plan_id and coach_id = p_coach_id) then
    raise exception using errcode = 'P0001', message = 'plan_not_found';
  end if;
  update public.plans set is_popular = false where coach_id = p_coach_id and is_popular;
  update public.plans set is_popular = true where id = p_plan_id returning * into result;
  return result;
end;
$$;
revoke execute on function public.set_popular_plan(uuid, uuid) from public, anon, authenticated;
grant execute on function public.set_popular_plan(uuid, uuid) to authenticated;

-- An open direct conversation does not make a student eligible for a review.
create or replace function public.check_review_has_conversation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.contact_requests
                 where student_id = new.student_id and coach_id = new.coach_id
                   and status = 'accepted') then
    raise exception using errcode = 'P0001', message = 'accepted_request_required';
  end if;
  return new;
end;
$$;
revoke execute on function public.check_review_has_conversation() from public, anon, authenticated;
