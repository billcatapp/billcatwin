-- Run once in the Supabase SQL Editor (Project -> SQL Editor -> New query).
-- Safe to run again: it only adds the column if it is missing.
--
-- Return / exchange reason: the app saves the reason picked in the
-- Return / Exchange window ("Damaged", "Wrong size", ...) with the return
-- bill, so it prints on the receipt and syncs to your other computers.
-- Run this BEFORE installing the app version that has the new window,
-- otherwise returns that carry a reason cannot upload.

alter table transactions
  add column if not exists reason text not null default '';

-- Check: expect 1
select count(*) as reason_column
from information_schema.columns
where table_schema = 'public' and table_name = 'transactions'
  and column_name = 'reason';

-- Rollback (only if ever needed):
-- alter table transactions drop column if exists reason;
