-- ============================================================================
-- Piece codes: a barcode of its own for every single piece of a product
-- (Inventory → ⋮ → Print piece labels), so a piece brought back can be
-- scanned at Return/Exchange and the exact bill it was sold on opens.
--
-- One row per piece: its code (12 digits, BillCat's own 200 series, printed
-- as EAN-13) and the product (and variant) it is a piece of. Rows are only
-- ever added, never changed. Whether a piece is sold or back in stock is NOT
-- kept here: it is read from the bills, whose lines carry the piece codes
-- they sold or took back (inside transactions.items, so no change there).
--
-- No deleted / rev / synced columns, as on every synced table: those live
-- only in the app's local database.
--
-- BEFORE RUNNING: the Mac app uses this same Supabase project. If this
-- returns any rows, a `product_units` table already exists — stop and tell
-- the developer:
--   select column_name, data_type from information_schema.columns
--   where table_schema = 'public' and table_name = 'product_units';
--
-- Until this has been run, piece labels still print and work on the PC that
-- printed them; their codes upload on the first sync after it. Run this
-- whole file once in the Supabase SQL Editor. Safe to re-run.
-- ============================================================================

create table if not exists product_units (
  user_id     uuid        not null,
  code        text        not null,
  product_id  text        not null,
  variant_id  text        not null default '',
  created_at  timestamptz not null default now(),
  primary key (user_id, code)
);

-- Each pull asks only for the codes added since the last one.
create index if not exists product_units_user_created_at_idx
  on product_units (user_id, created_at);

-- Row-Level Security: same owner-only rule as every other user-data table
-- (see enable_rls_owner_policies.sql).
alter table product_units enable row level security;
drop policy if exists "owner_all_product_units" on product_units;
create policy "owner_all_product_units" on product_units
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- No realtime publication: BillCat picks new codes up on its regular pull
-- (on start, on reconnect, and every 15 s to 3 min).

-- Check: expect column_count = 5, policy_count = 1.
select
  (select count(*) from information_schema.columns
    where table_schema = 'public' and table_name = 'product_units') as column_count,
  (select count(*) from pg_policies
    where schemaname = 'public' and tablename = 'product_units') as policy_count;

-- ── ROLLBACK ─────────────────────────────────────────────────────────────────
-- drop policy if exists "owner_all_product_units" on product_units;
-- drop table if exists product_units;
