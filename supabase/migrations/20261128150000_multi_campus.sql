-- Multi-campus support: every section belongs to a campus ('isb', 'wah', ...).
-- Locations get a "verified" flag: false means the map pin has not been
-- surveyed yet and sits at the campus centre.

alter table sections add column if not exists campus text not null default 'isb';
alter table sections drop constraint if exists sections_name_key;
do $$ begin
  alter table sections add constraint sections_campus_name_key unique (campus, name);
exception when duplicate_object or duplicate_table then null; end $$;

alter table locations add column if not exists verified boolean not null default true;

-- Announcements: null campus means "all campuses".
alter table announcements add column if not exists campus text;

alter table activity add column if not exists campus text;

-- Activity triggers now record the campus too.
create or replace function log_section_activity() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into activity (kind, entity, name, campus) values ('added', 'section', new.name, new.campus);
  elsif tg_op = 'UPDATE' and new.name is distinct from old.name then
    insert into activity (kind, entity, name, campus) values ('updated', 'section', new.name, new.campus);
  elsif tg_op = 'DELETE' then
    insert into activity (kind, entity, name, campus) values ('removed', 'section', old.name, old.campus);
  end if;
  return null;
end $$;

create or replace function log_location_activity() returns trigger
language plpgsql security definer set search_path = public as $$
declare c text;
begin
  select campus into c from sections where id = coalesce(new.section_id, old.section_id);
  if tg_op = 'INSERT' then
    insert into activity (kind, entity, name, location_id, campus) values ('added', 'location', new.name, new.id, c);
  elsif tg_op = 'UPDATE' then
    insert into activity (kind, entity, name, location_id, campus) values ('updated', 'location', new.name, new.id, c);
  elsif tg_op = 'DELETE' then
    insert into activity (kind, entity, name, campus) values ('removed', 'location', old.name, c);
  end if;
  return null;
end $$;

create or replace function log_route_activity() returns trigger
language plpgsql security definer set search_path = public as $$
declare loc_name text; c text;
begin
  select l.name, s.campus into loc_name, c
    from locations l join sections s on s.id = l.section_id where l.id = new.location_id;
  if loc_name is not null then
    insert into activity (kind, entity, name, location_id, campus) values ('route', 'route', loc_name, new.location_id, c);
  end if;
  return null;
end $$;
