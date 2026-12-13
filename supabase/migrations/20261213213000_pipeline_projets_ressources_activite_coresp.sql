alter table public.pp_activites
  add column if not exists ressources_activite jsonb not null default '[]'::jsonb,
  add column if not exists co_responsables jsonb not null default '[]'::jsonb;
