-- Expression des besoins d'un projet : ressources humaines et équipements.
-- Le besoin financier se calcule dans l'application à partir de ces lignes.
create table if not exists public.pp_besoins (
  id uuid primary key default gen_random_uuid(),
  projet_id uuid not null references public.pp_projets(id) on delete cascade,
  genre text not null check (genre in ('rh','equipement')),
  categorie text not null default '',      -- RH : catégorie de personnel ; équipement : type
  denomination text not null default '',   -- équipement
  modele text not null default '',         -- équipement
  nombre numeric not null default 1 check (nombre >= 0),
  montant numeric not null default 0 check (montant >= 0), -- RH : rémunération mensuelle ; équipement : coût d'acquisition unitaire
  duree_mois numeric not null default 12 check (duree_mois >= 0), -- RH uniquement
  note text not null default '',
  cree_par uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists pp_besoins_projet_idx on public.pp_besoins(projet_id);
alter table public.pp_besoins enable row level security;
drop policy if exists pp_besoins_all on public.pp_besoins;
create policy pp_besoins_all on public.pp_besoins for all to authenticated
  using (public.pp_peut_voir_projet(projet_id)) with check (public.pp_peut_voir_projet(projet_id));
revoke all on public.pp_besoins from anon;
grant select, insert, update, delete on public.pp_besoins to authenticated;
