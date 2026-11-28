-- Announcements (sent by admins) and an activity log (written by triggers)
-- that powers "Recent updates" and live notifications in the app.

create table if not exists announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists activity (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('added', 'updated', 'removed', 'route')),
  entity text not null check (entity in ('section', 'location', 'route')),
  name text not null,
  location_id uuid,
  created_at timestamptz not null default now()
);

alter table announcements enable row level security;
alter table activity enable row level security;

drop policy if exists "read announcements" on announcements;
drop policy if exists "admin write announcements" on announcements;
drop policy if exists "read activity" on activity;
create policy "read announcements" on announcements for select using (true);
create policy "admin write announcements" on announcements for all to authenticated
  using (is_admin()) with check (is_admin());
create policy "read activity" on activity for select using (true);

-- ---------- triggers that log every change ----------
create or replace function log_section_activity() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into activity (kind, entity, name) values ('added', 'section', new.name);
  elsif tg_op = 'UPDATE' and new.name is distinct from old.name then
    insert into activity (kind, entity, name) values ('updated', 'section', new.name);
  elsif tg_op = 'DELETE' then
    insert into activity (kind, entity, name) values ('removed', 'section', old.name);
  end if;
  return null;
end $$;

create or replace function log_location_activity() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into activity (kind, entity, name, location_id) values ('added', 'location', new.name, new.id);
  elsif tg_op = 'UPDATE' then
    insert into activity (kind, entity, name, location_id) values ('updated', 'location', new.name, new.id);
  elsif tg_op = 'DELETE' then
    insert into activity (kind, entity, name) values ('removed', 'location', old.name);
  end if;
  return null;
end $$;

create or replace function log_route_activity() returns trigger
language plpgsql security definer set search_path = public as $$
declare loc_name text;
begin
  select name into loc_name from locations where id = new.location_id;
  if loc_name is not null then
    insert into activity (kind, entity, name, location_id) values ('route', 'route', loc_name, new.location_id);
  end if;
  return null;
end $$;

drop trigger if exists section_activity on sections;
create trigger section_activity after insert or update or delete on sections
  for each row execute function log_section_activity();

drop trigger if exists location_activity on locations;
create trigger location_activity after insert or update or delete on locations
  for each row execute function log_location_activity();

drop trigger if exists route_activity on routes;
create trigger route_activity after insert or update on routes
  for each row execute function log_route_activity();

-- ---------- realtime ----------
do $$ begin
  alter publication supabase_realtime add table announcements;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table activity;
exception when duplicate_object then null; end $$;
