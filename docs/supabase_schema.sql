-- Supabase Schema & Row Level Security (RLS) für bastelprojekt_app
-- Im Supabase SQL Editor ausführen.
-- Alle Nutzdaten in `encrypted_data` sind client-seitig mit AES-256 verschlüsselt;
-- der Wiederherstellungsschlüssel verlässt niemals das Gerät.

-- 1. Haupttabellen (verschlüsselte Blobs pro Gerät)
create table if not exists public.projects (
  id text primary key,
  device_id text not null,
  owner_id uuid default auth.uid(),
  encrypted_data text not null,
  updated_at timestamptz not null default now()
);

create table if not exists public.materials (
  id text primary key,
  device_id text not null,
  owner_id uuid default auth.uid(),
  encrypted_data text not null,
  updated_at timestamptz not null default now()
);

create table if not exists public.templates (
  id text primary key,
  device_id text not null,
  owner_id uuid default auth.uid(),
  encrypted_data text not null,
  updated_at timestamptz not null default now()
);

-- 2. Berechtigungstabellen (Teilen & Rollen)
create table if not exists public.project_permissions (
  id uuid primary key default gen_random_uuid(),
  project_id text not null,
  user_id text not null,
  role text not null check (role in ('view', 'comment', 'edit')),
  owner_id uuid default auth.uid(),
  created_at timestamptz not null default now(),
  unique (project_id, user_id)
);

create table if not exists public.material_permissions (
  id uuid primary key default gen_random_uuid(),
  material_id text not null,
  user_id text not null,
  role text not null check (role in ('view', 'edit')),
  owner_id uuid default auth.uid(),
  created_at timestamptz not null default now(),
  unique (material_id, user_id)
);

-- 3. Fehlende Spalten bei bereits existierenden Tabellen idempotent ergänzen
alter table public.projects add column if not exists owner_id uuid default auth.uid();
alter table public.materials add column if not exists owner_id uuid default auth.uid();
alter table public.templates add column if not exists owner_id uuid default auth.uid();
alter table public.project_permissions add column if not exists owner_id uuid default auth.uid();
alter table public.material_permissions add column if not exists owner_id uuid default auth.uid();

-- 4. Row Level Security aktivieren
alter table public.projects enable row level security;
alter table public.materials enable row level security;
alter table public.templates enable row level security;
alter table public.project_permissions enable row level security;
alter table public.material_permissions enable row level security;

-- 4b. DML-Rechte für angemeldete Nutzer & Service Role setzen (ohne anon!)
grant usage on schema public to authenticated, service_role;
grant select, insert, update, delete on table
  public.projects,
  public.materials,
  public.templates,
  public.project_permissions,
  public.material_permissions
to authenticated, service_role;

-- 5. RLS-Policies für `projects`
drop policy if exists "projects_owner_all" on public.projects;
create policy "projects_owner_all" on public.projects
  for all to authenticated
  using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);

-- 6. RLS-Policies für `materials`
drop policy if exists "materials_owner_all" on public.materials;
create policy "materials_owner_all" on public.materials
  for all to authenticated
  using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);

-- 7. RLS-Policies für `templates`
drop policy if exists "templates_owner_all" on public.templates;
create policy "templates_owner_all" on public.templates
  for all to authenticated
  using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);

-- 8. RLS-Policies für `project_permissions`
drop policy if exists "project_permissions_owner_all" on public.project_permissions;
drop policy if exists "project_permissions_member_read" on public.project_permissions;
drop policy if exists "project_permissions_select" on public.project_permissions;
drop policy if exists "project_permissions_owner_insert" on public.project_permissions;
drop policy if exists "project_permissions_owner_update" on public.project_permissions;
drop policy if exists "project_permissions_owner_delete" on public.project_permissions;

create policy "project_permissions_select" on public.project_permissions
  for select to authenticated
  using (
    (select auth.uid()) = owner_id
    or user_id = (select auth.uid())::text
    or user_id = ((select auth.jwt()) ->> 'email')
  );

create policy "project_permissions_owner_insert" on public.project_permissions
  for insert to authenticated
  with check ((select auth.uid()) = owner_id);

create policy "project_permissions_owner_update" on public.project_permissions
  for update to authenticated
  using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);

create policy "project_permissions_owner_delete" on public.project_permissions
  for delete to authenticated
  using ((select auth.uid()) = owner_id);

-- 9. RLS-Policies für `material_permissions`
drop policy if exists "material_permissions_owner_all" on public.material_permissions;
drop policy if exists "material_permissions_member_read" on public.material_permissions;
drop policy if exists "material_permissions_select" on public.material_permissions;
drop policy if exists "material_permissions_owner_insert" on public.material_permissions;
drop policy if exists "material_permissions_owner_update" on public.material_permissions;
drop policy if exists "material_permissions_owner_delete" on public.material_permissions;

create policy "material_permissions_select" on public.material_permissions
  for select to authenticated
  using (
    (select auth.uid()) = owner_id
    or user_id = (select auth.uid())::text
    or user_id = ((select auth.jwt()) ->> 'email')
  );

create policy "material_permissions_owner_insert" on public.material_permissions
  for insert to authenticated
  with check ((select auth.uid()) = owner_id);

create policy "material_permissions_owner_update" on public.material_permissions
  for update to authenticated
  using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);

create policy "material_permissions_owner_delete" on public.material_permissions
  for delete to authenticated
  using ((select auth.uid()) = owner_id);

-- 10. Selbstständige Konto-Löschung (Store-Pflicht für App Store & Play Store)
create or replace function public.delete_user()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Not authenticated';
  end if;
  delete from public.project_permissions where owner_id = uid or user_id = uid::text;
  delete from public.material_permissions where owner_id = uid or user_id = uid::text;
  delete from public.projects where owner_id = uid;
  delete from public.materials where owner_id = uid;
  delete from public.templates where owner_id = uid;
  delete from storage.objects where bucket_id = 'bastelbuch-photos' and owner = uid;
  delete from auth.users where id = uid;
end;
$$;

revoke all on function public.delete_user() from public;
grant execute on function public.delete_user() to authenticated;

-- 11. Verschlüsselter Foto-Sync (Supabase Storage Bucket + RLS)
insert into storage.buckets (id, name, public)
values ('bastelbuch-photos', 'bastelbuch-photos', false)
on conflict (id) do nothing;

drop policy if exists "bastelbuch_photos_owner_select" on storage.objects;
create policy "bastelbuch_photos_owner_select" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'bastelbuch-photos'
    and (select auth.uid())::text = (storage.foldername(name))[1]
  );

drop policy if exists "bastelbuch_photos_owner_insert" on storage.objects;
create policy "bastelbuch_photos_owner_insert" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'bastelbuch-photos'
    and (select auth.uid())::text = (storage.foldername(name))[1]
  );

drop policy if exists "bastelbuch_photos_owner_update" on storage.objects;
create policy "bastelbuch_photos_owner_update" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'bastelbuch-photos'
    and (select auth.uid())::text = (storage.foldername(name))[1]
  );

drop policy if exists "bastelbuch_photos_owner_delete" on storage.objects;
create policy "bastelbuch_photos_owner_delete" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'bastelbuch-photos'
    and (select auth.uid())::text = (storage.foldername(name))[1]
  );
