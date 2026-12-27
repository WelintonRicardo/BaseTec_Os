-- Evidências privadas e links temporários para compartilhamento de uma OS.
-- Execute depois de confirmar que os arquivos antigos continuam armazenados.

-- Remove as políticas legadas conhecidas que davam acesso aos arquivos sem
-- o escopo por empresa. Políticas permissivas se combinam com OR, então apenas
-- criar regras mais restritas abaixo não bastaria para fechar o acesso.
drop policy if exists "Permitir delete execucoes" on storage.objects;
drop policy if exists "Permitir leitura PDFs OS" on storage.objects;
drop policy if exists "Permitir leitura execucoes" on storage.objects;
drop policy if exists "Permitir update execucoes" on storage.objects;

create table if not exists public.compartilhamentos_os (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas(id) on delete cascade,
  ordem_servico_id bigint not null references public.ordens_servico(id) on delete cascade,
  token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  criado_por uuid not null references auth.users(id),
  criado_em timestamptz not null default now(),
  expira_em timestamptz not null default (now() + interval '1 month'),
  revogado_em timestamptz,
  acessos integer not null default 0,
  ultimo_acesso_em timestamptz,
  constraint compartilhamentos_os_expiracao_valida
    check (expira_em > criado_em and expira_em <= criado_em + interval '1 month')
);

create index if not exists compartilhamentos_os_empresa_os_idx
  on public.compartilhamentos_os (empresa_id, ordem_servico_id, criado_em desc);

alter table public.compartilhamentos_os enable row level security;
revoke all on public.compartilhamentos_os from anon, authenticated;
grant all on public.compartilhamentos_os to service_role;

-- Incremento atômico em uma chamada, sem expor a tabela aos usuários finais.
create or replace function public.registrar_acesso_compartilhamento_os(
  p_link_id uuid,
  p_acessado_em timestamptz
)
returns void
language sql
security definer
set search_path = public
as $$
  update public.compartilhamentos_os
     set acessos = acessos + 1,
         ultimo_acesso_em = p_acessado_em
   where id = p_link_id
     and revogado_em is null
     and expira_em > p_acessado_em;
$$;

revoke all on function public.registrar_acesso_compartilhamento_os(uuid, timestamptz)
  from public, anon, authenticated;
grant execute on function public.registrar_acesso_compartilhamento_os(uuid, timestamptz)
  to service_role;

-- Fotos e assinaturas das execuções ficam privadas. Os links públicos antigos
-- deixam de funcionar; app e visualizador assinam URLs somente após autorização.
update storage.buckets set public = false where name in ('execucoes-os', 'os_pdfs');

drop policy if exists execucoes_os_empresa_select on storage.objects;
create policy execucoes_os_empresa_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'execucoes-os'
    and exists (
      select 1
      from public.execucoes_os e
      join public.ordens_servico o on o.id::text = e.ordem_servico_id::text
      where e.id::text = coalesce(
        substring(name from '^execucoes/([^_]+)_'),
        substring(name from '^assinaturas/([^_]+)_')
      )
        and o.empresa_id = public.minha_empresa_id()
    )
  );

drop policy if exists execucoes_os_empresa_insert on storage.objects;
create policy execucoes_os_empresa_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'execucoes-os'
    and exists (
      select 1
      from public.execucoes_os e
      join public.ordens_servico o on o.id::text = e.ordem_servico_id::text
      where e.id::text = coalesce(
        substring(name from '^execucoes/([^_]+)_'),
        substring(name from '^assinaturas/([^_]+)_')
      )
        and o.empresa_id = public.minha_empresa_id()
    )
  );

drop policy if exists execucoes_os_empresa_update on storage.objects;
create policy execucoes_os_empresa_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'execucoes-os'
    and exists (
      select 1
      from public.execucoes_os e
      join public.ordens_servico o on o.id::text = e.ordem_servico_id::text
      where e.id::text = coalesce(
        substring(name from '^execucoes/([^_]+)_'),
        substring(name from '^assinaturas/([^_]+)_')
      )
        and o.empresa_id = public.minha_empresa_id()
    )
  )
  with check (
    bucket_id = 'execucoes-os'
    and exists (
      select 1
      from public.execucoes_os e
      join public.ordens_servico o on o.id::text = e.ordem_servico_id::text
      where e.id::text = coalesce(
        substring(name from '^execucoes/([^_]+)_'),
        substring(name from '^assinaturas/([^_]+)_')
      )
        and o.empresa_id = public.minha_empresa_id()
    )
  );

drop policy if exists execucoes_os_empresa_delete on storage.objects;
create policy execucoes_os_empresa_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'execucoes-os'
    and exists (
      select 1
      from public.execucoes_os e
      join public.ordens_servico o on o.id::text = e.ordem_servico_id::text
      where e.id::text = substring(name from '^execucoes/([^_]+)_')
        and o.empresa_id = public.minha_empresa_id()
    )
  );
