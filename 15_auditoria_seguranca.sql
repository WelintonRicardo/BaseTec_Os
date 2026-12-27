-- BaseTec OS - AUDITORIA DE SEGURANÇA (somente leitura, não altera nada).
-- Cole tudo no SQL Editor do Supabase e rode. O resultado é uma única lista
-- ordenada por gravidade: CRITICO, ALERTA, INFO.
-- Depois me mande o resultado (pode ser print ou texto).

with
tabelas as (
  select c.relname, c.relrowsecurity as rls
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind in ('r', 'p')
),
politicas as (
  select * from pg_policies where schemaname = 'public'
),
com_empresa as (
  select distinct c.table_name as relname
    from information_schema.columns c
    join information_schema.tables t
      on t.table_schema = c.table_schema and t.table_name = c.table_name
     and t.table_type = 'BASE TABLE'
   where c.table_schema = 'public' and c.column_name = 'empresa_id'
),
achados as (
  -- 1. Tabela sem RLS
  select 'CRITICO' as sev, 'RLS desligado' as area, t.relname::text as objeto,
         'Sem Row Level Security: qualquer usuário logado (ou anônimo, se houver permissão) pode ler e gravar tudo.' as detalhe
    from tabelas t
   where not t.rls

  union all
  -- 2. Tabela com empresa_id cujas políticas nunca citam a empresa
  select 'ALERTA', 'Política sem filtro de empresa', ce.relname::text,
         'A tabela tem empresa_id, mas nenhuma política usa minha_empresa_id() ou empresa_id. Confirme se dados de outra empresa ficam visíveis.'
    from com_empresa ce
    join tabelas t on t.relname = ce.relname and t.rls
   where not exists (
     select 1 from politicas p
      where p.tablename = ce.relname
        and (coalesce(p.qual, '') || ' ' || coalesce(p.with_check, ''))
            ~* '(minha_empresa_id|empresa_id|eh_admin_plataforma)'
   )

  union all
  -- 3. Política aberta (true) que não é só leitura
  select 'CRITICO', 'Política totalmente aberta',
         (p.tablename || ' / ' || p.policyname)::text,
         'Comando ' || p.cmd || ' liberado para ' || p.roles::text || ' sem nenhuma condição.'
    from politicas p
   where p.permissive = 'PERMISSIVE'
     and p.cmd <> 'SELECT'
     and (trim(coalesce(p.qual, '')) = 'true' or trim(coalesce(p.with_check, '')) = 'true')

  union all
  -- 4. Leitura totalmente aberta (pode ser proposital, ex.: lista de planos)
  select 'ALERTA', 'Leitura aberta a todos',
         (p.tablename || ' / ' || p.policyname)::text,
         'SELECT sem condição para ' || p.roles::text || '. Confirme que a tabela é pública de propósito (ex.: planos).'
    from politicas p
   where p.permissive = 'PERMISSIVE'
     and p.cmd = 'SELECT'
     and trim(coalesce(p.qual, '')) = 'true'

  union all
  -- 5. Política que vale para anônimo e não depende de login
  select 'ALERTA', 'Política vale para anônimo',
         (p.tablename || ' / ' || p.policyname)::text,
         'Aplica-se a ' || p.roles::text || ' e a condição não usa auth.uid()/minha_empresa_id(): ' ||
         left(coalesce(p.qual, p.with_check, ''), 160)
    from politicas p
   where p.roles && array['anon', 'public']::name[]
     and trim(coalesce(p.qual, '')) <> 'true'
     and trim(coalesce(p.with_check, '')) <> 'true'
     and (coalesce(p.qual, '') || ' ' || coalesce(p.with_check, ''))
         !~* '(auth\.uid|minha_empresa_id|sou_|tecnico_|eh_admin|auth\.jwt|auth\.role)'

  union all
  -- 6. Funções SECURITY DEFINER que qualquer pessoa sem login consegue executar
  select 'ALERTA', 'Função com privilégio elevado exposta a anônimo',
         (p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')')::text,
         'SECURITY DEFINER executável sem login. Se não for pública de propósito: revoke execute ... from anon, public.'
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.prokind = 'f'
     and p.prosecdef
     and p.prorettype <> 'trigger'::regtype
     and has_function_privilege('anon', p.oid, 'EXECUTE')

  union all
  -- 7. Views que ignoram RLS
  select 'ALERTA', 'View ignora RLS', c.relname::text,
         'A view roda com as permissões do dono e pode expor dados de todas as empresas. Use security_invoker = true.'
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'v'
     and not coalesce(c.reloptions @> array['security_invoker=true']::text[], false)

  union all
  -- 8. Buckets públicos
  select case when b.name ~* '(foto|comprov|assinat|exec|doc|anexo|os)' then 'ALERTA' else 'INFO' end,
         'Bucket público', b.name::text,
         'Qualquer pessoa com o link abre os arquivos. Bom para logos; ruim para fotos de clientes, assinaturas e comprovantes.'
    from storage.buckets b
   where b.public

  union all
  -- 9. Políticas do Storage (para conferir quem pode enviar/ler)
  select 'INFO', 'Política do Storage', p.policyname::text,
         p.cmd || ' | ' || p.roles::text || ' | ' || left(coalesce(p.qual, p.with_check, '(sem condição)'), 200)
    from pg_policies p
   where p.schemaname = 'storage' and p.tablename = 'objects'

  union all
  -- 10. Resumo
  select 'INFO', 'Resumo', 'tabelas no schema public',
         (select count(*) from tabelas)::text || ' tabelas, ' ||
         (select count(*) from tabelas where rls)::text || ' com RLS, ' ||
         (select count(*) from politicas)::text || ' políticas.'
)
select sev as gravidade, area, objeto, detalhe
  from achados
 order by case sev when 'CRITICO' then 1 when 'ALERTA' then 2 else 3 end, area, objeto;
