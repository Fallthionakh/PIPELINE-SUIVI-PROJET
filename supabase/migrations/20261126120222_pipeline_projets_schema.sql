-- Pipeline Suivi de Projet : admin > gestionnaires > membres, isolation par projet
create table public.pp_profils (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  nom text not null,
  role text not null check (role in ('admin','gestionnaire','membre')),
  gestionnaire_id uuid references public.pp_profils(user_id) on delete set null,
  fonction text default '',
  actif boolean not null default true,
  created_by uuid,
  created_at timestamptz not null default now()
);

create table public.pp_projets (
  id uuid primary key default gen_random_uuid(),
  gestionnaire_id uuid not null references public.pp_profils(user_id) on delete restrict,
  nom text not null,
  description text default '',
  responsable text default '',
  statut text not null default 'a_faire',
  date_debut date,
  date_fin date,
  budget numeric,
  resultat text default '',
  ressources jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by uuid
);
create index on public.pp_projets(gestionnaire_id);

create table public.pp_membres (
  projet_id uuid not null references public.pp_projets(id) on delete cascade,
  user_id uuid not null references public.pp_profils(user_id) on delete cascade,
  added_at timestamptz not null default now(),
  primary key (projet_id, user_id)
);
create index on public.pp_membres(user_id);

create table public.pp_activites (
  id uuid primary key default gen_random_uuid(),
  projet_id uuid not null references public.pp_projets(id) on delete cascade,
  titre text not null,
  responsable text default '',
  statut text not null default 'a_faire',
  date_debut date,
  date_fin date,
  resultat text default '',
  taches jsonb not null default '[]'::jsonb,
  allocations jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by uuid
);
create index on public.pp_activites(projet_id);

create table public.pp_responsables (
  id uuid primary key default gen_random_uuid(),
  gestionnaire_id uuid not null references public.pp_profils(user_id) on delete cascade,
  nom text not null,
  fonction text default '',
  created_at timestamptz not null default now()
);
create index on public.pp_responsables(gestionnaire_id);

-- Fonctions d'accès (security definer, search_path fixé)
create or replace function public.pp_mon_role() returns text
language sql stable security definer set search_path = public as $$
  select role from public.pp_profils where user_id = auth.uid() and actif
$$;

create or replace function public.pp_est_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select role = 'admin' from public.pp_profils where user_id = auth.uid() and actif), false)
$$;

-- Espace = gestionnaire auquel l'utilisateur appartient (lui-même s'il est gestionnaire ou admin)
create or replace function public.pp_mon_espace() returns uuid
language sql stable security definer set search_path = public as $$
  select case when role = 'membre' then gestionnaire_id else user_id end
  from public.pp_profils where user_id = auth.uid() and actif
$$;

create or replace function public.pp_peut_voir_projet(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.pp_profils me
    where me.user_id = auth.uid() and me.actif and (
      me.role = 'admin'
      or exists (select 1 from public.pp_projets pr where pr.id = p and pr.gestionnaire_id = me.user_id)
      or exists (select 1 from public.pp_membres m where m.projet_id = p and m.user_id = me.user_id)
    )
  )
$$;

create or replace function public.pp_gere_projet(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.pp_est_admin() or exists (
    select 1 from public.pp_projets pr join public.pp_profils me on me.user_id = pr.gestionnaire_id
    where pr.id = p and pr.gestionnaire_id = auth.uid() and me.actif)
$$;

-- Personnes visibles : soi, ses membres, les membres et gestionnaires des projets partagés
create or replace function public.pp_peut_voir_profil(u uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select u = auth.uid()
    or public.pp_est_admin()
    or exists (select 1 from public.pp_profils p where p.user_id = u and p.gestionnaire_id = auth.uid() and public.pp_mon_role() = 'gestionnaire')
    or exists (
      select 1 from public.pp_projets pr
      where public.pp_peut_voir_projet(pr.id)
        and (pr.gestionnaire_id = u or exists (select 1 from public.pp_membres m where m.projet_id = pr.id and m.user_id = u)))
$$;

-- Le gestionnaire propriétaire ne peut être changé que par l'admin ; horodatage
create or replace function public.pp_touch() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'pp_projets' and tg_op = 'UPDATE'
     and new.gestionnaire_id is distinct from old.gestionnaire_id and not public.pp_est_admin() then
    raise exception 'Seul l''administrateur peut changer le gestionnaire d''un projet';
  end if;
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end $$;
create trigger pp_projets_touch before update on public.pp_projets for each row execute function public.pp_touch();
create trigger pp_activites_touch before insert or update on public.pp_activites for each row execute function public.pp_touch();

alter table public.pp_profils enable row level security;
alter table public.pp_projets enable row level security;
alter table public.pp_membres enable row level security;
alter table public.pp_activites enable row level security;
alter table public.pp_responsables enable row level security;

-- Profils : lecture selon visibilité ; écriture uniquement par la fonction serveur
create policy pp_profils_select on public.pp_profils for select to authenticated using (public.pp_peut_voir_profil(user_id));

-- Projets
create policy pp_projets_select on public.pp_projets for select to authenticated using (public.pp_peut_voir_projet(id));
create policy pp_projets_insert on public.pp_projets for insert to authenticated
  with check (public.pp_mon_role() in ('admin','gestionnaire') and gestionnaire_id = auth.uid());
create policy pp_projets_update on public.pp_projets for update to authenticated
  using (public.pp_peut_voir_projet(id)) with check (public.pp_peut_voir_projet(id));
create policy pp_projets_delete on public.pp_projets for delete to authenticated using (public.pp_gere_projet(id));

-- Membres d'un projet : le gestionnaire rattache ses propres membres
create policy pp_membres_select on public.pp_membres for select to authenticated using (public.pp_peut_voir_projet(projet_id));
create policy pp_membres_insert on public.pp_membres for insert to authenticated
  with check (public.pp_gere_projet(projet_id) and exists (
    select 1 from public.pp_profils p join public.pp_projets pr on pr.id = projet_id
    where p.user_id = pp_membres.user_id and p.actif
      and (public.pp_est_admin() or p.gestionnaire_id = pr.gestionnaire_id)));
create policy pp_membres_delete on public.pp_membres for delete to authenticated using (public.pp_gere_projet(projet_id));

-- Activités : tous ceux qui voient le projet peuvent intervenir
create policy pp_activites_all on public.pp_activites for all to authenticated
  using (public.pp_peut_voir_projet(projet_id)) with check (public.pp_peut_voir_projet(projet_id));

-- Liste des responsables : partagée dans l'espace du gestionnaire
create policy pp_resp_all on public.pp_responsables for all to authenticated
  using (gestionnaire_id = public.pp_mon_espace() or public.pp_est_admin())
  with check (gestionnaire_id = public.pp_mon_espace() or public.pp_est_admin());

revoke execute on function public.pp_touch() from public, anon, authenticated;
revoke all on public.pp_profils, public.pp_projets, public.pp_membres, public.pp_activites, public.pp_responsables from anon;

-- Super-administrateur
insert into public.pp_profils (user_id, email, nom, role)
select id, email, 'Administrateur', 'admin' from auth.users where lower(email) = 'wommatsn@gmail.com';
