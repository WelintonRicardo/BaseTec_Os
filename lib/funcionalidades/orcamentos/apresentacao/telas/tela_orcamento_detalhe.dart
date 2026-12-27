// lib/funcionalidades/orcamentos/apresentacao/telas/tela_orcamento_detalhe.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show RealtimeChannel;

import '../../dados/orcamento_modelos.dart';
import '../../dados/orcamento_repositorio.dart';
import '../orcamento_acoes.dart';
import '../widgets/orcamento_widgets.dart';
import 'tela_orcamento_form.dart';

class TelaOrcamentoDetalhe extends StatefulWidget {
  const TelaOrcamentoDetalhe({super.key, required this.orcamento});

  final Orcamento orcamento;

  @override
  State<TelaOrcamentoDetalhe> createState() => _TelaOrcamentoDetalheState();
}

class _TelaOrcamentoDetalheState extends State<TelaOrcamentoDetalhe> {
  final _repo = OrcamentoRepositorio();
  late final _acoes = OrcamentoAcoes(_repo);
  late Orcamento _o = widget.orcamento;

  RealtimeChannel? _canal;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _escutar();
  }

  @override
  void dispose() {
    final c = _canal;
    if (c != null) _repo.pararDeEscutar(c);
    super.dispose();
  }

  // Se o cliente responder com a tela aberta, ela muda sozinha.
  Future<void> _escutar() async {
    try {
      final canal = await _repo.escutar((m) {
        if (m.newRecord['id']?.toString() == _o.id) _atualizar();
      }, nome: 'orcamento-${_o.id}');

      if (mounted) {
        _canal = canal;
      } else {
        _repo.pararDeEscutar(canal);
      }
    } catch (e) {
      debugPrint('ORÇAMENTO: sem atualização ao vivo: $e');
    }
  }

  Future<void> _atualizar() async {
    try {
      final novo = await _repo.buscar(_o.id);
      if (mounted && novo != null) setState(() => _o = novo);
    } catch (e) {
      debugPrint('ORÇAMENTO ATUALIZAR: $e');
    }
  }

  Future<void> _fazer(Future<void> Function() acao) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    await acao();
    await _atualizar();
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _editar({bool copiar = false}) async {
    final r = await Navigator.of(context).push<ResultadoOrcamento>(
      MaterialPageRoute(
        builder: (_) => TelaOrcamentoForm(orcamento: _o, copiar: copiar),
      ),
    );
    if (r == null || !mounted) return;

    setState(() => _o = r.orcamento);
    if (r.enviar) {
      await _fazer(() => _acoes.whatsapp(context, r.orcamento));
    } else {
      orcAviso(context, '${r.orcamento.codigo} salvo.');
    }
  }

  Future<void> _excluir() async {
    if (await _acoes.excluir(context, _o) && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OrcCores.fundo,
      appBar: AppBar(
        backgroundColor: OrcCores.menu,
        foregroundColor: OrcCores.texto,
        title: Text(_o.codigo),
        actions: [
          if (_o.podeEditar)
            IconButton(
              tooltip: 'Editar',
              onPressed: _ocupado ? null : _editar,
              icon: const Icon(Icons.edit_rounded),
            ),
          IconButton(
            tooltip: 'Duplicar',
            onPressed: _ocupado ? null : () => _editar(copiar: true),
            icon: const Icon(Icons.copy_all_rounded),
          ),
          if (_o.podeExcluir)
            IconButton(
              tooltip: 'Excluir',
              onPressed: _ocupado ? null : _excluir,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final largo = c.maxWidth >= 980;

            final dados = Column(
              children: [
                _cabecalho(),
                const SizedBox(height: 14),
                _itens(),
                const SizedBox(height: 14),
                _condicoes(),
              ],
            );
            final lateral = Column(
              children: [
                _botoes(),
                const SizedBox(height: 14),
                _historico(),
              ],
            );

            return SingleChildScrollView(
              padding: EdgeInsets.all(largo ? 24 : 14),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1300),
                  child: largo
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: dados),
                            const SizedBox(width: 18),
                            SizedBox(width: 350, child: lateral),
                          ],
                        )
                      : Column(
                          children: [
                            _cabecalho(),
                            const SizedBox(height: 14),
                            _botoes(),
                            const SizedBox(height: 14),
                            _itens(),
                            const SizedBox(height: 14),
                            _condicoes(),
                            const SizedBox(height: 14),
                            _historico(),
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _cabecalho() {
    Widget info(IconData i, String t) => t.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(i, size: 18, color: OrcCores.suave),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(t, style: const TextStyle(color: OrcCores.suave)),
                ),
              ],
            ),
          );

    return OrcCartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _o.cliente,
                style: const TextStyle(
                  color: OrcCores.texto,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              OrcSelo(_o.status),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _o.servico,
            style: const TextStyle(
              color: OrcCores.lima,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (_o.t('descricao').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _o.t('descricao'),
                style: const TextStyle(color: OrcCores.texto, height: 1.4),
              ),
            ),
          info(Icons.phone_rounded, _o.telefone),
          info(Icons.mail_outline_rounded, _o.t('cliente_email')),
          info(Icons.location_on_outlined, _o.endereco),
          info(Icons.ac_unit_rounded, _o.equipamentoCompleto),
          info(Icons.engineering_rounded, _o.tecnico),
        ],
      ),
    );
  }

  Widget _itens() {
    Widget total(String n, String v, {bool forte = false}) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  n,
                  style: TextStyle(
                    color: forte ? OrcCores.texto : OrcCores.suave,
                    fontSize: forte ? 17 : 14,
                    fontWeight: forte ? FontWeight.w800 : null,
                  ),
                ),
              ),
              Text(
                v,
                style: TextStyle(
                  color: forte ? OrcCores.lima : OrcCores.texto,
                  fontSize: forte ? 23 : 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        );

    return OrcCartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OrcTitulo(
            icone: Icons.receipt_long_rounded,
            titulo: 'Itens e valores',
          ),
          const SizedBox(height: 10),
          for (final i in _o.itens)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Icon(i.tipo.icone, size: 20, color: OrcCores.suave),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          i.titulo,
                          style: const TextStyle(
                            color: OrcCores.texto,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${OrcFmt.quantidade(i.quantidade)} x '
                          '${OrcFmt.moeda(i.valor)}',
                          style: const TextStyle(
                            color: OrcCores.suave,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    OrcFmt.moeda(i.total),
                    style: const TextStyle(
                      color: OrcCores.texto,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          const Divider(color: OrcCores.borda),
          if (_o.desconto > 0) ...[
            total('Subtotal', OrcFmt.moeda(_o.subtotal)),
            total('Desconto', '- ${OrcFmt.moeda(_o.desconto)}'),
          ],
          total('Total', OrcFmt.moeda(_o.total), forte: true),
        ],
      ),
    );
  }

  Widget _condicoes() {
    final linhas = <(String, String)>[
      ('Válido até', OrcFmt.data(_o.validade)),
      ('Garantia', _o.garantiaDias > 0 ? '${_o.garantiaDias} dias' : 'Sem garantia'),
      ('Condições de pagamento', _o.t('condicoes_pagamento')),
      ('Observações para o cliente', _o.t('observacoes')),
      ('Notas internas (o cliente não vê)', _o.t('notas_internas')),
    ];

    return OrcCartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OrcTitulo(
            icone: Icons.verified_user_rounded,
            titulo: 'Condições',
          ),
          for (final l in linhas)
            if (l.$2.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                l.$1,
                style: const TextStyle(color: OrcCores.suave, fontSize: 12.5),
              ),
              Text(
                l.$2,
                style: const TextStyle(
                  color: OrcCores.texto,
                  fontSize: 15,
                  height: 1.4,
                ),
              ),
            ],
        ],
      ),
    );
  }

  Widget _botoes() {
    final s = _o.status;
    final respondido =
        s == StatusOrcamento.aprovado || s == StatusOrcamento.recusado;

    final botoes = <Widget>[
      if (s == StatusOrcamento.aprovado && !_o.virouOs)
        OrcBotao(
          texto: 'Transformar em OS',
          icone: Icons.add_task_rounded,
          carregando: _ocupado,
          aoTocar: () => _fazer(() => _acoes.converterEmOs(context, _o)),
        ),
      if (s == StatusOrcamento.vencido)
        OrcBotao(
          texto: 'Renovar validade',
          icone: Icons.event_repeat_rounded,
          carregando: _ocupado,
          aoTocar: _editar,
        ),
      if (!respondido && s != StatusOrcamento.vencido) ...[
        OrcBotao(
          texto: s == StatusOrcamento.rascunho
              ? 'Enviar por WhatsApp'
              : 'Lembrar no WhatsApp',
          icone: Icons.chat_rounded,
          carregando: _ocupado,
          aoTocar: () => _fazer(() => _acoes.whatsapp(context, _o)),
        ),
        OrcBotao(
          texto: 'Copiar link do cliente',
          icone: Icons.link_rounded,
          primario: false,
          aoTocar: _ocupado
              ? null
              : () => _fazer(() => _acoes.copiarLink(context, _o)),
        ),
      ],
      OrcBotao(
        texto: 'Baixar PDF',
        icone: Icons.picture_as_pdf_outlined,
        primario: false,
        aoTocar: _ocupado ? null : () => _acoes.pdf(context, _o),
      ),
      if (!respondido) ...[
        OrcBotao(
          texto: 'Cliente aprovou',
          icone: Icons.check_rounded,
          primario: false,
          cor: StatusOrcamento.aprovado.cor,
          aoTocar: _ocupado
              ? null
              : () => _fazer(() => _acoes.aprovar(context, _o)),
        ),
        OrcBotao(
          texto: 'Cliente recusou',
          icone: Icons.close_rounded,
          primario: false,
          cor: StatusOrcamento.recusado.cor,
          aoTocar: _ocupado
              ? null
              : () => _fazer(() => _acoes.recusar(context, _o)),
        ),
      ],
      if (respondido && !_o.virouOs)
        OrcBotao(
          texto: 'Reabrir orçamento',
          icone: Icons.replay_rounded,
          primario: false,
          cor: OrcCores.suave,
          aoTocar: _ocupado
              ? null
              : () => _fazer(() => _acoes.reabrir(context, _o)),
        ),
    ];

    return OrcCartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < botoes.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            botoes[i],
          ],
        ],
      ),
    );
  }

  Widget _historico() {
    final quem = _o.t('respondido_por');
    final aprovado = _o.status == StatusOrcamento.aprovado;
    final motivo = _o.t('motivo_recusa');

    final passos = <(String, DateTime?, Color)>[
      ('Orçamento criado', _o.criadoEm, OrcCores.azul),
      if (_o.enviadoEm != null)
        ('Enviado ao cliente', _o.enviadoEm, OrcCores.whatsapp),
      if (_o.visualizadoEm != null)
        (
          'Cliente abriu o link',
          _o.visualizadoEm,
          StatusOrcamento.aguardando.cor,
        ),
      if (_o.respondidoEm != null)
        (
          '${aprovado ? 'Aprovado' : 'Recusado'}'
              '${_o.respondidoPeloCliente ? ' pelo cliente: $quem' : ' (marcado pela base)'}'
              '${motivo.isEmpty ? '' : '\nMotivo: $motivo'}',
          _o.respondidoEm,
          _o.status.cor,
        ),
      if (_o.virouOs) ('Transformado em OS', _o.convertidoEm, OrcCores.lima),
    ];

    return OrcCartao(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OrcTitulo(icone: Icons.history_rounded, titulo: 'Histórico'),
          const SizedBox(height: 6),
          for (final p in passos)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: CircleAvatar(radius: 5, backgroundColor: p.$3),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.$1,
                          style: const TextStyle(
                            color: OrcCores.texto,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          OrcFmt.dataHora(p.$2),
                          style: const TextStyle(
                            color: OrcCores.suave,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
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
