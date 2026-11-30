
class ErroBwl11 {
  final String codigo;
  final String indicacao;
  final String verificacao;
  final String observacao;

  const ErroBwl11({
    required this.codigo,
    required this.indicacao,
    required this.verificacao,
    required this.observacao,
  });
}

class ErrosBwl11 {
  static const List<ErroBwl11> todos = [
    ErroBwl11(
      codigo: 'Erro 1',
      indicacao: 'Tensão invertida ou alimentação incompatível.',
      verificacao:
          'Conferir a tensão nominal da lavadora e a tensão da rede elétrica.',
      observacao:
          'Verificar se o produto está conectado à alimentação elétrica correta.',
    ),
    ErroBwl11(
      codigo: 'Erro 2',
      indicacao: 'Baixa pressão de água.',
      verificacao:
          'Conferir o abastecimento, a pressão da água e o tempo de enchimento.',
      observacao:
          'O manual relaciona essa ocorrência à demora superior a 60 minutos para atingir o nível de água.',
    ),
  ];

  static ErroBwl11? buscar(String codigo) {
    for (final erro in todos) {
      if (erro.codigo.toLowerCase() == codigo.toLowerCase()) {
        return erro;
      }
    }

    return null;
  }
}
