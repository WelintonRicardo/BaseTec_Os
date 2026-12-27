// lib/funcionalidades/cliente_ausente/aplicacao/cliente_ausente_controller.dart

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../dados/repositorios/cliente_ausente_repository.dart';
import '../dominio/modelos/cliente_ausente_model.dart';

/// Uma linha da lista de tentativas na tela.
class TentativaEditavel {
  TentativaEditavel({this.tipo, this.resultado, TimeOfDay? hora})
      : hora = hora ?? TimeOfDay.now();

  String? tipo;
  String? resultado;
  TimeOfDay hora;

  bool get completa => tipo != null && resultado != null;
  bool get vazia => tipo == null && resultado == null;

  String get horaTexto =>
      '${hora.hour.toString().padLeft(2, '0')}:'
      '${hora.minute.toString().padLeft(2, '0')}';
}

class ClienteAusenteController extends ChangeNotifier {
  static const maxTentativas = 4;

  final observacaoController = TextEditingController();
  final enderecoCorretoController = TextEditingController();

  final repository = ClienteAusenteRepository();

  MotivoVisita? motivo;
  String? situacaoLocal;
  int? esperaMin;

  final List<TentativaEditavel> tentativas = [TentativaEditavel()];

  /// Foto 1: o técnico no local.
  XFile? fotoLocal;

  /// Foto 2: a casa (fachada).
  XFile? fotoCasa;

  DateTime? chegadaEm;

  double? latitude;
  double? longitude;
  double? precisaoGps;

  /// null = procurando; texto = aviso para o técnico.
  bool buscandoGps = false;
  String? avisoGps;

  bool get temGps => latitude != null && longitude != null;

  // =====================================================
  // OPÇÕES (mudam conforme o motivo)
  // =====================================================

  static const tiposContato = [
    'Ligação',
    'WhatsApp',
    'SMS',
    'Campainha / interfone',
    'Bati na porta / portão',
    'Falei com vizinho',
  ];

  static const tiposContatoNaoLocalizada = [
    'Ligação',
    'WhatsApp',
    'Pedi a localização por WhatsApp',
    'Perguntei a vizinho / comércio',
    'Conferi o endereço no mapa',
  ];

  static const resultadosContato = [
    'Sem resposta',
    'Caixa postal',
    'Telefone desligado ou fora de área',
    'Número inválido',
    'Não visualizou a mensagem',
    'Atendeu e não está no local',
    'Atendeu e pediu para voltar depois',
  ];

  static const resultadosNaoLocalizada = [
    'Sem resposta',
    'Caixa postal',
    'Telefone desligado ou fora de área',
    'Número inválido',
    'Não visualizou a mensagem',
    'Informou o endereço correto',
    'Não soube informar o endereço',
  ];

  static const situacoesAusente = [
    'Ninguém atendeu no local',
    'Imóvel fechado, sem movimento',
    'Vizinho ou portaria informou que não está',
    'Pessoa no local não pôde autorizar o serviço',
  ];

  static const situacoesNaoLocalizada = [
    'Número não existe na rua',
    'Rua não encontrada',
    'Endereço diferente do cadastrado',
    'Condomínio ou acesso restrito, entrada não liberada',
    'Sem placa ou numeração no local',
  ];

  static const esperas = [10, 15, 20, 30, 45, 60];

  List<String> get opcoesTipo => motivo == MotivoVisita.naoLocalizada
      ? tiposContatoNaoLocalizada
      : tiposContato;

  List<String> get opcoesResultado => motivo == MotivoVisita.naoLocalizada
      ? resultadosNaoLocalizada
      : resultadosContato;

  List<String> get opcoesSituacao => motivo == MotivoVisita.naoLocalizada
      ? situacoesNaoLocalizada
      : situacoesAusente;

  // =====================================================
  // INICIAR
  // =====================================================

  void iniciar() {
    chegadaEm = DateTime.now();
    buscarGps();
  }

  /// Marca o local da visita. Não bloqueia o registro se falhar.
  Future<void> buscarGps() async {
    if (buscandoGps) return;
    buscandoGps = true;
    avisoGps = null;
    notifyListeners();

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw 'Ligue a localização do celular para registrar o local.';
      }

      var permissao = await Geolocator.checkPermission();
      if (permissao == LocationPermission.denied) {
        permissao = await Geolocator.requestPermission();
      }
      if (permissao == LocationPermission.denied ||
          permissao == LocationPermission.deniedForever) {
        throw 'Permita a localização para registrar o local da visita.';
      }

      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );

      latitude = p.latitude;
      longitude = p.longitude;
      precisaoGps = p.accuracy;
    } catch (e) {
      avisoGps = e is String
          ? e
          : 'Não foi possível pegar a localização. Toque para tentar de novo.';
    } finally {
      buscandoGps = false;
      notifyListeners();
    }
  }

  // =====================================================
  // MUDANÇAS NA TELA
  // =====================================================

  void escolherMotivo(MotivoVisita m) {
    if (motivo == m) return;
    motivo = m;

    // As listas mudam com o motivo: o que foi escolhido deixa de valer.
    situacaoLocal = null;
    for (final t in tentativas) {
      t.tipo = null;
      t.resultado = null;
    }
    notifyListeners();
  }

  void escolherSituacao(String? v) {
    situacaoLocal = v;
    notifyListeners();
  }

  void escolherEspera(int? v) {
    esperaMin = v;
    notifyListeners();
  }

  void adicionarTentativa() {
    if (tentativas.length >= maxTentativas) return;
    tentativas.add(TentativaEditavel());
    notifyListeners();
  }

  void removerTentativa(int i) {
    if (tentativas.length <= 1) return;
    tentativas.removeAt(i);
    notifyListeners();
  }

  void mudou() => notifyListeners();

  void definirFotoLocal(XFile? f) {
    fotoLocal = f;
    notifyListeners();
  }

  void definirFotoCasa(XFile? f) {
    fotoCasa = f;
    notifyListeners();
  }

  // =====================================================
  // VALIDAR
  // =====================================================

  /// Texto do primeiro problema, ou null se está tudo certo.
  String? validar() {
    if (motivo == null) {
      return 'Escolha o motivo: cliente ausente ou residência não localizada.';
    }
    if (situacaoLocal == null) {
      return 'Informe o que você encontrou no local.';
    }
    if (esperaMin == null) {
      return 'Informe quanto tempo você aguardou no local.';
    }

    final feitas = tentativas.where((t) => !t.vazia).toList();
    if (feitas.isEmpty) {
      return 'Registre pelo menos uma tentativa de contato.';
    }
    if (feitas.any((t) => !t.completa)) {
      return 'Complete o tipo e o resultado de cada tentativa.';
    }

    if (fotoLocal == null) {
      return 'Tire a foto 1: você no local.';
    }
    if (fotoCasa == null) {
      return 'Tire a foto 2: a casa.';
    }
    return null;
  }

  // =====================================================
  // REGISTRAR
  // =====================================================

  Future<void> registrarAusencia({
    required String ordemServicoId,
    required String tecnicoId,
  }) async {
    final urls = await Future.wait([
      repository.uploadFoto(
        ordemServicoId: ordemServicoId,
        foto: fotoLocal!,
        nome: 'local',
      ),
      repository.uploadFoto(
        ordemServicoId: ordemServicoId,
        foto: fotoCasa!,
        nome: 'casa',
      ),
    ]);

    final empresa = await repository.buscarEmpresaDaOS(ordemServicoId);

    final model = ClienteAusenteModel(
      ordemServicoId: ordemServicoId,
      tecnicoId: tecnicoId,
      observacoes: observacaoController.text.trim(),
      motivo: motivo!,
      situacaoLocal: situacaoLocal!,
      esperaMin: esperaMin,
      enderecoCorreto: motivo == MotivoVisita.naoLocalizada
          ? enderecoCorretoController.text.trim()
          : '',
      tentativas: [
        for (final t in tentativas)
          if (t.completa)
            TentativaContato(
              tipo: t.tipo!,
              resultado: t.resultado!,
              hora: t.horaTexto,
            ),
      ],
      fotoUrl: urls[0],
      fotoCasaUrl: urls[1],
      latitude: latitude,
      longitude: longitude,
      precisaoGps: precisaoGps,
      empresaNome: empresa['nome']?.toString(),
      empresaLogoUrl: empresa['logo_url']?.toString(),
      chegadaEm: chegadaEm,
      dataRegistro: DateTime.now(),
    );

    await repository.registrarClienteAusente(
      model: model,
      ordemServicoId: ordemServicoId,
    );
  }

  /// Mensagem em português para o técnico.
  static String mensagemDeErro(Object e) {
    final t = e.toString();
    final baixo = t.toLowerCase();

    if (baixo.contains('pgrst204') ||
        baixo.contains('could not find the') ||
        baixo.contains('column')) {
      return 'O banco ainda não foi atualizado para o novo cliente ausente. '
          'Peça ao gestor para rodar o 64_cliente_ausente_v2.sql.';
    }
    if (baixo.contains('socket') ||
        baixo.contains('failed host') ||
        baixo.contains('clientexception') ||
        baixo.contains('failed to fetch')) {
      return 'Sem internet. Confira a conexão e toque em registrar de novo.';
    }
    if (baixo.contains('row-level security') || baixo.contains('42501')) {
      return 'Seu acesso não permite registrar nesta OS.';
    }
    return 'Não foi possível registrar. Tente de novo.';
  }

  @override
  void dispose() {
    observacaoController.dispose();
    enderecoCorretoController.dispose();
    super.dispose();
  }
}
