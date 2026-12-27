-- 41_quadro_tecnicos_sem_desligados.sql
-- O quadro de técnicos do plano (usados / limite) passa a ignorar quem foi
-- desligado da empresa. Rode uma vez no SQL Editor (pode repetir sem problema).

create or replace function public.contar_tecnicos_ativos(p_empresa uuid)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select count(*)::integer
  from public.tecnicos t
  where t.empresa_id = p_empresa
    and not exists (
      select 1
      from public.funcionarios_desligados d
      where d.user_id = t.user_id
    );
$$;

revoke all on function public.contar_tecnicos_ativos(uuid) from public, anon, authenticated;
grant execute on function public.contar_tecnicos_ativos(uuid) to service_role;

create or replace function public.obter_minha_assinatura()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_empresa uuid;
  v_a public.assinaturas_empresa%rowtype;
  v_plano public.planos_assinatura%rowtype;
  v_pend public.planos_assinatura%rowtype;
  v_dias integer;
  v_tecnicos integer;
begin
  select p.empresa_id into v_empresa
  from public.perfis p
  where p.id = auth.uid() or p.user_id = auth.uid()
  limit 1;

  if v_empresa is null then return null; end if;

  select * into v_a from public.assinaturas_empresa a where a.empresa_id = v_empresa;
  if not found then return null; end if;

  select * into v_plano from public.planos_assinatura pl where pl.codigo = v_a.plano_codigo;

  if v_a.plano_pendente_codigo is not null then
    select * into v_pend from public.planos_assinatura pl
     where pl.codigo = v_a.plano_pendente_codigo;
  end if;

  if v_a.status = 'em_teste' and v_a.teste_fim is not null then
    v_dias := greatest(0, ceil(extract(epoch from (v_a.teste_fim - now())) / 86400.0))::integer;
  end if;

  v_tecnicos := public.contar_tecnicos_ativos(v_empresa);

  return jsonb_build_object(
    'empresa_id', v_empresa,
    'plano_codigo', v_a.plano_codigo,
    'plano_nome', v_plano.nome,
    'status', v_a.status,
    'acesso_ilimitado', v_a.acesso_ilimitado,
    'teste_inicio', v_a.teste_inicio,
    'teste_fim', v_a.teste_fim,
    'dias_restantes_teste', v_dias,
    'teste_expirado', (v_a.status = 'em_teste' and v_a.teste_fim is not null and v_a.teste_fim < now()),
    'ciclo_inicio', v_a.ciclo_inicio,
    'ciclo_fim', v_a.ciclo_fim,
    'limite_os', v_plano.limite_os,
    'tecnicos_incluidos', v_plano.tecnicos_incluidos,
    'tecnicos_adicionais', v_a.tecnicos_adicionais,
    'tecnicos_cadastrados', v_tecnicos,
    -- novos
    'cancela_em', v_a.cancela_em,
    'mudanca_agendada',
      case when v_a.status = 'ativa' and v_a.plano_pendente_codigo is not null
                and v_a.gateway_assinatura_id is not null
                and (v_a.plano_pendente_codigo is distinct from v_a.plano_codigo
                     or v_a.tecnicos_adicionais_pendentes is distinct from v_a.tecnicos_adicionais)
           then jsonb_build_object(
             'plano_codigo', v_a.plano_pendente_codigo,
             'plano_nome', v_pend.nome,
             'tecnicos_adicionais', v_a.tecnicos_adicionais_pendentes)
      end,
    'acesso', public.situacao_acesso(v_empresa)
  );
end;
$$;

revoke all on function public.obter_minha_assinatura() from public, anon;
grant execute on function public.obter_minha_assinatura() to authenticated;
