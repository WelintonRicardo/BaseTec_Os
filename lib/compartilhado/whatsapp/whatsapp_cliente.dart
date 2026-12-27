// lib/compartilhado/whatsapp/whatsapp_cliente.dart
//
// Aviso ao cliente pelo WhatsApp (Business ou comum) do próprio celular do
// técnico: o app abre a conversa com a mensagem pronta e o técnico só toca em
// "Enviar". Sem custo e sem API: é o caminho oficial do WhatsApp (link wa.me).

import 'package:android_intent_plus/android_intent.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../funcionalidades/rota/config_rotas.dart';
import '../../funcionalidades/rota/servicos/distancias_reais.dart';
import '../tema_cores.dart';

enum MensagemWhatsapp { aCaminho, cheguei, atraso, concluido }

/// Qual WhatsApp do aparelho envia o aviso ao cliente.
/// automatico = WhatsApp Business se estiver instalado, senão o comum.
enum AppWhatsapp { automatico, business, comum }

class WhatsappCliente {
  static const _camposTelefone = [
    'telefone',
    'celular',
    'telefone_cliente',
    'whatsapp',
  ];

  static String? _nomeTecnico;
  static String? _nomeEmpresa;

  /// Devolve o telefone só com dígitos e com DDI 55, ou null se não servir.
  static String? normalizarTelefone(dynamic bruto) {
    var d = (bruto ?? '').toString().replaceAll(RegExp(r'\D'), '');
    if (d.isEmpty) return null;

    d = d.replaceFirst(RegExp(r'^0+'), '');

    if (d.length == 10 || d.length == 11) d = '55$d';

    if (d.length < 12 || d.length > 13 || !d.startsWith('55')) return null;

    return d;
  }

  static String? telefoneDaOs(Map<String, dynamic> os) {
    for (final campo in _camposTelefone) {
      final t = normalizarTelefone(os[campo]);
      if (t != null) return t;
    }
    return null;
  }

  static bool temTelefone(Map<String, dynamic> os) => telefoneDaOs(os) != null;

  static String _texto(dynamic v) {
    final t = (v ?? '').toString().trim();
    return t == 'null' ? '' : t;
  }

  static String _primeiroNome(String completo) {
    if (completo.isEmpty) return '';
    final p = completo.split(RegExp(r'\s+')).first.toLowerCase();
    return p.isEmpty ? '' : p[0].toUpperCase() + p.substring(1);
  }

  static String _hora(dynamic v) {
    final d = DateTime.tryParse(_texto(v))?.toLocal();
    if (d == null) return '';
    return '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  static Future<void> _carregarIdentidade() async {
    if (_nomeTecnico != null && _nomeEmpresa != null) return;

    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return;

      final t = await Supabase.instance.client
          .from('tecnicos')
          .select('nome, empresa_id')
          .eq('user_id', uid)
          .maybeSingle();

      _nomeTecnico = _texto(t?['nome']);

      if (t?['empresa_id'] != null) {
        final e = await Supabase.instance.client
            .from('empresas')
            .select('nome')
            .eq('id', t!['empresa_id'])
            .maybeSingle();

        _nomeEmpresa = _texto(e?['nome']);
      }
    } catch (e) {
      debugPrint('WHATSAPP: não foi possível carregar identidade: $e');
    }
  }

  /// Monta o texto. Cada empresa poderá ter textos próprios no futuro.
  static String montarMensagem(
    MensagemWhatsapp tipo,
    Map<String, dynamic> os, {
    String tecnico = '',
    String empresa = '',
  }) {
    final cliente = _primeiroNome(
      _texto(os['nome_segurado']).isNotEmpty
          ? _texto(os['nome_segurado'])
          : _texto(os['cliente']),
    );
    final numero = _texto(os['numero_os']).isNotEmpty
        ? _texto(os['numero_os'])
        : _texto(os['numero_assistencia']);
    final hora = _hora(os['previsao_chegada'] ?? os['janela_inicio_agendada']);

    final saudacao = cliente.isEmpty ? 'Olá!' : 'Olá, $cliente!';
    final quem = [
      if (tecnico.isNotEmpty) 'Aqui é $tecnico',
      if (empresa.isNotEmpty) 'da $empresa',
    ].join(' ');
    final apresentacao = quem.isEmpty ? '' : '$quem. ';
    final refOs = numero.isEmpty ? '' : ' (OS $numero)';

    switch (tipo) {
      case MensagemWhatsapp.aCaminho:
        return '$saudacao $apresentacao'
            'Estou a caminho do seu atendimento$refOs.'
            '${hora.isEmpty ? '' : ' Previsão de chegada: $hora.'}'
            ' Qualquer coisa, é só me chamar por aqui.';

      case MensagemWhatsapp.cheguei:
        return '$saudacao $apresentacao'
            'Acabei de chegar ao local para o atendimento$refOs.';

      case MensagemWhatsapp.atraso:
        return '$saudacao $apresentacao'
            'Vou me atrasar um pouco para o seu atendimento$refOs. '
            'Peço desculpas pelo transtorno e já aviso a nova previsão '
            'assim que possível.';

      case MensagemWhatsapp.concluido:
        return '$saudacao $apresentacao'
            'O atendimento$refOs foi concluído. '
            'Obrigado pela confiança! Se precisar de algo, é só chamar.';
    }
  }

  // ---------------------------------------------------------------
  // Qual WhatsApp usar (vale para este aparelho)
  // ---------------------------------------------------------------

  static const _chavePreferencia = 'basetec_whatsapp_app';
  static const _pacoteComum = 'com.whatsapp';
  static const _pacoteBusiness = 'com.whatsapp.w4b';

  static bool get _androidNativo =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<AppWhatsapp> preferencia() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString(_chavePreferencia);

      return AppWhatsapp.values.firstWhere(
        (a) => a.name == v,
        orElse: () => AppWhatsapp.automatico,
      );
    } catch (_) {
      return AppWhatsapp.automatico;
    }
  }

  static Future<void> definirPreferencia(AppWhatsapp app) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_chavePreferencia, app.name);
    } catch (e) {
      debugPrint('WHATSAPP: não foi possível salvar a preferência: $e');
    }
  }

  static AndroidIntent _intentPara(Uri uri, String pacote) => AndroidIntent(
        action: 'action_view',
        data: uri.toString(),
        package: pacote,
      );

  static Future<bool> _instalado(Uri uri, String pacote) async {
    try {
      return (await _intentPara(uri, pacote).canResolveActivity()) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// No Android, abre direto no WhatsApp escolhido (Business por padrão).
  /// Devolve false se nenhum dos dois estiver instalado.
  static Future<bool> _abrirNoAndroid(BuildContext context, Uri uri) async {
    final pref = await preferencia();

    final ordem = pref == AppWhatsapp.comum
        ? [_pacoteComum, _pacoteBusiness]
        : [_pacoteBusiness, _pacoteComum];

    for (var i = 0; i < ordem.length; i++) {
      final pacote = ordem[i];

      if (!await _instalado(uri, pacote)) continue;

      // Escolheu um app específico, mas ele não está instalado.
      if (i == 1 && pref != AppWhatsapp.automatico && context.mounted) {
        _aviso(
          context,
          pref == AppWhatsapp.business
              ? 'O WhatsApp Business não está instalado neste aparelho. '
                  'Abrindo o WhatsApp comum.'
              : 'O WhatsApp comum não está instalado neste aparelho. '
                  'Abrindo o WhatsApp Business.',
        );
      }

      try {
        await _intentPara(uri, pacote).launch();
        return true;
      } catch (e) {
        debugPrint('WHATSAPP: falha ao abrir $pacote: $e');
      }
    }

    return false;
  }

  /// Abre o WhatsApp com a mensagem pronta. Devolve false se não conseguiu.
  static Future<bool> abrir(
    BuildContext context,
    Map<String, dynamic> os,
    MensagemWhatsapp tipo,
  ) async {
    final telefone = telefoneDaOs(os);

    if (telefone == null) {
      _aviso(context, 'Esta OS não tem um telefone válido do cliente.');
      return false;
    }

    await _carregarIdentidade();

    final texto = montarMensagem(
      tipo,
      os,
      tecnico: _nomeTecnico ?? '',
      empresa: _nomeEmpresa ?? '',
    );

    if (!context.mounted) return false;
    return _abrirConversa(context, telefone, texto);
  }

  /// Abre a conversa com um texto livre (ex.: envio de orçamento).
  static Future<bool> abrirTexto(
    BuildContext context,
    String telefone,
    String texto,
  ) async {
    final numero = normalizarTelefone(telefone);

    if (numero == null) {
      _aviso(context, 'O telefone do cliente não é válido.');
      return false;
    }

    return _abrirConversa(context, numero, texto);
  }

  static Future<bool> _abrirConversa(
    BuildContext context,
    String telefone,
    String texto,
  ) async {
    final uri = Uri.parse(
      'https://wa.me/$telefone?text=${Uri.encodeComponent(texto)}',
    );

    try {
      if (_androidNativo && await _abrirNoAndroid(context, uri)) {
        return true;
      }

      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (!ok && context.mounted) {
        _aviso(context, 'Não foi possível abrir o WhatsApp neste aparelho.');
      }

      return ok;
    } catch (e) {
      if (context.mounted) {
        _aviso(context, 'Não foi possível abrir o WhatsApp: $e');
      }
      return false;
    }
  }

  static void _aviso(BuildContext context, String texto) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  // ===================================================
  // MENSAGENS RÁPIDAS (a caminho, atraso, em frente à casa)
  // ===================================================

  static int _minutosPrevistos(Map<String, dynamic> os) {
    int arredondar(num m) => (((m.round() + 4) ~/ 5) * 5).clamp(5, 180);

    final trecho = num.tryParse(_texto(os['minutos_trecho'])) ?? 0;

    // Só depois de sair a previsão de chegada diz quanto falta. Antes disso
    // ela é o horário da agenda e daria um tempo muito maior que a viagem.
    final aCaminho = _texto(os['status'])
            .toUpperCase()
            .replaceAll('_', ' ') ==
        'EM DESLOCAMENTO';

    if (aCaminho) {
      final prev = DateTime.tryParse(_texto(os['previsao_chegada']))?.toLocal();
      final m = prev?.difference(DateTime.now()).inMinutes ?? 0;
      if (m > 0) return arredondar(m);
    }

    return trecho > 0 ? arredondar(trecho) : 15;
  }

  /// 45 -> "45 min"; 95 -> "1h35".
  static String _duracao(int m) {
    if (m < 60) return '$m min';
    final resto = m % 60;
    return resto == 0
        ? '${m ~/ 60}h'
        : '${m ~/ 60}h${resto.toString().padLeft(2, '0')}';
  }

  /// Tempo de viagem (min) e km da posição atual do técnico até o cliente.
  /// Usa a distância real por estrada quando disponível e a velocidade média
  /// configurada pela empresa. Null se faltar GPS ou coordenada da OS.
  static Future<({int minutos, double km})?> tempoAteCliente(
    Map<String, dynamic> os,
  ) async {
    try {
      final lat = double.tryParse(_texto(os['latitude_local']));
      final lng = double.tryParse(_texto(os['longitude_local']));
      if (lat == null || lng == null) return null;

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return null;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
        ),
      ).timeout(const Duration(seconds: 10));

      await ConfigRotaEmpresa.carregar();
      final vel = ConfigRotaEmpresa.atual.velocidadeKmh;

      await DistanciasReais.instancia.carregar([
        (lat: pos.latitude, lng: pos.longitude),
        (lat: lat, lng: lng),
      ]);

      var km = DistanciasReais.instancia.km(
        pos.latitude,
        pos.longitude,
        lat,
        lng,
      );

      // Sem rota real: linha reta x 1,4 (mesma estimativa do planejador).
      km ??= Geolocator.distanceBetween(
            pos.latitude,
            pos.longitude,
            lat,
            lng,
          ) /
          1000 *
          1.4;

      final minutos = math.max(1, (km / (vel <= 0 ? 40 : vel) * 60).round());
      return (minutos: minutos, km: km);
    } catch (e) {
      debugPrint('WHATSAPP: não foi possível calcular o tempo até o cliente: $e');
      return null;
    }
  }

  static String _textoRapido(
    String tipo,
    Map<String, dynamic> os, {
    required int minutos,
    required String tecnico,
    required String empresa,
  }) {
    final cliente = _primeiroNome(
      _texto(os['nome_segurado']).isNotEmpty
          ? _texto(os['nome_segurado'])
          : _texto(os['cliente']),
    );
    final numero = _texto(os['numero_os']).isNotEmpty
        ? _texto(os['numero_os'])
        : _texto(os['numero_assistencia']);

    final saudacao = cliente.isEmpty ? 'Olá!' : 'Olá, $cliente!';
    final quem = [
      if (tecnico.isNotEmpty) 'Aqui é $tecnico',
      if (empresa.isNotEmpty) 'da $empresa',
    ].join(' ');
    final ap = quem.isEmpty ? '' : '$quem. ';
    final ref = numero.isEmpty ? '' : ' (OS $numero)';

    final quando = DateTime.now().add(Duration(minutes: minutos));
    final hh = '${quando.hour.toString().padLeft(2, '0')}:'
        '${quando.minute.toString().padLeft(2, '0')}';

    switch (tipo) {
      case 'caminho':
        return '$saudacao ${ap}Já estou a caminho do seu atendimento$ref. '
            'Chego em aproximadamente ${_duracao(minutos)} (por volta das $hh). '
            'Qualquer coisa, é só me chamar por aqui.';
      case 'atraso':
        return '$saudacao ${ap}Vou me atrasar cerca de ${_duracao(minutos)} '
            'para o seu atendimento$ref. Peço desculpas pelo transtorno.';
      default:
        return '$saudacao ${ap}Estou em frente à residência para o '
            'atendimento$ref. Pode me receber, por favor?';
    }
  }

  /// Folha de mensagens rápidas para o técnico avisar o cliente.
  static Future<void> mostrarRapidas(
    BuildContext context,
    Map<String, dynamic> os,
  ) async {
    final telefone = telefoneDaOs(os);
    if (telefone == null) {
      _aviso(context, 'Esta OS não tem um telefone válido do cliente.');
      return;
    }

    await _carregarIdentidade();
    if (!context.mounted) return;

    var eta = _minutosPrevistos(os);
    var atraso = 15;
    var calculando = true;
    double? kmCliente;
    var aberto = true;
    void Function(void Function())? atualizar;

    // Calcula o tempo até o cliente pelo GPS, sem travar a abertura da folha.
    tempoAteCliente(os).then((r) {
      calculando = false;
      if (r != null) {
        eta = r.minutos;
        kmCliente = r.km;
      }
      if (aberto) atualizar?.call(() {});
    });

    List<int> opcoes(int atual, List<int> base) =>
        ({...base, atual}.toList()..sort());

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppCores.cardEscuro,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setLocal) {
          atualizar = setLocal;

          Widget chips(int atual, List<int> base, void Function(int) aoEscolher) {
            return Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final m in opcoes(atual, base))
                  ChoiceChip(
                    label: Text(_duracao(m)),
                    selected: m == atual,
                    selectedColor: const Color(0xFF3B82F6),
                    checkmarkColor: Colors.white,
                    labelStyle: const TextStyle(color: Colors.white),
                    onSelected: (_) => setLocal(() => aoEscolher(m)),
                  ),
              ],
            );
          }

          Future<void> enviar(String tipo, int minutos) async {
            Navigator.pop(sheet);
            await abrirTexto(
              context,
              telefone,
              _textoRapido(
                tipo,
                os,
                minutos: minutos,
                tecnico: _nomeTecnico ?? '',
                empresa: _nomeEmpresa ?? '',
              ),
            );
          }

          Widget bloco(
            IconData icone,
            String titulo,
            String sub,
            Widget? meio,
            String tipo,
            int minutos,
          ) {
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppCores.superficie,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppCores.bordaEscura),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icone, color: const Color(0xFF25D366)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              titulo,
                              style: const TextStyle(
                                color: AppCores.textoBranco,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              sub,
                              style: const TextStyle(
                                color: AppCores.textoSecundario,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (meio != null) ...[
                    const SizedBox(height: 10),
                    meio,
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF25D366),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => enviar(tipo, minutos),
                      icon: const Icon(Icons.chat_rounded, size: 18),
                      label: const Text('Enviar no WhatsApp'),
                    ),
                  ),
                ],
              ),
            );
          }

          return SafeArea(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Mensagens rápidas',
                      style: TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'O WhatsApp abre com a mensagem pronta. É só enviar.',
                      style: TextStyle(color: AppCores.textoSecundario),
                    ),
                    const SizedBox(height: 12),
                    bloco(
                      Icons.directions_car_rounded,
                      'Já estou a caminho',
                      calculando
                          ? 'Calculando o tempo até o cliente...'
                          : kmCliente != null
                              ? 'Pelo GPS: cerca de ${_duracao(eta)} '
                                  '(${kmCliente!.toStringAsFixed(1).replaceAll('.', ',')} km até o cliente)'
                              : 'Confira o tempo antes de enviar',
                      chips(eta, const [5, 10, 15, 20, 30, 45, 60],
                          (m) => eta = m),
                      'caminho',
                      eta,
                    ),
                    bloco(
                      Icons.schedule_rounded,
                      'Vou me atrasar',
                      'Avisa quantos minutos de atraso',
                      chips(atraso, const [10, 15, 20, 30, 45, 60],
                          (m) => atraso = m),
                      'atraso',
                      atraso,
                    ),
                    bloco(
                      Icons.home_rounded,
                      'Estou em frente à residência',
                      'Avisa que você já está na porta',
                      null,
                      'frente',
                      0,
                    ),
                    Center(
                      child: TextButton(
                        onPressed: () {
                          Navigator.pop(sheet);
                          mostrarOpcoes(context, os);
                        },
                        child: const Text('Outras mensagens'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    aberto = false;
  }

  /// Folha com as mensagens prontas (a escolha abre o WhatsApp).
  static Future<void> mostrarOpcoes(
    BuildContext context,
    Map<String, dynamic> os,
  ) async {
    var escolhido = await preferencia();

    if (!context.mounted) return;

    Widget item(
      BuildContext sheet,
      IconData icone,
      String titulo,
      String sub,
      MensagemWhatsapp tipo,
    ) {
      return ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFF25D366).withValues(alpha: 0.18),
          child: Icon(icone, color: const Color(0xFF25D366)),
        ),
        title: Text(titulo,
            style: const TextStyle(
                color: AppCores.textoBranco, fontWeight: FontWeight.w700)),
        subtitle: Text(sub,
            style: const TextStyle(color: AppCores.textoSecundario)),
        onTap: () {
          Navigator.pop(sheet);
          abrir(context, os, tipo);
        },
      );
    }

    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppCores.cardEscuro,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Avisar cliente no WhatsApp',
                    style: TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 18,
                        fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'O WhatsApp abre com a mensagem pronta. É só tocar em enviar.',
                    style: TextStyle(color: AppCores.textoSecundario),
                  ),
                ),
              ),
              item(sheet, Icons.directions_car_rounded, 'Estou a caminho',
                  'Com a previsão de chegada', MensagemWhatsapp.aCaminho),
              item(sheet, Icons.place_rounded, 'Cheguei ao local',
                  'Avisa que você já chegou', MensagemWhatsapp.cheguei),
              item(sheet, Icons.schedule_rounded, 'Vou me atrasar',
                  'Pede desculpas e promete nova previsão', MensagemWhatsapp.atraso),
              item(sheet, Icons.check_circle_rounded, 'Atendimento concluído',
                  'Agradece e encerra', MensagemWhatsapp.concluido),
              if (_androidNativo) ...[
                const Divider(color: AppCores.bordaEscura, height: 24),
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 0, 12, 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Enviar usando (neste aparelho)',
                      style: TextStyle(
                          color: AppCores.textoSecundario,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final op in const [
                          (AppWhatsapp.automatico, 'Automático'),
                          (AppWhatsapp.business, 'WhatsApp Business'),
                          (AppWhatsapp.comum, 'WhatsApp'),
                        ])
                          ChoiceChip(
                            label: Text(op.$2),
                            selected: escolhido == op.$1,
                            selectedColor: const Color(0xFF25D366)
                                .withValues(alpha: 0.30),
                            labelStyle: const TextStyle(
                                color: AppCores.textoBranco),
                            onSelected: (_) {
                              setSheet(() => escolhido = op.$1);
                              definirPreferencia(op.$1);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 6, 12, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Automático usa o WhatsApp Business quando estiver '
                      'instalado.',
                      style: TextStyle(
                          color: AppCores.textoSecundario, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      ),
    );
  }
}
