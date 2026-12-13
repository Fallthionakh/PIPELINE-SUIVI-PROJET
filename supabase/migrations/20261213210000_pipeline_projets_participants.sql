alter table public.pp_activites add column if not exists participants jsonb not null default '[]'::jsonb;
