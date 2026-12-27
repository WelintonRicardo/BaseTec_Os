import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/alerta/aviso_config.dart';
import '../../../../compartilhado/alerta/aviso_sonoro.dart';
import '../../../../compartilhado/alerta/push_notificacoes.dart';
import '../../../../compartilhado/tema_cores.dart';

/// Painel de avisos sonoros. Serve para a base (Configurações) e para o
/// técnico (menu lateral). Os ajustes e o histórico ficam neste aparelho e
/// valem só para o login de quem está usando: cada técnico e cada base vê
/// apenas os seus avisos.
class TelaAvisosSonoros extends StatefulWidget {
  const TelaAvisosSonoros({super.key, this.tecnico = false});

  final bool tecnico;

  @override
  State<TelaAvisosSonoros> createState() => _TelaAvisosSonorosState();
}

class _LinhaEvento {
  const _LinhaEvento(this.id, this.titulo, this.icone, this.cor);

  final String id;
  final String titulo;
  final IconData icone;
  final Color cor;
}

class _TelaAvisosSonorosState extends State<TelaAvisosSonoros> {
  final AvisoConfig _cfg = AvisoConfig.instancia;

  static const List<_LinhaEvento> _linhas = [
    _LinhaEvento('nova', 'Nova OS', Icons.add_task_rounded, AppCores.primaria),
    _LinhaEvento(
      'status',
      'Mudança de status',
      Icons.sync_alt_rounded,
      AppCores.alerta,
    ),
    _LinhaEvento(
      'reagendada',
      'OS reagendada',
      Icons.event_repeat_rounded,
      AppCores.graficoAzul,
    ),
    _LinhaEvento(
      'concluida',
      'OS concluída',
      Icons.check_circle_outline_rounded,
      AppCores.concluido,
    ),
    _LinhaEvento(
      'cancelada',
      'OS cancelada',
      Icons.cancel_outlined,
      AppCores.despesa,
    ),
    _LinhaEvento(
      'excluida',
      'OS excluída',
      Icons.delete_forever_outlined,
      AppCores.despesa,
    ),
  ];

  @override
  void initState() {
    super.initState();

    // Garante que os ajustes carregados são os de quem está logado.
    AvisoSonoro.definirUsuario(Supabase.instance.client.auth.currentUser?.id);

    _cfg.addListener(_atualizar);
  }

  @override
  void dispose() {
    _cfg.removeListener(_atualizar);
    super.dispose();
  }

  void _atualizar() {
    if (mounted) setState(() {});
  }

  String _descricao(String id) {
    final t = widget.tecnico;

    return switch (id) {
      'nova' => t
          ? 'A base mandou uma OS nova para você.'
          : 'Uma OS nova entrou na sua empresa.',
      'status' => t
          ? 'A base mudou o andamento de uma OS sua.'
          : 'O técnico mudou o andamento de uma OS.',
      'reagendada' => 'O dia ou o horário da OS mudou.',
      'concluida' => 'A OS foi marcada como concluída.',
      'cancelada' => 'A OS foi cancelada. Som de sirene, mais alto.',
      _ => 'A OS foi excluída. Som grave e áspero, mais alto.',
    };
  }

  Color _corTipo(String tipo) {
    for (final l in _linhas) {
      if (l.id == AvisoConfig.categoria(tipo)) return l.cor;
    }
    return AppCores.alerta;
  }

  IconData _iconeTipo(String tipo) {
    for (final l in _linhas) {
      if (l.id == AvisoConfig.categoria(tipo)) return l.icone;
    }
    return Icons.notifications_active_rounded;
  }

  String _dataHora(DateTime d) {
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(d.day)}/${dois(d.month)} ${dois(d.hour)}:${dois(d.minute)}';
  }

  String _rotuloTom() {
    if (_cfg.tom < 0.9) return 'Grave';
    if (_cfg.tom > 1.12) return 'Agudo';
    return 'Normal';
  }

  Future<void> _ativar() async {
    AvisoSonoro.ativar();

    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) setState(() {});
  }

  // ---------------------------------------------------------------------
  // Peças de tela
  // ---------------------------------------------------------------------

  Widget _cartao({
    required String titulo,
    required IconData icone,
    required List<Widget> filhos,
    String? subtitulo,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: AppCores.primaria, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          if (subtitulo != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitulo,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 12),
          ...filhos,
        ],
      ),
    );
  }

  Widget _etiqueta(String texto, bool ok) {
    final cor = ok ? AppCores.concluido : AppCores.alerta;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            size: 14,
            color: cor,
          ),
          const SizedBox(width: 5),
          Text(
            texto,
            style: TextStyle(
              color: cor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _controle({
    required String rotulo,
    required String valor,
    required double atual,
    required double minimo,
    required double maximo,
    required int divisoes,
    required ValueChanged<double> aoMudar,
    required VoidCallback aoSoltar,
    String? esquerda,
    String? direita,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  rotulo,
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
              ),
              Text(
                valor,
                style: const TextStyle(
                  color: AppCores.primaria,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          Slider(
            value: atual.clamp(minimo, maximo),
            min: minimo,
            max: maximo,
            divisions: divisoes,
            activeColor: AppCores.primaria,
            onChanged: aoMudar,
            onChangeEnd: (_) => aoSoltar(),
          ),
          if (esquerda != null && direita != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    esquerda,
                    style: const TextStyle(
                      color: AppCores.textoCinza,
                      fontSize: 11.5,
                    ),
                  ),
                  Text(
                    direita,
                    style: const TextStyle(
                      color: AppCores.textoCinza,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _linhaEvento(_LinhaEvento l) {
    final urgente = AvisoConfig.urgente(l.id);
    final ativo = _cfg.eventoAtivo(l.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: l.cor.withValues(alpha: ativo ? 0.08 : 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: l.cor.withValues(alpha: ativo ? 0.35 : 0.12),
        ),
      ),
      child: Row(
        children: [
          Icon(l.icone, color: ativo ? l.cor : AppCores.textoCinza, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      l.titulo,
                      style: TextStyle(
                        color: ativo
                            ? AppCores.textoPrincipal
                            : AppCores.textoSecundario,
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                    if (urgente)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppCores.despesa.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'URGENTE',
                          style: TextStyle(
                            color: AppCores.despesa,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _descricao(l.id),
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12.5,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Ouvir este som',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.play_circle_outline_rounded, color: l.cor),
            onPressed: () => AvisoSonoro.tocarTeste(l.id),
          ),
          Switch(
            value: ativo,
            activeColor: l.cor,
            onChanged: (v) => _cfg.definirEvento(l.id, v),
          ),
        ],
      ),
    );
  }

  Widget _blocoEstado() {
    if (!AvisoSonoro.suportado) {
      return _cartao(
        titulo: 'Avisos sonoros',
        icone: Icons.volume_off_outlined,
        filhos: const [
          Text(
            'Os avisos sonoros funcionam quando você usa o BaseTec OS pelo '
            'navegador (Chrome). Abra o sistema pelo link, no celular ou no '
            'computador, para ligar os avisos.',
            style: TextStyle(color: AppCores.textoSecundario, height: 1.4),
          ),
        ],
      );
    }

    final permissao = AvisoSonoro.permissao;
    final notificacaoOk = permissao == 'granted';
    final somOk = AvisoSonoro.liberado;
    final ligado = AvisoSonoro.ligado;

    return _cartao(
      titulo: 'Avisos neste aparelho',
      icone: Icons.notifications_active_outlined,
      subtitulo: widget.tecnico
          ? 'Você só recebe avisos das OS que a base passar para você. '
              'Avisos de outros técnicos nunca aparecem aqui.'
          : 'Você só recebe avisos das OS da sua empresa, e só do que o '
              'técnico (ou o sistema) alterou. O que você mesmo muda não toca. '
              'Outras empresas nunca aparecem aqui.',
      filhos: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          activeColor: AppCores.primaria,
          title: const Text(
            'Avisos sonoros ligados',
            style: TextStyle(
              color: AppCores.textoPrincipal,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: const Text(
            kIsWeb
                ? 'Vale só para este aparelho e este navegador.'
                : 'Vale só para este aparelho.',
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 12.5),
          ),
          value: ligado,
          onChanged: (v) {
            AvisoSonoro.definirLigado(v);
            if (v) AvisoSonoro.ativar();
            setState(() {});
          },
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _etiqueta(somOk ? 'Som liberado' : 'Som precisa de um toque', somOk),
            _etiqueta(
              switch (permissao) {
                'granted' => 'Notificações permitidas',
                'denied' => 'Notificações bloqueadas',
                _ => 'Notificações não permitidas',
              },
              notificacaoOk,
            ),
            _etiqueta(
              PushNotificacoes.disponivel
                  ? 'Aviso com app fechado: pronto'
                  : 'Aviso com app fechado: não configurado',
              PushNotificacoes.disponivel,
            ),
          ],
        ),
        if (!somOk || !notificacaoOk) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _ativar,
              icon: const Icon(Icons.volume_up_rounded),
              label: const Text('Ativar som e notificações'),
            ),
          ),
        ],
        if (permissao == 'denied')
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text(
              'As notificações estão bloqueadas no navegador. Toque no '
              'cadeado ao lado do endereço do site e permita "Notificações".',
              style: TextStyle(
                color: AppCores.alerta,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ),
      ],
    );
  }

  Widget _blocoSom() {
    return _cartao(
      titulo: 'Volume e tom',
      icone: Icons.tune_rounded,
      filhos: [
        _controle(
          rotulo: 'Volume dos avisos',
          valor: '${(_cfg.volume * 100).round()}%',
          atual: _cfg.volume,
          minimo: 0.1,
          maximo: 1,
          divisoes: 18,
          aoMudar: (v) => setState(() => _cfg.volume = v),
          aoSoltar: () {
            _cfg.salvar();
            AvisoSonoro.tocarTeste('status');
          },
        ),
        _controle(
          rotulo: 'Volume dos avisos urgentes',
          valor: '${(_cfg.volumeUrgente * 100).round()}%',
          atual: _cfg.volumeUrgente,
          minimo: 0.3,
          maximo: 1,
          divisoes: 14,
          aoMudar: (v) => setState(() => _cfg.volumeUrgente = v),
          aoSoltar: () {
            _cfg.salvar();
            AvisoSonoro.tocarTeste('cancelada');
          },
        ),
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'Urgentes são o cancelamento e a exclusão de OS: tocam com som '
            'diferente e sempre mais forte que os outros avisos.',
            style: TextStyle(
              color: AppCores.textoCinza,
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ),
        _controle(
          rotulo: 'Tom do som',
          valor: _rotuloTom(),
          atual: _cfg.tom,
          minimo: 0.7,
          maximo: 1.5,
          divisoes: 16,
          esquerda: 'Mais grave',
          direita: 'Mais agudo',
          aoMudar: (v) => setState(() => _cfg.tom = v),
          aoSoltar: () {
            _cfg.salvar();
            AvisoSonoro.tocarTeste('nova');
          },
        ),
        const Divider(color: AppCores.bordaEscura, height: 24),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          activeColor: AppCores.primaria,
          title: const Text(
            'Repetir o som até eu tocar no aviso',
            style: TextStyle(
              color: AppCores.textoPrincipal,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: const Text(
            'Se desligar, o som toca uma vez só.',
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 12.5),
          ),
          value: _cfg.repetir,
          onChanged: (v) {
            _cfg.repetir = v;
            _cfg.salvar();
          },
        ),
        if (_cfg.repetir) ...[
          const SizedBox(height: 4),
          const Text(
            'Repetir a cada',
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final s in const [5, 8, 15, 30])
                ChoiceChip(
                  label: Text('$s s'),
                  selected: _cfg.intervalo == s,
                  onSelected: (_) {
                    _cfg.intervalo = s;
                    _cfg.salvar();
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _blocoEventos() {
    return _cartao(
      titulo: 'Quais avisos tocar',
      icone: Icons.checklist_rounded,
      subtitulo: 'Ligue ou desligue cada tipo. Toque no play para ouvir.',
      filhos: [for (final l in _linhas) _linhaEvento(l)],
    );
  }

  Widget _blocoHistorico() {
    final lista = _cfg.historico;

    return _cartao(
      titulo: 'Últimos avisos',
      icone: Icons.history_rounded,
      subtitulo: 'Só os avisos que chegaram para o seu login, neste aparelho.',
      filhos: [
        if (lista.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Nenhum aviso ainda.',
              style: TextStyle(color: AppCores.textoCinza),
            ),
          )
        else ...[
          for (final r in lista.take(20))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(_iconeTipo(r.tipo), size: 20, color: _corTipo(r.tipo)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          [
                            if (r.numero.isNotEmpty) 'OS #${r.numero}',
                            if (r.cliente.isNotEmpty) r.cliente,
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppCores.textoPrincipal,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          r.mudanca,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppCores.textoSecundario,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _dataHora(r.quando),
                    style: const TextStyle(
                      color: AppCores.textoCinza,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _cfg.limparHistorico,
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('Limpar histórico'),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final suportado = AvisoSonoro.suportado;

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        foregroundColor: AppCores.textoPrincipal,
        title: const Text('Avisos sonoros'),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
              children: [
                _blocoEstado(),
                if (suportado) ...[
                  _blocoSom(),
                  _blocoEventos(),
                  _blocoHistorico(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
