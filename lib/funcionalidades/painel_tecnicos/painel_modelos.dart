// Dados e cálculos do Painel do técnico / Painel da base.
// Tudo é calculado em memória a partir das OS, execuções e gastos do período.

enum CatStatus { concluida, andamento, pendente, cancelada, ausente }

CatStatus categoriaStatus(String? bruto) {
  final v = (bruto ?? '').toLowerCase();
  if (v.contains('ausente')) return CatStatus.ausente;
  if (v.contains('conclu')) return CatStatus.concluida;
  if (v.contains('cancel')) return CatStatus.cancelada;
  if (v.contains('atend') || v.contains('andamento') || v.contains('execu')) {
    return CatStatus.andamento;
  }
  return CatStatus.pendente;
}

String nomeCategoria(CatStatus c) {
  switch (c) {
    case CatStatus.concluida:
      return 'Concluídas';
    case CatStatus.andamento:
      return 'Em andamento';
    case CatStatus.pendente:
      return 'Pendentes';
    case CatStatus.cancelada:
      return 'Canceladas';
    case CatStatus.ausente:
      return 'Cliente ausente';
  }
}

// ---------------------------------------------------------------------
// Formatação
// ---------------------------------------------------------------------

String fmtMoeda(double v) {
  final neg = v < 0;
  final s = v.abs().toStringAsFixed(2);
  final partes = s.split('.');
  final inteiro = partes[0];
  final buf = StringBuffer();
  for (var i = 0; i < inteiro.length; i++) {
    if (i > 0 && (inteiro.length - i) % 3 == 0) buf.write('.');
    buf.write(inteiro[i]);
  }
  return '${neg ? '-' : ''}R\$ ${buf.toString()},${partes[1]}';
}

String fmtData(DateTime? d) {
  if (d == null) return '-';
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.day)}/${p(d.month)}/${d.year}';
}

String fmtDataHora(DateTime? d) {
  if (d == null) return '-';
  String p(int n) => n.toString().padLeft(2, '0');
  return '${fmtData(d)} ${p(d.hour)}:${p(d.minute)}';
}

String fmtPct(double v) => '${(v * 100).toStringAsFixed(0)}%';

String fmtKm(double v) => '${v.toStringAsFixed(1).replaceAll('.', ',')} km';

String fmtMinutos(double? m) {
  if (m == null) return '-';
  final total = m.round();
  if (total < 60) return '$total min';
  return '${total ~/ 60}h ${(total % 60).toString().padLeft(2, '0')}min';
}

double _num(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().replaceAll(',', '.')) ?? 0;
}

double? _numOuNulo(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().replaceAll(',', '.'));
}

DateTime? _data(dynamic v) {
  if (v == null) return null;
  return DateTime.tryParse(v.toString())?.toLocal();
}

String _txt(dynamic v) => (v ?? '').toString().trim();

// ---------------------------------------------------------------------
// Entidades
// ---------------------------------------------------------------------

class TecnicoPainel {
  final String id;
  final String? userId;
  final String nome;
  final String? email;
  final String? telefone;
  final String? cidade;
  final DateTime? cadastro;
  final double? latResidencia;
  final double? lngResidencia;

  const TecnicoPainel({
    required this.id,
    required this.nome,
    this.userId,
    this.email,
    this.telefone,
    this.cidade,
    this.cadastro,
    this.latResidencia,
    this.lngResidencia,
  });
}

class OsPainel {
  final String id;
  final String numero;
  final String cliente;
  final String servico;
  final String cidade;
  final String seguradora;
  final String tecnicoId;
  final String statusBruto;
  final CatStatus status;
  final DateTime? data;
  final DateTime? janelaFim;
  final DateTime? chegada;
  final DateTime? recebimento;
  final double maoObra;
  final double pecas;
  final double deslocamento;
  final double km;

  /// Endereço do atendimento (se já localizado) e ordem de cadastro.
  final double? lat;
  final double? lng;
  final int idOrdem;

  const OsPainel({
    required this.id,
    required this.numero,
    required this.cliente,
    required this.servico,
    required this.cidade,
    required this.seguradora,
    required this.tecnicoId,
    required this.statusBruto,
    required this.status,
    required this.data,
    required this.janelaFim,
    required this.chegada,
    required this.recebimento,
    required this.maoObra,
    required this.pecas,
    required this.deslocamento,
    required this.km,
    this.lat,
    this.lng,
    this.idOrdem = 0,
  });

  factory OsPainel.fromMap(Map<String, dynamic> m) {
    final numero = _txt(m['numero_os']).isNotEmpty
        ? _txt(m['numero_os'])
        : _txt(m['numero_assistencia']).isNotEmpty
            ? _txt(m['numero_assistencia'])
            : _txt(m['id']);
    final cliente = _txt(m['cliente']).isNotEmpty
        ? _txt(m['cliente'])
        : _txt(m['nome_segurado']);
    final servico = _txt(m['tipo_servico']).isNotEmpty
        ? _txt(m['tipo_servico'])
        : _txt(m['servico']).isNotEmpty
            ? _txt(m['servico'])
            : _txt(m['servico_executar']);
    final km = _num(m['km_trecho']) > 0
        ? _num(m['km_trecho'])
        : _num(m['km_acumulado']);

    return OsPainel(
      id: _txt(m['id']),
      numero: numero,
      cliente: cliente.isEmpty ? '-' : cliente,
      servico: servico.isEmpty ? 'Não informado' : servico,
      cidade: _txt(m['cidade']).isEmpty ? 'Não informada' : _txt(m['cidade']),
      seguradora:
          _txt(m['seguradora']).isEmpty ? 'Particular' : _txt(m['seguradora']),
      tecnicoId: _txt(m['tecnico_id']),
      statusBruto: _txt(m['status']),
      status: categoriaStatus(_txt(m['status'])),
      data: _data(m['janela_inicio_agendada']) ?? _data(m['criado_em']),
      janelaFim: _data(m['janela_fim_agendada']),
      chegada: _data(m['horario_chegada_real']),
      recebimento: _data(m['data_recebimento']),
      maoObra: _num(m['valor_mao_obra']),
      pecas: _num(m['valor_pecas']),
      deslocamento: _num(m['valor_deslocamento']),
      km: km,
      lat: _numOuNulo(m['latitude_local']),
      lng: _numOuNulo(m['longitude_local']),
      idOrdem: int.tryParse(_txt(m['id'])) ?? 0,
    );
  }

  double get faturado => maoObra + pecas + deslocamento;
}

class GastoPainel {
  final String tecnicoId;
  final String categoria;
  final String status;
  final double valor;
  final DateTime? data;

  const GastoPainel({
    required this.tecnicoId,
    required this.categoria,
    required this.status,
    required this.valor,
    required this.data,
  });

  factory GastoPainel.fromMap(Map<String, dynamic> m) => GastoPainel(
        tecnicoId: _txt(m['tecnico_id']),
        categoria: _txt(m['categoria']).isEmpty ? 'Outros' : _txt(m['categoria']),
        status: _txt(m['status']).isEmpty ? 'pendente' : _txt(m['status']),
        valor: _num(m['valor']),
        data: _data(m['data_gasto']),
      );
}

class ItemSerie {
  final String rotulo;
  final int total;
  final int concluidas;
  const ItemSerie(this.rotulo, this.total, this.concluidas);
}

class ItemRanking {
  final String rotulo;
  final int valor;
  const ItemRanking(this.rotulo, this.valor);
}

// ---------------------------------------------------------------------
// Métricas
// ---------------------------------------------------------------------

class Metricas {
  final String nome;
  final int total;
  final int concluidas;
  final int andamento;
  final int pendentes;
  final int canceladas;
  final int ausentes;

  final double km;
  final double? tempoMedioMin;
  final int comTempo;
  final int pontuais;
  final int comJanela;

  final double faturado;
  final double recebido;
  final double aReceber;
  final double maoObra;
  final double pecas;
  final double deslocamento;

  final double gastosTotal;
  final double gastosAprovados;
  final double gastosPendentes;
  final double gastosRejeitados;
  final Map<String, double> gastosPorCategoria;

  final List<ItemRanking> servicos;
  final List<ItemRanking> cidades;
  final List<ItemRanking> seguradoras;
  final List<ItemRanking> diasSemana;
  final List<ItemSerie> serie;

  final int diasComAtividade;

  const Metricas({
    required this.nome,
    required this.total,
    required this.concluidas,
    required this.andamento,
    required this.pendentes,
    required this.canceladas,
    required this.ausentes,
    required this.km,
    required this.tempoMedioMin,
    required this.comTempo,
    required this.pontuais,
    required this.comJanela,
    required this.faturado,
    required this.recebido,
    required this.aReceber,
    required this.maoObra,
    required this.pecas,
    required this.deslocamento,
    required this.gastosTotal,
    required this.gastosAprovados,
    required this.gastosPendentes,
    required this.gastosRejeitados,
    required this.gastosPorCategoria,
    required this.servicos,
    required this.cidades,
    required this.seguradoras,
    required this.diasSemana,
    required this.serie,
    required this.diasComAtividade,
  });

  double get taxaConclusao => total == 0 ? 0 : concluidas / total;
  double get taxaAusente => total == 0 ? 0 : ausentes / total;
  double get taxaCancelada => total == 0 ? 0 : canceladas / total;
  double get pontualidade => comJanela == 0 ? 0 : pontuais / comJanela;
  double get ticketMedio => concluidas == 0 ? 0 : faturado / concluidas;
  double get kmPorOs => concluidas == 0 ? 0 : km / concluidas;
  double get resultado => faturado - gastosAprovados;
  double get osPorDia => diasComAtividade == 0 ? 0 : total / diasComAtividade;
}

class PainelDados {
  final String empresaNome;
  final DateTime inicio;
  final DateTime fim;
  final List<TecnicoPainel> tecnicos;
  final List<OsPainel> os;
  final Map<String, double> tempos; // osId -> minutos de atendimento
  final List<GastoPainel> gastos;
  final bool gastosDisponiveis;

  const PainelDados({
    required this.empresaNome,
    required this.inicio,
    required this.fim,
    required this.tecnicos,
    required this.os,
    required this.tempos,
    required this.gastos,
    required this.gastosDisponiveis,
  });

  TecnicoPainel? tecnico(String id) {
    for (final t in tecnicos) {
      if (t.id == id) return t;
    }
    return null;
  }

  List<OsPainel> osDoTecnico(String id) =>
      os.where((o) => o.tecnicoId == id).toList()
        ..sort((a, b) => (b.data ?? DateTime(2000)).compareTo(a.data ?? DateTime(2000)));

  /// [tecnicoId] nulo = base completa.
  Metricas calcular({String? tecnicoId}) {
    final lista = tecnicoId == null
        ? os
        : os.where((o) => o.tecnicoId == tecnicoId).toList();
    final listaGastos = tecnicoId == null
        ? gastos
        : gastos.where((g) => g.tecnicoId == tecnicoId).toList();

    var conc = 0, and = 0, pen = 0, can = 0, aus = 0;
    var km = 0.0, fat = 0.0, rec = 0.0, aRec = 0.0;
    var mo = 0.0, pc = 0.0, desl = 0.0;
    var somaTempo = 0.0, comTempo = 0, pontuais = 0, comJanela = 0;

    final servicos = <String, int>{};
    final cidades = <String, int>{};
    final seguradoras = <String, int>{};
    final semana = List<int>.filled(7, 0);
    final dias = <DateTime, List<int>>{}; // [total, concluidas]

    for (final o in lista) {
      switch (o.status) {
        case CatStatus.concluida:
          conc++;
          break;
        case CatStatus.andamento:
          and++;
          break;
        case CatStatus.pendente:
          pen++;
          break;
        case CatStatus.cancelada:
          can++;
          break;
        case CatStatus.ausente:
          aus++;
          break;
      }

      servicos[o.servico] = (servicos[o.servico] ?? 0) + 1;
      cidades[o.cidade] = (cidades[o.cidade] ?? 0) + 1;
      seguradoras[o.seguradora] = (seguradoras[o.seguradora] ?? 0) + 1;

      if (o.data != null) {
        semana[o.data!.weekday - 1]++;
        final d = DateTime(o.data!.year, o.data!.month, o.data!.day);
        final v = dias.putIfAbsent(d, () => [0, 0]);
        v[0]++;
        if (o.status == CatStatus.concluida) v[1]++;
      }

      if (o.status == CatStatus.concluida) {
        km += o.km;
        fat += o.faturado;
        mo += o.maoObra;
        pc += o.pecas;
        desl += o.deslocamento;
        if (o.recebimento != null) {
          rec += o.faturado;
        } else {
          aRec += o.faturado;
        }
        final t = tempos[o.id];
        if (t != null) {
          somaTempo += t;
          comTempo++;
        }
      }

      if (o.chegada != null && o.janelaFim != null) {
        comJanela++;
        if (!o.chegada!.isAfter(o.janelaFim!)) pontuais++;
      }
    }

    var gTotal = 0.0, gAprov = 0.0, gPend = 0.0, gRej = 0.0;
    final gCat = <String, double>{};
    for (final g in listaGastos) {
      gTotal += g.valor;
      final s = g.status.toLowerCase();
      if (s.contains('aprov')) {
        gAprov += g.valor;
      } else if (s.contains('rejeit')) {
        gRej += g.valor;
      } else {
        gPend += g.valor;
      }
      if (!s.contains('rejeit')) {
        gCat[g.categoria] = (gCat[g.categoria] ?? 0) + g.valor;
      }
    }

    final nome = tecnicoId == null
        ? 'Base completa'
        : (tecnico(tecnicoId)?.nome ?? 'Técnico');

    return Metricas(
      nome: nome,
      total: lista.length,
      concluidas: conc,
      andamento: and,
      pendentes: pen,
      canceladas: can,
      ausentes: aus,
      km: km,
      tempoMedioMin: comTempo == 0 ? null : somaTempo / comTempo,
      comTempo: comTempo,
      pontuais: pontuais,
      comJanela: comJanela,
      faturado: fat,
      recebido: rec,
      aReceber: aRec,
      maoObra: mo,
      pecas: pc,
      deslocamento: desl,
      gastosTotal: gTotal,
      gastosAprovados: gAprov,
      gastosPendentes: gPend,
      gastosRejeitados: gRej,
      gastosPorCategoria: gCat,
      servicos: _top(servicos),
      cidades: _top(cidades),
      seguradoras: _top(seguradoras),
      diasSemana: [
        for (var i = 0; i < 7; i++)
          ItemRanking(
              const ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'][i], semana[i]),
      ],
      serie: _serie(dias),
      diasComAtividade: dias.length,
    );
  }

  /// Métricas de todos os técnicos que tiveram OS, mais os cadastrados sem OS.
  List<Metricas> rankingTecnicos() {
    final r = [
      for (final t in tecnicos) calcular(tecnicoId: t.id),
    ];
    r.sort((a, b) {
      final c = b.concluidas.compareTo(a.concluidas);
      return c != 0 ? c : b.total.compareTo(a.total);
    });
    return r;
  }

  /// Média da base POR TÉCNICO (considera quem teve ao menos 1 OS).
  MediaBase mediaPorTecnico() {
    final ativos = rankingTecnicos().where((m) => m.total > 0).toList();
    return MediaBase(ativos);
  }

  static List<ItemRanking> _top(Map<String, int> m, {int n = 8}) {
    final l = m.entries.map((e) => ItemRanking(e.key, e.value)).toList()
      ..sort((a, b) => b.valor.compareTo(a.valor));
    return l.take(n).toList();
  }

  List<ItemSerie> _serie(Map<DateTime, List<int>> dias) {
    if (dias.isEmpty) return const [];
    final span = fim.difference(inicio).inDays + 1;
    final chaves = dias.keys.toList()..sort();

    if (span <= 31) {
      return [
        for (final d in chaves)
          ItemSerie('${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}',
              dias[d]![0], dias[d]![1]),
      ];
    }

    final grupos = <DateTime, List<int>>{};
    final semanal = span <= 120;
    for (final d in chaves) {
      final k = semanal
          ? DateTime(d.year, d.month, d.day - (d.weekday - 1))
          : DateTime(d.year, d.month, 1);
      final v = grupos.putIfAbsent(k, () => [0, 0]);
      v[0] += dias[d]![0];
      v[1] += dias[d]![1];
    }
    final ks = grupos.keys.toList()..sort();
    return [
      for (final k in ks)
        ItemSerie(
          semanal
              ? '${k.day.toString().padLeft(2, '0')}/${k.month.toString().padLeft(2, '0')}'
              : '${k.month.toString().padLeft(2, '0')}/${k.year}',
          grupos[k]![0],
          grupos[k]![1],
        ),
    ];
  }
}

class MediaBase {
  final List<Metricas> tecnicos;
  const MediaBase(this.tecnicos);

  int get quantidade => tecnicos.length;

  double _med(double Function(Metricas) f) => tecnicos.isEmpty
      ? 0
      : tecnicos.map(f).reduce((a, b) => a + b) / tecnicos.length;

  double get total => _med((m) => m.total.toDouble());
  double get concluidas => _med((m) => m.concluidas.toDouble());
  double get taxaConclusao => _med((m) => m.taxaConclusao);
  double get taxaAusente => _med((m) => m.taxaAusente);
  double get km => _med((m) => m.km);
  double get faturado => _med((m) => m.faturado);
  double get ticketMedio => _med((m) => m.ticketMedio);
  double get gastos => _med((m) => m.gastosAprovados);
  double get pontualidade {
    final l = tecnicos.where((m) => m.comJanela > 0).toList();
    if (l.isEmpty) return 0;
    return l.map((m) => m.pontualidade).reduce((a, b) => a + b) / l.length;
  }

  double? get tempoMedioMin {
    final l = tecnicos.where((m) => m.tempoMedioMin != null).toList();
    if (l.isEmpty) return null;
    return l.map((m) => m.tempoMedioMin!).reduce((a, b) => a + b) / l.length;
  }
}
