import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';

class TelaHorarioFuncionamento extends StatefulWidget {
  const TelaHorarioFuncionamento({super.key});

  @override
  State<TelaHorarioFuncionamento> createState() =>
      _TelaHorarioFuncionamentoState();
}

class _Dia {
  bool aberto;
  String abre;
  String fecha;
  String? almocoInicio;
  String? almocoFim;
  _Dia({
    this.aberto = true,
    this.abre = '08:00',
    this.fecha = '18:00',
    this.almocoInicio,
    this.almocoFim,
  });
}

class _TelaHorarioFuncionamentoState extends State<TelaHorarioFuncionamento> {
  static const _nomes = [
    'Domingo', 'Segunda-feira', 'Terça-feira', 'Quarta-feira',
    'Quinta-feira', 'Sexta-feira', 'Sábado',
  ];

  bool _carregando = true;
  bool _salvando = false;
  bool _alterado = false;
  String? _erro;
  String? _empresaId;

  // Empresa sem horário salvo: mostra o horário padrão, gravado só no Salvar.
  bool _usandoPadrao = false;

  // Durações de almoço acima de 60 min que o técnico pode usar.
  bool _liberar90 = false;
  bool _liberar120 = false;

  // índice = dia_semana (0 = domingo)
  final List<_Dia> _dias = List.generate(
    7,
    (i) => _Dia(
      aberto: i >= 1 && i <= 5,
      fecha: i == 6 ? '12:00' : '18:00',
    ),
  );

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final id = await OperacaoBase.empresaId();
      final rows = await OperacaoBase.client
          .from('empresa_horarios')
          .select()
          .eq('empresa_id', id);
      for (final r in rows as List) {
        final i = (r['dia_semana'] as num).toInt();
        if (i < 0 || i > 6) continue;
        _dias[i] = _Dia(
          aberto: r['aberto'] == true,
          abre: (r['abre'] ?? '08:00').toString(),
          fecha: (r['fecha'] ?? '18:00').toString(),
          almocoInicio: r['almoco_inicio']?.toString(),
          almocoFim: r['almoco_fim']?.toString(),
        );
      }
      final padrao = (rows as List).isEmpty;

      // Almoço do técnico (tabela criada pelo SQL 51; se faltar, fica tudo bloqueado).
      try {
        final cfg = await OperacaoBase.client
            .from('empresa_config_almoco')
            .select('liberar_90, liberar_120')
            .eq('empresa_id', id)
            .maybeSingle();
        _liberar90 = cfg?['liberar_90'] == true;
        _liberar120 = cfg?['liberar_120'] == true;
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _carregando = false;
        _usandoPadrao = padrao;
        _alterado = padrao;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = OperacaoBase.mensagemErro(e);
        _carregando = false;
      });
    }
  }

  int _min(String h) {
    final p = h.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  String? _validar() {
    for (var i = 0; i < 7; i++) {
      final d = _dias[i];
      if (!d.aberto) continue;
      if (_min(d.fecha) <= _min(d.abre)) {
        return '${_nomes[i]}: o fechamento deve ser depois da abertura.';
      }
      if (d.almocoInicio != null && d.almocoFim != null) {
        final a = _min(d.almocoInicio!), b = _min(d.almocoFim!);
        if (b <= a || a < _min(d.abre) || b > _min(d.fecha)) {
          return '${_nomes[i]}: confira o intervalo de almoço.';
        }
      }
    }
    return null;
  }

  Future<void> _salvar() async {
    final erro = _validar();
    if (erro != null) {
      OperacaoBase.aviso(context, erro);
      return;
    }
    setState(() => _salvando = true);
    try {
      await OperacaoBase.client.from('empresa_horarios').upsert([
        for (var i = 0; i < 7; i++)
          {
            'empresa_id': _empresaId,
            'dia_semana': i,
            'aberto': _dias[i].aberto,
            'abre': _dias[i].abre,
            'fecha': _dias[i].fecha,
            'almoco_inicio': _dias[i].almocoInicio,
            'almoco_fim': _dias[i].almocoFim,
          }
      ], onConflict: 'empresa_id,dia_semana');

      await OperacaoBase.client.from('empresa_config_almoco').upsert({
        'empresa_id': _empresaId,
        'liberar_90': _liberar90,
        'liberar_120': _liberar120,
        'atualizado_em': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'empresa_id');
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
        _usandoPadrao = false;
      });
      OperacaoBase.salvoEVolta(context, 'Horário de funcionamento salvo.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${OperacaoBase.mensagemErro(e)}');
    }
  }

  Future<String?> _escolherHora(String atual) async {
    final p = atual.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: w!,
      ),
    );
    if (t == null) return null;
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  void _copiarSegunda() {
    final s = _dias[1];
    setState(() {
      for (var i = 2; i <= 5; i++) {
        _dias[i] = _Dia(
          aberto: s.aberto,
          abre: s.abre,
          fecha: s.fecha,
          almocoInicio: s.almocoInicio,
          almocoFim: s.almocoFim,
        );
      }
      _alterado = true;
    });
  }

  int get _abertos => _dias.where((d) => d.aberto).length;

  double get _horasSemana {
    var total = 0;
    for (final d in _dias) {
      if (!d.aberto) continue;
      var m = _min(d.fecha) - _min(d.abre);
      if (d.almocoInicio != null && d.almocoFim != null) {
        m -= _min(d.almocoFim!) - _min(d.almocoInicio!);
      }
      if (m > 0) total += m;
    }
    return total / 60;
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Horário de funcionamento',
      carregando: _carregando,
      erro: _erro,
      alterado: _alterado,
      salvando: _salvando,
      onSalvar: _salvar,
      larguraMaxima: 1180,
      corpo: _carregando || _erro != null ? const SizedBox() : _corpo(),
    );
  }

  Widget _corpo() {
    return LayoutConfig(
      hero: const HeroConfig(
        icone: Icons.schedule_rounded,
        titulo: 'Horário de funcionamento',
        descricao:
            'Defina os dias e horários em que sua empresa atende. O sistema '
            'usa isso para identificar OS fora do expediente.',
      ),
      principal: _principal(),
      lateral: const PainelLateralConfig(
        comoFunciona:
            'Aqui você informa quando sua empresa atende. Dias marcados como '
            'fechados não recebem atendimento, e OS marcadas fora do '
            'horário são identificadas como fora do expediente.',
        dicas: [
          'Marque como fechados os dias em que sua empresa não atende.',
          'Use "Copiar seg. → sex." para preencher a semana de uma vez.',
          'Adicione o intervalo de almoço nos dias em que há pausa.',
          'Feriados são tratados no calendário, não nesta tela.',
        ],
      ),
    );
  }

  Widget _principal() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_usandoPadrao) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppCores.alerta.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppCores.alerta.withValues(alpha: 0.35),
              ),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.lightbulb_outline_rounded,
                  size: 18,
                  color: AppCores.alerta,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Este é o horário padrão (segunda a sexta, 8h às 18h, e '
                    'sábado até 12h). Ajuste o que precisar e toque em Salvar.',
                    style: TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        Row(
          children: [
            _resumo(Icons.event_available_rounded, '$_abertos dias',
                'abertos por semana'),
            const SizedBox(width: 12),
            _resumo(
              Icons.schedule_rounded,
              '${_horasSemana.toStringAsFixed(_horasSemana % 1 == 0 ? 0 : 1)} h',
              'de atendimento',
            ),
          ],
        ),
        const SizedBox(height: 14),
        SecaoOperacao(
          titulo: 'Dias e horários',
          icone: Icons.calendar_view_week_rounded,
          descricao: 'Ligue os dias em que a empresa atende e ajuste os horários.',
          acao: TextButton.icon(
            onPressed: _copiarSegunda,
            icon: const Icon(Icons.copy_all_rounded, size: 16),
            label: const Text('Copiar seg. → sex.'),
          ),
          filhos: [
            for (var i = 1; i <= 7; i++) _linhaDia(i % 7),
          ],
        ),
        SecaoOperacao(
          titulo: 'Almoço do técnico',
          icone: Icons.restaurant_rounded,
          descricao:
              'Até 60 minutos o técnico já pode usar. Libere abaixo os tempos maiores.',
          filhos: [
            _chaveAlmoco(
              '90 minutos',
              'Técnico pode almoçar por até 1h30.',
              _liberar90,
              (v) => setState(() {
                _liberar90 = v;
                if (!v) _liberar120 = false;
                _alterado = true;
              }),
            ),
            _chaveAlmoco(
              '2 horas',
              'Técnico pode almoçar por até 2 horas (exige liberar 90 minutos).',
              _liberar120,
              _liberar90
                  ? (v) => setState(() {
                        _liberar120 = v;
                        _alterado = true;
                      })
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _chaveAlmoco(
    String titulo,
    String detalhe,
    bool valor,
    ValueChanged<bool>? aoMudar,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo,
                  style: const TextStyle(
                      color: AppCores.textoPrincipal,
                      fontWeight: FontWeight.w700)),
              Text(detalhe,
                  style: const TextStyle(
                      color: AppCores.textoCinza, fontSize: 12)),
            ],
          ),
        ),
        Switch(value: valor, onChanged: aoMudar),
      ]),
    );
  }

  Widget _resumo(IconData ic, String valor, String rotulo) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppCores.primaria.withValues(alpha: 0.18),
              AppCores.cardEscuro,
            ],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppCores.primaria.withValues(alpha: 0.30),
          ),
        ),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppCores.primaria.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(ic, color: AppCores.primaria, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(valor,
                    style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 19,
                        fontWeight: FontWeight.w800)),
                Text(rotulo,
                    style: const TextStyle(
                        color: AppCores.textoSecundario, fontSize: 12)),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _linhaDia(int i) {
    final d = _dias[i];

    final cabecalho = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Switch(
          value: d.aberto,
          onChanged: (v) => setState(() {
            d.aberto = v;
            _alterado = true;
          }),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: (d.aberto ? AppCores.concluido : AppCores.textoCinza)
                .withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            d.aberto ? 'Aberto' : 'Fechado',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: d.aberto ? AppCores.concluido : AppCores.textoCinza,
            ),
          ),
        ),
      ],
    );

    final nome = Text(
      _nomes[i],
      style: TextStyle(
        color: d.aberto ? AppCores.textoPrincipal : AppCores.textoCinza,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );

    final horarios = d.aberto
        ? Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _hora('Abre', d.abre, () async {
                final h = await _escolherHora(d.abre);
                if (h != null) setState(() { d.abre = h; _alterado = true; });
              }),
              _hora('Fecha', d.fecha, () async {
                final h = await _escolherHora(d.fecha);
                if (h != null) setState(() { d.fecha = h; _alterado = true; });
              }),
              if (d.almocoInicio == null)
                ActionChip(
                  avatar: const Icon(Icons.restaurant_rounded, size: 16),
                  label: const Text('Adicionar almoço'),
                  onPressed: () => setState(() {
                    d.almocoInicio = '12:00';
                    d.almocoFim = '13:00';
                    _alterado = true;
                  }),
                )
              else ...[
                _hora('Almoço de', d.almocoInicio!, () async {
                  final h = await _escolherHora(d.almocoInicio!);
                  if (h != null) setState(() { d.almocoInicio = h; _alterado = true; });
                }),
                _hora('até', d.almocoFim!, () async {
                  final h = await _escolherHora(d.almocoFim!);
                  if (h != null) setState(() { d.almocoFim = h; _alterado = true; });
                }),
                IconButton(
                  tooltip: 'Remover almoço',
                  onPressed: () => setState(() {
                    d.almocoInicio = null;
                    d.almocoFim = null;
                    _alterado = true;
                  }),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  color: AppCores.textoCinza,
                ),
              ],
            ],
          )
        : const Text(
            'Sem atendimento neste dia.',
            style: TextStyle(color: AppCores.textoCinza, fontSize: 12.5),
          );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: d.aberto
              ? AppCores.primaria.withValues(alpha: 0.28)
              : AppCores.bordaEscura,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          // Largo: nome + chave à esquerda e horários ao lado.
          // Celular: tudo empilhado, sem cortar nada.
          if (c.maxWidth >= 640) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(width: 130, child: nome),
                SizedBox(width: 160, child: cabecalho),
                Expanded(child: horarios),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: nome),
                  cabecalho,
                ],
              ),
              const SizedBox(height: 8),
              horarios,
            ],
          );
        },
      ),
    );
  }

  Widget _hora(String rotulo, String valor, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('$rotulo ',
              style: const TextStyle(
                  color: AppCores.textoSecundario, fontSize: 12.5)),
          Text(valor,
              style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}
