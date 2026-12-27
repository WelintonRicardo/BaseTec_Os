
import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';

class MenuConfiguracoesWidget extends StatelessWidget {
  final List<({
    String titulo,
    String descricao,
    IconData icone,
  })> categorias;

  final int selecionado;
  final ValueChanged<int> onSelecionar;
  final bool horizontal;

  /// Cartão exibido no rodapé do menu lateral (ex.: plano e upgrade).
  final Widget? rodape;

  /// Índices das categorias com configuração essencial pendente.
  final Set<int> comPendencia;

  const MenuConfiguracoesWidget({
    super.key,
    required this.categorias,
    required this.selecionado,
    required this.onSelecionar,
    required this.horizontal,
    this.rodape,
    this.comPendencia = const {},
  });

  @override
  Widget build(BuildContext context) {
    if (horizontal) {
      return Container(
        height: 76,
        decoration: BoxDecoration(
          color: AppCores.navbar,
          border: Border(
            bottom: BorderSide(color: AppCores.bordaEscura),
          ),
        ),
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          scrollDirection: Axis.horizontal,
          itemCount: categorias.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            return _buildItem(index);
          },
        ),
      );
    }

    return Container(
      color: AppCores.navbar,
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              'GERENCIAMENTO',
              style: TextStyle(
                color: AppCores.textoCinza,
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
          ),
          const SizedBox(height: 18),
          // Rola quando a tela é baixa e as categorias não cabem.
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: List.generate(
                categorias.length,
                (index) => Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: _buildItem(index),
                ),
              ),
            ),
          ),
          if (rodape != null) rodape!,
        ],
      ),
    );
  }

  Widget _bolinhaPendente() {
    return Container(
      width: 8,
      height: 8,
      decoration: const BoxDecoration(
        color: AppCores.pendente,
        shape: BoxShape.circle,
      ),
    );
  }

  Widget _buildItem(int index) {
    final categoria = categorias[index];
    final ativo = selecionado == index;

    if (horizontal) {
      return InkWell(
        onTap: () => onSelecionar(index),
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 9,
          ),
          decoration: BoxDecoration(
            color: ativo
                ? AppCores.primaria.withValues(alpha: 0.15)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: ativo
                  ? AppCores.primaria.withValues(alpha: 0.35)
                  : AppCores.bordaEscura,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                categoria.icone,
                size: 17,
                color: ativo
                    ? AppCores.primaria
                    : AppCores.textoSecundario,
              ),
              const SizedBox(width: 8),
              Text(
                categoria.titulo,
                style: TextStyle(
                  color: ativo
                      ? AppCores.textoPrincipal
                      : AppCores.textoSecundario,
                  fontSize: 14,
                  fontWeight: ativo
                      ? FontWeight.bold
                      : FontWeight.w500,
                ),
              ),
              if (comPendencia.contains(index)) ...[
                const SizedBox(width: 6),
                _bolinhaPendente(),
              ],
            ],
          ),
        ),
      );
    }

    return InkWell(
      onTap: () => onSelecionar(index),
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          gradient: ativo
              ? LinearGradient(
                  colors: [
                    AppCores.primaria.withValues(alpha: 0.20),
                    AppCores.primaria.withValues(alpha: 0.05),
                  ],
                )
              : null,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: ativo
                ? AppCores.primaria.withValues(alpha: 0.35)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Icon(
              categoria.icone,
              size: 24,
              color: ativo
                  ? AppCores.primaria
                  : AppCores.textoSecundario,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    categoria.titulo,
                    style: TextStyle(
                      color: ativo
                          ? AppCores.textoPrincipal
                          : AppCores.textoSecundario,
                      fontSize: 16,
                      fontWeight: ativo
                          ? FontWeight.bold
                          : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    categoria.descricao,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppCores.textoCinza,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            if (comPendencia.contains(index)) ...[
              _bolinhaPendente(),
              const SizedBox(width: 6),
            ],
            if (ativo)
              const Icon(
                Icons.chevron_right_rounded,
                color: AppCores.primaria,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}
