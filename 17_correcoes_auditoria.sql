-- BaseTec OS - CORREÇÕES da auditoria (Passo 2). Seguro para rodar mais de uma vez.
-- Corrige: historico_os e rotas sem RLS, cache de geocodificação aberto a todas as
-- empresas, e funções de deslocamento chamáveis sem login.
-- Não mexe nos buckets públicos (isso exige mudar o app; fica para o próximo passo).

-- 1) historico_os e rotas: liga o RLS e isola por empresa.
--    O script descobre sozinho como a tabela se liga à empresa:
--      a) tem empresa_id                      -> filtra direto
--      b) tem ordem_servico_id / os_id        -> filtra pela OS (que tem empresa_id)
--      c) nenhum dos dois                     -> libera só para o gestor/plataforma
--         (e avisa no resultado, para ajustarmos)
do $$
declare
  t text;
  tem_emp boolean; col_os text; cond text; aviso text := '';
begin
  foreach t in array array['historico_os', 'rotas'] loop
    if to_regclass('public.' || t) is null then continue; end if;

    select exists (select 1 from information_schema.columns
                    where table_schema='public' and table_name=t and column_name='empresa_id')
      into tem_emp;
    select column_name into col_os from information_schema.columns
     where table_schema='public' and table_name=t
       and column_name in ('ordem_servico_id', 'os_id', 'ordem_id')
     order by case column_name when 'ordem_servico_id' then 1 when 'os_id' then 2 else 3 end
     limit 1;

    if tem_emp then
      cond := 'empresa_id = public.minha_empresa_id() or public.eh_admin_plataforma()';
    elsif col_os is not null then
      cond := format(
        'exists (select 1 from public.ordens_servico o where o.id::text = %I::text and o.empresa_id = public.minha_empresa_id()) or public.eh_admin_plataforma()',
        col_os);
    else
      cond := 'public.sou_gestor() or public.eh_admin_plataforma()';
      aviso := aviso || ' ' || t || ' sem coluna de empresa/OS: liberada só para gestor.';
    end if;

    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists acesso_por_empresa on public.%I', t);
    execute format(
      'create policy acesso_por_empresa on public.%I for all to authenticated using (%s) with check (%s)',
      t, cond, cond);
    raise notice 'RLS ligado em %: %', t, cond;
  end loop;
  if aviso <> '' then raise notice 'ATENCAO:%', aviso; end if;
end $$;

-- 2) Cache de geocodificação: guarda rua/número de clientes e estava aberto a todas as
--    empresas. Passa a ser separado por empresa (a coluna é preenchida sozinha).
--    Linhas antigas ficam sem dono e deixam de aparecer; o app refaz a consulta
--    (gratuita, via CEP) quando precisar.
do $$
begin
  if to_regclass('public.enderecos_geocodificados') is null then return; end if;

  alter table public.enderecos_geocodificados add column if not exists empresa_id uuid;
  alter table public.enderecos_geocodificados
    alter column empresa_id set default public.minha_empresa_id();
  alter table public.enderecos_geocodificados enable row level security;

  drop policy if exists "Permitir usuarios autenticados inserir geocodificacao" on public.enderecos_geocodificados;
  drop policy if exists "Permitir usuarios autenticados consultar geocodificacao" on public.enderecos_geocodificados;
  drop policy if exists geocodificacao_por_empresa on public.enderecos_geocodificados;

  create policy geocodificacao_por_empresa on public.enderecos_geocodificados
    for all to authenticated
    using (empresa_id = public.minha_empresa_id() or public.eh_admin_plataforma())
    with check (empresa_id = public.minha_empresa_id());
end $$;

-- 3) Funções de deslocamento: só usuário logado pode executar.
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as f
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname in ('iniciar_deslocamento_os', 'iniciar_deslocamento_os_com_gps',
                         'registrar_fim_deslocamento_os', 'registrar_inicio_deslocamento_os',
                         'registrar_posicao_final_deslocamento_interrompido')
  loop
    execute format('revoke execute on function %s from public, anon', r.f);
    execute format('grant execute on function %s to authenticated, service_role', r.f);
  end loop;
end $$;
