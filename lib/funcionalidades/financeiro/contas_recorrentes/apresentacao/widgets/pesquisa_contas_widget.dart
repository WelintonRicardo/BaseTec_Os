
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';

class PesquisaContasWidget extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const PesquisaContasWidget({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: AppCores.bordaEscura,
        ),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: const TextStyle(
          color: AppCores.textoBranco,
        ),
        decoration: const InputDecoration(
          hintText: 'Pesquisar conta ou categoria...',
          hintStyle: TextStyle(
            color: AppCores.textoCinza,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: AppCores.textoSecundario,
          ),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(
            vertical: 17,
          ),
        ),
      ),
    );
  }
}
