
import '../diagnosticos/diagnostico_nao_liga.dart';
import '../diagnosticos/diagnosticos_secundarios_bwl11.dart';
import '../../../../modelos/fluxo_diagnostico.dart';

class DiagnosticosBwl11 {
  static List<FluxoDiagnostico> get todos => [
        DiagnosticoNaoLigaBwl11.criar(),

        // Diagnósticos já existentes
        DiagnosticosSecundariosBwl11.naoLava(),
        DiagnosticosSecundariosBwl11.residuoSabao(),
        DiagnosticosSecundariosBwl11.naoSoltaAgua(),
        DiagnosticosSecundariosBwl11.naoEntraAgua(),
        DiagnosticosSecundariosBwl11.entrandoAguaDireto(),
        DiagnosticosSecundariosBwl11.aquecimentoPainel(),
        DiagnosticosSecundariosBwl11.agitaEPara(),
        DiagnosticosSecundariosBwl11.agitacaoLenta(),
        DiagnosticosSecundariosBwl11.naoAgita(),
        DiagnosticosSecundariosBwl11.barulhoTrepidacao(),
        DiagnosticosSecundariosBwl11.manchasRoupas(),

        // Novos diagnósticos
        DiagnosticosSecundariosBwl11.naoIniciaCiclo(),
        DiagnosticosSecundariosBwl11.abasteceLentamente(),
        DiagnosticosSecundariosBwl11.naoCentrifuga(),
        DiagnosticosSecundariosBwl11.vazamentoAgua(),
        DiagnosticosSecundariosBwl11.naoCompletaCiclo(),
        DiagnosticosSecundariosBwl11.outrosDefeitos(),
        DiagnosticosSecundariosBwl11.codigoErro(),
      ];

  static FluxoDiagnostico? buscarPorId(String id) {
    for (final diagnostico in todos) {
      if (diagnostico.id == id) {
        return diagnostico;
      }
    }

    return null;
  }
}
