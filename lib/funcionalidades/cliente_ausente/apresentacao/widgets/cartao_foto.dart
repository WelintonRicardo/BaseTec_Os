// lib/funcionalidades/cliente_ausente/apresentacao/widgets/cartao_foto.dart

import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../compartilhado/tema_cores.dart';

/// Uma foto da visita. No celular só abre a câmera (a foto vale como prova);
/// no navegador do computador também aceita escolher um arquivo.
class CartaoFoto extends StatefulWidget {
  const CartaoFoto({
    super.key,
    required this.numero,
    required this.titulo,
    required this.dica,
    required this.icone,
    required this.foto,
    required this.aoMudar,
  });

  final int numero;
  final String titulo;
  final String dica;
  final IconData icone;
  final XFile? foto;
  final ValueChanged<XFile?> aoMudar;

  @override
  State<CartaoFoto> createState() => _CartaoFotoState();
}

class _CartaoFotoState extends State<CartaoFoto> {
  final _picker = ImagePicker();
  Uint8List? _bytes;
  bool _abrindo = false;

  @override
  void initState() {
    super.initState();
    _carregarBytes();
  }

  @override
  void didUpdateWidget(CartaoFoto antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.foto?.path != widget.foto?.path) _carregarBytes();
  }

  Future<void> _carregarBytes() async {
    final f = widget.foto;
    if (f == null) {
      if (mounted) setState(() => _bytes = null);
      return;
    }
    final b = await f.readAsBytes();
    if (mounted) setState(() => _bytes = b);
  }

  Future<void> _tirar(ImageSource origem) async {
    if (_abrindo) return;
    setState(() => _abrindo = true);

    try {
      final f = await _picker.pickImage(
        source: origem,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (f != null) widget.aoMudar(f);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível abrir a câmera.')),
        );
      }
    } finally {
      if (mounted) setState(() => _abrindo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tem = widget.foto != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: tem ? Colors.green.withValues(alpha: .5) : Colors.white10,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: AppCores.primaria,
                child: Text(
                  '${widget.numero}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Icon(widget.icone, color: AppCores.primaria, size: 20),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.titulo,
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontWeight: FontWeight.bold,
                    fontSize: 15.5,
                  ),
                ),
              ),
              if (tem) const Icon(Icons.check_circle, color: Colors.green),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            widget.dica,
            style: const TextStyle(color: Colors.white60, fontSize: 13),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 200,
              width: double.infinity,
              child: _bytes == null
                  ? Container(
                      color: Colors.black26,
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_a_photo_outlined,
                            size: 44,
                            color: Colors.white38,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Foto ainda não tirada',
                            style: TextStyle(color: Colors.white54),
                          ),
                        ],
                      ),
                    )
                  : Image.memory(_bytes!, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                onPressed: _abrindo ? null : () => _tirar(ImageSource.camera),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppCores.primaria,
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.camera_alt, color: Colors.white),
                label: Text(
                  tem ? 'Tirar outra' : 'Tirar foto',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              if (kIsWeb)
                OutlinedButton.icon(
                  onPressed:
                      _abrindo ? null : () => _tirar(ImageSource.gallery),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Escolher arquivo'),
                ),
              if (tem)
                TextButton.icon(
                  onPressed: () => widget.aoMudar(null),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  label: const Text(
                    'Remover',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
