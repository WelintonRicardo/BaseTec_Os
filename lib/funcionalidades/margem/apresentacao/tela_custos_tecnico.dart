import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import 'package:basetec_os/funcionalidades/configuracoes/apresentacao/widgets/config_blocos.dart';
import 'package:basetec_os/funcionalidades/configuracoes/apresentacao/widgets/operacao_base.dart';
import 'package:basetec_os/funcionalidades/configuracoes/apresentacao/widgets/rotas_base.dart';
import '../dados/margem_repositorio.dart';
import 'tela_margem_os.dart';

/// Quanto a base paga a UM técnico: por hora ou salário, valor por km e
/// comissão. Esses valores entram no cálculo da margem de cada OS dele.
class TelaCustosTecnico extends StatefulWidget {
  final String tecnicoId;
  final String nome;

  const TelaCustosTecnico({
    super.key,
    required this.tecnicoId,
    required this.nome,
  });

  @override
  State<TelaCustosTecnico> createState() => _TelaCustosTecnicoState();
}

class _TelaCustosTecnicoState extends State<TelaCustosTecnico> {
  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;
  bool _semCadastro = false;

  String _tipo = 'hora'; // hora | salario | nenhum
  bool _usarKmEmpresa = true;
  double _kmEmpresa = 0;

  final _valorHora = TextEditingController();
  final _salario = TextEditingController();
  final _horasMes = TextEditingController(text: '176');
  final _valorKm = TextEditingController();
  final _comissao = TextEditingController();

  @override
  void initState() {
    super.initState();
    for (final c in [_valorHora, _salario, _horasMes, _valorKm, _comissao]) {
      c.addListener(_mudou);
    }
    _carregar();
  }

  @override
  void dispose() {
    _valorHora.dispose();
    _salario.dispose();
    _horasMes.dispose();
    _valorKm.dispose();
    _comissao.dispose();
    super.dispose();
  }

  bool _carregandoCampos = false;

  void _mudou() {
    if (_carregandoCampos || !mounted) return;
    setState(() => _alterado = true);
  }

  String _fmt(double v) => v == 0 ? '' : v.toStringAsFixed(2).replaceAll('.', ',');

  double? _num(String t) {
    final s = t.trim().replaceAll(',', '.');
    if (s.isEmpty) return 0;
    return double.tryParse(s);
  }

  Future<void> _carregar() async {
    try {
      final (id, cfg) = await ConfigRotas.carregar();
      final c = await MargemRepositorio.carregarCustosTecnico(widget.tecnicoId);

      _carregandoCampos = true;
      _kmEmpresa = ((cfg?['valor_km'] as num?) ?? 0).toDouble();

      if (c != null) {
        _tipo = c.tipo;
        _valorHora.text = _fmt(c.valorHora);
        _salario.text = _fmt(c.salario);
        _horasMes.text = c.horasMes.toStringAsFixed(0);
        _usarKmEmpresa = c.valorKm == null;
        _valorKm.text = c.valorKm == null ? '' : _fmt(c.valorKm!);
        _comissao.text = c.comissaoPct == 0
            ? ''
            : c.comissaoPct.toStringAsFixed(1).replaceAll('.', ',');
      }
      _carregandoCampos = false;

      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _semCadastro = c == null;
        _carregando = false;
      });
    } catch (e) {
      _carregandoCampos = false;
      if (!mounted) return;
      setState(() {
        _erro = MargemRepositorio.erro(e);
        _carregando = false;
      });
    }
  }

  // Valores atuais (para o exemplo ao vivo)
  double get _custoHora {
    if (_tipo == 'hora') return _num(_valorHora.text) ?? 0;
    if (_tipo == 'salario') {
      final h = _num(_horasMes.text) ?? 0;
      return h > 0 ? (_num(_salario.text) ?? 0) / h : 0;
    }
    return 0;
  }

  double get _custoKm =>
      _usarKmEmpresa ? _kmEmpresa : (_num(_valorKm.text) ?? 0);

  double get _comissaoPct => _num(_comissao.text) ?? 0;

  Future<void> _salvar() async {
    final vh = _num(_valorHora.text);
    final sal = _num(_salario.text);
    final hm = _num(_horasMes.text);
    final km = _usarKmEmpresa ? null : _num(_valorKm.text);
    final com = _num(_comissao.text);

    String? erro;
    if (vh == null || vh < 0 || vh > 5000) {
      erro = 'Valor por hora inválido.';
    } else if (sal == null || sal < 0 || sal > 1000000) {
      erro = 'Salário inválido.';
    } else if (hm == null || hm <= 0 || hm > 744) {
      erro = 'Horas por mês inválidas (1 a 744).';
    } else if (!_usarKmEmpresa && (km == null || km < 0 || km > 100)) {
      erro = 'Valor por km inválido (0 a 100).';
    } else if (com == null || com < 0 || com > 100) {
      erro = 'Comissão inválida (0 a 100%).';
    }

    if (erro != null) {
      OperacaoBase.aviso(context, erro);
      return;
    }

    setState(() => _salvando = true);
    try {
      await MargemRepositorio.salvarCustosTecnico(
        _empresaId ?? await OperacaoBase.empresaId(),
        TecnicoCustos(
          tecnicoId: widget.tecnicoId,
          tipo: _tipo,
          valorHora: vh!,
          salario: sal!,
          horasMes: hm!,
          valorKm: km,
          comissaoPct: com!,
        ),
      );
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.salvoEVolta(context, 'Custos de ${widget.nome} salvos.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${MargemRepositorio.erro(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Custos do técnico',
      carregando: _carregando,
      erro: _erro,
      alterado: _alterado,
      salvando: _salvando,
      onSalvar: _salvar,
      larguraMaxima: 1180,
      corpo: _carregando || _erro != null ? const SizedBox() : _corpo(),
    );
  }

  Widget _corpo() {
    return LayoutConfig(
      hero: HeroConfig(
        icone: Icons.payments_outlined,
        titulo: 'Custos de ${widget.nome}',
        descricao:
            'Informe como você paga este técnico. Com isso o sistema calcula '
            'quanto cada OS dele realmente deixa de lucro.',
      ),
      principal: _principal(),
      lateral: const PainelLateralConfig(
        comoFunciona:
            'Cada técnico pode ter um jeito diferente de ser pago. O custo '
            'da hora, o valor por km e a comissão entram na margem de cada '
            'OS atendida por ele. Se você não preencher, o sistema usa os '
            'valores padrão da empresa.',
        dicas: [
          'Por salário: use o total com encargos e as horas reais trabalhadas no mês.',
          'Deixe a comissão em branco se o técnico não recebe percentual.',
          'Estes valores só são vistos por você, nunca pelo técnico.',
          'Mudar os valores recalcula a margem das OS do período consultado.',
        ],
      ),
    );
  }

  Widget _principal() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_semCadastro) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppCores.alerta.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppCores.alerta.withValues(alpha: 0.35)),
            ),
            child: const Row(
              children: [
                Icon(Icons.lightbulb_outline_rounded,
                    size: 18, color: AppCores.alerta),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Este técnico ainda não tem custos cadastrados. Preencha '
                    'abaixo e toque em Salvar.',
                    style: TextStyle(
                        color: AppCores.textoPrincipal, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        SecaoOperacao(
          titulo: 'Como você paga o tempo dele',
          icone: Icons.schedule_rounded,
          descricao: 'Escolha a forma que combina com o combinado com o técnico.',
          filhos: [
            _opcaoTipo('hora', Icons.timer_outlined, 'Por hora',
                'Você paga um valor fixo por hora trabalhada.'),
            _opcaoTipo('salario', Icons.account_balance_wallet_outlined,
                'Salário mensal',
                'O sistema divide o salário pelas horas do mês e acha o custo da hora.'),
            _opcaoTipo('nenhum', Icons.block_rounded, 'Não considerar',
                'O tempo dele não entra no custo das OS.'),
            const SizedBox(height: 6),
            if (_tipo == 'hora')
              _campo(_valorHora, 'Valor por hora', 'R\$/h'),
            if (_tipo == 'salario')
              LinhaCamposConfig(campos: [
                _campo(_salario, 'Salário mensal (com encargos)', 'R\$'),
                _campo(_horasMes, 'Horas trabalhadas no mês', 'h',
                    decimal: false),
              ]),
            if (_tipo != 'nenhum') ...[
              const SizedBox(height: 10),
              _destaque(
                  'Custo da hora considerado: ${moedaMargem(_custoHora)}'),
            ],
          ],
        ),
        SecaoOperacao(
          titulo: 'Km rodado',
          icone: Icons.directions_car_outlined,
          descricao: 'Quanto você paga ou custa cada km que ele roda.',
          filhos: [
            LinhaChaveConfig(
              icone: Icons.business_rounded,
              titulo: 'Usar o valor por km da empresa',
              subtitulo: _kmEmpresa > 0
                  ? 'Hoje: ${moedaMargem(_kmEmpresa)} por km (Configurações > Deslocamentos).'
                  : 'Ainda não há valor por km da empresa. Defina em Configurações > Deslocamentos ou informe um valor só para este técnico.',
              valor: _usarKmEmpresa,
              onChanged: (v) => setState(() {
                _usarKmEmpresa = v;
                _alterado = true;
              }),
            ),
            if (!_usarKmEmpresa)
              _campo(_valorKm, 'Valor por km deste técnico', 'R\$/km'),
          ],
        ),
        SecaoOperacao(
          titulo: 'Comissão (opcional)',
          icone: Icons.percent_rounded,
          descricao:
              'Se ele recebe um percentual do valor de cada OS, informe aqui.',
          filhos: [
            _campo(_comissao, 'Comissão sobre a receita da OS', '%'),
          ],
        ),
        SecaoOperacao(
          titulo: 'Exemplo com estes valores',
          icone: Icons.calculate_outlined,
          filhos: [_exemplo()],
        ),
      ],
    );
  }

  Widget _opcaoTipo(String id, IconData ic, String t, String sub) {
    final sel = _tipo == id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: sel
            ? AppCores.primaria.withValues(alpha: 0.12)
            : AppCores.fundoEscuro,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() {
            _tipo = id;
            _alterado = true;
          }),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: sel ? AppCores.primaria : AppCores.bordaEscura,
                width: sel ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(ic,
                    color: sel ? AppCores.primaria : AppCores.textoSecundario),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t,
                          style: const TextStyle(
                              color: AppCores.textoPrincipal,
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(sub,
                          style: const TextStyle(
                              color: AppCores.textoCinza,
                              fontSize: 12,
                              height: 1.3)),
                    ],
                  ),
                ),
                if (sel)
                  const Icon(Icons.check_circle_rounded,
                      color: AppCores.primaria, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _campo(TextEditingController c, String rotulo, String sufixo,
      {bool decimal = true}) {
    return TextField(
      controller: c,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
            RegExp(decimal ? r'[0-9,\.]' : r'[0-9]')),
      ],
      style: const TextStyle(color: AppCores.textoPrincipal),
      decoration: OperacaoBase.deco(rotulo, sufixo: sufixo),
    );
  }

  Widget _destaque(String t) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppCores.primaria.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(children: [
          const Icon(Icons.info_outline_rounded,
              size: 18, color: AppCores.primaria),
          const SizedBox(width: 8),
          Expanded(
            child: Text(t,
                style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  Widget _exemplo() {
    const receita = 300.0, horas = 2.0, km = 20.0;
    final custoHora = horas * _custoHora;
    final custoKm = km * _custoKm;
    final comissao = receita * _comissaoPct / 100;
    final custo = custoHora + custoKm + comissao;
    final lucro = receita - custo;

    Widget l(String t, double v, {bool forte = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Expanded(
              child: Text(t,
                  style: TextStyle(
                      color: forte
                          ? AppCores.textoPrincipal
                          : AppCores.textoSecundario,
                      fontSize: 12.5,
                      fontWeight: forte ? FontWeight.w700 : FontWeight.w400)),
            ),
            Text(moedaMargem(v),
                style: TextStyle(
                    color: forte
                        ? AppCores.textoPrincipal
                        : AppCores.textoSecundario,
                    fontSize: 12.5,
                    fontWeight: forte ? FontWeight.w700 : FontWeight.w400)),
          ]),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Uma OS de R\$ 300,00, com 2 horas de trabalho e 20 km rodados:',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        l('Receita da OS', receita),
        l('Horas (2 h)', -custoHora),
        l('Km (20 km)', -custoKm),
        if (_comissaoPct > 0) l('Comissão', -comissao),
        l('Lucro da OS', lucro, forte: true),
      ],
    );
  }
}
