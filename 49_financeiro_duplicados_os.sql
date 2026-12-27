-- 49 · Financeiro: lançamentos duplicados da mesma OS
-- Sintoma: ao salvar a OS aparece "multiple (or no) rows returned ... 2 rows".
-- Rode UM BLOCO POR VEZ, na ordem. O bloco 1 só lê.

-- ============ BLOCO 1 · DIAGNÓSTICO (só leitura) ============
select
  l.empresa_id,
  l.origem_id           as os_id,
  max(l.numero_os)      as numero_os,
  count(*)              as copias,
  string_agg(l.status || ' R$' || l.valor::text, ' | ' order by l.criado_em) as detalhes,
  min(l.criado_em)      as primeira,
  max(l.criado_em)      as ultima
from public.financeiro_lancamentos l
where l.origem = 'os' and l.origem_id is not null
group by l.empresa_id, l.origem_id
having count(*) > 1
order by max(l.criado_em) desc;

-- ============ BLOCO 2 · LIMPEZA (só rode depois de ver o bloco 1) ============
-- Apaga APENAS cópias repetidas que ainda estão "pendente" e mantém a mais antiga.
-- Nunca apaga uma cópia paga/recebida nem a única que sobrar de cada OS.
-- Copias com status diferente de pendente ficam para você conferir à mão.
/*
with ranq as (
  select id, status,
         row_number() over (partition by empresa_id, origem_id order by criado_em, id) as ordem,
         count(*)     over (partition by empresa_id, origem_id) as total
  from public.financeiro_lancamentos
  where origem = 'os' and origem_id is not null
)
delete from public.financeiro_lancamentos f
using ranq r
where f.id = r.id
  and r.total > 1
  and r.ordem > 1
  and r.status = 'pendente';
*/

-- ============ BLOCO 3 · TRAVA CONTRA NOVAS DUPLICATAS ============
-- Só funciona quando o bloco 1 não listar mais nenhuma OS duplicada.
-- Depois disso o banco recusa a segunda cópia (o app já sabe lidar com isso).
/*
create unique index if not exists ux_financeiro_lancamento_por_os
  on public.financeiro_lancamentos (empresa_id, origem_id)
  where origem = 'os' and origem_id is not null;
*/

-- DESFAZER a trava (se precisar):
-- drop index if exists public.ux_financeiro_lancamento_por_os;
