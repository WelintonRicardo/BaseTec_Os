
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../dados/modelos/conta_recorrente_model.dart';
import '../utilitarios/formatadores_contas_recorrentes.dart';

class DialogCadastroContaRecorrenteWidget extends StatefulWidget {
  final Future<String> Function(ContaRecorrenteModel conta) aoSalvar;
  final ContaRecorrenteModel? conta;

  const DialogCadastroContaRecorrenteWidget({
    super.key,
    required this.aoSalvar,
    this.conta,
  });

  @override
  State<DialogCadastroContaRecorrenteWidget> createState() =>
      _DialogCadastroContaRecorrenteWidgetState();
}

class _DialogCadastroContaRecorrenteWidgetState
    extends State<DialogCadastroContaRecorrenteWidget> {
  final _nomeController = TextEditingController();
  final _categoriaController = TextEditingController();
  final _valorController = TextEditingController();
  final _quantidadeController = TextEditingController();
  final _descricaoController = TextEditingController();
  final _observacoesController = TextEditingController();

  static const List<String> _frequencias = [
    'semanal',
    'quinzenal',
    'mensal',
    'anual',
    'recorrente',
  ];

  static const List<String> _formasPagamento = [
    'PIX',
    'Dinheiro',
    'Cartão de crédito',
    'Cartão de débito',
    'Boleto',
    'Transferência',
    'Débito automático',
    'Outro',
  ];

  String _frequencia = 'mensal';
  String _formaPagamento = 'PIX';

  DateTime _vencimento = DateTime.now();

  bool _salvando = false;

  bool get _editando => widget.conta != null;

  bool get _frequenciaRecorrente => _frequencia == 'recorrente';

  String get _rotuloQuantidade {
    switch (_frequencia) {
      case 'semanal':
        return 'Quantidade de semanas';
      case 'quinzenal':
        return 'Quantidade de quinzenas';
      case 'mensal':
        return 'Quantidade de meses';
      case 'anual':
        return 'Quantidade de anos';
      default:
        return '';
    }
  }

  String get _dicaQuantidade {
    switch (_frequencia) {
      case 'semanal':
        return 'Ex.: 12 semanas';
      case 'quinzenal':
        return 'Ex.: 6 quinzenas';
      case 'mensal':
        return 'Ex.: 48 meses';
      case 'anual':
        return 'Ex.: 4 anos';
      default:
        return '';
    }
  }

  int? get _quantidadePeriodos {
    if (_frequenciaRecorrente) return null;

    final texto = _quantidadeController.text.trim();

    return int.tryParse(texto);
  }

  int get _totalVencimentos {
    final quantidade = _quantidadePeriodos ?? 0;

    if (_frequencia == 'anual') {
      return quantidade * 12;
    }

    return quantidade;
  }

  @override
  void initState() {
    super.initState();
    _preencherDadosParaEdicao();
  }

  void _preencherDadosParaEdicao() {
    final conta = widget.conta;

    if (conta == null) return;

    _nomeController.text = conta.nome;
    _categoriaController.text = conta.categoria;
    _valorController.text = conta.valor.toStringAsFixed(2).replaceAll('.', ',');
    _quantidadeController.text =
        conta.quantidadePeriodos?.toString() ?? '';
    _descricaoController.text = conta.descricao ?? '';
    _observacoesController.text = conta.observacoes ?? '';

    _frequencia = _frequencias.contains(conta.frequencia)
        ? conta.frequencia
        : 'mensal';

    _formaPagamento = _formasPagamento.contains(conta.formaPagamento)
        ? conta.formaPagamento!
        : 'Outro';

    _vencimento = conta.primeiroVencimento;
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _categoriaController.dispose();
    _valorController.dispose();
    _quantidadeController.dispose();
    _descricaoController.dispose();
    _observacoesController.dispose();
    super.dispose();
  }

  void _mostrarErro(String mensagem) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensagem),
        backgroundColor: Colors.red.shade700,
      ),
    );
  }

  Widget _campo({
    required TextEditingController controller,
    required String label,
    String? hint,
    TextInputType? teclado,
    int maxLinhas = 1,
    List<TextInputFormatter>? formatadores,
    bool obrigatorio = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: teclado,
      inputFormatters: formatadores,
      maxLines: maxLinhas,
      enabled: !_salvando,
      style: const TextStyle(
        color: AppCores.textoBranco,
      ),
      decoration: _decoracao(
        obrigatorio ? '$label *' : label,
        hint: hint,
      ),
    );
  }

  InputDecoration _decoracao(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(
        color: AppCores.textoSecundario,
      ),
      hintStyle: const TextStyle(
        color: AppCores.textoCinza,
      ),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.035),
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
        borderSide: const BorderSide(
          color: Colors.blueAccent,
        ),
      ),
    );
  }

  Future<void> _selecionarVencimento() async {
    final selecionada = await showDatePicker(
      context: context,
      initialDate: _vencimento,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (!mounted || selecionada == null) return;

    setState(() {
      _vencimento = selecionada;
    });
  }

  Widget _campoQuantidade() {
    if (_frequenciaRecorrente) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.green.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.green.withValues(alpha: 0.35),
          ),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.all_inclusive,
              color: Colors.green,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Conta sem prazo de término. Os vencimentos serão gerados mensalmente de forma contínua.',
                style: TextStyle(
                  color: AppCores.textoBranco,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _campo(
          controller: _quantidadeController,
          label: _rotuloQuantidade,
          hint: _dicaQuantidade,
          obrigatorio: true,
          teclado: TextInputType.number,
          formatadores: [
            FilteringTextInputFormatter.digitsOnly,
          ],
        ),
        if (_frequencia == 'anual') ...[
          const SizedBox(height: 8),
          Text(
            'Serão gerados $_totalVencimentos vencimentos mensais.',
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _salvar() async {
    final nome = _nomeController.text.trim();
    final categoria = _categoriaController.text.trim();

    final valor = FormatadoresContasRecorrentes.converterValor(
      _valorController.text,
    );

    if (nome.isEmpty ||
        categoria.isEmpty ||
        valor == null ||
        valor <= 0) {
      _mostrarErro('Preencha nome, categoria e valor válido.');
      return;
    }

    final quantidade = _quantidadePeriodos;

    if (!_frequenciaRecorrente &&
        (quantidade == null || quantidade <= 0)) {
      _mostrarErro(
        'Informe uma quantidade válida para a frequência selecionada.',
      );
      return;
    }

    if (_frequencia == 'anual' && quantidade! > 1000) {
      _mostrarErro('A quantidade de anos informada é muito alta.');
      return;
    }

    if (_frequencia == 'mensal' && quantidade! > 12000) {
      _mostrarErro('A quantidade de meses informada é muito alta.');
      return;
    }

    if (_frequencia == 'semanal' && quantidade! > 52000) {
      _mostrarErro('A quantidade de semanas informada é muito alta.');
      return;
    }

    if (_frequencia == 'quinzenal' && quantidade! > 26000) {
      _mostrarErro('A quantidade de quinzenas informada é muito alta.');
      return;
    }

    final data = DateTime(
      _vencimento.year,
      _vencimento.month,
      _vencimento.day,
    );

    final contaOriginal = widget.conta;

    final conta = ContaRecorrenteModel(
      id: contaOriginal?.id,
      empresaId: contaOriginal?.empresaId,
      nome: nome,
      categoria: categoria,
      valor: valor,
      frequencia: _frequencia,
      quantidadePeriodos: quantidade,
      primeiroVencimento: data,
      proximoVencimento: contaOriginal?.proximoVencimento ?? data,
      dataFim: null,
      formaPagamento: _formaPagamento,
      descricao: _descricaoController.text.trim().isEmpty
          ? null
          : _descricaoController.text.trim(),
      observacoes: _observacoesController.text.trim().isEmpty
          ? null
          : _observacoesController.text.trim(),
      ativo: contaOriginal?.ativo ?? true,
    );

    setState(() => _salvando = true);

    try {
      final resultado = await widget.aoSalvar(conta);

      if (!mounted) return;

      Navigator.pop(context, resultado);
    } catch (e) {
      if (!mounted) return;

      setState(() => _salvando = false);

      _mostrarErro(
        _editando ? 'Erro ao editar: $e' : 'Erro ao cadastrar: $e',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppCores.cardEscuro,
      title: Text(
        _editando ? 'Editar conta recorrente' : 'Nova conta recorrente',
        style: const TextStyle(
          color: AppCores.textoBranco,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _campo(
                controller: _nomeController,
                label: 'Nome da conta',
                hint: 'Ex.: Internet, aluguel, energia',
                obrigatorio: true,
              ),
              const SizedBox(height: 14),
              _campo(
                controller: _categoriaController,
                label: 'Categoria',
                hint: 'Ex.: Infraestrutura',
                obrigatorio: true,
              ),
              const SizedBox(height: 14),
              _campo(
                controller: _valorController,
                label: 'Valor previsto',
                hint: '0,00',
                obrigatorio: true,
                teclado: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _frequencia,
                dropdownColor: AppCores.cardEscuro,
                decoration: _decoracao('Frequência'),
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                items: _frequencias.map((item) {
                  return DropdownMenuItem(
                    value: item,
                    child: Text(
                      FormatadoresContasRecorrentes.capitalizar(item),
                    ),
                  );
                }).toList(),
                onChanged: _salvando
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() {
                            _frequencia = value;
                            _quantidadeController.clear();
                          });
                        }
                      },
              ),
              const SizedBox(height: 14),
              _campoQuantidade(),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _formaPagamento,
                dropdownColor: AppCores.cardEscuro,
                decoration: _decoracao('Forma de pagamento'),
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                items: _formasPagamento.map((item) {
                  return DropdownMenuItem(
                    value: item,
                    child: Text(item),
                  );
                }).toList(),
                onChanged: _salvando
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() => _formaPagamento = value);
                        }
                      },
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppCores.bordaEscura,
                  ),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Primeiro vencimento',
                        style: TextStyle(
                          color: AppCores.textoSecundario,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _salvando ? null : _selecionarVencimento,
                      icon: const Icon(
                        Icons.calendar_month,
                        size: 18,
                      ),
                      label: Text(
                        FormatadoresContasRecorrentes.formatarData(
                          _vencimento,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _campo(
                controller: _descricaoController,
                label: 'Descrição (opcional)',
              ),
              const SizedBox(height: 14),
              _campo(
                controller: _observacoesController,
                label: 'Observações (opcional)',
                maxLinhas: 2,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _salvando
              ? null
              : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton.icon(
          onPressed: _salvando ? null : _salvar,
          icon: _salvando
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Icon(Icons.save_rounded),
          label: Text(
            _salvando
                ? 'Salvando...'
                : _editando
                    ? 'Salvar alterações'
                    : 'Salvar conta',
          ),
        ),
      ],
    );
  }
}
