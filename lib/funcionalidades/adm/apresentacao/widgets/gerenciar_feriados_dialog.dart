import 'package:flutter/material.dart';

import '../../../../compartilhado/calendario/cores_calendario.dart';
import '../../../../compartilhado/calendario/feriados.dart';
import '../../../../compartilhado/calendario/feriados_service.dart';
import '../../../../compartilhado/tema_cores.dart';

/// Cadastro dos feriados estaduais e municipais da base.
class GerenciarFeriadosDialog extends StatefulWidget {
  const GerenciarFeriadosDialog({super.key});

  @override
  State<GerenciarFeriadosDialog> createState() =>
      _GerenciarFeriadosDialogState();
}

class _GerenciarFeriadosDialogState extends State<GerenciarFeriadosDialog> {
  final FeriadosService _servico = FeriadosService.instancia;
  final TextEditingController _nome = TextEditingController();

  DateTime? _data;
  TipoFeriado _tipo = TipoFeriado.municipal;
  bool _recorrente = true;
  bool _salvando = false;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  String _formatar(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _escolherData() async {
    final escolhida = await showDatePicker(
      context: context,
      initialDate: _data ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );

    if (escolhida != null) setState(() => _data = escolhida);
  }

  Future<void> _salvar() async {
    if (_data == null || _nome.text.trim().length < 3) {
      setState(() => _erro = 'Escolha a data e informe o nome do feriado.');
      return;
    }

    setState(() {
      _salvando = true;
      _erro = null;
    });

    try {
      await _servico.adicionarLocal(
        data: _data!,
        nome: _nome.text,
        tipo: _tipo,
        recorrente: _recorrente,
      );

      if (!mounted) return;

      setState(() {
        _nome.clear();
        _data = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _erro = 'Não foi possível salvar. Tente novamente.');
      debugPrint('ERRO AO SALVAR FERIADO: $e');
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _remover(Feriado f) async {
    if (f.id == null) return;

    try {
      await _servico.removerLocal(f.id!);
      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted) return;
      setState(() => _erro = 'Não foi possível remover.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final locais = _servico.locais;

    return AlertDialog(
      backgroundColor: AppCores.cardEscuro,
      title: const Text(
        'Feriados da base',
        style: TextStyle(color: AppCores.textoBranco),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Base: ${_servico.descricaoBase}. Feriados nacionais já '
                'aparecem sozinhos. Cadastre aqui os municipais e os '
                'estaduais que faltarem.',
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),

              const SizedBox(height: 16),

              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _escolherData,
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(_data == null ? 'Data' : _formatar(_data!)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _nome,
                      style: const TextStyle(color: AppCores.textoBranco),
                      decoration: const InputDecoration(
                        hintText: 'Nome (ex.: Aniversário da cidade)',
                        hintStyle: TextStyle(color: AppCores.textoSecundario),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Municipal'),
                    selected: _tipo == TipoFeriado.municipal,
                    onSelected: (_) =>
                        setState(() => _tipo = TipoFeriado.municipal),
                  ),
                  ChoiceChip(
                    label: const Text('Estadual'),
                    selected: _tipo == TipoFeriado.estadual,
                    onSelected: (_) =>
                        setState(() => _tipo = TipoFeriado.estadual),
                  ),
                ],
              ),

              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'Repete todo ano',
                  style: TextStyle(color: AppCores.textoBranco, fontSize: 13),
                ),
                value: _recorrente,
                onChanged: (v) => setState(() => _recorrente = v),
              ),

              if (_erro != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _erro!,
                    style: const TextStyle(
                      color: AppCores.despesa,
                      fontSize: 12,
                    ),
                  ),
                ),

              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: _salvando ? null : _salvar,
                  child: Text(_salvando ? 'Salvando...' : 'Adicionar'),
                ),
              ),

              const Divider(color: AppCores.bordaEscura, height: 28),

              if (locais.isEmpty)
                const Text(
                  'Nenhum feriado cadastrado ainda.',
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 12,
                  ),
                ),

              for (final f in locais)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(
                    Icons.circle,
                    size: 12,
                    color: corDoFeriado(f.tipo),
                  ),
                  title: Text(
                    f.nome,
                    style: const TextStyle(
                      color: AppCores.textoBranco,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    '${f.rotuloTipo} · ${_formatar(f.data)}'
                    '${f.recorrente ? ' · todo ano' : ''}',
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 11,
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: 'Remover',
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppCores.despesa,
                    ),
                    onPressed: () => _remover(f),
                  ),
                ),
            ],
          ),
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
