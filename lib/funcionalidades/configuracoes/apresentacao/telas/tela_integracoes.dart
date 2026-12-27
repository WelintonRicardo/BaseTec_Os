import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/notificacoes_base.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';
import '../widgets/rotas_base.dart' show ChaveConfig;

class TelaIntegracoes extends StatefulWidget {
  const TelaIntegracoes({super.key});

  @override
  State<TelaIntegracoes> createState() => _TelaIntegracoesState();
}

class _TelaIntegracoesState extends State<TelaIntegracoes> {
  static const _padraoAgendada =
      'Olá, {cliente}! Sua visita da {empresa} está agendada para {data}. '
      'Qualquer imprevisto, é só responder esta mensagem.';
  static const _padraoCaminho =
      'Olá, {cliente}! O técnico {tecnico} da {empresa} já está a caminho.';
  static const _padraoConcluida =
      'Olá, {cliente}! Seu atendimento foi concluído. Obrigado por escolher '
      'a {empresa}!';

  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;

  bool _whatsAtivo = false;
  bool _emailAtivo = false;

  final _whatsNumero = TextEditingController();
  final _emailNome = TextEditingController();
  final _emailResponder = TextEditingController();
  final _msgAgendada = TextEditingController(text: _padraoAgendada);
  final _msgCaminho = TextEditingController(text: _padraoCaminho);
  final _msgConcluida = TextEditingController(text: _padraoConcluida);

  List<TextEditingController> get _todos => [
        _whatsNumero,
        _emailNome,
        _emailResponder,
        _msgAgendada,
        _msgCaminho,
        _msgConcluida,
      ];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    for (final c in _todos) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final (id, r) = await NotifBase.carregar();
      if (r != null) {
        String t(String k) => (r[k] ?? '').toString();
        _whatsAtivo = r['whatsapp_ativo'] == true;
        _emailAtivo = r['email_ativo'] == true;
        _whatsNumero.text = t('whatsapp_numero');
        _emailNome.text = t('email_remetente_nome');
        _emailResponder.text = t('email_responder_para');
        if (t('msg_os_agendada').isNotEmpty) _msgAgendada.text = t('msg_os_agendada');
        if (t('msg_tecnico_a_caminho').isNotEmpty) {
          _msgCaminho.text = t('msg_tecnico_a_caminho');
        }
        if (t('msg_os_concluida').isNotEmpty) _msgConcluida.text = t('msg_os_concluida');
      }
      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _carregando = false;
      });
      for (final c in _todos) {
        c.addListener(() {
          if (!_alterado) setState(() => _alterado = true);
        });
      }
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

  String? _nulo(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _salvar() async {
    final fone = _whatsNumero.text.replaceAll(RegExp(r'\D'), '');
    if (_whatsAtivo && (fone.length < 10 || fone.length > 13)) {
      OperacaoBase.aviso(
          context, 'Informe o número do WhatsApp com DDD (10 a 13 dígitos).');
      return;
    }
    final resp = _emailResponder.text.trim();
    if (_emailAtivo && !NotifBase.emailValido(resp)) {
      OperacaoBase.aviso(context, 'Informe um e-mail válido para as respostas.');
      return;
    }
    setState(() => _salvando = true);
    try {
      await NotifBase.salvar(_empresaId!, {
        'whatsapp_ativo': _whatsAtivo,
        'whatsapp_numero': fone.isEmpty ? null : fone,
        'email_ativo': _emailAtivo,
        'email_remetente_nome': _nulo(_emailNome),
        'email_responder_para': resp.isEmpty ? null : resp,
        'msg_os_agendada': _nulo(_msgAgendada),
        'msg_tecnico_a_caminho': _nulo(_msgCaminho),
        'msg_os_concluida': _nulo(_msgConcluida),
      });
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.aviso(context, 'Integrações salvas.', ok: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${NotifBase.erro(e)}');
    }
  }

  Widget _campo(TextEditingController c, String rotulo,
      {String? dica,
      TextInputType? tipo,
      List<TextInputFormatter>? formatadores,
      int linhas = 1,
      int max = 120}) {
    return TextField(
      controller: c,
      keyboardType: linhas > 1 ? TextInputType.multiline : tipo,
      inputFormatters: formatadores,
      minLines: linhas,
      maxLines: linhas > 1 ? linhas + 2 : 1,
      maxLength: max,
      style: const TextStyle(color: AppCores.textoPrincipal),
      decoration:
          OperacaoBase.deco(rotulo, dica: dica).copyWith(counterText: ''),
    );
  }

  Widget _variaveis(TextEditingController alvo) {
    const vars = ['{cliente}', '{empresa}', '{tecnico}', '{data}'];
    return Wrap(spacing: 6, runSpacing: 4, children: [
      for (final v in vars)
        ActionChip(
          label: Text(v, style: const TextStyle(fontSize: 12)),
          visualDensity: VisualDensity.compact,
          onPressed: () {
            final sel = alvo.selection;
            final pos = sel.isValid ? sel.end : alvo.text.length;
            alvo.text = alvo.text.replaceRange(pos, pos, v);
            alvo.selection = TextSelection.collapsed(offset: pos + v.length);
          },
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Integrações',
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
        icone: Icons.hub_outlined,
        titulo: 'Integrações',
        descricao:
            'Conecte o BaseTec OS aos canais que sua empresa usa para falar com o cliente.',
      ),
      principal: principal,
      lateral: const PainelLateralConfig(
        comoFunciona:
            'As integrações permitem enviar mensagens por WhatsApp e e-mail. Sem elas, o sistema continua funcionando, mas sem os avisos automáticos.',
        dicas: [
          'Teste o envio com um número ou e-mail seu antes de ativar.',
          'Nunca compartilhe chaves ou senhas por mensagem.',
          'Lembre de tocar em Salvar ao terminar.',
        ],
      ),
    );
  }

  Widget _corpo() => _moldura(_principal());

  Widget _principal() {
    return Column(children: [
      SecaoOperacao(
        titulo: 'WhatsApp',
        icone: Icons.chat_rounded,
        descricao: 'Número da empresa usado nas mensagens aos clientes.',
        filhos: [
          ChaveConfig(
              titulo: 'Usar WhatsApp nas mensagens',
              sub: 'Lembretes e avisos de andamento ao cliente.',
              valor: _whatsAtivo,
              onChanged: (v) => _m(() => _whatsAtivo = v)),
          if (_whatsAtivo) ...[
            const SizedBox(height: 6),
            _campo(_whatsNumero, 'Número com DDD',
                dica: '11999998888',
                tipo: TextInputType.phone,
                formatadores: [FilteringTextInputFormatter.digitsOnly],
                max: 13),
          ],
        ],
      ),
      SecaoOperacao(
        titulo: 'E-mail',
        icone: Icons.mail_outline_rounded,
        filhos: [
          ChaveConfig(
              titulo: 'Enviar e-mails aos clientes',
              sub: 'Comprovantes, lembretes e avaliações.',
              valor: _emailAtivo,
              onChanged: (v) => _m(() => _emailAtivo = v)),
          if (_emailAtivo) ...[
            const SizedBox(height: 6),
            _campo(_emailNome, 'Nome do remetente',
                dica: 'Ex.: Hidroelétrica360', max: 80),
            const SizedBox(height: 12),
            _campo(_emailResponder, 'Receber respostas em',
                dica: 'contato@suaempresa.com.br',
                tipo: TextInputType.emailAddress),
          ],
        ],
      ),
      SecaoOperacao(
        titulo: 'Mensagens prontas',
        icone: Icons.edit_note_rounded,
        descricao: 'Toque numa variável para inseri-la no texto.',
        filhos: [
          _campo(_msgAgendada, 'Visita agendada', linhas: 3, max: 600),
          const SizedBox(height: 6),
          _variaveis(_msgAgendada),
          const SizedBox(height: 16),
          _campo(_msgCaminho, 'Técnico a caminho', linhas: 3, max: 600),
          const SizedBox(height: 6),
          _variaveis(_msgCaminho),
          const SizedBox(height: 16),
          _campo(_msgConcluida, 'Atendimento concluído', linhas: 3, max: 600),
          const SizedBox(height: 6),
          _variaveis(_msgConcluida),
        ],
      ),
      const AvisoInfo(
          'Aqui ficam só as preferências e os textos. Chaves e senhas de '
          'provedores de WhatsApp ou e-mail nunca são salvas nesta tela: elas '
          'entram como segredos no servidor quando o envio automático for '
          'conectado.',
          icone: Icons.lock_outline_rounded),
      const SizedBox(height: 16),
    ]);
  }
}
