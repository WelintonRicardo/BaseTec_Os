import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';
import '../widgets/rotas_base.dart';

class TelaDeslocamentos extends StatefulWidget {
  const TelaDeslocamentos({super.key});

  @override
  State<TelaDeslocamentos> createState() => _TelaDeslocamentosState();
}

class _TelaDeslocamentosState extends State<TelaDeslocamentos> {
  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;

  bool _exigir = false;
  bool _encerrarAoChegar = true;
  double _raio = 100;
  double _alertaMin = 90;
  final _valorKm = TextEditingController(text: '0,00');

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _valorKm.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final (id, r) = await ConfigRotas.carregar();
      if (r != null) {
        _exigir = r['exigir_deslocamento_antes_execucao'] == true;
        _encerrarAoChegar = r['encerrar_ao_chegar'] != false;
        _raio = ((r['raio_chegada_m'] as num?) ?? 100).toDouble();
        _alertaMin =
            ((r['alerta_deslocamento_longo_min'] as num?) ?? 90).toDouble();
        final v = ((r['valor_km'] as num?) ?? 0).toDouble();
        _valorKm.text = v.toStringAsFixed(2).replaceAll('.', ',');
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
    final v = double.tryParse(_valorKm.text.trim().replaceAll(',', '.'));
    if (v == null || v < 0 || v > 100) {
      OperacaoBase.aviso(context, 'Valor por km inválido (0 a 100).');
      return;
    }
    setState(() => _salvando = true);
    try {
      await ConfigRotas.salvar(_empresaId!, {
        'exigir_deslocamento_antes_execucao': _exigir,
        'encerrar_ao_chegar': _encerrarAoChegar,
        'raio_chegada_m': _raio.round(),
        'alerta_deslocamento_longo_min': _alertaMin.round(),
        'valor_km': v,
      });
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.salvoEVolta(context, 'Regras de deslocamento salvas.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${ConfigRotas.erro(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Deslocamentos',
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
        icone: Icons.directions_car_outlined,
        titulo: 'Deslocamentos',
        descricao:
            'Defina como o deslocamento do técnico até o cliente é iniciado, encerrado e acompanhado.',
      ),
      principal: principal,
      lateral: const PainelLateralConfig(
        comoFunciona:
            'O deslocamento é o trajeto do técnico até o endereço da OS. O sistema mede o km rodado e avisa o gestor quando o trajeto demora mais que o esperado.',
        dicas: [
          'Exigir o deslocamento garante que o km de todas as OS seja registrado.',
          'Um raio de chegada de 100 m costuma funcionar bem em áreas urbanas.',
          'O valor por km serve de base para custo de combustível ou reembolso.',
          'Lembre de tocar em Salvar ao terminar.',
        ],
      ),
    );
  }

  Widget _corpo() => _moldura(_principal());

  Widget _principal() {
    return Column(children: [
      SecaoOperacao(
        titulo: 'Início e encerramento',
        icone: Icons.directions_car_outlined,
        filhos: [
          ChaveConfig(
            titulo: 'Exigir deslocamento antes da execução',
            sub: 'O técnico precisa tocar em "Iniciar deslocamento" antes de começar a OS.',
            valor: _exigir,
            onChanged: (v) => _m(() => _exigir = v),
          ),
          ChaveConfig(
            titulo: 'Encerrar ao chegar no cliente',
            sub: 'Finaliza o deslocamento automaticamente quando o técnico chega ao endereço.',
            valor: _encerrarAoChegar,
            onChanged: (v) => _m(() => _encerrarAoChegar = v),
          ),
          if (_encerrarAoChegar)
            DeslizanteConfig(
              titulo: 'Raio de chegada',
              sub: 'Distância do endereço em que o técnico é considerado no local.',
              valor: _raio,
              min: 30,
              max: 500,
              divisoes: 47,
              unidade: 'm',
              onChanged: (v) => _m(() => _raio = v),
            ),
        ],
      ),
      SecaoOperacao(
        titulo: 'Alertas',
        icone: Icons.notifications_active_outlined,
        filhos: [
          DeslizanteConfig(
            titulo: 'Deslocamento muito longo',
            sub: 'Avisa o gestor se um deslocamento passar deste tempo.',
            valor: _alertaMin,
            min: 15,
            max: 240,
            divisoes: 15,
            unidade: 'min',
            onChanged: (v) => _m(() => _alertaMin = v),
          ),
        ],
      ),
      SecaoOperacao(
        titulo: 'Custo do deslocamento',
        icone: Icons.payments_outlined,
        descricao: 'Base para calcular o custo de combustível ou reembolso por km rodado.',
        filhos: [
          SizedBox(
            width: 220,
            child: TextField(
              controller: _valorKm,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9,\.]')),
              ],
              style: const TextStyle(color: AppCores.textoPrincipal),
              decoration:
                  OperacaoBase.deco('Valor por km', sufixo: 'R\$/km'),
              onChanged: (_) => _m(() {}),
            ),
          ),
        ],
      ),
    ]);
  }
}
