import 'package:flutter/material.dart' show DateTimeRange;

import '../../../../compartilhado/utils/cartao_os.dart';
import '../../../../compartilhado/utils/vinculo_os.dart';
import 'package:basetec_os/compartilhado/regras/status_os_empresa.dart';

// =========================================================
// CAMPOS DA OS USADOS NA BUSCA
// Se algum campo da sua lista tiver outro nome, ajuste aqui.
// =========================================================

const List<String> _camposNumeroOs = ['numero_os'];
const List<String> _camposNumeroAssistencia = ['numero_assistencia'];
const List<String> _camposNome = ['nome_segurado', 'cliente'];
const List<String> _camposTelefone = ['telefone'];
const List<String> _camposEndereco = [
  'rua',
  'complemento',
  'bairro',
  'cidade',
  'estado',
];
const String _campoNumeroCasa = 'numero';
const String _campoCep = 'cep';
const List<String> _camposOutros = [
  'seguradora',
  'tecnico',
  'tipo_servico',
  'servico',
  'descricao_servico',
];
const String _campoStatus = 'status';
const String _campoTecnico = 'tecnico';
const String _campoTecnicoId = 'tecnico_id';
const String _campoSeguradora = 'seguradora';
const List<String> _camposTipoServico = ['tipo_servico', 'servico'];
const String _campoDataAgenda = 'janela_inicio_agendada';

// =========================================================
// TEXTO
// =========================================================

const Map<String, String> _semAcento = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ç': 'c', 'ñ': 'n',
};

/// Minúsculo, sem acento e sem pontuação. "São José, 12" -> "sao jose 12".
String normalizarTexto(String texto) {
  final buffer = StringBuffer();

  for (final unidade in texto.toLowerCase().runes) {
    final caractere = String.fromCharCode(unidade);

    buffer.write(_semAcento[caractere] ?? caractere);
  }

  return buffer
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}

String _digitos(String texto) {
  return texto.replaceAll(RegExp(r'[^0-9]'), '');
}

String _texto(Map<String, dynamic> os, String campo) {
  final valor = os[campo];

  if (valor == null) return '';

  // Caso o técnico venha como objeto aninhado.
  if (valor is Map) return valor['nome']?.toString() ?? '';

  return valor.toString().trim();
}

/// Nome do técnico da OS: usa o texto gravado na OS e, se estiver vazio,
/// procura pelo id do técnico no mapa informado.
String _nomeTecnico(
  Map<String, dynamic> os,
  Map<String, String> tecnicosPorId,
) {
  final nome = _texto(os, _campoTecnico);

  if (nome.isNotEmpty) return nome;

  return tecnicosPorId[_texto(os, _campoTecnicoId)] ?? '';
}

/// Status em formato único: "em execução" e "EM_EXECUCAO" -> "EM_EXECUCAO".
String normalizarStatusOS(dynamic status) {
  final texto = normalizarTexto(status?.toString() ?? '');

  return texto.toUpperCase().replaceAll(' ', '_');
}

/// Nome amigável do status para exibir na tela.
String rotuloStatusOS(String statusNormalizado) {
  final personalizado = StatusOsEmpresa.atual.rotulo(statusNormalizado);
  if (personalizado != null) return personalizado;

  switch (statusNormalizado) {
    case 'PENDENTE':
      return 'Pendente';
    case 'AGENDADA':
    case 'AGENDADO':
      return 'Agendada';
    case 'EM_DESLOCAMENTO':
      return 'Em deslocamento';
    case 'EM_EXECUCAO':
      return 'Em execução';
    case 'CONCLUIDA':
    case 'CONCLUIDO':
      return 'Concluída';
    case 'CANCELADA':
    case 'CANCELADO':
      return 'Cancelada';
    case 'CLIENTE_AUSENTE':
      return 'Cliente ausente';
    case 'AGUARDANDO_PECA':
      return 'Aguardando peça';
    case 'GARANTIA':
      return 'Garantia';
    case 'RETORNO':
      return 'Retorno';
    case '':
      return 'Sem status';
  }

  final texto = statusNormalizado.toLowerCase().replaceAll('_', ' ');

  return texto[0].toUpperCase() + texto.substring(1);
}

// =========================================================
// FILTROS
// =========================================================

const Object _manter = Object();

class FiltroOS {
  final Set<String> status;
  final String? tecnico;
  final String? seguradora;
  final String? tipoServico;

  /// Período da data de agendamento (inclusive).
  final DateTimeRange? periodo;

  /// Card do painel aberto pela pessoa ("Concluídas", "Pendentes"...).
  final CartaoOS? cartao;

  /// Com [cartao]: só o mês atual (como no card) ou tudo o que está carregado.
  final bool cartaoSoMes;

  const FiltroOS({
    this.status = const {},
    this.tecnico,
    this.seguradora,
    this.tipoServico,
    this.periodo,
    this.cartao,
    this.cartaoSoMes = true,
  });

  static const FiltroOS vazio = FiltroOS();

  int get quantidade {
    var total = 0;

    if (status.isNotEmpty) total++;
    if (tecnico != null) total++;
    if (seguradora != null) total++;
    if (tipoServico != null) total++;
    if (periodo != null) total++;
    if (cartao != null) total++;

    return total;
  }

  bool get ativo => quantidade > 0;

  /// Para limpar um filtro, passe null no parâmetro correspondente.
  FiltroOS copiar({
    Set<String>? status,
    Object? tecnico = _manter,
    Object? seguradora = _manter,
    Object? tipoServico = _manter,
    Object? periodo = _manter,
    Object? cartao = _manter,
    bool? cartaoSoMes,
  }) {
    return FiltroOS(
      status: status ?? this.status,
      tecnico: identical(tecnico, _manter) ? this.tecnico : tecnico as String?,
      seguradora: identical(seguradora, _manter)
          ? this.seguradora
          : seguradora as String?,
      tipoServico: identical(tipoServico, _manter)
          ? this.tipoServico
          : tipoServico as String?,
      periodo: identical(periodo, _manter)
          ? this.periodo
          : periodo as DateTimeRange?,
      cartao: identical(cartao, _manter) ? this.cartao : cartao as CartaoOS?,
      cartaoSoMes: cartaoSoMes ?? this.cartaoSoMes,
    );
  }
}

/// Opções exibidas no painel de filtros, montadas a partir da lista de OS.
class OpcoesFiltroOS {
  final List<String> status;
  final List<String> tecnicos;
  final List<String> seguradoras;
  final List<String> tiposServico;

  const OpcoesFiltroOS({
    this.status = const [],
    this.tecnicos = const [],
    this.seguradoras = const [],
    this.tiposServico = const [],
  });

  factory OpcoesFiltroOS.de(
    List<Map<String, dynamic>> lista, {
    Map<String, String> tecnicosPorId = const {},
  }) {
    final status = <String>{};
    final tecnicos = <String>{};
    final seguradoras = <String>{};
    final tipos = <String>{};

    for (final os in lista) {
      final s = normalizarStatusOS(os[_campoStatus]);
      if (s.isNotEmpty) status.add(s);

      final tecnico = _nomeTecnico(os, tecnicosPorId);
      if (tecnico.isNotEmpty) tecnicos.add(tecnico);

      final seguradora = _texto(os, _campoSeguradora);
      if (seguradora.isNotEmpty) seguradoras.add(seguradora);

      for (final campo in _camposTipoServico) {
        final tipo = _texto(os, campo);

        if (tipo.isNotEmpty) {
          tipos.add(tipo);
          break;
        }
      }
    }

    List<String> ordenar(Set<String> valores) {
      final lista = valores.toList();

      lista.sort((a, b) => normalizarTexto(a).compareTo(normalizarTexto(b)));

      return lista;
    }

    return OpcoesFiltroOS(
      status: ordenar(status),
      tecnicos: ordenar(tecnicos),
      seguradoras: ordenar(seguradoras),
      tiposServico: ordenar(tipos),
    );
  }
}

/// Períodos prontos do painel de filtros.
class PeriodosOS {
  const PeriodosOS._();

  static DateTime _dia(DateTime data) {
    return DateTime(data.year, data.month, data.day);
  }

  static DateTimeRange hoje() {
    final dia = _dia(DateTime.now());

    return DateTimeRange(start: dia, end: dia);
  }

  static DateTimeRange amanha() {
    final dia = _dia(DateTime.now()).add(const Duration(days: 1));

    return DateTimeRange(start: dia, end: dia);
  }

  /// Segunda a domingo da semana atual.
  static DateTimeRange estaSemana() {
    final hoje = _dia(DateTime.now());
    final inicio = hoje.subtract(Duration(days: hoje.weekday - 1));

    return DateTimeRange(
      start: inicio,
      end: inicio.add(const Duration(days: 6)),
    );
  }

  static DateTimeRange esteMes() {
    final agora = DateTime.now();

    return DateTimeRange(
      start: DateTime(agora.year, agora.month, 1),
      end: DateTime(agora.year, agora.month + 1, 0),
    );
  }

  static bool iguais(DateTimeRange? a, DateTimeRange b) {
    if (a == null) return false;

    return _dia(a.start) == _dia(b.start) && _dia(a.end) == _dia(b.end);
  }
}

// =========================================================
// BUSCA
// =========================================================

class _CamposOs {
  final String numeroOs;
  final String numeroOsDigitos;
  final String numeroAssistenciaDigitos;
  final String nome;
  final String telefoneDigitos;
  final String endereco;
  final String numeroCasa;
  final String cepDigitos;
  final String outros;

  const _CamposOs({
    required this.numeroOs,
    required this.numeroOsDigitos,
    required this.numeroAssistenciaDigitos,
    required this.nome,
    required this.telefoneDigitos,
    required this.endereco,
    required this.numeroCasa,
    required this.cepDigitos,
    required this.outros,
  });

  factory _CamposOs.de(
    Map<String, dynamic> os,
    Map<String, String> tecnicosPorId,
  ) {
    String junto(List<String> campos) {
      return campos.map((c) => _texto(os, c)).join(' ');
    }

    final numeroOs = junto(_camposNumeroOs);

    return _CamposOs(
      numeroOs: normalizarTexto(numeroOs),
      numeroOsDigitos: _digitos(numeroOs),
      numeroAssistenciaDigitos: _digitos(junto(_camposNumeroAssistencia)),
      nome: normalizarTexto(junto(_camposNome)),
      telefoneDigitos: _digitos(junto(_camposTelefone)),
      endereco: normalizarTexto(junto(_camposEndereco)),
      numeroCasa: normalizarTexto(_texto(os, _campoNumeroCasa)),
      cepDigitos: _digitos(_texto(os, _campoCep)),
      outros: normalizarTexto(
        '${junto(_camposOutros)} ${_nomeTecnico(os, tecnicosPorId)}',
      ),
    );
  }

  /// Pontuação de um termo da busca (null = não encontrou).
  int? pontuar(String token) {
    final soDigitos = RegExp(r'^[0-9]+$').hasMatch(token);

    var melhor = 0;

    void considerar(int pontos) {
      if (pontos > melhor) melhor = pontos;
    }

    bool palavraComeca(String texto) {
      return texto.split(' ').any((parte) => parte.startsWith(token));
    }

    if (soDigitos) {
      // Número da OS
      if (numeroOsDigitos.isNotEmpty) {
        if (numeroOsDigitos == token) considerar(100);
        if (token.length >= 3) {
          if (numeroOsDigitos.startsWith(token)) considerar(70);
          if (numeroOsDigitos.contains(token)) considerar(40);
        }
      }

      // Número da assistência (seguradora)
      if (numeroAssistenciaDigitos.isNotEmpty) {
        if (numeroAssistenciaDigitos == token) considerar(90);
        if (token.length >= 3) {
          if (numeroAssistenciaDigitos.startsWith(token)) considerar(65);
          if (numeroAssistenciaDigitos.contains(token)) considerar(35);
        }
      }

      // Telefone e CEP (só a partir de 3 dígitos, para não gerar ruído)
      if (token.length >= 3) {
        if (telefoneDigitos.endsWith(token)) {
          considerar(55);
        } else if (telefoneDigitos.contains(token)) {
          considerar(35);
        }

        if (cepDigitos.contains(token)) considerar(30);
      }

      // Número da casa e números dentro do endereço (ex.: "7 de Setembro")
      if (numeroCasa == token) considerar(45);
      if (endereco.split(' ').contains(token)) considerar(20);
    } else {
      if (nome.startsWith(token)) {
        considerar(60);
      } else if (palavraComeca(nome)) {
        considerar(50);
      } else if (nome.contains(token)) {
        considerar(35);
      }

      if (numeroOs.contains(token)) considerar(40);
      if (endereco.contains(token)) considerar(25);
      if (outros.contains(token)) considerar(10);
    }

    return melhor > 0 ? melhor : null;
  }
}

class BuscaOS {
  const BuscaOS._();

  // Palavras que as pessoas digitam junto do número ("OS 123") e que
  // não ajudam a achar nada.
  static const Set<String> _ignoradas = {'os', 'n', 'no', 'num', 'numero'};

  /// Aplica a busca por texto e os filtros. Com texto digitado, as OS mais
  /// parecidas (número da OS exato, nome, telefone...) vêm primeiro.
  static List<Map<String, dynamic>> filtrar(
    List<Map<String, dynamic>> lista,
    String termo,
    FiltroOS filtro, {
    Map<String, String> tecnicosPorId = const {},
  }) {
    final tokens = normalizarTexto(termo)
        .split(' ')
        .where((t) => t.isNotEmpty && !_ignoradas.contains(t))
        .toList();

    final base = filtro.ativo
        ? lista.where((os) => _passaNoFiltro(os, filtro, tecnicosPorId)).toList()
        : lista;

    if (tokens.isEmpty) return base;

    final encontrados = <({Map<String, dynamic> os, int pontos, int indice})>[];

    for (var i = 0; i < base.length; i++) {
      final campos = _CamposOs.de(base[i], tecnicosPorId);

      var total = 0;
      var achouTudo = true;

      for (final token in tokens) {
        final pontos = campos.pontuar(token);

        if (pontos == null) {
          achouTudo = false;
          break;
        }

        total += pontos;
      }

      if (achouTudo) {
        encontrados.add((os: base[i], pontos: total, indice: i));
      }
    }

    encontrados.sort((a, b) {
      final porPontos = b.pontos.compareTo(a.pontos);

      return porPontos != 0 ? porPontos : a.indice.compareTo(b.indice);
    });

    return [for (final item in encontrados) item.os];
  }

  static bool _passaNoFiltro(
    Map<String, dynamic> os,
    FiltroOS filtro,
    Map<String, String> tecnicosPorId,
  ) {
    final cartao = filtro.cartao;

    if (cartao != null &&
        !osNoCartao(os, cartao, soMesAtual: filtro.cartaoSoMes)) {
      return false;
    }

    // Visita "aguardando peça" já resolvida por um retorno conta como concluída.
    if (filtro.status.isNotEmpty) {
      final bate = VinculoOS.resolvida(os)
          ? (filtro.status.contains('CONCLUIDO') ||
              filtro.status.contains('CONCLUIDA'))
          : filtro.status.contains(normalizarStatusOS(os[_campoStatus]));

      if (!bate) return false;
    }

    bool igual(String? esperado, String atual) {
      if (esperado == null) return true;

      return normalizarTexto(esperado) == normalizarTexto(atual);
    }

    if (!igual(filtro.tecnico, _nomeTecnico(os, tecnicosPorId))) return false;
    if (!igual(filtro.seguradora, _texto(os, _campoSeguradora))) return false;

    if (filtro.tipoServico != null) {
      final combina = _camposTipoServico.any(
        (campo) => igual(filtro.tipoServico, _texto(os, campo)),
      );

      if (!combina) return false;
    }

    final periodo = filtro.periodo;

    if (periodo != null) {
      final data = DateTime.tryParse(_texto(os, _campoDataAgenda))?.toLocal();

      // OS sem data de agendamento não entram quando há período.
      if (data == null) return false;

      final dia = DateTime(data.year, data.month, data.day);
      final inicio = DateTime(
        periodo.start.year,
        periodo.start.month,
        periodo.start.day,
      );
      final fim = DateTime(
        periodo.end.year,
        periodo.end.month,
        periodo.end.day,
      );

      if (dia.isBefore(inicio) || dia.isAfter(fim)) return false;
    }

    return true;
  }
}