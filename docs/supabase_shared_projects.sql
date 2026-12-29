-- Live-Projekt-Sharing über Projekt-Code (`shared_projects`)
-- Im Supabase SQL Editor ausführen.
-- Der Inhalt in `encrypted_blob` ist clientseitig mit dem Projekt-Code verschlüsselt.

create table if not exists public.shared_projects (
  share_code_hash text primary key,
  owner_id uuid default auth.uid(),
  encrypted_blob text not null,
  updated_at timestamptz not null default now()
);

alter table public.shared_projects enable row level security;

grant usage on schema public to authenticated, service_role;
grant select, insert, update, delete on table public.shared_projects
  to authenticated, service_role;

drop policy if exists "shared_projects_select_auth" on public.shared_projects;
create policy "shared_projects_select_auth" on public.shared_projects
  for select to authenticated
  using (true);

drop policy if exists "shared_projects_owner_write" on public.shared_projects;
create policy "shared_projects_owner_write" on public.shared_projects
  for insert to authenticated
  with check ((select auth.uid()) = owner_id);

drop policy if exists "shared_projects_owner_update" on public.shared_projects;
drop policy if exists "shared_projects_collab_update" on public.shared_projects;
create policy "shared_projects_collab_update" on public.shared_projects
  for update to authenticated
  using (true)
  with check (true);

drop policy if exists "shared_projects_owner_delete" on public.shared_projects;
create policy "shared_projects_owner_delete" on public.shared_projects
  for delete to authenticated
  using ((select auth.uid()) = owner_id);
