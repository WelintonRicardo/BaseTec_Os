-- 36_equipamentos_opcoes.sql
-- Lista de equipamentos/serviços da tela "Nova ordem de serviço".
-- Cada empresa monta a sua lista em Configurações > Operação >
-- "Equipamentos e serviços". Enquanto a empresa não tiver nenhuma opção
-- cadastrada, o app mostra a lista padrão.
-- Todos da empresa leem; só o gestor (ou o administrador com a permissão
-- de configuração operacional) cria, altera e exclui.
-- Seguro para rodar mais de uma vez. Rode DEPOIS do 13.

create table if not exists public.empresa_equipamentos (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas(id) on delete cascade,
  nome text not null check (char_length(btrim(nome)) between 1 and 60),
  ativo boolean not null default true,
  criado_em timestamptz not null default now()
);

create unique index if not exists uq_empresa_equipamentos_nome
  on public.empresa_equipamentos (empresa_id, lower(btrim(nome)));

alter table public.empresa_equipamentos enable row level security;

drop policy if exists empresa_equipamentos_sel on public.empresa_equipamentos;
create policy empresa_equipamentos_sel on public.empresa_equipamentos
  for select to authenticated
  using (empresa_id = public.minha_empresa_id());

drop policy if exists empresa_equipamentos_ins on public.empresa_equipamentos;
create policy empresa_equipamentos_ins on public.empresa_equipamentos
  for insert to authenticated
  with check (
    empresa_id = public.minha_empresa_id()
    and (public.sou_gestor()
      or (public.sou_administrador()
          and public.permissao_admin(empresa_id, 'editar_config_operacional')))
  );

drop policy if exists empresa_equipamentos_upd on public.empresa_equipamentos;
create policy empresa_equipamentos_upd on public.empresa_equipamentos
  for update to authenticated
  using (
    empresa_id = public.minha_empresa_id()
    and (public.sou_gestor()
      or (public.sou_administrador()
          and public.permissao_admin(empresa_id, 'editar_config_operacional')))
  )
  with check (empresa_id = public.minha_empresa_id());

drop policy if exists empresa_equipamentos_del on public.empresa_equipamentos;
create policy empresa_equipamentos_del on public.empresa_equipamentos
  for delete to authenticated
  using (
    empresa_id = public.minha_empresa_id()
    and (public.sou_gestor()
      or (public.sou_administrador()
          and public.permissao_admin(empresa_id, 'editar_config_operacional')))
  );

grant select, insert, update, delete on public.empresa_equipamentos to authenticated;
