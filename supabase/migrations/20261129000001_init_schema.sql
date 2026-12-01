-- Gymder: initial Postgres schema.
-- Translated from migrations/0001_init_schema.sql (SQLite mock), following gymder.dbml.
-- Row level security is enabled on every table with NO policies yet, so the app's
-- publishable key can read and write nothing until policies are added.

create type public.record_status as enum ('active', 'inactive');
create type public.profile_role as enum ('student', 'coach');
create type public.coaching_modality as enum ('online', 'in_person', 'hybrid');
create type public.plan_tier as enum ('start', 'plus', 'pro');
create type public.contact_request_status as enum ('pending', 'accepted', 'declined', 'cancelled');
create type public.notification_type as enum ('contact_request_created', 'contact_request_resolved', 'review_created');
create type public.ad_event_type as enum ('impression', 'click');

-- One profile per Supabase Auth user; the id comes from auth.users.
create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  full_name   varchar(150) not null,
  role        public.profile_role not null default 'student',
  avatar_path text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.coaches (
  id                    uuid primary key default gen_random_uuid(),
  profile_id            uuid not null unique references public.profiles (id) on delete cascade,
  specialty             varchar(150),
  bio                   text,
  city                  varchar(100),
  modality              public.coaching_modality,
  starting_price        numeric(10, 2) check (starting_price >= 0),
  trial_class_available boolean not null default false,
  trial_class_price     numeric(10, 2) check (trial_class_price >= 0),
  currency_code         varchar(3) check (currency_code ~ '^[A-Z]{3}$'),
  status                public.record_status not null default 'active',
  is_verified           boolean not null default false,
  verified_at           timestamptz,
  verified_by           uuid references public.profiles (id),
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now(),
  constraint ck_coaches_price_currency
    check ((starting_price is null and trial_class_price is null) or currency_code is not null),
  constraint ck_coaches_trial_price_availability
    check (trial_class_price is null or trial_class_available),
  constraint ck_coaches_verification_audit
    check ((is_verified and verified_at is not null and verified_by is not null)
        or (not is_verified and verified_at is null and verified_by is null))
);
create index idx_coaches_specialty   on public.coaches (specialty);
create index idx_coaches_modality    on public.coaches (modality);
create index idx_coaches_is_verified on public.coaches (is_verified);
create index idx_coaches_status      on public.coaches (status);
create index idx_coaches_verified_by on public.coaches (verified_by);

create table public.plans (
  id            uuid primary key default gen_random_uuid(),
  coach_id      uuid not null references public.coaches (id) on delete cascade,
  tier          public.plan_tier not null,
  title         varchar(150) not null check (btrim(title) <> ''),
  description   text,
  price         numeric(10, 2) not null check (price >= 0),
  currency_code varchar(3) not null check (currency_code ~ '^[A-Z]{3}$'),
  status        public.record_status not null default 'active',
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index idx_plans_coach_status on public.plans (coach_id, status);
create unique index uq_plans_coach_tier on public.plans (coach_id, tier);

create table public.coach_media (
  id         uuid primary key default gen_random_uuid(),
  coach_id   uuid not null references public.coaches (id) on delete cascade,
  image_url  text not null,
  sort_order integer not null default 0 check (sort_order >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index idx_coach_media_coach_sort on public.coach_media (coach_id, sort_order);

create table public.favorites (
  profile_id uuid not null references public.profiles (id) on delete cascade,
  coach_id   uuid not null references public.coaches (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (profile_id, coach_id)
);
create index idx_favorites_coach on public.favorites (coach_id);

create table public.contact_requests (
  id          uuid primary key default gen_random_uuid(),
  student_id  uuid not null references public.profiles (id) on delete cascade,
  coach_id    uuid not null references public.coaches (id) on delete cascade,
  message     text,
  status      public.contact_request_status not null default 'pending',
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  resolved_at timestamptz,
  -- resolved_at must be written together with the status change.
  constraint ck_contact_requests_resolution
    check ((status = 'pending' and resolved_at is null)
        or (status <> 'pending' and resolved_at is not null and resolved_at >= created_at))
);
create index idx_contact_requests_student_status on public.contact_requests (student_id, status);
create index idx_contact_requests_coach_status on public.contact_requests (coach_id, status);
create unique index uq_contact_requests_pending_pair
  on public.contact_requests (student_id, coach_id) where status = 'pending';

create table public.conversations (
  id         uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles (id) on delete cascade,
  coach_id   uuid not null references public.coaches (id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint uq_conversations_pair unique (student_id, coach_id)
);
create index idx_conversations_coach on public.conversations (coach_id);

create table public.messages (
  id              uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  sender_id       uuid not null references public.profiles (id) on delete cascade,
  body            text not null check (length(btrim(body)) between 1 and 2000),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  read_at         timestamptz,
  constraint ck_messages_read_at check (read_at is null or read_at >= created_at)
);
create index idx_messages_conversation_created on public.messages (conversation_id, created_at);
create index idx_messages_sender on public.messages (sender_id);

create table public.reviews (
  id         uuid primary key default gen_random_uuid(),
  coach_id   uuid not null references public.coaches (id) on delete cascade,
  student_id uuid not null references public.profiles (id) on delete cascade,
  rating     smallint not null check (rating between 1 and 5),
  comment    text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint uq_reviews_student_coach unique (student_id, coach_id)
);
create index idx_reviews_coach on public.reviews (coach_id);

create table public.notifications (
  id                 uuid primary key default gen_random_uuid(),
  recipient_id       uuid not null references public.profiles (id) on delete cascade,
  notification_type  public.notification_type not null,
  contact_request_id uuid references public.contact_requests (id) on delete cascade,
  review_id          uuid references public.reviews (id) on delete cascade,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  read_at            timestamptz,
  constraint ck_notifications_source
    check ((notification_type in ('contact_request_created', 'contact_request_resolved')
            and contact_request_id is not null and review_id is null)
        or (notification_type = 'review_created' and review_id is not null and contact_request_id is null)),
  constraint ck_notifications_read_at check (read_at is null or read_at >= created_at)
);
create index idx_notifications_recipient_created on public.notifications (recipient_id, created_at);
create unique index uq_notifications_recipient_type_request
  on public.notifications (recipient_id, notification_type, contact_request_id);
create unique index uq_notifications_recipient_review on public.notifications (recipient_id, review_id);
create index idx_notifications_contact_request on public.notifications (contact_request_id);
create index idx_notifications_review on public.notifications (review_id);

create table public.ads (
  id              uuid primary key default gen_random_uuid(),
  advertiser_name varchar(150) not null,
  title           varchar(200) not null,
  image_url       text,
  destination_url text not null,
  status          public.record_status not null default 'active',
  starts_at       timestamptz,
  ends_at         timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  constraint ck_ads_schedule check (starts_at is null or ends_at is null or starts_at < ends_at)
);

-- Append-only (enforced by the ad_events_immutable trigger in the next migration).
create table public.ad_events (
  id         uuid primary key default gen_random_uuid(),
  ad_id      uuid not null references public.ads (id) on delete cascade,
  profile_id uuid references public.profiles (id) on delete set null,
  event_type public.ad_event_type not null,
  created_at timestamptz not null default now()
);
create index idx_ad_events_ad_created on public.ad_events (ad_id, created_at);
create index idx_ad_events_profile on public.ad_events (profile_id);

-- security_invoker makes the view obey the caller's row level security.
create view public.coach_stats with (security_invoker = true) as
select c.id as coach_id,
       coalesce(round(avg(r.rating), 1), 0) as rating,
       count(r.id) as reviews_count
from public.coaches c
left join public.reviews r on r.coach_id = c.id
group by c.id;

alter table public.profiles         enable row level security;
alter table public.coaches          enable row level security;
alter table public.plans            enable row level security;
alter table public.coach_media      enable row level security;
alter table public.favorites        enable row level security;
alter table public.contact_requests enable row level security;
alter table public.conversations    enable row level security;
alter table public.messages         enable row level security;
alter table public.reviews          enable row level security;
alter table public.notifications    enable row level security;
alter table public.ads              enable row level security;
alter table public.ad_events        enable row level security;
