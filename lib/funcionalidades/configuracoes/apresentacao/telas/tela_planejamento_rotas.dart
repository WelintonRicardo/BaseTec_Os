import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';
import '../widgets/rotas_base.dart';

class TelaPlanejamentoRotas extends StatefulWidget {
  const TelaPlanejamentoRotas({super.key});

  @override
  State<TelaPlanejamentoRotas> createState() => _TelaPlanejamentoRotasState();
}

class _TelaPlanejamentoRotasState extends State<TelaPlanejamentoRotas> {
  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;

  String _modo = 'equilibrio';
  String _recalculo = 'sugerir';
  String _pedagio = 'permitir';
  String _terra = 'penalizar';
  String _criterio = 'menor_distancia';
  String _partida = 'residencia_tecnico';
  String _retornoPonto = 'mesmo_da_partida';
  bool _retorno = true;
  double _velocidade = 40;
  double _margem = 10;
  double _tempoServico = 60;
  double _intervalo = 10;
  bool _aprender = true;

  // Calibração com os deslocamentos reais.
  bool _calibrando = false;
  String? _calErro;
  Map<String, dynamic>? _cal;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final (id, r) = await ConfigRotas.carregar();
      if (r != null) {
        _modo = _valido(r['modo_rota'], const [
          'equilibrio',
          'pontualidade',
          'produtividade',
          'economia',
        ], 'equilibrio');
        _recalculo = _valido(r['politica_recalculo'],
            const ['sugerir', 'aprovacao', 'automatico_flexiveis'], 'sugerir');
        _pedagio = _valido(
            r['politica_pedagio'], const ['permitir', 'penalizar', 'evitar'], 'permitir');
        _terra = _valido(
            r['politica_terra'], const ['permitir', 'penalizar'], 'penalizar');
        _criterio = (r['criterio_ordenacao'] ?? _criterio).toString();
        _partida = (r['ponto_partida'] ?? _partida).toString();
        _retornoPonto = (r['ponto_retorno'] ?? _retornoPonto).toString();
        _retorno = r['considerar_retorno'] != false;
        _velocidade = ((r['velocidade_media_kmh'] as num?) ?? 40).toDouble();
        _margem =
            ((r['margem_transito_pct'] as num?) ?? 10).toDouble().clamp(0, 300);
        _tempoServico =
            ((r['tempo_servico_padrao_min'] as num?) ?? 60).toDouble();
        _intervalo = ((r['intervalo_entre_os_min'] as num?) ?? 10).toDouble();
        _aprender = r['aprender_tempo_servico'] != false;
      }
      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = ConfigRotas.erro(e);
        _carregando = false;
      });
    }
  }

  // Garante que um valor antigo ou inesperado do banco não quebre a tela.
  String _valido(dynamic v, List<String> aceitos, String padrao) {
    final t = (v ?? '').toString();
    return aceitos.contains(t) ? t : padrao;
  }

  void _m(VoidCallback f) => setState(() {
        f();
        _alterado = true;
      });

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      await ConfigRotas.salvar(_empresaId!, {
        'modo_rota': _modo,
        'politica_recalculo': _recalculo,
        'politica_pedagio': _pedagio,
        'politica_terra': _terra,
        'criterio_ordenacao': _criterio,
        'ponto_partida': _partida,
        'ponto_retorno': _retornoPonto,
        'considerar_retorno': _retorno,
        'velocidade_media_kmh': _velocidade.round(),
        'margem_transito_pct': _margem.round(),
        'tempo_servico_padrao_min': _tempoServico.round(),
        'intervalo_entre_os_min': _intervalo.round(),
        'aprender_tempo_servico': _aprender,
      });
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.salvoEVolta(context, 'Planejamento de rotas salvo.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${ConfigRotas.erro(e)}');
    }
  }

  Future<void> _calibrar({required bool aplicar}) async {
    if (_calibrando) return;

    setState(() {
      _calibrando = true;
      _calErro = null;
    });

    try {
      final r = await Supabase.instance.client.functions
          .invoke('calibrar-tempo-rota', body: {'aplicar': aplicar})
          .timeout(const Duration(seconds: 60));

      final d = r.data;
      if (d is! Map) throw 'Resposta inesperada do servidor.';
      if (!mounted) return;

      final mapa = Map<String, dynamic>.from(d);

      setState(() {
        _cal = mapa;
        if (aplicar && mapa['aplicada'] == true) {
          _margem = ((mapa['margem_transito_sugerida_pct'] as num?) ?? _margem)
              .toDouble()
              .clamp(0, 300);
        }
      });

      if (aplicar && mapa['aplicada'] == true && mounted) {
        OperacaoBase.aviso(
          context,
          'Margem de ${_margem.round()}% aplicada ao planejamento de rotas.',
          ok: true,
        );
      }
    } on FunctionException catch (e) {
      final d = e.details;
      if (!mounted) return;
      setState(() => _calErro = d is Map && d['erro'] != null
          ? d['erro'].toString()
          : 'O servidor não respondeu (código ${e.status}).');
    } catch (e) {
      if (!mounted) return;
      setState(() => _calErro = 'Não foi possível calibrar agora. Tente de novo.');
    } finally {
      if (mounted) setState(() => _calibrando = false);
    }
  }

  Widget _blocoCalibracao() {
    final c = _cal;
    final ok = c != null && c['ok'] == true;
    final razao = ok ? Map<String, dynamic>.from(c['razao_tempo'] as Map) : null;
    final sugerida = ok ? (c['margem_transito_sugerida_pct'] as num).round() : 0;
    final kmApp = ok ? (c['km_app_sobre_km_estrada_mediana'] as num).toDouble() : 1.0;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text(
        'Compara o tempo que o planejador previa com o tempo que seus técnicos '
        'realmente levaram nos últimos deslocamentos (saída até a chegada) e '
        'sugere a margem certa. "Medir" não altera nada.',
        style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
          onPressed: _calibrando ? null : () => _calibrar(aplicar: false),
          icon: _calibrando
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.analytics_outlined, size: 18),
          label: const Text('Medir com meus deslocamentos'),
        ),
        if (ok)
          OutlinedButton.icon(
            onPressed: _calibrando ? null : () => _calibrar(aplicar: true),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text('Aplicar margem de $sugerida%'),
          ),
      ]),
      if (_calErro != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(_calErro!, style: const TextStyle(color: Colors.redAccent)),
        ),
      if (c != null && !ok)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text((c['mensagem'] ?? 'Dados insuficientes.').toString(),
              style: const TextStyle(color: Colors.orangeAccent)),
        ),
      if (ok && razao != null)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppCores.primaria.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            'Trechos analisados: ${c['amostras']}\n'
            'Tempo real ÷ previsto: típico ${razao['mediana']}x '
            '(faixa comum ${razao['p25']}x a ${razao['p75']}x)\n'
            'Margem sugerida: $sugerida%\n'
            'Km medido pelo app ÷ km por estrada: ${kmApp.toStringAsFixed(2)}'
            '${kmApp < 0.9 ? ' (o app está contando MENOS km do que a estrada)' : ''}',
            style: const TextStyle(fontSize: 13, height: 1.5),
          ),
        ),
    ]);
  }

  // Exemplo: 20 km de trajeto com a velocidade e a margem configuradas.
  String get _exemplo {
    final min = (20 / _velocidade * 60 * (1 + _margem / 100)).round();
    return 'Um trajeto de 20 km seria estimado em $min min.';
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Planejamento de rotas',
      carregando: _carregando,
      erro: _erro,
      alterado: _alterado,
      salvando: _salvando,
      onSalvar: _salvar,
      larguraMaxima: 1180,
      corpo: _carregando || _erro != null ? const SizedBox() : _corpo(),
    );
  }

  Widget _moldura(Widget principal) {
    return LayoutConfig(
      hero: const HeroConfig(
        icone: Icons.alt_route_rounded,
        titulo: 'Planejamento de rotas',
        descricao:
            'Configure como o sistema organiza as visitas do dia e estima o tempo de cada trajeto.',
      ),
      principal: principal,
      lateral: const PainelLateralConfig(
        comoFunciona:
            'Com essas regras o sistema monta a rota do dia de cada técnico: ordem das visitas, ponto de partida e retorno, e quanto tempo reservar entre elas.',
        dicas: [
          'Expediente e almoço do planejamento vêm dos horários já cadastrados na empresa.',
          'Menor distância costuma economizar mais combustível e tempo.',
          'Use a velocidade média real da sua região, não a do mapa.',
          'Ligue "Aprender o tempo de cada serviço" para a rota ficar mais precisa com o uso.',
          'Lembre de tocar em Salvar ao terminar.',
        ],
      ),
    );
  }

  Widget _corpo() => _moldura(_principal());

  Widget _principal() {
    return Column(children: [
      SecaoOperacao(
        titulo: 'Modo de roteirização',
        icone: Icons.auto_awesome_rounded,
        descricao:
            'Define o que o sistema busca ao montar o dia. Os horários combinados '
            'com o cliente são sempre respeitados, em qualquer modo.',
        filhos: [
          OpcoesConfig<String>(
            titulo: 'Como montar a rota',
            valor: _modo,
            opcoes: const [
              ('equilibrio', 'Equilíbrio inteligente (recomendado)',
                  'Equilibra horários, atrasos, produtividade, km e custo para o melhor resultado do dia.'),
              ('pontualidade', 'Priorizar pontualidade',
                  'Foca em cumprir os horários, com mais margem de segurança. Aceita rodar um pouco mais.'),
              ('produtividade', 'Priorizar produtividade',
                  'Foca em atender o maior número de OS na jornada, agrupando por região.'),
              ('economia', 'Priorizar economia',
                  'Foca em gastar menos: menos km, menos retorno e menos deslocamento à toa.'),
            ],
            onChanged: (v) => _m(() => _modo = v),
          ),
          const SizedBox(height: 8),
          OpcoesConfig<String>(
            titulo: 'Quando a rota precisar mudar',
            valor: _recalculo,
            opcoes: const [
              ('sugerir', 'Só sugerir ao gestor',
                  'O sistema avisa e mostra a mudança; quem decide é você.'),
              ('aprovacao', 'Pedir aprovação',
                  'Qualquer alteração só vale depois que você aprovar.'),
              ('automatico_flexiveis', 'Reorganizar sozinho as OS flexíveis',
                  'Só mexe nas OS sem horário rígido. Compromissos com o cliente nunca mudam sozinhos.'),
            ],
            onChanged: (v) => _m(() => _recalculo = v),
          ),
        ],
      ),
      SecaoOperacao(
        titulo: 'Pedágios e estradas de terra',
        icone: Icons.add_road_rounded,
        descricao:
            'Sua preferência já fica salva por empresa. O cálculo da rota ainda '
            'não aplica essas duas regras: elas passam a valer na próxima etapa.',
        filhos: [
          OpcoesConfig<String>(
            titulo: 'Pedágios',
            valor: _pedagio,
            opcoes: const [
              ('permitir', 'Permitir normalmente', 'Usa pedágio sem restrição.'),
              ('penalizar', 'Só quando compensar',
                  'Usa quando economiza tempo ou km o bastante para valer o pedágio.'),
              ('evitar', 'Evitar sempre que possível',
                  'Procura rota sem pedágio, mesmo que seja um pouco mais longa.'),
            ],
            onChanged: (v) => _m(() => _pedagio = v),
          ),
          const SizedBox(height: 8),
          OpcoesConfig<String>(
            titulo: 'Estradas de terra',
            valor: _terra,
            opcoes: const [
              ('permitir', 'Permitir normalmente', 'Não faz distinção de piso.'),
              ('penalizar', 'Evitar sempre que possível',
                  'Prefere vias asfaltadas; usa terra só se for preciso chegar ao cliente.'),
            ],
            onChanged: (v) => _m(() => _terra = v),
          ),
        ],
      ),
      SecaoOperacao(
        titulo: 'Organização das visitas',
        icone: Icons.alt_route_rounded,
        filhos: [
          OpcoesConfig<String>(
            titulo: 'Ordenar visitas por',
            valor: _criterio,
            opcoes: const [
              ('menor_distancia', 'Menor distância',
                  'Monta o trajeto mais curto entre as OS do dia.'),
              ('horario', 'Horário marcado',
                  'Respeita a janela de horário combinada com o cliente.'),
              ('prioridade', 'Prioridade',
                  'Atende primeiro as OS mais urgentes.'),
            ],
            onChanged: (v) => _m(() => _criterio = v),
          ),
          const SizedBox(height: 8),
          OpcoesConfig<String>(
            titulo: 'Ponto de partida',
            valor: _partida,
            opcoes: const [
              ('residencia_tecnico', 'Casa do técnico',
                  'O dia começa no endereço cadastrado do técnico.'),
              ('base_empresa', 'Base da empresa',
                  'O dia começa no endereço da empresa.'),
            ],
            onChanged: (v) => _m(() => _partida = v),
          ),
          const SizedBox(height: 4),
          ChaveConfig(
            titulo: 'Considerar o retorno',
            sub: 'Inclui a volta no km e no tempo total do dia.',
            valor: _retorno,
            onChanged: (v) => _m(() => _retorno = v),
          ),
          if (_retorno)
            OpcoesConfig<String>(
              titulo: 'Ponto de retorno',
              valor: _retornoPonto,
              opcoes: const [
                ('mesmo_da_partida', 'Igual à partida',
                    'O técnico volta para onde começou o dia.'),
                ('residencia_tecnico', 'Casa do técnico',
                    'O dia termina no endereço cadastrado do técnico.'),
                ('base_empresa', 'Base da empresa',
                    'O dia termina no endereço da empresa.'),
              ],
              onChanged: (v) => _m(() => _retornoPonto = v),
            ),
        ],
      ),
      SecaoOperacao(
        titulo: 'Estimativa de tempo',
        icone: Icons.speed_rounded,
        descricao: 'Usada quando o mapa não informa o tempo real do trajeto.',
        filhos: [
          DeslizanteConfig(
            titulo: 'Velocidade média',
            sub: 'Considere o trânsito típico da sua região.',
            valor: _velocidade,
            min: 10,
            max: 100,
            divisoes: 18,
            unidade: 'km/h',
            onChanged: (v) => _m(() => _velocidade = v),
          ),
          DeslizanteConfig(
            titulo: 'Margem para imprevistos',
            sub: 'Acréscimo sobre o tempo de deslocamento.',
            valor: _margem,
            min: 0,
            max: 300,
            divisoes: 30,
            unidade: '%',
            onChanged: (v) => _m(() => _margem = v),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppCores.primaria.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(children: [
              const Icon(Icons.info_outline_rounded,
                  size: 18, color: AppCores.primaria),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_exemplo,
                    style: const TextStyle(
                        color: AppCores.textoSecundario, fontSize: 13)),
              ),
            ]),
          ),
        ],
      ),
      SecaoOperacao(
        titulo: 'Calibrar com deslocamentos reais',
        icone: Icons.tune_rounded,
        filhos: [_blocoCalibracao()],
      ),
      SecaoOperacao(
        titulo: 'Atendimento',
        icone: Icons.handyman_outlined,
        filhos: [
          ChaveConfig(
            titulo: 'Aprender o tempo de cada serviço',
            sub: 'Usa o tempo real dos seus atendimentos concluídos (últimos 120 dias, '
                'mínimo de 3 por tipo) para montar as rotas. Sem histórico, vale o tempo padrão.',
            valor: _aprender,
            onChanged: (v) => _m(() => _aprender = v),
          ),
          DeslizanteConfig(
            titulo: 'Tempo padrão por visita',
            sub: 'Usado quando a OS não tem tempo estimado (veja Prazos e serviços).',
            valor: _tempoServico,
            min: 10,
            max: 240,
            divisoes: 23,
            unidade: 'min',
            onChanged: (v) => _m(() => _tempoServico = v),
          ),
          DeslizanteConfig(
            titulo: 'Intervalo entre visitas',
            sub: 'Pausa reservada para estacionar, anotar e se preparar.',
            valor: _intervalo,
            min: 0,
            max: 60,
            divisoes: 12,
            unidade: 'min',
            onChanged: (v) => _m(() => _intervalo = v),
          ),
        ],
      ),
    ]);
  }
}
