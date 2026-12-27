-- 35_os_equipamento_mapa.sql
-- Nova tela de cadastro de OS: equipamento, marca, modelo, prioridade e o
-- ponto exato da casa no mapa.
--  * cria as colunas equipamento, marca, modelo e prioridade (opcionais);
--  * criar_os_completa passa a aceitar esses campos e as coordenadas
--    confirmadas no mapa (latitude_local / longitude_local), gravando o
--    ponto também no cadastro do cliente.
-- Rode DEPOIS do 34. Seguro para rodar mais de uma vez.

alter table public.ordens_servico add column if not exists equipamento text;
alter table public.ordens_servico add column if not exists marca text;
alter table public.ordens_servico add column if not exists modelo text;
alter table public.ordens_servico add column if not exists prioridade text;

create or replace function public.criar_os_completa(p jsonb)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_empresa     public.perfis.empresa_id%type;
  v_nome        text := btrim(coalesce(p->>'nome_segurado', ''));
  v_tel         text := btrim(coalesce(p->>'telefone', ''));
  v_cep         text := btrim(coalesce(p->>'cep', ''));
  v_estado      text := btrim(coalesce(p->>'estado', ''));
  v_cidade      text := btrim(coalesce(p->>'cidade', ''));
  v_bairro      text := btrim(coalesce(p->>'bairro', ''));
  v_rua         text := btrim(coalesce(p->>'rua', ''));
  v_numero      text := btrim(coalesce(p->>'numero', ''));
  v_compl       text := btrim(coalesce(p->>'complemento', ''));
  v_cli         public.clientes%rowtype;
  v_cli_id      public.clientes.id%type;
  v_lat         public.clientes.latitude_local%type;
  v_lng         public.clientes.longitude_local%type;
  v_tec         public.rotas.tecnico_id%type;
  v_os_id       public.ordens_servico.id%type;
  v_data        date;
  v_ordem       integer;
  v_campos      jsonb;
  v_plat        double precision;
  v_plng        double precision;
begin
  select empresa_id into v_empresa
    from public.perfis
   where id = auth.uid();

  if v_empresa is null then
    raise exception 'Seu usuário não está ligado a nenhuma empresa.'
      using errcode = 'P0001';
  end if;

  if v_nome = '' then
    raise exception 'Informe o nome do cliente.' using errcode = 'P0001';
  end if;

  if coalesce(p->>'tecnico_id', '') = '' then
    raise exception 'Escolha o técnico responsável.' using errcode = 'P0001';
  end if;

  -- Converte o id do técnico para o tipo certo da coluna, seja qual for.
  v_tec := (jsonb_populate_record(
              null::public.rotas,
              jsonb_build_object('tecnico_id', p->>'tecnico_id')
            )).tecnico_id;

  -- ---------------------------------------------------------------
  -- 1. Cliente: cria se não existe; se existe, atualiza só o que mudou
  --    e preserva as coordenadas já conhecidas.
  --    Se falhar, a OS é criada mesmo assim (como era antes).
  -- ---------------------------------------------------------------
  begin
    select * into v_cli
      from public.clientes
     where empresa_id = v_empresa
       and nome_segurado = v_nome
     limit 1;

    if found then
      v_cli_id := v_cli.id;
      v_lat    := v_cli.latitude_local;
      v_lng    := v_cli.longitude_local;

      update public.clientes
         set telefone = v_tel, cep = v_cep, estado = v_estado,
             cidade = v_cidade, bairro = v_bairro, rua = v_rua,
             numero = v_numero, complemento = v_compl
       where id = v_cli.id
         and (telefone, cep, estado, cidade, bairro, rua, numero, complemento)
             is distinct from
             (v_tel, v_cep, v_estado, v_cidade, v_bairro, v_rua, v_numero, v_compl);
    else
      insert into public.clientes
        (empresa_id, nome_segurado, telefone, cep, estado, cidade,
         bairro, rua, numero, complemento)
      values
        (v_empresa, v_nome, v_tel, v_cep, v_estado, v_cidade,
         v_bairro, v_rua, v_numero, v_compl)
      returning id into v_cli_id;
    end if;
  exception when others then
    v_cli_id := null;
    v_lat := null;
    v_lng := null;
  end;

  -- Ponto confirmado no mapa pelo gestor (se veio e é válido, vale mais
  -- do que qualquer coordenada antiga do cliente).
  begin
    v_plat := nullif(p->>'latitude_local', '')::double precision;
    v_plng := nullif(p->>'longitude_local', '')::double precision;
  exception when others then
    v_plat := null;
    v_plng := null;
  end;

  if v_plat is not null and v_plng is not null
     and v_plat between -90 and 90 and v_plng between -180 and 180 then
    v_lat := v_plat;
    v_lng := v_plng;

    if v_cli_id is not null then
      begin
        update public.clientes
           set latitude_local = v_plat, longitude_local = v_plng
         where id = v_cli_id;
      exception when others then
        null;
      end;
    end if;
  end if;

  -- ---------------------------------------------------------------
  -- 2. Posição na rota do técnico no dia
  -- ---------------------------------------------------------------
  v_data := coalesce(
    nullif(p->>'data_rota', '')::date,
    (nullif(p->>'janela_inicio_agendada', '')::timestamptz
       at time zone 'America/Sao_Paulo')::date,
    (now() at time zone 'America/Sao_Paulo')::date
  );

  select coalesce(max(ordem_rota), 0) + 1 into v_ordem
    from public.rotas
   where tecnico_id = v_tec
     and data_rota = v_data;

  -- ---------------------------------------------------------------
  -- 3. A OS (só aceita os campos permitidos; empresa e status são nossos)
  -- ---------------------------------------------------------------
  select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) into v_campos
    from jsonb_each(p) as e(k, v)
   where e.k in (
     'numero_os', 'nome_segurado', 'telefone', 'seguradora',
     'descricao_servico', 'tipo_servico', 'cep', 'estado', 'cidade',
     'bairro', 'rua', 'numero', 'complemento', 'tecnico_id',
     'informacoes_adicionais', 'valor_mao_obra', 'valor_deslocamento',
     'valor_pecas', 'janela_inicio_agendada', 'janela_fim_agendada',
     'equipamento', 'marca', 'modelo', 'prioridade'
   );

  v_campos := v_campos || jsonb_build_object(
    'equipamento', nullif(btrim(coalesce(p->>'equipamento', '')), ''),
    'marca', nullif(btrim(coalesce(p->>'marca', '')), ''),
    'modelo', nullif(btrim(coalesce(p->>'modelo', '')), ''),
    'prioridade', nullif(btrim(coalesce(p->>'prioridade', '')), '')
  );

  v_campos := v_campos || jsonb_build_object(
    'empresa_id', v_empresa,
    'nome_segurado', v_nome,
    'status', 'pendente',
    'ordem_rota', v_ordem,
    'latitude_local', v_lat,
    'longitude_local', v_lng
  );

  insert into public.ordens_servico (
    empresa_id, numero_os, nome_segurado, telefone, seguradora,
    descricao_servico, tipo_servico, cep, estado, cidade, bairro, rua,
    numero, complemento, tecnico_id, informacoes_adicionais,
    valor_mao_obra, valor_deslocamento, valor_pecas,
    janela_inicio_agendada, janela_fim_agendada,
    latitude_local, longitude_local, status, ordem_rota,
    equipamento, marca, modelo, prioridade
  )
  select
    r.empresa_id, r.numero_os, r.nome_segurado, r.telefone, r.seguradora,
    r.descricao_servico, r.tipo_servico, r.cep, r.estado, r.cidade, r.bairro,
    r.rua, r.numero, r.complemento, r.tecnico_id, r.informacoes_adicionais,
    r.valor_mao_obra, r.valor_deslocamento, r.valor_pecas,
    r.janela_inicio_agendada, r.janela_fim_agendada,
    r.latitude_local, r.longitude_local, r.status, r.ordem_rota,
    r.equipamento, r.marca, r.modelo, r.prioridade
  from jsonb_populate_record(null::public.ordens_servico, v_campos) r
  returning id into v_os_id;

  -- ---------------------------------------------------------------
  -- 4. Linha da rota
  -- ---------------------------------------------------------------
  insert into public.rotas
    (tecnico_id, os_id, data_rota, ordem_rota, ordem_original, otimizada)
  select r.tecnico_id, r.os_id, r.data_rota, r.ordem_rota, r.ordem_rota, false
    from jsonb_populate_record(
           null::public.rotas,
           jsonb_build_object(
             'tecnico_id', p->>'tecnico_id',
             'os_id', v_os_id,
             'data_rota', v_data,
             'ordem_rota', v_ordem
           )
         ) r;

  return jsonb_build_object(
    'os_id', v_os_id,
    'cliente_id', v_cli_id,
    'tem_coordenadas', (v_lat is not null and v_lng is not null)
  );
end;
$$;

revoke all on function public.criar_os_completa(jsonb) from public, anon;
grant execute on function public.criar_os_completa(jsonb) to authenticated;
