import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../../../compartilhado/storage/evidencias_storage_service.dart';

class CardFotos extends StatelessWidget {
  final Uint8List? fotoInicio;
  final Uint8List? fotoFim;

  final String? fotoInicioUrl;
  final String? fotoFimUrl;

  final VoidCallback onCapturarFotoInicio;
  final VoidCallback onCapturarFotoFim;

  final VoidCallback onSelecionarFotoInicio;
  final VoidCallback onSelecionarFotoFim;
  final bool exibirFotoInicial;

  const CardFotos({
    super.key,
    required this.fotoInicio,
    required this.fotoFim,
    required this.fotoInicioUrl,
    required this.fotoFimUrl,
    required this.onCapturarFotoInicio,
    required this.onCapturarFotoFim,
    required this.onSelecionarFotoInicio,
    required this.onSelecionarFotoFim,
    this.exibirFotoInicial = true,
  });

  Widget _buildCardFoto({
    required String titulo,
    required Uint8List? foto,
    required String? fotoUrl,
    required VoidCallback onCapturar,
    required VoidCallback onSelecionar,
    required Color corBotao,
  }) {
    return Card(
      color: AppCores.cardEscuro,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 16),

            if (foto != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  foto,
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) {
                    return _imagemIndisponivel();
                  },
                ),
              )
            else if (fotoUrl != null && fotoUrl.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: FutureBuilder<String?>(
                  future: EvidenciasStorageService.urlAssinada(fotoUrl),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const SizedBox(
                        height: 220,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final url = snapshot.data;
                    if (url == null) return _imagemIndisponivel();
                    return Image.network(
                      url,
                      height: 220,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _imagemIndisponivel(),
                    );
                  },
                ),
              )
            else
              Container(
                height: 220,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppCores.fundoEscuro,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Center(
                  child: Text(
                    'Nenhuma foto selecionada',
                    style: TextStyle(color: Colors.white54),
                  ),
                ),
              ),

            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: corBotao,
                  minimumSize: const Size(double.infinity, 48),
                ),
                onPressed: onCapturar,
                icon: const Icon(Icons.camera_alt, color: AppCores.textoBranco),
                label: const Text(
                  'Tirar foto',
                  style: TextStyle(color: AppCores.textoBranco),
                ),
              ),
            ),

            const SizedBox(height: 8),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppCores.textoBranco,
                  minimumSize: const Size(double.infinity, 48),
                  side: const BorderSide(color: AppCores.textoBranco),
                ),
                onPressed: onSelecionar,
                icon: const Icon(Icons.photo_library),
                label: const Text('Escolher da galeria'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _imagemIndisponivel() {
    return const SizedBox(
      height: 220,
      child: Center(
        child: Icon(Icons.broken_image, color: Colors.red, size: 40),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (exibirFotoInicial) ...[
          _buildCardFoto(
            titulo: 'Foto Inicial',
            foto: fotoInicio,
            fotoUrl: fotoInicioUrl,
            corBotao: AppCores.primaria,
            onCapturar: onCapturarFotoInicio,
            onSelecionar: onSelecionarFotoInicio,
          ),
          const SizedBox(height: 20),
        ],
        _buildCardFoto(
          titulo: 'Foto Final',
          foto: fotoFim,
          fotoUrl: fotoFimUrl,
          corBotao: AppCores.concluido,
          onCapturar: onCapturarFotoFim,
          onSelecionar: onSelecionarFotoFim,
        ),
      ],
    );
  }
}
