begin;

create type public.registry_role as enum ('staff', 'admin');
create type public.registry_type as enum ('birth', 'marriage', 'death');
create type public.registry_status as enum ('pending', 'approved', 'rejected');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role public.registry_role not null
);

create schema if not exists registry_private;
revoke all on schema registry_private from public, anon, authenticated;
create sequence registry_private.registration_seq;

create function registry_private.valid_details(kind public.registry_type, fields jsonb)
returns boolean
language sql immutable strict
set search_path = ''
as $$
  select case when jsonb_typeof(fields) <> 'array' then false else
    jsonb_array_length(fields) = case when kind = 'birth' then 3 else 2 end
    and not exists (
      select from jsonb_array_elements(fields) f(value)
      where jsonb_typeof(value) <> 'string' or char_length(value #>> '{}') > 160
    )
    and char_length(btrim(fields ->> 0)) between 1 and 160
    and (kind <> 'marriage' or char_length(btrim(fields ->> 1)) between 1 and 160)
  end
$$;

create table public.registry_records (
  id uuid primary key default gen_random_uuid(),
  registration_number text not null unique,
  record_type public.registry_type not null,
  event_date date not null check (event_date >= date '1900-01-01'),
  place text not null check (char_length(btrim(place)) between 1 and 160),
  details jsonb not null,
  submitted_by uuid not null default auth.uid() references auth.users(id),
  status public.registry_status not null default 'pending',
  review_note text not null default '' check (char_length(review_note) <= 500),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint valid_details check (registry_private.valid_details(record_type, details))
);
create index registry_records_owner on public.registry_records (submitted_by, created_at desc);
create index registry_records_queue on public.registry_records (status, created_at desc);

create function registry_private.prepare_submission()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  sequence_number text := nextval('registry_private.registration_seq')::text;
begin
  if new.event_date > (now() at time zone 'Asia/Manila')::date then
    raise exception 'Event date cannot be in the future.';
  end if;
  new.registration_number := upper(left(new.record_type::text, 1)) || '-' ||
    to_char(now() at time zone 'Asia/Manila', 'YYYY') || '-' ||
    lpad(sequence_number, greatest(4, length(sequence_number)), '0');
  return new;
end;
$$;

create trigger assign_registration_number before insert on public.registry_records
  for each row execute function registry_private.prepare_submission();

alter table public.profiles enable row level security;
alter table public.registry_records enable row level security;
revoke all on public.profiles from public, anon, authenticated;
revoke all on public.registry_records from public, anon, authenticated;
grant select on public.profiles to authenticated;
grant select on public.registry_records to authenticated;
grant insert (record_type, event_date, place, details) on public.registry_records to authenticated;

create policy "Users read their own role"
on public.profiles for select to authenticated
using (id = (select auth.uid()));

create policy "Assigned users read allowed records"
on public.registry_records for select to authenticated
using (
  exists (
    select from public.profiles profile
    where profile.id = (select auth.uid())
      and (profile.role = 'admin' or (profile.role = 'staff' and submitted_by = profile.id))
  )
);

create policy "Staff submit pending records for themselves"
on public.registry_records for insert to authenticated
with check (
  submitted_by = (select auth.uid()) and status = 'pending' and
  exists (select from public.profiles where id = (select auth.uid()) and role = 'staff')
);

create function public.review_registry_record(
  record_id uuid, decision public.registry_status, note text
)
returns void
language plpgsql security definer
set search_path = ''
as $$
declare
  reviewer uuid := auth.uid();
  review_message text := btrim(coalesce(note, ''));
begin
  if not exists (select from public.profiles where id = reviewer and role = 'admin') then
    raise exception 'Only administrators can review records.' using errcode = '42501';
  end if;
  if decision is null or decision not in ('approved', 'rejected')
    or char_length(review_message) > 500
    or (decision = 'rejected' and review_message = '') then
    raise exception 'Invalid review decision or note.' using errcode = '22023';
  end if;

  update public.registry_records
  set status = decision, review_note = review_message, reviewed_by = reviewer, reviewed_at = now()
  where id = record_id and status = 'pending';
  if not found then
    raise exception 'Record is missing or already reviewed.' using errcode = 'P0001';
  end if;
end;
$$;

revoke execute on function public.review_registry_record(uuid, public.registry_status, text)
  from public, anon, authenticated;
grant execute on function public.review_registry_record(uuid, public.registry_status, text)
  to authenticated;

commit;

