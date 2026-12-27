// lib/funcionalidades/dashboard/apresentacao/telas/tela_admin.dart
import '../../../ordens_servico/services/os_admin_service.dart';
import '../../../../compartilhado/utils/cartao_os.dart';
import '../../../../compartilhado/utils/vinculo_os.dart';
import '../../../../compartilhado/permissoes/permissoes_usuario.dart';
import '../../../equipe/tela_equipe.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:basetec_os/funcionalidades/almoco/sugestoes_remanejamento.dart';

import '../../../dashboard/apresentacao/widgets/painel_resumo_widget.dart';
import '../../../../compartilhado/utils/filtro_mes.dart';
import '../../../../compartilhado/tema_cores.dart';
import '../../../../compartilhado/utils/responsive_layout.dart';

import 'package:basetec_os/funcionalidades/cadastro/apresentacao/telas/cadastro_os/tela_cadastro_os.dart';

import '../../dados/repositorios/admin_repository.dart';
import '../../../tecnico/dados/repositorios/tecnico_repository.dart';
import '../../../../compartilhado/dados/supabase_notifier.dart';
import '../widgets/admin_search_bar_widget.dart';
import '../widgets/admin_filtros_ativos_widget.dart';
import '../widgets/busca_filtro_os.dart';

// ✅ novos widgets separados
import '../../../adm/apresentacao/widgets/appbar_acoes.dart';
import '../../../adm/apresentacao/widgets/calendario_br.dart';
import '../../../adm/apresentacao/widgets/lista_tecnicos.dart';
import '../widgets/linha_altura_igual.dart';
import '../widgets/painel_operacional.dart';
import '../widgets/resumo_dia_card.dart';
import '../../../adm/apresentacao/widgets/lista_os_dia.dart';

import 'package:flutter/services.dart';
import '../../../../compartilhado/pdf/servicos/servico_compartilhamento_os.dart';
import '../../../rota/planejamento/planejador_rota_service.dart';
import '../../../equipe/desligados.dart';
import '../../../equipe/tela_tecnico_gestor.dart';
import '../../../tutorial/apresentacao/tutorial_primeiros_passos.dart';
import '../../../../compartilhado/alerta/aviso_sonoro.dart';
import '../../../../compartilhado/alerta/banner_aviso_sonoro.dart';
import '../../../../compartilhado/alerta/painel_avisos_os.dart';
import '../../../../compartilhado/alerta/push_notificacoes.dart';
import '../../../painel_tecnicos/painel_modelos.dart';
import '../../../orcamentos/dados/orcamento_repositorio.dart';

class TelaAdmin extends StatefulWidget {
  const TelaAdmin({super.key});

  @override
  State<TelaAdmin> createState() => _TelaAdminState();
}

class _TelaAdminState extends State<TelaAdmin> with WidgetsBindingObserver {
  final AdminRepository _adminRepo = AdminRepository();
  final TecnicoRepository _tecnicoRepo = TecnicoRepository();
  final SupabaseNotifier _notifier = SupabaseNotifier();

  final TextEditingController _buscaController = TextEditingController();

  // Todas as OS da empresa (já planejadas) e as que passam na busca/filtros.
  List<Map<String, dynamic>> _ordensServicoOriginal = [];

  StreamSubscription? _osSubscription;
  StreamSubscription? _perfilSubscription;

  // Técnicos em almoço agora (tecnico_id -> linha de almocos_tecnicos).
  RealtimeChannel? _canalAlmoco;

  // Avisa a base quando o cliente responde um orçamento.
  final OrcamentoRepositorio _orcamentos = OrcamentoRepositorio();
  RealtimeChannel? _canalOrcamentos;
  final Set<String> _orcamentosAvisados = {};
  final Map<String, Map<String, dynamic>> _almocosAtivos = {};
  StreamSubscription? _mudancaLocalSubscription;
  StreamSubscription? _execucaoSubscription;

  bool _disposed = false;

  List<Map<String, dynamic>> _usuarios = [];
  List<Map<String, dynamic>> _tecnicos = [];
  List<Map<String, dynamic>> _ordensServico = [];

  // Busca e filtros
  String _termoBusca = '';
  FiltroOS _filtro = FiltroOS.vazio;
  OpcoesFiltroOS _opcoesFiltro = const OpcoesFiltroOS();
  Map<String, String> _tecnicosPorId = {};

  String? _empresaId;
  DateTime _dataSelecionada = DateTime.now();

  // O painel carrega só os últimos 90 dias (e as OS sem data). OS mais
  // antigas são buscadas sob demanda: pela busca, pelo calendário ou pelo
  // filtro de período. Assim o painel não fica mais pesado com o tempo.
  static const int _diasHistorico = 90;

  // A lista não usa o checklist (jsonb pesado) nem as observações internas da
  // execução; o PDF e o detalhe buscam a OS completa por id quando precisam.
  static const String _colunasOS = '''
                *,
                execucoes_os (
                  id,
                  observacao_final,
                  status_final,
                  inicio_execucao,
                  fim_execucao
                )
              ''';

  // Assinatura (status|técnico|horário) de cada OS, para saber o que mudou
  // e avisar com som.
  final Map<String, String> _assinaturaOS = {};
  final Map<String, Map<String, String>> _fotoOSPorId = {};
  bool _baseOSPronta = false;

  final Map<String, Map<String, dynamic>> _ordensAntigas = {};
  final Set<String> _mesesAntigosCarregados = {};
  Timer? _esperaBuscaAntiga;
  Timer? _esperaRealtime;
  Timer? _conferencia;

  // Bloco da lista de OS: ao tocar num card, a tela rola até ele.
  final GlobalKey _chaveLista = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _carregarEmpresaId();
    _escutarMudancas();
    _escutarOrcamentos();

    // Caixas de aviso das OS que mudaram (ficam sobre qualquer tela).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) PainelAvisosOS.instalar(context);
    });

    // Ajustes e avisos são de cada usuário: este aparelho passa a usar os de
    // quem acabou de entrar.
    AvisoSonoro.definirUsuario(Supabase.instance.client.auth.currentUser?.id);

    // Se já deu permissão antes, mantém este aparelho cadastrado no push.
    PushNotificacoes.sincronizarSePermitido();

    // Oferece o tutorial de primeiros passos (só para quem ainda não
    // concluiu, adiou ou dispensou).
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!_disposed && mounted) {
        TutorialPrimeirosPassos.verificar(context);
      }
    });

    // Rede de segurança: se a conexão em tempo real cair, atualiza sozinho
    // a cada 2 minutos.
    _conferencia = Timer.periodic(const Duration(minutes: 2), (_) {
      if (!_disposed && mounted && _empresaId != null) {
        _carregarDados();
      }
    });
  }

  /// Ao voltar para a aba ou para o app, atualiza na hora.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        !_disposed &&
        _empresaId != null) {
      _carregarDados();
    }
  }

  Future<List<Map<String, dynamic>>> _planejarOrdensAdministrador(
    List<Map<String, dynamic>> ordens,
    List<Map<String, dynamic>> tecnicos,
  ) async {
    final planejador = PlanejadorRotaService();

    // Mantém uma cópia independente das OS recebidas do banco.
    final resultado = ordens
        .map((os) => Map<String, dynamic>.from(os))
        .toList();

    for (final tecnico in tecnicos) {
      final tecnicoId = tecnico['id']?.toString();

      if (tecnicoId == null) continue;

      final indicesDoTecnico = <int>[];

      for (int i = 0; i < resultado.length; i++) {
        if (resultado[i]['tecnico_id']?.toString() == tecnicoId) {
          indicesDoTecnico.add(i);
        }
      }

      // Agrupa as OS desse técnico por dia.
      final gruposPorDia = <String, List<int>>{};
      final diasPassados = <String>{};
      final hoje = DateTime.now();
      final inicioDeHoje = DateTime(hoje.year, hoje.month, hoje.day);

      for (final indice in indicesDoTecnico) {
        final valorData = resultado[indice]['janela_inicio_agendada'];

        if (valorData == null) continue;

        try {
          final data = DateTime.parse(valorData.toString()).toLocal();

          final chave = '${data.year}-${data.month}-${data.day}';

          gruposPorDia.putIfAbsent(chave, () => []);
          gruposPorDia[chave]!.add(indice);

          if (data.isBefore(inicioDeHoje)) diasPassados.add(chave);
        } catch (_) {
          continue;
        }
      }

      // Executa o mesmo planejamento para cada dia do técnico, todos os
      // dias ao mesmo tempo (antes era um de cada vez e o painel demorava).
      // Dias passados usam só a estimativa local (não consultam o servidor).
      final tarefas = <Future<void>>[];

      for (final grupo in gruposPorDia.entries) {
        final indicesDoDia = grupo.value;
        final passado = diasPassados.contains(grupo.key);

        tarefas.add(() async {
          try {
            final ordensDoDia = indicesDoDia
                .map((indice) => Map<String, dynamic>.from(resultado[indice]))
                .toList();

            final planejamento = await planejador.organizar(
              tecnico: tecnico,
              ordens: ordensDoDia,
              usarDistanciasReais: !passado,
            );

            // Atualiza a lista geral com os resultados calculados.
            for (final ordemPlanejada in planejamento.ordens) {
              final id = ordemPlanejada['id']?.toString();

              if (id == null) continue;

              final indiceOriginal = resultado.indexWhere(
                (item) => item['id']?.toString() == id,
              );

              if (indiceOriginal != -1) {
                resultado[indiceOriginal] = Map<String, dynamic>.from(
                  ordemPlanejada,
                );
              }
            }
          } catch (e) {
            debugPrint('Planejamento de um dia falhou: $e');
          }
        }());
      }

      await Future.wait(tarefas);
    }

    // Organiza os blocos por técnico e mantém a sequência da rota
    // dentro de cada técnico.
    resultado.sort((a, b) {
      final tecnicoA = (a['tecnico_id'] ?? '').toString();
      final tecnicoB = (b['tecnico_id'] ?? '').toString();

      final comparacaoTecnico = tecnicoA.compareTo(tecnicoB);

      if (comparacaoTecnico != 0) {
        return comparacaoTecnico;
      }

      final ordemA = int.tryParse(a['ordem_rota']?.toString() ?? '');
      final ordemB = int.tryParse(b['ordem_rota']?.toString() ?? '');

      if (ordemA != null && ordemB != null) {
        return ordemA.compareTo(ordemB);
      }

      if (ordemA != null) return -1;
      if (ordemB != null) return 1;

      final dataA = DateTime.tryParse(
        a['janela_inicio_agendada']?.toString() ?? '',
      );

      final dataB = DateTime.tryParse(
        b['janela_inicio_agendada']?.toString() ?? '',
      );

      if (dataA == null) return 1;
      if (dataB == null) return -1;

      return dataA.compareTo(dataB);
    });

    return resultado;
  }

  //=========================================@override
  ///Métodos de carregamento e escuta
  //==========================================
  Future<void> _carregarEmpresaId() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    final res = await Supabase.instance.client
        .from('perfis')
        .select('empresa_id')
        .eq('id', user.id)
        .maybeSingle();

    if (res != null && res['empresa_id'] != null) {
      setState(() {
        _empresaId = res['empresa_id'].toString();
      });
    }

    if (_empresaId != null) {
      _iniciarAlmocos();
      await _carregarDados();
    }
  }

  // ======================================================
  // ALMOÇO DOS TÉCNICOS (tempo real)
  // ======================================================

  Future<void> _iniciarAlmocos() async {
    final empresa = _empresaId;

    if (empresa == null || _canalAlmoco != null) return;

    try {
      final atuais = await Supabase.instance.client
          .from('almocos_tecnicos')
          .select()
          .eq('empresa_id', empresa)
          .eq('status', 'em_andamento');

      if (!mounted || _disposed) return;

      setState(() {
        _almocosAtivos
          ..clear()
          ..addAll({
            for (final a in atuais)
              a['tecnico_id'].toString(): Map<String, dynamic>.from(a),
          });
      });
    } catch (e) {
      debugPrint('ALMOÇO (base): não foi possível ler os almoços: $e');
    }

    _canalAlmoco = Supabase.instance.client
        .channel('almocos-base-$empresa')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'almocos_tecnicos',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'empresa_id',
            value: empresa,
          ),
          callback: (payload) => _aoMudarAlmoco(payload.newRecord),
        )
        .subscribe();
  }

  void _aoMudarAlmoco(Map<String, dynamic> novo) {
    if (_disposed || !mounted || novo.isEmpty) return;

    final tecnicoId = novo['tecnico_id']?.toString();
    if (tecnicoId == null) return;

    final emAndamento = novo['status']?.toString() == 'em_andamento';
    final jaEstava = _almocosAtivos[tecnicoId]?['id'] == novo['id'];

    setState(() {
      if (emAndamento) {
        _almocosAtivos[tecnicoId] = Map<String, dynamic>.from(novo);
      } else {
        _almocosAtivos.remove(tecnicoId);
      }
    });

    if (!emAndamento || jaEstava) return;

    final nome = (novo['tecnico_nome'] ?? '').toString().trim();
    final fim = DateTime.tryParse('${novo['fim_previsto'] ?? ''}')?.toLocal();

    final volta = fim == null
        ? ''
        : ' · volta às ${fim.hour.toString().padLeft(2, '0')}:'
            '${fim.minute.toString().padLeft(2, '0')}';

    AvisoSonoro.registrar(
      AvisoOS(
        id: 'almoco_${novo['id']}',
        numero: '',
        cliente: nome.isEmpty ? 'Técnico' : nome,
        mudanca: 'iniciou o almoço$volta',
        tipo: 'almoco',
        nova: false,
        quando: DateTime.now(),
      ),
    );
  }

  // ======================================================
  // ORÇAMENTOS: resposta do cliente
  // ======================================================

  Future<void> _escutarOrcamentos() async {
    if (!PermissoesUsuario.instancia.pode('gerenciar_os')) return;

    try {
      final canal = await _orcamentos.escutar(
        (mudanca) => _aoMudarOrcamento(mudanca.newRecord),
        nome: 'orcamentos-base',
      );

      if (!mounted || _disposed) {
        _orcamentos.pararDeEscutar(canal);
        return;
      }
      _canalOrcamentos = canal;
    } catch (e) {
      debugPrint('ORÇAMENTOS (base): sem aviso ao vivo: $e');
    }
  }

  void _aoMudarOrcamento(Map<String, dynamic> o) {
    if (_disposed || !mounted) return;
    if (o['resposta_origem'] != 'cliente') return;

    // Só a resposta que acabou de chegar, e uma vez só.
    final quando = DateTime.tryParse('${o['respondido_em'] ?? ''}');
    if (quando == null ||
        DateTime.now().difference(quando).inMinutes.abs() > 10 ||
        !_orcamentosAvisados.add('${o['id']}|$quando')) {
      return;
    }

    final aprovado = o['status'] == 'aprovado';
    final motivo = (o['motivo_recusa'] ?? '').toString().trim();

    AvisoSonoro.registrar(
      AvisoOS(
        id: 'orcamento_${o['id']}',
        numero: 'OR-${'${o['numero'] ?? ''}'.padLeft(4, '0')}',
        cliente: (o['cliente_nome'] ?? '').toString(),
        mudanca: aprovado
            ? 'aprovou ${o['servico'] ?? 'o orçamento'}'
            : 'recusou${motivo.isEmpty ? '' : ': $motivo'}',
        tipo: aprovado ? 'orcamento_aprovado' : 'orcamento_recusado',
        nova: false,
        quando: DateTime.now(),
      ),
    );
  }

  Future<void> _abrirTecnico(Map<String, dynamic> tecnico) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TelaTecnicoGestor(tecnico: tecnico)),
    );

    if (mounted) _carregarDados();
  }

  // ======================================================
  // OS ANTIGAS (além dos últimos 90 dias), sob demanda
  // ======================================================

  DateTime get _corteHistorico {
    final hoje = DateTime.now();

    return DateTime(hoje.year, hoje.month, hoje.day)
        .subtract(const Duration(days: _diasHistorico));
  }

  String _dia(DateTime d) {
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  // Junta a lista principal com as OS antigas já buscadas.
  List<Map<String, dynamic>> _comAntigas(List<Map<String, dynamic>> base) {
    final ids = base.map((o) => o['id']?.toString()).toSet();

    final todas = _ordensAntigas.isEmpty
        ? base
        : [
            ...base,
            ..._ordensAntigas.values
                .where((o) => !ids.contains(o['id']?.toString())),
          ];

    // Liga o chamado de retorno (/2, /3...) à visita anterior (/1).
    VinculoOS.marcar(todas);

    return todas;
  }

  void _incluirAntigas(List<dynamic> linhas) {
    var mudou = false;

    for (final item in linhas) {
      final os = Map<String, dynamic>.from(item as Map);
      final id = os['id']?.toString();

      if (id == null || _ordensAntigas.containsKey(id)) continue;

      _ordensAntigas[id] = os;
      mudou = true;
    }

    if (!mudou || !mounted || _disposed) return;

    setState(() {
      _ordensServicoOriginal = _comAntigas(_ordensServicoOriginal);

      _opcoesFiltro = OpcoesFiltroOS.de(
        _ordensServicoOriginal,
        tecnicosPorId: _tecnicosPorId,
      );

      _aplicarBusca();
    });
  }

  // Carrega o mês inteiro quando a pessoa escolhe uma data antiga.
  Future<void> _carregarMesAntigo(DateTime dia) async {
    final empresaId = _empresaId;

    if (empresaId == null || !dia.isBefore(_corteHistorico)) return;

    final chave = '${dia.year}-${dia.month}';

    if (!_mesesAntigosCarregados.add(chave)) return;

    try {
      final inicio = DateTime(dia.year, dia.month, 1);
      final fim = DateTime(dia.year, dia.month + 1, 1);

      final r = await Supabase.instance.client
          .from('ordens_servico')
          .select(_colunasOS)
          .eq('empresa_id', empresaId)
          .gte('janela_inicio_agendada', _dia(inicio))
          .lt('janela_inicio_agendada', _dia(fim))
          .order('numero_assistencia', ascending: false)
          .limit(1000);

      _incluirAntigas(r as List);
    } catch (e) {
      _mesesAntigosCarregados.remove(chave);
      debugPrint('Erro ao carregar OS antigas do mês: $e');
    }
  }

  // Filtro de período antigo: carrega os meses envolvidos (até 12).
  Future<void> _carregarPeriodoAntigo(DateTimeRange periodo) async {
    if (!periodo.start.isBefore(_corteHistorico)) return;

    var mes = DateTime(periodo.start.year, periodo.start.month, 1);
    var carregados = 0;

    while (!mes.isAfter(periodo.end) && carregados < 12) {
      await _carregarMesAntigo(mes);

      mes = DateTime(mes.year, mes.month + 1, 1);
      carregados++;
    }
  }

  // Busca por texto também nas OS antigas (número, nome ou telefone).
  Future<void> _buscarAntigasPorTexto(String termo) async {
    final empresaId = _empresaId;

    final limpo = termo.replaceAll(RegExp(r'[,()%*\\]'), ' ').trim();

    if (empresaId == null || limpo.length < 3) return;

    final soDigitos = RegExp(r'^[0-9]+$').hasMatch(limpo);

    final String ou;

    if (soDigitos) {
      ou = limpo.length <= 15
          ? 'numero_os.eq.$limpo,numero_assistencia.eq.$limpo,'
              'telefone.ilike.*$limpo*'
          : 'telefone.ilike.*$limpo*';
    } else {
      ou = 'nome_segurado.ilike.*$limpo*,cliente.ilike.*$limpo*';
    }

    try {
      final r = await Supabase.instance.client
          .from('ordens_servico')
          .select(_colunasOS)
          .eq('empresa_id', empresaId)
          .lt('janela_inicio_agendada', _dia(_corteHistorico))
          .or(ou)
          .order('janela_inicio_agendada', ascending: false)
          .limit(100);

      _incluirAntigas(r as List);
    } catch (e) {
      debugPrint('Erro na busca de OS antigas: $e');
    }
  }

  // Evita várias recargas pesadas ao mesmo tempo: se já está carregando,
  // marca para repetir UMA vez quando terminar (muitos eventos em tempo real
  // seguidos viravam várias recargas completas em paralelo).
  bool _carregandoDados = false;
  bool _recarregarDepois = false;

  Future<void> _carregarDados() async {
    if (_carregandoDados) {
      _recarregarDepois = true;
      return;
    }

    _carregandoDados = true;

    try {
      await _carregarDadosAgora().timeout(
        const Duration(seconds: 60),
        onTimeout: () {},
      );
    } finally {
      _carregandoDados = false;
    }

    if (_recarregarDepois && mounted && !_disposed) {
      _recarregarDepois = false;
      _carregarDados();
    }
  }

  Future<void> _carregarDadosAgora() async {
    try {
      // As três consultas saem ao mesmo tempo (antes eram uma após a outra).
      final consultas = await Future.wait<dynamic>([
        _adminRepo.listarUsuarios(),
        _tecnicoRepo.listarTecnicos(),
        Supabase.instance.client
          .from('ordens_servico')
          .select(_colunasOS)
          .eq('empresa_id', _empresaId!)
          .or(
            'janela_inicio_agendada.gte.${_dia(_corteHistorico)},'
            'janela_inicio_agendada.is.null',
          )
          .order('numero_assistencia', ascending: false),
      ]);

      final usuarios = consultas[0];
      final tecnicos = consultas[1];
      final os = consultas[2] as List;

      // Vínculo entre visitas (/1, /2...) antes de contar os painéis.
      VinculoOS.marcar(os.map((e) => e as Map<String, dynamic>));

      // calcular estatísticas dos técnicos
      for (var tecnico in tecnicos) {
        final tecnicoId = tecnico['id'].toString();

        // Estatística do técnico: apenas as OS do mês atual.
        final osDoTecnico = os.where((item) {
          return item['tecnico_id']?.toString() == tecnicoId &&
              osDoMes(Map<String, dynamic>.from(item));
        }).toList();

        int concluidas = 0;
        int pendentes = 0;
        int aguardandoPeca = 0;
        int clienteAusente = 0;

        for (final ordem in osDoTecnico) {
          // "cliente ausente" e "cliente_ausente" passam a valer o mesmo.
          final status = (ordem['status'] ?? '')
              .toString()
              .trim()
              .toLowerCase()
              .replaceAll(' ', '_');

          switch (status) {
            case 'concluido':
            case 'concluida':
              concluidas++;
              break;

            case 'pendente':
              pendentes++;
              break;

            case 'aguardando_peca':
              // Visita já resolvida por um retorno não conta como aguardando.
              if (!VinculoOS.resolvida(Map<String, dynamic>.from(ordem))) {
                aguardandoPeca++;
              }
              break;

            case 'cliente_ausente':
              clienteAusente++;
              break;
          }
        }

        tecnico['concluidas'] = concluidas;
        tecnico['pendentes'] = pendentes;
        tecnico['aguardando_peca'] = aguardandoPeca;
        tecnico['cliente_ausente'] = clienteAusente;

        tecnico['total_os_mes'] =
            concluidas + pendentes + aguardandoPeca + clienteAusente;
      }

      final ordensCarregadas = List<Map<String, dynamic>>.from(
        os.map((item) => Map<String, dynamic>.from(item)),
      );

      _conferirMudancas(ordensCarregadas);

      final tecnicosAtivos = await Desligados.semDesligados(tecnicos);

      // Card "Usuários": só gente da própria empresa, sem os desligados.
      final idsDesligados = await Desligados.userIds();
      final vistos = <String>{};
      final usuariosAtivos = <Map<String, dynamic>>[];

      void juntar(Map<String, dynamic> u) {
        final chave = (u['user_id'] ?? u['id'])?.toString();
        if (chave == null) return;
        if (idsDesligados.contains(chave) ||
            idsDesligados.contains(u['id']?.toString())) {
          return;
        }
        if (vistos.add(chave)) usuariosAtivos.add(u);
      }

      for (final u in usuarios) {
        if (u['empresa_id']?.toString() == _empresaId) juntar(u);
      }
      // Técnicos ativos que ainda não têm perfil na lista.
      for (final t in tecnicosAtivos) {
        juntar(t);
      }

      final tecnicosPorId = <String, String>{
        for (final t in tecnicos)
          if (t['id'] != null) t['id'].toString(): (t['nome'] ?? '').toString(),
      };

      if (!mounted || _disposed) {
        return;
      }

      // Mostra o painel já com os dados, sem esperar o planejamento das
      // rotas (que consulta distâncias e pode demorar na primeira abertura).
      if (_ordensServicoOriginal.isEmpty) {
        setState(() {
          _usuarios = usuariosAtivos;
          _tecnicos = tecnicosAtivos;
          _tecnicosPorId = tecnicosPorId;
          _ordensServicoOriginal = _comAntigas(ordensCarregadas);

          _opcoesFiltro = OpcoesFiltroOS.de(
            _ordensServicoOriginal,
            tecnicosPorId: tecnicosPorId,
          );

          _aplicarBusca();
        });
      }

      final ordensPlanejadas = await _planejarOrdensAdministrador(
        ordensCarregadas,
        List<Map<String, dynamic>>.from(
          tecnicos.map((item) => Map<String, dynamic>.from(item)),
        ),
      );

      if (!mounted || _disposed) {
        return;
      }

      setState(() {
        _usuarios = usuariosAtivos;
        // Desligados não aparecem no painel (as OS antigas ainda usam o nome deles).
        _tecnicos = tecnicosAtivos;

        _tecnicosPorId = tecnicosPorId;
        _ordensServicoOriginal = _comAntigas(ordensPlanejadas);

        _opcoesFiltro = OpcoesFiltroOS.de(
          _ordensServicoOriginal,
          tecnicosPorId: tecnicosPorId,
        );

        // Mantém a busca e os filtros ativos quando os dados são
        // recarregados (antes, cada atualização apagava o filtro da lista).
        _aplicarBusca();
      });
    } catch (e, s) {
      debugPrint("ERRO: $e");
      debugPrint(s.toString());
    }
  }

  // ======================================================
  // PLANEJA AS OS DO ADMINISTRADOR
  // Utiliza o mesmo serviço da tela do técnico.
  // Separa por técnico e por dia.
  // ======================================================

  Future<List<Map<String, dynamic>>> _planejarOrdensDoAdmin({
    required List<dynamic> ordens,
    required List<Map<String, dynamic>> tecnicos,
  }) async {
    final planejador = PlanejadorRotaService();

    // Localiza os dados de cada técnico.
    final tecnicosPorId = <String, Map<String, dynamic>>{};

    for (final tecnico in tecnicos) {
      final id = tecnico['id']?.toString();

      if (id != null && id.isNotEmpty) {
        tecnicosPorId[id] = tecnico;
      }
    }

    // Agrupa as OS por técnico e data agendada.
    final grupos = <String, List<Map<String, dynamic>>>{};

    // Guarda as informações do técnico de cada grupo.
    final tecnicosDosGrupos = <String, Map<String, dynamic>>{};

    // Mantém uma cópia das OS originais.
    final ordensOriginais = ordens
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();

    for (final ordem in ordensOriginais) {
      final tecnicoId = ordem['tecnico_id']?.toString();
      final dataAgendada = ordem['janela_inicio_agendada']?.toString();

      if (tecnicoId == null || dataAgendada == null) {
        continue;
      }

      final tecnico = tecnicosPorId[tecnicoId];

      if (tecnico == null) {
        continue;
      }

      final data = DateTime.tryParse(dataAgendada)?.toLocal();

      if (data == null) {
        continue;
      }

      final dataKey =
          '${data.year}-${data.month.toString().padLeft(2, '0')}-${data.day.toString().padLeft(2, '0')}';

      final chaveGrupo = '${tecnicoId}_$dataKey';

      grupos.putIfAbsent(chaveGrupo, () => []);
      grupos[chaveGrupo]!.add(ordem);

      tecnicosDosGrupos[chaveGrupo] = tecnico;
    }

    // Guarda as OS já planejadas pelo mesmo serviço do técnico.
    final ordensPlanejadasPorId = <String, Map<String, dynamic>>{};

    for (final entrada in grupos.entries) {
      final tecnico = tecnicosDosGrupos[entrada.key];

      if (tecnico == null) continue;

      final resultado = await planejador.organizar(
        tecnico: tecnico,
        ordens: entrada.value,
      );

      for (final ordemPlanejada in resultado.ordens) {
        final id = ordemPlanejada['id']?.toString();

        if (id != null) {
          ordensPlanejadasPorId[id] = ordemPlanejada;
        }
      }
    }

    // Reaproveita as OS planejadas e mantém as demais sem alteração.
    final resultadoFinal = <Map<String, dynamic>>[];

    for (final ordemOriginal in ordensOriginais) {
      final id = ordemOriginal['id']?.toString();

      final ordemPlanejada = id == null ? null : ordensPlanejadasPorId[id];

      resultadoFinal.add(ordemPlanejada ?? ordemOriginal);
    }

    // Ordena por data, técnico e sequência da rota.
    resultadoFinal.sort((a, b) {
      final dataA = DateTime.tryParse(
        a['janela_inicio_agendada']?.toString() ?? '',
      )?.toLocal();

      final dataB = DateTime.tryParse(
        b['janela_inicio_agendada']?.toString() ?? '',
      )?.toLocal();

      if (dataA != null && dataB != null) {
        final comparacaoData = DateTime(
          dataA.year,
          dataA.month,
          dataA.day,
        ).compareTo(DateTime(dataB.year, dataB.month, dataB.day));

        if (comparacaoData != 0) return comparacaoData;
      }

      final tecnicoA = a['tecnico_id']?.toString() ?? '';
      final tecnicoB = b['tecnico_id']?.toString() ?? '';

      final comparacaoTecnico = tecnicoA.compareTo(tecnicoB);

      if (comparacaoTecnico != 0) return comparacaoTecnico;

      final ordemA = (a['ordem_rota'] as num?)?.toInt() ?? 999999;
      final ordemB = (b['ordem_rota'] as num?)?.toInt() ?? 999999;

      if (ordemA != ordemB) {
        return ordemA.compareTo(ordemB);
      }

      final horarioA = DateTime.tryParse(
        a['janela_inicio_agendada']?.toString() ?? '',
      );

      final horarioB = DateTime.tryParse(
        b['janela_inicio_agendada']?.toString() ?? '',
      );

      if (horarioA == null || horarioB == null) return 0;

      return horarioA.compareTo(horarioB);
    });

    return resultadoFinal;
  }

  Map<String, String> _fotoOS(Map<String, dynamic> os) => {
        'status': (os['status'] ?? '').toString().trim().toLowerCase(),
        'tecnico': (os['tecnico_id'] ?? '').toString(),
        'janela': (os['janela_inicio_agendada'] ?? '').toString(),
      };

  String _sigOS(Map<String, dynamic> os) {
    final f = _fotoOS(os);
    return '${f['status']}|${f['tecnico']}|${f['janela']}';
  }

  String _numeroOS(Map<String, dynamic> os) =>
      (os['numero_assistencia'] ?? os['numero_os'] ?? '').toString();

  String _statusBonito(String? bruto) {
    final t = (bruto ?? '').replaceAll('_', ' ').trim().toLowerCase();
    return t.isEmpty ? 'sem status' : t;
  }

  String _dataHora(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return 'sem horário';
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(d.day)}/${dois(d.month)} ${dois(d.hour)}:${dois(d.minute)}';
  }

  /// Texto do que mudou na OS, comparando com a foto anterior.
  String _descreverMudanca(Map<String, String>? antes, Map<String, dynamic> os) {
    if (os['deletado'] == true) return 'OS excluída';

    final agora = _fotoOS(os);

    if (antes == null) {
      final quando = _dataHora(os['janela_inicio_agendada']?.toString());
      return 'Nova OS cadastrada · $quando';
    }

    final partes = <String>[];

    if (antes['status'] != agora['status']) {
      partes.add(
        'Status: ${_statusBonito(antes['status'])} → '
        '${_statusBonito(agora['status'])}',
      );
    }

    if (antes['tecnico'] != agora['tecnico']) {
      final nome = _tecnicosPorId[agora['tecnico']] ?? '';
      partes.add(nome.isEmpty ? 'Técnico alterado' : 'Técnico: $nome');
    }

    if (antes['janela'] != agora['janela']) {
      partes.add(
        'Reagendada: ${_dataHora(antes['janela'])} → '
        '${_dataHora(agora['janela'])}',
      );
    }

    return partes.isEmpty ? 'OS alterada' : partes.join('\n');
  }

  /// Cria o aviso (som + caixa na tela) para uma OS que mudou.
  void _tocarAviso(
    Map<String, dynamic> os,
    Map<String, String>? antes,
  ) {
    // Só avisa de OS da própria empresa (nunca de outra base).
    final empresaOS = os['empresa_id']?.toString();
    if (empresaOS != null && _empresaId != null && empresaOS != _empresaId) {
      return;
    }

    final nova = antes == null;
    final cat = categoriaStatus(os['status']?.toString());
    final agora = _fotoOS(os);
    final reagendou = antes != null &&
        antes['janela'] != agora['janela'] &&
        antes['status'] == agora['status'];

    final tipo = os['deletado'] == true
        ? 'excluida'
        : nova
            ? 'nova'
            : switch (cat) {
                CatStatus.concluida => 'concluida',
                CatStatus.cancelada => 'cancelada',
                CatStatus.ausente => 'alerta',
                _ => reagendou ? 'reagendada' : 'status',
              };

    AvisoSonoro.registrar(
      AvisoOS(
        id: (os['id'] ?? '').toString(),
        numero: _numeroOS(os),
        cliente: (os['nome_segurado'] ?? os['cliente'] ?? '').toString(),
        mudanca: _descreverMudanca(antes, os),
        tipo: tipo,
        nova: nova,
        quando: DateTime.now(),
      ),
    );
  }

  /// Chega um evento do tempo real: avisa na hora (sem esperar recarregar).
  void _avisarEventoOS(Map<String, dynamic> novo, String evento) {
    final id = novo['id']?.toString();
    if (id == null || !_baseOSPronta) return;

    final antes = _fotoOSPorId[id];
    final foto = _fotoOS(novo);

    if (antes != null && _sigOS(novo) == _assinaturaOS[id]) return;

    _assinaturaOS[id] = _sigOS(novo);
    _fotoOSPorId[id] = foto;

    // Atualização de uma OS que não estava na tela (ex.: ela só ganhou a
    // localização do endereço): não é OS nova, então não avisa nem toca som.
    // "Nova OS" só vale para quem acabou de ser criada (evento insert).
    if (antes == null && evento != 'insert') return;

    // Mudança feita pela própria base não precisa de aviso: quem recebe o
    // aviso é o técnico. A base só é avisada do que o técnico (ou o
    // sistema) alterou.
    if (novo['ultima_alteracao_papel']?.toString() == 'base') return;

    _tocarAviso(novo, antes);
  }

  /// Depois de cada carga: guarda a situação das OS e avisa o que mudou
  /// (cobre eventos perdidos se a conexão em tempo real caiu).
  void _conferirMudancas(List<Map<String, dynamic>> ordens) {
    final atual = <String, String>{};
    final fotos = <String, Map<String, String>>{};

    for (final os in ordens) {
      final id = os['id']?.toString();
      if (id == null) continue;
      atual[id] = _sigOS(os);
      fotos[id] = _fotoOS(os);
    }

    if (_baseOSPronta) {
      var avisadas = 0;

      for (final os in ordens) {
        final id = os['id']?.toString();
        if (id == null) continue;
        if (_assinaturaOS[id] == atual[id] && _assinaturaOS.containsKey(id)) {
          continue;
        }
        if (avisadas >= 5) break;

        if (os['ultima_alteracao_papel']?.toString() == 'base') continue;

        _tocarAviso(os, _fotoOSPorId[id]);
        avisadas++;
      }
    }

    _assinaturaOS
      ..clear()
      ..addAll(atual);
    _fotoOSPorId
      ..clear()
      ..addAll(fotos);
    _baseOSPronta = true;
  }

  void _escutarMudancas() {
    _perfilSubscription = _notifier.onProfilesChange().listen(
      _processarEventoRealtime,
    );

    // Cancelar/excluir feito nesta própria tela: recarrega na hora, sem
    // depender do tempo real.
    _mudancaLocalSubscription = OsAdminService.mudancas.listen((_) {
      AvisoSonoro.silenciarPor(const Duration(seconds: 8));
      _esperaRealtime?.cancel();
      _esperaRealtime = Timer(const Duration(milliseconds: 300), () {
        if (!_disposed && mounted) _carregarDados();
      });
    });

    _osSubscription = _notifier.onOrdensServicoChange().listen(
      _processarEventoRealtime,
    );

    _execucaoSubscription = _notifier.onExecucoesOSChange().listen(
      _processarEventoRealtime,
    );
  }

  Future<void> _processarEventoRealtime(Map<String, dynamic> dados) async {
    if (_empresaId == null) {
      return;
    }

    // OS excluída: o banco só informa o id. Se ela estava na tela, recarrega.
    if (dados['event'] == 'delete' && dados['tabela'] == 'ordens_servico') {
      final antigoId = (dados['old'] as Map?)?['id'];

      if (antigoId != null &&
          _ordensServicoOriginal.any(
            (os) => os['id'].toString() == antigoId.toString(),
          )) {
        _esperaRealtime?.cancel();
        _esperaRealtime = Timer(const Duration(milliseconds: 700), () {
          if (!_disposed && mounted) _carregarDados();
        });
      }

      return;
    }

    final novo = dados['new'] as Map<String, dynamic>? ?? {};

    final antigo = dados['old'] as Map<String, dynamic>? ?? {};

    final empresaEvento = novo['empresa_id'] ?? antigo['empresa_id'];

    if (empresaEvento == null) {
      return;
    }

    if (empresaEvento.toString() != _empresaId) {
      return;
    }

    if (dados['tabela'] == 'ordens_servico') {
      _avisarEventoOS(novo, dados['event']?.toString() ?? '');
    }

    // Criar uma OS gera vários eventos seguidos (OS, rota, coordenadas).
    // Espera um instante e recarrega a tela uma vez só.
    _esperaRealtime?.cancel();

    _esperaRealtime = Timer(const Duration(milliseconds: 700), () {
      if (!_disposed && mounted) {
        _carregarDados();
      }
    });
  }

  // COMPARTILHAR OS COM A SEGURADORA
  void compartilharOS(int osId) async {
    try {
      final servico = ServicoCompartilhamentoOS();
      final link = await servico.obterOuCriarLink(osId);

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (_) {
          return AlertDialog(
            title: const Text("Compartilhar com a seguradora"),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(link),
                const SizedBox(height: 12),
                const Text('O link expira em 1 mês e pode ser revogado.'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: link));
                },
                child: const Text("Copiar link"),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Fechar"),
              ),
            ],
          );
        },
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Erro ao gerar link de compartilhamento")),
      );
    }
  }

  // ======================================================
  // BUSCA E FILTROS
  // ======================================================

  bool get _emBusca => _termoBusca.trim().isNotEmpty || _filtro.ativo;

  void _aplicarBusca() {
    _ordensServico = List<Map<String, dynamic>>.from(
      BuscaOS.filtrar(
        _ordensServicoOriginal,
        _termoBusca,
        _filtro,
        tecnicosPorId: _tecnicosPorId,
      ),
    );

    final cartao = _filtro.cartao;

    // Lista aberta por um card: por data. O que já terminou vem do mais
    // recente para o mais antigo; o que falta resolver, do mais antigo.
    if (cartao != null && _termoBusca.trim().isEmpty) {
      final recentesPrimeiro =
          cartao == CartaoOS.total || cartao == CartaoOS.concluidas;

      _ordensServico.sort((a, b) {
        final dataA = dataReferenciaOS(a);
        final dataB = dataReferenciaOS(b);

        if (dataA == null && dataB == null) return 0;
        if (dataA == null) return 1;
        if (dataB == null) return -1;

        return recentesPrimeiro
            ? dataB.compareTo(dataA)
            : dataA.compareTo(dataB);
      });
    }
  }

  /// Toque num card do resumo: lista as OS dele. Tocar de novo volta para a
  /// agenda do dia.
  void _abrirCartao(CartaoOS cartao) {
    if (_filtro.cartao == cartao) {
      _alterarFiltro(FiltroOS.vazio);
      return;
    }

    _esperaBuscaAntiga?.cancel();
    _buscaController.clear();
    _termoBusca = '';
    _alterarFiltro(FiltroOS(cartao: cartao));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final alvo = _chaveLista.currentContext;

      if (!mounted || alvo == null) return;

      Scrollable.ensureVisible(
        alvo,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  /// Filtros do painel (ícone ao lado da busca). Ao escolher um status ali,
  /// sai do card, para um não anular o outro.
  void _filtroDoPainel(FiltroOS novo) {
    _alterarFiltro(novo.status.isEmpty ? novo : novo.copiar(cartao: null));
  }

  Widget _painelResumo() {
    return PainelResumoWidget(
      usuarios: _usuarios,
      ordensServico: _ordensServicoOriginal,
      selecionado: _filtro.cartao,
      onSelecionar: _abrirCartao,
      onUsuarios: PermissoesUsuario.instancia.ehGestor
          ? () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const TelaEquipe()),
              )
          : null,
    );
  }

  String get _tituloLista {
    final cartao = _filtro.cartao;

    if (cartao != null) return rotuloCartaoOS(cartao);

    return _emBusca ? 'Resultados da busca' : 'Ordens de Serviço do Dia';
  }

  void _filtrarOrdensServico(String texto) {
    setState(() {
      _termoBusca = texto;
      _aplicarBusca();
    });

    // Procura também nas OS com mais de 90 dias (depois de parar de digitar).
    _esperaBuscaAntiga?.cancel();
    _esperaBuscaAntiga = Timer(
      const Duration(milliseconds: 600),
      () => _buscarAntigasPorTexto(texto),
    );
  }

  void _alterarFiltro(FiltroOS novo) {
    setState(() {
      _filtro = novo;
      _aplicarBusca();
    });

    final periodo = novo.periodo;

    if (periodo != null) _carregarPeriodoAntigo(periodo);
  }

  /// Quantas OS (sem as canceladas) há em cada dia, para o calendário.
  Map<String, int> _osPorDia() {
    final mapa = <String, int>{};

    for (final os in _ordensServicoOriginal) {
      final status = '${os['status'] ?? ''}'.toLowerCase();
      if (status.contains('cancel')) continue;

      final data =
          DateTime.tryParse('${os['janela_inicio_agendada'] ?? ''}')?.toLocal();
      if (data == null) continue;

      final chave = chaveDiaCalendario(data);
      mapa[chave] = (mapa[chave] ?? 0) + 1;
    }

    return mapa;
  }

  int _totalOsDoMes() {
    final hoje = DateTime.now();
    var total = 0;

    for (final os in _ordensServicoOriginal) {
      if ('${os['status'] ?? ''}'.toLowerCase().contains('cancel')) continue;

      final data =
          DateTime.tryParse('${os['janela_inicio_agendada'] ?? ''}')?.toLocal();
      if (data != null && data.year == hoje.year && data.month == hoje.month) {
        total++;
      }
    }

    return total;
  }

  String _dataCompleta(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}'
      '/${d.year}';

  bool get _dataEhHoje {
    final h = DateTime.now();
    return _dataSelecionada.year == h.year &&
        _dataSelecionada.month == h.month &&
        _dataSelecionada.day == h.day;
  }

  // Calendário da agenda. Escolher um dia fecha a lista aberta por um card.
  Widget _calendario() {
    return buildCalendarioBR(
      selectedDay: _dataSelecionada,
      osPorDia: _osPorDia(),
      onDaySelected: (date) {
        setState(() => _dataSelecionada = date);

        if (_filtro.cartao != null) _alterarFiltro(FiltroOS.vazio);

        _carregarMesAntigo(date);
      },
    );
  }

  // "Mostrando X de Y OS" e as etiquetas dos filtros ativos.
  Widget _faixaFiltros() {
    return AdminFiltrosAtivosWidget(
      filtro: _filtro,
      termoBusca: _termoBusca,
      total: _ordensServicoOriginal.length,
      exibidas: _ordensServico.length,
      onChanged: _alterarFiltro,
    );
  }

  // Sem busca: OS do dia selecionado no calendário.
  // Com busca ou filtro: resultados de TODAS as datas.
  Widget _listaOS() {
    if (_emBusca) {
      return buildListaOSDia(
        _ordensServico,
        _dataSelecionada,
        todasAsDatas: true,
        limite: _filtro.cartao != null ? 200 : 60,
      );
    }

    return buildListaOSDia(_ordensServico, _dataSelecionada);
  }

  // Coluna ao lado do calendário no desktop. Ocupa exatamente a altura do
  // calendário: com poucos técnicos sobra espaço para o resumo do dia; com
  // muitos, o quadro de técnicos usa tudo e rola por dentro.
  Widget _colunaTecnicos(double? altura) {
    if (altura == null) {
      return buildListaTecnicos(_tecnicos, aoAbrir: _abrirTecnico, almocos: _almocosAtivos);
    }

    const espaco = 14.0;
    const alturaMinimaResumo = 170.0;

    final poucos = _tecnicos.length <= 2;
    final cabeResumo = altura >= 420;

    if (!poucos || !cabeResumo) {
      return buildListaTecnicos(
        _tecnicos,
        aoAbrir: _abrirTecnico,
        almocos: _almocosAtivos,
        alturaMaxima: altura,
      );
    }

    final maxTecnicos = altura - alturaMinimaResumo - espaco;

    return Column(
      children: [
        buildListaTecnicos(
          _tecnicos,
          aoAbrir: _abrirTecnico,
          almocos: _almocosAtivos,
          alturaMaxima: maxTecnicos,
        ),
        const SizedBox(height: espaco),
        Expanded(
          child: ResumoDiaCard(
            ordensServico: _ordensServicoOriginal,
            data: _dataSelecionada,
          ),
        ),
      ],
    );
  }

  Widget _blocoListaOS() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _faixaFiltros(),
        _listaOS(),
        const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text(
            'Mostrando os últimos 90 dias. Para ver OS mais antigas, use a '
            'busca (nome, telefone ou número) ou escolha a data no calendário.',
            style: TextStyle(color: AppCores.textoSecundario, fontSize: 11),
          ),
        ),
      ],
    );
  }

  //===========================================================@override
  //Build da tela (Scaffold + Layouts)
  //============================================================@override
  Widget _cartaoAgenda() {
    final especial = _filtro.cartao != null || _emBusca;

    return KeyedSubtree(
      key: _chaveLista,
      child: CartaoPainel(
        titulo: especial
            ? _tituloLista
            : (_dataEhHoje ? 'Agenda de hoje' : 'Agenda do dia'),
        icone: Icons.assignment_rounded,
        detalhe: _dataCompleta(_dataSelecionada),
        child: _blocoListaOS(),
      ),
    );
  }

  Widget _cabecalhoPainel(bool compacto) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Painel operacional',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontSize: compacto ? 20 : 24,
            fontWeight: FontWeight.w800,
          ),
        ),
        const Text(
          'Visão da operação em tempo real',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 13),
        ),
      ],
    );
  }

  Widget _kpisDoDia() {
    return KpisDoDia(
      resumo: ResumoDoDia.de(_ordensServicoOriginal, _dataSelecionada),
      totalMes: _totalOsDoMes(),
      atrasadas: _ordensServicoOriginal.where(osAtrasada).length,
      ehHoje: _dataEhHoje,
      aoTocarMes: () => _abrirCartao(CartaoOS.total),
      aoTocarAtrasadas: () => _abrirCartao(CartaoOS.atrasadas),
    );
  }

  Widget _tecnicosCard() =>
      buildListaTecnicos(_tecnicos, aoAbrir: _abrirTecnico, almocos: _almocosAtivos);

  // O resumo do mês continua aqui, recolhido: os atalhos de Aguardando peça
  // e Cliente ausente (que filtram a lista) moram nele.
  Widget _resumoDoMes() {
    return BlocoRecolhivel(
      titulo: 'Resumo do mês',
      resumo: 'Atalhos por status',
      icone: Icons.insights_rounded,
      child: _painelResumo(),
    );
  }

  Widget _corpoDoPainel({required bool mobile}) {
    final pad = mobile ? 14.0 : 20.0;
    const espaco = SizedBox(height: 16);

    final Widget meio;

    if (mobile) {
      meio = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BlocoRecolhivel(
            titulo: 'Calendário',
            resumo: _dataCompleta(_dataSelecionada),
            icone: Icons.calendar_month_rounded,
            child: _calendario(),
          ),
          espaco,
          _cartaoAgenda(),
          espaco,
          _tecnicosCard(),
        ],
      );
    } else {
      meio = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 6, child: _cartaoAgenda()),
          const SizedBox(width: 16),
          Expanded(
            flex: 4,
            child: Column(
              children: [
                _calendario(),
                espaco,
                _tecnicosCard(),
              ],
            ),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(pad, pad, pad, pad + 90),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cabecalhoPainel(mobile),
          const SizedBox(height: 14),
          _kpisDoDia(),
          espaco,
          meio,
          espaco,
          _resumoDoMes(),
        ],
      ),
    );
  }

  //===========================================================@override
  //Build da tela (Scaffold + Layouts)
  //============================================================@override
  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.of(context).size.width >= 1024;

    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.cardEscuro,
        title: AdminSearchBarWidget(
          controller: _buscaController,
          onChanged: _filtrarOrdensServico,
          filtro: _filtro,
          opcoes: _opcoesFiltro,
          onFiltroChanged: _filtroDoPainel,
        ),
        actions: buildAppBarActions(
          context,
          onAtualizar: _carregarDados,
        ),
      ),
      body: ResponsiveLayout(
        builder: (context, size, w, h, isMobile, isTablet, isDesktop) {
          final conteudo = Column(
            children: [
              const BannerAvisoSonoro(),
              const BannerPrimeirosPassos(),
              const BannerSugestoesRemanejamento(),
              Expanded(child: _corpoDoPainel(mobile: isMobile)),
            ],
          );

          if (!isDesktop) return conteudo;

          return Row(
            children: [
              MenuLateralAdmin(aoAtualizar: _carregarDados),
              Expanded(child: conteudo),
            ],
          );
        },
      ),
      // No desktop, "Nova OS" fica no menu lateral.
      floatingActionButton: desktop
          ? null
          : FloatingActionButton.extended(
              onPressed: () {
                AvisoSonoro.durante(
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const TelaCadastroOS(),
                    ),
                  ),
                );
              },
              backgroundColor: PainelCores.lima,
              foregroundColor: Colors.black,
              icon: const Icon(Icons.add),
              label: const Text('Nova OS'),
            ),
    );
  }

  @override
  void dispose() {
    _disposed = true;

    PainelAvisosOS.remover();

    WidgetsBinding.instance.removeObserver(this);

    _conferencia?.cancel();
    _esperaRealtime?.cancel();

    final canalAlmoco = _canalAlmoco;
    if (canalAlmoco != null) {
      Supabase.instance.client.removeChannel(canalAlmoco);
    }

    final canalOrcamentos = _canalOrcamentos;
    if (canalOrcamentos != null) {
      _orcamentos.pararDeEscutar(canalOrcamentos);
    }

    _mudancaLocalSubscription?.cancel();
    _osSubscription?.cancel();
    _perfilSubscription?.cancel();
    _execucaoSubscription?.cancel();

    _buscaController.dispose();

    super.dispose();
  }
}
