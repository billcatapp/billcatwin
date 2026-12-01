-- ============================================================================
-- Account numbers: every BillCat account gets a 6-digit number in sign-up
-- order — 000001, 000002, … — shown as the Account ID on the Profile page,
-- so support can find a shop by it.
--
-- Accounts that exist now are numbered by when they signed up; every new
-- sign-up gets the next number automatically. Each account can read only its
-- own number. No existing table is changed.
--
-- The app shows a dash for the Account ID until this has been run, so it can
-- be run before or after installing the update.
--
-- Run this once in the Supabase SQL Editor
-- (Project -> SQL Editor -> New query -> paste -> Run). Safe to re-run:
-- an account that already has a number keeps it.
-- ============================================================================

create sequence if not exists public.account_no_seq;

create table if not exists public.account_numbers (
  user_id uuid primary key references auth.users (id) on delete cascade,
  account_no bigint not null unique
    default nextval('public.account_no_seq'),
  created_at timestamptz not null default now()
);

-- Accounts without a number yet, oldest sign-up first, after any numbers
-- already given out.
insert into public.account_numbers (user_id, account_no)
select u.id,
       coalesce((select max(account_no) from public.account_numbers), 0)
         + row_number() over (order by u.created_at, u.id)
from auth.users u
where not exists (
  select 1 from public.account_numbers a where a.user_id = u.id
);

-- The next sign-up continues after the highest number given out.
select setval(
  'public.account_no_seq',
  greatest((select coalesce(max(account_no), 0) from public.account_numbers), 1),
  (select count(*) > 0 from public.account_numbers)
);

-- Every new sign-up gets the next number.
create or replace function public.assign_account_number()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.account_numbers (user_id)
  values (new.id)
  on conflict (user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_account_number on auth.users;
create trigger on_auth_user_created_account_number
  after insert on auth.users
  for each row execute function public.assign_account_number();

-- Each account can read its own number, and nothing else.
alter table public.account_numbers enable row level security;
drop policy if exists "Users can read their own account number"
  on public.account_numbers;
create policy "Users can read their own account number"
  on public.account_numbers for select
  using (auth.uid() = user_id);

-- ── ROLLBACK ─────────────────────────────────────────────────────────────────
-- drop trigger if exists on_auth_user_created_account_number on auth.users;
-- drop function if exists public.assign_account_number();
-- drop table if exists public.account_numbers;
-- drop sequence if exists public.account_no_seq;
