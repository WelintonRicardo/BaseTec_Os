-- TESTE DE DESEMPENHO (somente leitura). Rode cada bloco separado e me mande o resultado.

-- BLOCO 1: consultas que mais gastaram tempo desde o reset
select left(query, 110) as consulta,
       calls,
       round(total_exec_time::numeric / 1000, 1) as segundos_total,
       round(mean_exec_time::numeric, 2)         as ms_medio
from pg_stat_statements
where query not ilike '%pg_stat%'
order by total_exec_time desc
limit 12;

-- BLOCO 2: leituras sequenciais x por índice (o ideal é idx_scan bem maior)
select relname as tabela, seq_scan, idx_scan, n_live_tup as linhas
from pg_stat_user_tables
where relname in ('ordens_servico','execucoes_os','deslocamentos_os',
                  'tecnicos','perfis','almocos_tecnicos')
order by seq_scan desc;

-- BLOCO 3: a consulta do menu da OS (fotos) - o tempo deve ficar abaixo de 5 ms
explain (analyze, buffers)
select foto_inicio, foto_fim, criado_em
from public.execucoes_os
where ordem_servico_id = (select id from public.ordens_servico order by id desc limit 1)
order by criado_em desc;
