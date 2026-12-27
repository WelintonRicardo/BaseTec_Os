// lib/compartilhado/atualizacao/atualizacao_app.dart
//
// Aviso de nova versão do APK (só no app Android; a versão web se atualiza
// sozinha a cada publicação). O número da versão vem do build:
//   flutter build apk --release --dart-define=APP_BUILD=<número>
// (o script publicar.ps1 já faz isso).

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';
import 'package:url_launcher/url_launcher.dart';

import '../tema_cores.dart';

class AtualizacaoApp {
  static const int buildAtual = int.fromEnvironment('APP_BUILD', defaultValue: 0);

  static const String urlVersao =
      'https://www.basetecos.com.br/download/version.json';

  static bool _verificado = false;

  static Future<void> verificar(BuildContext context) async {
    if (_verificado) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (buildAtual <= 0) return; // build de desenvolvimento

    _verificado = true;

    try {
      final r = await http
          .get(Uri.parse('$urlVersao?t=${DateTime.now().millisecondsSinceEpoch}'))
          .timeout(const Duration(seconds: 12));

      if (r.statusCode != 200) return;

      final dados = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final novo = int.tryParse(dados['versionCode'].toString()) ?? 0;

      if (novo <= buildAtual) return;

      final apk = (dados['apkUrl'] ?? '').toString();
      if (apk.isEmpty || !context.mounted) return;

      final obrigatoria = dados['obrigatoria'] == true;
      final notas = (dados['notas'] ?? '').toString().trim();
      final nome = (dados['versionName'] ?? '').toString();
      final sha = (dados['sha256'] ?? '').toString().trim().toLowerCase();

      await showDialog<void>(
        context: context,
        barrierDismissible: !obrigatoria,
        builder: (c) => PopScope(
          canPop: !obrigatoria,
          child: _DialogAtualizacao(
            apk: apk,
            sha256: sha,
            nome: nome,
            notas: notas,
            obrigatoria: obrigatoria,
          ),
        ),
      );
    } catch (e) {
      debugPrint('ATUALIZAÇÃO: não foi possível conferir a versão: $e');
    }
  }
}

/// Baixa o APK dentro do próprio app (com barra de progresso) e abre o
/// instalador do Android direto: sem arquivo perdido nas pastas.
class _DialogAtualizacao extends StatefulWidget {
  const _DialogAtualizacao({
    required this.apk,
    required this.sha256,
    required this.nome,
    required this.notas,
    required this.obrigatoria,
  });

  final String apk;
  final String sha256;
  final String nome;
  final String notas;
  final bool obrigatoria;

  @override
  State<_DialogAtualizacao> createState() => _DialogAtualizacaoState();
}

enum _Fase { inicio, baixando, instalando, erro }

class _DialogAtualizacaoState extends State<_DialogAtualizacao> {
  StreamSubscription<OtaEvent>? _sub;

  _Fase _fase = _Fase.inicio;
  double _progresso = 0;
  String? _erro;
  String? _detalhe;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _atualizar() {
    setState(() {
      _fase = _Fase.baixando;
      _progresso = 0;
      _erro = null;
      _detalhe = null;
    });

    _sub?.cancel();

    try {
      _sub = OtaUpdate()
          .execute(
            widget.apk,
            destinationFilename: 'basetec-os.apk',
            sha256checksum: widget.sha256.isEmpty ? null : widget.sha256,
          )
          .listen(
        (e) {
          if (!mounted) return;

          final status = e.status.name;
          final valor = (e.value ?? '').toString();
          debugPrint('ATUALIZAÇÃO: $status $valor');

          if (status == 'DOWNLOADING') {
            final p = double.tryParse(e.value ?? '') ?? 0;
            setState(() => _progresso = (p / 100).clamp(0.0, 1.0));
          } else if (status == 'INSTALLING') {
            setState(() => _fase = _Fase.instalando);
          } else if (status == 'INSTALLATION_DONE') {
            if (!widget.obrigatoria) Navigator.of(context).maybePop();
          } else if (status == 'CHECKSUM_ERROR') {
            _falhou('O arquivo baixado não confere. Tente de novo.',
                detalhe: '$status $valor');
          } else if (status == 'PERMISSION_NOT_GRANTED_ERROR') {
            _falhou('Permita instalar apps do BaseTec OS e toque em tentar de novo.',
                detalhe: '$status $valor');
          } else if (status == 'ALREADY_RUNNING_ERROR') {
            _falhou(
              'Já existe uma atualização em andamento. Feche o app por '
              'completo (tire dos apps recentes), abra de novo e tente outra '
              'vez, ou use "Baixar pelo navegador".',
              detalhe: '$status $valor',
            );
          } else if (status == 'CANCELED') {
            _falhou('A atualização foi interrompida. Toque em tentar de novo.',
                detalhe: '$status $valor');
          } else if (status.endsWith('ERROR')) {
            _falhou(
              'Não foi possível baixar ou instalar agora. Se a internet '
              'estiver boa, use "Baixar pelo navegador".',
              detalhe: '$status $valor',
            );
          }
        },
        onError: (e) => _falhou(
          'Não foi possível baixar agora. Se a internet estiver boa, use '
          '"Baixar pelo navegador".',
          detalhe: e.toString(),
        ),
      );
    } catch (e) {
      _falhou('Não foi possível iniciar a atualização.', detalhe: e.toString());
    }
  }

  void _falhou(String msg, {String? detalhe}) {
    if (!mounted) return;
    setState(() {
      _fase = _Fase.erro;
      _erro = msg;
      _detalhe = detalhe;
    });
  }

  Future<void> _pelaNavegador() async {
    await launchUrl(Uri.parse(widget.apk), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final baixando = _fase == _Fase.baixando;
    final instalando = _fase == _Fase.instalando;
    final ocupado = baixando || instalando;

    return AlertDialog(
      backgroundColor: AppCores.cardEscuro,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text('Nova versão disponível',
          style: TextStyle(color: AppCores.textoBranco)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                if (widget.nome.isNotEmpty)
                  'Versão ${widget.nome} do BaseTec OS.',
                if (widget.notas.isNotEmpty) widget.notas,
              ].join('\n\n'),
              style: const TextStyle(color: AppCores.textoSecundario),
            ),
            const SizedBox(height: 14),
            if (_fase == _Fase.inicio)
              const Text(
                'Toque em "Atualizar agora". O app baixa sozinho e abre a '
                'tela de instalação: é só tocar em "Instalar". Seus dados e '
                'seu login ficam.',
                style: TextStyle(color: AppCores.textoSecundario),
              ),
            if (baixando) ...[
              Text('Baixando... ${(_progresso * 100).round()}%',
                  style: const TextStyle(
                      color: AppCores.textoBranco, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _progresso <= 0 ? null : _progresso),
            ],
            if (instalando)
              const Text(
                'Pronto! Na tela que abriu, toque em "Instalar" (ou '
                '"Atualizar"). Se pedir, permita instalar apps do BaseTec OS.',
                style: TextStyle(
                    color: AppCores.textoBranco, fontWeight: FontWeight.w600),
              ),
            if (_fase == _Fase.erro && _erro != null)
              Text(_erro!, style: const TextStyle(color: Colors.orangeAccent)),
            if (_fase == _Fase.erro && (_detalhe ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              SelectableText(
                'Detalhe: ${_detalhe!.trim()}',
                style: const TextStyle(
                    color: AppCores.textoSecundario, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (_fase == _Fase.erro)
          TextButton(
            onPressed: _pelaNavegador,
            child: const Text('Baixar pelo navegador'),
          ),
        if (!widget.obrigatoria && !baixando)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(instalando ? 'Fechar' : 'Depois'),
          ),
        if (_fase == _Fase.inicio || _fase == _Fase.erro)
          FilledButton(
            onPressed: _atualizar,
            child: Text(_fase == _Fase.erro ? 'Tentar de novo' : 'Atualizar agora'),
          ),
        if (ocupado && baixando)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
                width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          ),
      ],
    );
  }
}
