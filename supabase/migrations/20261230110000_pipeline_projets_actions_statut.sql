-- Actions à faire : statut (tableau à colonnes) et activité de rattachement
alter table public.pp_actions add column if not exists statut text not null default 'a_faire';
alter table public.pp_actions drop constraint if exists pp_actions_statut_chk;
alter table public.pp_actions add constraint pp_actions_statut_chk check (statut in ('a_faire','en_cours','en_retard','effectue','suspendu','annule'));
alter table public.pp_actions add column if not exists activite_id uuid references public.pp_activites(id) on delete set null;
create index if not exists pp_actions_activite_idx on public.pp_actions(activite_id);
