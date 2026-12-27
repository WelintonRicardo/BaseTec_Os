-- 20_regras_extras.sql
-- Faz o banco obedecer 3 regras de Configurações > Regras das OS:
--   * tecnico_pode_cancelar      (técnico não cancela OS quando desligado)
--   * tecnico_pode_editar_valores(técnico não altera mão de obra / deslocamento)
--   * permitir_os_apos_expediente(OS agendada fora do horário é recusada)
-- Valem só para quem é técnico; gestor/administrador não são afetados.
-- Sem linha em empresa_regras_os => tudo continua permitido (como antes).

create or replace function public.aplicar_regras_tecnico()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
begin
  if auth.uid() is null or not coalesce(public.sou_tecnico(), false) then
    return new;
  end if;

  select tecnico_pode_cancelar, tecnico_pode_editar_valores
    into r
    from public.empresa_regras_os
   where empresa_id = new.empresa_id
   limit 1;

  if not found then
    return new;
  end if;

  if coalesce(r.tecnico_pode_cancelar, true) = false
     and new.status is distinct from old.status
     and upper(coalesce(new.status, '')) like 'CANCEL%' then
    raise exception 'Sua empresa não permite que o técnico cancele OS. Fale com o gestor.'
      using errcode = 'P0001';
  end if;

  if coalesce(r.tecnico_pode_editar_valores, true) = false
     and (new.valor_mao_obra is distinct from old.valor_mao_obra
          or new.valor_deslocamento is distinct from old.valor_deslocamento) then
    raise exception 'Sua empresa não permite que o técnico altere valores. Fale com o gestor.'
      using errcode = 'P0001';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_regras_tecnico on public.ordens_servico;
create trigger trg_regras_tecnico
  before update on public.ordens_servico
  for each row execute function public.aplicar_regras_tecnico();

-- Expediente: só confere ao agendar (inserir ou mudar a janela agendada).
create or replace function public.aplicar_regra_expediente()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  permitido boolean;
  h record;
  ini timestamp;
  dia int;
  hora time;
begin
  if new.janela_inicio_agendada is null then
    return new;
  end if;

  if tg_op = 'UPDATE'
     and new.janela_inicio_agendada is not distinct from old.janela_inicio_agendada then
    return new;
  end if;

  select permitir_os_apos_expediente into permitido
    from public.empresa_regras_os
   where empresa_id = new.empresa_id
   limit 1;

  if not found or coalesce(permitido, true) then
    return new;
  end if;

  ini  := new.janela_inicio_agendada at time zone 'America/Sao_Paulo';
  dia  := extract(dow from ini)::int;
  hora := ini::time;

  select aberto, abre, fecha, almoco_inicio, almoco_fim into h
    from public.empresa_horarios
   where empresa_id = new.empresa_id and dia_semana = dia
   limit 1;

  if not found then
    return new; -- horário do dia não configurado: não bloqueia
  end if;

  if coalesce(h.aberto, true) = false then
    raise exception 'A empresa não atende neste dia (fora do expediente).'
      using errcode = 'P0001';
  end if;

  if h.abre is not null and h.fecha is not null
     and (hora < h.abre::time or hora >= h.fecha::time) then
    raise exception 'Horário fora do expediente da empresa (% às %).', h.abre, h.fecha
      using errcode = 'P0001';
  end if;

  if h.almoco_inicio is not null and h.almoco_fim is not null
     and h.almoco_inicio <> '' and h.almoco_fim <> ''
     and hora >= h.almoco_inicio::time and hora < h.almoco_fim::time then
    raise exception 'Horário no intervalo de almoço da empresa (% às %).',
      h.almoco_inicio, h.almoco_fim using errcode = 'P0001';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_regra_expediente on public.ordens_servico;
create trigger trg_regra_expediente
  before insert or update of janela_inicio_agendada on public.ordens_servico
  for each row execute function public.aplicar_regra_expediente();
