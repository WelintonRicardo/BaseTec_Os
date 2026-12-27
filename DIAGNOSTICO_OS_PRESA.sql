-- DIAGNÓSTICO (somente leitura): OS que estão "em execução" e podem estar presas.
select o.id, o.numero_os, o.numero_assistencia, o.status,
       o.janela_inicio_agendada, t.nome as tecnico,
       e.id as execucao_id, e.status_execucao, e.inicio_execucao, e.fim_execucao
from public.ordens_servico o
left join public.tecnicos t on t.id = o.tecnico_id
left join lateral (
  select * from public.execucoes_os x
  where x.ordem_servico_id = o.id order by x.criado_em desc limit 1
) e on true
where coalesce(o.deletado,false) = false
  and replace(lower(o.status),'_',' ') like 'em execu%'
order by o.janela_inicio_agendada desc;
