-- Documents des projets (fichiers dans le stockage Supabase, bucket privé pp-documents)
create table if not exists public.pp_documents (
  id uuid primary key default gen_random_uuid(),
  projet_id uuid not null references public.pp_projets(id) on delete cascade,
  nom text not null,
  chemin text not null,
  type text default '',
  taille bigint default 0,
  ajoute_par uuid default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists pp_documents_projet_idx on public.pp_documents(projet_id);
alter table public.pp_documents enable row level security;

create policy pp_docs_select on public.pp_documents for select to authenticated using (public.pp_peut_voir_projet(projet_id));
create policy pp_docs_insert on public.pp_documents for insert to authenticated
  with check (public.pp_peut_voir_projet(projet_id) and ajoute_par = auth.uid());
create policy pp_docs_update on public.pp_documents for update to authenticated
  using (public.pp_peut_voir_projet(projet_id)) with check (public.pp_peut_voir_projet(projet_id));
create policy pp_docs_delete on public.pp_documents for delete to authenticated
  using (ajoute_par = auth.uid() or public.pp_gere_projet(projet_id));
revoke all on public.pp_documents from anon;

-- Accès aux fichiers : le premier dossier du chemin est l'identifiant du projet
create or replace function public.pp_doc_ok(p_name text) returns boolean
language plpgsql stable security definer set search_path = public as $$
begin
  return public.pp_peut_voir_projet(split_part(p_name, '/', 1)::uuid);
exception when others then
  return false;
end $$;
revoke execute on function public.pp_doc_ok(text) from public, anon;
grant execute on function public.pp_doc_ok(text) to authenticated;

insert into storage.buckets (id, name, public, file_size_limit)
values ('pp-documents', 'pp-documents', false, 52428800)
on conflict (id) do nothing;

create policy pp_docs_obj_select on storage.objects for select to authenticated
  using (bucket_id = 'pp-documents' and public.pp_doc_ok(name));
create policy pp_docs_obj_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'pp-documents' and public.pp_doc_ok(name));
create policy pp_docs_obj_update on storage.objects for update to authenticated
  using (bucket_id = 'pp-documents' and public.pp_doc_ok(name));
create policy pp_docs_obj_delete on storage.objects for delete to authenticated
  using (bucket_id = 'pp-documents' and public.pp_doc_ok(name));
