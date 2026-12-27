// lib/funcionalidades/tecnico/apresentacao/widgets/painel_tecnico_novo.dart
//
// Peças da tela inicial do técnico: saudação, indicadores do dia,
// próximo atendimento e barra inferior. Identidade: azul + roxo.

import 'package:flutter/material.dart';

import '../../../../compartilhado/regras/status_os_empresa.dart';
import '../../../../compartilhado/tema_cores.dart';
import '../../../../compartilhado/utils/dados_servico_os.dart';

class TecnicoCores {
  const TecnicoCores._();

  static const Color azul = Color(0xFF3B82F6);
  static const Color roxo = Color(0xFF7C3AED);
  static const Color amarelo = Color(0xFFFACC15);

  static const LinearGradient gradiente = LinearGradient(
    colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );
}

String _norm(dynamic v) => (v ?? '')
    .toString()
    .trim()
    .toUpperCase()
    .replaceAll('_', ' ')
    .replaceAll('-', ' ');

DateTime? _quando(dynamic v) {
  if (v == null) return null;
  try {
    return DateTime.parse(v.toString()).toLocal();
  } catch (_) {
    return null;
  }
}

bool osConcluida(Map<String, dynamic> os) {
  final s = _norm(os['status']);
  return s.startsWith('CONCLU') ||
      s.startsWith('FINALIZ') ||
      s == 'CANCELADA' ||
      s == 'CANCELADO' ||
      s == 'CLIENTE AUSENTE' ||
      s == 'AGUARDANDO PECA' ||
      s.contains('IMPROCEDENTE');
}

bool osEmServico(Map<String, dynamic> os) {
  final s = _norm(os['status']);
  return s == 'EM EXECUCAO' || s == 'EM DESLOCAMENTO' || s == 'EM ANDAMENTO';
}

/// OS da data, em ordem de horário.
List<Map<String, dynamic>> osDoDia(
  List<Map<String, dynamic>> todas,
  DateTime dia,
) {
  final l = todas.where((os) {
    final d = _quando(os['janela_inicio_agendada']);
    return d != null &&
        d.year == dia.year &&
        d.month == dia.month &&
        d.day == dia.day;
  }).toList();

  l.sort((a, b) {
    final x = _quando(a['janela_inicio_agendada']);
    final y = _quando(b['janela_inicio_agendada']);
    if (x == null || y == null) return 0;
    return x.compareTo(y);
  });
  return l;
}

String _hora(DateTime? d) => d == null
    ? '--:--'
    : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

// ============================================================
// SAUDAÇÃO
// ============================================================

class SaudacaoTecnico extends StatelessWidget {
  const SaudacaoTecnico({super.key, required this.nome});

  final String nome;

  @override
  Widget build(BuildContext context) {
    final primeiro = nome.trim().isEmpty ? '' : nome.trim().split(' ').first;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF3B1D8F), Color(0xFF1E3A8A)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TecnicoCores.roxo.withValues(alpha: .5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  primeiro.isEmpty ? 'Olá!' : 'Olá, $primeiro!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Confira seus atendimentos de hoje.',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Image.asset(
            'assets/images/logo_basetec_simples.png',
            width: 54,
            height: 54,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// INDICADORES (km, tempo e contagens)
// ============================================================

class IndicadoresDoDia extends StatelessWidget {
  const IndicadoresDoDia({
    super.key,
    required this.km,
    required this.minutos,
    required this.atendimentos,
    required this.emServico,
    required this.concluidos,
  });

  final double km;
  final int minutos;
  final int atendimentos;
  final int emServico;
  final int concluidos;

  String get _tempo {
    if (minutos <= 0) return '--';
    final h = minutos ~/ 60;
    final m = minutos % 60;
    if (h == 0) return '${m}min';
    return m == 0 ? '${h}h' : '${h}h ${m.toString().padLeft(2, '0')}min';
  }

  @override
  Widget build(BuildContext context) {
    Widget destaque(IconData i, String v, String r, Color a, Color b) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [a.withValues(alpha: .35), b.withValues(alpha: .18)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: a.withValues(alpha: .5)),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: a.withValues(alpha: .35),
                  shape: BoxShape.circle,
                ),
                child: Icon(i, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        v,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    Text(
                      r,
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget conta(IconData i, int n, String r) => Expanded(
          child: Column(
            children: [
              Icon(i, color: AppCores.textoSecundario, size: 22),
              const SizedBox(height: 4),
              Text(
                '$n',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                r,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppCores.textoSecundario,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        );

    return Column(
      children: [
        Row(
          children: [
            destaque(
              Icons.location_on_rounded,
              '${km.toStringAsFixed(km >= 100 ? 0 : 1).replaceAll('.', ',')} km',
              'previstos',
              TecnicoCores.azul,
              const Color(0xFF1D4ED8),
            ),
            const SizedBox(width: 10),
            destaque(
              Icons.schedule_rounded,
              _tempo,
              'tempo estimado',
              TecnicoCores.roxo,
              const Color(0xFF5B21B6),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: AppCores.cardEscuro,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppCores.bordaEscura),
          ),
          child: Row(
            children: [
              conta(Icons.assignment_outlined, atendimentos, 'Atendimentos'),
              conta(Icons.build_circle_outlined, emServico, 'Em serviço'),
              conta(Icons.check_circle_outline_rounded, concluidos,
                  'Concluído'),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================
// PRÓXIMO ATENDIMENTO
// ============================================================

class ProximoAtendimento extends StatelessWidget {
  const ProximoAtendimento({
    super.key,
    required this.os,
    required this.aoAbrir,
  });

  final Map<String, dynamic>? os;
  final void Function(Map<String, dynamic> os) aoAbrir;

  @override
  Widget build(BuildContext context) {
    final o = os;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bolt_rounded, color: TecnicoCores.azul),
              SizedBox(width: 8),
              Text(
                'Próximo atendimento',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (o == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Nenhum atendimento pendente neste dia.',
                style: TextStyle(color: AppCores.textoSecundario),
              ),
            )
          else
            _linha(o),
        ],
      ),
    );
  }

  Widget _linha(Map<String, dynamic> o) {
    final d = DadosServicoOS.de(o);
    // Mesma regra do cartão da OS: vale a chegada prevista pela rota.
    final prevista = o['apos_expediente'] == true
        ? null
        : _quando(o['previsao_chegada']);
    final agendada = _quando(o['janela_inicio_agendada']);
    final numero = (o['numero_os'] ?? o['numero_assistencia'] ?? o['id'] ?? '')
        .toString();
    final cliente = (o['nome_segurado'] ?? o['cliente'] ?? 'Cliente')
        .toString();
    final cidade = (o['cidade'] ?? o['cidade_atendimento'] ?? '').toString();
    final rotulo = StatusOsEmpresa.atual.nome(o['status']?.toString());

    final detalhe = [cidade, d.tipo ?? '']
        .where((e) => e.trim().isNotEmpty)
        .join(' · ');

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => aoAbrir(o),
      child: Container(
        padding: const EdgeInsets.fromLTRB(0, 10, 8, 10),
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: TecnicoCores.azul, width: 3)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 92,
              child: Column(
                children: [
                  Text(
                    _hora(prevista ?? agendada),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    prevista != null
                        ? 'Previsto\nAgendado ${_hora(agendada)}'
                        : 'Agendado',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'OS $numero',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: TecnicoCores.amarelo.withValues(alpha: .15),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: TecnicoCores.amarelo),
                        ),
                        child: Text(
                          rotulo,
                          style: const TextStyle(
                            color: TecnicoCores.amarelo,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    cliente,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70),
                  ),
                  if ((d.equipamento ?? '').isNotEmpty)
                    Text(
                      d.equipamento!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 13,
                      ),
                    ),
                  if (detalhe.isNotEmpty)
                    Text(
                      detalhe,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white54),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// BARRA INFERIOR
// ============================================================

class BarraInferiorTecnico extends StatelessWidget {
  const BarraInferiorTecnico({
    super.key,
    required this.aoAgenda,
    required this.aoNovoOrcamento,
    required this.aoOrcamentos,
    required this.aoMais,
  });

  final VoidCallback aoAgenda;
  final VoidCallback aoNovoOrcamento;
  final VoidCallback aoOrcamentos;
  final VoidCallback aoMais;

  @override
  Widget build(BuildContext context) {
    Widget item(IconData i, String t, VoidCallback f, {bool ativo = false}) {
      final cor = ativo ? TecnicoCores.azul : AppCores.textoSecundario;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: f,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: ativo
                ? BoxDecoration(
                    color: TecnicoCores.azul.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: TecnicoCores.azul.withValues(alpha: .6),
                    ),
                  )
                : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(i, color: cor, size: 24),
                const SizedBox(height: 2),
                Text(
                  t,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: cor, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: AppCores.navbar,
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppCores.bordaEscura)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              item(Icons.home_rounded, 'Início', () {}, ativo: true),
              item(Icons.event_note_rounded, 'Agenda', aoAgenda),
              Expanded(
                child: InkWell(
                  onTap: aoNovoOrcamento,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: const BoxDecoration(
                          gradient: TecnicoCores.gradiente,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Novo orç.',
                        style: TextStyle(
                          color: AppCores.textoSecundario,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              item(Icons.request_quote_outlined, 'Orçamentos', aoOrcamentos),
              item(Icons.more_horiz_rounded, 'Mais', aoMais),
            ],
          ),
        ),
      ),
    );
  }
}
