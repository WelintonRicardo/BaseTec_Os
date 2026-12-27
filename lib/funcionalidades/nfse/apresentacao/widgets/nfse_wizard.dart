// lib/funcionalidades/nfse/apresentacao/widgets/nfse_wizard.dart
//
// Emissão em 4 passos: Dados do cliente · Serviço · Valores · Revisão.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/nfse_controller.dart';
import '../../dados/nfse_autosave.dart';
import '../../dados/nfse_modelos.dart';
import 'nfse_portal.dart';
import 'nfse_widgets.dart';

class NfseWizard extends StatefulWidget {
  final NfseController controller;

  /// Nota para editar (com [idEdicao]) ou para duplicar (sem id).
  final NfseNota? inicial;
  final String? idEdicao;

  final VoidCallback aoConcluir;
  final VoidCallback aoCancelar;
  final VoidCallback aoAbrirConfig;

  const NfseWizard({
    super.key,
    required this.controller,
    required this.aoConcluir,
    required this.aoCancelar,
    required this.aoAbrirConfig,
    this.inicial,
    this.idEdicao,
  });

  @override
  State<NfseWizard> createState() => _NfseWizardState();
}

class _NfseWizardState extends State<NfseWizard> {
  static const _titulosPassos = [
    'Dados do Cliente',
    'Serviço',
    'Valores',
    'Revisão e Emissão',
  ];

  int _passo = 0;
  bool _salvando = false;
  String? _erro;

  // ---- passo 1: cliente
  final _buscaCliente = TextEditingController();
  final _nome = TextEditingController();
  final _documento = TextEditingController();
  final _email = TextEditingController();
  final _telefone = TextEditingController();
  final _cep = TextEditingController();
  final _logradouro = TextEditingController();
  final _numero = TextEditingController();
  final _complemento = TextEditingController();
  final _bairro = TextEditingController();
  final _cidade = TextEditingController();
  final _uf = TextEditingController();
  String _tipo = 'pf';
  bool _enderecoAberto = false;
  int? _osId;
  String? _numeroOs;

  List<Map<String, dynamic>> _sugestoes = [];
  bool _buscando = false;
  Timer? _debounce;

  // ---- passo 2: serviço
  final _descricao = TextEditingController();
  final _codigo = TextEditingController();
  DateTime _competencia = DateTime.now();
  final _competenciaTxt = TextEditingController();

  // ---- passo 3: valores
  final _valor = TextEditingController();
  final _desconto = TextEditingController();
  final _deducoes = TextEditingController();
  final _aliquota = TextEditingController();
  bool _issRetido = false;

  // ---- passo 4
  final _observacoes = TextEditingController();

  bool get _editando => widget.idEdicao != null;

  // ---- salvamento automático
  late final NfseAutosave _auto;
  Map<String, dynamic>? _rascunho;
  bool _pronto = false;

  List<TextEditingController> get _campos => [
        _buscaCliente,
        _nome,
        _documento,
        _email,
        _telefone,
        _cep,
        _logradouro,
        _numero,
        _complemento,
        _bairro,
        _cidade,
        _uf,
        _descricao,
        _codigo,
        _valor,
        _desconto,
        _deducoes,
        _aliquota,
        _observacoes,
      ];

  void _mudou() {
    if (!_pronto) return;

    _auto.agendar({
      'passo': _passo,
      'tipo': _tipo,
      'endereco_aberto': _enderecoAberto,
      'os_id': _osId,
      'numero_os': _numeroOs,
      'competencia': NfseFmt.dataIso(_competencia),
      'iss_retido': _issRetido,
      'nome': _nome.text,
      'documento': _documento.text,
      'email': _email.text,
      'telefone': _telefone.text,
      'cep': _cep.text,
      'logradouro': _logradouro.text,
      'numero': _numero.text,
      'complemento': _complemento.text,
      'bairro': _bairro.text,
      'cidade': _cidade.text,
      'uf': _uf.text,
      'descricao': _descricao.text,
      'codigo': _codigo.text,
      'valor': _valor.text,
      'desconto': _desconto.text,
      'deducoes': _deducoes.text,
      'aliquota': _aliquota.text,
      'observacoes': _observacoes.text,
    });
  }

  Future<void> _iniciarAutosave() async {
    // Duplicar uma nota começa do zero: não oferece rascunho antigo.
    final oferecer = widget.inicial == null || _editando;

    final r = oferecer ? await _auto.carregar() : null;

    if (!mounted) return;

    setState(() {
      _rascunho = r;
      _pronto = true;
    });

    for (final c in _campos) {
      c.addListener(_mudou);
    }
  }

  void _restaurar(Map<String, dynamic> d) {
    String s(String k) => (d[k] ?? '').toString();

    setState(() {
      _nome.text = s('nome');
      _documento.text = s('documento');
      _email.text = s('email');
      _telefone.text = s('telefone');
      _cep.text = s('cep');
      _logradouro.text = s('logradouro');
      _numero.text = s('numero');
      _complemento.text = s('complemento');
      _bairro.text = s('bairro');
      _cidade.text = s('cidade');
      _uf.text = s('uf');
      _descricao.text = s('descricao');
      _codigo.text = s('codigo');
      _valor.text = s('valor');
      _desconto.text = s('desconto');
      _deducoes.text = s('deducoes');
      _aliquota.text = s('aliquota');
      _observacoes.text = s('observacoes');

      _tipo = s('tipo') == 'pj' ? 'pj' : 'pf';
      _enderecoAberto = d['endereco_aberto'] == true;
      _osId = (d['os_id'] as num?)?.toInt();
      _numeroOs = d['numero_os']?.toString();
      _issRetido = d['iss_retido'] == true;
      _competencia = DateTime.tryParse(s('competencia')) ?? _competencia;
      _competenciaTxt.text = NfseFmt.data(_competencia);
      _passo = ((d['passo'] as num?)?.toInt() ?? 0).clamp(0, 3);
      _rascunho = null;
    });

    _mudou();
  }

  Future<void> _descartarRascunho() async {
    await _auto.limpar(encerrar: false);

    if (mounted) setState(() => _rascunho = null);
  }

  Widget _bannerRascunho() {
    final r = _rascunho!;
    final q = NfseAutosave.quando(r);

    final hora = q == null
        ? ''
        : ' (salvo em ${NfseFmt.data(q)} às '
            '${q.hour.toString().padLeft(2, '0')}:'
            '${q.minute.toString().padLeft(2, '0')})';

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.graficoAzul.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.graficoAzul.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Encontramos um preenchimento que ficou pela metade$hora.',
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              NfseBotao(
                texto: 'Continuar de onde parei',
                icone: Icons.restore_rounded,
                aoPressionar: () => _restaurar(r),
              ),
              NfseBotao(
                texto: 'Descartar',
                primario: false,
                aoPressionar: _descartarRascunho,
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();

    final n = widget.inicial;
    final cfg = widget.controller.configAtual;

    if (n != null) {
      _nome.text = n.tomadorNome;
      _tipo = n.tomadorTipo;
      _documento.text = NfseFmt.cpfCnpj(n.tomadorDocumento);
      _email.text = n.tomadorEmail;
      _telefone.text = NfseFmt.telefone(n.tomadorTelefone);
      _cep.text = NfseFmt.cep(n.tomadorCep);
      _logradouro.text = n.tomadorLogradouro;
      _numero.text = n.tomadorNumero;
      _complemento.text = n.tomadorComplemento;
      _bairro.text = n.tomadorBairro;
      _cidade.text = n.tomadorCidade;
      _uf.text = n.tomadorUf;
      _enderecoAberto = n.enderecoTomador.isNotEmpty;
      _osId = n.ordemServicoId;
      _numeroOs = n.numeroOs;

      _descricao.text = n.descricaoServico;
      _codigo.text = n.codigoServico;
      _competencia = n.competencia;

      _valor.text = NfseFmt.numeroTexto(n.valorServicos);
      _desconto.text =
          n.valorDesconto > 0 ? NfseFmt.numeroTexto(n.valorDesconto) : '';
      _deducoes.text =
          n.valorDeducoes > 0 ? NfseFmt.numeroTexto(n.valorDeducoes) : '';
      _aliquota.text = NfseFmt.numeroTexto(n.aliquotaIss);
      _issRetido = n.issRetido;
      _observacoes.text = n.observacoes;
    } else {
      _descricao.text = cfg.descricaoPadrao;
      _codigo.text = cfg.codigoServico;
      _aliquota.text = NfseFmt.numeroTexto(cfg.aliquotaIss);
      _issRetido = cfg.issRetidoPadrao;
    }

    _competenciaTxt.text = NfseFmt.data(_competencia);

    _auto = NfseAutosave(
      repositorio: widget.controller.repositorio,
      chave: _editando ? 'cliente:${widget.idEdicao}' : 'cliente:novo',
    );

    _iniciarAutosave();
  }

  @override
  void dispose() {
    _debounce?.cancel();

    for (final c in _campos) {
      c.removeListener(_mudou);
    }

    _auto.descarregar();
    _auto.fechar();

    for (final c in [
      _buscaCliente,
      _nome,
      _documento,
      _email,
      _telefone,
      _cep,
      _logradouro,
      _numero,
      _complemento,
      _bairro,
      _cidade,
      _uf,
      _descricao,
      _codigo,
      _competenciaTxt,
      _valor,
      _desconto,
      _deducoes,
      _aliquota,
      _observacoes,
    ]) {
      c.dispose();
    }

    super.dispose();
  }

  // ----------------------------------------------------------
  // CÁLCULOS
  // ----------------------------------------------------------

  double get _vServicos => NfseFmt.numero(_valor.text) ?? 0;
  double get _vDesconto => NfseFmt.numero(_desconto.text) ?? 0;
  double get _vDeducoes => NfseFmt.numero(_deducoes.text) ?? 0;
  double get _vAliquota => NfseFmt.numero(_aliquota.text) ?? 0;

  NfseTotais get _totais => NfseTotais.calcular(
        valorServicos: _vServicos,
        desconto: _vDesconto,
        deducoes: _vDeducoes,
        aliquotaIss: _vAliquota,
        issRetido: _issRetido,
      );

  NfseNota _nota(NfseStatus status) {
    final t = _totais;

    return NfseNota(
      status: status,
      ordemServicoId: _osId,
      numeroOs: _numeroOs,
      tomadorNome: _nome.text.trim(),
      tomadorTipo: _tipo,
      tomadorDocumento: _documento.text,
      tomadorEmail: _email.text,
      tomadorTelefone: _telefone.text,
      tomadorCep: _cep.text,
      tomadorLogradouro: _logradouro.text,
      tomadorNumero: _numero.text,
      tomadorComplemento: _complemento.text,
      tomadorBairro: _bairro.text,
      tomadorCidade: _cidade.text,
      tomadorUf: _uf.text,
      descricaoServico: _descricao.text,
      codigoServico: _codigo.text,
      valorServicos: _vServicos,
      valorDesconto: _vDesconto,
      valorDeducoes: _vDeducoes,
      aliquotaIss: _vAliquota,
      issRetido: _issRetido,
      valorIss: t.iss,
      valorLiquido: t.liquido,
      competencia: _competencia,
      observacoes: _observacoes.text,
    );
  }

  // ----------------------------------------------------------
  // VALIDAÇÃO
  // ----------------------------------------------------------

  String? _validarPasso(int passo) {
    switch (passo) {
      case 0:
        if (_nome.text.trim().isEmpty) {
          return 'Informe o nome ou a razão social do cliente.';
        }

        final doc = NfseFmt.digitos(_documento.text);

        if (doc.isNotEmpty) {
          if (_tipo == 'pf' && !NfseValidar.cpf(doc)) {
            return 'O CPF informado não é válido.';
          }

          if (_tipo == 'pj' && !NfseValidar.cnpj(doc)) {
            return 'O CNPJ informado não é válido.';
          }
        } else if (_tipo == 'pj') {
          return 'Informe o CNPJ do cliente.';
        }

        if (_email.text.trim().isNotEmpty && !NfseValidar.email(_email.text)) {
          return 'O e-mail informado não parece válido.';
        }

        if (_uf.text.trim().isNotEmpty && _uf.text.trim().length != 2) {
          return 'A UF deve ter 2 letras (ex.: SP).';
        }

        return null;

      case 1:
        if (_descricao.text.trim().isEmpty) {
          return 'Descreva o serviço prestado.';
        }

        if (_codigo.text.trim().isEmpty) {
          return 'Informe o código do serviço (lista da LC 116).';
        }

        return null;

      case 2:
        if (_vServicos <= 0) {
          return 'Informe o valor do serviço (maior que zero).';
        }

        if (_vDesconto + _vDeducoes > _vServicos) {
          return 'Desconto e deduções não podem passar do valor do serviço.';
        }

        if (_vAliquota < 0 || _vAliquota > 5) {
          return 'A alíquota do ISS deve ficar entre 0% e 5%.';
        }

        return null;
    }

    return null;
  }

  void _proximo() {
    final erro = _validarPasso(_passo);

    setState(() {
      _erro = erro;

      if (erro == null && _passo < 3) _passo++;
    });

    _mudou();
  }

  void _voltar() {
    if (_passo == 0) {
      widget.aoCancelar();
      return;
    }

    setState(() {
      _erro = null;
      _passo--;
    });

    _mudou();
  }

  // ----------------------------------------------------------
  // CLIENTE / OS
  // ----------------------------------------------------------

  void _aoDigitarBusca(String texto) {
    _debounce?.cancel();

    if (texto.trim().length < 2) {
      setState(() => _sugestoes = []);
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _buscando = true);

      try {
        final r = await widget.controller.repositorio.buscarClientes(texto);

        if (!mounted) return;

        setState(() => _sugestoes = r);
      } catch (_) {
        if (mounted) setState(() => _sugestoes = []);
      } finally {
        if (mounted) setState(() => _buscando = false);
      }
    });
  }

  String _t(dynamic v) {
    final s = (v ?? '').toString().trim();

    return s == 'null' ? '' : s;
  }

  void _preencherCliente(Map<String, dynamic> c) {
    setState(() {
      _nome.text = _t(c['nome_segurado']);
      _telefone.text = NfseFmt.telefone(_t(c['telefone']));
      _cep.text = NfseFmt.cep(_t(c['cep']));
      _logradouro.text = _t(c['rua']);
      _numero.text = _t(c['numero']);
      _complemento.text = _t(c['complemento']);
      _bairro.text = _t(c['bairro']);
      _cidade.text = _t(c['cidade']);
      _uf.text = _t(c['estado']).toUpperCase();
      _enderecoAberto = _logradouro.text.isNotEmpty || _cidade.text.isNotEmpty;
      _sugestoes = [];
      _buscaCliente.clear();
    });
  }

  Future<void> _importarDeOs() async {
    final os = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _DialogEscolherOs(controller: widget.controller),
    );

    if (os == null || !mounted) return;

    double v(dynamic x) => x is num ? x.toDouble() : NfseFmt.numero('$x') ?? 0;

    final total = v(os['valor_mao_obra']) +
        v(os['valor_deslocamento']) +
        v(os['valor_pecas']);

    final servico = [
      _t(os['descricao_servico']),
      _t(os['servico']),
      _t(os['tipo_servico']),
    ].firstWhere((e) => e.isNotEmpty, orElse: () => '');

    setState(() {
      _osId = int.tryParse(_t(os['id']));
      _numeroOs = _t(os['numero_os']).isEmpty ? null : _t(os['numero_os']);

      _nome.text = _t(os['nome_segurado']).isNotEmpty
          ? _t(os['nome_segurado'])
          : _t(os['cliente']);
      _telefone.text = NfseFmt.telefone(_t(os['telefone']));
      _cep.text = NfseFmt.cep(_t(os['cep']));
      _logradouro.text =
          _t(os['rua']).isNotEmpty ? _t(os['rua']) : _t(os['endereco']);
      _numero.text = _t(os['numero']);
      _complemento.text = _t(os['complemento']);
      _bairro.text = _t(os['bairro']);
      _cidade.text = _t(os['cidade']);
      _uf.text = (_t(os['estado']).isNotEmpty ? _t(os['estado']) : _t(os['uf']))
          .toUpperCase();
      _enderecoAberto = _logradouro.text.isNotEmpty || _cidade.text.isNotEmpty;

      if (servico.isNotEmpty && _descricao.text.trim().isEmpty) {
        _descricao.text = servico;
      }

      if (total > 0) _valor.text = NfseFmt.numeroTexto(total);
    });

    _mudou();

    nfseAviso(context, 'Dados da OS ${_numeroOs ?? ''} importados.');
  }

  // ----------------------------------------------------------
  // SALVAR / EMITIR
  // ----------------------------------------------------------

  Future<void> _salvar({required bool emitir}) async {
    for (var i = 0; i < 3; i++) {
      final erro = _validarPasso(i);

      if (erro != null) {
        setState(() {
          _passo = i;
          _erro = erro;
        });
        return;
      }
    }

    if (emitir && !widget.controller.configCompleta) {
      await _avisarConfigIncompleta();
      return;
    }

    setState(() {
      _salvando = true;
      _erro = null;
    });

    try {
      final salva = await widget.controller.salvarNota(
        _nota(emitir ? NfseStatus.pronta : NfseStatus.rascunho),
        id: widget.idEdicao,
      );

      await _auto.limpar();

      if (!mounted) return;

      if (emitir) {
        await _explicarProximosPassos(salva);
      } else {
        nfseAviso(context, 'Rascunho salvo.');
      }

      if (mounted) widget.aoConcluir();
    } catch (e) {
      if (mounted) {
        setState(() => _erro = widget.controller.mensagemDe(e));
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _avisarConfigIncompleta() async {
    final pendencias = widget.controller.configAtual.pendencias;

    final abrir = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text(
          'Falta configurar a NFS-e',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Para emitir, complete os dados fiscais da empresa:',
              style: TextStyle(color: AppCores.textoSecundario),
            ),
            const SizedBox(height: 10),
            for (final p in pendencias)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    const Icon(Icons.circle, size: 7, color: AppCores.alerta),
                    const SizedBox(width: 8),
                    Text(
                      p,
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            const Text(
              'Você também pode salvar como rascunho e emitir depois.',
              style: TextStyle(color: AppCores.textoSecundario, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Agora não'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: kNfseVerdeEscuro),
            child: const Text('Configurar agora'),
          ),
        ],
      ),
    );

    if (abrir == true) widget.aoAbrirConfig();
  }

  Future<void> _explicarProximosPassos(NfseNota nota) async {
    final conectado = widget.controller.configAtual.emissorConectado;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: Row(
          children: [
            const Icon(Icons.outbox_rounded, color: AppCores.alerta),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Nota ${nota.rotuloNumero} pronta para emitir',
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          conectado
              ? 'A nota foi salva e entrou na fila de envio. Acompanhe o '
                  'resultado em "Status de Envio".'
              : 'A nota foi salva com todos os dados conferidos. O emissor '
                  'automático ainda não está conectado, então emita esta '
                  'nota no Emissor Nacional (gratuito) e depois, em "Minhas Notas", '
                  'toque em ⋯ > "Registrar emissão" para guardar aqui o '
                  'número, a data e o link da NFS-e.',
          style: const TextStyle(color: AppCores.textoSecundario, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Depois'),
          ),
          if (!conectado)
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                NfsePortal.abrir(context, widget.controller, nota);
              },
              style: FilledButton.styleFrom(backgroundColor: kNfseVerdeEscuro),
              child: const Text('Emitir no portal agora'),
            ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------
  // TELA
  // ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return NfseCartao(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NfseTituloSecao(
            icone: Icons.description_rounded,
            titulo: _editando
                ? 'Editar Nota Fiscal de Serviço'
                : 'Emitir Nota Fiscal de Serviço',
            acao: ValueListenableBuilder<String>(
              valueListenable: _auto.estado,
              builder: (_, v, __) => v.isEmpty
                  ? const SizedBox.shrink()
                  : Flexible(
                      child: Text(
                        v,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          color: AppCores.textoSecundario,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
            ),
          ),
          if (_rascunho != null) _bannerRascunho(),
          const SizedBox(height: 20),
          _indicadorPassos(),
          const SizedBox(height: 22),
          _conteudoPasso(),
          if (_erro != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppCores.despesa.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppCores.despesa.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppCores.despesa,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _erro!,
                      style: const TextStyle(color: AppCores.textoBranco),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          _botoes(),
        ],
      ),
    );
  }

  Widget _indicadorPassos() {
    Widget linha(bool ativa, bool visivel) {
      return Expanded(
        child: Container(
          height: 2,
          color: !visivel
              ? Colors.transparent
              : (ativa ? kNfseVerde : AppCores.bordaEscura),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _titulosPassos.length; i++)
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    linha(i <= _passo, i > 0),
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i <= _passo
                            ? kNfseVerdeEscuro
                            : AppCores.superficie,
                        border: Border.all(
                          color: i <= _passo
                              ? kNfseVerde
                              : AppCores.bordaEscura,
                        ),
                      ),
                      child: i < _passo
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 19,
                            )
                          : Text(
                              '${i + 1}',
                              style: TextStyle(
                                color: i == _passo
                                    ? Colors.white
                                    : AppCores.textoSecundario,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                    linha(i < _passo, i < _titulosPassos.length - 1),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  _titulosPassos[i],
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: TextStyle(
                    color: i == _passo
                        ? kNfseVerde
                        : AppCores.textoSecundario,
                    fontSize: 12,
                    fontWeight:
                        i == _passo ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _conteudoPasso() {
    switch (_passo) {
      case 0:
        return _passoCliente();
      case 1:
        return _passoServico();
      case 2:
        return _passoValores();
      default:
        return _passoRevisao();
    }
  }

  Widget _botoes() {
    final ultimo = _passo == 3;

    final voltar = NfseBotao(
      texto: _passo == 0 ? 'Cancelar' : 'Voltar',
      icone: _passo == 0 ? null : Icons.arrow_back_rounded,
      primario: false,
      aoPressionar: _salvando ? null : _voltar,
    );

    if (!ultimo) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          voltar,
          const SizedBox(width: 12),
          NfseBotao(
            texto: 'Próximo',
            icone: Icons.arrow_forward_rounded,
            aoPressionar: _proximo,
          ),
        ],
      );
    }

    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 12,
      runSpacing: 12,
      children: [
        voltar,
        NfseBotao(
          texto: 'Salvar rascunho',
          icone: Icons.save_outlined,
          primario: false,
          aoPressionar: _salvando ? null : () => _salvar(emitir: false),
        ),
        NfseBotao(
          texto: widget.controller.configAtual.emissorConectado
              ? 'Emitir NFS-e'
              : 'Deixar pronta',
          icone: Icons.send_rounded,
          carregando: _salvando,
          aoPressionar: () => _salvar(emitir: true),
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // PASSO 1 · CLIENTE
  // ----------------------------------------------------------

  Widget _passoCliente() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Linha(
          pesos: const [3, 1],
          filhos: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NfseCampo(
                  rotulo: 'Buscar cliente cadastrado',
                  controller: _buscaCliente,
                  dica: 'Digite o nome para buscar...',
                  icone: Icons.search_rounded,
                  aoMudar: _aoDigitarBusca,
                  sufixo: _buscando
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : null,
                ),
                if (_sugestoes.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    decoration: BoxDecoration(
                      color: AppCores.superficie,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppCores.bordaEscura),
                    ),
                    child: Column(
                      children: [
                        for (final c in _sugestoes)
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.person_outline_rounded,
                              color: kNfseVerde,
                            ),
                            title: Text(
                              _t(c['nome_segurado']),
                              style: const TextStyle(
                                color: AppCores.textoBranco,
                              ),
                            ),
                            subtitle: Text(
                              [_t(c['cidade']), _t(c['telefone'])]
                                  .where((e) => e.isNotEmpty)
                                  .join(' · '),
                              style: const TextStyle(
                                color: AppCores.textoSecundario,
                                fontSize: 12,
                              ),
                            ),
                            onTap: () => _preencherCliente(c),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: NfseBotao(
                texto: 'Importar de uma OS',
                icone: Icons.assignment_outlined,
                primario: false,
                aoPressionar: _importarDeOs,
              ),
            ),
          ],
        ),
        if (_osId != null) ...[
          const SizedBox(height: 10),
          Wrap(
            children: [
              Chip(
                avatar: const Icon(
                  Icons.link_rounded,
                  size: 16,
                  color: kNfseVerde,
                ),
                label: Text('Vinculada à OS ${_numeroOs ?? _osId}'),
                backgroundColor: kNfseVerde.withValues(alpha: 0.12),
                side: BorderSide(color: kNfseVerde.withValues(alpha: 0.35)),
                labelStyle: const TextStyle(color: AppCores.textoBranco),
                onDeleted: () => setState(() {
                  _osId = null;
                  _numeroOs = null;
                }),
                deleteIconColor: AppCores.textoSecundario,
              ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        const Divider(color: AppCores.bordaEscura, height: 1),
        const SizedBox(height: 18),
        _Linha(
          pesos: const [3, 2, 2],
          filhos: [
            NfseCampo(
              rotulo: 'Nome / Razão social',
              obrigatorio: true,
              controller: _nome,
              dica: 'Nome completo do tomador',
              capitalizacao: TextCapitalization.words,
            ),
            NfseCampo(
              rotulo: _tipo == 'pj' ? 'CNPJ' : 'CPF',
              obrigatorio: _tipo == 'pj',
              controller: _documento,
              dica: _tipo == 'pj' ? '00.000.000/0000-00' : '000.000.000-00',
              teclado: TextInputType.number,
              formatadores: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9./-]')),
                LengthLimitingTextInputFormatter(18),
              ],
              aoMudar: (v) {
                final d = NfseFmt.digitos(v);

                if (d.length == 14 && _tipo != 'pj') {
                  setState(() => _tipo = 'pj');
                } else if (d.length == 11 && _tipo != 'pf') {
                  setState(() => _tipo = 'pf');
                }
              },
            ),
            NfseSeletor<String>(
              rotulo: 'Tipo',
              valor: _tipo,
              itens: const [
                DropdownMenuItem(value: 'pf', child: Text('Pessoa Física')),
                DropdownMenuItem(value: 'pj', child: Text('Pessoa Jurídica')),
              ],
              aoMudar: (v) {
                setState(() => _tipo = v ?? 'pf');
                _mudou();
              },
            ),
          ],
        ),
        const SizedBox(height: 14),
        _Linha(
          pesos: const [3, 2],
          filhos: [
            NfseCampo(
              rotulo: 'E-mail (para envio da nota)',
              controller: _email,
              dica: 'exemplo@email.com',
              icone: Icons.mail_outline_rounded,
              teclado: TextInputType.emailAddress,
            ),
            NfseCampo(
              rotulo: 'Telefone',
              controller: _telefone,
              dica: '(11) 99999-9999',
              icone: Icons.phone_outlined,
              teclado: TextInputType.phone,
              formatadores: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9()\- +]')),
                LengthLimitingTextInputFormatter(20),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: ValueKey('endereco-$_enderecoAberto'),
            initiallyExpanded: _enderecoAberto,
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 4),
            iconColor: kNfseVerde,
            collapsedIconColor: AppCores.textoSecundario,
            title: const Text(
              'Endereço do tomador (opcional)',
              style: TextStyle(
                color: AppCores.textoPrincipal,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            children: [
              _Linha(
                pesos: const [1, 3, 1],
                filhos: [
                  NfseCampo(
                    rotulo: 'CEP',
                    controller: _cep,
                    dica: '00000-000',
                    teclado: TextInputType.number,
                    formatadores: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9-]')),
                      LengthLimitingTextInputFormatter(9),
                    ],
                  ),
                  NfseCampo(
                    rotulo: 'Logradouro',
                    controller: _logradouro,
                    capitalizacao: TextCapitalization.words,
                  ),
                  NfseCampo(rotulo: 'Número', controller: _numero),
                ],
              ),
              const SizedBox(height: 14),
              _Linha(
                pesos: const [2, 2],
                filhos: [
                  NfseCampo(rotulo: 'Complemento', controller: _complemento),
                  NfseCampo(
                    rotulo: 'Bairro',
                    controller: _bairro,
                    capitalizacao: TextCapitalization.words,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Linha(
                pesos: const [3, 1],
                filhos: [
                  NfseCampo(
                    rotulo: 'Cidade',
                    controller: _cidade,
                    capitalizacao: TextCapitalization.words,
                  ),
                  NfseCampo(
                    rotulo: 'UF',
                    controller: _uf,
                    capitalizacao: TextCapitalization.characters,
                    formatadores: [LengthLimitingTextInputFormatter(2)],
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // PASSO 2 · SERVIÇO
  // ----------------------------------------------------------

  Future<void> _escolherCompetencia() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _competencia,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (d != null) {
      setState(() {
        _competencia = d;
        _competenciaTxt.text = NfseFmt.data(d);
      });

      _mudou();
    }
  }

  Widget _passoServico() {
    final cfg = widget.controller.configAtual;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NfseCampo(
          rotulo: 'Descrição do serviço',
          obrigatorio: true,
          controller: _descricao,
          dica: 'Ex.: Manutenção corretiva em aparelho de ar-condicionado...',
          linhas: 5,
          capitalizacao: TextCapitalization.sentences,
        ),
        const SizedBox(height: 14),
        _Linha(
          pesos: const [2, 2],
          filhos: [
            NfseCampo(
              rotulo: 'Código do serviço (LC 116)',
              obrigatorio: true,
              controller: _codigo,
              dica: '14.01',
            ),
            NfseCampo(
              rotulo: 'Competência',
              controller: _competenciaTxt,
              leitura: true,
              icone: Icons.event_outlined,
              aoTocar: _escolherCompetencia,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppCores.superficie,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppCores.bordaEscura),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                color: AppCores.graficoAzul,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Local da prestação: '
                  '${cfg.municipio.isEmpty ? 'configure o município da empresa' : '${cfg.municipio}/${cfg.uf}'}'
                  '. O código do serviço vem da lista da LC 116/2003 '
                  '(ex.: 14.01 para manutenção e conserto de aparelhos).',
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // PASSO 3 · VALORES
  // ----------------------------------------------------------

  List<TextInputFormatter> get _soDinheiro => [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        LengthLimitingTextInputFormatter(14),
      ];

  Widget _passoValores() {
    final t = _totais;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Linha(
          pesos: const [2, 2, 2],
          filhos: [
            NfseCampo(
              rotulo: 'Valor do serviço (R\$)',
              obrigatorio: true,
              controller: _valor,
              dica: '0,00',
              teclado: const TextInputType.numberWithOptions(decimal: true),
              formatadores: _soDinheiro,
              aoMudar: (_) => setState(() {}),
            ),
            NfseCampo(
              rotulo: 'Desconto (R\$)',
              controller: _desconto,
              dica: '0,00',
              teclado: const TextInputType.numberWithOptions(decimal: true),
              formatadores: _soDinheiro,
              aoMudar: (_) => setState(() {}),
            ),
            NfseCampo(
              rotulo: 'Deduções (R\$)',
              controller: _deducoes,
              dica: '0,00',
              teclado: const TextInputType.numberWithOptions(decimal: true),
              formatadores: _soDinheiro,
              aoMudar: (_) => setState(() {}),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _Linha(
          pesos: const [2, 3],
          filhos: [
            NfseCampo(
              rotulo: 'Alíquota do ISS (%)',
              controller: _aliquota,
              dica: '2,00',
              teclado: const TextInputType.numberWithOptions(decimal: true),
              formatadores: _soDinheiro,
              aoMudar: (_) => setState(() {}),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 22),
              child: SwitchListTile(
                value: _issRetido,
                onChanged: (v) {
                  setState(() => _issRetido = v);
                  _mudou();
                },
                activeThumbColor: kNfseVerde,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppCores.bordaEscura),
                ),
                tileColor: AppCores.superficie,
                title: const Text(
                  'ISS retido pelo tomador',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text(
                  'O cliente recolhe o imposto e o valor líquido diminui.',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: kNfseVerde.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: kNfseVerde.withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              _linhaResumo('Valor do serviço', NfseFmt.moeda(_vServicos)),
              if (_vDesconto > 0)
                _linhaResumo('(−) Desconto', NfseFmt.moeda(_vDesconto)),
              if (_vDeducoes > 0)
                _linhaResumo('(−) Deduções', NfseFmt.moeda(_vDeducoes)),
              _linhaResumo('Base de cálculo', NfseFmt.moeda(t.baseCalculo)),
              _linhaResumo(
                'ISS (${NfseFmt.numeroTexto(_vAliquota)}%)'
                '${_issRetido ? ' · retido' : ''}',
                NfseFmt.moeda(t.iss),
              ),
              const Divider(color: AppCores.bordaEscura),
              _linhaResumo(
                'Valor líquido',
                NfseFmt.moeda(t.liquido),
                destaque: true,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _linhaResumo(String rotulo, String valor, {bool destaque = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              rotulo,
              style: TextStyle(
                color: destaque
                    ? AppCores.textoBranco
                    : AppCores.textoSecundario,
                fontWeight: destaque ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            valor,
            style: TextStyle(
              color: destaque ? kNfseVerde : AppCores.textoBranco,
              fontSize: destaque ? 20 : 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------
  // PASSO 4 · REVISÃO
  // ----------------------------------------------------------

  Widget _bloco(String titulo, IconData icone, List<Widget> filhos) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, size: 18, color: kNfseVerde),
              const SizedBox(width: 8),
              Text(
                titulo,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...filhos,
        ],
      ),
    );
  }

  Widget _passoRevisao() {
    final cfg = widget.controller.configAtual;
    final t = _totais;
    final n = _nota(NfseStatus.rascunho);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!cfg.emissorConectado)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppCores.alerta.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppCores.alerta.withValues(alpha: 0.4)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded,
                    color: AppCores.alerta, size: 18),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'O emissor automático ainda não está conectado. Ao '
                    'emitir, a nota fica "Pronta para emitir" e você a '
                    'emite no Emissor Nacional (gratuito) e registra o número aqui.',
                    style: TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        _bloco('Prestador', Icons.business_rounded, [
          NfseLinhaInfo('Empresa', cfg.razaoSocial),
          NfseLinhaInfo('CNPJ', NfseFmt.cpfCnpj(cfg.cnpj)),
          NfseLinhaInfo('Regime', cfg.rotuloRegime),
          NfseLinhaInfo(
            'Ambiente',
            cfg.ambiente == 'producao' ? 'Produção' : 'Homologação (teste)',
          ),
        ]),
        const SizedBox(height: 12),
        _bloco('Tomador (cliente)', Icons.person_outline_rounded, [
          NfseLinhaInfo('Nome', n.tomadorNome),
          NfseLinhaInfo(_tipo == 'pj' ? 'CNPJ' : 'CPF',
              NfseFmt.cpfCnpj(n.tomadorDocumento)),
          NfseLinhaInfo('E-mail', n.tomadorEmail),
          NfseLinhaInfo('Telefone', NfseFmt.telefone(n.tomadorTelefone)),
          NfseLinhaInfo('Endereço', n.enderecoTomador),
          NfseLinhaInfo('OS vinculada', _numeroOs ?? ''),
        ]),
        const SizedBox(height: 12),
        _bloco('Serviço', Icons.build_outlined, [
          NfseLinhaInfo('Descrição', n.descricaoServico),
          NfseLinhaInfo('Código (LC 116)', n.codigoServico),
          NfseLinhaInfo('Competência', NfseFmt.data(n.competencia)),
        ]),
        const SizedBox(height: 12),
        _bloco('Valores', Icons.payments_outlined, [
          NfseLinhaInfo('Serviço', NfseFmt.moeda(n.valorServicos)),
          if (n.valorDesconto > 0)
            NfseLinhaInfo('Desconto', NfseFmt.moeda(n.valorDesconto)),
          if (n.valorDeducoes > 0)
            NfseLinhaInfo('Deduções', NfseFmt.moeda(n.valorDeducoes)),
          NfseLinhaInfo(
            'ISS',
            '${NfseFmt.moeda(t.iss)} (${NfseFmt.numeroTexto(n.aliquotaIss)}%'
            '${n.issRetido ? ', retido' : ''})',
          ),
          NfseLinhaInfo('Valor líquido', NfseFmt.moeda(t.liquido),
              destaque: true),
        ]),
        const SizedBox(height: 14),
        NfseCampo(
          rotulo: 'Observações (opcional)',
          controller: _observacoes,
          linhas: 3,
          dica: 'Informações adicionais que irão na nota...',
          capitalizacao: TextCapitalization.sentences,
        ),
      ],
    );
  }
}

// ============================================================
// LINHA RESPONSIVA (lado a lado no desktop, empilhada no celular)
// ============================================================

class _Linha extends StatelessWidget {
  final List<Widget> filhos;
  final List<int> pesos;

  const _Linha({required this.filhos, required this.pesos});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < filhos.length; i++) ...[
                if (i > 0) const SizedBox(height: 14),
                filhos[i],
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < filhos.length; i++) ...[
              if (i > 0) const SizedBox(width: 16),
              Expanded(flex: pesos[i], child: filhos[i]),
            ],
          ],
        );
      },
    );
  }
}

// ============================================================
// ESCOLHER UMA OS PARA IMPORTAR
// ============================================================

class _DialogEscolherOs extends StatefulWidget {
  final NfseController controller;

  const _DialogEscolherOs({required this.controller});

  @override
  State<_DialogEscolherOs> createState() => _DialogEscolherOsState();
}

class _DialogEscolherOsState extends State<_DialogEscolherOs> {
  final _busca = TextEditingController();
  List<Map<String, dynamic>> _lista = [];
  bool _carregando = true;
  String? _erro;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _carregar('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _busca.dispose();
    super.dispose();
  }

  Future<void> _carregar(String termo) async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final r = await widget.controller.repositorio.buscarOs(termo);

      if (!mounted) return;

      setState(() => _lista = r);
    } catch (e) {
      if (mounted) setState(() => _erro = widget.controller.mensagemDe(e));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  String _t(dynamic v) {
    final s = (v ?? '').toString().trim();

    return s == 'null' ? '' : s;
  }

  @override
  Widget build(BuildContext context) {
    final tela = MediaQuery.of(context).size;

    return AlertDialog(
      backgroundColor: AppCores.cardEscuro,
      title: const Text(
        'Importar de uma OS',
        style: TextStyle(
          color: AppCores.textoBranco,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: SizedBox(
        width: (tela.width - 80).clamp(260.0, 560.0),
        height: (tela.height * 0.6).clamp(280.0, 460.0),
        child: Column(
          children: [
            TextField(
              controller: _busca,
              style: const TextStyle(color: AppCores.textoBranco),
              decoration: nfseDecoracao(
                dica: 'Buscar por número da OS ou nome do cliente',
                icone: Icons.search_rounded,
              ),
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(
                  const Duration(milliseconds: 400),
                  () => _carregar(v),
                );
              },
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _carregando
                  ? const Center(child: CircularProgressIndicator())
                  : _erro != null
                      ? Center(
                          child: Text(
                            _erro!,
                            style: const TextStyle(color: AppCores.despesa),
                          ),
                        )
                      : _lista.isEmpty
                          ? const Center(
                              child: Text(
                                'Nenhuma OS encontrada.',
                                style: TextStyle(
                                  color: AppCores.textoSecundario,
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: _lista.length,
                              separatorBuilder: (_, _) => const Divider(
                                color: AppCores.bordaEscura,
                                height: 1,
                              ),
                              itemBuilder: (context, i) {
                                final os = _lista[i];

                                final nome = _t(os['nome_segurado']).isNotEmpty
                                    ? _t(os['nome_segurado'])
                                    : _t(os['cliente']);

                                return ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(
                                    Icons.assignment_outlined,
                                    color: kNfseVerde,
                                  ),
                                  title: Text(
                                    'OS ${_t(os['numero_os'])}',
                                    style: const TextStyle(
                                      color: AppCores.textoBranco,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    [nome, _t(os['status'])]
                                        .where((e) => e.isNotEmpty)
                                        .join(' · '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppCores.textoSecundario,
                                      fontSize: 12,
                                    ),
                                  ),
                                  onTap: () => Navigator.pop(context, os),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}
