-- =====================================================================
-- BaseTec OS | Passo 3: notificações por e-mail + regras da OS no banco
-- Pode ser executado mais de uma vez.
-- =====================================================================

-- 1. Controle do que já foi avisado (evita e-mail repetido)
create table if not exists public.notificacoes_enviadas (
  empresa_id uuid not null references public.empresas(id) on delete cascade,
  chave text not null,
  enviado_em timestamptz not null default now(),
  primary key (empresa_id, chave)
);

alter table public.notificacoes_enviadas enable row level security;
revoke all on public.notificacoes_enviadas from anon, authenticated;

create index if not exists idx_notificacoes_enviadas_data
  on public.notificacoes_enviadas (enviado_em);

-- 2. Regra "máximo de OS por dia por técnico" (Configurações > Regras das OS)
--    Valida quando a OS é criada ou quando muda o técnico ou o dia agendado.
create or replace function public.aplicar_regras_os()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_max integer;
  v_dia date;
  v_qtd integer;
begin
  if new.empresa_id is null
     or new.tecnico_id is null
     or new.janela_inicio_agendada is null then
    return new;
  end if;

  if lower(coalesce(new.status, '')) in ('cancelada', 'cancelado', 'concluida', 'concluido') then
    return new;
  end if;

  if tg_op = 'UPDATE'
     and new.tecnico_id::text is not distinct from old.tecnico_id::text
     and (new.janela_inicio_agendada at time zone 'America/Sao_Paulo')::date
         is not distinct from
         (old.janela_inicio_agendada at time zone 'America/Sao_Paulo')::date then
    return new;
  end if;

  select r.max_os_dia_tecnico into v_max
    from public.empresa_regras_os r
   where r.empresa_id = new.empresa_id;

  if v_max is null then
    return new;
  end if;

  v_dia := (new.janela_inicio_agendada at time zone 'America/Sao_Paulo')::date;

  select count(*) into v_qtd
    from public.ordens_servico o
   where o.empresa_id = new.empresa_id
     and o.tecnico_id::text = new.tecnico_id::text
     and o.id is distinct from new.id
     and coalesce(o.deletado::text, 'false') <> 'true'
     and lower(coalesce(o.status, '')) not in ('cancelada', 'cancelado')
     and (o.janela_inicio_agendada at time zone 'America/Sao_Paulo')::date = v_dia;

  if v_qtd >= v_max then
    raise exception
      'Limite de % OS por dia para este técnico (regra da empresa em Configurações > Regras das OS).', v_max
      using errcode = 'P0001';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_aplicar_regras_os on public.ordens_servico;
create trigger trg_aplicar_regras_os
  before insert or update of tecnico_id, janela_inicio_agendada
  on public.ordens_servico
  for each row
  execute function public.aplicar_regras_os();
