-- 37_realtime_os.sql
-- Faz o tempo real (Realtime) entregar corretamente cancelamentos e exclusões
-- de OS para as telas do técnico e do administrativo.

-- 1) Garante que as tabelas estão na publicação do Realtime.
do $$
declare t text;
begin
  foreach t in array array['ordens_servico','execucoes_os','perfis'] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- 2) Eventos de UPDATE/DELETE passam a trazer a linha completa
--    (empresa_id, tecnico_id, status...) e não só o id.
alter table public.ordens_servico replica identity full;
alter table public.execucoes_os   replica identity full;
