import 'package:flutter/material.dart';

import '../../../../compartilhado/upgrade/upgrade_global.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../../assinatura/dados/lancamento.dart';
import '../../assinatura/dados/plano_assinatura.dart';
import 'tela_forma_pagamento.dart';

/// ======================================================
/// RESUMO DA CONTRATAÇÃO (etapa 1 de 3)
/// Plano -> Pagamento -> Confirmação
/// ======================================================

class TelaResumoContratacao extends StatelessWidget {
  final PlanoAssinatura plano;
  final int tecnicos;
  final Lancamento lancamento;
  final bool anual;

  const TelaResumoContratacao({
    super.key,
    required this.plano,
    required this.tecnicos,
    this.anual = false,
    this.lancamento = Lancamento.inativo,
  });

  void _continuarParaPagamento(BuildContext context) {
    // O valor NUNCA vai do app: o servidor recalcula o preço a partir
    // da tabela planos_assinatura usando só o código e os técnicos.
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TelaFormaPagamento(
          plano: plano,
          tecnicos: tecnicos,
          anual: anual,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final adicionais = plano.tecnicosAdicionais(tecnicos);
    final totalAdicionais = adicionais * plano.precoTecnicoAdicional;
    final total = plano.totalMensal(tecnicos);

    return OcultarUpgrade(
      child: Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppCores.textoPrincipal),
        title: const Text(
          'Resumo da contratação',
          style: TextStyle(
            color: AppCores.textoPrincipal,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Etapas(atual: 0),
                  const SizedBox(height: 26),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppCores.cardEscuro,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppCores.bordaEscura),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              plano.iconeData,
                              color: AppCores.primaria,
                              size: 28,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Plano ${plano.nome}',
                                style: const TextStyle(
                                  color: AppCores.textoPrincipal,
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          plano.descricao,
                          style: const TextStyle(
                            color: AppCores.textoSecundario,
                            fontSize: 12,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Divider(color: AppCores.bordaEscura),
                        const SizedBox(height: 10),
                        _LinhaValor(
                          rotulo: anual
                              ? 'Plano ${plano.nome} (10 meses × ${formatarMoeda(plano.precoMensal)})'
                              : 'Plano ${plano.nome} (mensal)',
                          valor: formatarMoeda(plano.precoMensal),
                        ),
                        _LinhaValor(
                          rotulo: 'Técnicos incluídos',
                          valor: '${plano.tecnicosIncluidos}',
                        ),
                        if (adicionais > 0)
                          _LinhaValor(
                            rotulo: '$adicionais técnico(s) adicional(is) '
                                '× ${formatarMoeda(plano.precoTecnicoAdicional)}',
                            valor: formatarMoeda(totalAdicionais),
                          ),
                        _LinhaValor(
                          rotulo: 'Limite de OS por ciclo',
                          valor: plano.limiteOsTexto,
                        ),
                        const SizedBox(height: 6),
                        const Divider(color: AppCores.bordaEscura),
                        const SizedBox(height: 6),
                        if (anual)
                          _LinhaValor(
                            rotulo: '12 meses pagando mês a mês',
                            valor: formatarMoeda(plano.totalDozeMeses(tecnicos)),
                          ),
                        _LinhaValor(
                          rotulo: anual ? 'Total do plano anual' : 'Total mensal',
                          valor: formatarMoeda(
                            anual ? plano.totalAnual(tecnicos) : total,
                          ),
                          destaque: true,
                        ),
                        if (anual)
                          _LinhaValor(
                            rotulo: 'Você economiza (2 meses grátis)',
                            valor: formatarMoeda(
                              plano.totalDozeMeses(tecnicos) -
                                  plano.totalAnual(tecnicos),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (lancamento.emPromocao) ...[
                    _Informacao(
                      icone: Icons.local_fire_department_rounded,
                      texto: 'Preço de lançamento (${lancamento.textoVagas.toLowerCase()}). '
                          'Depois das vagas o plano passa a custar '
                          '${formatarMoeda(lancamento.precoDepois(plano.codigo) ?? plano.precoMensal)}'
                          '/mês para novos assinantes; a sua assinatura mantém '
                          'o valor de lançamento.',
                    ),
                    const SizedBox(height: 10),
                  ],
                  _Informacao(
                    icone: Icons.event_repeat_rounded,
                    texto: anual
                        ? 'Você paga 10 meses agora e usa o plano por 12 meses. '
                            'A renovação é anual, na data da confirmação do '
                            'primeiro pagamento. O limite de OS continua '
                            'renovando todo mês.'
                        : 'A assinatura é mensal e renovada todo mês na '
                            'data da confirmação do primeiro pagamento.',
                  ),
                  if (anual) ...[
                    const SizedBox(height: 10),
                    const _Informacao(
                      icone: Icons.lock_outline_rounded,
                      texto: 'No plano anual, mudanças de plano ou de técnicos '
                          'são feitas pelo suporte.',
                    ),
                  ],
                  const SizedBox(height: 10),
                  const _Informacao(
                    icone: Icons.history_rounded,
                    texto: 'O histórico de utilização dos ciclos anteriores '
                        'é preservado.',
                  ),
                  const SizedBox(height: 10),
                  const _Informacao(
                    icone: Icons.groups_rounded,
                    texto: 'Você poderá ajustar a quantidade de técnicos '
                        'depois, conforme as regras do plano.',
                  ),
                  const SizedBox(height: 26),
                  ElevatedButton(
                    onPressed: () => _continuarParaPagamento(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppCores.primaria,
                      foregroundColor: AppCores.textoBranco,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Continuar para o pagamento',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      'Escolher outro plano',
                      style: TextStyle(color: AppCores.textoSecundario),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ));
  }
}

// =========================================================
// ETAPAS DA CONTRATAÇÃO
// =========================================================

class _Etapas extends StatelessWidget {
  /// Posição atual (começa em 0).
  final int atual;

  static const List<String> _nomes = ['Plano', 'Pagamento', 'Confirmação'];

  const _Etapas({required this.atual});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(_nomes.length, (i) {
        final ativo = i <= atual;

        return Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 2,
                      color: i == 0
                          ? Colors.transparent
                          : (ativo
                              ? AppCores.primaria
                              : AppCores.bordaEscura),
                    ),
                  ),
                  CircleAvatar(
                    radius: 13,
                    backgroundColor:
                        ativo ? AppCores.primaria : AppCores.cardEscuro,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 2,
                      color: i == _nomes.length - 1
                          ? Colors.transparent
                          : (i < atual
                              ? AppCores.primaria
                              : AppCores.bordaEscura),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _nomes[i],
                style: TextStyle(
                  color: ativo
                      ? AppCores.textoPrincipal
                      : AppCores.textoSecundario,
                  fontSize: 11,
                  fontWeight: ativo ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

// =========================================================
// LINHA DE VALOR
// =========================================================

class _LinhaValor extends StatelessWidget {
  final String rotulo;
  final String valor;
  final bool destaque;

  const _LinhaValor({
    required this.rotulo,
    required this.valor,
    this.destaque = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              rotulo,
              style: TextStyle(
                color: destaque
                    ? AppCores.textoPrincipal
                    : AppCores.textoSecundario,
                fontSize: destaque ? 15 : 13,
                fontWeight: destaque ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            valor,
            style: TextStyle(
              color: AppCores.textoPrincipal,
              fontSize: destaque ? 20 : 13,
              fontWeight: destaque ? FontWeight.bold : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================
// INFORMAÇÃO
// =========================================================

class _Informacao extends StatelessWidget {
  final IconData icone;
  final String texto;

  const _Informacao({
    required this.icone,
    required this.texto,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icone, color: AppCores.primaria, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            texto,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}