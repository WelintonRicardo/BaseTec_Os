-- 22_tempo_servico_aprendido.sql
-- O planejador de rotas passa a usar o tempo REAL que cada tipo de serviço
-- costuma levar na sua empresa (mediana dos últimos 120 dias, mínimo de
-- 3 atendimentos concluídos), em vez de um tempo fixo.
-- Seguro para rodar mais de uma vez.

alter table public.empresa_config_rotas
  add column if not exists aprender_tempo_servico boolean not null default true;

create or replace function public.tempo_medio_por_servico()
returns table (tipo text, minutos integer, amostras integer)
language sql
stable
security definer
set search_path = public
as $$
  select lower(trim(o.tipo_servico))                              as tipo,
         round(percentile_cont(0.5) within group (
           order by extract(epoch from (e.fim_execucao - e.inicio_execucao)) / 60.0
         ))::integer                                              as minutos,
         count(*)::integer                                        as amostras
    from public.execucoes_os e
    join public.ordens_servico o on o.id = e.ordem_servico_id
   where o.empresa_id = public.minha_empresa_id()
     and coalesce(o.deletado, false) = false
     and nullif(trim(o.tipo_servico), '') is not null
     and e.fim_execucao is not null
     and e.inicio_execucao is not null
     and e.fim_execucao > e.inicio_execucao
     and e.fim_execucao >= now() - interval '120 days'
     and extract(epoch from (e.fim_execucao - e.inicio_execucao)) / 60.0 between 5 and 480
   group by 1
  having count(*) >= 3;
$$;

revoke all on function public.tempo_medio_por_servico() from public, anon;
grant execute on function public.tempo_medio_por_servico() to authenticated;
