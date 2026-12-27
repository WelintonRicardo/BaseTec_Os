import '../../../../compartilhado/utils/dados_servico_os.dart';
import 'package:basetec_os/compartilhado/regras/status_os_empresa.dart';
import 'package:flutter/material.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../../../compartilhado/whatsapp/whatsapp_cliente.dart';
import '../../../rota/planejamento/planejador_rota_service.dart';
import 'tecnico_os_detalhes.dart';

class TecnicoOSCard extends StatelessWidget {
  final DateTime selectedDate;
  final List<Map<String, dynamic>> osList;

  const TecnicoOSCard({
    super.key,
    required this.selectedDate,
    required this.osList,
  });

  DateTime? _data(dynamic valor) {
    if (valor == null) return null;
    if (valor is DateTime) return valor.toLocal();

    try {
      return DateTime.parse(valor.toString()).toLocal();
    } catch (_) {
      return null;
    }
  }

  String formatarHorario(dynamic valor) {
    if (valor == null) return '---';

    try {
      // Mantém a mesma regra de exibição utilizada
      // atualmente na base administrativa.
      final data = DateTime.parse(valor.toString()).toLocal();

      final hora = data.hour.toString().padLeft(2, '0');
      final minuto = data.minute.toString().padLeft(2, '0');

      return '$hora:$minuto';
    } catch (_) {
      return '---';
    }
  }

  int _numeroOrdem(dynamic valor) {
    if (valor == null) return 999999;

    if (valor is num) return valor.toInt();

    return int.tryParse(valor.toString()) ?? 999999;
  }

  String _primeiroValor(
    Map<String, dynamic> dados,
    List<String> campos, {
    String padrao = '',
  }) {
    for (final campo in campos) {
      final valor = dados[campo]?.toString().trim();

      if (valor != null && valor.isNotEmpty && valor != 'null') {
        return valor;
      }
    }

    return padrao;
  }

  String _normalizarStatus(String status) {
    return status
        .trim()
        .toLowerCase()
        .replaceAll('-', '_')
        .replaceAll(' ', '_');
  }

  bool _ehImprocedente(String status) =>
      _normalizarStatus(status).contains('improcedente');

  /// OS encerradas (concluída, aguardando peça, cliente ausente, retorno
  /// improcedente, cancelada): vão para o fim da lista, em card resumido.
  bool _ehFinalizada(Map<String, dynamic> os) {
    final status = os['status']?.toString() ?? '';

    if (_ehImprocedente(status)) return true;

    switch (_normalizarStatus(status)) {
      case 'concluido':
      case 'concluida':
      case 'finalizado':
      case 'finalizada':
      case 'aguardando_peca':
      case 'aguardando_peça':
      case 'cliente_ausente':
      case 'cancelada':
      case 'cancelado':
        return true;
      default:
        return false;
    }
  }

  /// Mantém as OS da mesma pessoa uma abaixo da outra.
  List<Map<String, dynamic>> _agruparPorCliente(
    List<Map<String, dynamic>> lista,
  ) {
    final resultado = <Map<String, dynamic>>[];
    final usados = <int>{};

    for (var i = 0; i < lista.length; i++) {
      if (usados.contains(i)) continue;

      usados.add(i);
      resultado.add(lista[i]);

      final chave = PlanejadorRotaService.chaveCliente(lista[i]);

      if (chave == null) continue;

      for (var j = i + 1; j < lista.length; j++) {
        if (usados.contains(j)) continue;

        if (PlanejadorRotaService.chaveCliente(lista[j]) == chave) {
          usados.add(j);
          resultado.add(lista[j]);
        }
      }
    }

    return resultado;
  }

  String _nomeStatus(String status) {
    if (_ehImprocedente(status)) return 'Retorno improcedente';

    final personalizado = StatusOsEmpresa.atual.rotulo(status);
    if (personalizado != null) return personalizado;

    switch (_normalizarStatus(status)) {
      case 'pendente':
        return 'Pendente';
      case 'em_execucao':
        return 'Em execução';
      case 'em_deslocamento':
        return 'Em deslocamento';
      case 'concluido':
      case 'concluida':
      case 'finalizado':
      case 'finalizada':
        return 'Concluído';
      case 'aguardando_peca':
        return 'Aguardando peça';
      case 'cliente_ausente':
        return 'Cliente ausente';
      case 'garantia':
        return 'Garantia';
      case 'retorno':
        return 'Retorno';
      case 'cancelada':
      case 'cancelado':
        return 'Cancelada';
      default:
        return status;
    }
  }

  Color corStatus(String status) {
    if (_ehImprocedente(status)) return AppCores.alerta;

    final personalizada = StatusOsEmpresa.atual.cor(status);
    if (personalizada != null) return personalizada;

    switch (_normalizarStatus(status)) {
      case 'pendente':
      case 'garantia':
      case 'retorno':
        return AppCores.pendente;

      case 'em_execucao':
      case 'em_deslocamento':
        return AppCores.emAndamento;

      case 'concluido':
      case 'concluida':
      case 'finalizado':
      case 'finalizada':
        return AppCores.concluido;

      case 'aguardando_peca':
        return AppCores.alerta;

      case 'cliente_ausente':
        return AppCores.ausente;

      case 'cancelada':
      case 'cancelado':
        return AppCores.cancelado;

      default:
        return AppCores.textoSecundario;
    }
  }

  void _abrirDetalhes(BuildContext context, Map<String, dynamic> os) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TecnicoOSDetalhesAoVivo(os: os)),
    );
  }

  Widget _chipStatus(String status) {
    final cor = corStatus(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withValues(alpha: 0.45)),
      ),
      child: Text(
        _nomeStatus(status),
        style: TextStyle(color: cor, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _cardHorario({
    required String titulo,
    required dynamic valor,
    required IconData icone,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
      decoration: BoxDecoration(
        color: AppCores.superficie,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, size: 13, color: AppCores.primaria),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            formatarHorario(valor),
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _informacaoAtendimento({
    required IconData icone,
    required String titulo,
    required String descricao,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppCores.superficie,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, size: 14, color: AppCores.primaria),
              const SizedBox(width: 7),
              Text(
                titulo,
                style: const TextStyle(
                  color: AppCores.primaria,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            descricao,
            style: const TextStyle(color: AppCores.textoBranco, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _infoRota(IconData icone, String texto) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icone, size: 13, color: AppCores.primaria),
        const SizedBox(width: 4),
        Text(
          texto,
          style: const TextStyle(color: AppCores.textoSecundario, fontSize: 11),
        ),
      ],
    );
  }

  // =====================================================
  // INDICADORES DE EXPEDIENTE
  // =====================================================

  Widget _indicadorExpediente(Map<String, dynamic> os) {
    final aposExpediente = os['apos_expediente'] == true;

    // Prioridade: OS que não pode iniciar no expediente.
    if (aposExpediente) {
      return _avisoExpediente(
        texto: 'OS após expediente',
        descricao: 'Não há previsão de início para esta OS hoje.',
        cor: AppCores.alerta,
        icone: Icons.schedule_outlined,
      );
    }

    final inicio = _data(os['inicio_cronometro']);
    final fim = _data(os['previsao_fim_atendimento']);

    if (inicio == null || fim == null) {
      return const SizedBox.shrink();
    }

    final limite = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      17,
    );

    // Só indica ultrapassagem quando o atendimento
    // começa até as 17h e termina depois desse horário.
    final podeIniciarNoExpediente = !inicio.isAfter(limite);
    final terminaDepois = fim.isAfter(limite);

    if (!podeIniciarNoExpediente || !terminaDepois) {
      return const SizedBox.shrink();
    }

    return _avisoExpediente(
      texto: 'Ultrapassa 17h',
      descricao:
          'O atendimento pode começar dentro do expediente, '
          'mas terminará depois das 17h.',
      cor: AppCores.alerta,
      icone: Icons.warning_amber_rounded,
    );
  }

  Widget _avisoExpediente({
    required String texto,
    required String descricao,
    required Color cor,
    required IconData icone,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cor.withValues(alpha: 0.40)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: cor, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  texto,
                  style: TextStyle(
                    color: cor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  descricao,
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _indicadorJanela(Map<String, dynamic> os) {
    final conflito = os['conflito_janela'] == true;
    final valida = os['rota_janela_valida'] == true;

    if (!conflito && !valida) {
      return const SizedBox.shrink();
    }

    if (conflito) {
      final inicio = os['janela_inicio_agendada'];
      final fim = os['janela_fim_agendada'];
      final chegada = _data(os['previsao_chegada']);
      final limite = _data(fim);

      final combinado = 'O cliente espera você entre ${formatarHorario(inicio)} '
          'e ${formatarHorario(fim)}';

      if (chegada != null && limite != null && chegada.isAfter(limite)) {
        return _avisoExpediente(
          texto: 'Você deve chegar atrasado',
          descricao: '$combinado, mas a chegada prevista é às '
              '${formatarHorario(os['previsao_chegada'])}. '
              'Saia mais cedo ou avise o cliente.',
          cor: AppCores.alerta,
          icone: Icons.warning_amber_rounded,
        );
      }

      return _avisoExpediente(
        texto: 'Horário apertado',
        descricao: '$combinado. Com a rota de hoje pode não dar tempo: '
            'confirme com a base ou avise o cliente.',
        cor: AppCores.alerta,
        icone: Icons.warning_amber_rounded,
      );
    }

    const cor = AppCores.concluido;
    const texto = 'Dentro do horário combinado';
    const icone = Icons.check_circle_outline;

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          const Icon(icone, color: cor, size: 16),
          const SizedBox(width: 6),
          const Expanded(
            child: Text(
              texto,
              style: TextStyle(
                color: cor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _iconeStatus(String status) {
    if (_ehImprocedente(status)) return Icons.block;

    switch (_normalizarStatus(status)) {
      case 'aguardando_peca':
      case 'aguardando_peça':
        return Icons.hourglass_bottom_rounded;
      case 'cliente_ausente':
        return Icons.person_off_outlined;
      case 'cancelada':
      case 'cancelado':
        return Icons.cancel_outlined;
      default:
        return Icons.check_circle_outline;
    }
  }

  Widget _cabecalhoFinalizadas(int quantidade) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Row(
        children: [
          const Icon(
            Icons.inventory_2_outlined,
            size: 16,
            color: AppCores.textoSecundario,
          ),
          const SizedBox(width: 8),
          Text(
            'Finalizadas ($quantidade)',
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Divider(color: AppCores.bordaEscura)),
        ],
      ),
    );
  }

  /// Card enxuto das OS já encerradas.
  Widget _cardResumido(BuildContext context, Map<String, dynamic> os) {
    final numeroOS = _primeiroValor(os, [
      'numero_os',
      'numero_assistencia',
      'id',
    ], padrao: '---');

    final cliente = _primeiroValor(os, [
      'nome_segurado',
      'cliente',
    ], padrao: 'Cliente não informado');

    final cidade = _primeiroValor(os, [
      'cidade',
      'cidade_atendimento',
      'municipio',
    ]);

    final status = os['status']?.toString() ?? '';
    final cor = corStatus(status);

    return Card(
      color: AppCores.fundoEscuro,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cor.withValues(alpha: 0.30)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _abrirDetalhes(context, os),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(_iconeStatus(status), color: cor, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'OS $numeroOS · $cliente',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (cidade.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        cidade,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppCores.textoSecundario,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _chipStatus(status),
              const SizedBox(width: 2),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppCores.textoSecundario,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Filtra somente as OS da data selecionada.
    final osFiltradas = osList.where((os) {
      final data = _data(os['janela_inicio_agendada']);

      if (data == null) return false;

      return data.year == selectedDate.year &&
          data.month == selectedDate.month &&
          data.day == selectedDate.day;
    }).toList();

    // Primeiro as OS com ordem de rota.
    // As OS após expediente ficam depois das paradas planejadas.
    osFiltradas.sort((a, b) {
      final ordemA = _numeroOrdem(a['ordem_rota']);
      final ordemB = _numeroOrdem(b['ordem_rota']);

      if (ordemA != ordemB) {
        return ordemA.compareTo(ordemB);
      }

      final horarioA = DateTime.tryParse(
        a['janela_inicio_agendada']?.toString() ?? '',
      );

      final horarioB = DateTime.tryParse(
        b['janela_inicio_agendada']?.toString() ?? '',
      );

      if (horarioA == null || horarioB == null) return 0;

      return horarioA.compareTo(horarioB);
    });

    // Em andamento/pendentes primeiro (mesma pessoa junta); encerradas
    // vão para o fim, em cards resumidos.
    final ativas = _agruparPorCliente(
      osFiltradas.where((os) => !_ehFinalizada(os)).toList(),
    );

    final finalizadas = _agruparPorCliente(
      osFiltradas.where(_ehFinalizada).toList(),
    );

    if (osFiltradas.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppCores.fundoEscuro,
          borderRadius: BorderRadius.circular(14),
          border: const Border.fromBorderSide(
            BorderSide(color: AppCores.bordaEscura),
          ),
        ),
        child: const Column(
          children: [
            Icon(
              Icons.event_available_outlined,
              color: AppCores.textoSecundario,
              size: 38,
            ),
            SizedBox(height: 12),
            Text(
              'Nenhum atendimento programado',
              style: TextStyle(
                color: AppCores.textoBranco,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            SizedBox(height: 5),
            Text(
              'Não existem ordens de serviço para esta data.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppCores.textoSecundario, fontSize: 12),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        ...ativas.map((os) {
        final numeroOS = _primeiroValor(os, [
          'numero_os',
          'numero_assistencia',
          'id',
        ], padrao: '---');

        final cliente = _primeiroValor(os, [
          'nome_segurado',
          'cliente',
        ], padrao: 'Cliente não informado');

        final status = os['status']?.toString() ?? 'pendente';

        final endereco = _primeiroValor(os, [
          'endereco',
          'rua',
        ], padrao: '');

        String parte(String campo) {
          final v = (os[campo] ?? '').toString().trim();
          return v == 'null' ? '' : v;
        }

        // Número e bairro, sem repetir o que já veio no endereço.
        final enderecoCompleto = endereco.trim().isEmpty
            ? 'Endereço não informado'
            : [
                endereco.trim(),
                for (final campo in const ['numero', 'complemento', 'bairro'])
                  if (parte(campo).isNotEmpty &&
                      !RegExp(
                        '(^|[\\s,.-])${RegExp.escape(parte(campo))}(\$|[\\s,.-])',
                        caseSensitive: false,
                      ).hasMatch(endereco))
                    parte(campo),
              ].join(', ');

        final cidade = _primeiroValor(os, [
          'cidade',
          'cidade_atendimento',
          'municipio',
        ], padrao: 'Cidade não informada');

        final dadosServico = DadosServicoOS.de(os);

        // OS após expediente não deve exibir previsão antiga.
        final aposExpediente = os['apos_expediente'] == true;

        final temPrevisao = !aposExpediente && os['previsao_chegada'] != null;

        final chegada = aposExpediente
            ? null
            : os['previsao_chegada'] ?? os['janela_inicio_agendada'];

        final finalPrevisto = aposExpediente
            ? null
            : os['previsao_fim_atendimento'];

        final ordemRota = os['ordem_rota'];
        final minutosTrecho = os['minutos_trecho'];

        return Card(
          color: AppCores.fundoEscuro,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppCores.bordaEscura),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _abrirDetalhes(context, os),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // HORÁRIO PRINCIPAL: CHEGADA PREVISTA
                  Container(
                    width: 70,
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppCores.superficie,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 20,
                          color: AppCores.primaria,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          formatarHorario(chegada),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppCores.textoBranco,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          temPrevisao ? 'Chegada prevista' : 'Agendado',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppCores.textoSecundario,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'OS $numeroOS',
                          style: const TextStyle(
                            color: AppCores.textoBranco,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          cliente,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppCores.textoSecundario,
                          ),
                        ),
                        const SizedBox(height: 8),

                        _chipStatus(status),

                        _indicadorExpediente(os),

                        _indicadorJanela(os),

                        const SizedBox(height: 14),

                        Row(
                          children: [
                            Expanded(
                              child: _cardHorario(
                                titulo: 'Agendado',
                                valor: os['janela_inicio_agendada'],
                                icone: Icons.event_rounded,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _cardHorario(
                                titulo: 'Final previsto',
                                valor: finalPrevisto,
                                icone: Icons.flag_outlined,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 12),
                        _informacaoAtendimento(
                          icone: Icons.location_city,
                          titulo: 'CIDADE DO ATENDIMENTO',
                          descricao: cidade,
                        ),

                        const SizedBox(height: 10),
                        _informacaoAtendimento(
                          icone: Icons.location_on_outlined,
                          titulo: 'ENDEREÇO',
                          descricao: enderecoCompleto,
                        ),

                        for (final b in dadosServico.blocos) ...[
                          const SizedBox(height: 10),
                          _informacaoAtendimento(
                            icone: b.icone,
                            titulo: b.titulo,
                            descricao: b.texto,
                          ),
                        ],

                        if (ordemRota != null || minutosTrecho != null) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              if (ordemRota != null)
                                _infoRota(Icons.alt_route, 'Parada $ordemRota'),
                              if (minutosTrecho != null)
                                _infoRota(
                                  Icons.directions_car_outlined,
                                  '$minutosTrecho min de trajeto',
                                ),
                            ],
                          ),
                        ],

                        const SizedBox(height: 14),

                        SizedBox(
                          width: double.infinity,
                          height: 42,
                          child: OutlinedButton.icon(
                            onPressed: () => _abrirDetalhes(context, os),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppCores.primaria,
                              side: const BorderSide(color: AppCores.primaria),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(
                              Icons.visibility_outlined,
                              size: 17,
                            ),
                            label: const Text(
                              'Ver detalhes do atendimento',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),

                        // Avisar o cliente pelo WhatsApp do próprio técnico.
                        if (WhatsappCliente.temTelefone(os)) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 42,
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  WhatsappCliente.mostrarOpcoes(context, os),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF25D366),
                                side: const BorderSide(
                                    color: Color(0xFF25D366)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: const Icon(Icons.chat_rounded, size: 17),
                              label: const Text(
                                'Avisar cliente no WhatsApp',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        }),
        if (finalizadas.isNotEmpty) ...[
          _cabecalhoFinalizadas(finalizadas.length),
          ...finalizadas.map((os) => _cardResumido(context, os)),
        ],
      ],
    );
  }
}
