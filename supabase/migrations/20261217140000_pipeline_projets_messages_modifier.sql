alter table public.pp_messages add column if not exists modifie_le timestamptz;

-- Seul l'auteur modifie son message, et seulement son texte et ses pièces jointes
create or replace function public.pp_msg_touch() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.projet_id := old.projet_id;
  new.auteur := old.auteur;
  new.created_at := old.created_at;
  new.destinataires := old.destinataires;
  new.modifie_le := now();
  return new;
end $$;
revoke execute on function public.pp_msg_touch() from public, anon, authenticated;
drop trigger if exists pp_messages_touch on public.pp_messages;
create trigger pp_messages_touch before update on public.pp_messages for each row execute function public.pp_msg_touch();

drop policy if exists pp_msg_update on public.pp_messages;
create policy pp_msg_update on public.pp_messages for update to authenticated
  using (auteur = auth.uid()) with check (auteur = auth.uid());
