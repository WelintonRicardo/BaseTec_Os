-- BaseTec OS - TESTE DE ISOLAMENTO ENTRE EMPRESAS (não altera dados).
-- Para cada tipo de usuário (gestor, administrador, técnico), o script
-- "se passa" por ele (como o app faz) e confere:
--   1. se ele consegue enxergar linhas de OUTRA empresa em qualquer tabela
--      que tenha empresa_id  -> deve ser sempre 0;
--   2. se técnico/administrador conseguem ler tabelas de finanças e de
--      administração -> deve ser 0.
-- Rode tudo de uma vez no SQL Editor. O resultado é a lista final.
-- Observação: precisa existir ao menos 2 empresas para o teste ser conclusivo.

drop table if exists resultado_isolamento;
create temp table resultado_isolamento (
  papel text, usuario text, tabela text, linhas bigint, veredito text, detalhe text
);

do $$
declare
  usuarios jsonb;
  tabelas text[];
  proibidas text[];
  u jsonb;
  tb text;
  n bigint;
  uid uuid;
  emp uuid;
  papel text;
  email text;
  vazou int;
  testadas int;
  admin_plat boolean;
  achados jsonb;
  a jsonb;
  empresas_total int;
begin
  select count(*) into empresas_total from public.empresas;

  -- Quem será testado: até 4 gestores (empresas diferentes), 2 administradores, 3 técnicos.
  select coalesce(jsonb_agg(to_jsonb(q)), '[]'::jsonb) into usuarios from (
    (select 'gestor'::text as papel, a.uid, a.empresa_id
       from (
         select coalesce((to_jsonb(p)->>'user_id')::uuid, p.id) as uid, p.empresa_id,
                row_number() over (partition by p.empresa_id order by p.id) as rn
           from public.perfis p
          where upper(coalesce(p.acesso, '')) in ('GESTOR', 'ADMIN', 'ADM')
            and p.empresa_id is not null
       ) a
      where a.rn = 1
      limit 4)
    union all
    (select 'administrador'::text, coalesce((to_jsonb(p)->>'user_id')::uuid, p.id), p.empresa_id
       from public.perfis p
      where upper(coalesce(p.acesso, '')) = 'ADMINISTRADOR' and p.empresa_id is not null
      limit 2)
    union all
    (select 'tecnico'::text, t.user_id, t.empresa_id
       from public.tecnicos t
      where t.user_id is not null and t.empresa_id is not null
      limit 3)
  ) q;

  -- Tabelas com empresa_id
  select coalesce(array_agg(c.table_name::text order by c.table_name), '{}') into tabelas
    from information_schema.columns c
    join information_schema.tables tt
      on tt.table_schema = c.table_schema and tt.table_name = c.table_name
     and tt.table_type = 'BASE TABLE'
   where c.table_schema = 'public' and c.column_name = 'empresa_id';

  -- Tabelas que técnico e administrador NÃO devem ler
  select coalesce(array_agg(tablename::text order by tablename), '{}') into proibidas
    from pg_tables
   where schemaname = 'public'
     and (tablename in ('financeiro_lancamentos', 'metas_receitas', 'pagamentos_assinatura',
                        'empresa_regras_financeiras', 'empresa_categorias_financeiras',
                        'historico_atividades', 'empresa_config_seguranca')
          or tablename like 'contas_recorrentes%');

  for u in select * from jsonb_array_elements(usuarios) loop
    uid := (u->>'uid')::uuid;
    emp := (u->>'empresa_id')::uuid;
    papel := u->>'papel';
    vazou := 0;
    testadas := 0;
    achados := '[]'::jsonb;

    select au.email into email from auth.users au where au.id = uid;

    -- Passa a agir como esse usuário (igual ao que o app faz).
    perform set_config('request.jwt.claims',
      json_build_object('sub', uid, 'role', 'authenticated')::text, true);
    perform set_config('request.jwt.claim.sub', uid::text, true);
    perform set_config('request.jwt.claim.role', 'authenticated', true);
    execute 'set local role authenticated';

    begin
      admin_plat := coalesce(public.eh_admin_plataforma(), false);
    exception when others then
      admin_plat := false;
    end;

    -- 1. Linhas de outras empresas
    foreach tb in array tabelas loop
      begin
        execute format(
          'select count(*) from public.%I where empresa_id is distinct from %L::uuid', tb, emp)
          into n;
        testadas := testadas + 1;
        if n > 0 then
          vazou := vazou + 1;
          achados := achados || jsonb_build_array(
            jsonb_build_object('tabela', tb, 'linhas', n, 'tipo', 'vazamento'));
        end if;
      exception when others then
        achados := achados || jsonb_build_array(
          jsonb_build_object('tabela', tb, 'linhas', 0, 'tipo', 'erro', 'msg', sqlerrm));
      end;
    end loop;

    -- a própria tabela de empresas
    begin
      execute format('select count(*) from public.empresas where id is distinct from %L::uuid', emp)
        into n;
      testadas := testadas + 1;
      if n > 0 then
        vazou := vazou + 1;
        achados := achados || jsonb_build_array(
          jsonb_build_object('tabela', 'empresas', 'linhas', n, 'tipo', 'vazamento'));
      end if;
    exception when others then
      null;
    end;

    -- 2. Leituras proibidas para técnico/administrador
    if papel <> 'gestor' then
      foreach tb in array proibidas loop
        begin
          execute format('select count(*) from public.%I', tb) into n;
          if n > 0 then
            achados := achados || jsonb_build_array(
              jsonb_build_object('tabela', tb, 'linhas', n, 'tipo', 'proibida'));
          end if;
        exception when others then
          null; -- sem permissão: é o esperado
        end;
      end loop;
    end if;

    execute 'reset role';

    insert into resultado_isolamento values (
      papel, coalesce(email, uid::text), '(resumo)', vazou,
      case when admin_plat then 'INFO'
           when vazou > 0 then 'VAZAMENTO' else 'OK' end,
      testadas || ' tabelas testadas; ' || vazou || ' com linhas de outra empresa.'
      || case when admin_plat then ' Usuário é admin da plataforma (ver outras empresas é esperado).' else '' end
      || case when empresas_total < 2 then ' ATENÇÃO: só existe 1 empresa, o teste não é conclusivo.' else '' end
    );

    for a in select * from jsonb_array_elements(achados) loop
      if a->>'tipo' = 'vazamento' and not admin_plat then
        insert into resultado_isolamento values (papel, coalesce(email, uid::text), a->>'tabela',
          (a->>'linhas')::bigint, 'VAZAMENTO', 'Enxerga linhas de OUTRA empresa.');
      elsif a->>'tipo' = 'proibida' then
        insert into resultado_isolamento values (papel, coalesce(email, uid::text), a->>'tabela',
          (a->>'linhas')::bigint, 'VERIFICAR', papel || ' consegue ler esta tabela (deveria ser bloqueado).');
      elsif a->>'tipo' = 'erro' then
        insert into resultado_isolamento values (papel, coalesce(email, uid::text), a->>'tabela',
          0, 'ERRO', left(a->>'msg', 150));
      end if;
    end loop;
  end loop;
end $$;

select papel, usuario, tabela, linhas, veredito, detalhe
  from resultado_isolamento
 order by case veredito when 'VAZAMENTO' then 1 when 'VERIFICAR' then 2 when 'ERRO' then 3 when 'INFO' then 4 else 5 end,
          papel, tabela;
