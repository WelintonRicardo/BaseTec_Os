import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:basetec_os/compartilhado/calendario/feriados_service.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';

import '../../assinatura/dados/empresa_modelos.dart';
import '../../assinatura/dados/empresa_repositorio.dart';
import 'tela_planos_assinatura.dart';
import '../../assinatura/dados/validadores_empresa.dart';

/// ======================================================
/// DADOS DA EMPRESA + SITUAÇÃO DO PLANO
/// ======================================================

class TelaDadosEmpresa extends StatefulWidget {
  const TelaDadosEmpresa({super.key});

  @override
  State<TelaDadosEmpresa> createState() => _TelaDadosEmpresaState();
}

class _TelaDadosEmpresaState extends State<TelaDadosEmpresa> {
  final _repositorio = EmpresaRepositorio();
  final _formKey = GlobalKey<FormState>();

  // Identificação
  final _nome = TextEditingController();
  final _nomeFantasia = TextEditingController();
  final _documento = TextEditingController();
  final _inscricaoEstadual = TextEditingController();
  final _inscricaoMunicipal = TextEditingController();
  final _segmento = TextEditingController();

  // Contato
  final _email = TextEditingController();
  final _telefone = TextEditingController();
  final _whatsapp = TextEditingController();
  final _site = TextEditingController();

  // Endereço
  final _cep = TextEditingController();
  final _rua = TextEditingController();
  final _numero = TextEditingController();
  final _complemento = TextEditingController();
  final _bairro = TextEditingController();
  final _cidade = TextEditingController();
  final _estado = TextEditingController();

  // Responsável
  final _responsavel = TextEditingController();
  final _responsavelCpf = TextEditingController();
  final _telefoneResponsavel = TextEditingController();

  late final List<TextEditingController> _obrigatorios;
  late final List<TextEditingController> _todos;

  final ValueNotifier<double> _progresso = ValueNotifier<double>(0);

  bool _carregando = true;
  bool _salvando = false;

  // Controle de alterações e consultas automáticas.
  bool _alterado = false;
  bool _ouvindoAlteracoes = false;
  bool _buscandoCep = false;
  bool _buscandoCnpj = false;
  String _cepConsultado = '';
  String? _erro;
  String? _empresaId;
  String _tipoDocumento = 'cnpj';
  InfoAssinatura? _assinatura;

  @override
  void initState() {
    super.initState();

    _obrigatorios = [
      _nome,
      _documento,
      _email,
      _telefone,
      _cep,
      _rua,
      _numero,
      _bairro,
      _cidade,
      _estado,
      _responsavel,
    ];

    _todos = [
      ..._obrigatorios,
      _nomeFantasia,
      _inscricaoEstadual,
      _inscricaoMunicipal,
      _segmento,
      _whatsapp,
      _site,
      _complemento,
      _responsavelCpf,
      _telefoneResponsavel,
    ];

    for (final controller in _obrigatorios) {
      controller.addListener(_recalcularProgresso);
    }

    _carregar();
  }

  @override
  void dispose() {
    for (final controller in _todos) {
      controller.dispose();
    }

    _progresso.dispose();

    super.dispose();
  }

  // ===================================================
  // CARREGAR
  // ===================================================

  void _recalcularProgresso() {
    final preenchidos = _obrigatorios
        .where((controller) => controller.text.trim().isNotEmpty)
        .length;

    _progresso.value = preenchidos / _obrigatorios.length;
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final empresa = await _repositorio.carregarEmpresa();

      _empresaId = empresa.id;
      _tipoDocumento = empresa.tipoDocumento;

      _nome.text = empresa.texto('nome');
      _nomeFantasia.text = empresa.texto('nome_fantasia');
      _documento.text = formatarDocumento(
        empresa.texto('documento'),
        _tipoDocumento,
      );
      _inscricaoEstadual.text = empresa.texto('inscricao_estadual');
      _inscricaoMunicipal.text = empresa.texto('inscricao_municipal');
      _segmento.text = empresa.texto('segmento');

      _email.text = empresa.texto('email');
      _telefone.text = formatarTelefone(empresa.texto('telefone'));
      _whatsapp.text = formatarTelefone(empresa.texto('whatsapp'));
      _site.text = empresa.texto('site');

      _cep.text = formatarCep(empresa.texto('cep'));
      _rua.text = empresa.texto('rua');
      _numero.text = empresa.texto('numero');
      _complemento.text = empresa.texto('complemento');
      _bairro.text = empresa.texto('bairro');
      _cidade.text = empresa.texto('cidade');
      _estado.text = empresa.texto('estado').toUpperCase();

      _responsavel.text = empresa.texto('responsavel');
      _responsavelCpf.text = formatarDocumento(
        empresa.texto('responsavel_cpf'),
        'cpf',
      );
      _telefoneResponsavel.text = formatarTelefone(
        empresa.texto('telefone_responsavel'),
      );

      _recalcularProgresso();

      // O CEP carregado do banco não deve disparar consulta automática.
      _cepConsultado = somenteDigitos(_cep.text);

      if (!_ouvindoAlteracoes) {
        for (final controller in _todos) {
          controller.addListener(_marcarAlterado);
        }

        _cep.addListener(_aoMudarCep);
        _ouvindoAlteracoes = true;
      }

      _alterado = false;

      await _carregarAssinatura();

      if (!mounted) return;

      setState(() => _carregando = false);
    } catch (e, stack) {
      debugPrint('ERRO AO CARREGAR EMPRESA: $e');
      debugPrint('$stack');

      if (!mounted) return;

      setState(() {
        _carregando = false;
        _erro = 'Não foi possível carregar os dados da empresa.';
      });
    }
  }

  // ===================================================
  // ALTERAÇÕES, CEP E CNPJ
  // ===================================================

  void _marcarAlterado() {
    if (_alterado || !mounted) return;

    setState(() => _alterado = true);
  }

  void _aoMudarCep() {
    final digitos = somenteDigitos(_cep.text);

    if (digitos.length != 8 || digitos == _cepConsultado || _salvando) return;

    _consultarCep(digitos);
  }

  /// Preenche rua, bairro, cidade e UF pelo CEP (ViaCEP).
  Future<void> _consultarCep(String cep) async {
    _cepConsultado = cep;

    setState(() => _buscandoCep = true);

    try {
      final resposta = await http
          .get(Uri.parse('https://viacep.com.br/ws/$cep/json/'))
          .timeout(const Duration(seconds: 8));

      if (!mounted) return;

      if (resposta.statusCode != 200) {
        throw Exception('HTTP ${resposta.statusCode}');
      }

      final dados = jsonDecode(resposta.body);

      if (dados is! Map || dados['erro'] == true) {
        _mostrarMensagem('CEP não encontrado. Preencha o endereço.', erro: true);
        return;
      }

      void preencher(TextEditingController c, dynamic valor) {
        final texto = (valor ?? '').toString().trim();

        if (texto.isNotEmpty) c.text = texto;
      }

      preencher(_rua, dados['logradouro']);
      preencher(_bairro, dados['bairro']);
      preencher(_cidade, dados['localidade']);
      preencher(_estado, (dados['uf'] ?? '').toString().toUpperCase());
    } catch (e) {
      debugPrint('ERRO AO CONSULTAR CEP: $e');

      _mostrarMensagem(
        'Não foi possível buscar o CEP. Preencha o endereço.',
        erro: true,
      );
    } finally {
      if (mounted) setState(() => _buscandoCep = false);
    }
  }

  /// Preenche os dados cadastrais pela Receita (BrasilAPI, dados públicos).
  Future<void> _buscarCnpj() async {
    final digitos = somenteDigitos(_documento.text);

    if (!cnpjValido(digitos)) {
      _mostrarMensagem('Informe um CNPJ válido para buscar.', erro: true);
      return;
    }

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text(
          'Buscar dados do CNPJ?',
          style: TextStyle(color: AppCores.textoPrincipal),
        ),
        content: const Text(
          'Vamos consultar a Receita Federal e preencher razão social, '
          'nome fantasia e endereço. Os dados só são gravados quando você '
          'tocar em "Salvar".',
          style: TextStyle(color: AppCores.textoSecundario),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Buscar'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;

    setState(() => _buscandoCnpj = true);

    try {
      final resposta = await http
          .get(Uri.parse('https://brasilapi.com.br/api/cnpj/v1/$digitos'))
          .timeout(const Duration(seconds: 12));

      if (!mounted) return;

      if (resposta.statusCode == 404) {
        _mostrarMensagem('CNPJ não encontrado na Receita.', erro: true);
        return;
      }

      if (resposta.statusCode != 200) {
        throw Exception('HTTP ${resposta.statusCode}');
      }

      final dados = jsonDecode(resposta.body);

      if (dados is! Map) throw Exception('Resposta inválida');

      String texto(dynamic v) => (v ?? '').toString().trim();

      void preencher(TextEditingController c, String valor,
          {bool somenteVazio = false}) {
        if (valor.isEmpty) return;
        if (somenteVazio && c.text.trim().isNotEmpty) return;

        c.text = valor;
      }

      preencher(_nome, texto(dados['razao_social']));
      preencher(_nomeFantasia, texto(dados['nome_fantasia']));

      final cep = somenteDigitos(texto(dados['cep']));

      if (cep.length == 8) {
        // Evita a consulta duplicada ao ViaCEP.
        _cepConsultado = cep;
        _cep.text = formatarCep(cep);
      }

      preencher(_rua, texto(dados['logradouro']));
      preencher(_numero, texto(dados['numero']));
      preencher(_complemento, texto(dados['complemento']));
      preencher(_bairro, texto(dados['bairro']));
      preencher(_cidade, texto(dados['municipio']));
      preencher(_estado, texto(dados['uf']).toUpperCase());

      // Telefone e e-mail da Receita costumam estar desatualizados:
      // só preenche se o campo estiver vazio.
      final telefone = somenteDigitos(texto(dados['ddd_telefone_1']));

      if (telefone.length >= 10) {
        preencher(_telefone, formatarTelefone(telefone), somenteVazio: true);
      }

      preencher(_email, texto(dados['email']).toLowerCase(), somenteVazio: true);

      _mostrarMensagem('Dados preenchidos. Revise e toque em "Salvar".');
    } catch (e) {
      debugPrint('ERRO AO BUSCAR CNPJ: $e');

      _mostrarMensagem(
        'Não foi possível consultar o CNPJ agora. Tente novamente.',
        erro: true,
      );
    } finally {
      if (mounted) setState(() => _buscandoCnpj = false);
    }
  }

  // Pergunta antes de sair com alterações não salvas.
  Future<bool> _confirmarSaida() async {
    if (!_alterado) return true;

    final sair = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text(
          'Sair sem salvar?',
          style: TextStyle(color: AppCores.textoPrincipal),
        ),
        content: const Text(
          'Você alterou dados da empresa e ainda não salvou.',
          style: TextStyle(color: AppCores.textoSecundario),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Continuar editando'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Sair sem salvar',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    return sair == true;
  }

  Future<void> _irParaInicio() async {
    if (!await _confirmarSaida() || !mounted) return;

    Navigator.of(context).popUntil((rota) => rota.isFirst);
  }

  // A falha na assinatura não impede de editar os dados cadastrais.
  Future<void> _carregarAssinatura() async {
    try {
      final info = await _repositorio.obterAssinatura();

      if (!mounted) return;

      setState(() => _assinatura = info);
    } catch (e) {
      debugPrint('ERRO AO CARREGAR ASSINATURA: $e');
    }
  }

  // ===================================================
  // SALVAR
  // ===================================================

  String? _nuloSeVazio(TextEditingController controller) {
    final texto = controller.text.trim();

    return texto.isEmpty ? null : texto;
  }

  void _mostrarMensagem(String texto, {bool erro = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(texto),
          backgroundColor: erro ? Colors.red.shade700 : AppCores.cardEscuro,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _salvar() async {
    final empresaId = _empresaId;

    if (empresaId == null || _salvando) return;

    if (!(_formKey.currentState?.validate() ?? false)) {
      _mostrarMensagem('Revise os campos destacados.', erro: true);
      return;
    }

    setState(() => _salvando = true);

    try {
      await _repositorio.salvarEmpresa(empresaId, {
        'nome': _nome.text.trim(),
        'nome_fantasia': _nuloSeVazio(_nomeFantasia),
        'tipo_documento': _tipoDocumento,
        'documento': _documento.text.trim(),
        'inscricao_estadual': _nuloSeVazio(_inscricaoEstadual),
        'inscricao_municipal': _nuloSeVazio(_inscricaoMunicipal),
        'segmento': _nuloSeVazio(_segmento),
        'email': _email.text.trim().toLowerCase(),
        'telefone': _telefone.text.trim(),
        'whatsapp': _nuloSeVazio(_whatsapp),
        'site': _nuloSeVazio(_site),
        'cep': _cep.text.trim(),
        'rua': _rua.text.trim(),
        'numero': _numero.text.trim(),
        'complemento': _nuloSeVazio(_complemento),
        'bairro': _bairro.text.trim(),
        'cidade': _cidade.text.trim(),
        'estado': _estado.text.trim().toUpperCase(),
        'responsavel': _responsavel.text.trim(),
        'responsavel_cpf': _nuloSeVazio(_responsavelCpf),
        'telefone_responsavel': _nuloSeVazio(_telefoneResponsavel),
      });

      if (mounted) setState(() => _alterado = false);

      // A cidade/UF da base define os feriados dos calendários.
      FeriadosService.instancia.carregar(forcar: true);

      _mostrarMensagem('Dados da empresa salvos com sucesso.');
    } on PostgrestException catch (e) {
      debugPrint('ERRO AO SALVAR EMPRESA: ${e.code} ${e.message}');

      _mostrarMensagem(
        e.code == '23505'
            ? 'Já existe uma empresa cadastrada com este CNPJ/CPF.'
            : 'Não foi possível salvar: ${e.message}',
        erro: true,
      );
    } catch (e) {
      debugPrint('ERRO AO SALVAR EMPRESA: $e');

      _mostrarMensagem('Não foi possível salvar: $e', erro: true);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _abrirPlanos() async {
    final info = _assinatura;

    // No teste grátis ainda não existe plano contratado.
    final codigoAtual = (info != null && !info.emTeste && !info.acessoIlimitado)
        ? info.planoCodigo
        : null;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TelaPlanosAssinatura(codigoPlanoAtual: codigoAtual),
      ),
    );

    await _carregarAssinatura();
  }

  // ===================================================
  // TELA
  // ===================================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_alterado,
      onPopInvokedWithResult: (voltou, _) async {
        if (voltou) return;

        final sair = await _confirmarSaida();

        if (sair && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: AppCores.fundoEscuro,
        appBar: AppBar(
          backgroundColor: AppCores.navbar,
          elevation: 0,
          iconTheme: const IconThemeData(color: AppCores.textoPrincipal),
          title: const Text(
            'Dados da empresa',
            style: TextStyle(
              color: AppCores.textoPrincipal,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Voltar ao início',
              onPressed: _irParaInicio,
              icon: const Icon(Icons.home_rounded),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(child: _corpo()),
        bottomNavigationBar: (_carregando || _erro != null)
            ? null
            : _barraSalvar(),
      ),
    );
  }

  // Barra fixa: o botão Salvar fica sempre visível, mesmo no meio do formulário.
  Widget _barraSalvar() {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        10 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        color: AppCores.navbar,
        border: Border(top: BorderSide(color: AppCores.bordaEscura)),
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Row(
            children: [
              Expanded(
                child: _alterado
                    ? const Row(
                        children: [
                          Icon(
                            Icons.circle,
                            size: 9,
                            color: Colors.orangeAccent,
                          ),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Alterações não salvas',
                              style: TextStyle(
                                color: Colors.orangeAccent,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      )
                    : const Text(
                        'Tudo salvo',
                        style: TextStyle(
                          color: AppCores.textoSecundario,
                          fontSize: 12,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: (_salvando || !_alterado) ? null : _salvar,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppCores.primaria,
                  foregroundColor: AppCores.textoBranco,
                  disabledBackgroundColor: AppCores.superficie,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _salvando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined, size: 20),
                label: Text(
                  _salvando ? 'Salvando...' : 'Salvar',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _corpo() {
    if (_carregando) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: Colors.orange,
                size: 48,
              ),
              const SizedBox(height: 14),
              Text(
                _erro!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: _carregar,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _CartaoPlano(info: _assinatura, onVerPlanos: _abrirPlanos),
                const SizedBox(height: 20),
                _buildProgresso(),
                const SizedBox(height: 20),
                _secao(
                  titulo: 'Identificação',
                  icone: Icons.apartment_rounded,
                  filhos: [
                    _buildTipoDocumento(),
                    _Linha(
                      flex: const [3, 2],
                      filhos: [
                        _campo(
                          controller: _nome,
                          rotulo: 'Razão social / nome da empresa',
                          obrigatorio: true,
                          capitalizacao: TextCapitalization.words,
                        ),
                        _campo(
                          controller: _nomeFantasia,
                          rotulo: 'Nome fantasia',
                          capitalizacao: TextCapitalization.words,
                        ),
                      ],
                    ),
                    _Linha(
                      filhos: [
                        _campo(
                          controller: _documento,
                          rotulo: _tipoDocumento == 'cpf' ? 'CPF' : 'CNPJ',
                          obrigatorio: true,
                          teclado: TextInputType.number,
                          formatadores: [
                            MascaraFormatter(
                              _tipoDocumento == 'cpf'
                                  ? mascaraCpf
                                  : mascaraCnpj,
                            ),
                          ],
                          validador: (texto) {
                            final valido = _tipoDocumento == 'cpf'
                                ? cpfValido(texto)
                                : cnpjValido(texto);

                            if (valido) return null;

                            return _tipoDocumento == 'cpf'
                                ? 'CPF inválido'
                                : 'CNPJ inválido';
                          },
                        ),
                        _campo(
                          controller: _segmento,
                          rotulo: 'Segmento de atuação',
                          dica: 'Ex.: hidráulica e elétrica',
                        ),
                      ],
                    ),
                    if (_tipoDocumento == 'cnpj')
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: (_buscandoCnpj || _salvando)
                              ? null
                              : _buscarCnpj,
                          icon: _buscandoCnpj
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.travel_explore_rounded,
                                  size: 18),
                          label: Text(
                            _buscandoCnpj
                                ? 'Consultando a Receita...'
                                : 'Preencher com os dados da Receita (CNPJ)',
                          ),
                        ),
                      ),
                    _Linha(
                      filhos: [
                        _campo(
                          controller: _inscricaoEstadual,
                          rotulo: 'Inscrição estadual',
                        ),
                        _campo(
                          controller: _inscricaoMunicipal,
                          rotulo: 'Inscrição municipal',
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _secao(
                  titulo: 'Contato',
                  icone: Icons.contact_phone_outlined,
                  filhos: [
                    _Linha(
                      filhos: [
                        _campo(
                          controller: _email,
                          rotulo: 'E-mail da empresa',
                          obrigatorio: true,
                          teclado: TextInputType.emailAddress,
                          validador: (texto) =>
                              emailValido(texto) ? null : 'E-mail inválido',
                        ),
                        _campo(
                          controller: _site,
                          rotulo: 'Site',
                          dica: 'www.suaempresa.com.br',
                          teclado: TextInputType.url,
                        ),
                      ],
                    ),
                    _Linha(
                      filhos: [
                        _campo(
                          controller: _telefone,
                          rotulo: 'Telefone',
                          obrigatorio: true,
                          teclado: TextInputType.phone,
                          formatadores: const [TelefoneFormatter()],
                          validador: (texto) => telefoneValido(texto)
                              ? null
                              : 'Informe DDD e número',
                        ),
                        _campo(
                          controller: _whatsapp,
                          rotulo: 'WhatsApp',
                          teclado: TextInputType.phone,
                          formatadores: const [TelefoneFormatter()],
                          validador: (texto) => telefoneValido(texto)
                              ? null
                              : 'Informe DDD e número',
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _secao(
                  titulo: 'Endereço',
                  icone: Icons.location_on_outlined,
                  filhos: [
                    _Linha(
                      flex: const [2, 4, 1],
                      filhos: [
                        _campo(
                          controller: _cep,
                          rotulo: 'CEP',
                          dica: _buscandoCep ? 'Buscando endereço...' : null,
                          obrigatorio: true,
                          teclado: TextInputType.number,
                          formatadores: const [MascaraFormatter(mascaraCep)],
                          validador: (texto) =>
                              cepValido(texto) ? null : 'CEP inválido',
                        ),
                        _campo(
                          controller: _rua,
                          rotulo: 'Rua / avenida',
                          obrigatorio: true,
                          capitalizacao: TextCapitalization.words,
                        ),
                        _campo(
                          controller: _numero,
                          rotulo: 'Número',
                          obrigatorio: true,
                        ),
                      ],
                    ),
                    _Linha(
                      filhos: [
                        _campo(
                          controller: _complemento,
                          rotulo: 'Complemento',
                        ),
                        _campo(
                          controller: _bairro,
                          rotulo: 'Bairro',
                          obrigatorio: true,
                          capitalizacao: TextCapitalization.words,
                        ),
                      ],
                    ),
                    _Linha(
                      flex: const [4, 1],
                      filhos: [
                        _campo(
                          controller: _cidade,
                          rotulo: 'Cidade',
                          obrigatorio: true,
                          capitalizacao: TextCapitalization.words,
                        ),
                        _campo(
                          controller: _estado,
                          rotulo: 'UF',
                          obrigatorio: true,
                          capitalizacao: TextCapitalization.characters,
                          formatadores: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[a-zA-Z]'),
                            ),
                            LengthLimitingTextInputFormatter(2),
                            const MaiusculasFormatter(),
                          ],
                          validador: (texto) =>
                              estadosBrasileiros.contains(texto.toUpperCase())
                                  ? null
                                  : 'UF inválida',
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _secao(
                  titulo: 'Responsável',
                  icone: Icons.person_outline_rounded,
                  filhos: [
                    _Linha(
                      flex: const [3, 2],
                      filhos: [
                        _campo(
                          controller: _responsavel,
                          rotulo: 'Nome do responsável',
                          obrigatorio: true,
                          capitalizacao: TextCapitalization.words,
                        ),
                        _campo(
                          controller: _responsavelCpf,
                          rotulo: 'CPF do responsável',
                          teclado: TextInputType.number,
                          formatadores: const [MascaraFormatter(mascaraCpf)],
                          validador: (texto) =>
                              cpfValido(texto) ? null : 'CPF inválido',
                        ),
                      ],
                    ),
                    _Linha(
                      filhos: [
                        _campo(
                          controller: _telefoneResponsavel,
                          rotulo: 'Telefone do responsável',
                          teclado: TextInputType.phone,
                          formatadores: const [TelefoneFormatter()],
                          validador: (texto) => telefoneValido(texto)
                              ? null
                              : 'Informe DDD e número',
                        ),
                        const SizedBox.shrink(),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const SizedBox(height: 12),
                const Text(
                  'Campos marcados com * são obrigatórios. Esses dados são '
                  'usados em documentos, ordens de serviço e na cobrança '
                  'da assinatura.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===================================================
  // BLOCOS
  // ===================================================

  Widget _buildProgresso() {
    return ValueListenableBuilder<double>(
      valueListenable: _progresso,
      builder: (context, valor, _) {
        final porcentagem = (valor * 100).round();
        final completo = porcentagem >= 100;

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppCores.cardEscuro,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppCores.bordaEscura),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    completo
                        ? Icons.check_circle_outline_rounded
                        : Icons.assignment_outlined,
                    color: completo ? AppCores.lucro : AppCores.primaria,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      completo
                          ? 'Cadastro completo'
                          : 'Complete o cadastro da empresa',
                      style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    '$porcentagem%',
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: valor,
                  minHeight: 7,
                  backgroundColor: AppCores.bordaEscura,
                  color: completo ? AppCores.lucro : AppCores.primaria,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTipoDocumento() {
    Widget opcao(String valor, String rotulo) {
      final selecionado = _tipoDocumento == valor;

      return ChoiceChip(
        label: Text(rotulo),
        selected: selecionado,
        showCheckmark: false,
        selectedColor: AppCores.primaria.withValues(alpha: 0.25),
        backgroundColor: AppCores.superficie,
        side: BorderSide(
          color: selecionado ? AppCores.primaria : AppCores.bordaEscura,
        ),
        labelStyle: TextStyle(
          color: selecionado
              ? AppCores.textoPrincipal
              : AppCores.textoSecundario,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        onSelected: _salvando
            ? null
            : (_) {
                setState(() {
                  _tipoDocumento = valor;
                  _documento.text = formatarDocumento(
                    _documento.text,
                    valor,
                  );
                });
              },
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          const Text(
            'Tipo de cadastro:',
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 12),
          opcao('cnpj', 'Empresa (CNPJ)'),
          const SizedBox(width: 8),
          opcao('cpf', 'Autônomo (CPF)'),
        ],
      ),
    );
  }

  Widget _secao({
    required String titulo,
    required IconData icone,
    required List<Widget> filhos,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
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
              Text(
                titulo,
                style: const TextStyle(
                  color: AppCores.textoPrincipal,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ...filhos,
        ],
      ),
    );
  }

  InputDecoration _decoracao(String rotulo, String? dica) {
    OutlineInputBorder borda(Color cor) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: cor),
      );
    }

    return InputDecoration(
      labelText: rotulo,
      hintText: dica,
      labelStyle: const TextStyle(
        color: AppCores.textoSecundario,
        fontSize: 13,
      ),
      hintStyle: const TextStyle(color: AppCores.textoCinza, fontSize: 13),
      filled: true,
      fillColor: AppCores.superficie,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: borda(AppCores.bordaEscura),
      disabledBorder: borda(AppCores.bordaEscura),
      focusedBorder: borda(AppCores.primaria),
      errorBorder: borda(Colors.redAccent),
      focusedErrorBorder: borda(Colors.redAccent),
      errorStyle: const TextStyle(fontSize: 11),
    );
  }

  Widget _campo({
    required TextEditingController controller,
    required String rotulo,
    String? dica,
    bool obrigatorio = false,
    TextInputType? teclado,
    List<TextInputFormatter>? formatadores,
    TextCapitalization capitalizacao = TextCapitalization.none,
    String? Function(String texto)? validador,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !_salvando,
      keyboardType: teclado,
      inputFormatters: formatadores,
      textCapitalization: capitalizacao,
      cursorColor: AppCores.primaria,
      style: const TextStyle(color: AppCores.textoPrincipal, fontSize: 14),
      decoration: _decoracao(obrigatorio ? '$rotulo *' : rotulo, dica),
      validator: (valor) {
        final texto = (valor ?? '').trim();

        if (texto.isEmpty) {
          return obrigatorio ? 'Campo obrigatório' : null;
        }

        return validador?.call(texto);
      },
    );
  }
}

// =========================================================
// LINHA RESPONSIVA (colunas no desktop, empilhada no celular)
// =========================================================

class _Linha extends StatelessWidget {
  final List<Widget> filhos;
  final List<int> flex;

  const _Linha({required this.filhos, this.flex = const []});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          final visiveis = filhos.where((f) => f is! SizedBox).toList();

          return Column(
            children: [
              for (final filho in visiveis)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: SizedBox(width: double.infinity, child: filho),
                ),
            ],
          );
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < filhos.length; i++) ...[
                if (i > 0) const SizedBox(width: 14),
                Expanded(
                  flex: i < flex.length ? flex[i] : 1,
                  child: filhos[i],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

// =========================================================
// CARTÃO DO PLANO / PRAZO DO TESTE GRÁTIS
// =========================================================

class _CartaoPlano extends StatelessWidget {
  final InfoAssinatura? info;
  final VoidCallback onVerPlanos;

  const _CartaoPlano({required this.info, required this.onVerPlanos});

  @override
  Widget build(BuildContext context) {
    final dados = info;

    if (dados == null) {
      return _molde(
        corBorda: AppCores.bordaEscura,
        corIcone: AppCores.textoSecundario,
        icone: Icons.info_outline_rounded,
        titulo: 'Plano',
        filhos: const [
          Text(
            'Não foi possível carregar as informações do plano agora.',
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      );
    }

    // Empresa proprietária da plataforma
    if (dados.acessoIlimitado) {
      return _molde(
        corBorda: AppCores.primaria,
        corIcone: AppCores.primaria,
        icone: Icons.all_inclusive_rounded,
        titulo: 'Acesso ilimitado',
        filhos: const [
          Text(
            'Sua empresa tem acesso total à plataforma, sem cobrança '
            'de assinatura.',
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      );
    }

    // Teste grátis encerrado
    if (dados.emTeste && dados.testeExpirado) {
      return _molde(
        corBorda: Colors.redAccent,
        corIcone: Colors.redAccent,
        icone: Icons.timer_off_outlined,
        titulo: 'Período de teste encerrado',
        filhos: [
          Text(
            'Seu teste gratuito terminou em ${formatarData(dados.testeFim)}. '
            'Escolha um plano para continuar usando o BaseTec OS.',
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          _botao('Escolher um plano'),
        ],
      );
    }

    // Teste grátis em andamento
    if (dados.emTeste) {
      final dias = dados.diasRestantesTeste ?? 0;
      final total = dados.totalDiasTeste;
      final usado = ((total - dias) / total).clamp(0.0, 1.0);
      final alerta = dados.testeAcabando;
      final cor = alerta ? Colors.orange : AppCores.primaria;

      return _molde(
        corBorda: cor,
        corIcone: cor,
        icone: Icons.card_giftcard_rounded,
        titulo: 'Período de teste gratuito',
        filhos: [
          Text(
            dias == 1 ? 'Falta 1 dia' : 'Faltam $dias dias',
            style: TextStyle(
              color: cor,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: usado.toDouble(),
              minHeight: 7,
              backgroundColor: AppCores.bordaEscura,
              color: cor,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Plano ${dados.planoNome ?? 'Premium'} liberado até '
            '${formatarData(dados.testeFim)}.',
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          if (alerta) ...[
            const SizedBox(height: 8),
            const Text(
              'Seu teste está acabando. Escolha um plano para não '
              'interromper a sua operação.',
              style: TextStyle(
                color: Colors.orange,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 14),
          _botao('Ver planos e contratar'),
        ],
      );
    }

    // Plano contratado
    final problema = dados.status == 'inadimplente' ||
        dados.status == 'cancelada' ||
        dados.status == 'expirada';

    final cor = problema ? Colors.redAccent : AppCores.primaria;

    final tecnicosTexto = dados.tecnicosIncluidos == null
        ? '${dados.tecnicosCadastrados} cadastrado(s)'
        : '${dados.tecnicosCadastrados} cadastrado(s) de '
            '${dados.tecnicosIncluidos! + dados.tecnicosAdicionais} '
            'permitido(s)';

    return _molde(
      corBorda: cor,
      corIcone: cor,
      icone: Icons.workspace_premium_rounded,
      titulo: 'Plano ${dados.planoNome ?? '--'}',
      filhos: [
        _linhaInfo('Situação', dados.statusTexto, destaque: cor),
        _linhaInfo(
          'Ordens de serviço',
          dados.limiteOs == null ? 'Ilimitadas' : '${dados.limiteOs} por ciclo',
        ),
        _linhaInfo('Técnicos', tecnicosTexto),
        if (dados.cicloFim != null)
          _linhaInfo('Próxima renovação', formatarData(dados.cicloFim)),
        if (problema) ...[
          const SizedBox(height: 8),
          const Text(
            'Há uma pendência na sua assinatura. Regularize para evitar '
            'bloqueios.',
            style: TextStyle(
              color: Colors.redAccent,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.5,
            ),
          ),
        ],
        const SizedBox(height: 14),
        _botao('Gerenciar plano'),
      ],
    );
  }

  Widget _botao(String texto) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onVerPlanos,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppCores.primaria,
          foregroundColor: AppCores.textoBranco,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: Text(
          texto,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _linhaInfo(String rotulo, String valor, {Color? destaque}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              rotulo,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              valor,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: destaque ?? AppCores.textoPrincipal,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _molde({
    required Color corBorda,
    required Color corIcone,
    required IconData icone,
    required String titulo,
    required List<Widget> filhos,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: corBorda, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: corIcone, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...filhos,
        ],
      ),
    );
  }
}