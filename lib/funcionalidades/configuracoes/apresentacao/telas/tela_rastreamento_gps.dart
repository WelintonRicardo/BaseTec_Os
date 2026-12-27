import 'package:flutter/material.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';
import '../widgets/rotas_base.dart';

class TelaRastreamentoGps extends StatefulWidget {
  const TelaRastreamentoGps({super.key});

  @override
  State<TelaRastreamentoGps> createState() => _TelaRastreamentoGpsState();
}

class _TelaRastreamentoGpsState extends State<TelaRastreamentoGps> {
  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;

  bool _ativo = true;
  bool _exigirGps = false;
  double _precisao = 50;
  double _intervalo = 60;
  double _retencao = 365;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final (id, r) = await ConfigRotas.carregar();
      if (r != null) {
        _ativo = r['rastreamento_ativo'] != false;
        _exigirGps = r['exigir_gps_ligado'] == true;
        _precisao = ((r['precisao_maxima_m'] as num?) ?? 50).toDouble();
        _intervalo = ((r['intervalo_checkpoint_s'] as num?) ?? 60).toDouble();
        _retencao = ((r['retencao_dias'] as num?) ?? 365).toDouble();
      }
      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = ConfigRotas.erro(e);
        _carregando = false;
      });
    }
  }

  void _m(VoidCallback f) => setState(() {
        f();
        _alterado = true;
      });

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      await ConfigRotas.salvar(_empresaId!, {
        'rastreamento_ativo': _ativo,
        'exigir_gps_ligado': _exigirGps,
        'precisao_maxima_m': _precisao.round(),
        'intervalo_checkpoint_s': _intervalo.round(),
        'retencao_dias': _retencao.round(),
      });
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.salvoEVolta(context, 'Preferências de GPS salvas.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${ConfigRotas.erro(e)}');
    }
  }

  String get _retencaoTexto {
    final d = _retencao.round();
    if (d >= 365 && d % 365 == 0) return '${d ~/ 365} ano(s)';
    return '$d dias';
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Rastreamento GPS',
      carregando: _carregando,
      erro: _erro,
      alterado: _alterado,
      salvando: _salvando,
      onSalvar: _salvar,
      larguraMaxima: 1180,
      corpo: _carregando || _erro != null ? const SizedBox() : _corpo(),
    );
  }

  Widget _moldura(Widget principal) {
    return LayoutConfig(
      hero: const HeroConfig(
        icone: Icons.gps_fixed_rounded,
        titulo: 'Rastreamento GPS',
        descricao:
            'Controle como o aparelho do técnico mede o km rodado durante os deslocamentos.',
      ),
      principal: principal,
      lateral: const PainelLateralConfig(
        comoFunciona:
            'O GPS só é usado durante o deslocamento, para medir o km rodado. Fora disso, o aparelho do técnico não envia localização.',
        dicas: [
          'Precisão menor (número maior) descarta menos leituras dentro de veículos.',
          'Intervalos curtos gastam mais bateria e internet do aparelho.',
          'Avise os técnicos de que a localização é registrada no deslocamento.',
          'Lembre de tocar em Salvar ao terminar.',
        ],
      ),
    );
  }

  Widget _corpo() => _moldura(_principal());

  Widget _principal() {
    return Column(children: [
      SecaoOperacao(
        titulo: 'Rastreamento',
        icone: Icons.gps_fixed_rounded,
        descricao:
            'O GPS só é usado durante os deslocamentos, para medir o km rodado.',
        filhos: [
          ChaveConfig(
            titulo: 'Rastrear deslocamentos',
            sub: 'Se desligado, o km rodado não é medido pelo aparelho.',
            valor: _ativo,
            onChanged: (v) => _m(() => _ativo = v),
          ),
          ChaveConfig(
            titulo: 'Exigir GPS ligado',
            sub: 'Impede iniciar o deslocamento com a localização desativada.',
            valor: _exigirGps,
            onChanged: (v) => _m(() => _exigirGps = v),
          ),
        ],
      ),
      if (_ativo) ...[
        SecaoOperacao(
          titulo: 'Qualidade da leitura',
          icone: Icons.tune_rounded,
          filhos: [
            DeslizanteConfig(
              titulo: 'Precisão máxima aceita',
              sub: 'Leituras menos precisas que isso são ignoradas. '
                  'Valores baixos dão mais exatidão, mas podem descartar '
                  'muitas leituras dentro de veículos e em áreas urbanas.',
              valor: _precisao,
              min: 10,
              max: 100,
              divisoes: 18,
              unidade: 'm',
              onChanged: (v) => _m(() => _precisao = v),
            ),
            DeslizanteConfig(
              titulo: 'Envio do km parcial',
              sub: 'De quanto em quanto tempo o aparelho envia o km parcial. '
                  'Intervalos curtos gastam mais bateria e internet.',
              valor: _intervalo,
              min: 15,
              max: 300,
              divisoes: 19,
              unidade: 's',
              onChanged: (v) => _m(() => _intervalo = v),
            ),
          ],
        ),
        SecaoOperacao(
          titulo: 'Privacidade e armazenamento',
          icone: Icons.shield_outlined,
          filhos: [
            DeslizanteConfig(
              titulo: 'Guardar histórico por $_retencaoTexto',
              sub: 'Prazo desejado de guarda dos deslocamentos. '
                  'Informe aos técnicos que o aparelho registra a localização durante o deslocamento.',
              valor: _retencao,
              min: 30,
              max: 1095,
              divisoes: 35,
              unidade: 'dias',
              onChanged: (v) => _m(() => _retencao = v),
            ),
          ],
        ),
      ],
    ]);
  }
}
