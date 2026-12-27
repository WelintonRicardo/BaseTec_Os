import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';

class TelaRegrasOS extends StatefulWidget {
  const TelaRegrasOS({super.key});

  @override
  State<TelaRegrasOS> createState() => _TelaRegrasOSState();
}

class _TelaRegrasOSState extends State<TelaRegrasOS> {
  bool _carregando = true;
  bool _salvando = false;
  bool _alterado = false;
  String? _erro;
  String? _empresaId;

  final _prefixo = TextEditingController(text: 'OS');
  final _tolerancia = TextEditingController(text: '15');
  final _maxDia = TextEditingController(text: '8');
  final _minFotos = TextEditingController(text: '1');

  bool _fotos = false;
  bool _assinatura = false;
  bool _descricao = true;
  bool _aposExpediente = true;
  bool _tecCancela = false;
  bool _tecValores = false;
  bool _whats = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _prefixo.dispose();
    _tolerancia.dispose();
    _maxDia.dispose();
    _minFotos.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final id = await OperacaoBase.empresaId();
      final r = await OperacaoBase.client
          .from('empresa_regras_os')
          .select()
          .eq('empresa_id', id)
          .maybeSingle();
      if (r != null) {
        _prefixo.text = (r['prefixo'] ?? 'OS').toString();
        _tolerancia.text = '${r['tolerancia_atraso_min'] ?? 15}';
        _maxDia.text = '${r['max_os_dia_tecnico'] ?? 8}';
        _minFotos.text = '${r['min_fotos_conclusao'] ?? 1}';
        _fotos = r['exigir_fotos_conclusao'] == true;
        _assinatura = r['exigir_assinatura_cliente'] == true;
        _descricao = r['exigir_descricao_conclusao'] != false;
        _aposExpediente = r['permitir_os_apos_expediente'] != false;
        _tecCancela = r['tecnico_pode_cancelar'] == true;
        _tecValores = r['tecnico_pode_editar_valores'] == true;
        _whats = r['avisar_cliente_whatsapp'] == true;
      }
      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = OperacaoBase.mensagemErro(e);
        _carregando = false;
      });
    }
  }

  void _mudou(VoidCallback f) => setState(() {
        f();
        _alterado = true;
      });

  Future<void> _salvar() async {
    final tol = int.tryParse(_tolerancia.text.trim());
    final max = int.tryParse(_maxDia.text.trim());
    final fotos = int.tryParse(_minFotos.text.trim()) ?? 1;
    final prefixo = _prefixo.text.trim().toUpperCase();
    if (prefixo.isEmpty) {
      OperacaoBase.aviso(context, 'Informe o prefixo da numeração.');
      return;
    }
    if (tol == null || tol < 0 || tol > 240) {
      OperacaoBase.aviso(context, 'Tolerância de atraso: de 0 a 240 minutos.');
      return;
    }
    if (max == null || max < 1 || max > 50) {
      OperacaoBase.aviso(context, 'Máximo de OS por dia: de 1 a 50.');
      return;
    }
    if (fotos < 0 || fotos > 20) {
      OperacaoBase.aviso(context, 'Mínimo de fotos: de 0 a 20.');
      return;
    }
    setState(() => _salvando = true);
    try {
      await OperacaoBase.client.from('empresa_regras_os').upsert({
        'empresa_id': _empresaId,
        'prefixo': prefixo,
        'exigir_fotos_conclusao': _fotos,
        'min_fotos_conclusao': fotos,
        'exigir_assinatura_cliente': _assinatura,
        'exigir_descricao_conclusao': _descricao,
        'permitir_os_apos_expediente': _aposExpediente,
        'tecnico_pode_cancelar': _tecCancela,
        'tecnico_pode_editar_valores': _tecValores,
        'avisar_cliente_whatsapp': _whats,
        'tolerancia_atraso_min': tol,
        'max_os_dia_tecnico': max,
        'atualizado_em': DateTime.now().toUtc().toIso8601String(),
      });
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.salvoEVolta(context, 'Regras das OS salvas.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${OperacaoBase.mensagemErro(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Regras das OS',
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
      hero: const HeroConfig(
        icone: Icons.tune_rounded,
        titulo: 'Personalize o funcionamento das Ordens de Serviço (OS)',
        descricao:
            'Configure campos obrigatórios, permissões, regras de agenda e a '
            'numeração das OS.',
      ),
      principal: _principal(),
      lateral: const PainelLateralConfig(
        comoFunciona:
            'Aqui você define regras que orientam o preenchimento, as '
            'permissões e o atendimento das ordens de serviço (OS).',
        dicas: [
          'Ative apenas os campos que são realmente necessários para o seu '
              'processo.',
          'Use a tolerância de atraso para controlar pequenos imprevistos.',
          'Defina um limite de OS por técnico para organizar a agenda da '
              'equipe.',
          'O prefixo ajuda a identificar facilmente as ordens do seu sistema.',
        ],
      ),
    );
  }

  InputDecoration _decoComInfo(String rotulo, String ajuda, {String? sufixo}) {
    return OperacaoBase.deco(rotulo, sufixo: sufixo).copyWith(
      suffixIcon: Tooltip(
        message: ajuda,
        triggerMode: TooltipTriggerMode.tap,
        showDuration: const Duration(seconds: 5),
        child: const Icon(
          Icons.info_outline_rounded,
          size: 18,
          color: AppCores.textoCinza,
        ),
      ),
    );
  }

  Widget _principal() {
    return Column(
      children: [
        SecaoOperacao(
          titulo: 'Conclusão do atendimento',
          icone: Icons.task_alt_rounded,
          descricao:
              'Defina quais informações o técnico deve preencher ao finalizar '
              'uma OS.',
          filhos: [
            LinhaChaveConfig(
              icone: Icons.description_outlined,
              titulo: 'Exigir descrição do serviço executado',
              subtitulo: 'O técnico precisa descrever o que foi feito.',
              valor: _descricao,
              onChanged: (v) => _mudou(() => _descricao = v),
            ),
            LinhaChaveConfig(
              icone: Icons.photo_camera_outlined,
              titulo: 'Exigir fotos',
              subtitulo: 'Registro visual do serviço.',
              valor: _fotos,
              onChanged: (v) => _mudou(() => _fotos = v),
            ),
            if (_fotos)
              Padding(
                padding: const EdgeInsets.only(bottom: 10, top: 2),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: TextField(
                    controller: _minFotos,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(color: AppCores.textoPrincipal),
                    decoration: _decoComInfo(
                      'Mínimo de fotos',
                      'Quantas fotos o técnico precisa anexar para concluir.',
                    ),
                    onChanged: (_) => _mudou(() {}),
                  ),
                ),
              ),
            LinhaChaveConfig(
              icone: Icons.draw_outlined,
              titulo: 'Exigir assinatura do cliente',
              subtitulo: 'Confirmação de que o serviço foi realizado.',
              valor: _assinatura,
              onChanged: (v) => _mudou(() => _assinatura = v),
            ),
          ],
        ),
        SecaoOperacao(
          titulo: 'Permissões do técnico',
          icone: Icons.groups_outlined,
          descricao: 'Defina o que o técnico pode fazer no sistema.',
          filhos: [
            LinhaChaveConfig(
              icone: Icons.cancel_outlined,
              titulo: 'Pode cancelar OS',
              subtitulo: 'Se desligado, só o gestor cancela.',
              valor: _tecCancela,
              onChanged: (v) => _mudou(() => _tecCancela = v),
            ),
            LinhaChaveConfig(
              icone: Icons.edit_outlined,
              titulo: 'Pode editar valores',
              subtitulo: 'Alterar preços e valores da OS.',
              valor: _tecValores,
              onChanged: (v) => _mudou(() => _tecValores = v),
            ),
          ],
        ),
        SecaoOperacao(
          titulo: 'Agenda e atendimento',
          icone: Icons.event_note_rounded,
          descricao: 'Configure regras de agendamento e atendimento.',
          filhos: [
            LinhaChaveConfig(
              icone: Icons.more_time_rounded,
              titulo: 'Permitir OS fora do expediente',
              subtitulo: 'Usa o horário de funcionamento da empresa.',
              valor: _aposExpediente,
              onChanged: (v) => _mudou(() => _aposExpediente = v),
            ),
            LinhaChaveConfig(
              icone: Icons.chat_outlined,
              titulo: 'Avisar cliente por WhatsApp',
              subtitulo: 'Notificar o cliente sobre mudanças de status.',
              valor: _whats,
              onChanged: (v) => _mudou(() => _whats = v),
            ),
            const SizedBox(height: 6),
            LinhaCamposConfig(
              campos: [
                TextField(
                  controller: _tolerancia,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration: _decoComInfo(
                    'Tolerância de atraso',
                    'Quantos minutos de atraso são aceitos antes de a OS '
                        'ser considerada atrasada.',
                    sufixo: 'min',
                  ),
                  onChanged: (_) => _mudou(() {}),
                ),
                TextField(
                  controller: _maxDia,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration: _decoComInfo(
                    'Máx. de OS por técnico/dia',
                    'Limite de ordens que um técnico pode receber no mesmo dia.',
                  ),
                  onChanged: (_) => _mudou(() {}),
                ),
              ],
            ),
          ],
        ),
        SecaoOperacao(
          titulo: 'Numeração',
          icone: Icons.tag_rounded,
          descricao: 'Defina o padrão de numeração das ordens de serviço.',
          filhos: [
            LinhaCamposConfig(
              campos: [
                TextField(
                  controller: _prefixo,
                  maxLength: 8,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration: OperacaoBase.deco('Prefixo da OS', dica: 'OS')
                      .copyWith(counterText: ''),
                  onChanged: (_) => _mudou(() {}),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: AppCores.fundoEscuro,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppCores.bordaEscura),
                  ),
                  child: Text(
                    'Exemplo: ${_prefixo.text.trim().isEmpty ? 'OS' : _prefixo.text.trim().toUpperCase()}-0001',
                    style: const TextStyle(
                      color: AppCores.textoSecundario,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
