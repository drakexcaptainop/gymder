-- El actor de estas funciones se obtiene del sub validado por Lambda.
create function private.owns_coach(p_actor uuid, p_coach uuid) returns boolean
language sql stable set search_path='' as $$
  select exists(select 1 from public.coaches c where c.id=p_coach and c.profile_id=p_actor)
$$;

create function private.require_coach(p_actor uuid, p_coach uuid) returns void
language plpgsql set search_path='' as $$
begin
  if not private.owns_coach(p_actor,p_coach) then
    raise exception using errcode='P0001', message='coach_not_owned';
  end if;
end $$;

create function private.require_listed(p_actor uuid,p_coach uuid) returns void
language plpgsql set search_path='' as $$
begin
  if exists(select 1 from public.coaches where id=p_coach) and not private.pair_unblocked(p_actor,p_coach) then
    raise exception using errcode='P0001', message='blocked_pair';
  end if;
  if not private.is_listed_coach(p_actor,p_coach) then
    raise exception using errcode='P0001', message='coach_unavailable';
  end if;
end $$;

create function private.can_read_coach(p_actor uuid,p_coach uuid) returns boolean
language sql stable set search_path='' as $$
  select private.pair_unblocked(p_actor,p_coach) and
    (private.owns_coach(p_actor,p_coach) or private.is_listed_coach(p_actor,p_coach)
      or exists(select 1 from public.contact_requests where student_id=p_actor and coach_id=p_coach)
      or exists(select 1 from public.conversations where student_id=p_actor and coach_id=p_coach))
$$;

create function private.require_conversation(p_actor uuid,p_conversation uuid) returns void
language plpgsql set search_path='' as $$
declare student uuid; coach uuid;
begin
  select cv.student_id, cv.coach_id into student,coach from public.conversations cv
    join public.coaches c on c.id=cv.coach_id
    where cv.id=p_conversation and p_actor in (cv.student_id,c.profile_id);
  if not found then
    raise exception using errcode='P0001', message='conversation_not_found';
  end if;
  if not private.pair_unblocked(student,coach) then
    raise exception using errcode='P0001', message='blocked_pair';
  end if;
end $$;

create function private.own_media_path(p_actor uuid,p_prefix text,p_path text) returns boolean
language sql immutable set search_path='' as $$
  select coalesce(p_path ~ ('^' || p_prefix || '/' || p_actor || '/[A-Za-z0-9][A-Za-z0-9._-]{0,199}$'),false)
$$;

create function private.can_read_chat_media(p_actor uuid,p_owner uuid,p_reference text) returns boolean
language sql stable set search_path='' as $$
  select p_actor is not null and (p_actor=p_owner or exists(
    select 1 from public.messages m where m.sender_id=p_owner and m.image_url=p_reference
      and private.is_participant(p_actor,m.conversation_id)
  ))
$$;
create index messages_attachment_lookup on public.messages(sender_id,image_url) where image_url is not null;

create function private.ad_active(p_ad public.ads) returns boolean
language sql stable set search_path='' as $$
  select p_ad.status='active' and (p_ad.starts_at is null or p_ad.starts_at<=now())
    and (p_ad.ends_at is null or p_ad.ends_at>now())
$$;

create function private.require_report_target(p_actor uuid,p_target uuid,p_type text) returns void
language plpgsql set search_path='' as $$
declare valid boolean;
begin
  valid := case p_type
    when 'coach_profile' then private.is_listed_coach(p_actor,p_target) and not private.owns_coach(p_actor,p_target)
    when 'student_profile' then p_actor<>p_target and private.can_read_student(p_actor,p_target)
      and exists(select 1 from public.student_profiles where user_id=p_target)
    when 'ad' then exists(select 1 from public.ads a where a.id=p_target and private.ad_active(a))
    when 'message' then exists(select 1 from public.messages where id=p_target and private.is_participant(p_actor,conversation_id))
    when 'conversation' then private.is_participant(p_actor,p_target)
    else false
  end;
  if not coalesce(valid,false) then
    raise exception using errcode='22023',message='invalid_report_target';
  end if;
end $$;

create function private.normalize_block_target(p_actor uuid,p_target uuid) returns uuid
language sql stable set search_path='' as $$
  select coalesce((select c.profile_id from public.coaches c where c.id=p_target and
    (private.can_read_coach(p_actor,c.id) or private.blocked_between(p_actor,c.profile_id))),p_target)
$$;

-- Conserva solo identificadores necesarios para bloquear JWT antiguos y retirar
-- subidas firmadas antes de borrar la cuenta, incluidas galerías eliminadas.
create table private.deleted_accounts (
  profile_id uuid primary key
);
create table private.gallery_owners (
  coach_id uuid primary key,
  profile_id uuid not null
);
create index gallery_owners_profile on private.gallery_owners(profile_id);
create index coach_views_coach_date on public.coach_profile_views(coach_id,created_at);
create index favorites_coach_date on public.favorites(coach_id,created_at);

create function private.provision_profile(p_actor uuid,p_name text,p_role text) returns void
language plpgsql set search_path='' as $$
begin
  perform pg_advisory_xact_lock_shared(hashtextextended(p_actor::text,0));
  if exists(select 1 from private.deleted_accounts where profile_id=p_actor) then
    return;
  end if;
  insert into public.profiles(id,full_name,role)
  values(p_actor,coalesce(nullif(left(btrim(p_name),150),''),'Sin nombre'),
    case when p_role='coach' then 'coach'::public.profile_role else 'student'::public.profile_role end)
  on conflict(id) do nothing;
end $$;

create function private.require_profile(p_actor uuid) returns void
language plpgsql set search_path='' as $$
begin
  if p_actor is null then raise exception using errcode='P0001',message='authentication_required'; end if;
  perform pg_advisory_xact_lock_shared(hashtextextended(p_actor::text,0));
  if exists(select 1 from private.deleted_accounts where profile_id=p_actor) then
    raise exception using errcode='P0001',message='authentication_required';
  end if;
  if not exists(select 1 from public.profiles where id=p_actor) then
    raise exception using errcode='P0001',message='profile_not_found';
  end if;
end $$;

create function private.begin_delete_account(p_actor uuid) returns jsonb
language plpgsql set search_path='' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(p_actor::text,0));
  insert into private.deleted_accounts(profile_id) values(p_actor) on conflict do nothing;
  insert into private.gallery_owners(coach_id,profile_id)
    select c.id,c.profile_id from public.coaches c where c.profile_id=p_actor on conflict do nothing;
  -- Una cuenta que verificó fichas ajenas pierde las atribuciones de auditoría.
  update public.coaches set is_verified=false, verified_at=null, verified_by=null where verified_by=p_actor;
  delete from public.profiles where id=p_actor;
  return (select coalesce(jsonb_agg(coach_id),'[]'::jsonb) from private.gallery_owners where profile_id=p_actor);
end $$;

create function private.deleted_media_owner(p_prefix text,p_owner uuid) returns boolean
language sql stable set search_path='' as $$
  select exists(select 1 from private.deleted_accounts where profile_id=
    case when p_prefix='gallery' then (select profile_id from private.gallery_owners where coach_id=p_owner) else p_owner end)
$$;
