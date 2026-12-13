create or replace function public.pp_touch() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'pp_projets' and tg_op = 'UPDATE' then
    if new.gestionnaire_id is distinct from old.gestionnaire_id and not public.pp_est_admin() then
      raise exception 'Seul l''administrateur peut changer le gestionnaire d''un projet';
    end if;
  end if;
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end $$;
revoke execute on function public.pp_touch() from public, anon, authenticated;
