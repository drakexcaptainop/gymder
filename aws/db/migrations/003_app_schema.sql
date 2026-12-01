create schema private;

-- App fields and private data. Authentication identifiers always refer to profiles.id.
alter type public.ad_event_type add value if not exists 'skipped';
alter table public.coaches
  add column specialties text[] not null default '{}',
  add column experience_years integer not null default 0 check (experience_years >= 0),
  add column languages text[] not null default '{Español}',
  add column zone text, add column schedule text,
  add column is_paused boolean not null default false,
  add column open_messages boolean not null default false,
  add column short_video_url text, add column gender text,
  add column visible boolean not null default true,
  add constraint ck_coaches_specialties check (cardinality(specialties) <= 5),
  add constraint ck_coaches_bio_length check (char_length(bio) <= 300);
alter table public.plans
  add column duration_weeks integer check (duration_weeks > 0),
  add column billing_period text not null default 'monthly' check (billing_period in ('monthly','total')),
  add column modality public.coaching_modality,
  add column sessions_per_week integer check (sessions_per_week >= 0),
  add column includes text[] not null default '{}', add column target_audience text,
  add column requirements text, add column cancellation_policy text,
  add column sort_order integer not null default 0;
alter table public.reviews add column coach_reply text,
  add column replied_at timestamptz,
  add constraint ck_review_reply check ((coach_reply is null and replied_at is null) or
    (char_length(btrim(coach_reply)) between 1 and 1000 and replied_at is not null));
alter table public.contact_requests
  add column inquired_plan_id uuid references public.plans(id) on delete set null,
  add column inquired_plan_title text, add column student_goal text;
alter table public.conversations add column origin text not null default 'match' check (origin in ('match','direct_message')),
  add column inquired_plan_id uuid references public.plans(id) on delete set null,
  add column inquired_plan_title text;
alter table public.messages add column image_url text;
alter table public.messages drop constraint messages_body_check;
alter table public.messages add constraint ck_messages_content check
  (char_length(btrim(body)) <= 2000 and (char_length(btrim(body)) > 0 or nullif(btrim(image_url),'') is not null));
alter table public.ads add column body text, add column cta_label text not null default 'Conocer más',
  add column media_type text not null default 'image' check (media_type in ('image','video')),
  add column video_duration_seconds integer check (video_duration_seconds > 0),
  add column is_house_ad boolean not null default false;
alter table public.ad_events add column viewed_seconds integer check (viewed_seconds >= 0),
  add column feed_position integer check (feed_position >= 0);

create table public.student_profiles (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  goals text[] not null default '{}', level text not null default 'beginner' check(level in ('beginner','intermediate','advanced')),
  modality public.coaching_modality not null default 'hybrid', radius_km integer not null default 10 check(radius_km >= 0),
  budget_min numeric not null default 0, budget_max numeric not null default 300,
  currency_code text not null default 'BOB' check(currency_code ~ '^[A-Z]{3}$'),
  age integer check(age between 13 and 120), gender text, city text, photo_url text,
  ad_free boolean not null default false, onboarding_completed boolean not null default false,
  updated_at timestamptz not null default now(), check(budget_min >= 0 and budget_max >= budget_min)
);
create table public.coach_certifications (
  id uuid primary key default gen_random_uuid(), coach_id uuid not null references public.coaches(id) on delete cascade,
  name text not null check(btrim(name) <> ''), institution text not null, year integer not null check(year between 1900 and 2200), sort_order integer not null default 0
);
create table public.coach_verifications (
  coach_id uuid primary key references public.coaches(id) on delete cascade,
  status text not null default 'in_review' check(status in ('in_review','verified','rejected')),
  id_document_path text not null, certification_document_path text not null,
  submitted_at timestamptz not null default now(), reviewed_at timestamptz, reviewed_by uuid references public.profiles(id) on delete set null
);
create table public.coach_quick_replies (
  id uuid primary key default gen_random_uuid(), coach_id uuid not null references public.coaches(id) on delete cascade,
  title text not null check(char_length(btrim(title)) between 1 and 60),
  body text not null check(char_length(btrim(body)) between 1 and 500),
  sort_order integer not null default 0, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create trigger quick_replies_updated before update on public.coach_quick_replies for each row execute function public.set_updated_at();
create table public.blocked_users (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(), primary key(blocker_id, blocked_id), check(blocker_id <> blocked_id)
);
create index blocked_users_target on public.blocked_users(blocked_id);
create table public.swipes (
  id uuid primary key default gen_random_uuid(), student_id uuid not null references public.profiles(id) on delete cascade,
  coach_id uuid not null references public.coaches(id) on delete cascade,
  type text not null check(type in ('favorite','pass')), session_id text not null check(btrim(session_id) <> ''),
  created_at timestamptz not null default now(), created_favorite boolean not null default false,
  created_contact_request_id uuid references public.contact_requests(id) on delete set null
);
create index swipes_student_session on public.swipes(student_id,session_id,created_at desc,id desc);
create table private.swipe_undos (
  student_id uuid not null references public.profiles(id) on delete cascade, session_id text not null,
  created_at timestamptz not null default now(), primary key(student_id,session_id)
);
create table public.coach_profile_views (
  id uuid primary key default gen_random_uuid(), coach_id uuid not null references public.coaches(id) on delete cascade,
  viewer_id uuid references public.profiles(id) on delete set null, created_at timestamptz not null default now()
);
create table public.moderation_reports (
  id uuid primary key default gen_random_uuid(), reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_id uuid not null, target_type text not null check(target_type in ('coach_profile','student_profile','ad','message','conversation')),
  reason text not null check(reason in ('spam','inappropriate_content','harassment','fake_profile','misleading_ad','other')),
  details text, created_at timestamptz not null default now()
);
create table public.device_push_tokens (
  user_id uuid not null references public.profiles(id) on delete cascade, token text not null check(btrim(token) <> ''),
  platform text not null check(platform in ('ios','android')), updated_at timestamptz not null default now(), primary key(user_id,token)
);
create trigger push_token_updated before update on public.device_push_tokens for each row execute function public.set_updated_at();
create table public.user_consents (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  data_processing_accepted boolean not null default false, personalized_ads_accepted boolean not null default false,
  tracking_status text not null default 'not_determined' check(tracking_status in ('not_determined','authorized','denied','restricted')),
  policy_version text not null default '', updated_at timestamptz not null default now()
);
create trigger consent_updated before update on public.user_consents for each row execute function public.set_updated_at();
create table public.analytics_events (
  id uuid primary key default gen_random_uuid(), user_id uuid references public.profiles(id) on delete set null,
  name text not null check(name in ('sign_up','onboarding_completed','swipe','match_created','plan_viewed','plan_inquired','ad_impression','ad_click','ad_skipped','profile_viewed','account_deleted')),
  properties jsonb not null default '{}'::jsonb, created_at timestamptz not null default now()
);

-- Keep coach-level invariants in PostgreSQL, including concurrent writers.
drop index public.uq_plans_coach_tier;

alter table public.plans
  add column is_popular boolean not null default false;

create unique index uq_plans_coach_popular
  on public.plans (coach_id) where is_popular;

create function private.enforce_active_plan_limit()
returns trigger language plpgsql set search_path = '' as $$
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

create trigger plans_active_limit before insert or update of status, coach_id
  on public.plans for each row execute function private.enforce_active_plan_limit();

-- An open direct conversation does not make a student eligible for a review.
create or replace function public.check_review_has_conversation()
returns trigger language plpgsql set search_path = '' as $$
begin
  if not exists (select 1 from public.contact_requests
                 where student_id = new.student_id and coach_id = new.coach_id
                   and status = 'accepted') then
    raise exception using errcode = 'P0001', message = 'accepted_request_required';
  end if;
  return new;
end;
$$;
