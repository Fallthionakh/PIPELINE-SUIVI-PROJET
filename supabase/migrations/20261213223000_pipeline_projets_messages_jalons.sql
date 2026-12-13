-- Messagerie de projet : à toute l'équipe (destinataires vide) ou à des personnes choisies
create table if not exists public.pp_messages (
  id uuid primary key default gen_random_uuid(),
  projet_id uuid not null references public.pp_projets(id) on delete cascade,
  auteur uuid not null default auth.uid(),
  destinataires uuid[] not null default '{}',
  texte text not null default '',
  pieces jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists pp_messages_projet_idx on public.pp_messages(projet_id, created_at desc);
alter table public.pp_messages enable row level security;
create policy pp_msg_select on public.pp_messages for select to authenticated
  using (public.pp_peut_voir_projet(projet_id)
         and (cardinality(destinataires) = 0 or auteur = auth.uid() or auth.uid() = any(destinataires)));
create policy pp_msg_insert on public.pp_messages for insert to authenticated
  with check (public.pp_peut_voir_projet(projet_id) and auteur = auth.uid());
create policy pp_msg_delete on public.pp_messages for delete to authenticated using (auteur = auth.uid());
revoke all on public.pp_messages from anon;

create table if not exists public.pp_messages_lus (
  message_id uuid not null references public.pp_messages(id) on delete cascade,
  user_id uuid not null default auth.uid(),
  lu_at timestamptz not null default now(),
  primary key (message_id, user_id)
);
alter table public.pp_messages_lus enable row level security;
create policy pp_lus_select on public.pp_messages_lus for select to authenticated using (user_id = auth.uid());
create policy pp_lus_insert on public.pp_messages_lus for insert to authenticated with check (user_id = auth.uid());
revoke all on public.pp_messages_lus from anon;

-- Jalons du projet
create table if not exists public.pp_jalons (
  id uuid primary key default gen_random_uuid(),
  projet_id uuid not null references public.pp_projets(id) on delete cascade,
  titre text not null,
  type text not null default 'livrable',
  date_debut date,
  duree_jours integer,
  date_limite date,
  responsable text default '',
  statut text not null default 'a_venir',
  note text default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists pp_jalons_projet_idx on public.pp_jalons(projet_id);
alter table public.pp_jalons enable row level security;
create policy pp_jalons_all on public.pp_jalons for all to authenticated
  using (public.pp_peut_voir_projet(projet_id)) with check (public.pp_peut_voir_projet(projet_id));
revoke all on public.pp_jalons from anon;
