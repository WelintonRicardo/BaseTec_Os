-- 38_permissao_excluir_os.sql
-- Permite ao gestor/administrador excluir e alterar OS da PRÓPRIA empresa.
-- (Sem isso o Supabase "aceita" o comando mas não apaga nada.)

alter table public.ordens_servico enable row level security;

drop policy if exists os_gestor_exclui on public.ordens_servico;
create policy os_gestor_exclui on public.ordens_servico
  for delete to authenticated
  using (empresa_id = public.minha_empresa_id() and public.sou_gestor());

-- Diagnóstico: mostra as regras atuais de ordens_servico.
select policyname, cmd, qual
from pg_policies
where schemaname = 'public' and tablename = 'ordens_servico'
order by cmd, policyname;
