-- 54_indice_execucoes_os.sql
-- A tela da base carrega cada OS junto com suas execuções (execucoes_os). Sem índice
-- na ligação com a OS, o banco lia a tabela inteira para CADA OS (32 milhões de leituras
-- completas medidas). Este índice resolve. Só adiciona índice; não altera dados.

do $$
declare
  v_col text;
  v_achou boolean := false;
begin
  -- Descobre sozinho qual coluna liga execucoes_os à ordens_servico.
  for v_col in
    select a.attname
      from pg_constraint c
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any (c.conkey)
     where c.contype = 'f'
       and c.conrelid  = 'public.execucoes_os'::regclass
       and c.confrelid = 'public.ordens_servico'::regclass
  loop
    execute format('create index if not exists %I on public.execucoes_os (%I)',
                   'ix_execucoes_os_' || v_col, v_col);
    v_achou := true;
  end loop;

  -- Se não houver chave estrangeira declarada, tenta o nome mais comum.
  if not v_achou then
    begin
      execute 'create index if not exists ix_execucoes_os_os_id on public.execucoes_os (os_id)';
    exception when others then
      raise notice 'Não achei a coluna de ligação com a OS: %', sqlerrm;
    end;
  end if;
end $$;

analyze public.execucoes_os;

-- DESFAZER:
-- drop index if exists public.ix_execucoes_os_os_id;
