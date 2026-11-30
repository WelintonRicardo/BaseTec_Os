
import '../models/cliente_model.dart';
import '../repository/cliente_repository.dart';

class ClienteSyncRule {
  final ClienteRepository repository;

  ClienteSyncRule(this.repository);

  Future<ClienteModel> sincronizar(ClienteModel novoCliente) async {
    final existente = await repository.buscarPorNome(
      empresaId: novoCliente.empresaId,
      nome: novoCliente.nome,
    );

    // Cliente novo.
    if (existente == null) {
      return repository.inserir(novoCliente);
    }

    // Preserva coordenadas existentes quando o novo cadastro
    // não possui latitude ou longitude.
    final clienteAtualizado = ClienteModel(
      id: existente.id,
      empresaId: novoCliente.empresaId,
      nome: novoCliente.nome,
      telefone: novoCliente.telefone,
      cep: novoCliente.cep,
      estado: novoCliente.estado,
      cidade: novoCliente.cidade,
      bairro: novoCliente.bairro,
      rua: novoCliente.rua,
      numero: novoCliente.numero,
      complemento: novoCliente.complemento,
      latitude: novoCliente.latitude ?? existente.latitude,
      longitude: novoCliente.longitude ?? existente.longitude,
    );

    final houveAlteracao =
        existente.telefone != clienteAtualizado.telefone ||
        existente.cep != clienteAtualizado.cep ||
        existente.estado != clienteAtualizado.estado ||
        existente.cidade != clienteAtualizado.cidade ||
        existente.bairro != clienteAtualizado.bairro ||
        existente.rua != clienteAtualizado.rua ||
        existente.numero != clienteAtualizado.numero ||
        existente.complemento != clienteAtualizado.complemento ||
        existente.latitude != clienteAtualizado.latitude ||
        existente.longitude != clienteAtualizado.longitude;

    if (!houveAlteracao) {
      return existente;
    }

    await repository.atualizar(
      id: existente.id!,
      cliente: clienteAtualizado,
    );

    return clienteAtualizado;
  }
}
