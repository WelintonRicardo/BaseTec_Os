import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../compartilhado/upgrade/upgrade_global.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import 'tela_resumo_contratacao.dart';
import '../../assinatura/controle/planos_controller.dart';
import '../../assinatura/dados/lancamento.dart';
import '../../assinatura/dados/plano_assinatura.dart';

/// ======================================================
/// PLANOS E ASSINATURA
/// Os planos vêm da tabela `planos_assinatura` do Supabase.
/// ======================================================

class TelaPlanosAssinatura extends StatelessWidget {
  /// Código do plano atual da empresa (ex.: 'essencial').
  /// Quando informado, o card correspondente aparece como "plano atual".
  final String? codigoPlanoAtual;

  const TelaPlanosAssinatura({super.key, this.codigoPlanoAtual});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => PlanosController()..carregar(),
      child: _CorpoPlanos(codigoPlanoAtual: codigoPlanoAtual),
    );
  }
}

class _CorpoPlanos extends StatelessWidget {
  final String? codigoPlanoAtual;

  const _CorpoPlanos({required this.codigoPlanoAtual});

  // ===================================================
  // AÇÕES
  // ===================================================

  void _contratar(
    BuildContext context,
    PlanosController controller,
    PlanoAssinatura plano,
  ) {
    if (!plano.comportaTecnicos(controller.tecnicos)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'O plano ${plano.nome} comporta no máximo '
              '${plano.tecnicosIncluidos} técnico(s). '
              'Ajuste o simulador ou escolha outro plano.',
            ),
            backgroundColor: AppCores.cardEscuro,
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TelaResumoContratacao(
          plano: plano,
          tecnicos: controller.tecnicos,
          lancamento: controller.lancamento,
          anual: controller.anual,
        ),
      ),
    );
  }

  String? _selo(
    PlanoAssinatura plano,
    PlanoAssinatura? ideal,
    PlanosController controller,
  ) {
    if (plano.codigo == codigoPlanoAtual) return 'SEU PLANO ATUAL';

    if (controller.simuladorAlterado &&
        ideal != null &&
        plano.codigo == ideal.codigo) {
      return 'IDEAL PARA SUA EQUIPE';
    }

    if (!controller.simuladorAlterado && plano.recomendado) {
      return 'MELHOR CUSTO-BENEFÍCIO';
    }

    return null;
  }

  // ===================================================
  // TELA
  // ===================================================

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PlanosController>();

    return OcultarUpgrade(
      child: Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppCores.textoPrincipal),
        title: const Text(
          'Planos e assinatura',
          style: TextStyle(
            color: AppCores.textoPrincipal,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ),
      body: SafeArea(child: _conteudo(context, controller)),
    ));
  }

  Widget _conteudo(BuildContext context, PlanosController controller) {
    if (controller.carregando) {
      return const Center(child: CircularProgressIndicator());
    }

    if (controller.erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                color: Colors.orange,
                size: 48,
              ),
              const SizedBox(height: 16),
              Text(
                controller.erro!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: controller.carregar,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final largura = constraints.maxWidth;

        final margem = largura < 600 ? 16.0 : 24.0;
        const espacamento = 16.0;

        final colunas = largura >= 1400
            ? 4
            : largura >= 850
                ? 2
                : 1;

        final larguraCard =
            (largura - (margem * 2) - (espacamento * (colunas - 1))) /
                colunas;

        final ideal = controller.planoIdeal;

        return SingleChildScrollView(
          padding: EdgeInsets.all(margem),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildApresentacao(),
              const SizedBox(height: 22),
              _buildBannerTeste(),
              if (controller.lancamento.emPromocao) ...[
                const SizedBox(height: 14),
                _BannerLancamento(lancamento: controller.lancamento),
              ],
              const SizedBox(height: 26),
              _CardSimulador(controller: controller, ideal: ideal),
              const SizedBox(height: 24),
              _SeletorPeriodo(
                anual: controller.anual,
                aoMudar: controller.definirAnual,
              ),
              const SizedBox(height: 24),
              _buildTituloSecao(
                'Escolha seu plano',
                'Planos desenvolvidos para acompanhar o crescimento '
                    'da sua assistência técnica.',
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: espacamento,
                runSpacing: espacamento,
                children: controller.planos.map((plano) {
                  final ehAtual = plano.codigo == codigoPlanoAtual;
                  final selo = _selo(plano, ideal, controller);

                  return SizedBox(
                    width: larguraCard,
                    child: _CardPlano(
                      plano: plano,
                      tecnicos: controller.tecnicos,
                      osPorCiclo: controller.osPorCiclo,
                      lancamento: controller.lancamento,
                      anual: controller.anual,
                      selo: selo,
                      textoBotao: ehAtual
                          ? 'Plano atual'
                          : codigoPlanoAtual != null
                              ? 'Mudar para ${plano.nome}'
                              : 'Contratar ${plano.nome}',
                      onSelecionar: ehAtual
                          ? null
                          : () => _contratar(context, controller, plano),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 32),
              _buildTituloSecao(
                'Dúvidas frequentes',
                'Entenda como funcionam os limites, as cortesias e a '
                    'renovação da sua assinatura.',
              ),
              const SizedBox(height: 14),
              _PerguntaFrequente(
                icone: Icons.groups_rounded,
                titulo: 'Como funcionam os técnicos adicionais?',
                conteudo: _textoTecnicos(controller),
              ),
              const SizedBox(height: 10),
              const _PerguntaFrequente(
                icone: Icons.analytics_outlined,
                titulo: 'Como funciona o limite de OS?',
                conteudo:
                    'Cada plano possui uma quantidade de ordens de serviço '
                    'disponível por ciclo de assinatura.\n\n'
                    'Uma OS passa a consumir o limite quando entra em '
                    'execução. Ao ser concluída, ela continua representando '
                    'apenas uma unidade consumida.\n\n'
                    'OS pendentes, em deslocamento ou canceladas não '
                    'consomem o limite.',
              ),
              const SizedBox(height: 10),
              const _PerguntaFrequente(
                icone: Icons.volunteer_activism_outlined,
                titulo: 'O que é a cortesia e o aviso de upgrade?',
                conteudo:
                    'Quando sua empresa atingir 80% do limite contratado, '
                    'o sistema apresentará um aviso recomendando a mudança '
                    'para um plano superior.\n\n'
                    'Caso ultrapasse o limite, o BaseTec poderá conceder '
                    'uma quantidade adicional de OS como cortesia, para '
                    'ajudar sua operação a continuar funcionando.\n\n'
                    'A cortesia não é automática nem representa um aumento '
                    'permanente do limite. A quantidade concedida será '
                    'informada e registrada para sua empresa.',
              ),
              const SizedBox(height: 10),
              const _PerguntaFrequente(
                icone: Icons.event_repeat_rounded,
                titulo: 'Como é a renovação por ciclo?',
                conteudo:
                    'O limite de OS é renovado na data de início de cada '
                    'novo ciclo da assinatura.\n\n'
                    'Por exemplo: se sua assinatura começa no dia 15, '
                    'o próximo ciclo começa no dia 15 do mês seguinte.\n\n'
                    'O histórico de utilização dos ciclos anteriores '
                    'será preservado.',
              ),
              const SizedBox(height: 24),
              _buildAvisoFinal(),
            ],
          ),
        );
      },
    );
  }

  String _textoTecnicos(PlanosController controller) {
    final preco = controller.precoTecnicoAdicionalUnico;

    final valor = preco != null
        ? 'Cada técnico adicional custa ${formatarMoeda(preco)} por mês.'
        : 'O valor do técnico adicional aparece em cada plano.';

    return 'Os planos que permitem técnicos adicionais deixam você '
        'contratar técnicos além da quantidade incluída no pacote.\n\n'
        '$valor\n\n'
        'Planos que não permitem técnicos adicionais têm a quantidade '
        'de técnicos fixa. Use o simulador acima para ver o valor total '
        'para a sua equipe.';
  }

  // ===================================================
  // BLOCOS
  // ===================================================

  Widget _buildApresentacao() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Cresça com o BaseTec OS',
          style: TextStyle(
            color: AppCores.textoPrincipal,
            fontSize: 26,
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 8),
        Text(
          'Escolha o plano que acompanha o tamanho da sua empresa. '
          'Tenha controle das ordens de serviço, dos técnicos e da '
          'operação em um só lugar.',
          style: TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 14,
            height: 1.6,
          ),
        ),
      ],
    );
  }

  Widget _buildBannerTeste() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppCores.primaria.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppCores.primaria.withValues(alpha: 0.35),
        ),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.card_giftcard_rounded,
            color: AppCores.primaria,
            size: 30,
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Experimente o Premium gratuitamente!',
                  style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 7),
                Text(
                  'Toda nova empresa recebe 30 dias de acesso ao '
                  'plano Premium para conhecer os recursos do BaseTec OS '
                  'antes de escolher uma assinatura.',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTituloSecao(String titulo, String descricao) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style: const TextStyle(
            color: AppCores.textoPrincipal,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          descricao,
          style: const TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 12,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildAvisoFinal() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: AppCores.primaria,
            size: 21,
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Os valores apresentados são mensais e cobrados por ciclo '
              'de assinatura.',
              style: TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================
// SIMULADOR DE EQUIPE
// =========================================================

class _CardSimulador extends StatelessWidget {
  final PlanosController controller;
  final PlanoAssinatura? ideal;

  const _CardSimulador({
    required this.controller,
    required this.ideal,
  });

  @override
  Widget build(BuildContext context) {
    final tecnicos = controller.tecnicos;
    final os = controller.osPorCiclo;

    final osTexto = os >= PlanosController.osMaximoSimulador
        ? '${PlanosController.osMaximoSimulador} ou mais'
        : '$os';

    final divisoes = (PlanosController.osMaximoSimulador -
            PlanosController.osMinimoSimulador) ~/
        PlanosController.osPasso;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.calculate_outlined, color: AppCores.primaria),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Qual plano é ideal para você?',
                  style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Informe o tamanho da sua operação e veja o valor de cada '
            'plano para a sua equipe.',
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),

          // Técnicos
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Técnicos na equipe',
                  style: TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Diminuir',
                onPressed: tecnicos > PlanosController.tecnicosMinimo
                    ? () => controller.definirTecnicos(tecnicos - 1)
                    : null,
                icon: const Icon(Icons.remove_circle_outline),
                color: AppCores.primaria,
              ),
              SizedBox(
                width: 36,
                child: Text(
                  '$tecnicos',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Aumentar',
                onPressed: tecnicos < PlanosController.tecnicosMaximo
                    ? () => controller.definirTecnicos(tecnicos + 1)
                    : null,
                icon: const Icon(Icons.add_circle_outline),
                color: AppCores.primaria,
              ),
            ],
          ),
          const SizedBox(height: 8),

          // OS por ciclo
          Text(
            'OS por ciclo (estimativa): $osTexto',
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppCores.primaria,
              inactiveTrackColor: AppCores.bordaEscura,
              thumbColor: AppCores.primaria,
              overlayColor: AppCores.primaria.withValues(alpha: 0.15),
              valueIndicatorColor: AppCores.primaria,
            ),
            child: Slider(
              value: os.toDouble(),
              min: PlanosController.osMinimoSimulador.toDouble(),
              max: PlanosController.osMaximoSimulador.toDouble(),
              divisions: divisoes,
              label: osTexto,
              onChanged: (valor) {
                controller.definirOsPorCiclo(valor.round());
              },
            ),
          ),

          if (ideal != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppCores.primaria.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppCores.primaria.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.thumb_up_alt_outlined,
                    color: AppCores.primaria,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Plano ideal: ${ideal!.nome} por '
                      '${formatarMoeda(ideal!.totalMensal(tecnicos))}/mês',
                      style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// =========================================================
// CARD DO PLANO
// =========================================================

class _CardPlano extends StatelessWidget {
  final PlanoAssinatura plano;
  final int tecnicos;
  final int osPorCiclo;
  final Lancamento lancamento;
  final bool anual;
  final String? selo;
  final String textoBotao;
  final VoidCallback? onSelecionar;

  const _CardPlano({
    required this.plano,
    required this.tecnicos,
    required this.osPorCiclo,
    required this.lancamento,
    required this.anual,
    required this.selo,
    required this.textoBotao,
    required this.onSelecionar,
  });

  @override
  Widget build(BuildContext context) {
    final destacado = selo != null;

    final excedeTecnicos = !plano.comportaTecnicos(tecnicos);
    final excedeOs = !plano.comportaOs(osPorCiclo);
    final adicionais = plano.tecnicosAdicionais(tecnicos);

    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: destacado ? AppCores.primaria : AppCores.bordaEscura,
          width: destacado ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (selo != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppCores.primaria.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                selo!,
                style: const TextStyle(
                  color: AppCores.primaria,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              Icon(
                plano.iconeData,
                color: destacado
                    ? AppCores.primaria
                    : AppCores.textoSecundario,
                size: 25,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  plano.nome,
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            plano.descricao,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
          if (anual) ...[
            Row(
              children: [
                Text(
                  formatarMoeda(plano.precoMensal * 12),
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 15,
                    decoration: TextDecoration.lineThrough,
                    decorationThickness: 2,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  '12 meses pagando mês a mês',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
          ] else if (lancamento.emPromocao &&
              lancamento.precoDepois(plano.codigo) != null) ...[
            Row(
              children: [
                Text(
                  formatarMoeda(lancamento.precoDepois(plano.codigo)!),
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 15,
                    decoration: TextDecoration.lineThrough,
                    decorationThickness: 2,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  '/mês depois das vagas',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatarMoeda(
                  anual
                      ? plano.precoMensal * PlanoAssinatura.mesesCobradosNoAnual
                      : plano.precoMensal,
                ),
                style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 5, left: 4),
                child: Text(
                  anual ? '/ano' : '/mês',
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          if (anual) ...[
            const SizedBox(height: 6),
            Text(
              'equivale a ${formatarMoeda(plano.precoMensal * 10 / 12)}/mês • '
              '2 meses grátis',
              style: const TextStyle(
                color: AppCores.lucro,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
          if (lancamento.emPromocao) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Preço de lançamento • ${lancamento.textoVagas}',
                style: const TextStyle(
                  color: Colors.orange,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
          const SizedBox(height: 17),
          _ResumoPlano(
            icone: Icons.assignment_outlined,
            texto: '${plano.limiteOsTexto} por ciclo',
          ),
          const SizedBox(height: 10),
          _ResumoPlano(
            icone: Icons.person_outline_rounded,
            texto: plano.tecnicosIncluidosTexto,
          ),

          // Valor para a equipe do simulador
          if (adicionais > 0 && !excedeTecnicos) ...[
            const SizedBox(height: 14),
            Text(
              'Para $tecnicos técnicos: '
              '${anual ? '${formatarMoeda(plano.totalAnual(tecnicos))}/ano' : '${formatarMoeda(plano.totalMensal(tecnicos))}/mês'} '
              '($adicionais adicional(is) de '
              '${formatarMoeda(plano.precoTecnicoAdicional)})',
              style: const TextStyle(
                color: AppCores.primaria,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ],

          // Avisos de incompatibilidade com o simulador
          if (excedeTecnicos) ...[
            const SizedBox(height: 14),
            Text(
              'Comporta no máximo ${plano.tecnicosIncluidos} '
              'técnico(s), sem adicionais.',
              style: const TextStyle(
                color: Colors.orange,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (excedeOs) ...[
            const SizedBox(height: 14),
            Text(
              'O limite de ${plano.limiteOsTexto} por ciclo é menor que '
              'a sua estimativa.',
              style: const TextStyle(
                color: Colors.orange,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],

          const SizedBox(height: 18),
          const Divider(color: AppCores.bordaEscura),
          const SizedBox(height: 10),
          ...plano.beneficios.map(
            (beneficio) => Padding(
              padding: const EdgeInsets.only(bottom: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    color: AppCores.lucro,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      beneficio,
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onSelecionar,
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    destacado ? AppCores.primaria : AppCores.superficie,
                foregroundColor: AppCores.textoBranco,
                disabledBackgroundColor: AppCores.superficie,
                disabledForegroundColor: AppCores.textoSecundario,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color:
                        destacado ? AppCores.primaria : AppCores.bordaEscura,
                  ),
                ),
              ),
              child: Text(
                textoBotao,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SeletorPeriodo extends StatelessWidget {
  final bool anual;
  final ValueChanged<bool> aoMudar;

  const _SeletorPeriodo({required this.anual, required this.aoMudar});

  Widget _opcao(String texto, String? selo, bool valor) {
    final sel = anual == valor;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => aoMudar(valor),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: sel
                ? AppCores.primaria.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: sel ? AppCores.primaria : AppCores.bordaEscura,
              width: sel ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Text(
                texto,
                style: TextStyle(
                  color: sel
                      ? AppCores.textoPrincipal
                      : AppCores.textoSecundario,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              if (selo != null) ...[
                const SizedBox(height: 4),
                Text(
                  selo,
                  style: const TextStyle(
                    color: AppCores.lucro,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _opcao('Mensal', null, false),
        const SizedBox(width: 10),
        _opcao('Anual', 'Pague 10, use 12 meses', true),
      ],
    );
  }
}

class _BannerLancamento extends StatelessWidget {
  final Lancamento lancamento;

  const _BannerLancamento({required this.lancamento});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.local_fire_department_rounded,
              color: Colors.orange, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Preço de lançamento: ${lancamento.textoVagas}!',
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Os ${lancamento.limite} primeiros assinantes pagam menos. '
                  'Quando as vagas acabarem, os planos passam a custar 25% '
                  'a mais para novos assinantes. Quem assinar agora não '
                  'sofre esse reajuste na sua assinatura.',
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ResumoPlano extends StatelessWidget {
  final IconData icone;
  final String texto;

  const _ResumoPlano({
    required this.icone,
    required this.texto,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icone, color: AppCores.primaria, size: 18),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            texto,
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

// =========================================================
// PERGUNTAS FREQUENTES
// =========================================================

class _PerguntaFrequente extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final String conteudo;

  const _PerguntaFrequente({
    required this.icone,
    required this.titulo,
    required this.conteudo,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          leading: Icon(icone, color: AppCores.primaria, size: 22),
          iconColor: AppCores.primaria,
          collapsedIconColor: AppCores.textoSecundario,
          title: Text(
            titulo,
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          children: [
            Text(
              conteudo,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12,
                height: 1.7,
              ),
            ),
          ],
        ),
      ),
    );
  }
}