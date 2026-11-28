-- Run this in the Supabase SQL editor (safe to re-run).
-- Tables: profiles (roles), sections, locations, routes.

-- ---------- profiles: one row per user, with a role ----------
create table if not exists profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  role text not null default 'user' check (role in ('admin', 'user'))
);

-- Every new signup (email or Google) automatically gets role 'user'.
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, email) values (new.id, new.email) on conflict do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

create or replace function is_admin() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'admin');
$$;

-- ---------- campus data ----------
create table if not exists sections (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz default now()
);

create table if not exists locations (
  id uuid primary key default gen_random_uuid(),
  section_id uuid not null references sections(id) on delete cascade,
  name text not null,
  building text default '',
  floor text default '',
  room text default '',
  description text default '',
  lat double precision not null,
  lng double precision not null,
  created_at timestamptz default now()
);

create table if not exists routes (
  id uuid primary key default gen_random_uuid(),
  location_id uuid not null unique references locations(id) on delete cascade,
  waypoints jsonb not null default '[]'
);

alter table profiles enable row level security;
alter table sections enable row level security;
alter table locations enable row level security;
alter table routes enable row level security;

drop policy if exists "read own profile" on profiles;
create policy "read own profile" on profiles for select to authenticated using (id = auth.uid());

-- Everyone (including guests) can read campus data; only admins can write.
drop policy if exists "read sections" on sections;
drop policy if exists "read locations" on locations;
drop policy if exists "read routes" on routes;
create policy "read sections" on sections for select using (true);
create policy "read locations" on locations for select using (true);
create policy "read routes" on routes for select using (true);

drop policy if exists "admin write sections" on sections;
drop policy if exists "admin write locations" on locations;
drop policy if exists "admin write routes" on routes;
create policy "admin write sections" on sections for all to authenticated using (is_admin()) with check (is_admin());
create policy "admin write locations" on locations for all to authenticated using (is_admin()) with check (is_admin());
create policy "admin write routes" on routes for all to authenticated using (is_admin()) with check (is_admin());

-- Realtime: lets the app send a notification when a location is added.
do $$ begin
  alter publication supabase_realtime add table locations;
exception when duplicate_object then null; end $$;

-- ---------- make yourself admin (after signing up once) ----------
-- update profiles set role = 'admin' where email = 'your-admin@email.com';
