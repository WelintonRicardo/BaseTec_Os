
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sembast/blob.dart';
import 'package:sembast/sembast.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast_web/sembast_web.dart';

class ExecucaoLocalService {
  static Future<Database>? _databaseFuture;

  static final StoreRef<String, Map<String, Object?>> _execucoes =
      stringMapStoreFactory.store('execucoes');

  static final StoreRef<String, Map<String, Object?>> _midias =
      stringMapStoreFactory.store('execucao_midias');

  Future<Database> _obterBanco() {
    _databaseFuture ??= _abrirBanco();
    return _databaseFuture!;
  }

  Future<Database> _abrirBanco() async {
    if (kIsWeb) {
      return databaseFactoryWeb.openDatabase(
        'basetec_execucoes.db',
      );
    }

    final diretorio = await getApplicationSupportDirectory();

    await diretorio.create(recursive: true);

    return databaseFactoryIo.openDatabase(
      '${diretorio.path}/basetec_execucoes.db',
    );
  }

  // =========================================================
  // CRIAR EXECUCAO LOCALMENTE
  // =========================================================

  Future<void> criarExecucaoLocal({
    required String execucaoId,
    required dynamic ordemServicoId,
    required String tecnicoId,
    String? modeloChecklist,
    DateTime? inicioExecucao,
  }) async {
    final banco = await _obterBanco();
    final registro = _execucoes.record(execucaoId);

    final existente = await registro.get(banco);

    if (existente != null) {
      await registro.put(banco, {
        ...existente,
        'execucao_id': execucaoId,
        'ordem_servico_id':
            existente['ordem_servico_id'] ?? ordemServicoId,
        'tecnico_id': existente['tecnico_id'] ?? tecnicoId,
        'modelo_checklist':
            existente['modelo_checklist'] ?? modeloChecklist,
        'inicio_execucao':
            existente['inicio_execucao'] ??
            (inicioExecucao ?? DateTime.now()).toIso8601String(),
        'status_execucao':
            existente['status_execucao'] ?? 'EM_EXECUCAO',
        'execucao_criada_remotamente':
            existente['execucao_criada_remotamente'] ?? false,
        'status_criacao_sincronizacao':
            existente['status_criacao_sincronizacao'] ?? 'pendente',
        'atendimento_iniciado_localmente': true,
        'atualizado_localmente_em': DateTime.now().toIso8601String(),
      });

      return;
    }

    final agora = inicioExecucao ?? DateTime.now();

    await registro.put(banco, {
      'execucao_id': execucaoId,
      'ordem_servico_id': ordemServicoId,
      'tecnico_id': tecnicoId,
      'modelo_checklist': modeloChecklist,
      'inicio_execucao': agora.toIso8601String(),
      'status_execucao': 'EM_EXECUCAO',

      // Controle independente da criação no servidor.
      'execucao_criada_remotamente': false,
      'status_criacao_sincronizacao': 'pendente',

      // O atendimento já pode começar sem internet.
      'atendimento_iniciado_localmente': true,

      // A execução ainda não foi finalizada.
      'finalizado_localmente': false,
      'status_sincronizacao': 'rascunho',

      'tentativas_sincronizacao': 0,
      'salvo_localmente_em': DateTime.now().toIso8601String(),
    });
  }

  // =========================================================
  // SALVAR LAUDO LOCALMENTE
  // =========================================================

  Future<void> salvar({
    required String execucaoId,
    required Map<String, dynamic> dados,
  }) async {
    final banco = await _obterBanco();
    final registro = _execucoes.record(execucaoId);

    final existente = await registro.get(banco);

    final conteudo = <String, Object?>{
      ...?existente,
      ...dados,
      'execucao_id': execucaoId,

      // Preserva os controles de sincronização existentes.
      'status_sincronizacao':
          existente?['status_sincronizacao'] ?? 'rascunho',
      'status_criacao_sincronizacao':
          existente?['status_criacao_sincronizacao'] ?? 'pendente',
      'execucao_criada_remotamente':
          existente?['execucao_criada_remotamente'] ?? false,
      'tentativas_sincronizacao':
          existente?['tentativas_sincronizacao'] ?? 0,

      'salvo_localmente_em': DateTime.now().toIso8601String(),
    };

    await registro.put(banco, conteudo);
  }

  // =========================================================
  // CARREGAR EXECUCAO LOCAL
  // =========================================================

  Future<Map<String, dynamic>?> carregar(
    String execucaoId,
  ) async {
    final banco = await _obterBanco();

    final dados = await _execucoes.record(execucaoId).get(banco);

    if (dados == null) return null;

    return Map<String, dynamic>.from(dados);
  }

    // =========================================================
  // BUSCAR EXECUÇÃO ATIVA POR OS E TÉCNICO
  // =========================================================

  Future<Map<String, dynamic>?> buscarExecucaoAtiva({
    required dynamic ordemServicoId,
    required String tecnicoId,
  }) async {
    final banco = await _obterBanco();
    final registros = await _execucoes.find(banco);

    final candidatos = registros.where((registro) {
      final dados = registro.value;

      final mesmaOS =
          dados['ordem_servico_id']?.toString() ==
          ordemServicoId.toString();

      final mesmoTecnico =
          dados['tecnico_id']?.toString() == tecnicoId;

      final status = (dados['status_execucao'] ?? 'EM_EXECUCAO')
          .toString()
          .trim()
          .toUpperCase()
          .replaceAll(' ', '_');

      final ativa = [
        'EM_EXECUCAO',
        'EM_ANDAMENTO',
        'EM_ATENDIMENTO',
      ].contains(status);

      return mesmaOS &&
          mesmoTecnico &&
          ativa &&
          dados['finalizado_localmente'] != true;
    }).toList();

    if (candidatos.isEmpty) {
      return null;
    }

    candidatos.sort((a, b) {
      final inicioA = DateTime.tryParse(
        a.value['inicio_execucao']?.toString() ?? '',
      );

      final inicioB = DateTime.tryParse(
        b.value['inicio_execucao']?.toString() ?? '',
      );

      if (inicioA == null && inicioB == null) return 0;
      if (inicioA == null) return 1;
      if (inicioB == null) return -1;

      return inicioB.compareTo(inicioA);
    });

    final resultado = Map<String, dynamic>.from(
      candidatos.first.value,
    );

    debugPrint('EXECUÇÃO ATIVA LOCAL ENCONTRADA');
    debugPrint('ID: ${resultado['execucao_id']}');
    debugPrint('OS: ${resultado['ordem_servico_id']}');
    debugPrint('TÉCNICO: ${resultado['tecnico_id']}');

    return resultado;
  }

  // =========================================================
  // LISTAR CRIACOES QUE PRECISAM SER ENVIADAS AO SERVIDOR
  // =========================================================

  Future<List<Map<String, dynamic>>> listarCriacoesPendentes() async {
    final banco = await _obterBanco();

    final registros = await _execucoes.find(banco);

    final pendentes = registros.where((registro) {
      final dados = registro.value;

      final criadaRemotamente =
          dados['execucao_criada_remotamente'] == true;

      final status =
          dados['status_criacao_sincronizacao']?.toString() ??
          'pendente';

      return !criadaRemotamente &&
          (status == 'pendente' ||
              status == 'erro' ||
              status == 'sincronizando');
    });

    return pendentes.map((registro) {
      return Map<String, dynamic>.from(registro.value);
    }).toList();
  }

  // =========================================================
  // CONFIRMAR CRIACAO DA EXECUCAO NO SERVIDOR
  // =========================================================

  Future<void> marcarCriacaoSincronizada({
    required String execucaoId,
  }) async {
    final banco = await _obterBanco();
    final registro = _execucoes.record(execucaoId);

    final dados = await registro.get(banco);

    if (dados == null) {
      throw StateError(
        'Execução local não encontrada: $execucaoId',
      );
    }

    await registro.put(banco, {
      ...dados,
      'execucao_criada_remotamente': true,
      'status_criacao_sincronizacao': 'sincronizado',
      'criada_remotamente_em': DateTime.now().toIso8601String(),
      'ultimo_erro_criacao': null,
    });
  }

  // =========================================================
  // MARCAR FALHA NA CRIACAO REMOTA
  // =========================================================

  Future<void> registrarFalhaCriacao({
    required String execucaoId,
    required String erro,
  }) async {
    final banco = await _obterBanco();
    final registro = _execucoes.record(execucaoId);

    final dados = await registro.get(banco);

    if (dados == null) return;

    final tentativas =
        (dados['tentativas_criacao_sincronizacao'] as num?)?.toInt() ??
        0;

    await registro.put(banco, {
      ...dados,
      'status_criacao_sincronizacao': 'erro',
      'tentativas_criacao_sincronizacao': tentativas + 1,
      'ultimo_erro_criacao': erro,
      'ultima_tentativa_criacao':
          DateTime.now().toIso8601String(),
    });
  }

  // =========================================================
  // MARCAR LAUDO PARA SINCRONIZACAO
  // =========================================================

  Future<void> marcarParaSincronizacao({
    required String execucaoId,
    required int duracaoSegundos,
    required String statusFinal,
  }) async {
    final banco = await _obterBanco();
    final registro = _execucoes.record(execucaoId);

    final dados = await registro.get(banco);

    if (dados == null) {
      throw StateError(
        'Execução $execucaoId não encontrada no armazenamento local.',
      );
    }

    await registro.put(banco, {
      ...dados,
      'status_sincronizacao': 'pendente',
      'status_execucao': 'FINALIZADO',
      'status_final': statusFinal,
      'duracao_segundos': duracaoSegundos,
      'fim_execucao': DateTime.now().toUtc().toIso8601String(),
      'finalizado_localmente': true,
      'finalizado_localmente_em': DateTime.now().toIso8601String(),
      'tentativas_sincronizacao': 0,
      'ultimo_erro_sincronizacao': null,
    });
  }

  // =========================================================
  // LISTAR EXECUCOES FINALIZADAS PENDENTES
  // =========================================================

  Future<List<Map<String, dynamic>>> listarPendentes() async {
    final banco = await _obterBanco();

    final registros = await _execucoes.find(banco);

    final pendentes = registros.where((registro) {
      final dados = registro.value;

      final status =
          dados['status_sincronizacao']?.toString() ?? 'rascunho';

      final finalizado = dados['finalizado_localmente'] == true;

      return finalizado &&
          (status == 'pendente' ||
              status == 'erro' ||
              status == 'sincronizando');
    });

    return pendentes.map((registro) {
      return Map<String, dynamic>.from(registro.value);
    }).toList();
  }

  // =========================================================
  // MARCAR COMO SINCRONIZACAO EM ANDAMENTO
  // =========================================================

  Future<void> marcarSincronizando({
    required String execucaoId,
  }) async {
    final banco = await _obterBanco();
    final registro = _execucoes.record(execucaoId);

    final dados = await registro.get(banco);

    if (dados == null) {
      throw StateError(
        'Execução local não encontrada: $execucaoId',
      );
    }

    await registro.put(banco, {
      ...dados,
      'status_sincronizacao': 'sincronizando',
      'sincronizacao_iniciada_em': DateTime.now().toIso8601String(),
      'ultimo_erro_sincronizacao': null,
    });
  }

  // =========================================================
  // CONFIRMAR SINCRONIZACAO COMPLETA
  // =========================================================

  Future<void> marcarSincronizada({
    required String execucaoId,
  }) async {
    final banco = await _obterBanco();
    final registro = _execucoes.record(execucaoId);

    final dados = await registro.get(banco);

    if (dados == null) {
      throw StateError(
        'Execução local não encontrada: $execucaoId',
      );
    }

    await registro.put(banco, {
      ...dados,
      'status_sincronizacao': 'sincronizado',
      'execucao_criada_remotamente': true,
      'status_criacao_sincronizacao': 'sincronizado',
      'sincronizado_em': DateTime.now().toIso8601String(),
      'ultimo_erro_sincronizacao': null,
    });
  }

  // =========================================================
  // REGISTRAR FALHA NA SINCRONIZACAO
  // =========================================================

  Future<void> registrarFalha({
    required String execucaoId,
    required String erro,
  }) async {
    final banco = await _obterBanco();
    final registro = _execucoes.record(execucaoId);

    final dados = await registro.get(banco);

    if (dados == null) return;

    final tentativas =
        (dados['tentativas_sincronizacao'] as num?)?.toInt() ?? 0;

    await registro.put(banco, {
      ...dados,
      'status_sincronizacao': 'erro',
      'tentativas_sincronizacao': tentativas + 1,
      'ultimo_erro_sincronizacao': erro,
      'ultima_tentativa_sincronizacao':
          DateTime.now().toIso8601String(),
    });
  }

  // =========================================================
  // SALVAR FOTO OU MIDIA
  // =========================================================

  Future<void> salvarMidia({
    required String execucaoId,
    required String nomeArquivo,
    required List<int> bytes,
  }) async {
    final banco = await _obterBanco();

    final chave = '${execucaoId}__$nomeArquivo';

    await _midias.record(chave).put(
      banco,
      {
        'execucao_id': execucaoId,
        'nome_arquivo': nomeArquivo,
        'bytes': Blob.fromList(bytes),
        'salvo_em': DateTime.now().toIso8601String(),
        'sincronizada': false,
      },
    );
  }

  // =========================================================
  // CARREGAR UMA MIDIA
  // =========================================================

  Future<Uint8List?> carregarMidia({
    required String execucaoId,
    required String nomeArquivo,
  }) async {
    final banco = await _obterBanco();

    final chave = '${execucaoId}__$nomeArquivo';

    final dados = await _midias.record(chave).get(banco);

    if (dados == null) return null;

    final bytes = dados['bytes'];

    if (bytes is Blob) {
      return bytes.bytes;
    }

    if (bytes is List) {
      return Uint8List.fromList(
        List<int>.from(bytes),
      );
    }

    return null;
  }

  // =========================================================
  // CARREGAR TODAS AS MIDIAS DE UMA EXECUCAO
  // =========================================================

  Future<Map<String, Uint8List>> carregarTodasMidias(
    String execucaoId,
  ) async {
    final banco = await _obterBanco();

    final registros = await _midias.find(banco);

    final resultado = <String, Uint8List>{};

    for (final registro in registros) {
      final dados = registro.value;

      if (dados['execucao_id'] != execucaoId) continue;

      final nomeArquivo = dados['nome_arquivo']?.toString();

      if (nomeArquivo == null) continue;

      final bytes = dados['bytes'];

      if (bytes is Blob) {
        resultado[nomeArquivo] = bytes.bytes;
      } else if (bytes is List) {
        resultado[nomeArquivo] = Uint8List.fromList(
          List<int>.from(bytes),
        );
      }
    }

    return resultado;
  }

  // =========================================================
  // VERIFICAR SE A EXECUCAO EXISTE LOCALMENTE
  // =========================================================

  Future<bool> existe(String execucaoId) async {
    final banco = await _obterBanco();

    final dados = await _execucoes.record(execucaoId).get(banco);

    return dados != null;
  }

  // =========================================================
  // EXCLUIR EXECUCAO E TODAS AS MIDIAS
  // =========================================================

  Future<void> excluir(String execucaoId) async {
    final banco = await _obterBanco();

    final dados = await _execucoes.record(execucaoId).get(banco);

    // Protege execuções que ainda não foram sincronizadas.
    if (dados != null &&
        (dados['finalizado_localmente'] == true ||
            dados['execucao_criada_remotamente'] != true)) {
      final status =
          dados['status_sincronizacao']?.toString() ?? 'rascunho';

      if (status != 'sincronizado') {
        throw StateError(
          'Esta execução ainda possui dados pendentes de sincronização.',
        );
      }
    }

    final registrosMidia = await _midias.find(banco);

    for (final registro in registrosMidia) {
      final pertenceAExecucao =
          registro.value['execucao_id'] == execucaoId ||
          registro.key.startsWith('${execucaoId}__');

      if (pertenceAExecucao) {
        await _midias.record(registro.key).delete(banco);
      }
    }

    await _execucoes.record(execucaoId).delete(banco);
  }
}
