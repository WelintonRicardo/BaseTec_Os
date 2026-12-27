-- BaseTec OS - PROTEÇÕES (Passo 2). Seguro para rodar mais de uma vez.
-- Depende do 13_administracao.sql (função permissao_admin).

-- 1) Administrador só enxerga/altera gastos dos técnicos se tiver a permissão
--    "ver_gastos_tecnicos" (antes isso era só escondido na tela).
do $$
begin
  if to_regclass('public.gastos_tecnicos') is not null
     and to_regprocedure('public.permissao_admin(uuid,text)') is not null
     and to_regprocedure('public.sou_administrador()') is not null then

    execute 'alter table public.gastos_tecnicos enable row level security';
    execute 'drop policy if exists bloquear_administrador_gastos on public.gastos_tecnicos';
    execute $p$
      create policy bloquear_administrador_gastos on public.gastos_tecnicos
        as restrictive for all to authenticated
        using (not public.sou_administrador()
               or public.permissao_admin(empresa_id, 'ver_gastos_tecnicos'))
        with check (not public.sou_administrador()
               or public.permissao_admin(empresa_id, 'ver_gastos_tecnicos'))
    $p$;
  end if;
end $$;

-- 2) Função auxiliar de empresa não precisa ser chamável sem login.
--    (Só mexe nas que existirem; o app sempre chama logado.)
do $$
declare f text;
begin
  foreach f in array array[
    'public.minha_empresa_id()', 'public.sou_tecnico()', 'public.sou_gestor()',
    'public.sou_administrador()', 'public.eh_admin_plataforma()'
  ] loop
    if to_regprocedure(f) is not null then
      execute format('revoke execute on function %s from public, anon', f);
      execute format('grant execute on function %s to authenticated, service_role', f);
    end if;
  end loop;
end $$;

-- 3) PREÇOS REAIS DOS PLANOS — só descomente na hora de ir para produção
--    (remova o "-- " das 4 linhas abaixo e rode).
-- update public.planos_assinatura set preco_mensal = 69.90  where codigo = 'basico';
-- update public.planos_assinatura set preco_mensal = 119.90 where codigo = 'essencial';
-- update public.planos_assinatura set preco_mensal = 189.90 where codigo = 'premium';
-- update public.planos_assinatura set preco_mensal = 359.00 where codigo = 'corporativo';
-- select codigo, preco_mensal, preco_tecnico_adicional from public.planos_assinatura order by preco_mensal;
