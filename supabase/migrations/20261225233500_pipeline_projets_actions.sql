-- Actions à faire : liste rapide par projet, transformée en tâche quand elle démarre
create table if not exists public.pp_actions (
  id uuid primary key default gen_random_uuid(),
  projet_id uuid not null references public.pp_projets(id) on delete cascade,
  titre text not null,
  responsable text default '',
  date_debut date,
  date_fin date,
  echeance date,
  note text default '',
  cree_par uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create index if not exists pp_actions_projet_idx on public.pp_actions(projet_id);
alter table public.pp_actions enable row level security;
create policy pp_actions_all on public.pp_actions for all to authenticated
  using (public.pp_peut_voir_projet(projet_id)) with check (public.pp_peut_voir_projet(projet_id));
revoke all on public.pp_actions from anon;
