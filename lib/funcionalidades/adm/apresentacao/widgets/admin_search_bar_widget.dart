import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import 'busca_filtro_os.dart';
import 'filtro_os_painel.dart';

class AdminSearchBarWidget extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  /// Filtro atual. Quando [onFiltroChanged] é informado, o botão de filtros
  /// fica ativo e mostra quantos filtros estão aplicados.
  final FiltroOS filtro;
  final OpcoesFiltroOS? opcoes;
  final ValueChanged<FiltroOS>? onFiltroChanged;

  const AdminSearchBarWidget({
    super.key,
    required this.controller,
    required this.onChanged,
    this.filtro = FiltroOS.vazio,
    this.opcoes,
    this.onFiltroChanged,
  });

  @override
  State<AdminSearchBarWidget> createState() => _AdminSearchBarWidgetState();
}

class _AdminSearchBarWidgetState extends State<AdminSearchBarWidget> {
  Timer? _atraso;

  @override
  void dispose() {
    _atraso?.cancel();
    super.dispose();
  }

  // Espera a pessoa parar de digitar um instante antes de filtrar a lista.
  void _aoDigitar(String texto) {
    _atraso?.cancel();

    _atraso = Timer(const Duration(milliseconds: 250), () {
      widget.onChanged(texto);
    });
  }

  void _aplicarAgora(String texto) {
    _atraso?.cancel();

    widget.onChanged(texto);
  }

  Future<void> _abrirFiltros() async {
    final novo = await mostrarFiltroOS(
      context,
      atual: widget.filtro,
      opcoes: widget.opcoes ?? const OpcoesFiltroOS(),
    );

    if (novo != null) widget.onFiltroChanged?.call(novo);
  }

  @override
  Widget build(BuildContext context) {
    final temFiltros = widget.onFiltroChanged != null;
    final quantidade = widget.filtro.quantidade;

    return Container(
      height: 52,
      constraints: const BoxConstraints(maxWidth: 650),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCores.bordaEscura),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),

          const Icon(Icons.search_rounded, color: AppCores.primaria, size: 22),

          const SizedBox(width: 10),

          Expanded(
            child: TextField(
              controller: widget.controller,
              onChanged: _aoDigitar,
              onSubmitted: _aplicarAgora,
              textInputAction: TextInputAction.search,
              cursorColor: AppCores.primaria,
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 14,
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                hintText: 'Buscar por nº da OS, segurado, telefone ou endereço',
                hintStyle: TextStyle(color: AppCores.textoCinza, fontSize: 13.5),
              ),
            ),
          ),

          ValueListenableBuilder<TextEditingValue>(
            valueListenable: widget.controller,
            builder: (_, value, __) {
              if (value.text.isEmpty) return const SizedBox.shrink();

              return IconButton(
                tooltip: 'Limpar busca',
                onPressed: () {
                  widget.controller.clear();
                  _aplicarAgora('');
                },
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppCores.textoCinza,
                ),
              );
            },
          ),

          if (temFiltros)
            Container(
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: AppCores.primaria.withValues(
                  alpha: quantidade > 0 ? 0.30 : 0.15,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    tooltip: quantidade > 0
                        ? 'Filtros ($quantidade ativos)'
                        : 'Filtros',
                    onPressed: _abrirFiltros,
                    icon: const Icon(
                      Icons.tune_rounded,
                      color: AppCores.primaria,
                    ),
                  ),
                  if (quantidade > 0)
                    Positioned(
                      right: 2,
                      top: 2,
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 17,
                          minHeight: 17,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: AppCores.primaria,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$quantidade',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}