import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/notificacoes_base.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';
import '../widgets/rotas_base.dart'
    show ChaveConfig, DeslizanteConfig, OpcoesConfig;

class TelaLembretesAutomaticos extends StatefulWidget {
  const TelaLembretesAutomaticos({super.key});

  @override
  State<TelaLembretesAutomaticos> createState() =>
      _TelaLembretesAutomaticosState();
}

class _TelaLembretesAutomaticosState extends State<TelaLembretesAutomaticos> {
  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;

  double _tecnicoMin = 30;
  bool _cliente = false;
  double _clienteHoras = 24;
  String _clienteCanal = 'whatsapp';
  bool _posServico = false;
  double _posHoras = 24;
  bool _garantia = false;
  double _garantiaDias = 15;
  bool _revisao = false;
  double _revisaoDias = 180;
  String _inicio = '08:00';
  String _fim = '20:00';
  bool _semDomingo = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final (id, r) = await NotifBase.carregar();
      if (r != null) {
        double n(String k, double p) => ((r[k] as num?) ?? p).toDouble();
        _tecnicoMin = n('lembrete_tecnico_min', 30);
        _cliente = r['lembrete_cliente'] == true;
        _clienteHoras = n('lembrete_cliente_horas', 24);
        _clienteCanal = (r['lembrete_cliente_canal'] ?? 'whatsapp').toString();
        _posServico = r['pos_servico'] == true;
        _posHoras = n('pos_servico_horas', 24);
        _garantia = r['lembrete_garantia'] == true;
        _garantiaDias = n('lembrete_garantia_dias', 15);
        _revisao = r['lembrete_revisao'] == true;
        _revisaoDias = n('lembrete_revisao_dias', 180);
        _inicio = (r['janela_inicio'] ?? '08:00').toString();
        _fim = (r['janela_fim'] ?? '20:00').toString();
        _semDomingo = r['nao_enviar_domingo'] != false;
      }
      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = NotifBase.erro(e);
        _carregando = false;
      });
    }
  }

  void _m(VoidCallback f) => setState(() {
        f();
        _alterado = true;
      });

  int _min(String h) {
    final p = h.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  Future<void> _salvar() async {
    if (_min(_fim) <= _min(_inicio)) {
      OperacaoBase.aviso(
          context, 'A janela de envio termina antes de começar. Confira os horários.');
      return;
    }
    setState(() => _salvando = true);
    try {
      await NotifBase.salvar(_empresaId!, {
        'lembrete_tecnico_min': _tecnicoMin.round(),
        'lembrete_cliente': _cliente,
        'lembrete_cliente_horas': _clienteHoras.round(),
        'lembrete_cliente_canal': _clienteCanal,
        'pos_servico': _posServico,
        'pos_servico_horas': _posHoras.round(),
        'lembrete_garantia': _garantia,
        'lembrete_garantia_dias': _garantiaDias.round(),
        'lembrete_revisao': _revisao,
        'lembrete_revisao_dias': _revisaoDias.round(),
        'janela_inicio': _inicio,
        'janela_fim': _fim,
        'nao_enviar_domingo': _semDomingo,
      });
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.aviso(context, 'Lembretes salvos.', ok: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${NotifBase.erro(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Lembretes automáticos',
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
        icone: Icons.alarm_rounded,
        titulo: 'Lembretes automáticos',
        descricao:
            'Envie lembretes ao técnico e ao cliente sem precisar lembrar de cada visita.',
      ),
      principal: principal,
      lateral: const PainelLateralConfig(
        comoFunciona:
            'O sistema envia os lembretes sozinho, antes da visita, para reduzir faltas e atrasos. Escolha quem recebe e com quanta antecedência.',
        dicas: [
          'Lembrar o cliente na véspera reduz visitas perdidas.',
          'Lembretes demais incomodam: use antecedência razoável.',
          'Lembre de tocar em Salvar ao terminar.',
        ],
      ),
    );
  }

  Widget _corpo() => _moldura(_principal());

  Widget _principal() {
    return Column(children: [
      SecaoOperacao(
        titulo: 'Para o técnico',
        icone: Icons.engineering_outlined,
        filhos: [
          DeslizanteConfig(
            titulo: 'Lembrar antes da OS',
            sub: _tecnicoMin == 0
                ? 'Desligado.'
                : 'O técnico recebe um aviso ${_tecnicoMin.round()} min antes do horário da OS. Use 0 para desligar.',
            valor: _tecnicoMin,
            min: 0,
            max: 120,
            divisoes: 8,
            unidade: 'min',
            onChanged: (v) => _m(() => _tecnicoMin = v),
          ),
        ],
      ),
      SecaoOperacao(
        titulo: 'Para o cliente',
        icone: Icons.person_outline_rounded,
        filhos: [
          ChaveConfig(
              titulo: 'Confirmar visita agendada',
              sub: 'Lembra o cliente do horário combinado.',
              valor: _cliente,
              onChanged: (v) => _m(() => _cliente = v)),
          if (_cliente) ...[
            DeslizanteConfig(
              titulo: 'Enviar com antecedência de',
              sub: 'Antes do início da janela de atendimento.',
              valor: _clienteHoras,
              min: 1,
              max: 72,
              divisoes: 71,
              unidade: 'h',
              onChanged: (v) => _m(() => _clienteHoras = v),
            ),
            OpcoesConfig<String>(
              titulo: 'Enviar por',
              valor: _clienteCanal,
              opcoes: const [
                ('whatsapp', 'WhatsApp', 'Mensagem pelo WhatsApp da empresa.'),
                ('email', 'E-mail', 'Mensagem para o e-mail do cliente.'),
              ],
              onChanged: (v) => _m(() => _clienteCanal = v),
            ),
          ],
          const Divider(color: AppCores.bordaEscura, height: 24),
          ChaveConfig(
              titulo: 'Pós-atendimento',
              sub: 'Agradece e pede avaliação do serviço.',
              valor: _posServico,
              onChanged: (v) => _m(() => _posServico = v)),
          if (_posServico)
            DeslizanteConfig(
              titulo: 'Enviar depois de',
              sub: 'Tempo após a conclusão da OS.',
              valor: _posHoras,
              min: 1,
              max: 72,
              divisoes: 71,
              unidade: 'h',
              onChanged: (v) => _m(() => _posHoras = v),
            ),
          ChaveConfig(
              titulo: 'Garantia perto do fim',
              sub: 'Avisa o cliente e abre a chance de uma nova visita.',
              valor: _garantia,
              onChanged: (v) => _m(() => _garantia = v)),
          if (_garantia)
            DeslizanteConfig(
              titulo: 'Avisar antes de acabar',
              sub: 'Dias antes do fim da garantia.',
              valor: _garantiaDias,
              min: 3,
              max: 60,
              divisoes: 57,
              unidade: 'dias',
              onChanged: (v) => _m(() => _garantiaDias = v),
            ),
          ChaveConfig(
              titulo: 'Revisão periódica',
              sub: 'Convida o cliente para uma manutenção preventiva.',
              valor: _revisao,
              onChanged: (v) => _m(() => _revisao = v)),
          if (_revisao)
            DeslizanteConfig(
              titulo: 'Convidar depois de',
              sub: 'Dias após o último atendimento.',
              valor: _revisaoDias,
              min: 30,
              max: 730,
              divisoes: 70,
              unidade: 'dias',
              onChanged: (v) => _m(() => _revisaoDias = v),
            ),
        ],
      ),
      SecaoOperacao(
        titulo: 'Quando enviar',
        icone: Icons.schedule_send_rounded,
        descricao: 'Mensagens ao cliente só saem dentro desta janela.',
        filhos: [
          Wrap(spacing: 12, runSpacing: 12, children: [
            CampoHora(
                rotulo: 'Das',
                valor: _inicio,
                onChanged: (h) => _m(() => _inicio = h)),
            CampoHora(
                rotulo: 'Até',
                valor: _fim,
                onChanged: (h) => _m(() => _fim = h)),
          ]),
          const SizedBox(height: 6),
          ChaveConfig(
              titulo: 'Não enviar aos domingos',
              sub: 'Mensagens que cairiam no domingo vão para segunda.',
              valor: _semDomingo,
              onChanged: (v) => _m(() => _semDomingo = v)),
          const AvisoInfo(
              'Estas são as suas preferências. O disparo automático é ligado '
              'em uma etapa seguinte, junto da integração de WhatsApp e e-mail.'),
        ],
      ),
    ]);
  }
}
