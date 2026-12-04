-- ============================================================================
-- Quotations: price quotes for a customer (Utilities → Quotation), kept as
-- drafts while they are written and as a history once printed or saved as a
-- PDF, so a quote started on one till can be finished or found on another.
--
-- Shape mirrors `purchases`: one row per quotation, lines as JSON in `items`.
-- from_details (the shop) and to_details (the customer: name, phone, gstin,
-- address) are SNAPSHOTS taken when the quotation was written, so it keeps
-- reading the way it was sent whatever the shop's details say later.
--
-- No deleted / rev / synced columns, as on every synced table: those live
-- only in the app's local database. A delete there removes the row here.
--
-- The app sends every column with each upload. valid_till is yyyy-MM-dd
-- text, like purchases.invoice_date, so an unset date is '' not an error.
--
-- BEFORE RUNNING: the Mac app uses this same Supabase project. If this
-- returns any rows, a `quotations` table already exists — stop and tell
-- the developer, because `create table if not exists` would keep it as is
-- and the Windows app's uploads would not match it:
--   select column_name, data_type from information_schema.columns
--   where table_schema = 'public' and table_name = 'quotations';
--
-- Until this has been run, quotations still save on each PC; they upload
-- on the first sync after it. Run this whole file once in the Supabase SQL
-- Editor. Safe to re-run.
-- ============================================================================

create table if not exists quotations (
  id           text        primary key,
  user_id      uuid        not null,
  number       text        not null default '',
  status       text        not null default 'draft',
  valid_till   text        not null default '',
  from_details jsonb       not null default '{}'::jsonb,
  to_details   jsonb       not null default '{}'::jsonb,
  list_title   text        not null default '',
  items        jsonb       not null default '[]'::jsonb,
  gst_on       boolean     not null default true,
  total        numeric     not null default 0,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

-- Always read for one shop; the history lists newest first.
create index if not exists quotations_user_created_at_idx
  on quotations (user_id, created_at);

-- Row-Level Security: same owner-only rule as every other user-data table
-- (see enable_rls_owner_policies.sql). "for all" covers DELETE as well.
alter table quotations enable row level security;
drop policy if exists "owner_all_quotations" on quotations;
create policy "owner_all_quotations" on quotations
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- No realtime publication: BillCat picks quotations up on its regular pull
-- (on start, on reconnect, and every 15 s to 3 min), not over the live
-- channel the other tables share.

-- Check: expect column_count = 13, policy_count = 1.
select
  (select count(*) from information_schema.columns
    where table_schema = 'public' and table_name = 'quotations') as column_count,
  (select count(*) from pg_policies
    where schemaname = 'public' and tablename = 'quotations') as policy_count;

-- ── ROLLBACK ─────────────────────────────────────────────────────────────────
-- drop policy if exists "owner_all_quotations" on quotations;
-- drop table if exists quotations;
