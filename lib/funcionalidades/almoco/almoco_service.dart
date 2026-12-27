import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../compartilhado/alerta/aviso_sonoro.dart';

/// Um almoço do técnico (agendado, em andamento, concluído ou cancelado).
class AlmocoTecnico {
  AlmocoTecnico({
    required this.id,
    required this.tecnicoId,
    required this.tecnicoNome,
    required this.data,
    required this.duracaoMin,
    required this.status,
    this.inicioPrevisto,
    this.fimPrevisto,
    this.iniciadoEm,
    this.finalizadoEm,
    this.osInterrompidaId,
  });

  final String id;
  final String tecnicoId;
  final String? tecnicoNome;
  final DateTime data;
  final int duracaoMin;
  final String status;
  final DateTime? inicioPrevisto;
  final DateTime? fimPrevisto;
  final DateTime? iniciadoEm;
  final DateTime? finalizadoEm;
  final int? osInterrompidaId;

  bool get emAndamento => status == 'em_andamento';

  factory AlmocoTecnico.fromMap(Map<String, dynamic> m) {
    DateTime? t(dynamic v) =>
        v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

    return AlmocoTecnico(
      id: m['id'].toString(),
      tecnicoId: m['tecnico_id'].toString(),
      tecnicoNome: m['tecnico_nome']?.toString(),
      data: DateTime.tryParse(m['data'].toString()) ?? DateTime.now(),
      duracaoMin: (m['duracao_min'] as num?)?.toInt() ?? 60,
      status: m['status']?.toString() ?? 'em_andamento',
      inicioPrevisto: t(m['inicio_previsto']),
      fimPrevisto: t(m['fim_previsto']),
      iniciadoEm: t(m['iniciado_em']),
      finalizadoEm: t(m['finalizado_em']),
      osInterrompidaId: (m['os_interrompida_id'] as num?)?.toInt(),
    );
  }
}

/// Acesso ao almoço do técnico. As gravações passam por funções do banco
/// (iniciar_almoco, finalizar_almoco, agendar_almoco), que conferem as regras.
class AlmocoService {
  static final SupabaseClient _db = Supabase.instance.client;

  static Map<String, String>? _tecnico; // {id, empresa_id, nome}

  static Future<Map<String, String>?> tecnico() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;

    if (_tecnico != null) return _tecnico;

    final r = await _db
        .from('tecnicos')
        .select('id, empresa_id, nome')
        .eq('user_id', uid)
        .maybeSingle();

    if (r == null) return null;

    return _tecnico = {
      'id': r['id'].toString(),
      'empresa_id': r['empresa_id'].toString(),
      'nome': (r['nome'] ?? '').toString(),
    };
  }

  /// Chamar ao sair da conta.
  static void esquecer() => _tecnico = null;

  static Future<AlmocoTecnico?> atual() async {
    final t = await tecnico();
    if (t == null) return null;

    final r = await _db
        .from('almocos_tecnicos')
        .select()
        .eq('tecnico_id', t['id']!)
        .eq('status', 'em_andamento')
        .maybeSingle();

    return r == null ? null : AlmocoTecnico.fromMap(r);
  }

  static Future<List<AlmocoTecnico>> historico({int dias = 45}) async {
    final t = await tecnico();
    if (t == null) return [];

    final desde = DateTime.now().subtract(Duration(days: dias));
    final iso =
        '${desde.year}-${desde.month.toString().padLeft(2, '0')}-${desde.day.toString().padLeft(2, '0')}';

    final r = await _db
        .from('almocos_tecnicos')
        .select()
        .eq('tecnico_id', t['id']!)
        .gte('data', iso)
        .neq('status', 'cancelado')
        .order('data', ascending: false)
        .order('criado_em', ascending: false)
        .limit(60);

    return [for (final m in r) AlmocoTecnico.fromMap(Map<String, dynamic>.from(m))];
  }

  /// Durações acima de 60 min que o gestor liberou (Configurações >
  /// Horário de funcionamento). Sem registro = nada liberado.
  static Future<({bool m90, bool m120})> duracoesLiberadas() async {
    try {
      final t = await tecnico();
      if (t == null) return (m90: false, m120: false);

      final r = await _db
          .from('empresa_config_almoco')
          .select('liberar_90, liberar_120')
          .eq('empresa_id', t['empresa_id']!)
          .maybeSingle();

      return (m90: r?['liberar_90'] == true, m120: r?['liberar_120'] == true);
    } catch (_) {
      return (m90: false, m120: false);
    }
  }

  /// Almoço da empresa no dia (Configurações > Horário de funcionamento).
  static Future<({String? inicio, String? fim})> horarioDaEmpresaHoje() async {
    try {
      final t = await tecnico();
      if (t == null) return (inicio: null, fim: null);

      final r = await _db
          .from('empresa_horarios')
          .select('almoco_inicio, almoco_fim')
          .eq('empresa_id', t['empresa_id']!)
          .eq('dia_semana', DateTime.now().weekday % 7)
          .maybeSingle();

      String? limpar(dynamic v) {
        final s = (v ?? '').toString();
        return s.length >= 5 ? s.substring(0, 5) : null;
      }

      return (inicio: limpar(r?['almoco_inicio']), fim: limpar(r?['almoco_fim']));
    } catch (_) {
      return (inicio: null, fim: null);
    }
  }

  static Future<Map<String, dynamic>> _rpc(
    String nome, [
    Map<String, dynamic>? params,
  ]) async {
    final r = await _db.rpc(nome, params: params);
    if (r is Map) return Map<String, dynamic>.from(r);
    throw 'Resposta inesperada do servidor.';
  }

  static Future<Map<String, dynamic>> iniciar(int duracaoMin) =>
      _rpc('iniciar_almoco', {'p_duracao_min': duracaoMin});

  static Future<Map<String, dynamic>> finalizar() => _rpc('finalizar_almoco');

  static String _hhmmss(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';

  static Future<Map<String, dynamic>> agendar(
    DateTime data,
    TimeOfDay inicio,
    TimeOfDay fim,
  ) =>
      _rpc('agendar_almoco', {
        'p_data':
            '${data.year}-${data.month.toString().padLeft(2, '0')}-${data.day.toString().padLeft(2, '0')}',
        'p_inicio': _hhmmss(inicio),
        'p_fim': _hhmmss(fim),
      });

  static Future<void> cancelarAgendado(String id) =>
      _rpc('cancelar_almoco_agendado', {'p_id': id});
}

/// Vigia o almoço do técnico enquanto o app está aberto:
///  * quando a duração prevista termina, toca o aviso em volume máximo e repete
///    até o técnico tocar na caixa do aviso ("Voltei ao trabalho");
///  * ao confirmar a volta, finaliza o almoço e, se havia uma OS em
///    deslocamento interrompida, oferece retomar.
class AlmocoMonitor {
  AlmocoMonitor._();

  static final AlmocoMonitor instancia = AlmocoMonitor._();

  /// Almoço em andamento (ou null).
  final ValueNotifier<AlmocoTecnico?> atual = ValueNotifier<AlmocoTecnico?>(null);

  /// A tela do técnico define o que fazer ao voltar com uma OS interrompida.
  Future<void> Function(int osId, String? numero)? aoRetomarOS;

  Timer? _timer;
  bool _iniciado = false;
  bool _finalizando = false;
  String? _avisoId;

  Future<void> iniciar() async {
    if (_iniciado) return;
    _iniciado = true;

    AvisoSonoro.pendentes.addListener(_aoMudarAvisos);
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _conferirFim());

    await atualizar();
  }

  void parar() {
    _timer?.cancel();
    _timer = null;
    if (_iniciado) AvisoSonoro.pendentes.removeListener(_aoMudarAvisos);
    _iniciado = false;
    _avisoId = null;
    _finalizando = false;
    atual.value = null;
  }

  Future<void> atualizar() async {
    try {
      atual.value = await AlmocoService.atual();
    } catch (e) {
      debugPrint('ALMOÇO: erro ao ler o almoço atual: $e');
    }

    _conferirFim();
  }

  void definirAtual(AlmocoTecnico? almoco) {
    atual.value = almoco;
    _avisoId = null;
    _conferirFim();
  }

  void _conferirFim() {
    final a = atual.value;

    if (a == null || !a.emAndamento || a.fimPrevisto == null) return;
    if (_avisoId != null || _finalizando) return;
    if (DateTime.now().isBefore(a.fimPrevisto!)) return;

    _avisoId = 'fim_almoco_${a.id}';

    AvisoSonoro.registrar(
      AvisoOS(
        id: _avisoId!,
        numero: '',
        cliente: '',
        mudanca: 'Seu almoço terminou. Toque aqui para voltar ao trabalho.',
        tipo: 'fim_almoco',
        nova: false,
        quando: DateTime.now(),
      ),
    );
  }

  // O técnico tocou na caixa do aviso: voltou ao trabalho.
  void _aoMudarAvisos() {
    final id = _avisoId;
    if (id == null || _finalizando) return;

    final aindaPendente = AvisoSonoro.pendentes.value.any((a) => a.id == id);
    if (!aindaPendente) voltarAoTrabalho();
  }

  /// Botão "Voltei ao trabalho" (ou toque na caixa do aviso sonoro).
  Future<Map<String, dynamic>?> voltarAoTrabalho() async {
    if (_finalizando) return null;
    _finalizando = true;

    try {
      final aviso = _avisoId;
      if (aviso != null) AvisoSonoro.reconhecer(aviso);

      final r = await AlmocoService.finalizar();

      atual.value = null;
      _avisoId = null;

      final os = r['os_para_retomar'];

      if (os is Map && aoRetomarOS != null) {
        final id = (os['id'] as num).toInt();
        await aoRetomarOS!(id, os['numero_os']?.toString());
      }

      return r;
    } catch (e) {
      debugPrint('ALMOÇO: erro ao finalizar: $e');
      rethrow;
    } finally {
      _finalizando = false;
    }
  }
}
