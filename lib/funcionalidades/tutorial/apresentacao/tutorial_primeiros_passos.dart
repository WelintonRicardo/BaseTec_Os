import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import 'package:basetec_os/funcionalidades/cadastro/apresentacao/telas/cadastro_os/tela_cadastro_os.dart';
import 'package:basetec_os/funcionalidades/configuracoes/apresentacao/telas/tela_horario_funcionamento.dart';
import 'package:basetec_os/funcionalidades/configuracoes/apresentacao/telas/tela_prazos_servicos.dart';
import 'package:basetec_os/funcionalidades/configuracoes/apresentacao/widgets/config_blocos.dart';
import 'package:basetec_os/funcionalidades/tecnico/apresentacao/telas/tela_cadastro_tecnico.dart';
import 'package:basetec_os/funcionalidades/tecnico/dados/servicos/tecnico_controller.dart';
import '../dados/tutorial_repositorio.dart';

/// Porta de entrada do tutorial: decide se deve oferecer os primeiros passos
/// e mostra a mensagem de boas-vindas com as opções de adiar.
class TutorialPrimeirosPassos {
  static bool _jaOfereceuNestaSessao = false;
  static bool _ouvindoLogin = false;

  /// Ao sair da conta, libera a oferta para o próximo login (o app web não
  /// recarrega ao deslogar, então a marca da sessão anterior ficaria presa).
  static void _ouvirLogin() {
    if (_ouvindoLogin) return;
    _ouvindoLogin = true;

    Supabase.instance.client.auth.onAuthStateChange.listen((e) {
      if (e.event == AuthChangeEvent.signedOut) {
        _jaOfereceuNestaSessao = false;
      }
    });
  }

  /// Modo de teste: abrir o app com `?tutorial=on` no endereço (ou usar o
  /// botão de teste da tela de primeiros passos, em modo debug) mostra a
  /// mensagem de boas-vindas sem mexer no banco.
  static bool get _forcadoPelaUrl {
    try {
      return Uri.base.queryParameters['tutorial'] == 'on';
    } catch (_) {
      return false;
    }
  }

  /// Dias sem criar nenhuma OS para voltar a oferecer o tutorial a quem
  /// tinha escolhido "não mostrar mais".
  static const int _diasParaLembrarSemOs = 7;

  static Future<void> verificar(BuildContext context) async {
    _ouvirLogin();
    if (_jaOfereceuNestaSessao) return;
    _jaOfereceuNestaSessao = true;

    if (_forcadoPelaUrl) {
      await _boasVindas(context, true);
      return;
    }

    final estado = await TutorialRepositorio.carregarEstado();
    if (!estado.disponivel) return;
    if (estado.status == 'concluido') return;

    final hoje = DateUtils.dateOnly(DateTime.now());
    if (estado.adiarAte != null &&
        DateUtils.dateOnly(estado.adiarAte!).isAfter(hoje)) {
      return;
    }

    // Base que já atende com o sistema não precisa de tutorial.
    if (await TutorialRepositorio.empresaJaUsaSistema()) {
      await TutorialRepositorio.salvarStatus('concluido');
      return;
    }

    final feitos = await TutorialRepositorio.carregarFeitos();
    if (feitos.values.every((v) => v)) {
      await TutorialRepositorio.salvarStatus('concluido');
      return;
    }

    // Quem escolheu "não mostrar novamente" só volta a ver o tutorial se a
    // empresa continuar sem nenhuma OS depois de alguns dias.
    if (estado.status == 'dispensado') {
      final semOs = feitos['os'] != true;
      final quando = estado.atualizadoEm;
      final passou = quando != null &&
          DateTime.now().difference(quando).inDays >= _diasParaLembrarSemOs;
      if (!(semOs && passou)) return;
    }

    if (!context.mounted) return;
    await _boasVindas(context, estado.status == 'novo');
  }

  /// Usado pelo botão de teste: oferece de novo a mensagem de boas-vindas.
  static Future<void> reiniciarParaTeste(BuildContext context) async {
    await TutorialRepositorio.salvarStatus('novo');
    if (!context.mounted) return;
    await _boasVindas(context, true);
  }

  static Future<void> _boasVindas(BuildContext context, bool primeiraVez) async {
    final escolha = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (c) => Dialog(
        backgroundColor: AppCores.cardEscuro,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: AppCores.primaria.withValues(alpha: 0.30)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppCores.primaria, AppCores.secundaria],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(Icons.rocket_launch_rounded,
                      color: Colors.white, size: 32),
                ),
                const SizedBox(height: 16),
                Text(
                  primeiraVez
                      ? 'Bem-vindo ao BaseTec OS!'
                      : 'Vamos continuar de onde parou?',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Em poucos minutos deixamos tudo pronto para você ganhar '
                  'tempo e atender mais clientes. São só 4 passos rápidos, '
                  'e o sistema mostra o que já está feito.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(c, 'comecar'),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Começar agora'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppCores.primaria,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pop(c, 'depois'),
                    icon: const Icon(Icons.schedule_rounded, size: 18),
                    label: const Text('Deixar para mais tarde'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () => Navigator.pop(c, 'dia'),
                  icon: const Icon(Icons.event_rounded, size: 18),
                  label: const Text('Escolher outro dia'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(c, 'nunca'),
                  child: const Text(
                    'Não mostrar novamente',
                    style:
                        TextStyle(color: AppCores.textoCinza, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (!context.mounted) return;
    final amanha = DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 1));

    switch (escolha) {
      case 'comecar':
        await TutorialRepositorio.salvarStatus('em_andamento');
        if (!context.mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const TelaPrimeirosPassos()),
        );
        break;

      case 'depois':
        await TutorialRepositorio.salvarStatus('adiado', adiarAte: amanha);
        if (!context.mounted) return;
        _aviso(context, 'Tudo bem! Mostramos de novo amanhã. '
            'Você também acha em Menu > Primeiros passos.');
        break;

      case 'dia':
        final d = await showDatePicker(
          context: context,
          initialDate: amanha,
          firstDate: amanha,
          lastDate: amanha.add(const Duration(days: 90)),
          helpText: 'Quando quer ver os primeiros passos?',
        );
        if (d == null) {
          // Não escolheu a data: volta a oferecer no próximo acesso.
          _jaOfereceuNestaSessao = false;
          return;
        }
        await TutorialRepositorio.salvarStatus('adiado', adiarAte: d);
        if (!context.mounted) return;
        _aviso(context, 'Combinado! Voltamos a falar no dia escolhido.');
        break;

      case 'nunca':
        await TutorialRepositorio.salvarStatus('dispensado');
        if (!context.mounted) return;
        _aviso(context, 'Ok. Se mudar de ideia, está em Menu > Primeiros passos.');
        break;
    }
  }

  static void _aviso(BuildContext context, String texto) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(texto),
      backgroundColor: AppCores.cardEscuro,
      behavior: SnackBarBehavior.floating,
    ));
  }
}

class _Passo {
  final String id;
  final IconData icone;
  final String titulo;
  final String porque;
  final String botao;
  final Widget Function() tela;

  const _Passo({
    required this.id,
    required this.icone,
    required this.titulo,
    required this.porque,
    required this.botao,
    required this.tela,
  });
}

/// Lista dos primeiros passos com progresso. Cada passo abre a tela certa e,
/// ao voltar, o sistema confere de novo o que já foi feito.
class TelaPrimeirosPassos extends StatefulWidget {
  const TelaPrimeirosPassos({super.key});

  @override
  State<TelaPrimeirosPassos> createState() => _TelaPrimeirosPassosState();
}

class _TelaPrimeirosPassosState extends State<TelaPrimeirosPassos> {
  bool _carregando = true;
  Map<String, bool> _feitos = {};

  late final List<_Passo> _passos = [
    _Passo(
      id: 'horario',
      icone: Icons.schedule_rounded,
      titulo: 'Horário de funcionamento',
      porque: 'Com os dias e horários de atendimento, o sistema monta a agenda '
          'certa e identifica OS fora do expediente.',
      botao: 'Configurar',
      tela: () => const TelaHorarioFuncionamento(),
    ),
    _Passo(
      id: 'servicos',
      icone: Icons.timer_outlined,
      titulo: 'Serviços e prazos',
      porque: 'A duração de cada serviço é o que permite calcular quantas OS '
          'cabem no dia e montar a rota mais curta. É aqui que você ganha tempo.',
      botao: 'Configurar',
      tela: () => const TelaPrazosServicos(),
    ),
    _Passo(
      id: 'tecnico',
      icone: Icons.engineering_outlined,
      titulo: 'Cadastrar seu primeiro técnico',
      porque: 'O técnico recebe as OS no celular, registra o deslocamento e '
          'você acompanha tudo em tempo real.',
      botao: 'Cadastrar',
      tela: () => TelaCadastroTecnico(controller: TecnicoController()),
    ),
    _Passo(
      id: 'os',
      icone: Icons.add_task_rounded,
      titulo: 'Criar sua primeira OS',
      porque: 'Agora é só colocar em prática: crie uma OS, direcione ao '
          'técnico e veja o sistema trabalhando por você.',
      botao: 'Criar OS',
      tela: () => const TelaCadastroOS(),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _conferir();
  }

  Future<void> _conferir() async {
    final f = await TutorialRepositorio.carregarFeitos();
    final jaUsa = await TutorialRepositorio.empresaJaUsaSistema();
    if (!mounted) return;
    setState(() {
      _feitos = f;
      _carregando = false;
    });

    if (jaUsa) {
      await TutorialRepositorio.salvarStatus('concluido');
      return;
    }

    if (_feitos.isNotEmpty && _passos.every((p) => _feitos[p.id] == true)) {
      await TutorialRepositorio.salvarStatus('concluido');
    }
  }

  Future<void> _abrir(_Passo p) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => p.tela()),
    );
    if (mounted) _conferir();
  }

  Future<void> _naoMostrar() async {
    await TutorialRepositorio.salvarStatus('dispensado');
    if (!mounted) return;
    Navigator.pop(context);
  }

  int get _feitosQtd => _passos.where((p) => _feitos[p.id] == true).length;

  @override
  Widget build(BuildContext context) {
    final total = _passos.length;
    final tudoFeito = !_carregando && _feitosQtd == total;

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.cardEscuro,
        title: const Text('Primeiros passos'),
        actions: [
          // Só aparece quando o app roda em modo de desenvolvimento.
          if (kDebugMode)
            TextButton.icon(
              onPressed: () =>
                  TutorialPrimeirosPassos.reiniciarParaTeste(context),
              icon: const Icon(Icons.science_outlined, size: 18),
              label: const Text('Testar boas-vindas'),
            ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HeroConfig(
                        icone: Icons.rocket_launch_rounded,
                        titulo: tudoFeito
                            ? 'Tudo pronto!'
                            : 'Deixe o BaseTec OS pronto para trabalhar',
                        descricao: tudoFeito
                            ? 'Sua empresa está configurada. Agora é aproveitar '
                                'o tempo que o sistema vai economizar.'
                            : 'Siga os passos abaixo. Cada um leva poucos '
                                'minutos e você pode parar e voltar quando quiser.',
                      ),
                      const SizedBox(height: 16),
                      _progresso(total),
                      const SizedBox(height: 16),
                      for (var i = 0; i < _passos.length; i++)
                        _cartaoPasso(i, _passos[i]),
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton(
                          onPressed: _naoMostrar,
                          child: const Text(
                            'Não mostrar mais o tutorial',
                            style: TextStyle(
                                color: AppCores.textoCinza, fontSize: 12.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _progresso(int total) {
    final f = _feitosQtd;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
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
              Expanded(
                child: Text(
                  '$f de $total passos concluídos',
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              Text(
                '${(f / total * 100).round()}%',
                style: const TextStyle(
                  color: AppCores.primaria,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: f / total,
              minHeight: 9,
              backgroundColor: AppCores.bordaEscura,
              color: f == total ? AppCores.concluido : AppCores.primaria,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cartaoPasso(int i, _Passo p) {
    final feito = _feitos[p.id] == true;
    final cor = feito ? AppCores.concluido : AppCores.primaria;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cor.withValues(alpha: feito ? 0.40 : 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  feito ? Icons.check_rounded : p.icone,
                  color: cor,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i + 1}. ${p.titulo}',
                      style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      p.porque,
                      style: const TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  feito ? 'Feito' : 'Pendente',
                  style: TextStyle(
                    color: cor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Spacer(),
              feito
                  ? OutlinedButton(
                      onPressed: () => _abrir(p),
                      child: const Text('Revisar'),
                    )
                  : ElevatedButton(
                      onPressed: () => _abrir(p),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppCores.primaria,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(p.botao),
                    ),
            ],
          ),
        ],
      ),
    );
  }
}


/// Faixa fixa no topo do painel do gestor: lembra do tutorial e leva de volta
/// a ele até ser concluído (ou até a pessoa escolher não ver mais).
class BannerPrimeirosPassos extends StatefulWidget {
  const BannerPrimeirosPassos({super.key});

  @override
  State<BannerPrimeirosPassos> createState() => _BannerPrimeirosPassosState();
}

class _BannerPrimeirosPassosState extends State<BannerPrimeirosPassos> {
  bool _visivel = false;
  bool _fechadoNaSessao = false;
  int _feitos = 0;
  int _total = 4;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _atualizar();
    // Se a pessoa criar uma OS ou configurar algo, a faixa acompanha.
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _atualizar());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _atualizar() async {
    final estado = await TutorialRepositorio.carregarEstado();
    if (!mounted) return;

    if (!estado.disponivel ||
        estado.status == 'concluido' ||
        estado.status == 'dispensado') {
      if (_visivel) setState(() => _visivel = false);
      return;
    }

    if (await TutorialRepositorio.empresaJaUsaSistema()) {
      await TutorialRepositorio.salvarStatus('concluido');
      if (mounted) setState(() => _visivel = false);
      return;
    }

    final f = await TutorialRepositorio.carregarFeitos();
    if (!mounted) return;

    final feitos = f.values.where((v) => v).length;

    if (feitos == f.length) {
      await TutorialRepositorio.salvarStatus('concluido');
      if (mounted) setState(() => _visivel = false);
      return;
    }

    setState(() {
      _feitos = feitos;
      _total = f.length;
      _visivel = true;
    });
  }

  Future<void> _continuar() async {
    await TutorialRepositorio.salvarStatus('em_andamento');
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TelaPrimeirosPassos()),
    );
    if (mounted) _atualizar();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visivel || _fechadoNaSessao) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppCores.primaria.withValues(alpha: 0.25),
            AppCores.secundaria.withValues(alpha: 0.18),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.primaria.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.rocket_launch_rounded,
              color: AppCores.textoPrincipal, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Primeiros passos: $_feitos de $_total concluídos',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: _total == 0 ? 0 : _feitos / _total,
                    minHeight: 5,
                    backgroundColor: AppCores.bordaEscura,
                    color: AppCores.concluido,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          TextButton(
            onPressed: _continuar,
            child: const Text('Continuar'),
          ),
          IconButton(
            tooltip: 'Esconder por agora',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _fechadoNaSessao = true),
            icon: const Icon(Icons.close_rounded,
                size: 18, color: AppCores.textoSecundario),
          ),
        ],
      ),
    );
  }
}
