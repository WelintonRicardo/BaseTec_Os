-- 68_corrige_hora_fim_execucao.sql
-- O fim das execuções era gravado 3 horas antes do horário certo (início em
-- UTC, fim no horário local). O sistema já grava certo; isto acerta as antigas.
-- Só mexe onde o fim ficou ANTES do início, então pode rodar mais de uma vez.
-- Rode DEPOIS de publicar a versão nova.
--
-- Atendimentos com mais de 3 horas não dá para identificar com segurança e
-- ficam como estão.

update public.execucoes_os
   set fim_execucao = fim_execucao + interval '3 hours'
 where fim_execucao < inicio_execucao
   and fim_execucao + interval '3 hours' >= inicio_execucao;

-- Conferência: o ideal é 0.
select count(*) as execucoes_com_fim_antes_do_inicio
  from public.execucoes_os
 where fim_execucao < inicio_execucao;
