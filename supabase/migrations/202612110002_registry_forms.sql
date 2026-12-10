begin;

update storage.buckets
set allowed_mime_types = array['application/pdf', 'image/jpeg', 'image/png',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document']
where id = 'registry-documents';

grant insert (id) on public.registry_records to authenticated;

drop policy if exists "Staff can read their staged documents" on storage.objects;
create policy "Staff can read their staged documents" on storage.objects
for select to authenticated
using (
  bucket_id = 'registry-documents'
  and split_part(name, '/', 1) = (select auth.uid())::text
  and exists (select from public.profiles where id = (select auth.uid()) and role = 'staff')
);

drop policy if exists "Staff can stage completed birth forms" on storage.objects;
create policy "Staff can stage completed birth forms" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'registry-documents'
  and name ~ ('^' || (select auth.uid())::text || '/[0-9a-f-]{36}/document$')
  and exists (select from public.profiles where id = (select auth.uid()) and role = 'staff')
  and not exists (select from public.registry_records r
    where name = r.submitted_by::text || '/' || r.id::text || '/document')
);

create or replace function registry_private.valid_details(kind public.registry_type, fields jsonb)
returns boolean
language sql immutable strict
set search_path = ''
as $$
  select case when jsonb_typeof(fields) <> 'array' then false else
    not exists (select from jsonb_array_elements(fields) f(value)
      where jsonb_typeof(value) <> 'string' or char_length(value #>> '{}') > 160)
    and char_length(btrim(fields ->> 0)) between 1 and 160
    and case kind
      when 'birth' then jsonb_array_length(fields) = 3 or (
        jsonb_array_length(fields) = 9 and not exists (
          select from unnest(array[1,2,4,5,6,7,8]) i where btrim(fields ->> i) = ''
        )
      )
      when 'marriage' then jsonb_array_length(fields) in (2, 6) and btrim(fields ->> 1) <> ''
      else jsonb_array_length(fields) = 2
    end
  end
$$;

create or replace function registry_private.require_birth_document()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.record_type in ('birth', 'marriage', 'death') then
    if jsonb_array_length(new.details) <> (case new.record_type when 'birth' then 9 when 'marriage' then 6 else 2 end) then
      raise exception 'Use the updated app to submit registry records.';
    end if;
    if not exists (
      select from storage.objects
      where bucket_id = 'registry-documents'
        and name = new.submitted_by::text || '/' || new.id::text || '/document'
        and metadata->>'mimetype' in ('application/pdf',
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document')
    ) then
      raise exception 'A completed DOCX or PDF registration form is required.';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists require_birth_document on public.registry_records;
create trigger require_birth_document before insert on public.registry_records
for each row execute function registry_private.require_birth_document();

commit;


