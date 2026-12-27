-- 53_desempenho_indices.sql
-- Índices que aceleram as consultas mais usadas (tela da base, agenda do técnico,
-- deslocamentos, almoço). SOMENTE adiciona índices: não altera nem apaga dados.
-- Pode rodar mais de uma vez. Se alguma coluna/tabela não existir, aquele índice
-- é pulado (aparece um aviso em "Messages") e o resto continua.

do $$
declare
  r record;
begin
  for r in
    select * from (values
      ('ix_os_empresa_janela',      'public.ordens_servico',   '(empresa_id, janela_inicio_agendada desc)'),
      ('ix_os_tecnico_janela',      'public.ordens_servico',   '(tecnico_id, janela_inicio_agendada)'),
      ('ix_os_empresa_numero',      'public.ordens_servico',   '(empresa_id, numero_assistencia desc)'),
      ('ix_desl_tecnico_os',        'public.deslocamentos_os', '(tecnico_id, os_id)'),
      ('ix_desl_empresa_inicio',    'public.deslocamentos_os', '(empresa_id, inicio_em desc)'),
      ('ix_tecnicos_empresa',       'public.tecnicos',         '(empresa_id)'),
      ('ix_tecnicos_user',          'public.tecnicos',         '(user_id)'),
      ('ix_perfis_empresa',         'public.perfis',           '(empresa_id)'),
      ('ix_desligados_empresa',     'public.funcionarios_desligados', '(empresa_id)'),
      ('ix_almocos_tecnico_status', 'public.almocos_tecnicos', '(tecnico_id, status)'),
      ('ix_almocos_empresa_status', 'public.almocos_tecnicos', '(empresa_id, status)')
    ) as v(nome, tabela, definicao)
  loop
    begin
      execute format('create index if not exists %I on %s %s', r.nome, r.tabela, r.definicao);
    exception when others then
      raise notice 'Pulado % (%): %', r.nome, r.tabela, sqlerrm;
    end;
  end loop;
end $$;

-- Atualiza as estatísticas para o banco escolher bem os índices.
analyze public.ordens_servico;

-- DESFAZER (se algum dia precisar):
-- drop index if exists public.ix_os_empresa_janela, public.ix_os_tecnico_janela,
--   public.ix_os_empresa_numero, public.ix_desl_tecnico_os, public.ix_desl_empresa_inicio,
--   public.ix_tecnicos_empresa, public.ix_tecnicos_user, public.ix_perfis_empresa,
--   public.ix_desligados_empresa, public.ix_almocos_tecnico_status, public.ix_almocos_empresa_status;
