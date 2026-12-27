// lib/funcionalidades/nfse/aplicacao/nfse_controller.dart

import 'package:flutter/foundation.dart';

import '../dados/nfse_modelos.dart';
import '../dados/nfse_repositorio.dart';
import '../dados/nfse_seguradora_modelos.dart';

enum PeriodoNfse { esteMes, mesAnterior, ultimos90, esteAno, tudo }

extension PeriodoNfseX on PeriodoNfse {
  String get rotulo {
    switch (this) {
      case PeriodoNfse.esteMes:
        return 'Este mês';
      case PeriodoNfse.mesAnterior:
        return 'Mês anterior';
      case PeriodoNfse.ultimos90:
        return 'Últimos 90 dias';
      case PeriodoNfse.esteAno:
        return 'Este ano';
      case PeriodoNfse.tudo:
        return 'Tudo';
    }
  }

  /// Intervalo [inicio, fim). Null em "tudo".
  (DateTime, DateTime)? get intervalo {
    final agora = DateTime.now();
    final hoje = DateTime(agora.year, agora.month, agora.day);

    switch (this) {
      case PeriodoNfse.esteMes:
        return (
          DateTime(agora.year, agora.month, 1),
          DateTime(agora.year, agora.month + 1, 1),
        );
      case PeriodoNfse.mesAnterior:
        return (
          DateTime(agora.year, agora.month - 1, 1),
          DateTime(agora.year, agora.month, 1),
        );
      case PeriodoNfse.ultimos90:
        return (
          hoje.subtract(const Duration(days: 90)),
          hoje.add(const Duration(days: 1)),
        );
      case PeriodoNfse.esteAno:
        return (DateTime(agora.year, 1, 1), DateTime(agora.year + 1, 1, 1));
      case PeriodoNfse.tudo:
        return null;
    }
  }
}

class MesNfse {
  final DateTime mes;
  final double valor;
  final int quantidade;

  const MesNfse(this.mes, this.valor, this.quantidade);
}

class ClienteNfse {
  final String nome;
  final double valor;
  final int quantidade;

  const ClienteNfse(this.nome, this.valor, this.quantidade);
}

class RelatorioNfse {
  final int emitidas;
  final int canceladas;
  final int pendentes;
  final double faturamento;
  final double iss;
  final double ticketMedio;
  final List<MesNfse> meses;
  final List<ClienteNfse> topClientes;

  const RelatorioNfse({
    required this.emitidas,
    required this.canceladas,
    required this.pendentes,
    required this.faturamento,
    required this.iss,
    required this.ticketMedio,
    required this.meses,
    required this.topClientes,
  });
}

class NfseController extends ChangeNotifier {
  final NfseRepositorio _repo = NfseRepositorio();

  NfseRepositorio get repositorio => _repo;

  NfseConfig? config;
  List<NfseNota> notas = [];

  bool carregando = true;
  String? erro;

  // ----------------------------------------------------------
  // CARGA
  // ----------------------------------------------------------

  Future<void> carregar() async {
    carregando = true;
    erro = null;
    notifyListeners();

    try {
      final resultados = await Future.wait([
        _repo.obterConfig(),
        _repo.listarNotas(),
      ]);

      config = resultados[0] as NfseConfig?;
      notas = resultados[1] as List<NfseNota>;
    } catch (e) {
      erro = _mensagem(e);
    } finally {
      carregando = false;
      notifyListeners();
    }
  }

  Future<void> recarregarNotas() async {
    try {
      notas = await _repo.listarNotas();
      erro = null;
    } catch (e) {
      erro = _mensagem(e);
    }

    notifyListeners();
  }

  String _mensagem(Object e) {
    var t = e.toString().replaceFirst('Exception: ', '');

    if (t.contains('PGRST202') ||
        t.contains('nfse_salvar_seguradora') ||
        t.contains('nfse_os_para_faturar')) {
      if (t.contains('Could not find') || t.contains('PGRST202')) {
        return 'Falta atualizar o banco para notas de seguradora. '
            'Rode o arquivo 62_nfse_seguradora.sql no Supabase.';
      }
    }

    // Mensagem limpa dos erros do banco (ex.: "OS 123: peças já estão em
    // outra nota.").
    final m = RegExp(r'message: (.*?)(?:, code:|, details:|\))').firstMatch(t);

    if (m != null && m.group(1)!.trim().isNotEmpty) t = m.group(1)!.trim();

    if (t.contains('42P01') || t.contains('nfse_notas') &&
        t.contains('does not exist')) {
      return 'As tabelas da NFS-e ainda não foram criadas no banco. '
          'Rode o arquivo 61_nfse.sql no Supabase.';
    }

    return t;
  }

  String mensagemDe(Object e) => _mensagem(e);

  NfseConfig get configAtual => config ?? const NfseConfig();

  bool get configCompleta => config != null && config!.completa;

  // ----------------------------------------------------------
  // AÇÕES
  // ----------------------------------------------------------

  Future<void> salvarConfig(NfseConfig nova) async {
    await _repo.salvarConfig(nova);
    config = nova;
    notifyListeners();
  }

  Future<NfseNota> salvarNota(NfseNota nota, {String? id}) async {
    final salva = id == null
        ? await _repo.criarNota(nota)
        : await _repo.atualizarNota(id, nota.toMap());

    await recarregarNotas();

    return salva;
  }

  Future<NfseNota> salvarSeguradora({
    String? id,
    required Map<String, dynamic> nota,
    required List<Map<String, dynamic>> itens,
  }) async {
    final salva = await _repo.salvarSeguradora(
      id: id,
      nota: nota,
      itens: itens,
    );

    await recarregarNotas();

    return salva;
  }

  Future<void> excluirRascunho(String id) async {
    await _repo.excluirRascunho(id);
    await recarregarNotas();
  }

  Future<void> registrarEmissao({
    required String id,
    required String numeroNfse,
    required DateTime dataEmissao,
    String codigoVerificacao = '',
    String link = '',
  }) async {
    await _repo.registrarEmissao(
      id: id,
      numeroNfse: numeroNfse,
      dataEmissao: dataEmissao,
      codigoVerificacao: codigoVerificacao,
      link: link,
    );

    await recarregarNotas();
  }

  Future<void> cancelar(String id, String motivo) async {
    await _repo.cancelar(id, motivo);
    await recarregarNotas();
  }

  // ----------------------------------------------------------
  // CONSULTAS
  // ----------------------------------------------------------

  List<NfseNota> get recentes => notas.take(5).toList();

  int contar(NfseStatus status) =>
      notas.where((n) => n.status == status).length;

  List<NfseNota> filtrar({
    String busca = '',
    NfseStatus? status,
    PeriodoNfse periodo = PeriodoNfse.tudo,
  }) {
    final termo = busca.trim().toLowerCase();
    final intervalo = periodo.intervalo;

    return notas.where((n) {
      if (status != null && n.status != status) return false;

      if (intervalo != null) {
        final d = n.dataReferencia?.toLocal();

        if (d == null || d.isBefore(intervalo.$1) || !d.isBefore(intervalo.$2)) {
          return false;
        }
      }

      if (termo.isEmpty) return true;

      return n.tomadorNome.toLowerCase().contains(termo) ||
          n.numeroNfse.toLowerCase().contains(termo) ||
          n.rotuloNumero.toLowerCase().contains(termo) ||
          NfseFmt.digitos(n.tomadorDocumento).contains(termo) ||
          (n.numeroOs ?? '').toLowerCase().contains(termo) ||
          n.descricaoServico.toLowerCase().contains(termo);
    }).toList();
  }

  RelatorioNfse relatorio(PeriodoNfse periodo) {
    final intervalo = periodo.intervalo;

    bool dentro(NfseNota n) {
      if (intervalo == null) return true;

      final d = n.dataReferencia?.toLocal();

      return d != null && !d.isBefore(intervalo.$1) && d.isBefore(intervalo.$2);
    }

    final noPeriodo = notas.where(dentro).toList();

    final emitidas =
        noPeriodo.where((n) => n.status == NfseStatus.emitida).toList();

    final canceladas =
        noPeriodo.where((n) => n.status == NfseStatus.cancelada).length;

    final pendentes = noPeriodo
        .where((n) =>
            n.status == NfseStatus.pronta ||
            n.status == NfseStatus.enviando ||
            n.status == NfseStatus.rejeitada)
        .length;

    final faturamento =
        emitidas.fold<double>(0, (a, n) => a + n.valorServicos);

    final iss = emitidas.fold<double>(0, (a, n) => a + n.valorIss);

    final porMes = <DateTime, List<NfseNota>>{};

    for (final n in emitidas) {
      final d = (n.dataReferencia ?? DateTime.now()).toLocal();

      porMes.putIfAbsent(DateTime(d.year, d.month), () => []).add(n);
    }

    final meses = porMes.entries
        .map((e) => MesNfse(
              e.key,
              e.value.fold<double>(0, (a, n) => a + n.valorServicos),
              e.value.length,
            ))
        .toList()
      ..sort((a, b) => a.mes.compareTo(b.mes));

    final porCliente = <String, List<NfseNota>>{};

    for (final n in emitidas) {
      porCliente.putIfAbsent(n.tomadorNome, () => []).add(n);
    }

    final top = porCliente.entries
        .map((e) => ClienteNfse(
              e.key,
              e.value.fold<double>(0, (a, n) => a + n.valorServicos),
              e.value.length,
            ))
        .toList()
      ..sort((a, b) => b.valor.compareTo(a.valor));

    return RelatorioNfse(
      emitidas: emitidas.length,
      canceladas: canceladas,
      pendentes: pendentes,
      faturamento: faturamento,
      iss: iss,
      ticketMedio: emitidas.isEmpty ? 0 : faturamento / emitidas.length,
      meses: meses,
      topClientes: top.take(5).toList(),
    );
  }
}
