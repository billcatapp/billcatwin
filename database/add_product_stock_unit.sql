-- Run once in the Supabase SQL Editor (Project -> SQL Editor -> New query).
-- Safe to run again: it only adds the column if it is missing.
--
-- Stock unit: Add Product now saves how stock is counted (pcs, kg, box ...).
-- Products counted in pcs sync without this column, but any other unit
-- cannot upload until it exists. Run this BEFORE installing the app version
-- that has the new Add Product screen.

alter table products
  add column if not exists unit text not null default 'pcs';

-- Check: expect one row named unit.
select column_name from information_schema.columns
  where table_name = 'products' and column_name = 'unit';

-- Undo (only if needed):
-- alter table products drop column if exists unit;
