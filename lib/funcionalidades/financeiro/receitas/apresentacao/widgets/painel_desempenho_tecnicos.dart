
import 'package:flutter/material.dart';

import '../../../../../compartilhado/tema_cores.dart';
import '../../dominio/modelos/desempenho_tecnico_receita_model.dart';

class PainelDesempenhoTecnicos extends StatelessWidget {
  const PainelDesempenhoTecnicos({
    super.key,
    required this.tecnicos,
    required this.formatarMoeda,
  });

  final List<DesempenhoTecnicoReceitaModel> tecnicos;
  final String Function(double valor) formatarMoeda;

  @override
  Widget build(BuildContext context) {
    if (tecnicos.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: AppCores.gradienteCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: const Column(
          children: [
            Icon(
              Icons.engineering_outlined,
              color: AppCores.textoCinza,
              size: 36,
            ),
            SizedBox(height: 12),
            Text(
              'Nenhum desempenho disponível',
              style: TextStyle(
                color: AppCores.textoBranco,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Os dados aparecerão quando houver ordens '
              'concluídas ou recebimentos vinculados a técnicos.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppCores.textoCinza,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        for (int i = 0; i < tecnicos.length; i++) ...[
          _CardTecnico(
            tecnico: tecnicos[i],
            formatarMoeda: formatarMoeda,
          ),
          if (i != tecnicos.length - 1)
            const SizedBox(height: 14),
        ],
      ],
    );
  }
}

class _CardTecnico extends StatelessWidget {
  const _CardTecnico({
    required this.tecnico,
    required this.formatarMoeda,
  });

  final DesempenhoTecnicoReceitaModel tecnico;
  final String Function(double valor) formatarMoeda;

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;
    final mobile = largura < 600;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(mobile ? 16 : 22),
      decoration: BoxDecoration(
        gradient: AppCores.gradienteCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // IDENTIFICAÇÃO DO TÉCNICO
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppCores.primaria.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.engineering_rounded,
                  color: AppCores.primaria,
                  size: 25,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tecnico.nomeTecnico,
                      style: const TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${tecnico.quantidadeOSConcluidas} OS concluídas'
                      '  •  ${tecnico.quantidadeOSRecebidas} recebidas',
                      style: const TextStyle(
                        color: AppCores.textoCinza,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // RESUMO FINANCEIRO
          Row(
            children: [
              Expanded(
                child: _ResumoValor(
                  titulo: 'Faturado',
                  valor: formatarMoeda(tecnico.totalFaturado),
                  cor: AppCores.primaria,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ResumoValor(
                  titulo: 'Recebido',
                  valor: formatarMoeda(tecnico.totalRecebido),
                  cor: AppCores.receita,
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          Container(
            height: 1,
            color: AppCores.bordaEscura,
          ),

          const SizedBox(height: 16),

          const Text(
            'COMPOSIÇÃO DO FATURAMENTO',
            style: TextStyle(
              color: AppCores.textoCinza,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),

          const SizedBox(height: 14),

          _LinhaComponente(
            titulo: 'Mão de obra',
            valor: formatarMoeda(tecnico.maoObraFaturada),
            cor: AppCores.primaria,
          ),

          _LinhaComponente(
            titulo: 'Peças',
            valor: formatarMoeda(tecnico.pecasFaturadas),
            cor: AppCores.primaria,
          ),

          _LinhaComponente(
            titulo: 'Deslocamento',
            valor: formatarMoeda(tecnico.deslocamentoFaturado),
            cor: AppCores.primaria,
          ),

          const SizedBox(height: 20),

          const Text(
            'COMPOSIÇÃO DOS RECEBIMENTOS',
            style: TextStyle(
              color: AppCores.textoCinza,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),

          const SizedBox(height: 14),

          _LinhaComponente(
            titulo: 'Mão de obra',
            valor: formatarMoeda(tecnico.maoObraRecebida),
            cor: AppCores.receita,
          ),

          _LinhaComponente(
            titulo: 'Peças',
            valor: formatarMoeda(tecnico.pecasRecebidas),
            cor: AppCores.receita,
          ),

          _LinhaComponente(
            titulo: 'Deslocamento',
            valor: formatarMoeda(tecnico.deslocamentoRecebido),
            cor: AppCores.receita,
          ),

          const SizedBox(height: 20),

          // QUILOMETRAGEM - FUNDO ESCURO SÓLIDO
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: AppCores.fundoEscuro,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppCores.bordaEscura,
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.route_outlined,
                  color: AppCores.graficoAzul,
                  size: 23,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Quilometragem registrada',
                        style: TextStyle(
                          color: AppCores.textoCinza,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${tecnico.kmRodados.toStringAsFixed(1).replaceAll('.', ',')} km',
                        style: const TextStyle(
                          color: AppCores.textoBranco,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'Recebido / km',
                      style: TextStyle(
                        color: AppCores.textoCinza,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatarMoeda(tecnico.valorRecebidoPorKm),
                      style: const TextStyle(
                        color: AppCores.receita,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ResumoValor extends StatelessWidget {
  const _ResumoValor({
    required this.titulo,
    required this.valor,
    required this.cor,
  });

  final String titulo;
  final String valor;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: cor.withOpacity(0.20),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: TextStyle(
              color: cor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valor,
              style: const TextStyle(
                color: AppCores.textoBranco,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinhaComponente extends StatelessWidget {
  const _LinhaComponente({
    required this.titulo,
    required this.valor,
    required this.cor,
  });

  final String titulo;
  final String valor;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(
              titulo,
              style: const TextStyle(
                color: AppCores.textoCinza,
                fontSize: 12,
              ),
            ),
          ),
          Text(
            valor,
            style: TextStyle(
              color: cor,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
