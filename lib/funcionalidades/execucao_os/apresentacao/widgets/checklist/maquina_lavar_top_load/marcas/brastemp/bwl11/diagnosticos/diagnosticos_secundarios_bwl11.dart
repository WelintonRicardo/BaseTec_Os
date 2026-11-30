import '../../../../modelos/fluxo_diagnostico.dart';
import '../../../../modelos/opcao_resposta.dart';
import '../../../../modelos/pergunta_diagnostico.dart';

class DiagnosticosSecundariosBwl11 {
  static PerguntaDiagnostico _pergunta({
    required String id,
    required String titulo,
    String? descricao,
    required String idSim,
    required String textoSim,
    String? proximaSim,
    String? orientacaoSim,
    bool encerraSim = false,
    required String idNao,
    required String textoNao,
    String? proximaNao,
    String? orientacaoNao,
    bool encerraNao = false,
    bool exigeTeste = false,
    String? alerta,
  }) {
    return PerguntaDiagnostico(
      id: id,
      titulo: titulo,
      descricao: descricao,
      exigeTesteTecnico: exigeTeste,
      alertaSeguranca: alerta,
      opcoes: [
        OpcaoResposta(
          id: idSim,
          titulo: textoSim,
          proximaPerguntaId: proximaSim,
          orientacao: orientacaoSim,
          encerraDiagnostico: encerraSim || proximaSim == null,
        ),
        OpcaoResposta(
          id: idNao,
          titulo: textoNao,
          proximaPerguntaId: proximaNao,
          orientacao: orientacaoNao,
          encerraDiagnostico: encerraNao || proximaNao == null,
        ),
      ],
    );
  }

  static PerguntaDiagnostico _codigoErro(String proxima) {
    return PerguntaDiagnostico(
      id: 'codigo_erro',
      titulo:
          'A lavadora apresenta algum código de erro ou sinalização anormal?',
      descricao: 'Observe os LEDs e o comportamento do painel.',
      opcoes: [
        const OpcaoResposta(
          id: 'erro_1',
          titulo: 'Erro 1',
          orientacao:
              'Verifique a tensão nominal da lavadora e a tensão da rede elétrica.',
          encerraDiagnostico: true,
        ),
        const OpcaoResposta(
          id: 'erro_2',
          titulo: 'Erro 2',
          orientacao:
              'Verifique abastecimento e pressão de água. O manual relaciona esse erro à demora excessiva para atingir o nível.',
          encerraDiagnostico: true,
        ),
        OpcaoResposta(
          id: 'sem_codigo',
          titulo: 'Não apresenta código de erro',
          proximaPerguntaId: proxima,
        ),
        const OpcaoResposta(
          id: 'nao_identificado',
          titulo: 'Não consegui identificar',
          orientacao:
              'Registrar foto ou vídeo do painel para avaliação posterior.',
          encerraDiagnostico: true,
        ),
      ],
    );
  }

  static FluxoDiagnostico _fluxo({
    required String id,
    required String titulo,
    required String primeiraPergunta,
    required Map<String, PerguntaDiagnostico> perguntas,
  }) {
    return FluxoDiagnostico(
      id: id,
      titulo: titulo,
      fabricante: 'Brastemp',
      familia: 'Máquina de lavar Top Load',
      modeloReferencia: 'BWL11AB / BWL11AR',
      perguntaInicialId: 'codigo_erro',
      perguntas: {'codigo_erro': _codigoErro(primeiraPergunta), ...perguntas},
    );
  }

  // ----------------------------------------------------------
  // 2. NÃO LAVA
  // ----------------------------------------------------------

  static FluxoDiagnostico naoLava() {
    return _fluxo(
      id: 'bwl11_nao_lava',
      titulo: 'Lavadora não lava',
      primeiraPergunta: 'recebe_agua',
      perguntas: {
        'recebe_agua': _pergunta(
          id: 'recebe_agua',
          titulo: 'A lavadora recebe água normalmente?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'atinge_nivel',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Direcionar para o diagnóstico de não entrada de água.',
        ),
        'atinge_nivel': _pergunta(
          id: 'atinge_nivel',
          titulo: 'A lavadora atinge o nível de água selecionado?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'motor_tenta',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar abastecimento, válvula, pressostato e mangueira de pressão.',
        ),
        'motor_tenta': _pergunta(
          id: 'motor_tenta',
          titulo:
              'O motor apresenta tentativa de funcionamento durante a lavagem?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'agitador_movimenta',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao: 'Investigar circuito de acionamento, motor e comando.',
        ),
        'agitador_movimenta': _pergunta(
          id: 'agitador_movimenta',
          titulo: 'O agitador movimenta as roupas corretamente?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Verificar carga, distribuição das roupas, programa selecionado e eficiência da lavagem.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'mecanismo',
        ),
        'mecanismo': _pergunta(
          id: 'mecanismo',
          titulo: 'Existe travamento ou falha no mecanismo de agitação?',
          exigeTeste: true,
          alerta:
              'Desconecte a lavadora antes de realizar inspeções mecânicas.',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Identificar o componente travado ou danificado e confirmar a necessidade de reparo.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar motor, capacitor, conexões e circuito de comando.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 3. RESÍDUO DE SABÃO NO MULTI-DISPENSER
  // ----------------------------------------------------------

  static FluxoDiagnostico residuoSabao() {
    return _fluxo(
      id: 'bwl11_residuo_sabao',
      titulo: 'Resíduo de sabão no Multi-Dispenser',
      primeiraPergunta: 'dispenser_encaixado',
      perguntas: {
        'dispenser_encaixado': _pergunta(
          id: 'dispenser_encaixado',
          titulo: 'O dispenser está corretamente encaixado?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'dispenser_limpo',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Corrigir o encaixe do dispenser e verificar se o problema persiste.',
        ),
        'dispenser_limpo': _pergunta(
          id: 'dispenser_limpo',
          titulo: 'O dispenser apresenta sujeira ou obstrução?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Realizar limpeza do compartimento e verificar os canais de passagem.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'agua_dispenser',
        ),
        'agua_dispenser': _pergunta(
          id: 'agua_dispenser',
          titulo: 'A água chega corretamente ao compartimento do dispenser?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'produto_quantidade',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar válvula, distribuição de água e obstruções nos canais do dispenser.',
        ),
        'produto_quantidade': _pergunta(
          id: 'produto_quantidade',
          titulo: 'O produto e a quantidade utilizados estão adequados?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar distribuição de água e funcionamento do sistema do dispenser.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Orientar o cliente sobre produto adequado e quantidade recomendada.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 4. NÃO SOLTA ÁGUA
  // ----------------------------------------------------------

  static FluxoDiagnostico naoSoltaAgua() {
    return _fluxo(
      id: 'bwl11_nao_solta_agua',
      titulo: 'Lavadora não solta água',
      primeiraPergunta: 'mangueira_saida',
      perguntas: {
        'mangueira_saida': _pergunta(
          id: 'mangueira_saida',
          titulo: 'A mangueira de saída está dobrada ou obstruída?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim: 'Corrigir a dobra ou obstrução e testar novamente.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'bomba_funciona',
        ),
        'bomba_funciona': _pergunta(
          id: 'bomba_funciona',
          titulo: 'A bomba de drenagem apresenta funcionamento?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'bomba_escoa',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Verificar alimentação elétrica, conexões e bomba de drenagem.',
          exigeTeste: true,
          alerta:
              'Desconecte o equipamento antes de acessar a bomba e seus conectores.',
        ),
        'bomba_escoa': _pergunta(
          id: 'bomba_escoa',
          titulo: 'A bomba consegue retirar a água do equipamento?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar controle de nível, sequência do programa e comando de drenagem.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar obstrução interna, rotor e condição mecânica da bomba.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 5. NÃO ENTRA ÁGUA
  // ----------------------------------------------------------

  static FluxoDiagnostico naoEntraAgua() {
    return _fluxo(
      id: 'bwl11_nao_entra_agua',
      titulo: 'Lavadora não entra água',
      primeiraPergunta: 'torneira_aberta',
      perguntas: {
        'torneira_aberta': _pergunta(
          id: 'torneira_aberta',
          titulo: 'A torneira de abastecimento está aberta?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'pressao_agua',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao: 'Abrir o abastecimento e testar novamente.',
        ),
        'pressao_agua': _pergunta(
          id: 'pressao_agua',
          titulo: 'Existe pressão de água suficiente?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'mangueira_entrada',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Verificar abastecimento hidráulico e pressão disponível.',
        ),
        'mangueira_entrada': _pergunta(
          id: 'mangueira_entrada',
          titulo: 'A mangueira de entrada está livre e sem dobras?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'valvula_acionada',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao: 'Corrigir dobra, obstrução ou instalação inadequada.',
        ),
        'valvula_acionada': _pergunta(
          id: 'valvula_acionada',
          titulo: 'A válvula recebe alimentação quando solicitada?',
          exigeTeste: true,
          alerta:
              'Medições energizadas somente por técnico qualificado, seguindo o procedimento do fabricante.',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'valvula_passagem',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar chicote, conectores, comando e circuito de acionamento.',
        ),
        'valvula_passagem': _pergunta(
          id: 'valvula_passagem',
          titulo: 'A válvula permite a passagem de água quando acionada?',
          exigeTeste: true,
          alerta:
              'Desconecte o equipamento antes de desmontar ou testar a válvula.',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar filtros, mangueiras internas, pressostato e controle de nível.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Possível falha na válvula. Confirmar por teste técnico antes de substituir.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 6. ENTRANDO ÁGUA DIRETO
  // ----------------------------------------------------------

  static FluxoDiagnostico entrandoAguaDireto() {
    return _fluxo(
      id: 'bwl11_entrando_agua_direto',
      titulo: 'Lavadora entrando água direto',
      primeiraPergunta: 'agua_sem_energia',
      perguntas: {
        'agua_sem_energia': _pergunta(
          id: 'agua_sem_energia',
          titulo:
              'A água continua entrando mesmo com a lavadora desconectada da tomada?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Possível falha mecânica ou vedação comprometida da válvula. Manter o abastecimento fechado até a avaliação.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'agua_sem_comando',
        ),
        'agua_sem_comando': _pergunta(
          id: 'agua_sem_comando',
          titulo:
              'A água entra mesmo quando a lavadora não solicita abastecimento?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'valvula_vedacao',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Registrar em qual etapa ocorre a entrada de água e investigar o controle do nível.',
        ),
        'valvula_vedacao': _pergunta(
          id: 'valvula_vedacao',
          titulo: 'A válvula veda corretamente quando desenergizada?',
          exigeTeste: true,
          alerta:
              'Realizar inspeção com o equipamento desconectado e abastecimento controlado.',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'mangueira_pressostato',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Possível válvula travada ou com vedação comprometida. Confirmar e substituir se necessário.',
        ),
        'mangueira_pressostato': _pergunta(
          id: 'mangueira_pressostato',
          titulo: 'A mangueira do pressostato está conectada e sem obstrução?',
          exigeTeste: true,
          alerta:
              'Desconecte o equipamento antes de acessar componentes internos.',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar pressostato, circuito de controle e acionamento da válvula.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Corrigir conexão, obstrução ou dano na mangueira e testar novamente.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 7. AQUECIMENTO DO PAINEL
  // ----------------------------------------------------------

  static FluxoDiagnostico aquecimentoPainel() {
    return _fluxo(
      id: 'bwl11_aquecimento_painel',
      titulo: 'Aquecimento do painel',
      primeiraPergunta: 'cheiro_queimado',
      perguntas: {
        'cheiro_queimado': _pergunta(
          id: 'cheiro_queimado',
          titulo: 'Existe cheiro de queimado, fumaça ou aquecimento excessivo?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Interromper o uso, desconectar da tomada e realizar inspeção técnica antes de energizar novamente.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'local_aquecimento',
        ),
        'local_aquecimento': _pergunta(
          id: 'local_aquecimento',
          titulo: 'O aquecimento está concentrado na região do comando?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'conexoes_painel',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Identificar e registrar a região exata do aquecimento antes de prosseguir.',
        ),
        'conexoes_painel': _pergunta(
          id: 'conexoes_painel',
          titulo:
              'Existem conexões frouxas, oxidação ou sinais de escurecimento?',
          exigeTeste: true,
          alerta:
              'Desconecte o equipamento antes da inspeção interna. Não realizar testes energizados sem qualificação.',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Identificar a conexão ou componente afetado e confirmar a origem do aquecimento.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar tecnicamente o circuito do painel e seus componentes.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 8. AGITA E PARA
  // ----------------------------------------------------------

  static FluxoDiagnostico agitaEPara() {
    return _fluxo(
      id: 'bwl11_agita_e_para',
      titulo: 'Lavadora agita e para',
      primeiraPergunta: 'interrupcao_repetida',
      perguntas: {
        'interrupcao_repetida': _pergunta(
          id: 'interrupcao_repetida',
          titulo: 'A interrupção acontece sempre no mesmo momento?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'codigo_durante',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'sobrecarga',
        ),
        'codigo_durante': _pergunta(
          id: 'codigo_durante',
          titulo: 'O painel apresenta sinalização quando a lavadora para?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Registrar o padrão dos LEDs e identificar a sinalização conforme o manual.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'motor_retorna',
        ),
        'sobrecarga': _pergunta(
          id: 'sobrecarga',
          titulo: 'Existe excesso de carga ou travamento mecânico?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Corrigir a carga ou investigar o travamento mecânico.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'motor_retorna',
        ),
        'motor_retorna': _pergunta(
          id: 'motor_retorna',
          titulo: 'O motor tenta voltar a funcionar após a interrupção?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar motor, capacitor, conexões e mecanismo de acionamento.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar circuito de comando, alimentação e condição de acionamento.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 9. AGITAÇÃO LENTA
  // ----------------------------------------------------------

  static FluxoDiagnostico agitacaoLenta() {
    return _fluxo(
      id: 'bwl11_agitacao_lenta',
      titulo: 'Agitação lenta',
      primeiraPergunta: 'carga_correta',
      perguntas: {
        'carga_correta': _pergunta(
          id: 'carga_correta',
          titulo:
              'A quantidade de roupas está dentro da capacidade recomendada?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'agitador_travado',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao: 'Reduzir a carga e testar novamente.',
        ),
        'agitador_travado': _pergunta(
          id: 'agitador_travado',
          titulo: 'O agitador apresenta resistência ou travamento?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar mecanismo, transmissão e possíveis obstruções.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'motor_fraco',
        ),
        'motor_fraco': _pergunta(
          id: 'motor_fraco',
          titulo: 'O motor apresenta funcionamento fraco ou irregular?',
          exigeTeste: true,
          alerta:
              'Testes elétricos devem seguir os procedimentos do fabricante e ser realizados por técnico qualificado.',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'capacitor',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar mecanismo de transmissão, acionamento e circuito de comando.',
        ),
        'capacitor': _pergunta(
          id: 'capacitor',
          titulo: 'O capacitor apresenta resultado fora da especificação?',
          exigeTeste: true,
          alerta:
              'Desconecte a lavadora e descarregue o capacitor com procedimento apropriado antes do teste.',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Confirmar a especificação do componente e substituir somente após confirmar a falha.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar motor, conexões e mecanismo de transmissão.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 10. NÃO AGITA
  // ----------------------------------------------------------

  static FluxoDiagnostico naoAgita() {
    return _fluxo(
      id: 'bwl11_nao_agita',
      titulo: 'Lavadora não agita',
      primeiraPergunta: 'enche_normal',
      perguntas: {
        'enche_normal': _pergunta(
          id: 'enche_normal',
          titulo: 'A lavadora enche de água normalmente?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'motor_aciona',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Direcionar para diagnóstico de entrada de água e controle de nível.',
        ),
        'motor_aciona': _pergunta(
          id: 'motor_aciona',
          titulo: 'O motor apresenta algum sinal de acionamento?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'agitador_movimenta',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar alimentação, conexões, comando e circuito de acionamento.',
        ),
        'agitador_movimenta': _pergunta(
          id: 'agitador_movimenta',
          titulo: 'O motor funciona, mas o agitador não movimenta?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar transmissão, acoplamento e mecanismo de agitação.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'motor_capacitor',
        ),
        'motor_capacitor': _pergunta(
          id: 'motor_capacitor',
          titulo:
              'O motor e o capacitor apresentam funcionamento dentro das especificações?',
          exigeTeste: true,
          alerta:
              'Realizar medições somente com instrumentos adequados e seguindo o procedimento técnico.',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar circuito de comando e sequência de acionamento.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Identificar se a falha está no motor, capacitor ou conexões antes de substituir componentes.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 11. BARULHO / TREPIDANDO
  // ----------------------------------------------------------

  static FluxoDiagnostico barulhoTrepidacao() {
    return _fluxo(
      id: 'bwl11_barulho_trepidacao',
      titulo: 'Barulho / trepidando',
      primeiraPergunta: 'momento_barulho',
      perguntas: {
        'momento_barulho': _pergunta(
          id: 'momento_barulho',
          titulo: 'Em qual etapa o barulho aparece?',
          idSim: 'agitacao',
          textoSim: 'Durante a agitação',
          proximaSim: 'nivelamento',
          idNao: 'centrifugacao',
          textoNao: 'Durante a centrifugação',
          proximaNao: 'nivelamento',
        ),
        'nivelamento': _pergunta(
          id: 'nivelamento',
          titulo: 'A lavadora está corretamente nivelada e apoiada?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'carga_distribuida',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Corrigir nivelamento e apoio da lavadora e realizar novo teste.',
        ),
        'carga_distribuida': _pergunta(
          id: 'carga_distribuida',
          titulo: 'As roupas estão distribuídas corretamente no cesto?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'folga_mecanica',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Redistribuir as roupas e verificar se o ruído desaparece.',
        ),
        'folga_mecanica': _pergunta(
          id: 'folga_mecanica',
          titulo: 'Existe folga, atrito ou ruído anormal no conjunto mecânico?',
          exigeTeste: true,
          alerta:
              'Desconecte o equipamento antes de inspecionar componentes internos.',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Localizar o componente responsável pelo ruído e avaliar desgaste ou dano.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Registrar o tipo e o momento do ruído e aprofundar a inspeção mecânica.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 12. MANCHAS NAS ROUPAS
  // ----------------------------------------------------------

  static FluxoDiagnostico manchasRoupas() {
    return _fluxo(
      id: 'bwl11_manchas_roupas',
      titulo: 'Manchas nas roupas',
      primeiraPergunta: 'apos_lavagem',
      perguntas: {
        'apos_lavagem': _pergunta(
          id: 'apos_lavagem',
          titulo: 'As manchas aparecem após o processo de lavagem?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'residuo_dispenser',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar se as manchas já estavam presentes antes da lavagem e registrar a condição das roupas.',
        ),
        'residuo_dispenser': _pergunta(
          id: 'residuo_dispenser',
          titulo: 'Existe acúmulo de sabão ou amaciante no dispenser?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Realizar limpeza do dispenser e orientar o uso correto dos produtos.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'sujeira_interna',
        ),
        'sujeira_interna': _pergunta(
          id: 'sujeira_interna',
          titulo: 'Existe sujeira ou resíduo no cesto e no agitador?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Realizar limpeza técnica adequada e verificar se o problema persiste.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'produto_adequado',
        ),
        'produto_adequado': _pergunta(
          id: 'produto_adequado',
          titulo: 'O produto e a quantidade utilizados são adequados?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'contaminacao',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Orientar o cliente sobre produto, dosagem e forma de utilização.',
        ),
        'contaminacao': _pergunta(
          id: 'contaminacao',
          titulo:
              'Existe suspeita de contaminação ou resíduo interno no equipamento?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar origem do resíduo e realizar limpeza ou reparo conforme a causa encontrada.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Registrar as características das manchas e investigar fatores externos, produtos utilizados e condições das roupas.',
        ),
      },
    );

    
  }

  // ----------------------------------------------------------
  // 13. LIGA, MAS NÃO INICIA O CICLO
  // ----------------------------------------------------------

  static FluxoDiagnostico naoIniciaCiclo() {
    return _fluxo(
      id: 'bwl11_nao_inicia_ciclo',
      titulo: 'Lavadora liga, mas não inicia o ciclo',
      primeiraPergunta: 'programa_selecionado',
      perguntas: {
        'programa_selecionado': _pergunta(
          id: 'programa_selecionado',
          titulo: 'Um programa de lavagem foi selecionado corretamente?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'inicia_apos_start',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Selecionar o programa desejado e orientar o cliente sobre o início correto do ciclo.',
        ),
        'inicia_apos_start': _pergunta(
          id: 'inicia_apos_start',
          titulo: 'Após pressionar iniciar, a lavadora responde ao comando?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'trava_tampa',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar painel, teclas, conexões e circuito de comando.',
        ),
        'trava_tampa': _pergunta(
          id: 'trava_tampa',
          titulo: 'A tampa fecha corretamente e seu sistema de segurança atua?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'recebe_agua_inicio',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Inspecionar alinhamento da tampa e sistema de segurança, conforme o projeto do modelo.',
          exigeTeste: true,
          alerta:
              'Não anule dispositivos de segurança para realizar testes.',
        ),
        'recebe_agua_inicio': _pergunta(
          id: 'recebe_agua_inicio',
          titulo: 'A lavadora inicia o abastecimento de água?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'atinge_nivel_inicio',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar abastecimento, válvula de entrada e controle de nível.',
        ),
        'atinge_nivel_inicio': _pergunta(
          id: 'atinge_nivel_inicio',
          titulo: 'A água atinge o nível selecionado?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar sequência do programa, acionamento do motor e circuito de comando.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar válvula, pressão de água, pressostato e mangueira de pressão.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 14. ABASTECE LENTAMENTE
  // ----------------------------------------------------------

  static FluxoDiagnostico abasteceLentamente() {
    return _fluxo(
      id: 'bwl11_abastece_lentamente',
      titulo: 'Lavadora abastece lentamente',
      primeiraPergunta: 'pressao_abastecimento',
      perguntas: {
        'pressao_abastecimento': _pergunta(
          id: 'pressao_abastecimento',
          titulo: 'A pressão de água disponível na torneira é adequada?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'mangueira_lenta',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Verificar a instalação hidráulica e a pressão disponível no ponto de abastecimento.',
        ),
        'mangueira_lenta': _pergunta(
          id: 'mangueira_lenta',
          titulo: 'A mangueira de entrada está livre, sem dobras ou obstruções?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'filtro_entrada',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Corrigir a instalação ou substituir a mangueira caso esteja danificada.',
        ),
        'filtro_entrada': _pergunta(
          id: 'filtro_entrada',
          titulo: 'O filtro de entrada de água está limpo?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'vazao_valvula',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Realizar a limpeza adequada do filtro e testar novamente o abastecimento.',
          alerta:
              'Fechar a torneira e desconectar a lavadora antes de remover a mangueira.',
        ),
        'vazao_valvula': _pergunta(
          id: 'vazao_valvula',
          titulo: 'A vazão de água na saída da válvula é suficiente?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'tempo_nivel',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar restrição na válvula, filtros e passagem hidráulica. Confirmar a falha antes de substituir.',
          exigeTeste: true,
          alerta:
              'Realizar a inspeção com o equipamento desenergizado e o abastecimento fechado.',
        ),
        'tempo_nivel': _pergunta(
          id: 'tempo_nivel',
          titulo: 'O controle de nível identifica corretamente a entrada de água?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Verificar pressão hidráulica real, especificação da válvula e condições de abastecimento.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar pressostato, mangueira de pressão e circuito de controle de nível.',
          exigeTeste: true,
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 15. NÃO CENTRIFUGA
  // ----------------------------------------------------------

  static FluxoDiagnostico naoCentrifuga() {
    return _fluxo(
      id: 'bwl11_nao_centrifuga',
      titulo: 'Lavadora não centrifuga',
      primeiraPergunta: 'drenagem_centrifuga',
      perguntas: {
        'drenagem_centrifuga': _pergunta(
          id: 'drenagem_centrifuga',
          titulo: 'A lavadora consegue retirar toda a água antes da centrifugação?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'carga_centrifuga',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar sistema de drenagem, bomba, mangueira de saída e controle de nível.',
        ),
        'carga_centrifuga': _pergunta(
          id: 'carga_centrifuga',
          titulo: 'As roupas estão distribuídas e dentro da capacidade recomendada?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'tampa_centrifuga',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Redistribuir as roupas e realizar novo teste com carga adequada.',
        ),
        'tampa_centrifuga': _pergunta(
          id: 'tampa_centrifuga',
          titulo: 'A tampa fecha corretamente e o sistema de segurança permite o ciclo?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'motor_centrifuga',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Inspecionar tampa, alinhamento e dispositivo de segurança conforme o modelo.',
          alerta:
              'Nunca desative ou faça pontes em dispositivos de segurança.',
        ),
        'motor_centrifuga': _pergunta(
          id: 'motor_centrifuga',
          titulo: 'O motor apresenta tentativa de funcionamento na centrifugação?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'transmissao_centrifuga',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar circuito de acionamento, conexões, motor e comando.',
          exigeTeste: true,
        ),
        'transmissao_centrifuga': _pergunta(
          id: 'transmissao_centrifuga',
          titulo: 'O conjunto mecânico transmite o movimento para a centrifugação?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar sequência do programa, controle e condições de operação.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Inspecionar mecanismo, transmissão, acoplamentos e componentes associados.',
          exigeTeste: true,
          alerta:
              'Desconecte a lavadora antes de inspecionar o conjunto mecânico.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 16. VAZAMENTO DE ÁGUA
  // ----------------------------------------------------------

  static FluxoDiagnostico vazamentoAgua() {
    return _fluxo(
      id: 'bwl11_vazamento',
      titulo: 'Lavadora apresenta vazamento de água',
      primeiraPergunta: 'vazamento_abastecimento',
      perguntas: {
        'vazamento_abastecimento': _pergunta(
          id: 'vazamento_abastecimento',
          titulo: 'O vazamento acontece durante o abastecimento?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'vazamento_entrada',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'vazamento_lavagem',
        ),
        'vazamento_entrada': _pergunta(
          id: 'vazamento_entrada',
          titulo: 'Há vazamento na torneira, mangueira ou conexão de entrada?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Inspecionar vedação, aperto, mangueira e conexões de entrada. Corrigir e testar.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar válvula, dispenser e mangueiras internas de abastecimento.',
        ),
        'vazamento_lavagem': _pergunta(
          id: 'vazamento_lavagem',
          titulo: 'O vazamento acontece durante a lavagem ou com o cesto cheio?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'vazamento_cuba',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'vazamento_drenagem',
        ),
        'vazamento_cuba': _pergunta(
          id: 'vazamento_cuba',
          titulo: 'Há sinais de vazamento na cuba, mangueiras internas ou conexões?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Localizar o ponto exato e avaliar vedação, mangueiras e componentes envolvidos.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar dispenser, transbordamento e controle de nível.',
          exigeTeste: true,
          alerta:
              'Desconecte a lavadora da tomada antes de acessar componentes internos.',
        ),
        'vazamento_drenagem': _pergunta(
          id: 'vazamento_drenagem',
          titulo: 'O vazamento ocorre durante a drenagem ou após o escoamento?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'mangueira_drenagem',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Registrar quando o vazamento ocorre e localizar sua origem antes de concluir o diagnóstico.',
        ),
        'mangueira_drenagem': _pergunta(
          id: 'mangueira_drenagem',
          titulo: 'A mangueira de saída e suas conexões estão íntegras?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar bomba de drenagem, vedação e conexões internas.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Corrigir a instalação ou substituir a mangueira danificada após confirmar a falha.',
          exigeTeste: true,
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 17. NÃO COMPLETA O CICLO
  // ----------------------------------------------------------

  static FluxoDiagnostico naoCompletaCiclo() {
    return _fluxo(
      id: 'bwl11_nao_completa_ciclo',
      titulo: 'Lavadora não completa o ciclo',
      primeiraPergunta: 'etapa_interrupcao',
      perguntas: {
        'etapa_interrupcao': _pergunta(
          id: 'etapa_interrupcao',
          titulo: 'É possível identificar em qual etapa o ciclo é interrompido?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'etapa_identificada',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Acompanhar um ciclo completo e registrar o momento exato da interrupção.',
        ),
        'etapa_identificada': _pergunta(
          id: 'etapa_identificada',
          titulo: 'A interrupção acontece durante o abastecimento?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar entrada de água, válvula, pressão e controle de nível.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'interrompe_lavagem',
        ),
        'interrompe_lavagem': _pergunta(
          id: 'interrompe_lavagem',
          titulo: 'A interrupção acontece durante a agitação ou lavagem?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar motor, capacitor, mecanismo, carga e circuito de comando.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'interrompe_drenagem',
        ),
        'interrompe_drenagem': _pergunta(
          id: 'interrompe_drenagem',
          titulo: 'A interrupção acontece durante a drenagem ou centrifugação?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar bomba, mangueira de saída, controle de nível e sistema de centrifugação.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'painel_interrupcao',
        ),
        'painel_interrupcao': _pergunta(
          id: 'painel_interrupcao',
          titulo: 'O painel permanece ligado quando o ciclo é interrompido?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Investigar comando, sensores, dispositivos de segurança e sequência do programa.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Investigar alimentação elétrica, conexões e circuito de comando.',
          exigeTeste: true,
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 18. OUTROS DEFEITOS
  // ----------------------------------------------------------

  static FluxoDiagnostico outrosDefeitos() {
    return _fluxo(
      id: 'bwl11_outros_defeitos',
      titulo: 'Investigação de outros defeitos',
      primeiraPergunta: 'defeito_reproduzido',
      perguntas: {
        'defeito_reproduzido': _pergunta(
          id: 'defeito_reproduzido',
          titulo: 'Foi possível reproduzir o defeito relatado pelo cliente?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'etapa_defeito',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Registrar detalhadamente a reclamação, as condições de uso e, se possível, foto ou vídeo do comportamento relatado.',
        ),
        'etapa_defeito': _pergunta(
          id: 'etapa_defeito',
          titulo: 'O defeito ocorre durante uma etapa específica do funcionamento?',
          idSim: 'sim',
          textoSim: 'Sim',
          proximaSim: 'sinalizacao_defeito',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Realizar inspeção geral do equipamento e registrar os testes executados.',
        ),
        'sinalizacao_defeito': _pergunta(
          id: 'sinalizacao_defeito',
          titulo: 'O painel apresenta alguma sinalização anormal durante o defeito?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Registrar o padrão dos LEDs ou código apresentado e consultar a documentação técnica do modelo.',
          idNao: 'nao',
          textoNao: 'Não',
          proximaNao: 'inspecao_visual',
        ),
        'inspecao_visual': _pergunta(
          id: 'inspecao_visual',
          titulo: 'Foi identificada alguma anormalidade visual ou mecânica?',
          idSim: 'sim',
          textoSim: 'Sim',
          orientacaoSim:
              'Registrar o componente e a evidência encontrada. Confirmar a causa com teste técnico.',
          idNao: 'nao',
          textoNao: 'Não',
          orientacaoNao:
              'Registrar os testes realizados e encaminhar para investigação técnica complementar.',
          exigeTeste: true,
          alerta:
              'Desconecte o equipamento antes de inspeções internas.',
        ),
      },
    );
  }

  // ----------------------------------------------------------
  // 19. CÓDIGO DE ERRO / SINALIZAÇÃO
  // ----------------------------------------------------------

  static FluxoDiagnostico codigoErro() {
    return FluxoDiagnostico(
      id: 'bwl11_codigo_erro',
      titulo: 'Identificação de código de erro',
      fabricante: 'Brastemp',
      familia: 'Máquina de lavar Top Load',
      modeloReferencia: 'Diagnóstico geral',
      perguntaInicialId: 'identificar_codigo',
      perguntas: {
        'identificar_codigo': PerguntaDiagnostico(
          id: 'identificar_codigo',
          titulo: 'Qual sinalização é apresentada no painel?',
          descricao:
              'Registre o código ou padrão de LEDs exatamente como aparece no equipamento.',
          opcoes: const [
            OpcaoResposta(
              id: 'erro_1',
              titulo: 'Erro 1',
              orientacao:
                  'Verificar a tensão nominal do equipamento e a tensão da rede elétrica, conforme a documentação técnica do modelo.',
              encerraDiagnostico: true,
            ),
            OpcaoResposta(
              id: 'erro_2',
              titulo: 'Erro 2',
              orientacao:
                  'Investigar abastecimento, pressão de água e tempo necessário para atingir o nível. Confirmar a interpretação na documentação do modelo.',
              encerraDiagnostico: true,
            ),
            OpcaoResposta(
              id: 'outro_codigo',
              titulo: 'Outro código ou padrão de LEDs',
              orientacao:
                  'Registrar foto ou vídeo do painel e consultar a tabela de códigos correspondente ao modelo exato.',
              encerraDiagnostico: true,
            ),
            OpcaoResposta(
              id: 'nao_identificado',
              titulo: 'Não foi possível identificar',
              orientacao:
                  'Registrar foto ou vídeo do painel para avaliação técnica posterior.',
              encerraDiagnostico: true,
            ),
          ],
        ),
      },
    );
  }

}
