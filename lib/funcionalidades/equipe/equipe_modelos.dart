// Modelos e cálculos do Painel da equipe (jornada e uso do sistema).

DateTime? _data(dynamic v) {
  if (v == null) return null;
  return DateTime.tryParse(v.toString())?.toLocal();
}

double? _num(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().replaceAll(',', '.'));
}

String fmtHora(DateTime? d) {
  if (d == null) return '-';
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.hour)}:${p(d.minute)}';
}

String fmtDia(DateTime d) {
  String p(int n) => n.toString().padLeft(2, '0');
  const sem = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
  return '${p(d.day)}/${p(d.month)} ${sem[d.weekday - 1]}';
}

String fmtDuracao(num? minutos) {
  if (minutos == null) return '-';
  final t = minutos.round();
  if (t < 60) return '$t min';
  return '${t ~/ 60}h ${(t % 60).toString().padLeft(2, '0')}min';
}

/// Minutos desde 00:00 -> "08:15".
String fmtHoraDoDia(num? minutos) {
  if (minutos == null) return '-';
  final t = minutos.round();
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(t ~/ 60 % 24)}:${p(t % 60)}';
}

String fmtLocal(double? lat, double? lng) {
  if (lat == null || lng == null) return 'local não informado';
  return '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
}

/// Endereço de mapa (apenas um link, sem custo de API).
String urlMapa(double lat, double lng) =>
    'https://www.google.com/maps/search/?api=1&query=$lat,$lng';

class FuncionarioEquipe {
  final String userId;
  final String nome;
  final String? email;
  final String tipo; // tecnico | administrador
  final DateTime? desligadoEm;
  final String? motivoDesligamento;

  const FuncionarioEquipe({
    required this.userId,
    required this.nome,
    required this.tipo,
    this.email,
    this.desligadoEm,
    this.motivoDesligamento,
  });

  bool get desligado => desligadoEm != null;

  bool get ehTecnico => tipo.toLowerCase().contains('tec');

  String get rotuloTipo => ehTecnico ? 'Técnico' : 'Administrador';
}

class SessaoEquipe {
  final String id;
  final String userId;
  final DateTime login;
  final double? loginLat;
  final double? loginLng;
  final DateTime ultimoSinal;
  final double? ultimoLat;
  final double? ultimoLng;
  final DateTime? logout;
  final double? logoutLat;
  final double? logoutLng;
  final String? motivoFim;
  final String? dispositivo;

  const SessaoEquipe({
    required this.id,
    required this.userId,
    required this.login,
    required this.ultimoSinal,
    this.loginLat,
    this.loginLng,
    this.ultimoLat,
    this.ultimoLng,
    this.logout,
    this.logoutLat,
    this.logoutLng,
    this.motivoFim,
    this.dispositivo,
  });

  factory SessaoEquipe.fromMap(Map<String, dynamic> m) {
    final login = _data(m['login_em']) ?? DateTime.now();

    return SessaoEquipe(
      id: '${m['id']}',
      userId: '${m['user_id']}',
      login: login,
      ultimoSinal: _data(m['ultimo_sinal_em']) ?? login,
      loginLat: _num(m['login_lat']),
      loginLng: _num(m['login_lng']),
      ultimoLat: _num(m['ultimo_lat']),
      ultimoLng: _num(m['ultimo_lng']),
      logout: _data(m['logout_em']),
      logoutLat: _num(m['logout_lat']),
      logoutLng: _num(m['logout_lng']),
      motivoFim: m['motivo_fim']?.toString(),
      dispositivo: m['dispositivo']?.toString(),
    );
  }

  bool get aberta => logout == null;

  /// Fim da sessão (ou o último sinal, se o app foi fechado sem sair).
  DateTime get fim => logout ?? ultimoSinal;

  /// Online: sessão aberta com sinal nos últimos 6 minutos.
  bool get onlineAgora =>
      aberta && DateTime.now().difference(ultimoSinal).inMinutes <= 6;

  /// Onde estava ao sair; sem saída registrada, o último local conhecido.
  double? get fimLat => logoutLat ?? ultimoLat;
  double? get fimLng => logoutLng ?? ultimoLng;

  bool get saiuSemSair => !aberta && motivoFim != 'logout';
}

class DiaJornada {
  final DateTime dia;
  final SessaoEquipe primeira;
  final SessaoEquipe ultima;
  final int minutosUso;
  final int sessoes;

  const DiaJornada({
    required this.dia,
    required this.primeira,
    required this.ultima,
    required this.minutosUso,
    required this.sessoes,
  });

  DateTime get entrada => primeira.login;
  DateTime get saida => ultima.fim;

  /// Do primeiro login ao último logout do dia.
  int get minutosJornada => saida.difference(entrada).inMinutes;
}

class ResumoJornada {
  final List<DiaJornada> dias;

  const ResumoJornada(this.dias);

  int get diasTrabalhados => dias.length;

  double get usoMedioMin => dias.isEmpty
      ? 0
      : dias.fold<int>(0, (s, d) => s + d.minutosUso) / dias.length;

  double get jornadaMediaMin => dias.isEmpty
      ? 0
      : dias.fold<int>(0, (s, d) => s + d.minutosJornada) / dias.length;

  double? get entradaMediaMin => dias.isEmpty
      ? null
      : dias.fold<int>(0, (s, d) => s + d.entrada.hour * 60 + d.entrada.minute) /
          dias.length;

  double? get saidaMediaMin => dias.isEmpty
      ? null
      : dias.fold<int>(0, (s, d) => s + d.saida.hour * 60 + d.saida.minute) /
          dias.length;

  int get totalMinutosUso => dias.fold<int>(0, (s, d) => s + d.minutosUso);

  /// Agrupa as sessões por dia (do login) e calcula o tempo de uso
  /// sem contar duas vezes períodos em que houve dois aparelhos abertos.
  static ResumoJornada deSessoes(List<SessaoEquipe> sessoes) {
    final porDia = <DateTime, List<SessaoEquipe>>{};

    for (final s in sessoes) {
      final d = DateTime(s.login.year, s.login.month, s.login.day);
      porDia.putIfAbsent(d, () => []).add(s);
    }

    final dias = <DiaJornada>[];

    for (final e in porDia.entries) {
      final lista = [...e.value]..sort((a, b) => a.login.compareTo(b.login));

      var uso = 0;
      DateTime? ini;
      DateTime? fim;

      for (final s in lista) {
        if (ini == null) {
          ini = s.login;
          fim = s.fim;
          continue;
        }

        if (!s.login.isAfter(fim!)) {
          if (s.fim.isAfter(fim)) fim = s.fim;
        } else {
          uso += fim.difference(ini).inMinutes;
          ini = s.login;
          fim = s.fim;
        }
      }

      if (ini != null && fim != null) uso += fim.difference(ini).inMinutes;

      final ultima = lista.reduce((a, b) => a.fim.isAfter(b.fim) ? a : b);

      dias.add(DiaJornada(
        dia: e.key,
        primeira: lista.first,
        ultima: ultima,
        minutosUso: uso,
        sessoes: lista.length,
      ));
    }

    dias.sort((a, b) => b.dia.compareTo(a.dia));

    return ResumoJornada(dias);
  }
}

/// Desempenho nas OS no período (vem do painel de técnicos).
class DesempenhoFuncionario {
  final int concluidas;
  final int total;
  final double osPorDia; // concluídas por dia com atividade
  final double? tempoAtendimentoMin;
  final double? pontualidade; // 0..1

  const DesempenhoFuncionario({
    this.concluidas = 0,
    this.total = 0,
    this.osPorDia = 0,
    this.tempoAtendimentoMin,
    this.pontualidade,
  });
}

class LinhaEquipe {
  final FuncionarioEquipe funcionario;
  final ResumoJornada jornada;
  final DesempenhoFuncionario desempenho;
  final bool online;
  final List<SessaoEquipe> sessoes;

  const LinhaEquipe({
    required this.funcionario,
    required this.jornada,
    required this.desempenho,
    required this.online,
    required this.sessoes,
  });
}
