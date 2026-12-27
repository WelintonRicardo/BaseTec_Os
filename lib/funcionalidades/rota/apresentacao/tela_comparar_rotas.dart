import 'package:basetec_os/compartilhado/tema_cores.dart';
import 'package:basetec_os/funcionalidades/rota/planejamento/planejador_rota_service.dart';
import 'package:basetec_os/funcionalidades/rota/servicos/rota_sombra_servico.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Compara o plano de rota ATUAL do app com o do motor novo (modo sombra).
/// Só para o gestor. Não altera nenhuma OS: apenas mostra os dois lado a lado.
class TelaCompararRotas extends StatefulWidget {
  const TelaCompararRotas({super.key});

  @override
  State<TelaCompararRotas> createState() => _TelaCompararRotasState();
}

class _TelaCompararRotasState extends State<TelaCompararRotas> {
  final _db = Supabase.instance.client;

  List<Map<String, dynamic>> _tecnicos = [];
  String? _tecnicoId;
  DateTime _data = DateTime.now();
  String _modo = 'empresa';
  bool _incluirConcluidas = false;

  bool _carregandoTecnicos = true;
  bool _calculando = false;
  String? _erro;

  Map<String, dynamic>? _res;
  List<Map<String, dynamic>> _planoAtual = [];
  String? _semPlanoAtual;
  final Map<String, Map<String, dynamic>> _osPorId = {};

  static const _modos = <String, String>{
    'empresa': 'Padrão da empresa',
    'equilibrio': 'Equilíbrio inteligente',
    'pontualidade': 'Pontualidade',
    'produtividade': 'Produtividade',
    'economia': 'Economia',
  };

  @override
  void initState() {
    super.initState();
    _carregarTecnicos();
  }

  // ===================================================
  // DADOS
  // ===================================================

  Future<void> _carregarTecnicos() async {
    try {
      final linhas = await _db.from('tecnicos').select().order('nome');

      final lista = <Map<String, dynamic>>[
        for (final l in (linhas as List)) Map<String, dynamic>.from(l as Map),
      ];

      if (!mounted) return;

      setState(() {
        _tecnicos = lista;
        _tecnicoId = lista.isNotEmpty ? lista.first['id'].toString() : null;
        _carregandoTecnicos = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _carregandoTecnicos = false;
        _erro = 'Não foi possível carregar os técnicos.';
      });
    }
  }

  static String _normalizar(dynamic v) {
    var s = (v ?? '').toString().trim().toUpperCase();

    const de = 'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ';
    const para = 'AAAAAEEEEIIIIOOOOOUUUUC';

    for (var i = 0; i < de.length; i++) {
      s = s.replaceAll(de[i], para[i]);
    }

    return s.replaceAll('_', ' ').replaceAll('-', ' ');
  }

  // Mesma regra do app para OS que não entram na rota.
  static bool _foraDaRota(
    Map<String, dynamic> os, {
    bool incluirConcluidas = false,
  }) {
    if (os['deletado'] == true) return true;

    final status = _normalizar(os['status']);

    if (incluirConcluidas &&
        const {
          'CONCLUIDA',
          'CONCLUIDO',
          'FINALIZADA',
          'FINALIZADO',
        }.contains(status)) {
      return false;
    }

    const finais = {
      'CANCELADA',
      'CANCELADO',
      'CONCLUIDA',
      'CONCLUIDO',
      'FINALIZADA',
      'FINALIZADO',
      'AGUARDANDO PECA',
      'CLIENTE AUSENTE',
      'EXCLUIDA',
      'EXCLUIDO',
      'DELETADA',
      'DELETADO',
    };

    return finais.contains(status) || status.contains('IMPROCEDENTE');
  }

  Future<void> _calcular() async {
    final id = _tecnicoId;

    if (id == null || _calculando) return;

    setState(() {
      _calculando = true;
      _erro = null;
      _res = null;
      _planoAtual = [];
      _semPlanoAtual = null;
      _osPorId.clear();
    });

    try {
      final tecnico = _tecnicos.firstWhere((t) => t['id'].toString() == id);

      final inicio = DateTime(_data.year, _data.month, _data.day);
      final fim = DateTime(_data.year, _data.month, _data.day + 1);

      final linhas = await _db
          .from('ordens_servico')
          .select()
          .eq('tecnico_id', id)
          .eq('deletado', false)
          .gte('janela_inicio_agendada', inicio.toUtc().toIso8601String())
          .lt('janela_inicio_agendada', fim.toUtc().toIso8601String());

      final ordens = <Map<String, dynamic>>[
        for (final l in (linhas as List)) Map<String, dynamic>.from(l as Map),
      ];

      final naRota = ordens
          .where((o) => !_foraDaRota(o, incluirConcluidas: _incluirConcluidas))
          .toList();

      for (final o in naRota) {
        _osPorId[o['id'].toString()] = o;
      }

      if (naRota.isEmpty) {
        throw ErroRotaSombra(
          _incluirConcluidas
              ? 'Não há OS deste técnico neste dia.'
              : 'Não há OS ativas deste técnico neste dia. Se todas já foram '
                    'concluídas, ligue "Incluir OS já concluídas".',
        );
      }

      // Plano ATUAL: o mesmo cálculo que o app já usa hoje.
      List<Map<String, dynamic>>? planoParaEnviar;

      final emAndamento = naRota.any((o) {
        final s = _normalizar(o['status']);
        return s == 'EM EXECUCAO' || s == 'EM DESLOCAMENTO';
      });

      if (emAndamento) {
        _semPlanoAtual =
            'Há atendimento em andamento neste dia. O app recalcula a partir '
            'da posição do técnico, então o plano atual não é comparado aqui.';
      } else {
        try {
          final r = await PlanejadorRotaService().organizar(
            tecnico: Map<String, dynamic>.from(tecnico),
            ordens: naRota.map((o) => Map<String, dynamic>.from(o)).toList(),
          );

          final comOrdem = r.ordens.where((o) => o['ordem_rota'] != null).toList()
            ..sort(
              (a, b) =>
                  (a['ordem_rota'] as num).compareTo(b['ordem_rota'] as num),
            );

          if (comOrdem.isEmpty) {
            _semPlanoAtual =
                'O plano atual não pôde ser calculado (falta o ponto de '
                'partida do técnico ou a localização das OS).';
          } else {
            _planoAtual = comOrdem;

            planoParaEnviar = [
              for (final o in comOrdem)
                {
                  'os_id': o['id'],
                  'ordem_rota': o['ordem_rota'],
                  'km_trecho': o['km_trecho'],
                  'minutos_trecho': o['minutos_trecho'],
                  'conflito_janela': o['conflito_janela'] == true,
                },
            ];
          }
        } catch (_) {
          _semPlanoAtual = 'O plano atual não pôde ser calculado agora.';
        }
      }

      final res = await RotaSombraServico.comparar(
        tecnicoId: id,
        data: _data,
        modo: _modo == 'empresa' ? null : _modo,
        planoAtual: planoParaEnviar,
        incluirConcluidas: _incluirConcluidas,
      );

      if (!mounted) return;

      setState(() => _res = res);
    } on ErroRotaSombra catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } catch (_) {
      if (mounted) {
        setState(
          () => _erro = 'Não foi possível comparar agora. Tente novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _calculando = false);
    }
  }

  // ===================================================
  // FORMATAÇÃO
  // ===================================================

  static double _n(dynamic v) =>
      v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  static String _dois(int v) => v.toString().padLeft(2, '0');

  static String _hm(dynamic minutosDesde1970) {
    if (minutosDesde1970 is! num) return '--:--';

    final d = DateTime.fromMillisecondsSinceEpoch(
      (minutosDesde1970 * 60000).round(),
    ).toLocal();

    return '${_dois(d.hour)}:${_dois(d.minute)}';
  }

  static String _hmIso(dynamic iso) {
    final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();

    if (d == null) return '--:--';

    return '${_dois(d.hour)}:${_dois(d.minute)}';
  }

  static String _dataBr(DateTime d) =>
      '${_dois(d.day)}/${_dois(d.month)}/${d.year}';

  static String _km(num v) => '${v.toStringAsFixed(1).replaceAll('.', ',')} km';

  static String _min(num v) {
    final m = v.round();

    if (m < 60) return '$m min';

    return '${m ~/ 60}h${_dois(m % 60)}';
  }

  String _rotuloOs(dynamic id) {
    final os = _osPorId[id.toString()];

    if (os == null) return 'OS $id';

    final numero = (os['numero_os'] ?? os['numero_assistencia'] ?? id)
        .toString();
    final cliente = (os['nome_segurado'] ?? os['cliente'] ?? '')
        .toString()
        .trim();

    return cliente.isEmpty ? 'OS $numero' : 'OS $numero · $cliente';
  }

  // ===================================================
  // TELA
  // ===================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        foregroundColor: AppCores.textoBranco,
        title: const Text('Comparar rotas'),
      ),
      body: SafeArea(
        child: _carregandoTecnicos
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _aviso(),
                        const SizedBox(height: 14),
                        _controles(),
                        const SizedBox(height: 16),
                        if (_calculando)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 40),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        if (_erro != null) _caixaErro(_erro!),
                        if (_res != null) ..._resultado(),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _aviso() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.primaria.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.primaria.withValues(alpha: 0.35)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.science_outlined, color: AppCores.primaria, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Modo de teste. Mostra o plano que o app usa hoje ao lado do '
              'plano do motor novo. Nenhuma OS é alterada.',
              style: TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _caixaErro(String texto) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.despesa.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.despesa.withValues(alpha: 0.4)),
      ),
      child: Text(
        texto,
        style: const TextStyle(color: AppCores.textoBranco, fontSize: 13.5),
      ),
    );
  }

  Widget _controles() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final largo = c.maxWidth >= 760;
          final campo = largo ? (c.maxWidth - 36) / 4 : c.maxWidth;

          return Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              SizedBox(
                width: campo,
                child: _rotulo(
                  'Técnico',
                  DropdownButtonFormField<String>(
                    initialValue: _tecnicoId,
                    isExpanded: true,
                    dropdownColor: AppCores.cardEscuro,
                    decoration: _decoracaoCampo(),
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontSize: 14,
                    ),
                    items: [
                      for (final t in _tecnicos)
                        DropdownMenuItem(
                          value: t['id'].toString(),
                          child: Text(
                            (t['nome'] ?? 'Sem nome').toString(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _calculando
                        ? null
                        : (v) => setState(() => _tecnicoId = v),
                  ),
                ),
              ),
              SizedBox(
                width: campo,
                child: _rotulo(
                  'Dia',
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Dia anterior',
                        onPressed: _calculando
                            ? null
                            : () => setState(
                                () => _data = _data.subtract(
                                  const Duration(days: 1),
                                ),
                              ),
                        icon: const Icon(
                          Icons.chevron_left_rounded,
                          color: AppCores.textoBranco,
                        ),
                      ),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _calculando ? null : _escolherData,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppCores.textoBranco,
                            side: const BorderSide(color: AppCores.bordaEscura),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: Text(_dataBr(_data)),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Próximo dia',
                        onPressed: _calculando
                            ? null
                            : () => setState(
                                () => _data = _data.add(
                                  const Duration(days: 1),
                                ),
                              ),
                        icon: const Icon(
                          Icons.chevron_right_rounded,
                          color: AppCores.textoBranco,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: campo,
                child: _rotulo(
                  'Modo da rota',
                  DropdownButtonFormField<String>(
                    initialValue: _modo,
                    isExpanded: true,
                    dropdownColor: AppCores.cardEscuro,
                    decoration: _decoracaoCampo(),
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontSize: 14,
                    ),
                    items: [
                      for (final e in _modos.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: _calculando
                        ? null
                        : (v) => setState(() => _modo = v ?? 'empresa'),
                  ),
                ),
              ),
              SizedBox(
                width: campo,
                height: 48,
                child: FilledButton.icon(
                  onPressed: (_calculando || _tecnicoId == null)
                      ? null
                      : _calcular,
                  icon: const Icon(Icons.compare_arrows_rounded),
                  label: const Text('Comparar'),
                ),
              ),
              SizedBox(
                width: c.maxWidth,
                child: Row(
                  children: [
                    Switch(
                      value: _incluirConcluidas,
                      onChanged: _calculando
                          ? null
                          : (v) => setState(() => _incluirConcluidas = v),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Incluir OS já concluídas (simular o dia como se '
                        'ainda estivessem por fazer)',
                        style: TextStyle(
                          color: AppCores.textoSecundario,
                          fontSize: 12.5,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _rotulo(String texto, Widget filho) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            texto,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        filho,
      ],
    );
  }

  InputDecoration _decoracaoCampo() {
    return InputDecoration(
      isDense: true,
      filled: true,
      fillColor: AppCores.fundoEscuro,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppCores.bordaEscura),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppCores.bordaEscura),
      ),
    );
  }

  Future<void> _escolherData() async {
    final nova = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (nova != null && mounted) setState(() => _data = nova);
  }

  // ===================================================
  // RESULTADO
  // ===================================================

  List<Widget> _resultado() {
    final res = _res!;
    final r = (res['resultado'] as Map?) ?? const {};
    final totais = (r['totais'] as Map?) ?? const {};
    final dif = res['diferenca'] is Map
        ? Map<String, dynamic>.from(res['diferenca'] as Map)
        : null;
    final paradas = (r['paradas'] as List?) ?? const [];
    final viavel = r['viavel'] == true;

    final kmNovo = _n(totais['kmIda']);
    final minNovo = _n(totais['minIda']);

    final listaConflitos = (r['conflitos'] as List?) ?? const [];

    // OS sem localização salva: o deslocamento até elas não foi contado,
    // então distância, tempo e fim do dia NÃO são confiáveis.
    final semLocalizacao = listaConflitos
        .where((x) => x is Map && x['tipo'] == 'sem_coordenada')
        .length;
    final incompleta = semLocalizacao > 0;
    final conflitosNovo = dif != null
        ? '${dif['conflitos_janela_novo']}'
        : '${listaConflitos.where((x) => x is Map && x['tipo'] == 'janela_perdida').length}';
    final conflitosAtual = dif == null ? null : '${dif['conflitos_janela_atual']}';

    return [
      if (incompleta) ...[
        _caixaInfo(
          'Comparação incompleta: $semLocalizacao '
          '${semLocalizacao == 1 ? 'OS está' : 'OS estão'} sem localização '
          'salva. O deslocamento até '
          '${semLocalizacao == 1 ? 'ela' : 'elas'} não foi contado, então '
          'distância, tempo e fim do dia ficam de fora. Os horários e as '
          'janelas abaixo também não são confiáveis.',
          cor: AppCores.despesa,
        ),
        const SizedBox(height: 12),
      ],
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _chip(
            viavel ? 'Cabe nas janelas' : 'Há OS que não cabem',
            viavel ? AppCores.concluido : AppCores.despesa,
            viavel ? Icons.check_circle_outline : Icons.warning_amber_rounded,
          ),
          _chip(
            'Modo: ${_modos[r['modo']] ?? r['modo']}',
            AppCores.graficoAzul,
            Icons.tune_rounded,
          ),
          _chip(
            'Distâncias: ${res['fonte'] ?? '-'}',
            AppCores.textoSecundario,
            Icons.route_rounded,
          ),
        ],
      ),
      const SizedBox(height: 14),
      LayoutBuilder(
        builder: (context, c) {
          final colunas = c.maxWidth >= 760 ? 4 : 2;
          final largura = (c.maxWidth - (colunas - 1) * 10) / colunas;

          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _cartaoResumo(
                largura,
                'Distância até a última OS',
                dif == null
                    ? null
                    : (incompleta ? '—' : _km(_n(dif['km_atual']))),
                incompleta ? '—' : _km(kmNovo),
                dica: incompleta ? 'Faltam localizações de OS.' : null,
              ),
              _cartaoResumo(
                largura,
                'Tempo de deslocamento',
                dif == null
                    ? null
                    : (incompleta
                          ? '—'
                          : _min(_n(dif['min_deslocamento_atual']))),
                incompleta ? '—' : _min(minNovo),
                dica: incompleta ? 'Faltam localizações de OS.' : null,
              ),
              _cartaoResumo(
                largura,
                'OS fora da janela',
                conflitosAtual,
                conflitosNovo,
              ),
              _cartaoResumo(
                largura,
                'Fim previsto do dia',
                null,
                incompleta ? '—' : _hm(totais['fimDia']),
                dica: incompleta
                    ? 'Faltam localizações de OS.'
                    : 'Inclui o retorno, se a empresa considera.',
              ),
            ],
          );
        },
      ),
      const SizedBox(height: 10),
      if (dif != null)
        _chip(
          dif['mesma_ordem'] == true
              ? 'A ordem das OS é a mesma do plano atual'
              : 'A ordem das OS é diferente do plano atual',
          dif['mesma_ordem'] == true
              ? AppCores.concluido
              : AppCores.alerta,
          dif['mesma_ordem'] == true
              ? Icons.drag_handle_rounded
              : Icons.swap_vert_rounded,
        ),
      if (_semPlanoAtual != null) ...[
        const SizedBox(height: 10),
        _caixaInfo(_semPlanoAtual!),
      ],
      ..._avisos(r),
      const SizedBox(height: 18),
      _titulo('Plano do motor novo'),
      const SizedBox(height: 8),
      for (final p in paradas)
        if (p is Map) _linhaParada(Map<String, dynamic>.from(p)),
      if (_planoAtual.isNotEmpty) ...[
        const SizedBox(height: 18),
        _titulo('Plano atual do app'),
        const SizedBox(height: 8),
        for (final o in _planoAtual) _linhaAtual(o),
      ],
      const SizedBox(height: 30),
    ];
  }

  List<Widget> _avisos(Map r) {
    final itens = <Widget>[];

    final conflitos = (r['conflitos'] as List?) ?? const [];

    for (final c in conflitos) {
      if (c is! Map) continue;

      final tipo = c['tipo'];
      var texto = '${c['mensagem'] ?? ''}';

      if (tipo == 'janela_perdida') {
        texto =
            '${_rotuloOs(c['osId'])}: $texto '
            'Sugestão: avaliar outro período com o cliente ou outro técnico.';
      } else {
        texto = '${_rotuloOs(c['osId'])}: $texto';
      }

      itens.add(
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _caixaInfo(
            texto,
            cor: tipo == 'janela_perdida' ? AppCores.despesa : AppCores.alerta,
          ),
        ),
      );
    }

    return itens;
  }

  Widget _caixaInfo(String texto, {Color cor = AppCores.alerta}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppCores.textoBranco,
          fontSize: 12.5,
          height: 1.35,
        ),
      ),
    );
  }

  Widget _titulo(String texto) {
    return Text(
      texto,
      style: const TextStyle(
        color: AppCores.textoBranco,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _chip(String texto, Color cor, IconData icone) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 15, color: cor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              texto,
              style: TextStyle(
                color: cor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cartaoResumo(
    double largura,
    String titulo,
    String? atual,
    String novo, {
    String? dica,
  }) {
    return Container(
      width: largura,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (atual != null) ...[
                Expanded(child: _valor('Atual', atual, AppCores.textoSecundario)),
                const SizedBox(width: 6),
              ],
              Expanded(child: _valor('Novo', novo, AppCores.graficoAzul)),
            ],
          ),
          if (dica != null) ...[
            const SizedBox(height: 6),
            Text(
              dica,
              style: const TextStyle(
                color: AppCores.textoCinza,
                fontSize: 10.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _valor(String rotulo, String valor, Color cor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          rotulo,
          style: const TextStyle(color: AppCores.textoCinza, fontSize: 10.5),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            valor,
            style: TextStyle(
              color: cor,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  Widget _linhaParada(Map<String, dynamic> p) {
    final atraso = _n(p['atrasoJanelaMin']);
    final espera = _n(p['esperaMin']);
    final folga = p['folgaJanelaMin'];
    final problema = atraso > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: problema
              ? AppCores.despesa.withValues(alpha: 0.5)
              : AppCores.bordaEscura,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _bolinha('${p['ordem']}', problema ? AppCores.despesa : AppCores.primaria),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _rotuloOs(p['osId']),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Chega ${_hm(p['chegada'])} · começa ${_hm(p['inicio'])} · '
                  'termina ${_hm(p['fim'])}',
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _mini(
                      '${_km(_n(p['kmTrecho']))} · ${_min(_n(p['minTrecho']))}',
                      AppCores.graficoAzul,
                    ),
                    if (espera >= 1)
                      _mini('Espera ${_min(espera)}', AppCores.alerta),
                    if (folga is num && atraso == 0)
                      _mini('Folga ${_min(folga)}', AppCores.concluido),
                    if (atraso > 0)
                      _mini('Passa ${_min(atraso)} da janela', AppCores.despesa),
                    if (p['aposExpediente'] == true)
                      _mini('Após o expediente', AppCores.alerta),
                    if (p['deslocamentoDesconhecido'] == true)
                      _mini('Sem localização', AppCores.despesa),
                    if (p['situacao'] == 'em_execucao')
                      _mini('Em atendimento', AppCores.emAndamento),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _linhaAtual(Map<String, dynamic> o) {
    final conflito = o['conflito_janela'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: conflito
              ? AppCores.despesa.withValues(alpha: 0.5)
              : AppCores.bordaEscura,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _bolinha('${o['ordem_rota']}', AppCores.textoCinza),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _rotuloOs(o['id']),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Chega ${_hmIso(o['previsao_chegada'])} · '
                  'termina ${_hmIso(o['previsao_fim_atendimento'])}',
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _mini(
                      '${_km(_n(o['km_trecho']))} · ${_min(_n(o['minutos_trecho']))}',
                      AppCores.graficoAzul,
                    ),
                    if (conflito) _mini('Fora da janela', AppCores.despesa),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bolinha(String texto, Color cor) {
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.18),
        shape: BoxShape.circle,
      ),
      child: Text(
        texto,
        style: TextStyle(color: cor, fontWeight: FontWeight.w800, fontSize: 13),
      ),
    );
  }

  Widget _mini(String texto, Color cor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        texto,
        style: TextStyle(color: cor, fontSize: 11.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}
