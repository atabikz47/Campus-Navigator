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


-- Sample campus data (sections, locations, routes). Idempotent.
insert into sections (name) values ('Lecture Rooms') on conflict (name) do nothing;
insert into sections (name) values ('Examination Halls') on conflict (name) do nothing;
insert into sections (name) values ('Teachers'' Offices') on conflict (name) do nothing;
insert into sections (name) values ('Labs') on conflict (name) do nothing;
insert into sections (name) values ('Facilities') on conflict (name) do nothing;
insert into locations (section_id, name, building, floor, room, description, lat, lng) select s.id, 'Lecture Room A-101', 'Block A', 'Ground Floor', 'A-101', 'Seats 80. Projector and AC.', 31.52075, 74.35885 from sections s where s.name = 'Lecture Rooms' and not exists (select 1 from locations l where l.name = 'Lecture Room A-101');
insert into routes (location_id, waypoints) select l.id, '[[31.5204,74.3587],[31.52085,74.3591],[31.52085,74.358775],[31.52075,74.358775]]'::jsonb from locations l where l.name = 'Lecture Room A-101' on conflict (location_id) do nothing;
insert into locations (section_id, name, building, floor, room, description, lat, lng) select s.id, 'Lecture Room B-204', 'Block B', 'Floor 2', 'B-204', 'Seats 60. Smart board.', 31.5212, 74.3595 from sections s where s.name = 'Lecture Rooms' and not exists (select 1 from locations l where l.name = 'Lecture Room B-204');
insert into routes (location_id, waypoints) select l.id, '[[31.5204,74.3587],[31.52085,74.3591],[31.52085,74.3591],[31.5212,74.3591]]'::jsonb from locations l where l.name = 'Lecture Room B-204' on conflict (location_id) do nothing;
insert into locations (section_id, name, building, floor, room, description, lat, lng) select s.id, 'Main Examination Hall', 'Exam Block', 'Ground Floor', 'EH-1', 'Seats 300. Used for mid and final exams.', 31.5215, 74.359 from sections s where s.name = 'Examination Halls' and not exists (select 1 from locations l where l.name = 'Main Examination Hall');
insert into routes (location_id, waypoints) select l.id, '[[31.5204,74.3587],[31.52085,74.3591],[31.52085,74.35885],[31.5215,74.35885]]'::jsonb from locations l where l.name = 'Main Examination Hall' on conflict (location_id) do nothing;
insert into locations (section_id, name, building, floor, room, description, lat, lng) select s.id, 'Examination Hall 2', 'Exam Block', 'Floor 1', 'EH-2', 'Seats 120. Computer-based tests.', 31.5215, 74.3593 from sections s where s.name = 'Examination Halls' and not exists (select 1 from locations l where l.name = 'Examination Hall 2');
insert into routes (location_id, waypoints) select l.id, '[[31.5204,74.3587],[31.52085,74.3591],[31.52085,74.359],[31.5215,74.359]]'::jsonb from locations l where l.name = 'Examination Hall 2' on conflict (location_id) do nothing;
insert into locations (section_id, name, building, floor, room, description, lat, lng) select s.id, 'Dr. Ayesha Khan''s Office', 'Block A', 'Floor 1', 'A-110', 'Head of Computer Science. Open 10:00-14:00.', 31.52085, 74.3586 from sections s where s.name = 'Teachers'' Offices' and not exists (select 1 from locations l where l.name = 'Dr. Ayesha Khan''s Office');
insert into routes (location_id, waypoints) select l.id, '[[31.5204,74.3587],[31.52085,74.3591],[31.52085,74.35865],[31.52085,74.35865]]'::jsonb from locations l where l.name = 'Dr. Ayesha Khan''s Office' on conflict (location_id) do nothing;
insert into locations (section_id, name, building, floor, room, description, lat, lng) select s.id, 'Prof. Bilal Ahmed''s Office', 'Block B', 'Floor 1', 'B-105', 'Software Engineering faculty.', 31.52105, 74.35975 from sections s where s.name = 'Teachers'' Offices' and not exists (select 1 from locations l where l.name = 'Prof. Bilal Ahmed''s Office');
insert into routes (location_id, waypoints) select l.id, '[[31.5204,74.3587],[31.52085,74.3591],[31.52085,74.359225],[31.52105,74.359225]]'::jsonb from locations l where l.name = 'Prof. Bilal Ahmed''s Office' on conflict (location_id) do nothing;
insert into locations (section_id, name, building, floor, room, description, lat, lng) select s.id, 'Computer Lab 1', 'Block C', 'Ground Floor', 'C-001', '40 workstations. Programming labs.', 31.52, 74.3594 from sections s where s.name = 'Labs' and not exists (select 1 from locations l where l.name = 'Computer Lab 1');
insert into routes (location_id, waypoints) select l.id, '[[31.5204,74.3587],[31.52085,74.3591],[31.52085,74.35905],[31.52,74.35905]]'::jsonb from locations l where l.name = 'Computer Lab 1' on conflict (location_id) do nothing;
insert into locations (section_id, name, building, floor, room, description, lat, lng) select s.id, 'Networks Lab', 'Block C', 'Floor 1', 'C-102', 'Routers, switches and cabling bench.', 31.51985, 74.35975 from sections s where s.name = 'Labs' and not exists (select 1 from locations l where l.name = 'Networks Lab');
insert into routes (location_id, waypoints) select l.id, '[[31.5204,74.3587],[31.52085,74.3591],[31.52085,74.359225],[31.51985,74.359225]]'::jsonb from locations l where l.name = 'Networks Lab' on conflict (location_id) do nothing;
insert into locations (section_id, name, building, floor, room, description, lat, lng) select s.id, 'Library', 'Library Building', 'Ground Floor', 'LIB', 'Reading hall and book issue desk.', 31.5203, 74.3584 from sections s where s.name = 'Facilities' and not exists (select 1 from locations l where l.name = 'Library');
insert into routes (location_id, waypoints) select l.id, '[[31.5204,74.3587],[31.52085,74.3591],[31.52085,74.35855],[31.5203,74.35855]]'::jsonb from locations l where l.name = 'Library' on conflict (location_id) do nothing;
insert into locations (section_id, name, building, floor, room, description, lat, lng) select s.id, 'Cafeteria', 'Student Centre', 'Ground Floor', 'CAF', 'Open 08:00-17:00.', 31.5206, 74.3599 from sections s where s.name = 'Facilities' and not exists (select 1 from locations l where l.name = 'Cafeteria');
insert into routes (location_id, waypoints) select l.id, '[[31.5204,74.3587],[31.52085,74.3591],[31.52085,74.3593],[31.5206,74.3593]]'::jsonb from locations l where l.name = 'Cafeteria' on conflict (location_id) do nothing;


