alter table public.pp_documents
  add column if not exists activite_id uuid references public.pp_activites(id) on delete set null,
  add column if not exists tache_id text;
create index if not exists pp_documents_activite_idx on public.pp_documents(activite_id);
