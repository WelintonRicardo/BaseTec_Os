
import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../dados/repositorios/gastos_repository.dart';
import '../../modelos/gasto_model.dart';

class TelaControleGastos extends StatefulWidget {
  const TelaControleGastos({super.key});

  @override
  State<TelaControleGastos> createState() =>
      _TelaControleGastosState();
}

class _TelaControleGastosState extends State<TelaControleGastos> {
  final GastosRepository _repository = GastosRepository();

  List<GastoModel> _gastos = [];

  Map<String, double> _resumo = {
    'total': 0,
    'pendentes': 0,
    'aprovados': 0,
    'rejeitados': 0,
  };

  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregarDados();
  }

  Future<void> _carregarDados() async {
    try {
      final resultados = await Future.wait([
        _repository.listarGastos(),
        _repository.buscarResumoGastos(),
      ]);

      if (!mounted) return;

      setState(() {
        _gastos = resultados[0] as List<GastoModel>;
        _resumo = resultados[1] as Map<String, double>;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _carregando = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro ao carregar gastos: $e'),
        ),
      );
    }
  }

  Future<void> _abrirFormulario() async {
    final resultado = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCores.cardEscuro,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (_) => _FormularioGasto(
        repository: _repository,
      ),
    );

    if (resultado == true) {
      _carregarDados();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.cardEscuro,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back,
            color: AppCores.textoBranco,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Controle de Gastos',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirFormulario,
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Novo gasto'),
      ),
      body: _carregando
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : RefreshIndicator(
              onRefresh: _carregarDados,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _construirResumo(),
                  const SizedBox(height: 24),
                  const Text(
                    'Histórico de despesas',
                    style: TextStyle(
                      color: AppCores.textoBranco,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_gastos.isEmpty)
                    _construirEstadoVazio()
                  else
                    ..._gastos.map(_construirItemGasto),
                  const SizedBox(height: 90),
                ],
              ),
            ),
    );
  }

  Widget _construirResumo() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppCores.bordaEscura,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Resumo das despesas',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'R\$ ${(_resumo['total'] ?? 0).toStringAsFixed(2).replaceAll('.', ',')}',
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 30,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Text(
            'Total registrado',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: _indicadorResumo(
                  'Pendentes',
                  _resumo['pendentes'] ?? 0,
                  Icons.pending_actions,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _indicadorResumo(
                  'Aprovados',
                  _resumo['aprovados'] ?? 0,
                  Icons.check_circle_outline,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _indicadorResumo(
    String titulo,
    double valor,
    IconData icone,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icone,
            color: Theme.of(context).colorScheme.primary,
            size: 21,
          ),
          const SizedBox(height: 9),
          Text(
            'R\$ ${valor.toStringAsFixed(2).replaceAll('.', ',')}',
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            titulo,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirItemGasto(GastoModel gasto) {
    final data = gasto.dataGasto;

    final dataFormatada =
        '${data.day.toString().padLeft(2, '0')}/'
        '${data.month.toString().padLeft(2, '0')}/'
        '${data.year}';

    IconData icone = Icons.receipt_long_outlined;

    if (gasto.categoria == 'Combustível') {
      icone = Icons.local_gas_station;
    } else if (gasto.categoria == 'Almoço' ||
        gasto.categoria == 'Jantar' ||
        gasto.categoria == 'Café da manhã') {
      icone = Icons.restaurant;
    } else if (gasto.categoria == 'Peças' ||
        gasto.categoria == 'Materiais') {
      icone = Icons.build_outlined;
    } else if (gasto.categoria == 'Pedágio') {
      icone = Icons.toll;
    } else if (gasto.categoria == 'Estacionamento') {
      icone = Icons.local_parking;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppCores.bordaEscura,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppCores.fundoEscuro,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              icone,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  gasto.categoria,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  gasto.descricao,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  dataFormatada,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                  ),
                ),
                if (gasto.ordemServicoId != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'OS vinculada: ${gasto.ordemServicoId}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'R\$ ${gasto.valor.toStringAsFixed(2).replaceAll('.', ',')}',
                style: const TextStyle(
                  color: AppCores.textoBranco,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 6),
              _statusGasto(gasto.status),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusGasto(String status) {
    String texto = 'Pendente';
    IconData icone = Icons.schedule;

    if (status == 'aprovado') {
      texto = 'Aprovado';
      icone = Icons.check_circle_outline;
    } else if (status == 'rejeitado') {
      texto = 'Rejeitado';
      icone = Icons.cancel_outlined;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icone,
          size: 13,
          color: Colors.white70,
        ),
        const SizedBox(width: 4),
        Text(
          texto,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  Widget _construirEstadoVazio() {
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppCores.bordaEscura,
        ),
      ),
      child: const Column(
        children: [
          Icon(
            Icons.account_balance_wallet_outlined,
            size: 48,
            color: Colors.white54,
          ),
          SizedBox(height: 14),
          Text(
            'Nenhum gasto registrado',
            style: TextStyle(
              color: AppCores.textoBranco,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          SizedBox(height: 7),
          Text(
            'Toque em Novo gasto para registrar sua primeira despesa.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white54,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _FormularioGasto extends StatefulWidget {
  final GastosRepository repository;

  const _FormularioGasto({
    required this.repository,
  });

  @override
  State<_FormularioGasto> createState() =>
      _FormularioGastoState();
}

class _FormularioGastoState extends State<_FormularioGasto> {
  final _formKey = GlobalKey<FormState>();

  final _descricaoController = TextEditingController();
  final _valorController = TextEditingController();
  final _pesquisaOSController = TextEditingController();

  String _categoria = CategoriasGastos.todas.first;
  String? _formaPagamento;

  List<Map<String, dynamic>> _ordensAtendidas = [];
  List<Map<String, dynamic>> _resultadosOS = [];

  Map<String, dynamic>? _osSelecionada;

  bool _salvando = false;
  bool _carregandoOS = false;
  String? _erroOS;

  bool _mostrarResultadosOS = false;

  bool get _exibirReferencia =>
      _categoria == 'Peças' || _categoria == 'Materiais';

  @override
  void dispose() {
    _descricaoController.dispose();
    _valorController.dispose();
    _pesquisaOSController.dispose();
    super.dispose();
  }

  Future<void> _carregarOrdensAtendidas() async {
    setState(() {
      _carregandoOS = true;
      _erroOS = null;
      _ordensAtendidas = [];
      _resultadosOS = [];
      _osSelecionada = null;
      _pesquisaOSController.clear();
    });

    try {
      final ordens =
          await widget.repository.listarOrdensServicoDoTecnico();

      if (!mounted) return;

      setState(() {
        _ordensAtendidas = ordens;
        _carregandoOS = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _carregandoOS = false;
        _erroOS = 'Não foi possível carregar as OS atendidas.';
      });

      debugPrint('ERRO CARREGAR OS PARA GASTOS: $e');
    }
  }

  void _alterarCategoria(String? valor) {
    if (valor == null) return;

    setState(() {
      _categoria = valor;
      _osSelecionada = null;
      _ordensAtendidas = [];
      _resultadosOS = [];
      _erroOS = null;
      _pesquisaOSController.clear();
      _mostrarResultadosOS = false;
    });

    if (_exibirReferencia) {
      _carregarOrdensAtendidas();
    }
  }

  void _pesquisarOS(String texto) {
    final pesquisa = texto.trim().toLowerCase();

    setState(() {
      _osSelecionada = null;

      if (pesquisa.isEmpty) {
        _resultadosOS = [];
        _mostrarResultadosOS = false;
        return;
      }

      _resultadosOS = _ordensAtendidas.where((ordem) {
        final numero = [
          ordem['numero_os'],
          ordem['numero_assistencia'],
          ordem['id'],
        ].where((v) => v != null).join(' ').toLowerCase();

        final segurado = [
          ordem['nome_segurado'],
          ordem['cliente'],
        ].where((v) => v != null).join(' ').toLowerCase();

        return numero.contains(pesquisa) ||
            segurado.contains(pesquisa);
      }).take(10).toList();

      _mostrarResultadosOS = true;
    });
  }

  void _selecionarOS(Map<String, dynamic> ordem) {
    FocusScope.of(context).unfocus();

    final numero = ordem['numero_os']?.toString() ??
        ordem['numero_assistencia']?.toString() ??
        ordem['id'].toString();

    final segurado = ordem['nome_segurado']?.toString() ??
        ordem['cliente']?.toString() ??
        'Não informado';

    setState(() {
      _osSelecionada = ordem;
      _pesquisaOSController.text = '$numero - $segurado';
      _resultadosOS = [];
      _mostrarResultadosOS = false;
    });
  }

  String _formatarData(dynamic valor) {
    if (valor == null) return 'Data não informada';

    final data = DateTime.tryParse(valor.toString());

    if (data == null) return 'Data não informada';

    final local = data.toLocal();

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
  }

  Future<void> _salvar() async {
    if (!_formKey.currentState!.validate()) return;

    final valor = double.tryParse(
      _valorController.text
          .trim()
          .replaceAll('.', '')
          .replaceAll(',', '.'),
    );

    if (valor == null || valor <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Informe um valor válido.'),
        ),
      );
      return;
    }

    if (_exibirReferencia && _osSelecionada == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pesquise e selecione uma OS atendida.'),
        ),
      );
      return;
    }

    setState(() => _salvando = true);

    try {
      String descricaoFinal = _descricaoController.text.trim();

      int? ordemServicoId;

      if (_exibirReferencia && _osSelecionada != null) {
        final ordem = _osSelecionada!;

        ordemServicoId = (ordem['id'] as num).toInt();

        descricaoFinal +=
            '\nOS: ${ordem['numero_os'] ?? ordem['numero_assistencia'] ?? ordemServicoId}'
            '\nSegurado: ${ordem['nome_segurado'] ?? ordem['cliente'] ?? 'Não informado'}'
            '\nData do atendimento: ${_formatarData(ordem['data_atendimento'])}'
            '\nProduto/serviço verificado: ${ordem['produto_verificado'] ?? 'Não informado'}';
      }

      final gasto = GastoModel(
        empresaId: '',
        tecnicoId: '',
        ordemServicoId: ordemServicoId,
        categoria: _categoria,
        descricao: descricaoFinal,
        valor: valor,
        formaPagamento: _formaPagamento,
        dataGasto: DateTime.now(),
        comprovanteUrl: null,
        status: 'pendente',
        observacaoRevisao: null,
        revisadoPor: null,
        revisadoEm: null,
        criadoEm: null,
      );

      await widget.repository.registrarGasto(
        gasto: gasto,
      );

      if (!mounted) return;

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      setState(() => _salvando = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro ao registrar gasto: $e'),
        ),
      );
    }
  }

  Widget _construirCampoOS() {
    if (_carregandoOS) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_erroOS != null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppCores.fundoEscuro,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _erroOS!,
              style: const TextStyle(
                color: Colors.orangeAccent,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _carregarOrdensAtendidas,
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar novamente'),
            ),
          ],
        ),
      );
    }

    if (_ordensAtendidas.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppCores.fundoEscuro,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppCores.bordaEscura,
          ),
        ),
        child: const Text(
          'Nenhuma OS com atendimento finalizado foi encontrada para você.',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 13,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _pesquisaOSController,
          enabled: !_salvando,
          style: const TextStyle(
            color: AppCores.textoBranco,
            fontSize: 14,
          ),
          decoration: _decoracao(
            hint: 'Digite o número da OS ou segurado',
            prefixIcon: Icons.search,
          ).copyWith(
            suffixIcon: _pesquisaOSController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white54,
                    ),
                    onPressed: _salvando
                        ? null
                        : () {
                            _pesquisaOSController.clear();
                            setState(() {
                              _osSelecionada = null;
                              _resultadosOS = [];
                              _mostrarResultadosOS = false;
                            });
                          },
                  )
                : null,
          ),
          onChanged: _pesquisarOS,
          validator: (valor) {
            if (!_exibirReferencia) return null;

            if (_osSelecionada == null) {
              return 'Pesquise e selecione uma OS válida.';
            }

            return null;
          },
        ),
        if (_mostrarResultadosOS) ...[
          const SizedBox(height: 8),
          if (_resultadosOS.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppCores.fundoEscuro,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Nenhuma OS encontrada com essa pesquisa.',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                ),
              ),
            )
          else
            Container(
              constraints: const BoxConstraints(
                maxHeight: 230,
              ),
              decoration: BoxDecoration(
                color: AppCores.fundoEscuro,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppCores.bordaEscura,
                ),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: _resultadosOS.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  color: AppCores.bordaEscura,
                ),
                itemBuilder: (context, index) {
                  final ordem = _resultadosOS[index];

                  final numero = ordem['numero_os']?.toString() ??
                      ordem['numero_assistencia']?.toString() ??
                      ordem['id'].toString();

                  final segurado =
                      ordem['nome_segurado']?.toString() ??
                          ordem['cliente']?.toString() ??
                          'Não informado';

                  return ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.assignment_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: Text(
                      'OS $numero',
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(
                      '$segurado • ${_formatarData(ordem['data_atendimento'])}',
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                      ),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: Colors.white54,
                    ),
                    onTap: _salvando
                        ? null
                        : () => _selecionarOS(ordem),
                  );
                },
              ),
            ),
        ],
        if (_osSelecionada != null) ...[
          const SizedBox(height: 12),
          _construirDetalhesOS(_osSelecionada!),
        ],
      ],
    );
  }

  Widget _construirDetalhesOS(Map<String, dynamic> ordem) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.verified_outlined,
                color: Theme.of(context).colorScheme.primary,
                size: 19,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Atendimento identificado',
                  style: TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Alterar OS',
                visualDensity: VisualDensity.compact,
                onPressed: _salvando
                    ? null
                    : () {
                        setState(() {
                          _osSelecionada = null;
                          _pesquisaOSController.clear();
                          _resultadosOS = [];
                          _mostrarResultadosOS = false;
                        });
                      },
                icon: const Icon(
                  Icons.edit_outlined,
                  color: Colors.white70,
                  size: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _linhaDetalheOS(
            'Número da OS',
            ordem['numero_os']?.toString() ??
                ordem['numero_assistencia']?.toString() ??
                ordem['id'].toString(),
          ),
          _linhaDetalheOS(
            'Segurado',
            ordem['nome_segurado']?.toString() ??
                ordem['cliente']?.toString() ??
                'Não informado',
          ),
          _linhaDetalheOS(
            'Data do atendimento',
            _formatarData(ordem['data_atendimento']),
          ),
          _linhaDetalheOS(
            'Produto/serviço verificado',
            ordem['produto_verificado']?.toString().isNotEmpty == true
                ? ordem['produto_verificado'].toString()
                : 'Não informado no atendimento',
          ),
        ],
      ),
    );
  }

  Widget _linhaDetalheOS(String titulo, String valor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            valor,
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final alturaTeclado = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        24,
        20,
        alturaTeclado + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Registrar despesa',
                style: TextStyle(
                  color: AppCores.textoBranco,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 22),
              _label('Categoria'),
              DropdownButtonFormField<String>(
                value: _categoria,
                dropdownColor: Colors.black,
                borderRadius: BorderRadius.circular(12),
                iconEnabledColor: AppCores.primaria,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                decoration: _decoracao(),
                items: CategoriasGastos.todas.map((categoria) {
                  return DropdownMenuItem<String>(
                    value: categoria,
                    child: Text(
                      categoria,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: _salvando ? null : _alterarCategoria,
              ),
              if (_exibirReferencia) ...[
                const SizedBox(height: 16),
                _label('Vincular à OS atendida'),
                _construirCampoOS(),
                const SizedBox(height: 8),
                const Text(
                  'Pesquise pelo número da OS ou pelo nome do segurado. Somente atendimentos finalizados por você aparecem nos resultados.',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              _label('Descrição'),
              TextFormField(
                controller: _descricaoController,
                enabled: !_salvando,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                decoration: _decoracao(
                  hint: 'Ex.: Compra de compressor e tubulação',
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'Informe a descrição.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _label('Valor'),
              TextFormField(
                controller: _valorController,
                enabled: !_salvando,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                decoration: _decoracao(
                  hint: '0,00',
                  prefix: 'R\$ ',
                ),
                validator: (valor) {
                  if (valor == null || valor.trim().isEmpty) {
                    return 'Informe o valor.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _label('Forma de pagamento'),
              DropdownButtonFormField<String>(
                value: _formaPagamento,
                dropdownColor: Colors.black,
                borderRadius: BorderRadius.circular(12),
                iconEnabledColor: AppCores.primaria,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                decoration: _decoracao(
                  hint: 'Selecione uma opção',
                ),
                items: FormasPagamentoGasto.todas.map((forma) {
                  return DropdownMenuItem<String>(
                    value: forma,
                    child: Text(
                      forma,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: _salvando
                    ? null
                    : (valor) {
                        setState(() => _formaPagamento = valor);
                      },
              ),
              const SizedBox(height: 26),
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _salvando ? null : _salvar,
                  icon: _salvando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    _salvando ? 'Salvando...' : 'Salvar despesa',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppCores.textoBranco,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  InputDecoration _decoracao({
    String? hint,
    String? prefix,
    IconData? prefixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixText: prefix,
      prefixIcon: prefixIcon != null
          ? Icon(
              prefixIcon,
              color: Colors.white54,
            )
          : null,
      hintStyle: const TextStyle(
        color: Colors.white38,
      ),
      prefixStyle: const TextStyle(
        color: AppCores.textoBranco,
      ),
      filled: true,
      fillColor: Colors.black,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 15,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: AppCores.bordaEscura,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: AppCores.bordaEscura,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 1.5,
        ),
      ),
    );
  }
}
