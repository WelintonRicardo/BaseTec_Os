// lib/funcionalidades/nfse/apresentacao/widgets/nfse_wizard_seguradora.dart
//
// Nota para seguradora: várias OS de um período, com mão de obra,
// deslocamento e/ou peças, vencimento do pagamento e salvamento automático.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/nfse_controller.dart';
import '../../dados/nfse_autosave.dart';
import '../../dados/nfse_modelos.dart';
import '../../dados/nfse_seguradora_modelos.dart';
import 'nfse_portal.dart';
import 'nfse_widgets.dart';

class NfseWizardSeguradora extends StatefulWidget {
  final NfseController controller;
  final NfseNota? inicial;
  final String? idEdicao;
  final VoidCallback aoConcluir;
  final VoidCallback aoCancelar;
  final VoidCallback aoAbrirConfig;

  const NfseWizardSeguradora({
    super.key,
    required this.controller,
    required this.aoConcluir,
    required this.aoCancelar,
    required this.aoAbrirConfig,
    this.inicial,
    this.idEdicao,
  });

  @override
  State<NfseWizardSeguradora> createState() => _NfseWizardSeguradoraState();
}

class _NfseWizardSeguradoraState extends State<NfseWizardSeguradora> {
  static const _titulos = [
    'Seguradora e Período',
    'Escolher OS',
    'Valores e Pagamento',
    'Revisão e Emissão',
  ];

  late final NfseAutosave _auto;

  int _passo = 0;
  bool _salvando = false;
  bool _pronto = false;
  String? _erro;

  // Rascunho encontrado ao abrir
  Map<String, dynamic>? _rascunho;

  // ---- passo 1
  final _seguradora = TextEditingController();
  List<String> _todasSeguradoras = [];

  // Seguradoras das OS que entram no lote (vazio = todas do período).
  final Set<String> _filtro = {};
  DateTime _inicio = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _fim = DateTime.now();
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
  bool _nomeEditado = false;

  // ---- passo 2
  List<OsFaturavel> _lista = [];
  final Map<int, EscolhaOs> _escolhas = {};
  final List<String> _numerosExtras = [];
  final _numeroOs = TextEditingController();
  bool _soConcluidas = false;
  bool _incMao = true;
  bool _incDesl = true;
  bool _incPecas = true;
  bool _carregandoOs = false;
  String? _erroOs;

  // ---- passo 3
  final _descricao = TextEditingController();
  bool _descEditada = false;
  final _codigo = TextEditingController();
  final _aliquota = TextEditingController();
  bool _issRetido = false;
  DateTime _competencia = DateTime.now();
  DateTime? _vencimento;
  final _vencTxt = TextEditingController();
  final _compTxt = TextEditingController();
  final _inicioTxt = TextEditingController();
  final _fimTxt = TextEditingController();

  // ---- passo 4
  final _observacoes = TextEditingController();

  bool get _editando => widget.idEdicao != null;

  List<TextEditingController> get _todos => [
        _seguradora,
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
        _aliquota,
        _observacoes,
      ];

  @override
  void initState() {
    super.initState();

    _auto = NfseAutosave(
      repositorio: widget.controller.repositorio,
      chave: _editando ? 'seguradora:${widget.idEdicao}' : 'seguradora:novo',
    );

    final cfg = widget.controller.configAtual;
    final n = widget.inicial;

    _codigo.text = cfg.codigoServico;
    _aliquota.text = NfseFmt.numeroTexto(cfg.aliquotaIss);
    _issRetido = cfg.issRetidoPadrao;

    if (n != null) {
      _seguradora.text = n.seguradoraNome;
      _nome.text = n.tomadorNome;
      _nomeEditado = n.tomadorNome.isNotEmpty;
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
      _descricao.text = n.descricaoServico;
      _descEditada = n.descricaoServico.isNotEmpty;
      _codigo.text = n.codigoServico;
      _aliquota.text = NfseFmt.numeroTexto(n.aliquotaIss);
      _issRetido = n.issRetido;
      _competencia = n.competencia;
      _vencimento = n.vencimento;
      _observacoes.text = n.observacoes;

      if (n.periodoInicio != null) _inicio = n.periodoInicio!;
      if (n.periodoFim != null) _fim = n.periodoFim!;
    }

    _sincronizarDatas();

    _iniciar();
  }

  Future<void> _iniciar() async {
    try {
      _todasSeguradoras =
          await widget.controller.repositorio.listarSeguradoras();
    } catch (_) {}

    // Edição: traz as OS e as partes já gravadas na nota.
    if (_editando) {
      try {
        final itens =
            await widget.controller.repositorio.itensDaNota(widget.idEdicao!);

        _escolhas
          ..clear()
          ..addAll(itens);
      } catch (_) {}
    }

    final r = await _auto.carregar();

    if (!mounted) return;

    setState(() {
      _rascunho = r;
      _pronto = true;
    });

    for (final c in _todos) {
      c.addListener(_mudou);
    }
  }

  @override
  void dispose() {
    for (final c in _todos) {
      c.removeListener(_mudou);
    }

    _auto.descarregar();
    _auto.fechar();

    for (final c in [..._todos, _numeroOs, _vencTxt, _compTxt, _inicioTxt, _fimTxt]) {
      c.dispose();
    }

    super.dispose();
  }

  // ----------------------------------------------------------
  // SALVAMENTO AUTOMÁTICO
  // ----------------------------------------------------------

  void _mudou() {
    if (!_pronto) return;

    // O nome do tomador acompanha a seguradora enquanto não for editado.
    if (!_nomeEditado && _nome.text != _seguradora.text) {
      _nome.removeListener(_mudou);
      _nome.text = _seguradora.text;
      _nome.addListener(_mudou);
    }

    _auto.agendar(_empacotar());
  }

  Map<String, dynamic> _empacotar() {
    return {
      'passo': _passo,
      'seguradora': _seguradora.text,
      'filtro': _filtro.toList(),
      'inicio': NfseFmt.dataIso(_inicio),
      'fim': NfseFmt.dataIso(_fim),
      'nome': _nome.text,
      'nome_editado': _nomeEditado,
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
      'desc_editada': _descEditada,
      'codigo': _codigo.text,
      'aliquota': _aliquota.text,
      'iss_retido': _issRetido,
      'competencia': NfseFmt.dataIso(_competencia),
      'vencimento': _vencimento == null ? null : NfseFmt.dataIso(_vencimento!),
      'observacoes': _observacoes.text,
      'so_concluidas': _soConcluidas,
      'inc_mao': _incMao,
      'inc_desl': _incDesl,
      'inc_pecas': _incPecas,
      'numeros_extras': _numerosExtras,
      'escolhas': {
        for (final e in _escolhas.entries)
          if (!e.value.vazia) '${e.key}': e.value.toMap(e.key),
      },
    };
  }

  Future<void> _restaurar(Map<String, dynamic> d) async {
    DateTime? dt(dynamic v) => DateTime.tryParse('${v ?? ''}');

    String s(String k) => (d[k] ?? '').toString();

    setState(() {
      _seguradora.text = s('seguradora');
      _filtro
        ..clear()
        ..addAll(((d['filtro'] as List?) ?? const []).map((e) => '$e'));
      _nome.text = s('nome');
      _nomeEditado = d['nome_editado'] == true;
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
      _descEditada = d['desc_editada'] == true;
      _codigo.text = s('codigo');
      _aliquota.text = s('aliquota');
      _issRetido = d['iss_retido'] == true;
      _observacoes.text = s('observacoes');
      _soConcluidas = d['so_concluidas'] == true;
      _incMao = d['inc_mao'] != false;
      _incDesl = d['inc_desl'] != false;
      _incPecas = d['inc_pecas'] != false;

      _inicio = dt(d['inicio']) ?? _inicio;
      _fim = dt(d['fim']) ?? _fim;
      _competencia = dt(d['competencia']) ?? _competencia;
      _vencimento = dt(d['vencimento']);

      _numerosExtras
        ..clear()
        ..addAll(((d['numeros_extras'] as List?) ?? []).map((e) => '$e'));

      _escolhas.clear();

      final esc = d['escolhas'];

      if (esc is Map) {
        for (final e in esc.entries) {
          final id = int.tryParse('${e.key}');

          if (id != null && e.value is Map) {
            _escolhas[id] =
                EscolhaOs.fromMap(Map<String, dynamic>.from(e.value as Map));
          }
        }
      }

      _rascunho = null;
      _sincronizarDatas();
    });

    final passo = (d['passo'] as num?)?.toInt() ?? 0;

    if (passo >= 1) {
      await _buscarOs(manterEscolhas: true);
    }

    if (mounted) {
      setState(() => _passo = passo.clamp(0, 3));
      _mudou();
    }
  }

  Future<void> _descartarRascunho() async {
    await _auto.limpar(encerrar: false);

    if (mounted) setState(() => _rascunho = null);
  }

  // ----------------------------------------------------------
  // DATAS
  // ----------------------------------------------------------

  void _sincronizarDatas() {
    _vencTxt.text = _vencimento == null ? '' : NfseFmt.data(_vencimento);
    _compTxt.text = NfseFmt.data(_competencia);
    _inicioTxt.text = NfseFmt.data(_inicio);
    _fimTxt.text = NfseFmt.data(_fim);
  }

  Future<DateTime?> _escolherData(
    DateTime atual, {
    DateTime? primeira,
    DateTime? ultima,
  }) {
    return showDatePicker(
      context: context,
      initialDate: atual,
      firstDate: primeira ?? DateTime(2020),
      lastDate: ultima ?? DateTime(2100),
    );
  }

  Future<void> _escolherInicio() async {
    final d = await _escolherData(_inicio);

    if (d != null) {
      setState(() {
        _inicio = d;
        if (_fim.isBefore(d)) _fim = d;
        _sincronizarDatas();
      });
      _mudou();
    }
  }

  Future<void> _escolherFim() async {
    final d = await _escolherData(_fim);

    if (d != null) {
      setState(() {
        _fim = d;
        if (_inicio.isAfter(d)) _inicio = d;
        _sincronizarDatas();
      });
      _mudou();
    }
  }

  Future<void> _escolherVencimento() async {
    final d = await _escolherData(
      _vencimento ?? DateTime.now().add(const Duration(days: 30)),
      primeira: DateTime.now().subtract(const Duration(days: 365)),
    );

    if (d != null) _definirVencimento(d);
  }

  void _definirVencimento(DateTime d) {
    setState(() {
      _vencimento = d;
      _sincronizarDatas();
    });
    _mudou();
  }

  // ----------------------------------------------------------
  // OS
  // ----------------------------------------------------------

  Future<void> _buscarOs({bool manterEscolhas = false}) async {
    setState(() {
      _carregandoOs = true;
      _erroOs = null;
    });

    try {
      final r = await widget.controller.repositorio.osParaFaturar(
        inicio: _inicio,
        fim: _fim,
        seguradoras: _filtro.toList(),
        numeros: _numerosExtras.isEmpty ? null : _numerosExtras,
        notaId: widget.idEdicao,
      );

      if (!mounted) return;

      setState(() {
        _lista = r;

        final ids = r.map((e) => e.id).toSet();

        // Mantém só escolhas de OS que continuam na lista.
        _escolhas.removeWhere((id, _) => !ids.contains(id));

        if (!manterEscolhas) {
          for (final o in r) {
            if (_escolhas.containsKey(o.id)) continue;

            final extra = _numerosExtras.contains(o.numeroOs) ||
                _numerosExtras.contains(o.numeroAssistencia);

            // Qualquer situação entra no lote (concluída, aguardando peça,
            // cliente ausente...), menos OS cancelada.
            final cancelada = o.status.toLowerCase().contains('cancel');

            if ((!cancelada || extra) && o.algoLivre) {
              _escolhas[o.id] = _padrao(o);
            }
          }
        }
      });

      _mudou();
    } catch (e) {
      if (mounted) {
        setState(() => _erroOs = widget.controller.mensagemDe(e));
      }
    } finally {
      if (mounted) setState(() => _carregandoOs = false);
    }
  }

  EscolhaOs _padrao(OsFaturavel o) => EscolhaOs(
        maoObra: _incMao && o.maoObraLivre,
        deslocamento: _incDesl && o.deslocamentoLivre,
        pecas: _incPecas && o.pecasLivre,
      );

  Future<void> _adicionarPorNumero() async {
    final partes = _numeroOs.text
        .split(RegExp(r'[,;\s]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);

    if (partes.isEmpty) return;

    setState(() {
      for (final p in partes) {
        if (!_numerosExtras.contains(p)) _numerosExtras.add(p);
      }

      _numeroOs.clear();
    });

    await _buscarOs();

    final faltando = _numerosExtras
        .where((n) =>
            !_lista.any((o) => o.numeroOs == n || o.numeroAssistencia == n))
        .toList();

    if (faltando.isNotEmpty && mounted) {
      nfseAviso(
        context,
        'Não encontrei: ${faltando.join(', ')}.',
        erro: true,
      );

      setState(() => _numerosExtras.removeWhere(faltando.contains));
    }
  }

  void _alternarOs(OsFaturavel o) {
    setState(() {
      final atual = _escolhas[o.id];

      if (atual != null && !atual.vazia) {
        _escolhas.remove(o.id);
      } else {
        _escolhas[o.id] = _padrao(o);
      }
    });

    _mudou();
  }

  void _alternarParte(OsFaturavel o, String parte) {
    setState(() {
      final e = _escolhas.putIfAbsent(o.id, () => EscolhaOs());

      if (parte == 'mao') e.maoObra = !e.maoObra;
      if (parte == 'desl') e.deslocamento = !e.deslocamento;
      if (parte == 'pecas') e.pecas = !e.pecas;

      if (e.vazia) _escolhas.remove(o.id);
    });

    _mudou();
  }

  void _marcarTodas(bool marcar) {
    setState(() {
      for (final o in _visiveis) {
        if (marcar && o.algoLivre) {
          _escolhas[o.id] = _padrao(o);
        } else {
          _escolhas.remove(o.id);
        }
      }
    });

    _mudou();
  }

  /// Aplica o interruptor geral (mão de obra/deslocamento/peças) a todas as
  /// OS já marcadas.
  void _aplicarGerais() {
    setState(() {
      for (final o in _lista) {
        final e = _escolhas[o.id];

        if (e == null || e.vazia) continue;

        e.maoObra = _incMao && o.maoObraLivre;
        e.deslocamento = _incDesl && o.deslocamentoLivre;
        e.pecas = _incPecas && o.pecasLivre;

        if (e.vazia) _escolhas.remove(o.id);
      }
    });

    _mudou();
  }

  List<OsFaturavel> get _visiveis => _soConcluidas
      ? _lista
          .where((o) =>
              o.concluida ||
              _numerosExtras.contains(o.numeroOs) ||
              _numerosExtras.contains(o.numeroAssistencia) ||
              (_escolhas[o.id]?.vazia == false))
          .toList()
      : _lista;

  List<OsFaturavel> get _marcadas => _lista
      .where((o) => _escolhas[o.id] != null && !_escolhas[o.id]!.vazia)
      .toList();

  double get _total {
    var t = 0.0;

    for (final o in _marcadas) {
      t += _escolhas[o.id]!.valorDe(o);
    }

    return t;
  }

  double get _vAliquota => NfseFmt.numero(_aliquota.text) ?? 0;

  NfseTotais get _totais => NfseTotais.calcular(
        valorServicos: _total,
        aliquotaIss: _vAliquota,
        issRetido: _issRetido,
      );

  // ----------------------------------------------------------
  // DESCRIÇÃO AUTOMÁTICA
  // ----------------------------------------------------------

  String _gerarDescricao() {
    final os = _marcadas.map((o) => o.rotulo).where((e) => e.isNotEmpty).toList();

    final partes = <String>[];

    if (_marcadas.any((o) => _escolhas[o.id]!.maoObra)) partes.add('mão de obra');
    if (_marcadas.any((o) => _escolhas[o.id]!.deslocamento)) {
      partes.add('deslocamento');
    }
    if (_marcadas.any((o) => _escolhas[o.id]!.pecas)) partes.add('peças');

    final lista = partes.isEmpty
        ? 'serviços'
        : partes.length == 1
            ? partes.first
            : '${partes.sublist(0, partes.length - 1).join(', ')} e ${partes.last}';

    final seg = _seguradora.text.trim().isEmpty
        ? 'segurado(s)'
        : 'segurados atendidos por ${_seguradora.text.trim()}';

    return 'Serviços de assistência técnica prestados a $seg no período de '
        '${NfseFmt.data(_inicio)} a ${NfseFmt.data(_fim)}, referentes às OS: '
        '${os.join(', ')} ($lista).';
  }

  // ----------------------------------------------------------
  // VALIDAÇÃO E NAVEGAÇÃO
  // ----------------------------------------------------------

  String? _validar(int passo) {
    switch (passo) {
      case 0:
        if (_seguradora.text.trim().isEmpty) {
          return 'Informe o nome de quem recebe a nota.';
        }

        if (_nome.text.trim().isEmpty) {
          return 'Informe o nome/razão social que vai na nota.';
        }

        final doc = NfseFmt.digitos(_documento.text);

        if (doc.isEmpty || !NfseValidar.cnpj(doc)) {
          return 'Informe o CNPJ válido de quem recebe a nota.';
        }

        if (_email.text.trim().isNotEmpty && !NfseValidar.email(_email.text)) {
          return 'O e-mail informado não parece válido.';
        }

        if (_uf.text.trim().isNotEmpty && _uf.text.trim().length != 2) {
          return 'A UF deve ter 2 letras (ex.: SP).';
        }

        if (_fim.isBefore(_inicio)) {
          return 'A data final não pode ser antes da inicial.';
        }

        return null;

      case 1:
        if (_marcadas.isEmpty || _total <= 0) {
          return 'Marque ao menos uma OS com valor para faturar.';
        }

        return null;

      case 2:
        if (_descricao.text.trim().isEmpty) {
          return 'Descreva o serviço (use "Gerar descrição").';
        }

        if (_codigo.text.trim().isEmpty) {
          return 'Informe o código do serviço (LC 116).';
        }

        if (_vAliquota < 0 || _vAliquota > 5) {
          return 'A alíquota do ISS deve ficar entre 0% e 5%.';
        }

        if (_vencimento == null) {
          return 'Informe a data de vencimento do pagamento.';
        }

        return null;
    }

    return null;
  }

  Future<void> _proximo() async {
    final erro = _validar(_passo);

    if (erro != null) {
      setState(() => _erro = erro);
      return;
    }

    final novo = _passo + 1;

    setState(() {
      _erro = null;
      _passo = novo;
    });

    if (novo == 1) await _buscarOs(manterEscolhas: _escolhas.isNotEmpty);

    if (novo == 2 && !_descEditada) {
      setState(() => _descricao.text = _gerarDescricao());
    }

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
  // SALVAR / EMITIR
  // ----------------------------------------------------------

  Map<String, dynamic> _mapaNota(String status) {
    return {
      'status': status,
      'seguradora_nome': _seguradora.text.trim(),
      'periodo_inicio': NfseFmt.dataIso(_inicio),
      'periodo_fim': NfseFmt.dataIso(_fim),
      'vencimento': _vencimento == null ? null : NfseFmt.dataIso(_vencimento!),
      'tomador_nome': _nome.text.trim(),
      'tomador_tipo': 'pj',
      'tomador_documento': NfseFmt.digitos(_documento.text),
      'tomador_email': _email.text.trim(),
      'tomador_telefone': NfseFmt.digitos(_telefone.text),
      'tomador_cep': NfseFmt.digitos(_cep.text),
      'tomador_logradouro': _logradouro.text.trim(),
      'tomador_numero': _numero.text.trim(),
      'tomador_complemento': _complemento.text.trim(),
      'tomador_bairro': _bairro.text.trim(),
      'tomador_cidade': _cidade.text.trim(),
      'tomador_uf': _uf.text.trim().toUpperCase(),
      'descricao_servico': _descricao.text.trim(),
      'codigo_servico': _codigo.text.trim(),
      'valor_desconto': 0,
      'valor_deducoes': 0,
      'aliquota_iss': _vAliquota,
      'iss_retido': _issRetido,
      'competencia': NfseFmt.dataIso(_competencia),
      'observacoes': _observacoes.text.trim(),
    };
  }

  Future<void> _salvar({required bool emitir}) async {
    for (var i = 0; i < 3; i++) {
      final erro = _validar(i);

      if (erro != null) {
        setState(() {
          _passo = i;
          _erro = erro;
        });
        return;
      }
    }

    if (emitir && !widget.controller.configCompleta) {
      await _avisarConfig();
      return;
    }

    setState(() {
      _salvando = true;
      _erro = null;
    });

    try {
      final salva = await widget.controller.salvarSeguradora(
        id: widget.idEdicao,
        nota: _mapaNota(emitir ? 'pronta' : 'rascunho'),
        itens: [
          for (final o in _marcadas) _escolhas[o.id]!.toMap(o.id),
        ],
      );

      await _auto.limpar();

      if (!mounted) return;

      if (emitir) {
        await _explicar(salva);
      } else {
        nfseAviso(context, 'Rascunho salvo.');
      }

      if (mounted) widget.aoConcluir();
    } catch (e) {
      if (mounted) setState(() => _erro = widget.controller.mensagemDe(e));
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _avisarConfig() async {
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
        content: Text(
          'Para emitir, complete: ${pendencias.join(', ')}.\n\n'
          'Você também pode salvar como rascunho e emitir depois.',
          style: const TextStyle(color: AppCores.textoSecundario, height: 1.4),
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

  Future<void> _explicar(NfseNota nota) async {
    final venc = nota.vencimento;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: Text(
          'Nota ${nota.rotuloNumero} pronta para emitir',
          style: const TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          'Emita no Emissor Nacional (gratuito) e depois registre a emissão '
          'em "Minhas Notas". Nesse momento, ${NfseFmt.moeda(nota.valorLiquido)} '
          'passa a constar no fluxo de caixa'
          '${venc == null ? '' : ' em ${NfseFmt.data(venc)}'}, '
          'e esse valor deixa de contar duas vezes nas OS.',
          style: const TextStyle(color: AppCores.textoSecundario, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Depois'),
          ),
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
            icone: Icons.apartment_rounded,
            titulo: _editando
                ? 'Editar nota de seguradora'
                : 'Nota para seguradora',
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
          if (_rascunho != null) ...[
            const SizedBox(height: 14),
            _bannerRascunho(),
          ],
          const SizedBox(height: 18),
          _indicador(),
          const SizedBox(height: 20),
          if (!_pronto)
            const Center(child: CircularProgressIndicator())
          else
            _conteudo(),
          if (_erro != null) ...[
            const SizedBox(height: 14),
            _caixaErro(_erro!),
          ],
          const SizedBox(height: 20),
          _botoes(),
        ],
      ),
    );
  }

  Widget _caixaErro(String texto) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.despesa.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.despesa.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded,
              color: AppCores.despesa, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(color: AppCores.textoBranco),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bannerRascunho() {
    final r = _rascunho!;
    final quando = NfseAutosave.quando(r);

    final hora = quando == null
        ? ''
        : ' (salvo em ${NfseFmt.data(quando)} às '
            '${quando.hour.toString().padLeft(2, '0')}:'
            '${quando.minute.toString().padLeft(2, '0')})';

    return Container(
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

  Widget _indicador() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _titulos.length; i++)
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 2,
                        color: i == 0
                            ? Colors.transparent
                            : (i <= _passo ? kNfseVerde : AppCores.bordaEscura),
                      ),
                    ),
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i <= _passo
                            ? kNfseVerdeEscuro
                            : AppCores.superficie,
                        border: Border.all(
                          color:
                              i <= _passo ? kNfseVerde : AppCores.bordaEscura,
                        ),
                      ),
                      child: i < _passo
                          ? const Icon(Icons.check_rounded,
                              color: Colors.white, size: 18)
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
                    Expanded(
                      child: Container(
                        height: 2,
                        color: i == _titulos.length - 1
                            ? Colors.transparent
                            : (i < _passo ? kNfseVerde : AppCores.bordaEscura),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _titulos[i],
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: TextStyle(
                    color: i == _passo ? kNfseVerde : AppCores.textoSecundario,
                    fontSize: 11.5,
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

  Widget _conteudo() {
    switch (_passo) {
      case 0:
        return _passoSeguradora();
      case 1:
        return _passoOs();
      case 2:
        return _passoValores();
      default:
        return _passoRevisao();
    }
  }

  Widget _botoes() {
    final voltar = NfseBotao(
      texto: _passo == 0 ? 'Cancelar' : 'Voltar',
      icone: _passo == 0 ? null : Icons.arrow_back_rounded,
      primario: false,
      aoPressionar: _salvando ? null : _voltar,
    );

    if (_passo < 3) {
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
          texto: 'Emitir NFS-e',
          icone: Icons.send_rounded,
          carregando: _salvando,
          aoPressionar: () => _salvar(emitir: true),
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // PASSO 1 · SEGURADORA E PERÍODO
  // ----------------------------------------------------------

  Widget _linha(List<Widget> filhos, List<int> pesos) {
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

  Widget _passoSeguradora() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NfseCampo(
          rotulo: 'Quem recebe a nota (seguradora ou administradora)',
          obrigatorio: true,
          controller: _seguradora,
          dica: 'Ex.: Porto Assist',
          icone: Icons.apartment_rounded,
          capitalizacao: TextCapitalization.words,
          aoMudar: (_) => setState(() {}),
        ),
        const SizedBox(height: 6),
        const Text(
          'Uma administradora pode cuidar de várias seguradoras: a nota é '
          'emitida para ela e leva as OS de todas as seguradoras marcadas.',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 12),
        ),
        const SizedBox(height: 16),
        const Text(
          'Seguradoras das OS neste lote',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (_todasSeguradoras.isEmpty)
          const Text(
            'Nenhuma seguradora encontrada nas suas OS ainda.',
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 12.5),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final n in _todasSeguradoras)
                FilterChip(
                  label: Text(n),
                  selected: _filtro.contains(n),
                  onSelected: (v) {
                    setState(() => v ? _filtro.add(n) : _filtro.remove(n));
                    _mudou();
                  },
                  backgroundColor: AppCores.superficie,
                  selectedColor: kNfseVerde.withValues(alpha: 0.25),
                  checkmarkColor: kNfseVerde,
                  side: BorderSide(
                    color: _filtro.contains(n)
                        ? kNfseVerde
                        : AppCores.bordaEscura,
                  ),
                  labelStyle: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 12.5,
                  ),
                ),
            ],
          ),
        const SizedBox(height: 6),
        Text(
          _filtro.isEmpty
              ? 'Nenhuma marcada: entram as OS de todas as seguradoras do período.'
              : '${_filtro.length} marcada(s): só as OS dessas seguradoras aparecem.',
          style: const TextStyle(
            color: AppCores.textoSecundario,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 16),
        _linha([
          NfseCampo(
            rotulo: 'Do dia',
            controller: _inicioTxt,
            leitura: true,
            icone: Icons.event_outlined,
            aoTocar: _escolherInicio,
          ),
          NfseCampo(
            rotulo: 'Até o dia',
            controller: _fimTxt,
            leitura: true,
            icone: Icons.event_outlined,
            aoTocar: _escolherFim,
          ),
        ], const [1, 1]),
        const SizedBox(height: 6),
        const Text(
          'As OS entram pela data agendada do atendimento.',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 12),
        ),
        const SizedBox(height: 18),
        const Divider(color: AppCores.bordaEscura, height: 1),
        const SizedBox(height: 16),
        const Text(
          'Dados da seguradora na nota (tomador)',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        _linha([
          NfseCampo(
            rotulo: 'Razão social',
            obrigatorio: true,
            controller: _nome,
            aoMudar: (_) => _nomeEditado = true,
            capitalizacao: TextCapitalization.words,
          ),
          NfseCampo(
            rotulo: 'CNPJ',
            obrigatorio: true,
            controller: _documento,
            dica: '00.000.000/0000-00',
            teclado: TextInputType.number,
            formatadores: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9./-]')),
              LengthLimitingTextInputFormatter(18),
            ],
          ),
        ], const [3, 2]),
        const SizedBox(height: 14),
        _linha([
          NfseCampo(
            rotulo: 'E-mail para envio da nota',
            controller: _email,
            icone: Icons.mail_outline_rounded,
            teclado: TextInputType.emailAddress,
          ),
          NfseCampo(
            rotulo: 'Telefone',
            controller: _telefone,
            icone: Icons.phone_outlined,
            teclado: TextInputType.phone,
          ),
        ], const [3, 2]),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            iconColor: kNfseVerde,
            collapsedIconColor: AppCores.textoSecundario,
            title: const Text(
              'Endereço (opcional)',
              style: TextStyle(
                color: AppCores.textoPrincipal,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            children: [
              _linha([
                NfseCampo(
                  rotulo: 'CEP',
                  controller: _cep,
                  teclado: TextInputType.number,
                ),
                NfseCampo(rotulo: 'Logradouro', controller: _logradouro),
                NfseCampo(rotulo: 'Número', controller: _numero),
              ], const [1, 3, 1]),
              const SizedBox(height: 14),
              _linha([
                NfseCampo(rotulo: 'Complemento', controller: _complemento),
                NfseCampo(rotulo: 'Bairro', controller: _bairro),
              ], const [1, 1]),
              const SizedBox(height: 14),
              _linha([
                NfseCampo(rotulo: 'Cidade', controller: _cidade),
                NfseCampo(
                  rotulo: 'UF',
                  controller: _uf,
                  capitalizacao: TextCapitalization.characters,
                  formatadores: [LengthLimitingTextInputFormatter(2)],
                ),
              ], const [3, 1]),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------
  // PASSO 2 · ESCOLHER OS
  // ----------------------------------------------------------

  Widget _interruptor(String texto, bool valor, ValueChanged<bool> aoMudar) {
    return FilterChip(
      label: Text(texto),
      selected: valor,
      onSelected: aoMudar,
      selectedColor: kNfseVerde.withValues(alpha: 0.2),
      backgroundColor: AppCores.superficie,
      checkmarkColor: kNfseVerde,
      side: BorderSide(color: valor ? kNfseVerde : AppCores.bordaEscura),
      labelStyle: TextStyle(
        color: valor ? kNfseVerde : AppCores.textoPrincipal,
        fontWeight: FontWeight.w700,
        fontSize: 12.5,
      ),
    );
  }

  Widget _passoOs() {
    final visiveis = _visiveis;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_seguradora.text.trim()} · ${NfseFmt.data(_inicio)} a '
          '${NfseFmt.data(_fim)}',
          style: const TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'O que entra na nota (vale para as OS marcadas):',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _interruptor('Mão de obra', _incMao, (v) {
              setState(() => _incMao = v);
              _aplicarGerais();
            }),
            _interruptor('Deslocamento', _incDesl, (v) {
              setState(() => _incDesl = v);
              _aplicarGerais();
            }),
            _interruptor('Peças', _incPecas, (v) {
              setState(() => _incPecas = v);
              _aplicarGerais();
            }),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Em cada OS você ainda pode ajustar, por exemplo faturar só as '
          'peças de uma OS específica.',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 12),
        ),
        const SizedBox(height: 14),
        _linha([
          NfseCampo(
            rotulo: 'Adicionar OS pelo número',
            controller: _numeroOs,
            dica: 'Ex.: 71970944/1 (pode separar por vírgula)',
            icone: Icons.tag_rounded,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: NfseBotao(
              texto: 'Adicionar',
              icone: Icons.add_rounded,
              primario: false,
              aoPressionar: _adicionarPorNumero,
            ),
          ),
        ], const [4, 1]),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _interruptor('Só concluídas', _soConcluidas, (v) {
              setState(() => _soConcluidas = v);
              _mudou();
            }),
            TextButton.icon(
              onPressed: () => _marcarTodas(true),
              icon: const Icon(Icons.done_all_rounded, size: 18),
              label: const Text('Marcar todas'),
            ),
            TextButton.icon(
              onPressed: () => _marcarTodas(false),
              icon: const Icon(Icons.remove_done_rounded, size: 18),
              label: const Text('Limpar'),
            ),
            TextButton.icon(
              onPressed: _carregandoOs
                  ? null
                  : () => _buscarOs(manterEscolhas: true),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Atualizar lista'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_carregandoOs)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_erroOs != null)
          _caixaErro(_erroOs!)
        else if (visiveis.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                'Nenhuma OS encontrada neste período.\n'
                'Confira as seguradoras marcadas e as datas, ou adicione a OS '
                'pelo número.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppCores.textoSecundario, height: 1.4),
              ),
            ),
          )
        else
          for (final o in visiveis) _linhaOs(o),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: kNfseVerde.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: kNfseVerde.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_marcadas.length} OS marcada(s)',
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                NfseFmt.moeda(_total),
                style: const TextStyle(
                  color: kNfseVerde,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chipParte(
    OsFaturavel o,
    String parte,
    String rotulo,
    double valor,
    bool livre,
    bool marcado,
  ) {
    final disponivel = valor > 0 && livre;

    return FilterChip(
      label: Text(
        valor <= 0
            ? '$rotulo —'
            : !livre
                ? '$rotulo · já faturado'
                : '$rotulo ${NfseFmt.moeda(valor)}',
      ),
      selected: marcado && disponivel,
      onSelected: disponivel ? (_) => _alternarParte(o, parte) : null,
      selectedColor: kNfseVerde.withValues(alpha: 0.2),
      backgroundColor: AppCores.cardEscuro,
      checkmarkColor: kNfseVerde,
      side: BorderSide(
        color: marcado && disponivel ? kNfseVerde : AppCores.bordaEscura,
      ),
      labelStyle: TextStyle(
        color: !disponivel
            ? AppCores.textoCinza
            : marcado
                ? kNfseVerde
                : AppCores.textoPrincipal,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _linhaOs(OsFaturavel o) {
    final e = _escolhas[o.id];
    final marcada = e != null && !e.vazia;

    final detalhe = [
      if (o.nomeSegurado.isNotEmpty) o.nomeSegurado,
      if (o.dataAgendada != null) NfseFmt.data(o.dataAgendada),
      if (o.status.isNotEmpty) o.status,
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: marcada ? kNfseVerde.withValues(alpha: 0.06) : AppCores.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: marcada ? kNfseVerde.withValues(alpha: 0.5) : AppCores.bordaEscura,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: o.algoLivre ? () => _alternarOs(o) : null,
            child: Row(
              children: [
                Icon(
                  marcada
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  color: marcada ? kNfseVerde : AppCores.textoSecundario,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'OS ${o.rotulo}',
                        style: const TextStyle(
                          color: AppCores.textoBranco,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (detalhe.isNotEmpty)
                        Text(
                          detalhe,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppCores.textoSecundario,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  marcada ? NfseFmt.moeda(e.valorDe(o)) : '',
                  style: const TextStyle(
                    color: kNfseVerde,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _chipParte(o, 'mao', 'Mão de obra', o.maoObra, o.maoObraLivre,
                  e?.maoObra == true),
              _chipParte(o, 'desl', 'Deslocamento', o.deslocamento,
                  o.deslocamentoLivre, e?.deslocamento == true),
              _chipParte(
                  o, 'pecas', 'Peças', o.pecas, o.pecasLivre, e?.pecas == true),
            ],
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------
  // PASSO 3 · VALORES E PAGAMENTO
  // ----------------------------------------------------------

  Widget _passoValores() {
    final t = _totais;

    final dias = _vencimento == null
        ? null
        : DateTime(_vencimento!.year, _vencimento!.month, _vencimento!.day)
            .difference(DateTime(DateTime.now().year, DateTime.now().month,
                DateTime.now().day))
            .inDays;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NfseCampo(
          rotulo: 'Descrição do serviço',
          obrigatorio: true,
          controller: _descricao,
          linhas: 5,
          aoMudar: (_) => _descEditada = true,
          capitalizacao: TextCapitalization.sentences,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () {
              setState(() {
                _descEditada = false;
                _descricao.text = _gerarDescricao();
              });
            },
            icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
            label: const Text('Gerar descrição'),
          ),
        ),
        const SizedBox(height: 8),
        _linha([
          NfseCampo(
            rotulo: 'Código do serviço (LC 116)',
            obrigatorio: true,
            controller: _codigo,
          ),
          NfseCampo(
            rotulo: 'Competência',
            controller: _compTxt,
            leitura: true,
            icone: Icons.event_outlined,
            aoTocar: () async {
              final d = await _escolherData(_competencia);

              if (d != null) {
                setState(() {
                  _competencia = d;
                  _sincronizarDatas();
                });
                _mudou();
              }
            },
          ),
          NfseCampo(
            rotulo: 'Alíquota do ISS (%)',
            controller: _aliquota,
            teclado: const TextInputType.numberWithOptions(decimal: true),
            formatadores: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              LengthLimitingTextInputFormatter(6),
            ],
            aoMudar: (_) => setState(() {}),
          ),
        ], const [2, 2, 2]),
        const SizedBox(height: 10),
        SwitchListTile(
          value: _issRetido,
          onChanged: (v) {
            setState(() => _issRetido = v);
            _mudou();
          },
          activeThumbColor: kNfseVerde,
          tileColor: AppCores.superficie,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppCores.bordaEscura),
          ),
          title: const Text(
            'ISS retido pela seguradora',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: const Text(
            'Se a seguradora recolhe o ISS, ela paga o valor menos o imposto.',
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 12),
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Pagamento da seguradora',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        NfseCampo(
          rotulo: 'Data de vencimento (quando ela vai pagar)',
          obrigatorio: true,
          controller: _vencTxt,
          leitura: true,
          icone: Icons.event_available_outlined,
          aoTocar: _escolherVencimento,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final d in const [15, 30, 45, 60, 90])
              ActionChip(
                label: Text('Hoje + $d dias'),
                onPressed: () =>
                    _definirVencimento(DateTime.now().add(Duration(days: d))),
                backgroundColor: AppCores.superficie,
                side: const BorderSide(color: AppCores.bordaEscura),
                labelStyle: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 12.5,
                ),
              ),
          ],
        ),
        if (dias != null) ...[
          const SizedBox(height: 8),
          Text(
            dias >= 0
                ? 'Vence em $dias dia(s).'
                : 'Atenção: essa data já passou (${-dias} dia(s) atrás).',
            style: TextStyle(
              color: dias >= 0 ? AppCores.textoSecundario : AppCores.alerta,
              fontSize: 12.5,
            ),
          ),
        ],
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
              _linhaResumo('${_marcadas.length} OS · valor do serviço',
                  NfseFmt.moeda(_total)),
              _linhaResumo(
                'ISS (${NfseFmt.numeroTexto(_vAliquota)}%)'
                '${_issRetido ? ' · retido' : ''}',
                NfseFmt.moeda(t.iss),
              ),
              const Divider(color: AppCores.bordaEscura),
              _linhaResumo(
                _issRetido ? 'A receber da seguradora' : 'Valor da nota',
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
                color:
                    destaque ? AppCores.textoBranco : AppCores.textoSecundario,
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
    final t = _totais;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppCores.graficoAzul.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: AppCores.graficoAzul.withValues(alpha: 0.4)),
          ),
          child: Text(
            'Ao registrar a emissão desta nota, ${NfseFmt.moeda(t.liquido)} '
            'entra no fluxo de caixa em '
            '${_vencimento == null ? '—' : NfseFmt.data(_vencimento)} '
            'como recebimento pendente. O mesmo valor sai das OS marcadas, '
            'para não contar duas vezes.',
            style: const TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _bloco('Seguradora', Icons.apartment_rounded, [
          NfseLinhaInfo('Nome na nota', _nome.text),
          NfseLinhaInfo('CNPJ', NfseFmt.cpfCnpj(_documento.text)),
          NfseLinhaInfo('E-mail', _email.text),
          NfseLinhaInfo('Período',
              '${NfseFmt.data(_inicio)} a ${NfseFmt.data(_fim)}'),
        ]),
        const SizedBox(height: 12),
        _bloco('OS na nota (${_marcadas.length})', Icons.assignment_outlined, [
          for (final o in _marcadas)
            NfseLinhaInfo(
              'OS ${o.rotulo}',
              '${[
                if (_escolhas[o.id]!.maoObra) 'M.O.',
                if (_escolhas[o.id]!.deslocamento) 'Desl.',
                if (_escolhas[o.id]!.pecas) 'Peças',
              ].join(' + ')} · ${NfseFmt.moeda(_escolhas[o.id]!.valorDe(o))}',
            ),
        ]),
        const SizedBox(height: 12),
        _bloco('Serviço e valores', Icons.payments_outlined, [
          NfseLinhaInfo('Descrição', _descricao.text),
          NfseLinhaInfo('Código (LC 116)', _codigo.text),
          NfseLinhaInfo('Valor do serviço', NfseFmt.moeda(_total)),
          NfseLinhaInfo(
            'ISS',
            '${NfseFmt.moeda(t.iss)} (${NfseFmt.numeroTexto(_vAliquota)}%'
            '${_issRetido ? ', retido' : ''})',
          ),
          NfseLinhaInfo('A receber', NfseFmt.moeda(t.liquido), destaque: true),
          NfseLinhaInfo('Vencimento',
              _vencimento == null ? '' : NfseFmt.data(_vencimento)),
        ]),
        const SizedBox(height: 14),
        NfseCampo(
          rotulo: 'Observações (opcional)',
          controller: _observacoes,
          linhas: 3,
          capitalizacao: TextCapitalization.sentences,
        ),
      ],
    );
  }
}
