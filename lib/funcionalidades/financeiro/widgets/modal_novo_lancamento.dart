
import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../dominio/modelos/lancamento_model.dart';

class ModalNovoLancamento extends StatefulWidget {
  final Future<void> Function(LancamentoModel) onSalvar;
  final LancamentoModel? lancamento;

  const ModalNovoLancamento({
    super.key,
    required this.onSalvar,
    this.lancamento,
  });

  @override
  State<ModalNovoLancamento> createState() =>
      _ModalNovoLancamentoState();
}

class _ModalNovoLancamentoState extends State<ModalNovoLancamento> {
  final _formKey = GlobalKey<FormState>();

  final tituloController = TextEditingController();
  final descricaoController = TextEditingController();
  final valorController = TextEditingController();
  final categoriaController = TextEditingController();
  final observacaoController = TextEditingController();

  TipoLancamento tipo = TipoLancamento.receita;
  StatusLancamento status = StatusLancamento.pendente;

  bool recorrente = false;
  bool salvando = false;

  String formaPagamento = 'PIX';

  bool get editando => widget.lancamento != null;

  @override
  void initState() {
    super.initState();

    final item = widget.lancamento;

    if (item != null) {
      tituloController.text = item.titulo;
      descricaoController.text = item.descricao ?? '';
      valorController.text = item.valor.toStringAsFixed(2);
      categoriaController.text = item.categoria;
      observacaoController.text = item.observacoes ?? '';

      tipo = item.tipo;
      status = item.status;
      recorrente = item.recorrente;

      formaPagamento = item.formaPagamento ?? 'PIX';
    }
  }

  @override
  void dispose() {
    tituloController.dispose();
    descricaoController.dispose();
    valorController.dispose();
    categoriaController.dispose();
    observacaoController.dispose();

    super.dispose();
  }

  // =========================================================
  // SALVAR
  // =========================================================

  Future<void> salvar() async {
    if (salvando) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final textoValor = valorController.text
    .trim()
    .replaceAll(' ', '')
    .replaceAll(',', '.');

final valor = double.tryParse(textoValor);

    if (valor == null || valor <= 0) {
      return;
    }

    final itemAnterior = widget.lancamento;

    final lancamento = LancamentoModel(
      id: itemAnterior?.id ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      titulo: tituloController.text.trim(),
      descricao: descricaoController.text.trim().isEmpty
          ? null
          : descricaoController.text.trim(),
      valor: valor,
      tipo: tipo,
      categoria: categoriaController.text.trim().isEmpty
          ? 'Geral'
          : categoriaController.text.trim(),
      dataLancamento: itemAnterior?.dataLancamento ?? DateTime.now(),
      dataVencimento: itemAnterior?.dataVencimento,
      dataPagamento: itemAnterior?.dataPagamento,
      status: status,
      formaPagamento: formaPagamento,
      recorrente: recorrente,
      frequenciaRecorrencia: itemAnterior?.frequenciaRecorrencia,
      geradoAutomaticamente:
          itemAnterior?.geradoAutomaticamente ?? false,
      origemAutomacao: itemAnterior?.origemAutomacao,
      clienteId: itemAnterior?.clienteId,
      tecnicoId: itemAnterior?.tecnicoId,
      ordemServicoId: itemAnterior?.ordemServicoId,
      observacoes: observacaoController.text.trim().isEmpty
          ? null
          : observacaoController.text.trim(),
    );

    setState(() {
      salvando = true;
    });

    try {
      await widget.onSalvar(lancamento);

      if (!mounted) return;

      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Não foi possível salvar o lançamento: ${e.toString()}',
          ),
          backgroundColor: AppCores.despesa,
          behavior: SnackBarBehavior.floating,
        ),
      );

      setState(() {
        salvando = false;
      });
    }
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.of(context).size.width;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        constraints: BoxConstraints(
          maxWidth: 650,
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        padding: EdgeInsets.all(largura < 500 ? 18 : 28),
        decoration: BoxDecoration(
          gradient: AppCores.gradienteCard,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: AppCores.bordaEscura),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.45),
              blurRadius: 40,
              offset: const Offset(0, 20),
            ),
          ],
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _cabecalho(),

                const SizedBox(height: 28),

                _tiposLancamento(),

                const SizedBox(height: 24),

                _campo(
                  controller: tituloController,
                  label: 'Título',
                  icon: Icons.title_rounded,
                  obrigatorio: true,
                ),

                const SizedBox(height: 16),

                _campo(
                  controller: descricaoController,
                  label: 'Descrição',
                  icon: Icons.notes_rounded,
                ),

                const SizedBox(height: 16),

                if (largura < 500)
                  Column(
                    children: [
                      _campo(
                        controller: valorController,
                        label: 'Valor',
                        icon: Icons.attach_money_rounded,
                        obrigatorio: true,
                        numerico: true,
                      ),
                      const SizedBox(height: 16),
                      _campo(
                        controller: categoriaController,
                        label: 'Categoria',
                        icon: Icons.category_rounded,
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: _campo(
                          controller: valorController,
                          label: 'Valor',
                          icon: Icons.attach_money_rounded,
                          obrigatorio: true,
                          numerico: true,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _campo(
                          controller: categoriaController,
                          label: 'Categoria',
                          icon: Icons.category_rounded,
                        ),
                      ),
                    ],
                  ),

                const SizedBox(height: 16),

                _dropdownStatus(),

                const SizedBox(height: 16),

                _dropdownFormaPagamento(),

                const SizedBox(height: 12),

                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: recorrente,
                  activeColor: AppCores.primaria,
                  title: const Text(
                    'Lançamento recorrente',
                    style: TextStyle(
                      color: AppCores.textoBranco,
                    ),
                  ),
                  subtitle: const Text(
                    'Indica que esta despesa ou receita se repete.',
                    style: TextStyle(
                      color: AppCores.textoCinza,
                      fontSize: 12,
                    ),
                  ),
                  onChanged: salvando
                      ? null
                      : (value) {
                          setState(() {
                            recorrente = value;
                          });
                        },
                ),

                const SizedBox(height: 16),

                _campo(
                  controller: observacaoController,
                  label: 'Observações',
                  icon: Icons.edit_note_rounded,
                  maxLines: 3,
                ),

                const SizedBox(height: 28),

                _botoes(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // CABEÇALHO
  // =========================================================

  Widget _cabecalho() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppCores.primaria.withOpacity(0.15),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(
            Icons.account_balance_wallet_rounded,
            color: AppCores.primaria,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            editando ? 'Editar Lançamento' : 'Novo Lançamento',
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        IconButton(
          onPressed: salvando ? null : () => Navigator.pop(context),
          icon: const Icon(
            Icons.close_rounded,
            color: AppCores.textoCinza,
          ),
        ),
      ],
    );
  }

  // =========================================================
  // TIPO
  // =========================================================

  Widget _tiposLancamento() {
    return Row(
      children: [
        Expanded(
          child: _cardTipoLancamento(
            titulo: 'Receita',
            icon: Icons.trending_up_rounded,
            ativo: tipo == TipoLancamento.receita,
            cor: AppCores.receita,
            onTap: () {
              setState(() {
                tipo = TipoLancamento.receita;
              });
            },
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _cardTipoLancamento(
            titulo: 'Despesa',
            icon: Icons.trending_down_rounded,
            ativo: tipo == TipoLancamento.despesa,
            cor: AppCores.despesa,
            onTap: () {
              setState(() {
                tipo = TipoLancamento.despesa;
              });
            },
          ),
        ),
      ],
    );
  }

  // =========================================================
  // CAMPO
  // =========================================================

  Widget _campo({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool obrigatorio = false,
    bool numerico = false,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !salvando,
      maxLines: maxLines,
      keyboardType: numerico
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      style: const TextStyle(
        color: AppCores.textoBranco,
      ),
      validator: obrigatorio
          ? (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Campo obrigatório';
              }

              if (numerico) {
                final valor = double.tryParse(
                  value.trim().replaceAll(',', '.'),
                );

                if (valor == null || valor <= 0) {
                  return 'Informe um valor válido';
                }
              }

              return null;
            }
          : null,
      decoration: _inputDecoration(label, icon),
    );
  }

  // =========================================================
  // STATUS
  // =========================================================

  Widget _dropdownStatus() {
    return DropdownButtonFormField<StatusLancamento>(
      value: status,
      dropdownColor: AppCores.cardEscuro,
      decoration: _inputDecoration(
        'Status',
        Icons.flag_rounded,
      ),
      style: const TextStyle(
        color: AppCores.textoBranco,
      ),
      items: StatusLancamento.values.map((item) {
        return DropdownMenuItem(
          value: item,
          child: Text(_nomeStatus(item)),
        );
      }).toList(),
      onChanged: salvando
          ? null
          : (value) {
              if (value == null) return;

              setState(() {
                status = value;
              });
            },
    );
  }

  String _nomeStatus(StatusLancamento status) {
    switch (status) {
      case StatusLancamento.pendente:
        return 'Pendente';
      case StatusLancamento.pago:
        return 'Pago';
      case StatusLancamento.vencido:
        return 'Vencido';
      case StatusLancamento.cancelado:
        return 'Cancelado';
    }
  }

  // =========================================================
  // FORMA DE PAGAMENTO
  // =========================================================

  Widget _dropdownFormaPagamento() {
    return DropdownButtonFormField<String>(
      value: formaPagamento,
      dropdownColor: AppCores.cardEscuro,
      decoration: _inputDecoration(
        'Forma de pagamento',
        Icons.credit_card_rounded,
      ),
      style: const TextStyle(
        color: AppCores.textoBranco,
      ),
      items: const [
        DropdownMenuItem(value: 'PIX', child: Text('PIX')),
        DropdownMenuItem(value: 'Cartão', child: Text('Cartão')),
        DropdownMenuItem(value: 'Dinheiro', child: Text('Dinheiro')),
        DropdownMenuItem(value: 'Boleto', child: Text('Boleto')),
        DropdownMenuItem(value: 'Transferência', child: Text('Transferência')),
        DropdownMenuItem(value: 'Outro', child: Text('Outro')),
      ],
      onChanged: salvando
          ? null
          : (value) {
              if (value == null) return;

              setState(() {
                formaPagamento = value;
              });
            },
    );
  }

  // =========================================================
  // BOTÕES
  // =========================================================

  Widget _botoes() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: salvando ? null : () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 54),
              side: BorderSide(
                color: Colors.white.withOpacity(0.08),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: const Text(
              'Cancelar',
              style: TextStyle(
                color: AppCores.textoBranco,
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: salvando ? null : salvar,
            icon: salvando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_rounded),
            label: Text(salvando ? 'Salvando...' : 'Salvar'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppCores.primaria,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // =========================================================
  // INPUT DECORATION
  // =========================================================

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(
        color: AppCores.textoCinza,
      ),
      prefixIcon: Icon(
        icon,
        color: AppCores.primaria,
      ),
      filled: true,
      fillColor: Colors.white.withOpacity(0.03),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(
          color: Colors.white.withOpacity(0.05),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(
          color: Colors.white.withOpacity(0.05),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(
          color: AppCores.primaria,
        ),
      ),
    );
  }

  // =========================================================
  // CARD TIPO
  // =========================================================

  Widget _cardTipoLancamento({
    required String titulo,
    required IconData icon,
    required bool ativo,
    required Color cor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: salvando ? null : onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: ativo
              ? cor.withOpacity(0.12)
              : Colors.white.withOpacity(0.03),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: ativo
                ? cor
                : Colors.white.withOpacity(0.05),
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: cor, size: 30),
            const SizedBox(height: 10),
            Text(
              titulo,
              style: TextStyle(
                color: ativo ? cor : AppCores.textoBranco,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
