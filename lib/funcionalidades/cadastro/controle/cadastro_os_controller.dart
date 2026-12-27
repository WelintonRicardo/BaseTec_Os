import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../dominio/cadastro_os_model.dart';
import '../regras/service_rules.dart';

import '../../rota/services/geocoding_service.dart';
import '../../rota/services/location_service.dart';
import '../../equipe/desligados.dart';

/// Serviço configurado em Configurações > Operação > Prazos e tempos de
/// serviço (tempo de execução e prazo para atender).
class ServicoCatalogo {
  const ServicoCatalogo({
    required this.nome,
    required this.tempoMin,
    required this.prazoDias,
  });

  final String nome;
  final int tempoMin;
  final int prazoDias;

  /// "1h30", "45 min"...
  String get tempoTexto {
    if (tempoMin < 60) return '$tempoMin min';
    final h = tempoMin ~/ 60;
    final m = tempoMin % 60;
    return m == 0 ? '${h}h' : '${h}h${m.toString().padLeft(2, '0')}';
  }
}

class CadastroOsController extends ChangeNotifier {
  // =========================================================
  // SUPABASE
  // =========================================================

  final SupabaseClient _client = Supabase.instance.client;

  // =========================================================
  // LISTA DE TÉCNICOS
  // =========================================================

  List<Map<String, dynamic>> tecnicos = [];

  // =========================================================
  // CAMPOS DO FORMULÁRIO
  // =========================================================

  final TextEditingController osController = TextEditingController();

  /// Chamada quando termina a busca do endereço da OS recém-criada.
  /// [atencao] = true quando o endereço não foi localizado ou ficou impreciso.
  void Function(String mensagem, bool atencao)? aoLocalizarEndereco;

  /// true quando a OS recém-criada já nasceu com a localização salva.
  bool ultimaOsJaLocalizada = false;

  /// Id da OS recém-criada.
  int? ultimaOsId;

  /// Técnico a escolher assim que a lista carregar (veio do orçamento).
  String _tecnicoInicialId = '';

  final TextEditingController seguradoraController = TextEditingController();

  final TextEditingController clienteController = TextEditingController();

  final TextEditingController telefoneController = TextEditingController();

  final TextEditingController servicoController = TextEditingController();

  final TextEditingController cepController = TextEditingController();

  final TextEditingController estadoController = TextEditingController();

  final TextEditingController cidadeController = TextEditingController();

  final TextEditingController bairroController = TextEditingController();

  final TextEditingController ruaController = TextEditingController();

  final TextEditingController numeroController = TextEditingController();

  final TextEditingController complementoController = TextEditingController();

  final TextEditingController infoAdicionaisController =
      TextEditingController();

  final TextEditingController valorMaoObraController = TextEditingController();

  final TextEditingController valorDeslocamentoController =
      TextEditingController();

  final TextEditingController valorPecasController = TextEditingController();

  final TextEditingController equipamentoController = TextEditingController();

  final TextEditingController marcaController = TextEditingController();

  final TextEditingController modeloController = TextEditingController();

  // =========================================================
  // CAMPOS DE ESTADO
  // =========================================================

  static const List<String> prioridades = [
    'Baixa',
    'Média',
    'Alta',
    'Urgente',
  ];

  /// Lista usada enquanto a empresa não montou a sua em
  /// Configurações > Operação > Equipamentos e serviços.
  static const List<String> equipamentosPadrao = [
    'Ar-condicionado',
    'Geladeira',
    'Freezer',
    'Câmara fria',
    'Máquina de lavar',
    'Lava e seca',
    'Fogão / Cooktop',
    'Forno',
    'Micro-ondas',
    'Bebedouro',
    'Eletricista',
    'Encanador',
    'Desentupimento',
    'Serviços rápidos',
    'Outro',
  ];

  List<String> equipamentos = List<String>.of(equipamentosPadrao);

  String prioridade = 'Média';

  /// Esconde as seções opcionais para criar a OS o mais rápido possível.
  bool modoRapido = false;

  // Ponto da casa no mapa.
  double? latitude;
  double? longitude;

  /// true = ponto da casa (ou confirmado pelo gestor); false = só a rua/região.
  bool pontoExato = false;

  /// true quando o gestor tocou/arrastou o pino no mapa.
  bool pontoAjustadoManual = false;

  bool buscandoPonto = false;

  /// Mensagem curta sobre o ponto ("Localizado", "Não encontrado"...).
  String? avisoPonto;

  Timer? _esperaPonto;
  int _buscaPontoId = 0;

  String? _tipoServico;

  DateTime? dataAgendamento;

  TimeOfDay? horaInicio;

  TimeOfDay? horaFim;

  String? tecnicoSelecionado;

  bool isLoading = false;

  String? errorMessage;

  // Guardados para não repetir consulta a cada tecla ou a cada CEP.
  String? _empresaId;
  String? _ultimoCepBuscado;

  // =========================================================
  // CONSTRUTOR
  // =========================================================

  CadastroOsController() {
    carregarTecnicos();
    carregarEquipamentos();
    carregarCatalogoServicos();
    _prepararNumero();
  }

  // =========================================================
  // NÚMERO DA OS (sugestão do próximo)
  // =========================================================

  /// Próximo número da sequência da empresa, ou null se ainda não carregou.
  String? proximoNumero;

  /// true quando o número do campo foi colocado pelo sistema.
  bool get numeroSugerido =>
      proximoNumero != null && osController.text.trim() == proximoNumero;

  void usarProximoNumero() {
    final numero = proximoNumero;
    if (numero == null) return;

    osController.text = numero;
    notifyListeners();
  }

  /// Calcula o próximo número. Só preenche sozinho quando a empresa usa
  /// numeração própria: quem recebe o número da seguradora digita o dela.
  Future<void> _prepararNumero() async {
    try {
      final empresaId = await _obterEmpresaId();
      if (empresaId == null) return;

      final linhas = await _client
          .from('ordens_servico')
          .select('numero_os')
          .eq('empresa_id', empresaId)
          .order('id', ascending: false)
          .limit(300);

      final numeros = [
        for (final l in linhas) (l['numero_os'] ?? '').toString().trim(),
      ];

      // Número próprio: só dígitos e curto (os de seguradora são longos).
      final proprio = RegExp(r'^\d{1,6}$');
      final usados = {
        for (final n in numeros)
          if (proprio.hasMatch(n)) int.parse(n),
      };

      final ultimo = numeros.firstWhere(proprio.hasMatch, orElse: () => '');
      var proximo = ultimo.isEmpty ? 1 : int.parse(ultimo) + 1;
      while (usados.contains(proximo)) {
        proximo++;
      }

      if (_descartado) return;
      proximoNumero = '$proximo';

      final recentes = numeros.take(20).toList();
      final proprios = recentes.where(proprio.hasMatch).length;

      if (osController.text.trim().isEmpty &&
          proprios * 2 >= recentes.length) {
        osController.text = proximoNumero!;
      }

      notifyListeners();
    } catch (e) {
      debugPrint('NOVA OS: número não sugerido: $e');
    }
  }

  bool _descartado = false;

  // =========================================================
  // SERVIÇOS DA EMPRESA (tempo previsto e prazo)
  // =========================================================

  List<ServicoCatalogo> catalogoServicos = [];

  ServicoCatalogo? servicoCatalogo;

  Future<void> carregarCatalogoServicos() async {
    try {
      final empresaId = await _obterEmpresaId();

      if (empresaId == null) return;

      final linhas = await _client
          .from('empresa_servicos')
          .select('nome, tempo_minutos, prazo_dias')
          .eq('empresa_id', empresaId)
          .eq('ativo', true)
          .order('nome');

      catalogoServicos = (linhas as List)
          .map((l) => ServicoCatalogo(
                nome: (l['nome'] ?? '').toString().trim(),
                tempoMin: (l['tempo_minutos'] as num?)?.toInt() ?? 60,
                prazoDias: (l['prazo_dias'] as num?)?.toInt() ?? 0,
              ))
          .where((s) => s.nome.isNotEmpty)
          .toList();

      notifyListeners();
    } catch (e) {
      // Tabela ainda sem uso: o formulário continua como sempre foi.
      debugPrint('ERRO AO CARREGAR SERVIÇOS DA EMPRESA: $e');
    }
  }

  /// Escolhe o serviço: o término do agendamento passa a ser o início mais o
  /// tempo configurado para ele.
  void definirServicoCatalogo(String? nome) {
    servicoCatalogo = nome == null
        ? null
        : catalogoServicos.where((s) => s.nome == nome).firstOrNull;

    _ajustarFimPeloServico();

    notifyListeners();
  }

  void _ajustarFimPeloServico() {
    final s = servicoCatalogo;
    final inicio = horaInicio;

    if (s == null || inicio == null) return;

    final total = inicio.hour * 60 + inicio.minute + s.tempoMin;

    // Passou da meia-noite: deixa o término como está para o gestor ajustar.
    if (total < 24 * 60) {
      horaFim = TimeOfDay(hour: total ~/ 60, minute: total % 60);
    }
  }

  /// Aviso (não bloqueia) quando a data passa do prazo configurado.
  String? get avisoPrazoServico {
    final s = servicoCatalogo;
    final data = dataAgendamento;

    if (s == null || s.prazoDias <= 0 || data == null) return null;

    final hoje = DateTime.now();
    final limite = DateTime(hoje.year, hoje.month, hoje.day)
        .add(Duration(days: s.prazoDias));

    if (data.isAfter(limite)) {
      return 'Passa do prazo de ${s.prazoDias} dia(s) definido para '
          '"${s.nome}".';
    }

    return null;
  }

  /// Avisa as telas que algum campo mudou (usado pelas seções do formulário).
  void atualizar() => notifyListeners();

  // =========================================================
  // EMPRESA DE QUEM ESTÁ LOGADO (consulta uma vez só)
  // =========================================================

  Future<String?> _obterEmpresaId() async {
    if (_empresaId != null) {
      return _empresaId;
    }

    final user = _client.auth.currentUser;

    if (user == null) {
      return null;
    }

    final perfil = await _client
        .from('perfis')
        .select('empresa_id')
        .eq('id', user.id)
        .maybeSingle();

    _empresaId = perfil?['empresa_id']?.toString();

    return _empresaId;
  }

  // =========================================================
  // MODO RÁPIDO / PRIORIDADE
  // =========================================================

  void alternarModoRapido() {
    modoRapido = !modoRapido;
    notifyListeners();

    // Voltando ao modo completo, procura o ponto no mapa se já há endereço.
    if (!modoRapido && !temPonto) {
      agendarBuscaPonto();
    }
  }

  void definirPrioridade(String valor) {
    prioridade = valor;
    notifyListeners();
  }

  String? get _prioridadeBanco {
    switch (prioridade) {
      case 'Baixa':
        return 'baixa';
      case 'Alta':
        return 'alta';
      case 'Urgente':
        return 'urgente';
      default:
        return 'media';
    }
  }

  // =========================================================
  // PONTO NO MAPA
  // =========================================================

  bool get temPonto => latitude != null && longitude != null;

  /// Chamada quando rua, número, cidade ou estado mudam: espera o gestor
  /// parar de digitar e então procura o ponto da casa.
  void agendarBuscaPonto() {
    _esperaPonto?.cancel();

    // Se o gestor mexeu no endereço, o ajuste manual anterior não vale mais.
    pontoAjustadoManual = false;

    // No modo rápido não há mapa: o ponto é buscado depois de salvar.
    if (modoRapido) {
      return;
    }

    final rua = ruaController.text.trim();
    final cidade = cidadeController.text.trim();
    final estado = estadoController.text.trim();

    if (rua.length < 3 || cidade.isEmpty || estado.isEmpty) {
      return;
    }

    _esperaPonto = Timer(
      const Duration(milliseconds: 900),
      buscarPontoAgora,
    );
  }

  Future<void> buscarPontoAgora({bool preservarSalvo = false}) async {
    _esperaPonto?.cancel();

    final rua = ruaController.text.trim();
    final cidade = cidadeController.text.trim();
    final estado = estadoController.text.trim();

    if (rua.length < 3 || cidade.isEmpty || estado.isEmpty) {
      return;
    }

    final id = ++_buscaPontoId;

    buscandoPonto = true;
    avisoPonto = null;
    notifyListeners();

    GeocodingResult? resultado;

    try {
      resultado = await LocationService()
          .obterCoordenadasExatas(
            rua: rua,
            numero: numeroController.text.trim(),
            bairro: bairroController.text.trim(),
            cidade: cidade,
            estado: estado,
            cep: cepController.text.trim(),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('ERRO AO LOCALIZAR ENDEREÇO: $e');
    }

    // Chegou resposta de uma busca antiga ou o gestor já ajustou o pino.
    if (id != _buscaPontoId || pontoAjustadoManual) {
      return;
    }

    buscandoPonto = false;

    // Cliente já cadastrado: se a busca só achou a rua ou o CEP, mantém o
    // ponto salvo antes (pode ter sido marcado à mão).
    if (preservarSalvo && temPonto && (resultado == null || !resultado.exato)) {
      pontoExato = false;
      avisoPonto = 'Ponto salvo deste cliente. Se não for a casa, '
          'toque no mapa no lugar certo.';
      notifyListeners();
      return;
    }

    if (resultado == null) {
      avisoPonto = 'Não achamos o endereço no mapa. '
          'Toque no mapa para marcar o ponto.';
    } else {
      latitude = resultado.latitude;
      longitude = resultado.longitude;
      pontoExato = resultado.exato;
      avisoPonto = resultado.exato
          ? 'Endereço localizado. Arraste o pino se precisar ajustar.'
          : 'Localização aproximada. Toque no mapa para marcar a casa.';
    }

    notifyListeners();
  }

  /// O gestor tocou ou arrastou o pino.
  void definirPonto(double lat, double lng) {
    _buscaPontoId++;
    _esperaPonto?.cancel();

    latitude = lat;
    longitude = lng;
    pontoExato = true;
    pontoAjustadoManual = true;
    buscandoPonto = false;
    avisoPonto = 'Ponto marcado por você.';

    notifyListeners();
  }

  void removerPonto() {
    _buscaPontoId++;
    _esperaPonto?.cancel();

    latitude = null;
    longitude = null;
    pontoExato = false;
    pontoAjustadoManual = false;
    buscandoPonto = false;
    avisoPonto = null;

    notifyListeners();
  }

  /// Usa o GPS do aparelho (útil quando o gestor está na casa do cliente).
  Future<void> usarMinhaLocalizacao() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        avisoPonto = 'O GPS está desligado neste aparelho.';
        notifyListeners();
        return;
      }

      var permissao = await Geolocator.checkPermission();

      if (permissao == LocationPermission.denied) {
        permissao = await Geolocator.requestPermission();
      }

      if (permissao == LocationPermission.denied ||
          permissao == LocationPermission.deniedForever) {
        avisoPonto = 'Sem permissão para usar a localização.';
        notifyListeners();
        return;
      }

      buscandoPonto = true;
      notifyListeners();

      final posicao = await Geolocator.getCurrentPosition().timeout(
        const Duration(seconds: 15),
      );

      definirPonto(posicao.latitude, posicao.longitude);
    } catch (e) {
      buscandoPonto = false;
      avisoPonto = 'Não foi possível obter sua localização.';
      notifyListeners();
    }
  }

  // =========================================================
  // LISTA DE EQUIPAMENTOS DA EMPRESA
  // =========================================================

  Future<void> carregarEquipamentos() async {
    try {
      final empresaId = await _obterEmpresaId();

      if (empresaId == null) {
        return;
      }

      final linhas = await _client
          .from('empresa_equipamentos')
          .select('nome')
          .eq('empresa_id', empresaId)
          .eq('ativo', true)
          .order('nome');

      final nomes = (linhas as List)
          .map((l) => l['nome'].toString())
          .where((n) => n.trim().isNotEmpty)
          .toList();

      // Sem lista própria (ou tabela ainda não criada): usa a padrão.
      if (nomes.isNotEmpty) {
        equipamentos = nomes;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('ERRO AO CARREGAR EQUIPAMENTOS: $e');
    }
  }

  // =========================================================
  // CARREGAR TÉCNICOS
  // =========================================================

  Future<void> carregarTecnicos() async {
    try {
      // As duas consultas saem ao mesmo tempo.
      final resultados = await Future.wait<dynamic>([
        _client.from('tecnicos').select('id, nome, user_id').order('nome'),
        Desligados.userIds(),
      ]);

      final lista = List<Map<String, dynamic>>.from(resultados[0] as List);
      final desligados = resultados[1] as Set<String>;

      tecnicos = desligados.isEmpty
          ? lista
          : lista
                .where((t) => !desligados.contains(t['user_id']?.toString()))
                .toList();

      if (_tecnicoInicialId.isNotEmpty && tecnicoSelecionado == null) {
        for (final t in tecnicos) {
          if (t['id']?.toString() == _tecnicoInicialId) {
            tecnicoSelecionado = t['nome']?.toString();
          }
        }
      }

      notifyListeners();
    } catch (e) {
      debugPrint('ERRO AO CARREGAR TECNICOS: $e');
    }
  }

  // =========================================================
  // BUSCAR CLIENTES DA EMPRESA (autocomplete)
  // =========================================================

  Future<List<Map<String, dynamic>>> buscarClientes(String nome) async {
    final busca = nome.trim().replaceAll('%', '').replaceAll('_', ' ');

    // Evita consulta a cada letra solta.
    if (busca.length < 2) {
      return [];
    }

    try {
      final empresaId = await _obterEmpresaId();

      if (empresaId == null) {
        return [];
      }

      final response = await _client
          .from('clientes')
          .select()
          .eq('empresa_id', empresaId)
          .ilike('nome_segurado', '%$busca%')
          .order('nome_segurado')
          .limit(8);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('ERRO AO BUSCAR CLIENTES: $e');

      return [];
    }
  }

  // =========================================================
  // PREENCHER CLIENTE AUTOMATICAMENTE
  // =========================================================

  void preencherCliente(Map<String, dynamic> cliente) {
    clienteController.text = cliente['nome_segurado'] ?? '';

    telefoneController.text = cliente['telefone'] ?? '';

    cepController.text = cliente['cep'] ?? '';

    estadoController.text = cliente['estado'] ?? '';

    cidadeController.text = cliente['cidade'] ?? '';

    bairroController.text = cliente['bairro'] ?? '';

    ruaController.text = cliente['rua'] ?? '';

    numeroController.text = cliente['numero'] ?? '';

    complementoController.text = cliente['complemento'] ?? '';

    // O endereço já veio completo: não precisa consultar o CEP de novo.
    _ultimoCepBuscado = cepController.text.replaceAll(RegExp(r'\D'), '');

    final lat = (cliente['latitude_local'] as num?)?.toDouble();
    final lng = (cliente['longitude_local'] as num?)?.toDouble();

    if (lat != null && lng != null) {
      // Cliente já conhecido: usa o ponto que ele já tem.
      _buscaPontoId++;
      _esperaPonto?.cancel();
      latitude = lat;
      longitude = lng;
      pontoExato = false;
      pontoAjustadoManual = false;
      avisoPonto = 'Ponto salvo deste cliente. Conferindo o endereço...';
      notifyListeners();

      // Pontos antigos eram só da região do CEP: tenta achar a casa.
      if (!modoRapido) {
        unawaited(buscarPontoAgora(preservarSalvo: true));
      }
    } else {
      notifyListeners();
      agendarBuscaPonto();
    }
  }

  // =========================================================
  // PREENCHER COM DADOS PRONTOS (orçamento aprovado)
  // =========================================================

  void preencherIniciais(Map<String, String> d) {
    String t(String chave) => d[chave] ?? '';

    osController.text = t('numero_os');
    seguradoraController.text = t('seguradora');
    clienteController.text = t('cliente');
    telefoneController.text = t('telefone');
    cepController.text = t('cep');
    estadoController.text = t('estado');
    cidadeController.text = t('cidade');
    bairroController.text = t('bairro');
    ruaController.text = t('rua');
    numeroController.text = t('numero');
    complementoController.text = t('complemento');
    // O campo de serviço da OS aceita 500 letras.
    final servico = t('servico');
    servicoController.text =
        servico.length > 500 ? servico.substring(0, 500) : servico;
    infoAdicionaisController.text = t('observacoes');
    equipamentoController.text = t('equipamento');
    marcaController.text = t('marca');
    modeloController.text = t('modelo');
    valorMaoObraController.text = t('mao_obra');
    valorDeslocamentoController.text = t('deslocamento');
    valorPecasController.text = t('pecas');

    _tecnicoInicialId = t('tecnico_id');
    _tipoServico = 'Serviço novo';
    _ultimoCepBuscado = cepController.text.replaceAll(RegExp(r'\D'), '');

    agendarBuscaPonto();
  }

  // =========================================================
  // BUSCAR CEP AUTOMATICAMENTE
  // =========================================================

  Future<void> buscarCep() async {
    final cep = cepController.text.replaceAll(RegExp(r'\D'), '');

    if (cep.length != 8 || cep == _ultimoCepBuscado) {
      return;
    }

    _ultimoCepBuscado = cep;

    try {
      final response = await http
          .get(Uri.parse('https://viacep.com.br/ws/$cep/json/'))
          .timeout(const Duration(seconds: 6));

      final data = jsonDecode(response.body);

      if (data['erro'] == true) {
        return;
      }

      ruaController.text = data['logradouro'] ?? '';

      bairroController.text = data['bairro'] ?? '';

      cidadeController.text = data['localidade'] ?? '';

      estadoController.text = data['uf'] ?? '';

      notifyListeners();

      agendarBuscaPonto();
    } catch (e) {
      // Deixa tentar de novo se o CEP for digitado outra vez.
      _ultimoCepBuscado = null;

      debugPrint('ERRO AO BUSCAR CEP: $e');
    }
  }

  // =========================================================
  // TIPO DE SERVIÇO
  // =========================================================

  String? get tipoServico => _tipoServico;

  set tipoServico(String? value) {
    _tipoServico = value;

    ServiceRules.applyOnTipoChange(
      tipo: value,
      nowProvider: () => DateTime.now(),
      onApply: (data, hInicio, hFim) {
        dataAgendamento = DateTime(data.year, data.month, data.day);

        horaInicio = hInicio;

        horaFim = hFim;
      },
    );

    notifyListeners();
  }

  // =========================================================
  // HORÁRIO
  // =========================================================

  /// Define o início e, se o término ainda estiver vazio, sugere 1h10 depois
  /// (o mesmo tempo padrão das OS emergenciais). O gestor pode mudar.
  void definirHoraInicio(TimeOfDay hora) {
    horaInicio = hora;

    if (servicoCatalogo != null) {
      _ajustarFimPeloServico();
    } else if (horaFim == null) {
      final total = hora.hour * 60 + hora.minute + 70;

      if (total < 24 * 60) {
        horaFim = TimeOfDay(hour: total ~/ 60, minute: total % 60);
      }
    }

    notifyListeners();
  }

  // =========================================================
  // VALIDAÇÕES
  // =========================================================

  String? validarObrigatorio(String? valor) {
    if (valor == null || valor.trim().isEmpty) {
      return 'Preencha este campo';
    }

    return null;
  }

  // =========================================================
  // PARSE DECIMAL
  // =========================================================

  double? parseDecimal(String? valor) {
    if (valor == null) {
      return null;
    }

    var texto = valor.trim().replaceAll(' ', '');

    if (texto.isEmpty) {
      return null;
    }

    // Aceita 1.234,56 (padrão brasileiro) e 1234.56.
    if (texto.contains(',')) {
      texto = texto.replaceAll('.', '').replaceAll(',', '.');
    }

    return double.tryParse(texto);
  }

  // =========================================================
  // MONTAR DATETIME LOCAL
  // =========================================================

  DateTime? montarAgendamentoInicio() {
    if (dataAgendamento == null || horaInicio == null) {
      return null;
    }

    return DateTime(
      dataAgendamento!.year,
      dataAgendamento!.month,
      dataAgendamento!.day,
      horaInicio!.hour,
      horaInicio!.minute,
    );
  }

  DateTime? montarAgendamentoFim() {
    if (dataAgendamento == null || horaFim == null) {
      return null;
    }

    return DateTime(
      dataAgendamento!.year,
      dataAgendamento!.month,
      dataAgendamento!.day,
      horaFim!.hour,
      horaFim!.minute,
    );
  }

  // Converte o horário local para UTC antes de salvar.
  String? _converterParaUTC(DateTime? data) {
    return data?.toUtc().toIso8601String();
  }

  // =========================================================
  // VALIDAR FORMULÁRIO
  // =========================================================

  bool _erro(String mensagem) {
    errorMessage = mensagem;

    notifyListeners();

    return false;
  }

  bool validarFormulario(GlobalKey<FormState> formKey) {
    final valido = formKey.currentState?.validate() ?? false;

    if (!valido) {
      return false;
    }

    if (tipoServico == null) {
      return _erro('Escolha o tipo de serviço.');
    }

    final inicio = montarAgendamentoInicio();

    if (inicio == null) {
      return _erro('Escolha a data e o horário de início.');
    }

    final fim = montarAgendamentoFim();

    if (fim != null && fim.isBefore(inicio)) {
      return _erro('O horário de término precisa ser depois do início.');
    }

    if (tecnicoSelecionado == null || tecnicoSelecionado!.isEmpty) {
      return _erro('Escolha o técnico responsável.');
    }

    errorMessage = null;

    notifyListeners();

    return true;
  }

  // =========================================================
  // MONTAR MODELO
  // =========================================================

  CadastroOsModel montarModelo() {
    return CadastroOsModel(
      os: osController.text,
      seguradora: seguradoraController.text,
      cliente: clienteController.text,
      servico: servicoController.text.isEmpty ? null : servicoController.text,
      tipoServico: tipoServico,
      cep: cepController.text,
      cidade: cidadeController.text,
      rua: ruaController.text,
      numero: numeroController.text,
      complemento: complementoController.text.isEmpty
          ? null
          : complementoController.text,
      agendamentoInicio: montarAgendamentoInicio(),
      agendamentoFim: montarAgendamentoFim(),
      tecnico: tecnicoSelecionado,
      informacoesAdicionais: infoAdicionaisController.text.isEmpty
          ? null
          : infoAdicionaisController.text,
      valorMaoObra: parseDecimal(valorMaoObraController.text),
      valorDeslocamentoKm: parseDecimal(valorDeslocamentoController.text),
      valorPecas: parseDecimal(valorPecasController.text),
    );
  }

  // =========================================================
  // MENSAGENS DE ERRO EM PORTUGUÊS CLARO
  // =========================================================

  String _mensagemDeErro(Object e) {
    if (e is TimeoutException) {
      return 'A conexão está lenta e a OS não foi confirmada. '
          'Confira na lista antes de tentar de novo, para não duplicar.';
    }

    if (e is PostgrestException) {
      // Regras da empresa (limite por dia, expediente, técnico desligado...)
      // já vêm escritas em português pelo banco.
      if (e.code == 'P0001' && e.message.trim().isNotEmpty) {
        return e.message.trim();
      }

      if (e.code == '42501') {
        return 'Sua empresa está sem acesso ativo e não pode criar novas OS. '
            'Regularize a assinatura em Planos.';
      }

      if (e.code == '23505') {
        return 'Já existe uma OS com esse número. Confira o número digitado.';
      }

      if (e.code == '23503') {
        return 'O técnico escolhido não foi encontrado. '
            'Atualize a tela e escolha de novo.';
      }
    }

    final texto = e.toString().toLowerCase();

    if (texto.contains('socket') ||
        texto.contains('failed host lookup') ||
        texto.contains('clientexception')) {
      return 'Sem conexão com a internet. Verifique e tente de novo.';
    }

    return 'Não foi possível criar a OS. Tente de novo e, se continuar, '
        'avise o suporte.';
  }

  // =========================================================
  // ENVIAR OS (uma única chamada ao banco)
  // =========================================================

  Future<bool> enviar(GlobalKey<FormState> formKey) async {
    if (!validarFormulario(formKey)) {
      return false;
    }

    isLoading = true;

    errorMessage = null;

    notifyListeners();

    final cronometro = Stopwatch()..start();

    try {
      if (_client.auth.currentUser == null) {
        throw Exception('Usuário não autenticado');
      }

      final tecnico = tecnicos.firstWhere(
        (t) => t['nome'] == tecnicoSelecionado,
        orElse: () => {},
      );

      final tecnicoId = tecnico['id'];

      if (tecnicoId == null) {
        errorMessage = 'Escolha o técnico responsável.';

        isLoading = false;

        notifyListeners();

        return false;
      }

      final dataRota = dataAgendamento!;

      final numeroOs = osController.text.trim();

      final dados = {
        'numero_os': osController.text.trim(),
        'nome_segurado': clienteController.text.trim(),
        'telefone': telefoneController.text.trim(),
        'seguradora': seguradoraController.text.trim(),
        'descricao_servico': servicoController.text.trim(),
        'tipo_servico': tipoServico,
        'cep': cepController.text.trim(),
        'estado': estadoController.text.trim(),
        'cidade': cidadeController.text.trim(),
        'bairro': bairroController.text.trim(),
        'rua': ruaController.text.trim(),
        'numero': numeroController.text.trim(),
        'complemento': complementoController.text.trim(),
        'tecnico_id': tecnicoId.toString(),
        'informacoes_adicionais': infoAdicionaisController.text.trim(),
        'valor_mao_obra': parseDecimal(valorMaoObraController.text),
        'valor_deslocamento': parseDecimal(valorDeslocamentoController.text),
        'valor_pecas': parseDecimal(valorPecasController.text),
        'equipamento': equipamentoController.text.trim(),
        'marca': marcaController.text.trim(),
        'modelo': modeloController.text.trim(),
        'prioridade': _prioridadeBanco,
        if (temPonto) 'latitude_local': latitude,
        if (temPonto) 'longitude_local': longitude,
        'janela_inicio_agendada': _converterParaUTC(montarAgendamentoInicio()),
        'janela_fim_agendada': _converterParaUTC(montarAgendamentoFim()),
        // Data local escolhida (sem fuso), usada na rota do técnico.
        'data_rota':
            '${dataRota.year.toString().padLeft(4, '0')}-'
            '${dataRota.month.toString().padLeft(2, '0')}-'
            '${dataRota.day.toString().padLeft(2, '0')}',
      };

      // Cliente + OS + rota, tudo numa chamada só (veja 34_criar_os_rapido.sql).
      final resposta = await _client
          .rpc('criar_os_completa', params: {'p': dados})
          .timeout(const Duration(seconds: 25));

      final resultado = Map<String, dynamic>.from(resposta as Map);

      final osId = resultado['os_id'] as int;

      ultimaOsId = osId;

      final clienteId = resultado['cliente_id']?.toString();

      final temCoordenadas = resultado['tem_coordenadas'] == true;

      ultimaOsJaLocalizada = temCoordenadas;

      debugPrint(
        'OS $osId criada em ${cronometro.elapsedMilliseconds} ms.',
      );

      // As coordenadas são buscadas depois, sem segurar o cadastro.
      if (!temCoordenadas) {
        unawaited(
          _completarGeolocalizacao(
            osId: osId,
            numeroOs: numeroOs,
            clienteId: clienteId,
            rua: ruaController.text.trim(),
            numero: numeroController.text.trim(),
            bairro: bairroController.text.trim(),
            cidade: cidadeController.text.trim(),
            estado: estadoController.text.trim(),
            cep: cepController.text.trim(),
          ),
        );
      }

      isLoading = false;

      notifyListeners();

      return true;
    } catch (e) {
      debugPrint('ERRO AO CRIAR OS: $e');

      isLoading = false;

      errorMessage = _mensagemDeErro(e);

      notifyListeners();

      return false;
    }
  }

  // =========================================================
  // COMPLETAR GEOLOCALIZAÇÃO EM SEGUNDO PLANO
  // =========================================================
  //
  // A OS já foi salva. Esta etapa não bloqueia o cadastro: busca as
  // coordenadas e grava no cliente e na OS (uma vez só, em paralelo).
  //

  Future<void> _completarGeolocalizacao({
    required int osId,
    required String numeroOs,
    String? clienteId,
    required String rua,
    required String numero,
    required String bairro,
    required String cidade,
    required String estado,
    required String cep,
  }) async {
    try {
      final resultado = await LocationService().obterCoordenadas(
        rua: rua,
        numero: numero,
        bairro: bairro,
        cidade: cidade,
        estado: estado,
        cep: cep,
      );

      if (resultado == null) {
        debugPrint(
          'GEOLOCALIZAÇÃO: não foi possível localizar o endereço da OS $osId.',
        );

        aoLocalizarEndereco?.call(
          'Não foi possível localizar o endereço da OS $numeroOs. Confira rua, '
          'número e CEP: sem localização, ela não entra no cálculo da rota.',
          true,
        );

        return;
      }

      final coordenadas = {
        'latitude_local': resultado.latitude,
        'longitude_local': resultado.longitude,
      };

      await Future.wait<dynamic>([
        if (clienteId != null && clienteId.isNotEmpty)
          _client.from('clientes').update(coordenadas).eq('id', clienteId),
        _client.from('ordens_servico').update(coordenadas).eq('id', osId),
      ]);

      debugPrint('GEOLOCALIZAÇÃO: coordenadas salvas na OS $osId.');

      if (resultado.exato) {
        aoLocalizarEndereco?.call(
          'Endereço da OS $numeroOs localizado e salvo no sistema.',
          false,
        );
      } else {
        aoLocalizarEndereco?.call(
          'Endereço da OS $numeroOs salvo, mas só até a rua (aproximado). '
          'Confira o número se precisar de mais precisão.',
          true,
        );
      }
    } catch (e, stackTrace) {
      debugPrint('ERRO AO COMPLETAR GEOLOCALIZAÇÃO DA OS $osId: $e');
      debugPrintStack(stackTrace: stackTrace);

      aoLocalizarEndereco?.call(
        'Não foi possível salvar a localização da OS $numeroOs. Tente editar '
        'o endereço da OS para localizar de novo.',
        true,
      );
    }
  }

  // =========================================================
  // LIMPAR FORMULÁRIO
  // =========================================================

  void limpar() {
    osController.clear();

    seguradoraController.clear();

    clienteController.clear();

    telefoneController.clear();

    servicoController.clear();

    cepController.clear();

    estadoController.clear();

    cidadeController.clear();

    bairroController.clear();

    ruaController.clear();

    numeroController.clear();

    complementoController.clear();

    infoAdicionaisController.clear();

    valorMaoObraController.clear();

    valorDeslocamentoController.clear();

    valorPecasController.clear();

    equipamentoController.clear();

    marcaController.clear();

    modeloController.clear();

    prioridade = 'Média';

    latitude = null;

    longitude = null;

    pontoExato = false;

    pontoAjustadoManual = false;

    buscandoPonto = false;

    avisoPonto = null;

    _buscaPontoId++;

    _esperaPonto?.cancel();

    _tipoServico = null;

    servicoCatalogo = null;

    _ultimoCepBuscado = null;

    dataAgendamento = null;

    horaInicio = null;

    horaFim = null;

    tecnicoSelecionado = null;

    errorMessage = null;

    isLoading = false;

    notifyListeners();

    _prepararNumero();
  }

  // =========================================================
  // DISPOSE
  // =========================================================

  @override
  void dispose() {
    _descartado = true;
    _esperaPonto?.cancel();

    equipamentoController.dispose();

    marcaController.dispose();

    modeloController.dispose();

    osController.dispose();

    seguradoraController.dispose();

    clienteController.dispose();

    telefoneController.dispose();

    servicoController.dispose();

    cepController.dispose();

    estadoController.dispose();

    cidadeController.dispose();

    bairroController.dispose();

    ruaController.dispose();

    numeroController.dispose();

    complementoController.dispose();

    infoAdicionaisController.dispose();

    valorMaoObraController.dispose();

    valorDeslocamentoController.dispose();

    valorPecasController.dispose();

    super.dispose();
  }
}
