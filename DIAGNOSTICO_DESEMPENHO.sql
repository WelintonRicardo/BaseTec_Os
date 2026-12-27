-- DIAGNOSTICO_DESEMPENHO.sql  (SOMENTE LEITURA: não altera nada)
-- Rode um bloco de cada vez no SQL Editor e me mande o resultado.

-- BLOCO 1: as consultas que mais consomem tempo do banco (dados reais de uso)
select left(query, 140) as consulta, calls as vezes,
       round(mean_exec_time::numeric, 1) as media_ms,
       round(total_exec_time::numeric / 1000, 1) as total_seg
  from pg_stat_statements
 where query not ilike '%pg_stat_statements%'
 order by total_exec_time desc
 limit 15;

-- BLOCO 2: tamanho e quantidade de linhas das tabelas maiores
select relname as tabela, n_live_tup as linhas,
       pg_size_pretty(pg_total_relation_size(relid)) as tamanho,
       seq_scan as leituras_sem_indice, idx_scan as leituras_com_indice
  from pg_stat_user_tables
 order by pg_total_relation_size(relid) desc
 limit 20;

-- BLOCO 3: funções usadas pelas regras de segurança (RLS) em toda consulta
select p.proname as funcao, p.provolatile as volatilidade, -- s=stable, v=volatile
       pg_get_functiondef(p.oid) as definicao
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public' and p.proname in ('minha_empresa_id', 'sou_gestor', 'sou_tecnico');

-- BLOCO 4: regras de segurança (RLS) da tabela principal
select policyname, cmd, qual
  from pg_policies
 where schemaname = 'public' and tablename = 'ordens_servico';
