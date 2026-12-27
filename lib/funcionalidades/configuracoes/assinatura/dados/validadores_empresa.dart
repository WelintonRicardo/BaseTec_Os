import 'package:flutter/services.dart';

// =========================================================
// UTILITÁRIOS
// =========================================================

String somenteDigitos(String texto) {
  return texto.replaceAll(RegExp(r'[^0-9]'), '');
}

/// Aplica uma máscara usando '#' para cada dígito.
/// Exemplo: aplicarMascara('12345678', '#####-###') -> '12345-678'
String aplicarMascara(String digitos, String mascara) {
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

const String mascaraCnpj = '##.###.###/####-##';
const String mascaraCpf = '###.###.###-##';
const String mascaraCep = '#####-###';

String formatarDocumento(String valor, String tipo) {
  final digitos = somenteDigitos(valor);

  return aplicarMascara(digitos, tipo == 'cpf' ? mascaraCpf : mascaraCnpj);
}

String formatarTelefone(String valor) {
  final digitos = somenteDigitos(valor);

  return aplicarMascara(
    digitos,
    digitos.length <= 10 ? '(##) ####-####' : '(##) #####-####',
  );
}

String formatarCep(String valor) {
  return aplicarMascara(somenteDigitos(valor), mascaraCep);
}

// =========================================================
// VALIDAÇÕES
// =========================================================

bool cpfValido(String texto) {
  final d = somenteDigitos(texto);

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

bool cnpjValido(String texto) {
  final d = somenteDigitos(texto);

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

bool emailValido(String texto) {
  return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(texto.trim());
}

bool telefoneValido(String texto) {
  final tamanho = somenteDigitos(texto).length;

  return tamanho == 10 || tamanho == 11;
}

bool cepValido(String texto) {
  return somenteDigitos(texto).length == 8;
}

const Set<String> estadosBrasileiros = {
  'AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO', 'MA', 'MT', 'MS',
  'MG', 'PA', 'PB', 'PR', 'PE', 'PI', 'RJ', 'RN', 'RS', 'RO', 'RR', 'SC',
  'SP', 'SE', 'TO',
};

// =========================================================
// FORMATADORES DE DIGITAÇÃO
// =========================================================

class MascaraFormatter extends TextInputFormatter {
  final String mascara;

  const MascaraFormatter(this.mascara);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    final texto = aplicarMascara(somenteDigitos(novo.text), mascara);

    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}

class TelefoneFormatter extends TextInputFormatter {
  const TelefoneFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    final digitos = somenteDigitos(novo.text);
    final limitado = digitos.length > 11 ? digitos.substring(0, 11) : digitos;
    final texto = formatarTelefone(limitado);

    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}

class MaiusculasFormatter extends TextInputFormatter {
  const MaiusculasFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue antigo,
    TextEditingValue novo,
  ) {
    return novo.copyWith(text: novo.text.toUpperCase());
  }
}