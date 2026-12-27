-- 42_expediente_no_deslocamento.sql
-- O deslocamento usava o expediente fixo 08:00-17:00 e ignorava o horário de
-- funcionamento da empresa. Agora usa empresa_horarios (como o app já faz):
-- uma OS às 17:00 numa empresa que fecha às 18:00 deixa de ser marcada como
-- "após expediente".
-- Além disso, o expediente NUNCA impede o técnico de iniciar a OS escolhida:
-- o deslocamento é registrado normalmente (o app pede dupla confirmação).
-- As demais OS do dia continuam sendo marcadas como "após expediente" no
-- planejamento. Rode uma vez no SQL Editor (pode repetir).

CREATE OR REPLACE FUNCTION public.iniciar_deslocamento_os(p_os_id bigint, p_latitude double precision, p_longitude double precision)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    v_tecnico_id UUID;
    v_data DATE;
    v_status TEXT;
    v_lat_cliente DOUBLE PRECISION;
    v_lng_cliente DOUBLE PRECISION;
    v_saida TIMESTAMPTZ;
    v_agora TIMESTAMPTZ := NOW();

    v_lat_atual DOUBLE PRECISION;
    v_lng_atual DOUBLE PRECISION;

    v_distancia DOUBLE PRECISION;
    v_km DOUBLE PRECISION;
    v_minutos INTEGER;
    v_km_acumulado DOUBLE PRECISION := 0;

    v_chegada TIMESTAMPTZ;
    v_inicio TIMESTAMPTZ;
    v_fim TIMESTAMPTZ;
    v_disponivel TIMESTAMPTZ;
    v_limite_inicio TIMESTAMPTZ;

    v_inicio_jornada TIMESTAMPTZ;

    v_empresa_id UUID;
    v_aberto BOOLEAN;
    v_abre TIME;
    v_fecha TIME;
    v_fora_expediente BOOLEAN := FALSE;

    v_tempo_servico INTEGER;
    v_ordem INTEGER := 0;
    v_atualizadas INTEGER := 0;

    v_processadas BIGINT[] := ARRAY[]::BIGINT[];

    v_candidata RECORD;

    v_melhor_id BIGINT;
    v_melhor_lat DOUBLE PRECISION;
    v_melhor_lng DOUBLE PRECISION;
    v_melhor_km DOUBLE PRECISION;
    v_melhor_minutos INTEGER;
    v_melhor_chegada TIMESTAMPTZ;
    v_melhor_tempo INTEGER;
    v_melhor_fim_janela TIMESTAMPTZ;

    v_melhor_valida BOOLEAN;
    v_melhor_distancia DOUBLE PRECISION;

    v_alternativa_id BIGINT;
    v_alternativa_lat DOUBLE PRECISION;
    v_alternativa_lng DOUBLE PRECISION;
    v_alternativa_km DOUBLE PRECISION;
    v_alternativa_minutos INTEGER;
    v_alternativa_chegada TIMESTAMPTZ;
    v_alternativa_tempo INTEGER;
    v_alternativa_fim_janela TIMESTAMPTZ;

    v_janela_valida BOOLEAN;
    v_tem_alternativa BOOLEAN;

    v_primeira BOOLEAN := TRUE;
    v_selecionada_apos_expediente BOOLEAN := FALSE;

BEGIN
    -- 1. Validar GPS.
    IF p_latitude IS NULL OR p_longitude IS NULL
       OR p_latitude NOT BETWEEN -90 AND 90
       OR p_longitude NOT BETWEEN -180 AND 180 THEN
        RAISE EXCEPTION 'Localização GPS inválida.';
    END IF;

    -- 2. Identificar OS e técnico autenticado.
    SELECT
        o.tecnico_id,
        (o.janela_inicio_agendada AT TIME ZONE 'America/Sao_Paulo')::DATE,
        COALESCE(UPPER(REPLACE(TRIM(o.status), '_', ' ')), ''),
        o.latitude_local,
        o.longitude_local,
        o.horario_saida_real
    INTO
        v_tecnico_id,
        v_data,
        v_status,
        v_lat_cliente,
        v_lng_cliente,
        v_saida
    FROM public.ordens_servico o
    INNER JOIN public.tecnicos t ON t.id = o.tecnico_id
    WHERE o.id = p_os_id
      AND COALESCE(o.deletado, FALSE) = FALSE
      AND t.user_id = auth.uid()
    FOR UPDATE OF o;

    IF v_tecnico_id IS NULL THEN
        RAISE EXCEPTION
            'OS não encontrada ou não pertence ao técnico autenticado.';
    END IF;

    IF v_data IS NULL THEN
        RAISE EXCEPTION 'A OS não possui horário agendado.';
    END IF;

    IF v_status NOT IN (
        'PENDENTE',
        'GARANTIA',
        'RETORNO',
        'RETORNO CONCLUSAO',
        'EM DESLOCAMENTO'
    ) THEN
        RAISE EXCEPTION
            'Esta OS não pode iniciar deslocamento. Status: %',
            v_status;
    END IF;

    IF v_lat_cliente IS NULL OR v_lng_cliente IS NULL THEN
        RAISE EXCEPTION
            'A OS não possui coordenadas de localização do cliente.';
    END IF;

    -- 3. Bloqueio por técnico e jornada.
    PERFORM pg_advisory_xact_lock(
        hashtextextended(
            v_tecnico_id::TEXT || ':' || v_data::TEXT,
            0
        )
    );


    -- 3.1. Se esta OS já possui deslocamento GPS aberto,
    -- preservar o deslocamento existente e não recalcular.
    IF EXISTS (
        SELECT 1
        FROM public.deslocamentos_os d
        WHERE d.os_id = p_os_id
          AND d.tecnico_id = v_tecnico_id
          AND d.status = 'em_andamento'
    ) THEN
        RETURN jsonb_build_object(
            'sucesso', TRUE,
            'apos_expediente', FALSE,
            'os_id', p_os_id,
            'tecnico_id', v_tecnico_id,
            'data_jornada', v_data,
            'mensagem', 'Deslocamento GPS já iniciado. Preservando registro existente.'
        );
    END IF;

    -- 4. Definir início e limite do expediente em São Paulo, usando o
    -- horário de funcionamento da empresa para o dia da OS
    -- (Configurações > Horário de funcionamento). Sem horário cadastrado,
    -- vale o padrão 08:00 às 17:00.
    SELECT t.empresa_id
    INTO v_empresa_id
    FROM public.tecnicos t
    WHERE t.id = v_tecnico_id;

    SELECT h.aberto, h.abre::TIME, h.fecha::TIME
    INTO v_aberto, v_abre, v_fecha
    FROM public.empresa_horarios h
    WHERE h.empresa_id = v_empresa_id
      AND h.dia_semana = EXTRACT(DOW FROM v_data)::INTEGER
    LIMIT 1;

    IF NOT FOUND THEN
        v_abre := TIME '08:00';
        v_fecha := TIME '17:00';
    ELSIF COALESCE(v_aberto, TRUE) = FALSE THEN
        -- Dia sem expediente, mas a OS foi agendada: não bloquear.
        v_abre := TIME '00:00';
        v_fecha := TIME '23:59:59';
    ELSE
        v_abre := COALESCE(v_abre, TIME '08:00');
        v_fecha := COALESCE(v_fecha, TIME '17:00');
    END IF;

    v_inicio_jornada := GREATEST(
        v_agora,
        (v_data + v_abre) AT TIME ZONE 'America/Sao_Paulo'
    );

    v_limite_inicio :=
        (v_data + v_fecha)
        AT TIME ZONE 'America/Sao_Paulo';

    -- 5. GPS atual é a origem inicial.
    v_lat_atual := p_latitude;
    v_lng_atual := p_longitude;
    v_disponivel := v_inicio_jornada;

    -- 6. Planejar primeiro a OS selecionada.
    -- As demais serão escolhidas pela menor distância viável.
    WHILE TRUE LOOP

        v_melhor_id := NULL;
        v_melhor_valida := FALSE;
        v_melhor_distancia := 'Infinity'::DOUBLE PRECISION;

        v_alternativa_id := NULL;
        v_tem_alternativa := FALSE;
        v_alternativa_fim_janela := NULL;

        FOR v_candidata IN
            SELECT
                o.id,
                o.latitude_local,
                o.longitude_local,
                o.janela_inicio_agendada,
                o.janela_fim_agendada,
                o.tipo_servico,
                o.tempo_estimado_minutos,
                o.ordem_rota
            FROM public.ordens_servico o
            WHERE o.tecnico_id = v_tecnico_id
              AND COALESCE(o.deletado, FALSE) = FALSE
              AND o.janela_inicio_agendada IS NOT NULL
              AND (
                  o.janela_inicio_agendada
                  AT TIME ZONE 'America/Sao_Paulo'
              )::DATE = v_data
              AND (
                  (
                      v_primeira
                      AND o.id = p_os_id
                  )
                  OR
                  (
                      NOT v_primeira
                      AND o.id <> ALL(v_processadas)
                      AND UPPER(REPLACE(TRIM(o.status), '_', ' '))
                          IN (
                              'PENDENTE',
                              'GARANTIA',
                              'RETORNO',
                              'RETORNO CONCLUSAO'
                          )
                  )
              )
            ORDER BY
                o.ordem_rota NULLS LAST,
                o.janela_inicio_agendada,
                o.id
        LOOP

            -- Distância.
            IF v_candidata.latitude_local IS NOT NULL
               AND v_candidata.longitude_local IS NOT NULL THEN

                v_distancia :=
                    2 * 6371 * ASIN(
                        LEAST(
                            1,
                            SQRT(
                                POWER(
                                    SIN(
                                        RADIANS(
                                            v_candidata.latitude_local
                                            - v_lat_atual
                                        ) / 2
                                    ),
                                    2
                                )
                                +
                                COS(RADIANS(v_lat_atual))
                                * COS(RADIANS(v_candidata.latitude_local))
                                * POWER(
                                    SIN(
                                        RADIANS(
                                            v_candidata.longitude_local
                                            - v_lng_atual
                                        ) / 2
                                    ),
                                    2
                                )
                            )
                        )
                    );

                v_km := v_distancia * 1.25;
            ELSE
                v_km := 0;
            END IF;

            v_minutos := CEIL((v_km / 30.0) * 60)::INTEGER;

            -- Tempo de serviço conforme Flutter.
            v_tempo_servico :=
                CASE
                    WHEN LOWER(TRIM(COALESCE(v_candidata.tipo_servico, '')))
                        IN ('garantia') THEN 90

                    WHEN LOWER(TRIM(COALESCE(v_candidata.tipo_servico, '')))
                        IN ('retorno', 'conclusão', 'conclusao') THEN 60

                    WHEN LOWER(TRIM(COALESCE(v_candidata.tipo_servico, '')))
                        IN ('emergencial') THEN 40

                    WHEN LOWER(TRIM(COALESCE(v_candidata.tipo_servico, '')))
                        IN ('serviço novo', 'servico novo') THEN 40

                    ELSE COALESCE(
                        NULLIF(v_candidata.tempo_estimado_minutos, 0),
                        60
                    )
                END;

            -- Chegada respeitando a janela do cliente.
            v_chegada := GREATEST(
                v_disponivel + make_interval(mins => v_minutos),
                COALESCE(
                    v_candidata.janela_inicio_agendada,
                    v_disponivel
                )
            );

            -- Início efetivo após os 10 minutos de tolerância.
            v_inicio := v_chegada + INTERVAL '10 minutes';

            -- A OS escolhida pelo técnico sempre entra no planejamento; só as
            -- demais não podem começar depois do fechamento do expediente.
            IF v_inicio > v_limite_inicio THEN
                IF v_primeira THEN
                    v_fora_expediente := TRUE;
                ELSE
                    CONTINUE;
                END IF;
            END IF;

            v_fim := v_inicio
                + make_interval(mins => v_tempo_servico);

            v_janela_valida :=
                v_candidata.janela_fim_agendada IS NULL
                OR v_chegada <= v_candidata.janela_fim_agendada;

            -- Melhor alternativa, caso nenhuma respeite a janela.
            IF NOT v_tem_alternativa THEN
                v_tem_alternativa := TRUE;
                v_alternativa_id := v_candidata.id;
                v_alternativa_lat := v_candidata.latitude_local;
                v_alternativa_lng := v_candidata.longitude_local;
                v_alternativa_km := v_km;
                v_alternativa_minutos := v_minutos;
                v_alternativa_chegada := v_chegada;
                v_alternativa_tempo := v_tempo_servico;
                v_alternativa_fim_janela :=
                    v_candidata.janela_fim_agendada;

            ELSIF v_candidata.janela_fim_agendada IS NOT NULL
              AND (
                  v_alternativa_fim_janela IS NULL
                  OR v_candidata.janela_fim_agendada
                     < v_alternativa_fim_janela
              ) THEN

                v_alternativa_id := v_candidata.id;
                v_alternativa_lat := v_candidata.latitude_local;
                v_alternativa_lng := v_candidata.longitude_local;
                v_alternativa_km := v_km;
                v_alternativa_minutos := v_minutos;
                v_alternativa_chegada := v_chegada;
                v_alternativa_tempo := v_tempo_servico;
                v_alternativa_fim_janela :=
                    v_candidata.janela_fim_agendada;
            END IF;

            -- Priorizar janela válida e menor distância.
            IF v_janela_valida THEN
                IF NOT v_melhor_valida
                   OR v_km < v_melhor_distancia THEN

                    v_melhor_valida := TRUE;
                    v_melhor_distancia := v_km;

                    v_melhor_id := v_candidata.id;
                    v_melhor_lat := v_candidata.latitude_local;
                    v_melhor_lng := v_candidata.longitude_local;
                    v_melhor_km := v_km;
                    v_melhor_minutos := v_minutos;
                    v_melhor_chegada := v_chegada;
                    v_melhor_tempo := v_tempo_servico;
                    v_melhor_fim_janela :=
                        v_candidata.janela_fim_agendada;
                END IF;
            END IF;

        END LOOP;

        -- Se nenhuma janela válida, usar a alternativa.
        IF v_melhor_id IS NULL AND v_alternativa_id IS NOT NULL THEN
            v_melhor_id := v_alternativa_id;
            v_melhor_lat := v_alternativa_lat;
            v_melhor_lng := v_alternativa_lng;
            v_melhor_km := v_alternativa_km;
            v_melhor_minutos := v_alternativa_minutos;
            v_melhor_chegada := v_alternativa_chegada;
            v_melhor_tempo := v_alternativa_tempo;
            v_melhor_fim_janela := v_alternativa_fim_janela;
        END IF;

        -- Nenhuma OS restante pode começar até o fechamento.
        IF v_melhor_id IS NULL THEN

            UPDATE public.ordens_servico o
            SET
                apos_expediente = TRUE,
                ordem_rota = NULL,
                previsao_chegada = NULL,
                inicio_cronometro = NULL,
                previsao_fim_atendimento = NULL,
                km_trecho = NULL,
                minutos_trecho = NULL,
                km_acumulado = NULL,
                rota_calculo_local = TRUE,
                updated_at = NOW()
            WHERE o.tecnico_id = v_tecnico_id
              AND COALESCE(o.deletado, FALSE) = FALSE
              AND o.janela_inicio_agendada IS NOT NULL
              AND (
                  o.janela_inicio_agendada
                  AT TIME ZONE 'America/Sao_Paulo'
              )::DATE = v_data
              AND o.id <> ALL(v_processadas)
              AND (
                  o.id = p_os_id
                  OR UPPER(REPLACE(TRIM(o.status), '_', ' '))
                     IN (
                         'PENDENTE',
                         'GARANTIA',
                         'RETORNO',
                         'RETORNO CONCLUSAO'
                     )
              );

            IF v_primeira THEN
                v_selecionada_apos_expediente := TRUE;
            END IF;

            EXIT;
        END IF;

        -- Atualizar previsão da parada escolhida.
        v_ordem := v_ordem + 1;
        v_km_acumulado := v_km_acumulado + v_melhor_km;

        UPDATE public.ordens_servico
        SET
            apos_expediente = FALSE,
            ordem_rota = v_ordem,
            km_trecho = v_melhor_km,
            minutos_trecho = v_melhor_minutos,
            km_acumulado = v_km_acumulado,
            previsao_chegada = v_melhor_chegada,
            inicio_cronometro =
                v_melhor_chegada + INTERVAL '10 minutes',
            previsao_fim_atendimento =
                v_melhor_chegada
                + INTERVAL '10 minutes'
                + make_interval(mins => v_melhor_tempo),
            minutos_tolerancia_chegada = 10,
            rota_calculo_local = TRUE,
            tempo_estimado_minutos = v_melhor_tempo,
            updated_at = NOW()
        WHERE id = v_melhor_id;

        v_atualizadas := v_atualizadas + 1;

        v_processadas := array_append(v_processadas, v_melhor_id);

        -- Depois que a primeira OS foi considerada viável,
        -- liberar a OS anterior para participar do novo planejamento.
        IF v_primeira THEN
            UPDATE public.ordens_servico o
            SET
                status = 'PENDENTE',
                updated_at = NOW()
            WHERE o.tecnico_id = v_tecnico_id
              AND o.id <> p_os_id
              AND COALESCE(o.deletado, FALSE) = FALSE
              AND UPPER(REPLACE(TRIM(o.status), '_', ' ')) =
                  'EM DESLOCAMENTO'
              AND o.janela_inicio_agendada IS NOT NULL
              AND (
                  o.janela_inicio_agendada
                  AT TIME ZONE 'America/Sao_Paulo'
              )::DATE = v_data;
        END IF;


        -- Próxima origem será o cliente desta OS.
        IF v_melhor_lat IS NOT NULL
           AND v_melhor_lng IS NOT NULL THEN
            v_lat_atual := v_melhor_lat;
            v_lng_atual := v_melhor_lng;
        END IF;

        v_disponivel :=
            v_melhor_chegada
            + INTERVAL '10 minutes'
            + make_interval(mins => v_melhor_tempo);

        v_primeira := FALSE;

    END LOOP;

    -- Se a primeira OS não puder iniciar, não abrir deslocamento.
    IF v_selecionada_apos_expediente THEN
        RETURN jsonb_build_object(
            'sucesso', TRUE,
            'apos_expediente', TRUE,
            'os_id', p_os_id,
            'tecnico_id', v_tecnico_id,
            'data_jornada', v_data,
            'os_recalculadas', v_atualizadas,
            'mensagem', 'OS após expediente. Nenhum deslocamento GPS foi iniciado.'
        );
    END IF;

    -- 7. Devolver a OS anterior para PENDENTE.
    UPDATE public.ordens_servico o
    SET
        status = 'PENDENTE',
        updated_at = NOW()
    WHERE o.tecnico_id = v_tecnico_id
      AND o.id <> p_os_id
      AND COALESCE(o.deletado, FALSE) = FALSE
      AND UPPER(REPLACE(TRIM(o.status), '_', ' ')) =
          'EM DESLOCAMENTO'
      AND o.janela_inicio_agendada IS NOT NULL
      AND (
          o.janela_inicio_agendada
          AT TIME ZONE 'America/Sao_Paulo'
      )::DATE = v_data;

    -- 8. Registrar GPS atual do técnico.
    INSERT INTO public.tecnicos_localizacao (
        tecnico_id,
        latitude,
        longitude,
        atualizado_em,
        ultima_os_id
    )
    VALUES (
        v_tecnico_id,
        p_latitude,
        p_longitude,
        timezone('America/Sao_Paulo', NOW()),
        p_os_id
    )
    ON CONFLICT (tecnico_id)
    DO UPDATE SET
        latitude = EXCLUDED.latitude,
        longitude = EXCLUDED.longitude,
        atualizado_em = EXCLUDED.atualizado_em,
        ultima_os_id = EXCLUDED.ultima_os_id;

    -- 9. Iniciar deslocamento da OS selecionada.
    UPDATE public.ordens_servico
    SET
        status = 'EM_DESLOCAMENTO',
        horario_saida_real = COALESCE(horario_saida_real, NOW()),
        updated_at = NOW()
    WHERE id = p_os_id;

    SELECT horario_saida_real
    INTO v_saida
    FROM public.ordens_servico
    WHERE id = p_os_id;

    RETURN jsonb_build_object(
        'sucesso', TRUE,
        'apos_expediente', FALSE,
        'os_id', p_os_id,
        'tecnico_id', v_tecnico_id,
        'data_jornada', v_data,
        'latitude', p_latitude,
        'longitude', p_longitude,
        'os_recalculadas', v_atualizadas,
        'horario_saida', v_saida,
        'fora_expediente', v_fora_expediente
    );
END;
$function$;

revoke execute on function public.iniciar_deslocamento_os(bigint, double precision, double precision) from public, anon;
grant execute on function public.iniciar_deslocamento_os(bigint, double precision, double precision) to authenticated, service_role;
