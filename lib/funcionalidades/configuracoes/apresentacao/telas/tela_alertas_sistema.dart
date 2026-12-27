import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/notificacoes_base.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';
import '../widgets/rotas_base.dart' show ChaveConfig, DeslizanteConfig;

class TelaAlertasSistema extends StatefulWidget {
  const TelaAlertasSistema({super.key});

  @override
  State<TelaAlertasSistema> createState() => _TelaAlertasSistemaState();
}

class _TelaAlertasSistemaState extends State<TelaAlertasSistema> {
  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;

  bool _osAtrasada = true,
      _osSemTecnico = true,
      _osCancelada = true,
      _clienteAusente = true,
      _deslocLongo = false,
      _pagamento = true,
      _limiteTecnicos = true,
      _limiteOs = true,
      _canalApp = true,
      _canalEmail = false,
      _resumo = false;
  double _limiteOsPct = 80;
  String _resumoHora = '18:00';
  final _email = TextEditingController();

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final (id, r) = await NotifBase.carregar();
      if (r != null) {
        _osAtrasada = r['alerta_os_atrasada'] != false;
        _osSemTecnico = r['alerta_os_sem_tecnico'] != false;
        _osCancelada = r['alerta_os_cancelada'] != false;
        _clienteAusente = r['alerta_cliente_ausente'] != false;
        _deslocLongo = r['alerta_deslocamento_longo'] == true;
        _pagamento = r['alerta_pagamento'] != false;
        _limiteTecnicos = r['alerta_limite_tecnicos'] != false;
        _limiteOs = r['alerta_limite_os'] != false;
        _limiteOsPct = ((r['alerta_limite_os_pct'] as num?) ?? 80).toDouble();
        _canalApp = r['canal_app'] != false;
        _canalEmail = r['canal_email'] == true;
        _email.text = (r['email_alertas'] ?? '').toString();
        _resumo = r['resumo_diario'] == true;
        _resumoHora = (r['resumo_hora'] ?? '18:00').toString();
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

  Future<void> _salvar() async {
    final email = _email.text.trim();
    if ((_canalEmail || _resumo) && !NotifBase.emailValido(email)) {
      OperacaoBase.aviso(context, 'Informe um e-mail válido para receber os alertas.');
      return;
    }
    if (!_canalApp && !_canalEmail) {
      OperacaoBase.aviso(context, 'Escolha ao menos um canal para receber os alertas.');
      return;
    }
    setState(() => _salvando = true);
    try {
      await NotifBase.salvar(_empresaId!, {
        'alerta_os_atrasada': _osAtrasada,
        'alerta_os_sem_tecnico': _osSemTecnico,
        'alerta_os_cancelada': _osCancelada,
        'alerta_cliente_ausente': _clienteAusente,
        'alerta_deslocamento_longo': _deslocLongo,
        'alerta_pagamento': _pagamento,
        'alerta_limite_tecnicos': _limiteTecnicos,
        'alerta_limite_os': _limiteOs,
        'alerta_limite_os_pct': _limiteOsPct.round(),
        'canal_app': _canalApp,
        'canal_email': _canalEmail,
        'email_alertas': email.isEmpty ? null : email,
        'resumo_diario': _resumo,
        'resumo_hora': _resumoHora,
      });
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.aviso(context, 'Alertas salvos.', ok: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${NotifBase.erro(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Alertas do sistema',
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
        icone: Icons.notifications_active_outlined,
        titulo: 'Alertas do sistema',
        descricao:
            'Escolha de quais situações você quer ser avisado para agir a tempo.',
      ),
      principal: principal,
      lateral: const PainelLateralConfig(
        comoFunciona:
            'Quando algo importante acontece, como uma OS atrasada, o sistema avisa o gestor. Ligue só o que faz diferença para você, para não receber avisos demais.',
        dicas: [
          'Comece com poucos alertas e ligue outros conforme precisar.',
          'Alertas de OS atrasada ajudam a não perder o cliente.',
          'Lembre de tocar em Salvar ao terminar.',
        ],
      ),
    );
  }

  Widget _corpo() => _moldura(_principal());

  Widget _principal() {
    return Column(children: [
      SecaoOperacao(
        titulo: 'Operação',
        icone: Icons.assignment_late_outlined,
        descricao: 'Avisos para o gestor sobre o andamento das ordens.',
        filhos: [
          ChaveConfig(
              titulo: 'OS atrasada',
              sub: 'Quando a OS passa do horário previsto (use a tolerância em Regras das OS).',
              valor: _osAtrasada,
              onChanged: (v) => _m(() => _osAtrasada = v)),
          ChaveConfig(
              titulo: 'OS sem técnico',
              sub: 'Ordens abertas que ainda não foram atribuídas.',
              valor: _osSemTecnico,
              onChanged: (v) => _m(() => _osSemTecnico = v)),
          ChaveConfig(
              titulo: 'OS cancelada',
              sub: 'Sempre que uma ordem é cancelada.',
              valor: _osCancelada,
              onChanged: (v) => _m(() => _osCancelada = v)),
          ChaveConfig(
              titulo: 'Cliente ausente',
              sub: 'Quando o técnico registra que não encontrou o cliente.',
              valor: _clienteAusente,
              onChanged: (v) => _m(() => _clienteAusente = v)),
          ChaveConfig(
              titulo: 'Deslocamento muito longo',
              sub: 'Usa o limite definido em Rotas → Deslocamentos.',
              valor: _deslocLongo,
              onChanged: (v) => _m(() => _deslocLongo = v)),
        ],
      ),
      SecaoOperacao(
        titulo: 'Assinatura e equipe',
        icone: Icons.workspace_premium_outlined,
        filhos: [
          ChaveConfig(
              titulo: 'Pagamento da assinatura',
              sub: 'Aviso antes do vencimento e quando houver atraso.',
              valor: _pagamento,
              onChanged: (v) => _m(() => _pagamento = v)),
          ChaveConfig(
              titulo: 'Limite de técnicos atingido',
              sub: 'Lembra de contratar técnico adicional ao lotar a equipe.',
              valor: _limiteTecnicos,
              onChanged: (v) => _m(() => _limiteTecnicos = v)),
          ChaveConfig(
              titulo: 'Limite de OS do plano',
              sub: 'Avisa ao se aproximar do limite de ordens do ciclo.',
              valor: _limiteOs,
              onChanged: (v) => _m(() => _limiteOs = v)),
          if (_limiteOs)
            DeslizanteConfig(
              titulo: 'Avisar ao chegar em',
              sub: 'Percentual do limite de OS do plano.',
              valor: _limiteOsPct,
              min: 50,
              max: 100,
              divisoes: 10,
              unidade: '%',
              onChanged: (v) => _m(() => _limiteOsPct = v),
            ),
        ],
      ),
      SecaoOperacao(
        titulo: 'Como receber',
        icone: Icons.send_rounded,
        filhos: [
          ChaveConfig(
              titulo: 'Dentro do aplicativo',
              sub: 'Avisos na tela do gestor.',
              valor: _canalApp,
              onChanged: (v) => _m(() => _canalApp = v)),
          ChaveConfig(
              titulo: 'Por e-mail',
              sub: 'Cópia dos alertas na caixa de entrada.',
              valor: _canalEmail,
              onChanged: (v) => _m(() => _canalEmail = v)),
          ChaveConfig(
              titulo: 'Resumo diário',
              sub: 'Um e-mail por dia com o balanço das ordens.',
              valor: _resumo,
              onChanged: (v) => _m(() => _resumo = v)),
          if (_canalEmail || _resumo) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              maxLength: 120,
              style: const TextStyle(color: AppCores.textoPrincipal),
              decoration: OperacaoBase.deco('E-mail para receber',
                      dica: 'gestor@suaempresa.com.br')
                  .copyWith(counterText: ''),
              onChanged: (_) => _m(() {}),
            ),
          ],
          if (_resumo) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: CampoHora(
                rotulo: 'Enviar às',
                valor: _resumoHora,
                onChanged: (h) => _m(() => _resumoHora = h),
              ),
            ),
          ],
          const SizedBox(height: 12),
          const AvisoInfo(
              'Os alertas e o resumo diário são enviados por e-mail: deixe '
              '"Por e-mail" ligado para receber. Ainda não são enviados: avisos '
              'dentro do aplicativo, deslocamento muito longo e pagamento da '
              'assinatura.'),
        ],
      ),
    ]);
  }
}
