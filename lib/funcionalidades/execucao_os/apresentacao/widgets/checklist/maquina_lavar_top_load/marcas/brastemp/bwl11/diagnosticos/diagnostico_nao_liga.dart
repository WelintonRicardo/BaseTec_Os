
import '../../../../modelos/fluxo_diagnostico.dart';
import '../../../../modelos/opcao_resposta.dart';
import '../../../../modelos/pergunta_diagnostico.dart';

class DiagnosticoNaoLigaBwl11 {
  static FluxoDiagnostico criar() {
    return FluxoDiagnostico(
      id: 'bwl11_nao_liga',
      titulo: 'Lavadora não liga / não parte',
      fabricante: 'Brastemp',
      familia: 'Máquina de lavar Top Load',
      modeloReferencia: 'BWL11AB / BWL11AR',
      perguntaInicialId: 'codigo_erro',
      perguntas: {
        // --------------------------------------------------
        // 1. IDENTIFICAÇÃO DE CÓDIGO DE ERRO
        // --------------------------------------------------

        'codigo_erro': PerguntaDiagnostico(
          id: 'codigo_erro',
          titulo:
              'A lavadora apresenta algum código de erro ou sinalização anormal no painel?',
          descricao:
              'Observe os LEDs e o comportamento do painel antes de iniciar os testes.',
          opcoes: const [
            OpcaoResposta(
              id: 'erro_1',
              titulo: 'Erro 1',
              orientacao:
                  'Verifique a tensão nominal do produto e a tensão da rede elétrica. Não prossiga antes de confirmar a alimentação correta.',
              encerraDiagnostico: true,
            ),
            OpcaoResposta(
              id: 'erro_2',
              titulo: 'Erro 2',
              orientacao:
                  'O manual relaciona esse erro à baixa pressão de água ou demora excessiva para atingir o nível. Verifique o abastecimento e a pressão de água. Avalie também se existe outro defeito além da sinalização.',
              encerraDiagnostico: true,
            ),
            OpcaoResposta(
              id: 'sem_codigo',
              titulo: 'Não apresenta código de erro',
              proximaPerguntaId: 'tomada_energia',
            ),
            OpcaoResposta(
              id: 'nao_identificado',
              titulo: 'Não consegui identificar a sinalização',
              orientacao:
                  'Registrar uma foto ou vídeo do painel e identificar o padrão dos LEDs antes de continuar o diagnóstico.',
              encerraDiagnostico: true,
            ),
          ],
        ),

        // --------------------------------------------------
        // 2. ALIMENTAÇÃO ELÉTRICA
        // --------------------------------------------------

        'tomada_energia': PerguntaDiagnostico(
          id: 'tomada_energia',
          titulo: 'A tomada apresenta alimentação elétrica?',
          descricao:
              'Verifique a alimentação utilizando instrumento adequado e observando a tensão nominal do equipamento.',
          exigeTesteTecnico: true,
          alertaSeguranca:
              'A medição da rede elétrica envolve risco de choque. Deve ser realizada somente por técnico qualificado, com instrumento adequado e procedimentos de segurança.',
          opcoes: const [
            OpcaoResposta(
              id: 'sim',
              titulo: 'Sim, a tomada apresenta energia',
              proximaPerguntaId: 'painel_funciona',
            ),
            OpcaoResposta(
              id: 'nao',
              titulo: 'Não apresenta energia',
              orientacao:
                  'A falha pode estar na alimentação elétrica externa. Verifique a tomada, disjuntor e circuito do imóvel antes de atribuir defeito à lavadora.',
              encerraDiagnostico: true,
            ),
          ],
        ),

        // --------------------------------------------------
        // 3. COMPORTAMENTO DO PAINEL
        // --------------------------------------------------

        'painel_funciona': PerguntaDiagnostico(
          id: 'painel_funciona',
          titulo: 'O painel apresenta algum sinal de funcionamento?',
          descricao:
              'Observe LEDs, indicadores e resposta aos comandos.',
          opcoes: const [
            OpcaoResposta(
              id: 'sim',
              titulo: 'Sim, o painel acende',
              proximaPerguntaId: 'tecla_liga',
            ),
            OpcaoResposta(
              id: 'nao',
              titulo: 'Não, o painel permanece apagado',
              proximaPerguntaId: 'plugue_cabo',
            ),
          ],
        ),

        // --------------------------------------------------
        // 4. CAMINHO: PAINEL ACENDE
        // --------------------------------------------------

        'tecla_liga': PerguntaDiagnostico(
          id: 'tecla_liga',
          titulo: 'A tecla Liga/Desliga responde ao acionamento?',
          descricao:
              'Verifique se o comando é reconhecido pelo painel.',
          opcoes: const [
            OpcaoResposta(
              id: 'sim',
              titulo: 'Sim, responde normalmente',
              proximaPerguntaId: 'tampa_fecha',
            ),
            OpcaoResposta(
              id: 'nao',
              titulo: 'Não responde',
              orientacao:
                  'Possível falha na tecla Liga/Desliga ou no circuito de comando. Inspecione o acionamento e realize os testes elétricos pertinentes.',
              encerraDiagnostico: true,
            ),
          ],
        ),

        'tampa_fecha': PerguntaDiagnostico(
          id: 'tampa_fecha',
          titulo: 'A tampa fecha corretamente?',
          descricao:
              'Verifique alinhamento, encaixe e acionamento do mecanismo da tampa.',
          opcoes: const [
            OpcaoResposta(
              id: 'sim',
              titulo: 'Sim, fecha corretamente',
              proximaPerguntaId: 'microswitch',
            ),
            OpcaoResposta(
              id: 'nao',
              titulo: 'Não, apresenta dificuldade ou não fecha',
              orientacao:
                  'Verifique o alinhamento da tampa e o mecanismo de acionamento do microswitch. O manual também relaciona haste do microswitch empenada a essa condição.',
              encerraDiagnostico: true,
            ),
          ],
        ),

        'microswitch': PerguntaDiagnostico(
          id: 'microswitch',
          titulo: 'O microswitch da tampa apresenta funcionamento correto?',
          descricao:
              'Inspecione o acionamento mecânico e teste a continuidade conforme o procedimento técnico do fabricante.',
          exigeTesteTecnico: true,
          alertaSeguranca:
              'Desconecte a lavadora da tomada antes de acessar componentes internos e realizar testes de continuidade.',
          opcoes: const [
            OpcaoResposta(
              id: 'sim',
              titulo: 'Sim, apresenta funcionamento correto',
              proximaPerguntaId: 'circuito_comando',
            ),
            OpcaoResposta(
              id: 'nao',
              titulo: 'Não apresenta funcionamento correto',
              orientacao:
                  'Possível defeito no microswitch ou na haste de acionamento. Inspecione o conjunto e substitua o componente somente após confirmar a falha.',
              encerraDiagnostico: true,
            ),
          ],
        ),

        'circuito_comando': PerguntaDiagnostico(
          id: 'circuito_comando',
          titulo:
              'As conexões e o circuito de comando apresentam alguma anormalidade?',
          descricao:
              'Inspecione conectores, chicote, sinais de oxidação, mau contato e componentes do comando.',
          exigeTesteTecnico: true,
          alertaSeguranca:
              'Realize inspeções internas com o equipamento desconectado. Testes energizados somente por profissional qualificado.',
          opcoes: const [
            OpcaoResposta(
              id: 'sim',
              titulo: 'Sim, encontrei anormalidade',
              orientacao:
                  'Registrar o ponto encontrado, identificar a conexão ou componente afetado e corrigir após confirmar a causa.',
              encerraDiagnostico: true,
            ),
            OpcaoResposta(
              id: 'nao',
              titulo: 'Não encontrei anormalidade',
              orientacao:
                  'A alimentação externa, painel, tecla, tampa e microswitch foram verificados sem falha aparente. Prosseguir com diagnóstico técnico do circuito de comando e da placa, conforme o procedimento de serviço.',
              encerraDiagnostico: true,
            ),
          ],
        ),

        // --------------------------------------------------
        // 5. CAMINHO: PAINEL NÃO ACENDE
        // --------------------------------------------------

        'plugue_cabo': PerguntaDiagnostico(
          id: 'plugue_cabo',
          titulo:
              'O plugue e o cabo de alimentação apresentam boas condições?',
          descricao:
              'Verifique encaixe, danos físicos, aquecimento, rompimento e sinais de mau contato.',
          exigeTesteTecnico: true,
          alertaSeguranca:
              'Desconecte o equipamento da tomada antes de inspecionar o cabo e o plugue.',
          opcoes: const [
            OpcaoResposta(
              id: 'sim',
              titulo: 'Sim, estão em boas condições',
              proximaPerguntaId: 'continuidade_alimentacao',
            ),
            OpcaoResposta(
              id: 'nao',
              titulo: 'Não, apresentam danos ou mau contato',
              orientacao:
                  'Possível falha no plugue ou cabo de alimentação. Confirmar a falha e realizar o reparo ou substituição adequada.',
              encerraDiagnostico: true,
            ),
          ],
        ),

        'continuidade_alimentacao': PerguntaDiagnostico(
          id: 'continuidade_alimentacao',
          titulo:
              'O circuito de alimentação apresenta continuidade até os pontos de entrada do comando?',
          descricao:
              'Verifique cabos, terminais, conectores e possíveis interrupções no circuito.',
          exigeTesteTecnico: true,
          alertaSeguranca:
              'O teste de continuidade deve ser realizado com o equipamento desconectado da rede elétrica.',
          opcoes: const [
            OpcaoResposta(
              id: 'sim',
              titulo: 'Sim, apresenta continuidade',
              proximaPerguntaId: 'inspecao_comando',
            ),
            OpcaoResposta(
              id: 'nao',
              titulo: 'Não apresenta continuidade',
              orientacao:
                  'Existe possível interrupção no chicote, terminal ou conexão de alimentação. Localize o ponto interrompido e corrija.',
              encerraDiagnostico: true,
            ),
          ],
        ),

        'inspecao_comando': PerguntaDiagnostico(
          id: 'inspecao_comando',
          titulo:
              'Foram encontrados sinais de falha no circuito de comando ou na placa?',
          descricao:
              'Inspecione visualmente conectores e componentes, procurando sinais de queimadura, oxidação ou danos.',
          exigeTesteTecnico: true,
          alertaSeguranca:
              'Não toque em componentes energizados. Inspeção interna e testes devem seguir os procedimentos de segurança.',
          opcoes: const [
            OpcaoResposta(
              id: 'sim',
              titulo: 'Sim, encontrei sinais de falha',
              orientacao:
                  'Registrar o componente ou conexão suspeita e confirmar a falha por meio dos testes técnicos apropriados.',
              encerraDiagnostico: true,
            ),
            OpcaoResposta(
              id: 'nao',
              titulo: 'Não encontrei sinais de falha',
              orientacao:
                  'O cabo, plugue e conexões verificadas não apresentaram falha aparente. Prosseguir com avaliação do circuito de alimentação e comando da placa.',
              encerraDiagnostico: true,
            ),
          ],
        ),
      },
    );
  }
}
