-- Gymder: data-integrity triggers, translated from migrations/0002_triggers.sql.
-- Functions that read or write other tables are "security definer" so row level
-- security does not hide rows from the check or block the automatic inserts.
-- An empty search_path forces every name to be schema-qualified.

-- updated_at maintenance
create function public.set_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger profiles_set_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();
create trigger coaches_set_updated_at before update on public.coaches
  for each row execute function public.set_updated_at();
create trigger plans_set_updated_at before update on public.plans
  for each row execute function public.set_updated_at();
create trigger coach_media_set_updated_at before update on public.coach_media
  for each row execute function public.set_updated_at();
create trigger contact_requests_set_updated_at before update on public.contact_requests
  for each row execute function public.set_updated_at();
create trigger messages_set_updated_at before update on public.messages
  for each row execute function public.set_updated_at();
create trigger reviews_set_updated_at before update on public.reviews
  for each row execute function public.set_updated_at();
create trigger notifications_set_updated_at before update on public.notifications
  for each row execute function public.set_updated_at();
create trigger ads_set_updated_at before update on public.ads
  for each row execute function public.set_updated_at();

-- contact_requests
create function public.check_contact_request_participants()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.profiles where id = new.student_id and role = 'student')
     or not exists (select 1 from public.coaches where id = new.coach_id and status = 'active') then
    raise exception 'Contact requests require a student and an active coach';
  end if;
  return new;
end;
$$;
create trigger contact_requests_valid_participants before insert on public.contact_requests
  for each row execute function public.check_contact_request_participants();

create function public.notify_contact_request_created()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications (recipient_id, notification_type, contact_request_id, created_at, updated_at)
  select c.profile_id, 'contact_request_created', new.id, new.created_at, new.created_at
  from public.coaches c
  where c.id = new.coach_id;
  return null;
end;
$$;
create trigger contact_requests_notify_created after insert on public.contact_requests
  for each row execute function public.notify_contact_request_created();

-- Accepting a request creates or reuses the conversation for the pair.
create function public.open_conversation_on_accept()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.conversations (student_id, coach_id)
  values (new.student_id, new.coach_id)
  on conflict (student_id, coach_id) do nothing;
  return null;
end;
$$;
create trigger contact_requests_open_conversation after update of status on public.contact_requests
  for each row when (old.status = 'pending' and new.status = 'accepted')
  execute function public.open_conversation_on_accept();

create function public.notify_contact_request_resolved()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications (recipient_id, notification_type, contact_request_id, created_at, updated_at)
  values (new.student_id, 'contact_request_resolved', new.id, new.resolved_at, new.resolved_at);
  return null;
end;
$$;
create trigger contact_requests_notify_resolved after update of status on public.contact_requests
  for each row when (old.status = 'pending' and new.status in ('accepted', 'declined'))
  execute function public.notify_contact_request_resolved();

create function public.reject_contact_request_reopen()
returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception 'Contact request is already resolved';
end;
$$;
create trigger contact_requests_no_reopen before update of status on public.contact_requests
  for each row when (old.status <> 'pending' and new.status is distinct from old.status)
  execute function public.reject_contact_request_reopen();

-- favorites belong to students
create function public.check_favorite_is_student()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.profiles where id = new.profile_id and role = 'student') then
    raise exception 'Only students can favorite coaches';
  end if;
  return new;
end;
$$;
create trigger favorites_student_only before insert on public.favorites
  for each row execute function public.check_favorite_is_student();

-- messages: immutable except read_at, which is set once
create function public.reject_message_change()
returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception 'Messages are immutable except read_at, which is set once';
end;
$$;
create trigger messages_immutable before update on public.messages
  for each row when (
    new.conversation_id is distinct from old.conversation_id
    or new.sender_id is distinct from old.sender_id
    or new.body is distinct from old.body
    or new.created_at is distinct from old.created_at
    or (old.read_at is not null and new.read_at is distinct from old.read_at)
  )
  execute function public.reject_message_change();

create function public.check_message_sender()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (
    select 1
    from public.conversations cv
    join public.coaches co on co.id = cv.coach_id
    where cv.id = new.conversation_id
      and new.sender_id in (cv.student_id, co.profile_id)
  ) then
    raise exception 'Sender is not part of this conversation';
  end if;
  return new;
end;
$$;
create trigger messages_sender_in_conversation before insert on public.messages
  for each row execute function public.check_message_sender();

-- reviews
create function public.check_review_has_conversation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (
    select 1 from public.conversations
    where student_id = new.student_id and coach_id = new.coach_id
  ) then
    raise exception 'Only students with a conversation with this coach can review them';
  end if;
  return new;
end;
$$;
create trigger reviews_requires_conversation before insert on public.reviews
  for each row execute function public.check_review_has_conversation();

create function public.reject_review_identity_change()
returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception 'A review cannot change its author or its coach';
end;
$$;
create trigger reviews_identity_immutable before update of coach_id, student_id on public.reviews
  for each row when (
    new.coach_id is distinct from old.coach_id or new.student_id is distinct from old.student_id
  )
  execute function public.reject_review_identity_change();

create function public.notify_review_created()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications (recipient_id, notification_type, review_id, created_at, updated_at)
  select c.profile_id, 'review_created', new.id, new.created_at, new.created_at
  from public.coaches c
  where c.id = new.coach_id;
  return null;
end;
$$;
create trigger reviews_notify_created after insert on public.reviews
  for each row execute function public.notify_review_created();

-- ad_events: append-only. The only allowed change is profile_id -> null, which the
-- "on delete set null" foreign key performs when a profile is deleted.
create function public.reject_ad_event_change()
returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception 'Ad events are append-only';
end;
$$;
create trigger ad_events_immutable before update on public.ad_events
  for each row when (
    new.ad_id is distinct from old.ad_id
    or new.event_type is distinct from old.event_type
    or new.created_at is distinct from old.created_at
    or (new.profile_id is distinct from old.profile_id and new.profile_id is not null)
  )
  execute function public.reject_ad_event_change();
