// lib/funcionalidades/cliente_ausente/dados/repositorios/cliente_ausente_repository.dart

import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../dominio/modelos/cliente_ausente_model.dart';

class ClienteAusenteRepository {
  final SupabaseClient _supabase = Supabase.instance.client;

  static const _bucket = 'cliente-ausente';

  // =====================================================
  // SALVAR REGISTRO
  // =====================================================

  Future<void> salvar(ClienteAusenteModel model) async {
    await _supabase.from('cliente_ausente').insert(model.toMap());
  }

  // =====================================================
  // UPLOAD DE FOTO
  // =====================================================

  /// [nome] separa as fotos da mesma OS ("local", "casa").
  Future<String> uploadFoto({
    required String ordemServicoId,
    required XFile foto,
    required String nome,
  }) async {
    final bytes = await foto.readAsBytes();

    final arquivo =
        'OS_$ordemServicoId/${nome}_${DateTime.now().millisecondsSinceEpoch}.jpg';

    await _supabase.storage
        .from(_bucket)
        .uploadBinary(
          arquivo,
          bytes,
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'image/jpeg',
          ),
        );

    return _supabase.storage.from(_bucket).getPublicUrl(arquivo);
  }

  // =====================================================
  // STATUS DA OS
  // =====================================================

  Future<void> atualizarStatusOS({required String ordemServicoId}) async {
    await _supabase
        .from('ordens_servico')
        .update({'status': 'CLIENTE AUSENTE'})
        .eq('id', ordemServicoId);
  }

  // =====================================================
  // HISTÓRICO
  // =====================================================

  Future<void> registrarHistorico({
    required String ordemServicoId,
    required String descricao,
  }) async {
    try {
      await _supabase.from('historico_os').insert({
        'ordem_servico_id': ordemServicoId,
        'descricao': descricao,
        'criado_em': DateTime.now().toIso8601String(),
      });
    } catch (_) {
      // O histórico é complemento: a visita já ficou registrada.
    }
  }

  // =====================================================
  // EMPRESA
  // =====================================================

  Future<Map<String, dynamic>> buscarEmpresa(String empresaId) async {
    return await _supabase
        .from('empresas')
        .select('nome, logo_url')
        .eq('id', empresaId)
        .single();
  }

  Future<Map<String, dynamic>> buscarEmpresaDaOS(String ordemServicoId) async {
    final os = await _supabase
        .from('ordens_servico')
        .select('empresa_id')
        .eq('id', ordemServicoId)
        .single();

    final empresaId = os['empresa_id'];

    if (empresaId == null) {
      throw Exception('OS sem empresa vinculada.');
    }

    return await buscarEmpresa(empresaId.toString());
  }

  // =====================================================
  // REGISTRO COMPLETO
  // =====================================================

  Future<void> registrarClienteAusente({
    required ClienteAusenteModel model,
    required String ordemServicoId,
  }) async {
    await salvar(model);

    await atualizarStatusOS(ordemServicoId: ordemServicoId);

    await registrarHistorico(
      ordemServicoId: ordemServicoId,
      descricao: '${model.motivo.rotulo} registrado pelo técnico.',
    );
  }

  // =====================================================
  // PARA O PDF
  // =====================================================

  /// Último registro de visita sem atendimento da OS (null se não houver).
  Future<ClienteAusenteModel?> buscarUltimo(dynamic ordemServicoId) async {
    final r = await _supabase
        .from('cliente_ausente')
        .select()
        .eq('ordem_servico_id', ordemServicoId.toString())
        .order('criado_em', ascending: false)
        .limit(1)
        .maybeSingle();

    return r == null ? null : ClienteAusenteModel.fromMap(r);
  }

  /// Baixa a foto para o PDF. Funciona com bucket público ou privado.
  Future<Uint8List?> baixarFoto(String? url) async {
    final valor = (url ?? '').trim();
    if (valor.isEmpty || valor == 'null') return null;

    try {
      final r = await http.get(Uri.parse(valor));
      if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) return r.bodyBytes;
    } catch (_) {}

    // Bucket privado: pede um link temporário pelo caminho do arquivo.
    try {
      final marca = '/$_bucket/';
      final i = valor.indexOf(marca);
      if (i < 0) return null;

      final caminho = valor.substring(i + marca.length).split('?').first;
      final assinada =
          await _supabase.storage.from(_bucket).createSignedUrl(caminho, 120);

      final r = await http.get(Uri.parse(assinada));
      if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) return r.bodyBytes;
    } catch (_) {}

    return null;
  }
}
