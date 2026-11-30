
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/metas_receitas_controller.dart';
import '../../dominio/modelos/meta_receita_model.dart';

class CadastroMetaReceitaDialog extends StatefulWidget {
  const CadastroMetaReceitaDialog({
    super.key,
    required this.controller,
    this.meta,
  });

  final MetasReceitasController controller;
  final MetaReceitaModel? meta;

  bool get editando => meta != null;

  static Future<bool?> abrir({
    required BuildContext context,
    required MetasReceitasController controller,
    MetaReceitaModel? meta,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (_) =>
          CadastroMetaReceitaDialog(controller: controller, meta: meta),
    );
  }

  @override
  State<CadastroMetaReceitaDialog> createState() =>
      _CadastroMetaReceitaDialogState();
}

class _CadastroMetaReceitaDialogState
    extends State<CadastroMetaReceitaDialog> {
  static const Color _fundoCampo = Color(0xFF080D18);
  static const Color _fundoMenu = Color(0xFF101827);
  static const Color _bordaCampo = Color(0xFF263449);

  final _formKey = GlobalKey<FormState>();

  final _percentualController = TextEditingController();
  final _valorBaseController = TextEditingController();

  String _tipoIndicador = 'faturamento';
  String _periodicidade = 'mensal';

  DateTime _dataReferencia = DateTime.now();

  bool _salvando = false;

  @override
  void initState() {
    super.initState();

    final meta = widget.meta;

    if (meta != null) {
      _tipoIndicador = meta.tipoIndicador;
      _periodicidade = meta.periodicidade;
      _dataReferencia = meta.dataReferencia;

      _percentualController.text =
          meta.percentualCrescimento.toStringAsFixed(2);

      _valorBaseController.text = meta.valorBase.toStringAsFixed(2);
    }
  }

  @override
  void dispose() {
    _percentualController.dispose();
    _valorBaseController.dispose();
    super.dispose();
  }

  // ==========================================================
  // CONVERTER NUMEROS
  // ==========================================================

  double _converterNumero(String valor) {
    var texto = valor.trim().replaceAll('R\$', '').replaceAll(' ', '');

    if (texto.contains(',')) {
      texto = texto.replaceAll('.', '').replaceAll(',', '.');
    }

    return double.tryParse(texto) ?? 0;
  }

  String? _validarNumero(String? valor, String campo) {
    if (valor == null || valor.trim().isEmpty) {
      return 'Informe $campo.';
    }

    final numero = _converterNumero(valor);

    if (numero <= 0) {
      return 'Informe um valor maior que zero.';
    }

    return null;
  }

  // ==========================================================
  // FORMATAR PERIODO
  // ==========================================================

  String _formatarData() {
    final data = _dataReferencia;

    if (_periodicidade == 'anual') {
      return '${data.year}';
    }

    return '${data.month.toString().padLeft(2, '0')}/${data.year}';
  }

  // ==========================================================
  // SELECIONAR PERIODO
  // ==========================================================

  Future<void> _selecionarPeriodo() async {
    final selecionada = await showDatePicker(
      context: context,
      initialDate: _dataReferencia,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'Selecione o período da meta',
      cancelText: 'Cancelar',
      confirmText: 'Confirmar',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            brightness: Brightness.dark,
            dialogBackgroundColor: _fundoMenu,
            colorScheme: Theme.of(context).colorScheme.copyWith(
              brightness: Brightness.dark,
              surface: _fundoMenu,
              onSurface: AppCores.textoBranco,
              primary: AppCores.primaria,
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (selecionada != null && mounted) {
      setState(() {
        _dataReferencia = selecionada;
      });
    }
  }

  // ==========================================================
  // SALVAR OU ATUALIZAR META
  // ==========================================================

  Future<void> _salvar() async {
    if (_salvando) return;

    if (!_formKey.currentState!.validate()) return;

    final percentual = _converterNumero(_percentualController.text);
    final valorBase = _converterNumero(_valorBaseController.text);

    setState(() => _salvando = true);

    final bool sucesso;

    if (widget.meta != null) {
      sucesso = await widget.controller.atualizarMeta(
        id: widget.meta!.id,
        tipoIndicador: _tipoIndicador,
        periodicidade: _periodicidade,
        percentualCrescimento: percentual,
        valorBase: valorBase,
        dataReferencia: _dataReferencia,
      );
    } else {
      sucesso = await widget.controller.salvarMeta(
        tipoIndicador: _tipoIndicador,
        periodicidade: _periodicidade,
        percentualCrescimento: percentual,
        valorBase: valorBase,
        dataReferencia: _dataReferencia,
      );
    }

    if (!mounted) return;

    setState(() => _salvando = false);

    if (sucesso) {
      Navigator.of(context).pop(true);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.controller.erro ?? 'Não foi possível salvar a meta.',
        ),
      ),
    );
  }

  // ==========================================================
  // TELA
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: 18,
        vertical: 24,
      ),
      child: Container(
        width: largura > 600 ? 500 : double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: AppCores.gradienteCard,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.editando
                            ? 'Editar meta de receita'
                            : 'Nova meta de receita',
                        style: const TextStyle(
                          color: AppCores.textoBranco,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _salvando
                          ? null
                          : () => Navigator.of(context).pop(false),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppCores.textoCinza,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                Text(
                  widget.editando
                      ? 'Altere os dados da meta cadastrada.'
                      : 'Defina o indicador, o período e o crescimento desejado.',
                  style: const TextStyle(
                    color: AppCores.textoCinza,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),

                const SizedBox(height: 24),

                _tituloCampo('Indicador'),

                const SizedBox(height: 8),

                DropdownButtonFormField<String>(
                  value: _tipoIndicador,
                  isExpanded: true,
                  iconEnabledColor: AppCores.primaria,
                  borderRadius: BorderRadius.circular(12),
                  dropdownColor: _fundoMenu,
                  decoration: _decoracao('Selecione o indicador'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'faturamento',
                      child: Text(
                        'Faturamento',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'recebimentos',
                      child: Text(
                        'Recebimentos',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                  onChanged: _salvando
                      ? null
                      : (valor) {
                          if (valor != null) {
                            setState(() {
                              _tipoIndicador = valor;
                            });
                          }
                        },
                ),

                const SizedBox(height: 18),

                _tituloCampo('Periodicidade'),

                const SizedBox(height: 8),

                DropdownButtonFormField<String>(
                  value: _periodicidade,
                  isExpanded: true,
                  iconEnabledColor: AppCores.primaria,
                  borderRadius: BorderRadius.circular(12),
                  dropdownColor: _fundoMenu,
                  decoration: _decoracao('Selecione a periodicidade'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'mensal',
                      child: Text(
                        'Mensal',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'anual',
                      child: Text(
                        'Anual',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                  onChanged: _salvando
                      ? null
                      : (valor) {
                          if (valor != null) {
                            setState(() {
                              _periodicidade = valor;
                            });
                          }
                        },
                ),

                const SizedBox(height: 18),

                _tituloCampo('Período de referência'),

                const SizedBox(height: 8),

                InkWell(
                  onTap: _salvando ? null : _selecionarPeriodo,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: _fundoCampo,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _bordaCampo),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_month_rounded,
                          color: AppCores.primaria,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _formatarData(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.edit_calendar_rounded,
                          color: AppCores.textoCinza,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                _tituloCampo('Percentual de crescimento (%)'),

                const SizedBox(height: 8),

                TextFormField(
                  controller: _percentualController,
                  enabled: !_salvando,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                  ),
                  cursorColor: AppCores.primaria,
                  decoration: _decoracao('Ex.: 15'),
                  onChanged: (_) => setState(() {}),
                  validator: (valor) =>
                      _validarNumero(valor, 'o percentual'),
                ),

                const SizedBox(height: 18),

                _tituloCampo('Valor-base (R\$)'),

                const SizedBox(height: 8),

                TextFormField(
                  controller: _valorBaseController,
                  enabled: !_salvando,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                  ),
                  cursorColor: AppCores.primaria,
                  decoration: _decoracao('Ex.: 10000,00'),
                  onChanged: (_) => setState(() {}),
                  validator: (valor) =>
                      _validarNumero(valor, 'o valor-base'),
                ),

                const SizedBox(height: 12),

                _previsaoMeta(),

                const SizedBox(height: 24),

                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _salvando ? null : _salvar,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppCores.primaria,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _salvando
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            widget.editando
                                ? 'Salvar alterações'
                                : 'Salvar meta',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================
  // PREVISAO DA META
  // ==========================================================

  Widget _previsaoMeta() {
    final base = _converterNumero(_valorBaseController.text);
    final percentual = _converterNumero(_percentualController.text);
    final meta = base * (1 + percentual / 100);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _fundoCampo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _bordaCampo),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'PREVISÃO DA META',
            style: TextStyle(
              color: AppCores.textoCinza,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'R\$ ${meta.toStringAsFixed(2).replaceAll('.', ',')}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Valor-base acrescido do percentual de crescimento.',
            style: TextStyle(
              color: AppCores.textoCinza,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // COMPONENTES AUXILIARES
  // ==========================================================

  Widget _tituloCampo(String titulo) {
    return Text(
      titulo,
      style: const TextStyle(
        color: AppCores.textoBranco,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  InputDecoration _decoracao(String dica) {
    return InputDecoration(
      hintText: dica,
      hintStyle: const TextStyle(
        color: Color(0xFF8290A5),
        fontSize: 13,
      ),
      filled: true,
      fillColor: _fundoCampo,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 14,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _bordaCampo),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _bordaCampo),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: AppCores.primaria,
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppCores.despesa),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppCores.despesa),
      ),
    );
  }
}
