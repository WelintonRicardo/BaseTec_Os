
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../dados/modelos/pagamento_recorrente_model.dart';
import '../utilitarios/formatadores_contas_recorrentes.dart';

class DialogRegistrarPagamentoWidget extends StatefulWidget {
  final PagamentoRecorrenteModel pagamento;
  final List<String> formasPagamento;

  final Future<void> Function({
    required double valor,
    required String formaPagamento,
    String? observacoes,
  }) aoConfirmar;

  const DialogRegistrarPagamentoWidget({
    super.key,
    required this.pagamento,
    required this.formasPagamento,
    required this.aoConfirmar,
  });

  @override
  State<DialogRegistrarPagamentoWidget> createState() =>
      _DialogRegistrarPagamentoWidgetState();
}

class _DialogRegistrarPagamentoWidgetState
    extends State<DialogRegistrarPagamentoWidget> {
  late final TextEditingController _valorController;
  late final TextEditingController _observacoesController;

  late String _formaPagamento;

  bool _salvando = false;

  @override
  void initState() {
    super.initState();

    _valorController = TextEditingController(
      text: widget.pagamento.valorRestante
          .toStringAsFixed(2)
          .replaceAll('.', ','),
    );

    _observacoesController = TextEditingController();

    _formaPagamento = widget.pagamento.formaPagamento ?? 'PIX';
  }

  @override
  void dispose() {
    _valorController.dispose();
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

  Widget _informacao(String titulo, String valor, {Color? cor}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style: const TextStyle(
            color: AppCores.textoCinza,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          valor,
          style: TextStyle(
            color: cor ?? AppCores.textoBranco,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ],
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

  Future<void> _confirmar() async {
    final valor = FormatadoresContasRecorrentes.converterValor(
      _valorController.text,
    );

    if (valor == null || valor <= 0) {
      _mostrarErro('Informe um valor válido.');
      return;
    }

    if (valor > widget.pagamento.valorRestante + 0.001) {
      _mostrarErro(
        'O valor não pode ultrapassar o saldo de '
        '${FormatadoresContasRecorrentes.formatarMoeda(widget.pagamento.valorRestante)}.',
      );
      return;
    }

    setState(() => _salvando = true);

    try {
      await widget.aoConfirmar(
        valor: valor,
        formaPagamento: _formaPagamento,
        observacoes: _observacoesController.text.trim().isEmpty
            ? null
            : _observacoesController.text.trim(),
      );

      if (!mounted) return;

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      setState(() => _salvando = false);

      _mostrarErro('Erro ao registrar pagamento: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pagamento = widget.pagamento;

    return AlertDialog(
      backgroundColor: AppCores.cardEscuro,
      title: const Text(
        'Registrar pagamento',
        style: TextStyle(
          color: AppCores.textoBranco,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _informacao(
                'Vencimento',
                FormatadoresContasRecorrentes.formatarData(
                  pagamento.dataVencimento,
                ),
              ),
              const SizedBox(height: 12),
              _informacao(
                'Valor previsto',
                FormatadoresContasRecorrentes.formatarMoeda(
                  pagamento.valorPrevisto,
                ),
              ),
              const SizedBox(height: 12),
              _informacao(
                'Já pago',
                FormatadoresContasRecorrentes.formatarMoeda(
                  pagamento.valorPago,
                ),
              ),
              const SizedBox(height: 12),
              _informacao(
                'Saldo restante',
                FormatadoresContasRecorrentes.formatarMoeda(
                  pagamento.valorRestante,
                ),
                cor: Colors.orangeAccent,
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _valorController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                decoration: _decoracao(
                  'Valor deste pagamento',
                  hint: '0,00',
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _formaPagamento,
                dropdownColor: AppCores.cardEscuro,
                decoration: _decoracao('Forma de pagamento'),
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                items: widget.formasPagamento.map((item) {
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
              TextField(
                controller: _observacoesController,
                maxLines: 3,
                style: const TextStyle(
                  color: AppCores.textoBranco,
                ),
                decoration: _decoracao(
                  'Observações (opcional)',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Você pode registrar um pagamento parcial. '
                'O saldo restante continuará em aberto.',
                style: TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _salvando
              ? null
              : () => Navigator.pop(context, false),
          child: const Text('Voltar'),
        ),
        ElevatedButton.icon(
          onPressed: _salvando ? null : _confirmar,
          icon: _salvando
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Icon(Icons.check_rounded),
          label: Text(
            _salvando
                ? 'Registrando...'
                : 'Confirmar pagamento',
          ),
        ),
      ],
    );
  }
}
