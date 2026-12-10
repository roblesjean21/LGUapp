begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('registry-documents', 'registry-documents', false, 5242880,
  array['application/pdf', 'image/jpeg', 'image/png']);

create policy "Registry roles read documents on visible records"
on storage.objects for select to authenticated
using (
  bucket_id = 'registry-documents' and exists (
    select from public.registry_records record
    where name = record.submitted_by::text || '/' || record.id::text || '/document'
  )
);

create policy "Staff attach one document to their pending records"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'registry-documents' and exists (
    select from public.registry_records record
    join public.profiles profile on profile.id = record.submitted_by
    where profile.id = (select auth.uid()) and profile.role = 'staff'
      and record.status = 'pending'
      and name = record.submitted_by::text || '/' || record.id::text || '/document'
  )
);

commit;

