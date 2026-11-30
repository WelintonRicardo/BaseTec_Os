
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../../financeiro/dados/repositorios/financeiro_repository.dart';


class EditarOsDialog extends StatefulWidget {
  final Map<String, dynamic> os;

  const EditarOsDialog({
    super.key,
    required this.os,
  });

  @override
  State<EditarOsDialog> createState() => _EditarOsDialogState();
}

class _EditarOsDialogState extends State<EditarOsDialog> {
  final SupabaseClient supabase = Supabase.instance.client;

  final FinanceiroRepository _financeiroRepository =
      FinanceiroRepository();

  late TextEditingController numeroOsController;
  late TextEditingController seguradoController;
  late TextEditingController seguradoraController;
  late TextEditingController telefoneController;
  late TextEditingController cidadeController;
  late TextEditingController bairroController;
  late TextEditingController ruaController;
  late TextEditingController numeroController;
  late TextEditingController complementoController;
  late TextEditingController servicoController;
  late TextEditingController observacaoController;

  late TextEditingController maoObraController;
  late TextEditingController deslocamentoController;
  late TextEditingController pecasController;

  bool salvando = false;

  String status = 'pendente';

  @override
  void initState() {
    super.initState();

    final os = widget.os;

    numeroOsController =
        TextEditingController(text: os['numero_os']?.toString() ?? '');

    seguradoController =
        TextEditingController(text: os['nome_segurado']?.toString() ?? '');

    seguradoraController =
        TextEditingController(text: os['seguradora']?.toString() ?? '');

    telefoneController =
        TextEditingController(text: os['telefone']?.toString() ?? '');

    cidadeController =
        TextEditingController(text: os['cidade']?.toString() ?? '');

    bairroController =
        TextEditingController(text: os['bairro']?.toString() ?? '');

    ruaController =
        TextEditingController(text: os['rua']?.toString() ?? '');

    numeroController =
        TextEditingController(text: os['numero']?.toString() ?? '');

    complementoController =
        TextEditingController(text: os['complemento']?.toString() ?? '');

    servicoController =
        TextEditingController(text: os['descricao_servico']?.toString() ?? '');

    observacaoController = TextEditingController(
      text: os['informacoes_adicionais']?.toString() ?? '',
    );

    maoObraController = TextEditingController(
      text: _valorInicial(os['valor_mao_obra']),
    );

    deslocamentoController = TextEditingController(
      text: _valorInicial(os['valor_deslocamento']),
    );

    pecasController = TextEditingController(
      text: _valorInicial(os['valor_pecas']),
    );

    status = os['status']?.toString() ?? 'pendente';

    maoObraController.addListener(_atualizarTotal);
    deslocamentoController.addListener(_atualizarTotal);
    pecasController.addListener(_atualizarTotal);
  }

  // =========================================================
  // VALOR INICIAL
  // =========================================================

  String _valorInicial(dynamic valor) {
    if (valor == null) return '0,00';

    return _converterValor(valor)
        .toStringAsFixed(2)
        .replaceAll('.', ',');
  }

  // =========================================================
  // CONVERTER VALOR
  // =========================================================

  double _converterValor(dynamic valor) {
    if (valor == null) return 0;

    if (valor is num) return valor.toDouble();

    String texto = valor.toString().trim();

    if (texto.isEmpty) return 0;

    texto = texto.replaceAll('R\$', '').replaceAll(' ', '');

    if (texto.contains(',')) {
      texto = texto.replaceAll('.', '').replaceAll(',', '.');
    }

    return double.tryParse(texto) ?? 0;
  }

  // =========================================================
  // TOTAL DA OS
  // =========================================================

  double get _totalOS {
    return _converterValor(maoObraController.text) +
        _converterValor(deslocamentoController.text) +
        _converterValor(pecasController.text);
  }

  void _atualizarTotal() {
    if (mounted) {
      setState(() {});
    }
  }

  // =========================================================
  // FORMATAR MOEDA
  // =========================================================

  String _formatarMoeda(double valor) {
    final partes = valor.toStringAsFixed(2).split('.');

    final inteiro = partes[0];
    final decimal = partes[1];

    final buffer = StringBuffer();

    for (int i = 0; i < inteiro.length; i++) {
      buffer.write(inteiro[i]);

      final restante = inteiro.length - i - 1;

      if (restante > 0 && restante % 3 == 0) {
        buffer.write('.');
      }
    }

    return 'R\$ ${buffer.toString()},$decimal';
  }

  // =========================================================
  // MENSAGEM
  // =========================================================

  void _mostrarMensagem(String mensagem) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensagem)),
    );
  }

  // =========================================================
  // VALIDAR VALORES
  // =========================================================

  bool _validarValores() {
    final valores = [
      maoObraController.text,
      deslocamentoController.text,
      pecasController.text,
    ];

    for (final valor in valores) {
      if (_converterValor(valor) < 0) {
        _mostrarMensagem('Os valores não podem ser negativos.');
        return false;
      }

      final texto = valor.trim();

      if (texto.isNotEmpty &&
          !RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(texto)) {
        _mostrarMensagem(
          'Verifique os valores financeiros informados.',
        );
        return false;
      }
    }

    return true;
  }

  // =========================================================
  // SALVAR OS E SINCRONIZAR FINANCEIRO
  // =========================================================

  Future<void> salvar() async {
    if (salvando) return;

    if (!_validarValores()) return;

    bool osSalva = false;

    try {
      setState(() {
        salvando = true;
      });

      // 1. ATUALIZAR OS NO SUPABASE E RETORNAR OS DADOS
      final resposta = await supabase
          .from('ordens_servico')
          .update({
            'numero_os': numeroOsController.text,
            'nome_segurado': seguradoController.text,
            'seguradora': seguradoraController.text,
            'telefone': telefoneController.text,
            'cidade': cidadeController.text,
            'bairro': bairroController.text,
            'rua': ruaController.text,
            'numero': numeroController.text,
            'complemento': complementoController.text,
            'descricao_servico': servicoController.text,
            'informacoes_adicionais': observacaoController.text,

            'valor_mao_obra':
                _converterValor(maoObraController.text),

            'valor_deslocamento':
                _converterValor(deslocamentoController.text),

            'valor_pecas':
                _converterValor(pecasController.text),

            'status': status,
          })
          .eq('id', widget.os['id'])
          .select()
          .maybeSingle();

      if (resposta == null) {
        throw Exception(
          'Não foi possível recuperar a OS atualizada.',
        );
      }

      osSalva = true;

      // 2. SINCRONIZAR DIRETAMENTE COM O FINANCEIRO
      final osAtualizada = Map<String, dynamic>.from(resposta);

      await _financeiroRepository.gerarLancamentoPorOS(
        osAtualizada,
      );

      debugPrint('');
      debugPrint('========== OS E FINANCEIRO ==========');
      debugPrint('OS: ${osAtualizada['id']}');
      debugPrint('NÚMERO: ${osAtualizada['numero_os']}');
      debugPrint('MÃO DE OBRA: ${osAtualizada['valor_mao_obra']}');
      debugPrint('DESLOCAMENTO: ${osAtualizada['valor_deslocamento']}');
      debugPrint('PEÇAS: ${osAtualizada['valor_pecas']}');
      debugPrint('TOTAL: R\$ ${_totalOS.toStringAsFixed(2)}');
      debugPrint('FINANCEIRO SINCRONIZADO COM SUCESSO');
      debugPrint('=====================================');

      if (!mounted) return;

      final messenger = ScaffoldMessenger.of(context);

      Navigator.pop(context, true);

      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'OS atualizada e financeiro sincronizado com sucesso!',
          ),
        ),
      );
    } catch (e, stackTrace) {
      debugPrint('ERRO AO SALVAR OS: $e');
      debugPrint('$stackTrace');

      if (!mounted) return;

      final mensagem = osSalva
          ? 'OS salva, mas ocorreu um erro ao atualizar o financeiro: $e'
          : 'Erro ao atualizar OS: $e';

      _mostrarMensagem(mensagem);
    } finally {
      if (mounted) {
        setState(() {
          salvando = false;
        });
      }
    }
  }

  // =========================================================
  // LIBERAR CONTROLLERS
  // =========================================================

  @override
  void dispose() {
    numeroOsController.dispose();
    seguradoController.dispose();
    seguradoraController.dispose();
    telefoneController.dispose();
    cidadeController.dispose();
    bairroController.dispose();
    ruaController.dispose();
    numeroController.dispose();
    complementoController.dispose();
    servicoController.dispose();
    observacaoController.dispose();

    maoObraController.dispose();
    deslocamentoController.dispose();
    pecasController.dispose();

    super.dispose();
  }

  // =========================================================
  // CAMPO DE TEXTO
  // =========================================================

  Widget _campoTexto(
    String titulo,
    TextEditingController controller, {
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        enabled: !salvando,
        decoration: InputDecoration(
          labelText: titulo,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // CAMPO FINANCEIRO
  // =========================================================

  Widget _campoFinanceiro({
    required String titulo,
    required String descricao,
    required TextEditingController controller,
    required IconData icone,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        enabled: !salvando,
        keyboardType: const TextInputType.numberWithOptions(
          decimal: true,
        ),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            RegExp(r'[0-9,.]'),
          ),
        ],
        decoration: InputDecoration(
          labelText: titulo,
          hintText: '0,00',
          prefixText: 'R\$ ',
          helperText: descricao,
          prefixIcon: Icon(
            icone,
            color: AppCores.primaria,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // SEÇÃO FINANCEIRA
  // =========================================================

  Widget _secaoFinanceira() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppCores.bordaEscura,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                color: AppCores.primaria,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Valores da Ordem de Serviço',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppCores.textoPrincipal,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Os valores são armazenados separadamente.',
            style: TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 20),
          _campoFinanceiro(
            titulo: 'Mão de obra',
            descricao: 'Valor cobrado pelo serviço técnico',
            controller: maoObraController,
            icone: Icons.build_outlined,
          ),
          _campoFinanceiro(
            titulo: 'Deslocamento',
            descricao: 'Valor referente ao deslocamento',
            controller: deslocamentoController,
            icone: Icons.directions_car_outlined,
          ),
          _campoFinanceiro(
            titulo: 'Peças e materiais',
            descricao: 'Valor das peças utilizadas',
            controller: pecasController,
            icone: Icons.inventory_2_outlined,
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppCores.cardEscuro,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppCores.primaria.withValues(alpha: 0.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TOTAL DA ORDEM DE SERVIÇO',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _formatarMoeda(_totalOS),
                  style: const TextStyle(
                    color: AppCores.primaria,
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Soma da mão de obra + deslocamento + peças',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppCores.cardEscuro,
      child: SizedBox(
        width: 700,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Editar Ordem de Serviço',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppCores.textoPrincipal,
                  ),
                ),
                const SizedBox(height: 24),
                _campoTexto('Número da OS', numeroOsController),
                _campoTexto('Segurado', seguradoController),
                _campoTexto('Seguradora', seguradoraController),
                _campoTexto('Telefone', telefoneController),
                _campoTexto('Cidade', cidadeController),
                _campoTexto('Bairro', bairroController),
                _campoTexto('Rua', ruaController),
                _campoTexto('Número', numeroController),
                _campoTexto('Complemento', complementoController),
                _campoTexto(
                  'Descrição do serviço',
                  servicoController,
                  maxLines: 3,
                ),
                _campoTexto(
                  'Observações',
                  observacaoController,
                  maxLines: 3,
                ),
                const SizedBox(height: 12),

                _secaoFinanceira(),

                const SizedBox(height: 20),

                DropdownButtonFormField<String>(
                  value: status,
                  decoration: const InputDecoration(
                    labelText: 'Status',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'pendente',
                      child: Text('Pendente'),
                    ),
                    DropdownMenuItem(
                      value: 'agendada',
                      child: Text('Agendada'),
                    ),
                    DropdownMenuItem(
                      value: 'em_execucao',
                      child: Text('Em execução'),
                    ),
                    DropdownMenuItem(
                      value: 'concluido',
                      child: Text('Concluído'),
                    ),
                    DropdownMenuItem(
                      value: 'cancelada',
                      child: Text('Cancelada'),
                    ),
                  ],
                  onChanged: salvando
                      ? null
                      : (v) {
                          if (v == null) return;

                          setState(() {
                            status = v;
                          });
                        },
                ),

                const SizedBox(height: 24),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: salvando
                            ? null
                            : () => Navigator.pop(context),
                        child: const Text('Cancelar'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: salvando ? null : salvar,
                        child: salvando
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Salvar alterações'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
