import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../controle/cadastro_empresa_controller.dart';

// =========================================================
// UTILITÁRIOS INTERNOS
// =========================================================

String _somenteDigitos(String texto) {
  return texto.replaceAll(RegExp(r'[^0-9]'), '');
}

String _aplicarMascara(String digitos, String mascara) {
  final buffer = StringBuffer();
  var indice = 0;

  for (var i = 0; i < mascara.length && indice < digitos.length; i++) {
    if (mascara[i] == '#') {
      buffer.write(digitos[indice]);
      indice++;
    } else {
      buffer.write(mascara[i]);
    }
  }

  return buffer.toString();
}

bool _cpfValido(String d) {
  if (d.length != 11 || RegExp(r'^(\d)\1{10}$').hasMatch(d)) return false;

  int digito(int tamanho) {
    var soma = 0;

    for (var i = 0; i < tamanho; i++) {
      soma += int.parse(d[i]) * (tamanho + 1 - i);
    }

    final resto = (soma * 10) % 11;

    return resto == 10 ? 0 : resto;
  }

  return digito(9) == int.parse(d[9]) && digito(10) == int.parse(d[10]);
}

bool _cnpjValido(String d) {
  if (d.length != 14 || RegExp(r'^(\d)\1{13}$').hasMatch(d)) return false;

  int digito(int tamanho) {
    final pesos = tamanho == 12
        ? [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]
        : [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2];

    var soma = 0;

    for (var i = 0; i < tamanho; i++) {
      soma += int.parse(d[i]) * pesos[i];
    }

    final resto = soma % 11;

    return resto < 2 ? 0 : 11 - resto;
  }

  return digito(12) == int.parse(d[12]) && digito(13) == int.parse(d[13]);
}

const Set<String> _estados = {
  'AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO', 'MA', 'MT', 'MS',
  'MG', 'PA', 'PB', 'PR', 'PE', 'PI', 'RJ', 'RN', 'RS', 'RO', 'RR', 'SC',
  'SP', 'SE', 'TO',
};

// =========================================================
// MÁSCARAS DE DIGITAÇÃO
// =========================================================

/// CPF (até 11 dígitos) ou CNPJ (até 14), conforme a digitação.
class CadastroMascaraDocumento extends TextInputFormatter {
  const CadastroMascaraDocumento();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    var digitos = _somenteDigitos(novo.text);

    if (digitos.length > 14) digitos = digitos.substring(0, 14);

    final texto = _aplicarMascara(
      digitos,
      digitos.length <= 11 ? '###.###.###-##' : '##.###.###/####-##',
    );

    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}

class CadastroMascaraTelefone extends TextInputFormatter {
  const CadastroMascaraTelefone();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    var digitos = _somenteDigitos(novo.text);

    if (digitos.length > 11) digitos = digitos.substring(0, 11);

    final texto = _aplicarMascara(
      digitos,
      digitos.length <= 10 ? '(##) ####-####' : '(##) #####-####',
    );

    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}

class CadastroMascaraCep extends TextInputFormatter {
  const CadastroMascaraCep();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    var digitos = _somenteDigitos(novo.text);

    if (digitos.length > 8) digitos = digitos.substring(0, 8);

    final texto = _aplicarMascara(digitos, '#####-###');

    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}

class CadastroMaiusculas extends TextInputFormatter {
  const CadastroMaiusculas();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    return novo.copyWith(text: novo.text.toUpperCase());
  }
}

// =========================================================
// VALIDAÇÕES (cada uma devolve a mensagem de erro ou null)
// =========================================================

class ValidadoresCadastro {
  const ValidadoresCadastro._();

  static String? obrigatorio(String? valor) {
    return (valor ?? '').trim().isEmpty ? 'Campo obrigatório' : null;
  }

  static String? documento(String? valor) {
    final texto = (valor ?? '').trim();

    if (texto.isEmpty) return 'Informe o CNPJ ou CPF';

    final d = _somenteDigitos(texto);

    if (d.length == 11) return _cpfValido(d) ? null : 'CPF inválido';
    if (d.length == 14) return _cnpjValido(d) ? null : 'CNPJ inválido';

    return 'Informe um CNPJ (14 dígitos) ou CPF (11 dígitos)';
  }

  static String? email(String? valor) {
    final texto = (valor ?? '').trim();

    if (texto.isEmpty) return 'Informe o e-mail';

    final valido = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(texto);

    return valido ? null : 'E-mail inválido';
  }

  static String? telefone(String? valor, {bool obrigatorio = true}) {
    final texto = (valor ?? '').trim();

    if (texto.isEmpty) return obrigatorio ? 'Informe o telefone' : null;

    final tamanho = _somenteDigitos(texto).length;

    return (tamanho == 10 || tamanho == 11) ? null : 'Informe DDD e número';
  }

  static String? cep(String? valor) {
    final texto = (valor ?? '').trim();

    if (texto.isEmpty) return 'Informe o CEP';

    return _somenteDigitos(texto).length == 8 ? null : 'CEP inválido';
  }

  static String? uf(String? valor) {
    final texto = (valor ?? '').trim().toUpperCase();

    if (texto.isEmpty) return 'Informe a UF';

    return _estados.contains(texto) ? null : 'UF inválida';
  }

  static String? senha(String? valor) {
    final texto = valor ?? '';

    if (texto.isEmpty) return 'Crie uma senha';
    if (texto.length < 8) return 'Use no mínimo 8 caracteres';

    final temLetra = RegExp(r'[A-Za-z]').hasMatch(texto);
    final temNumero = RegExp(r'[0-9]').hasMatch(texto);

    return (temLetra && temNumero) ? null : 'Use letras e números';
  }

  static String? confirmarSenha(String? valor, String senha) {
    if ((valor ?? '').isEmpty) return 'Repita a senha';

    return valor == senha ? null : 'As senhas não conferem';
  }
}

// =========================================================
// VERIFICAÇÃO DO FORMULÁRIO INTEIRO
// =========================================================

class VerificacaoCadastro {
  /// 'empresa', 'endereco' ou 'responsavel'
  final String secao;
  final String campo;
  final bool obrigatorio;
  final String? erro;

  const VerificacaoCadastro({
    required this.secao,
    required this.campo,
    required this.obrigatorio,
    required this.erro,
  });
}

class CadastroEmpresaValidacao {
  const CadastroEmpresaValidacao._();

  /// Todos os campos de texto do cadastro (para ouvir mudanças).
  static List<TextEditingController> controllers(
    CadastroEmpresaController c,
  ) {
    return [
      c.razaoSocialController,
      c.nomeFantasiaController,
      c.cnpjController,
      c.telefoneController,
      c.whatsappController,
      c.cepController,
      c.estadoController,
      c.cidadeController,
      c.bairroController,
      c.ruaController,
      c.numeroController,
      c.complementoController,
      c.nomeResponsavelController,
      c.emailController,
      c.telefoneResponsavelController,
      c.senhaController,
      c.confirmarSenhaController,
      c.assinaturaController,
    ];
  }

  static List<VerificacaoCadastro> verificacoes(CadastroEmpresaController c) {
    VerificacaoCadastro v(
      String secao,
      String campo,
      String? erro, {
      bool obrigatorio = true,
    }) {
      return VerificacaoCadastro(
        secao: secao,
        campo: campo,
        obrigatorio: obrigatorio,
        erro: erro,
      );
    }

    return [
      v(
        'empresa',
        'Razão social',
        ValidadoresCadastro.obrigatorio(c.razaoSocialController.text),
      ),
      v(
        'empresa',
        'CNPJ ou CPF',
        ValidadoresCadastro.documento(c.cnpjController.text),
      ),
      v(
        'empresa',
        'Telefone da empresa',
        ValidadoresCadastro.telefone(c.telefoneController.text),
      ),
      v(
        'empresa',
        'WhatsApp',
        ValidadoresCadastro.telefone(
          c.whatsappController.text,
          obrigatorio: false,
        ),
        obrigatorio: false,
      ),
      v('endereco', 'CEP', ValidadoresCadastro.cep(c.cepController.text)),
      v('endereco', 'UF', ValidadoresCadastro.uf(c.estadoController.text)),
      v(
        'endereco',
        'Cidade',
        ValidadoresCadastro.obrigatorio(c.cidadeController.text),
      ),
      v(
        'endereco',
        'Bairro',
        ValidadoresCadastro.obrigatorio(c.bairroController.text),
      ),
      v(
        'endereco',
        'Rua',
        ValidadoresCadastro.obrigatorio(c.ruaController.text),
      ),
      v(
        'endereco',
        'Número',
        ValidadoresCadastro.obrigatorio(c.numeroController.text),
      ),
      v(
        'responsavel',
        'Nome do responsável',
        ValidadoresCadastro.obrigatorio(c.nomeResponsavelController.text),
      ),
      v(
        'responsavel',
        'E-mail',
        ValidadoresCadastro.email(c.emailController.text),
      ),
      v(
        'responsavel',
        'Telefone do responsável',
        ValidadoresCadastro.telefone(
          c.telefoneResponsavelController.text,
          obrigatorio: false,
        ),
        obrigatorio: false,
      ),
      v(
        'responsavel',
        'Senha',
        ValidadoresCadastro.senha(c.senhaController.text),
      ),
      v(
        'responsavel',
        'Confirmação da senha',
        ValidadoresCadastro.confirmarSenha(
          c.confirmarSenhaController.text,
          c.senhaController.text,
        ),
      ),
      v('contrato', 'Aceite do contrato', c.erroAceiteContrato),
      v('contrato', 'Assinatura do contrato', c.erroAssinatura),
    ];
  }

  /// Primeira mensagem de erro, ou null se o formulário está válido.
  /// Use no botão "Criar conta" antes de enviar.
  static String? primeiroErro(CadastroEmpresaController c) {
    for (final item in verificacoes(c)) {
      if (item.erro != null) return '${item.campo}: ${item.erro}';
    }

    return null;
  }

  /// Nomes dos campos obrigatórios que ainda não estão corretos.
  static List<String> camposPendentes(CadastroEmpresaController c) {
    return [
      for (final item in verificacoes(c))
        if (item.obrigatorio && item.erro != null) item.campo,
    ];
  }
}

// =========================================================
// COMPONENTES VISUAIS
// =========================================================

/// Cartão de uma seção do cadastro (mesmo visual dos cartões atuais).
class CartaoSecaoCadastro extends StatelessWidget {
  final String titulo;
  final String? subtitulo;
  final IconData icone;
  final Widget child;

  const CartaoSecaoCadastro({
    super.key,
    required this.titulo,
    required this.icone,
    required this.child,
    this.subtitulo,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppCores.glass,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppCores.bordaEscura),
        boxShadow: AppCores.sombraCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppCores.primaria.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icone, color: AppCores.primaria, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: const TextStyle(
                        color: AppCores.textoPrincipal,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (subtitulo != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitulo!,
                        style: const TextStyle(
                          color: AppCores.textoSecundario,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          child,
        ],
      ),
    );
  }
}

/// Linha de campos: colunas no desktop, empilhados no celular.
class LinhaCampos extends StatelessWidget {
  final List<Widget> filhos;
  final List<int> flex;

  const LinhaCampos({super.key, required this.filhos, this.flex = const []});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          final visiveis = filhos.where((f) => f is! SizedBox).toList();

          return Column(
            children: [
              for (final filho in visiveis)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: SizedBox(width: double.infinity, child: filho),
                ),
            ],
          );
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < filhos.length; i++) ...[
                if (i > 0) const SizedBox(width: 16),
                Expanded(
                  flex: i < flex.length ? flex[i] : 1,
                  child: filhos[i],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

InputDecoration decoracaoCadastro(String hint) {
  OutlineInputBorder borda(Color cor, [double largura = 1]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: cor, width: largura),
    );
  }

  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: AppCores.textoCinza),
    filled: true,
    fillColor: AppCores.superficie,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    enabledBorder: borda(AppCores.bordaEscura),
    focusedBorder: borda(AppCores.primaria, 1.5),
    errorBorder: borda(Colors.redAccent),
    focusedErrorBorder: borda(Colors.redAccent, 1.5),
    errorStyle: const TextStyle(fontSize: 11),
  );
}

Widget _rotuloCampo(String label, bool obrigatorio) {
  return Text.rich(
    TextSpan(
      text: label,
      style: const TextStyle(color: AppCores.textoSecundario, fontSize: 13),
      children: [
        if (obrigatorio)
          const TextSpan(
            text: ' *',
            style: TextStyle(color: AppCores.primaria),
          ),
      ],
    ),
  );
}

/// Campo de texto padrão do cadastro. Mostra o erro assim que a pessoa
/// mexe no campo e sai dele.
class CampoCadastro extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final bool obrigatorio;
  final TextInputType? teclado;
  final List<TextInputFormatter>? formatadores;
  final String? Function(String?)? validador;
  final TextCapitalization capitalizacao;
  final Iterable<String>? dicasAutofill;
  final TextInputAction acao;

  const CampoCadastro({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.obrigatorio = false,
    this.teclado,
    this.formatadores,
    this.validador,
    this.capitalizacao = TextCapitalization.none,
    this.dicasAutofill,
    this.acao = TextInputAction.next,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _rotuloCampo(label, obrigatorio),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          keyboardType: teclado,
          inputFormatters: formatadores,
          textCapitalization: capitalizacao,
          textInputAction: acao,
          autofillHints: dicasAutofill,
          validator: validador,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          cursorColor: AppCores.primaria,
          style: const TextStyle(color: AppCores.textoPrincipal),
          decoration: decoracaoCadastro(hint),
        ),
      ],
    );
  }
}

/// Campo de senha com botão de mostrar e ocultar.
class CampoSenhaCadastro extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final String? Function(String?)? validador;
  final Iterable<String>? dicasAutofill;
  final TextInputAction acao;

  const CampoSenhaCadastro({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.validador,
    this.dicasAutofill,
    this.acao = TextInputAction.next,
  });

  @override
  State<CampoSenhaCadastro> createState() => _CampoSenhaCadastroState();
}

class _CampoSenhaCadastroState extends State<CampoSenhaCadastro> {
  bool _visivel = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _rotuloCampo(widget.label, true),
        const SizedBox(height: 6),
        TextFormField(
          controller: widget.controller,
          obscureText: !_visivel,
          textInputAction: widget.acao,
          autofillHints: widget.dicasAutofill,
          validator: widget.validador,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          autocorrect: false,
          enableSuggestions: false,
          cursorColor: AppCores.primaria,
          style: const TextStyle(color: AppCores.textoPrincipal),
          decoration: decoracaoCadastro(widget.hint).copyWith(
            suffixIcon: IconButton(
              tooltip: _visivel ? 'Ocultar senha' : 'Mostrar senha',
              onPressed: () => setState(() => _visivel = !_visivel),
              icon: Icon(
                _visivel
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
                color: AppCores.textoSecundario,
              ),
            ),
          ),
        ),
      ],
    );
  }
}