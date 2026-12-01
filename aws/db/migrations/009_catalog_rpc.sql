create function private.catalog_rpc(p_actor uuid,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
  coach uuid := (coalesce(p->>'coach_id',p#>>'{profile,coach_id}'))::uuid;
  target_profile uuid := (p->>'profile_id')::uuid;
  student uuid := (coalesce(p->>'user_id',p#>>'{profile,user_id}'))::uuid;
  model jsonb := p->'profile';
  public_name text;
  result jsonb;
begin
  case p_route
  when 'coaches/getDiscoveryCoaches','coaches/getCoachesBySpecialty' then
    select jsonb_agg(private.coach_json(p_actor,c) order by c.id) into result
      from public.coaches c where private.is_listed_coach(p_actor,c.id)
      and (p_route='coaches/getDiscoveryCoaches'
        or strpos(lower(c.specialty),lower(p->>'specialty'))>0
        or exists(select 1 from unnest(c.specialties) s where strpos(lower(s),lower(p->>'specialty'))>0));
    return coalesce(result,'[]');
  when 'coaches/getCoachById' then
    return (select private.coach_json(p_actor,c) from public.coaches c
      where c.id=(p->>'id')::uuid and private.can_read_coach(p_actor,c.id));
  when 'coach-profile/getCoachIdForProfile' then
    return (select to_jsonb(c.id) from public.coaches c
      where c.profile_id=target_profile and private.can_read_coach(p_actor,c.id));
  when 'coach-profile/ensureCoachProfile' then
    public_name := btrim(p->>'display_name');
    if nullif(public_name,'') is null or length(public_name)>150 then
      raise exception using errcode='22023',message='invalid_public_name';
    end if;
    update public.profiles set full_name=public_name where id=p_actor and role='coach';
    if not found then raise exception using errcode='P0001',message='coach_not_owned'; end if;
    insert into public.coaches(profile_id,city,visible) values(p_actor,p->>'city',false)
      on conflict(profile_id) do nothing;
    select id into coach from public.coaches where profile_id=p_actor;
    insert into private.gallery_owners(coach_id,profile_id) values(coach,p_actor) on conflict do nothing;
    return to_jsonb(coach);
  when 'coach-profile/getCoachProfile' then
    return private.coach_profile_json(p_actor,coach);
  when 'coach-profile/getProfileCompletion' then
    perform private.require_coach(p_actor,coach);
    return private.coach_profile_json(p_actor,coach);
  when 'coach-profile/updateCoachProfile' then
    perform public.save_coach_profile(p_actor,coach,model);
  when 'coach-profile/reorderGallery' then
    perform public.replace_coach_gallery(p_actor,coach,array(select jsonb_array_elements_text(p->'ordered_urls')));
  when 'coach-profile/setVisibility' then
    perform private.require_coach(p_actor,coach);
    update public.coaches set visible=(p->>'visible')::boolean where id=coach and profile_id=p_actor;
  when 'coach-profile/setPaused' then
    perform private.require_coach(p_actor,coach);
    update public.coaches set is_paused=(p->>'is_paused')::boolean where id=coach and profile_id=p_actor;
  when 'coach-profile/submitVerification' then
    perform public.submit_coach_verification(p_actor,coach,p->>'id_document_url',p->>'certification_document_url');
  when 'coach-profile/deleteCoachProfile' then
    if exists(select 1 from public.coaches where id=coach) then
      perform private.require_coach(p_actor,coach);
      insert into private.gallery_owners(coach_id,profile_id) values(coach,p_actor) on conflict do nothing;
      delete from public.coaches where id=coach and profile_id=p_actor;
    end if;
    return null;
  when 'student-profile/getStudentProfile' then
    return private.student_json(p_actor,student);
  when 'student-profile/updateStudentProfile' then
    public_name := btrim(model->>'name');
    if public_name is not null then
      if nullif(public_name,'') is null or length(public_name)>150 then
        raise exception using errcode='22023',message='invalid_public_name';
      end if;
      update public.profiles set full_name=public_name where id=p_actor;
    end if;
    insert into public.student_profiles(user_id,goals,level,modality,radius_km,budget_min,budget_max,currency_code,
      age,gender,city,photo_url,onboarding_completed)
    values(p_actor,array(select jsonb_array_elements_text(model->'goals')),model->>'level',
      (model->>'modality')::public.coaching_modality,(model->>'radius_km')::integer,
      (model->>'budget_min')::numeric,(model->>'budget_max')::numeric,model->>'currency_code',
      (model->>'age')::integer,model->>'gender',model->>'city',model->>'photo_url',(model->>'onboarding_completed')::boolean)
    on conflict(user_id) do update set goals=excluded.goals,level=excluded.level,modality=excluded.modality,
      radius_km=excluded.radius_km,budget_min=excluded.budget_min,budget_max=excluded.budget_max,
      currency_code=excluded.currency_code,age=excluded.age,gender=excluded.gender,city=excluded.city,
      photo_url=excluded.photo_url,onboarding_completed=excluded.onboarding_completed,updated_at=now();
    return private.student_json(p_actor,p_actor);
  else
    raise exception using errcode='P0002',message='route_not_found';
  end case;
  return private.coach_profile_json(p_actor,coach);
end $$;

create function private.plans_rpc(p_actor uuid,p_route text,p jsonb) returns jsonb
language plpgsql set search_path='' as $$
declare
  coach uuid := (coalesce(p->>'coach_id',p#>>'{plan,coach_id}'))::uuid;
  plan uuid := (coalesce(p->>'plan_id',p#>>'{plan,id}'))::uuid;
  order_ids uuid[];
  result jsonb;
  saved public.plans;
begin
  case p_route
  when 'plans/getCoachPlans' then
    select jsonb_agg(to_jsonb(x) order by sort_order,tier,id) into result from public.plans x
      where x.coach_id=coach and x.status='active'
        and (private.is_listed_coach(p_actor,x.coach_id) or private.owns_coach(p_actor,x.coach_id));
    return coalesce(result,'[]');
  when 'plans/getPlanById' then
    return (select to_jsonb(x) from public.plans x where x.id=plan and
      (private.owns_coach(p_actor,x.coach_id) or (x.status='active' and private.is_listed_coach(p_actor,x.coach_id))));
  else
    perform private.require_coach(p_actor,coach);
  end case;

  case p_route
  when 'plans/getAllCoachPlans' then
    return (select coalesce(jsonb_agg(to_jsonb(x) order by sort_order,tier,id),'[]') from public.plans x where coach_id=coach);
  when 'plans/createPlan' then
    return to_jsonb(public.save_plan(p_actor,coach,p->'plan'));
  when 'plans/updatePlan' then
    return to_jsonb(public.save_plan(p_actor,coach,p->'plan',plan));
  when 'plans/setPopularPlan' then
    return to_jsonb(public.set_popular_plan(p_actor,coach,plan));
  when 'plans/setPlanActive' then
    perform 1 from public.coaches where id=coach for update;
    update public.plans set status=case when (p->>'is_active')::boolean then 'active'::public.record_status else 'inactive' end
      where id=plan and coach_id=coach returning * into saved;
    if not found then raise exception using errcode='P0001',message='plan_not_found'; end if;
    return to_jsonb(saved);
  when 'plans/deletePlan' then
    perform 1 from public.coaches where id=coach for update;
    delete from public.plans where id=plan and coach_id=coach;
    if not found then raise exception using errcode='P0001',message='plan_not_found'; end if;
  when 'plans/deleteAllCoachPlans' then
    perform 1 from public.coaches where id=coach for update;
    delete from public.plans where coach_id=coach;
  when 'plans/reorderPlans' then
    perform 1 from public.coaches where id=coach for update;
    order_ids := array(select jsonb_array_elements_text(p->'ordered_plan_ids')::uuid);
    if cardinality(order_ids)<>(select count(distinct id) from unnest(order_ids) id) then
      raise exception using errcode='22023',message='invalid_plan_order';
    end if;
    if cardinality(order_ids)<>(select count(*) from public.plans where coach_id=coach and id=any(order_ids)) then
      raise exception using errcode='P0001',message='plan_not_found';
    end if;
    update public.plans x set sort_order=ranked.rank-1
      from (select id,row_number() over(order by array_position(order_ids,id) nulls last,sort_order,tier,id) rank
        from public.plans where coach_id=coach) ranked where x.id=ranked.id;
  else
    raise exception using errcode='P0002',message='route_not_found';
  end case;
  return null;
end $$;
