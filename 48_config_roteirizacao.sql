-- 48 · Roteirização - política de recálculo (SOMENTE mudança aditiva)
-- Só acrescenta uma coluna com valor padrão. Pode rodar mais de uma vez.
--   sugerir   = o sistema só sugere mudanças ao gestor (padrão, mais seguro)
--   aprovacao = pede aprovação do gestor para qualquer alteração
--   automatico_flexiveis = reorganiza sozinho só as OS flexíveis

alter table public.empresa_config_rotas
  add column if not exists politica_recalculo text not null default 'sugerir';

alter table public.empresa_config_rotas drop constraint if exists empresa_config_rotas_politica_recalculo_check;
alter table public.empresa_config_rotas add constraint empresa_config_rotas_politica_recalculo_check
  check (politica_recalculo in ('sugerir','aprovacao','automatico_flexiveis'));

-- DESFAZER (se precisar):
-- alter table public.empresa_config_rotas drop column if exists politica_recalculo;
