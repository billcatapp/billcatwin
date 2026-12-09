-- Run once in the Supabase SQL Editor (Project -> SQL Editor -> New query).
-- Safe to run again: every step only adds what is missing.
--
-- 1. Shop settings: makes sure the cloud has every column the app uploads.
--    One missing column makes the whole settings upload fail, so the online
--    bill page kept an old copy of the shop's details and UPI ID.
-- 2. Logos: lets each shop upload its own logo (<user id>.<ext>), shown on
--    the online bill page.
-- 3. Bill PDFs: a private folder per shop (<user id>/<bill id>.pdf) for the
--    PDF the bill page's Download button gives. Only the shop can write it;
--    the website reads it server-side for the one bill a link opens.

-- 1. Settings columns -------------------------------------------------------
alter table user_settings
  add column if not exists store_name         text,
  add column if not exists store_address      text,
  add column if not exists store_phone        text,
  add column if not exists store_email        text,
  add column if not exists store_gstin        text,
  add column if not exists store_state        text,
  add column if not exists receipt_footer     text,
  add column if not exists tax_label          text,
  add column if not exists tax_rate           text,
  add column if not exists currency_code      text,
  add column if not exists currency_symbol    text,
  add column if not exists invoice_layout     text,
  add column if not exists store_terms        text,
  add column if not exists store_upi_id       text,
  add column if not exists branch_number      text,
  add column if not exists logo_url           text,
  add column if not exists wa_access_token    text,
  add column if not exists wa_phone_number_id text;

-- 2. Logos (public, so the bill page can show them) -------------------------
insert into storage.buckets (id, name, public)
values ('logos', 'logos', true)
on conflict (id) do update set public = true;

drop policy if exists "billcat_logos_owner" on storage.objects;
create policy "billcat_logos_owner" on storage.objects
  for all to authenticated
  using (bucket_id = 'logos' and name like auth.uid()::text || '.%')
  with check (bucket_id = 'logos' and name like auth.uid()::text || '.%');

-- 3. Bill PDFs (private) ----------------------------------------------------
insert into storage.buckets (id, name, public)
values ('bills', 'bills', false)
on conflict (id) do nothing;

drop policy if exists "billcat_bills_owner" on storage.objects;
create policy "billcat_bills_owner" on storage.objects
  for all to authenticated
  using (bucket_id = 'bills' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'bills' and (storage.foldername(name))[1] = auth.uid()::text);

-- Check (one row): expect 18 | true | false | 2
select
  (select count(*) from information_schema.columns
   where table_schema = 'public' and table_name = 'user_settings'
     and column_name in ('store_name','store_address','store_phone','store_email',
       'store_gstin','store_state','receipt_footer','tax_label','tax_rate',
       'currency_code','currency_symbol','invoice_layout','store_terms',
       'store_upi_id','branch_number','logo_url','wa_access_token','wa_phone_number_id'))
    as settings_columns,
  (select public from storage.buckets where id = 'logos') as logos_public,
  (select public from storage.buckets where id = 'bills') as bills_public,
  (select count(*) from pg_policies
   where schemaname = 'storage' and tablename = 'objects'
     and policyname in ('billcat_logos_owner', 'billcat_bills_owner')) as policies;

-- Rollback (only if ever needed):
-- drop policy if exists "billcat_bills_owner" on storage.objects;
-- drop policy if exists "billcat_logos_owner" on storage.objects;
-- delete from storage.buckets where id = 'bills';  -- only while it is empty
