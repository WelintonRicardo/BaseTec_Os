import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:basetec_os/compartilhado/tema_cores.dart';

import '../../assinatura/dados/empresa_modelos.dart';
import '../../assinatura/dados/empresa_repositorio.dart';
import '../../assinatura/dados/validadores_empresa.dart';


/// ======================================================
/// PAINEL DAS EMPRESAS
/// Visível somente para administradores da plataforma.
/// A permissão é conferida no banco (função
/// listar_empresas_plataforma); esta tela só exibe o resultado.
/// ======================================================

class TelaPainelEmpresas extends StatefulWidget {
  const TelaPainelEmpresas({super.key});

  @override
  State<TelaPainelEmpresas> createState() => _TelaPainelEmpresasState();
}

class _TelaPainelEmpresasState extends State<TelaPainelEmpresas> {
  final _repositorio = EmpresaRepositorio();
  final _busca = TextEditingController();

  List<ResumoEmpresa> _empresas = const [];
  bool _carregando = true;
  String? _erro;
  String _filtro = 'todos';

  static const List<({String chave, String rotulo})> _filtros = [
    (chave: 'todos', rotulo: 'Todas'),
    (chave: 'em_teste', rotulo: 'Em teste'),
    (chave: 'vencendo', rotulo: 'Teste vencendo'),
    (chave: 'teste_expirado', rotulo: 'Teste expirado'),
    (chave: 'ativa', rotulo: 'Ativas'),
    (chave: 'inadimplente', rotulo: 'Inadimplentes'),
    (chave: 'ilimitada', rotulo: 'Ilimitadas'),
  ];

  @override
  void initState() {
    super.initState();

    _busca.addListener(() => setState(() {}));

    _carregar();
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  // ===================================================
  // DADOS
  // ===================================================

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final lista = await _repositorio.listarEmpresasPlataforma();

      if (!mounted) return;

      setState(() {
        _empresas = lista;
        _carregando = false;
      });
    } catch (e, stack) {
      debugPrint('ERRO AO CARREGAR PAINEL DE EMPRESAS: $e');
      debugPrint('$stack');

      if (!mounted) return;

      final negado = e.toString().contains('42501') ||
          e.toString().toLowerCase().contains('acesso negado');

      setState(() {
        _carregando = false;
        _erro = negado
            ? 'Acesso restrito aos administradores da plataforma.'
            : 'Não foi possível carregar as empresas. '
                'Verifique se o SQL 02_empresas_assinaturas foi executado.';
      });
    }
  }

  bool _passaNoFiltro(ResumoEmpresa empresa) {
    switch (_filtro) {
      case 'todos':
        return true;
      case 'vencendo':
        return empresa.testeVencendo;
      default:
        return empresa.situacao == _filtro;
    }
  }

  bool _passaNaBusca(ResumoEmpresa empresa) {
    final termo = _busca.text.trim().toLowerCase();

    if (termo.isEmpty) return true;

    final digitosTermo = somenteDigitos(termo);

    final texto = [
      empresa.nome,
      empresa.nomeFantasia ?? '',
      empresa.email ?? '',
      empresa.cidade ?? '',
    ].join(' ').toLowerCase();

    if (texto.contains(termo)) return true;

    return digitosTermo.isNotEmpty &&
        somenteDigitos(empresa.documento ?? '').contains(digitosTermo);
  }

  int _contar(bool Function(ResumoEmpresa) condicao) {
    return _empresas.where(condicao).length;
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
        elevation: 0,
        iconTheme: const IconThemeData(color: AppCores.textoPrincipal),
        title: const Text(
          'Painel das empresas',
          style: TextStyle(
            color: AppCores.textoPrincipal,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregando ? null : _carregar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(child: _corpo()),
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
                Icons.lock_outline_rounded,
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
                  height: 1.5,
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

    final filtradas = _empresas
        .where((e) => _passaNoFiltro(e) && _passaNaBusca(e))
        .toList();

    return RefreshIndicator(
      onRefresh: _carregar,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final largura = constraints.maxWidth;
          final margem = largura < 600 ? 16.0 : 24.0;
          const espacamento = 14.0;

          final colunas = largura >= 1250
              ? 3
              : largura >= 800
                  ? 2
                  : 1;

          final larguraCard =
              (largura - (margem * 2) - (espacamento * (colunas - 1))) /
                  colunas;

          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(margem),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildResumo(largura - (margem * 2)),
                const SizedBox(height: 22),
                _buildBusca(),
                const SizedBox(height: 12),
                _buildFiltros(),
                const SizedBox(height: 16),
                Text(
                  filtradas.length == 1
                      ? '1 empresa'
                      : '${filtradas.length} empresas',
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                if (filtradas.isEmpty)
                  _buildVazio()
                else
                  Wrap(
                    spacing: espacamento,
                    runSpacing: espacamento,
                    children: [
                      for (final empresa in filtradas)
                        SizedBox(
                          width: larguraCard,
                          child: _CardEmpresa(empresa: empresa),
                        ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ===================================================
  // BLOCOS
  // ===================================================

  Widget _buildResumo(double larguraDisponivel) {
    final itens = <({String rotulo, int valor, Color cor, IconData icone})>[
      (
        rotulo: 'Empresas',
        valor: _empresas.length,
        cor: AppCores.primaria,
        icone: Icons.domain_rounded,
      ),
      (
        rotulo: 'Em teste',
        valor: _contar((e) => e.situacao == 'em_teste'),
        cor: Colors.amber,
        icone: Icons.hourglass_bottom_rounded,
      ),
      (
        rotulo: 'Teste vencendo (7 dias)',
        valor: _contar((e) => e.testeVencendo),
        cor: Colors.orange,
        icone: Icons.warning_amber_rounded,
      ),
      (
        rotulo: 'Teste expirado',
        valor: _contar((e) => e.situacao == 'teste_expirado'),
        cor: Colors.redAccent,
        icone: Icons.timer_off_outlined,
      ),
      (
        rotulo: 'Ativas',
        valor: _contar((e) => e.situacao == 'ativa'),
        cor: AppCores.lucro,
        icone: Icons.check_circle_outline_rounded,
      ),
      (
        rotulo: 'Inadimplentes',
        valor: _contar((e) => e.situacao == 'inadimplente'),
        cor: Colors.redAccent,
        icone: Icons.payments_outlined,
      ),
    ];

    final colunas = larguraDisponivel >= 900
        ? 6
        : larguraDisponivel >= 560
            ? 3
            : 2;

    const espacamento = 12.0;

    final larguraItem =
        (larguraDisponivel - (espacamento * (colunas - 1))) / colunas;

    return Wrap(
      spacing: espacamento,
      runSpacing: espacamento,
      children: [
        for (final item in itens)
          SizedBox(
            width: larguraItem,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppCores.cardEscuro,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppCores.bordaEscura),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(item.icone, color: item.cor, size: 20),
                  const SizedBox(height: 10),
                  Text(
                    '${item.valor}',
                    style: const TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.rotulo,
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBusca() {
    return TextField(
      controller: _busca,
      cursorColor: AppCores.primaria,
      style: const TextStyle(color: AppCores.textoPrincipal, fontSize: 14),
      decoration: InputDecoration(
        hintText: 'Buscar por nome, CNPJ, e-mail ou cidade',
        hintStyle: const TextStyle(color: AppCores.textoCinza, fontSize: 13),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: AppCores.textoSecundario,
        ),
        suffixIcon: _busca.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Limpar',
                onPressed: _busca.clear,
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppCores.textoSecundario,
                ),
              ),
        filled: true,
        fillColor: AppCores.cardEscuro,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppCores.bordaEscura),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppCores.primaria),
        ),
      ),
    );
  }

  Widget _buildFiltros() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final filtro in _filtros)
          ChoiceChip(
            label: Text(filtro.rotulo),
            selected: _filtro == filtro.chave,
            showCheckmark: false,
            selectedColor: AppCores.primaria.withValues(alpha: 0.25),
            backgroundColor: AppCores.cardEscuro,
            side: BorderSide(
              color: _filtro == filtro.chave
                  ? AppCores.primaria
                  : AppCores.bordaEscura,
            ),
            labelStyle: TextStyle(
              color: _filtro == filtro.chave
                  ? AppCores.textoPrincipal
                  : AppCores.textoSecundario,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            onSelected: (_) => setState(() => _filtro = filtro.chave),
          ),
      ],
    );
  }

  Widget _buildVazio() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: const Column(
        children: [
          Icon(Icons.search_off_rounded, color: Colors.white54, size: 40),
          SizedBox(height: 10),
          Text(
            'Nenhuma empresa encontrada.',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

// =========================================================
// CARD DE UMA EMPRESA
// =========================================================

Color _corDaSituacao(String situacao) {
  switch (situacao) {
    case 'ativa':
      return AppCores.lucro;
    case 'em_teste':
      return Colors.amber;
    case 'ilimitada':
      return AppCores.primaria;
    case 'inadimplente':
    case 'teste_expirado':
    case 'cancelada':
    case 'expirada':
      return Colors.redAccent;
    default:
      return AppCores.textoSecundario;
  }
}

class _CardEmpresa extends StatelessWidget {
  final ResumoEmpresa empresa;

  const _CardEmpresa({required this.empresa});

  @override
  Widget build(BuildContext context) {
    final cor = _corDaSituacao(empresa.situacao);

    final local = [
      if (empresa.cidade != null) empresa.cidade!,
      if (empresa.estado != null) empresa.estado!,
    ].join(' - ');

    final dias = empresa.diasRestantesTeste;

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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      empresa.nomeExibicao,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (empresa.documento != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        empresa.documento!,
                        style: const TextStyle(
                          color: AppCores.textoSecundario,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  empresa.situacaoTexto,
                  style: TextStyle(
                    color: cor,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (empresa.email != null)
            _linha(Icons.mail_outline_rounded, empresa.email!),
          if (empresa.telefone != null)
            _linha(Icons.phone_outlined, empresa.telefone!),
          if (local.isNotEmpty) _linha(Icons.place_outlined, local),
          const SizedBox(height: 8),
          const Divider(color: AppCores.bordaEscura),
          const SizedBox(height: 6),
          _dado(
            'Plano',
            empresa.acessoIlimitado
                ? 'Ilimitado'
                : (empresa.planoNome ?? '--'),
          ),
          if (empresa.situacao == 'em_teste' && dias != null)
            _dado(
              'Teste',
              dias == 1
                  ? 'falta 1 dia (até ${formatarData(empresa.testeFim)})'
                  : 'faltam $dias dias (até ${formatarData(empresa.testeFim)})',
              cor: empresa.testeVencendo ? Colors.orange : null,
            ),
          if (empresa.situacao == 'teste_expirado')
            _dado(
              'Teste',
              'terminou em ${formatarData(empresa.testeFim)}',
              cor: Colors.redAccent,
            ),
          _dado('Técnicos', '${empresa.tecnicos}'),
          _dado(
            'OS cadastradas',
            '${empresa.os30Dias} nos últimos 30 dias '
                '(${empresa.totalOs} no total)',
          ),
          _dado('Última OS', formatarData(empresa.ultimaOsEm)),
          _dado('Cadastro', formatarData(empresa.cadastradaEm)),
          if (!empresa.empresaAtiva)
            _dado('Empresa', 'marcada como inativa', cor: Colors.redAccent),
        ],
      ),
    );
  }

  Widget _linha(IconData icone, String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(icone, color: AppCores.textoSecundario, size: 15),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dado(String rotulo, String valor, {Color? cor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              rotulo,
              style: const TextStyle(
                color: AppCores.textoSecundario,
                fontSize: 11,
              ),
            ),
          ),
          Expanded(
            child: Text(
              valor,
              style: TextStyle(
                color: cor ?? AppCores.textoPrincipal,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}