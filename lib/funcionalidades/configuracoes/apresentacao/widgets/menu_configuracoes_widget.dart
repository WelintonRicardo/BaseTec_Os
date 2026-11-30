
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

  const MenuConfiguracoesWidget({
    super.key,
    required this.categorias,
    required this.selecionado,
    required this.onSelecionar,
    required this.horizontal,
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
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
          ),
          const SizedBox(height: 18),
          ...List.generate(
            categorias.length,
            (index) => Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: _buildItem(index),
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppCores.superficie,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppCores.bordaEscura),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.tune_rounded,
                  color: AppCores.textoSecundario,
                  size: 19,
                ),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Preferências administrativas',
                    style: TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 11,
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
                ? AppCores.primaria.withOpacity(0.15)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: ativo
                  ? AppCores.primaria.withOpacity(0.35)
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
                  fontSize: 12,
                  fontWeight: ativo
                      ? FontWeight.bold
                      : FontWeight.w500,
                ),
              ),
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
          vertical: 13,
        ),
        decoration: BoxDecoration(
          color: ativo
              ? AppCores.primaria.withOpacity(0.13)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: ativo
                ? AppCores.primaria.withOpacity(0.25)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Icon(
              categoria.icone,
              size: 20,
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
                      fontSize: 13,
                      fontWeight: ativo
                          ? FontWeight.bold
                          : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    categoria.descricao,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppCores.textoCinza,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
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
