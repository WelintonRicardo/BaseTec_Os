# BaseTec OS — Pendências registradas

Atualizado em 14/12/2026.

## Passo 3 (configurações que ainda não mandam no app) — PARCIAL

### Já feito
- Alertas e resumo diário por e-mail para o gestor (`processar-notificacoes`, scripts 19 e 19b)
- Regras de conclusão da OS no celular do técnico (fotos, assinatura, descrição)
- Máximo de OS por dia por técnico (trava no banco)

### AINDA NÃO FEITO (voltar depois)
1. **Mensagens para o cliente final** (e-mail e WhatsApp): lembrete antes da visita, técnico a caminho, OS concluída, pós-serviço, garantia, revisão.
   - Falta guardar **e-mail e telefone do cliente** na OS (coluna + campo no cadastro e na edição).
   - WhatsApp exige provedor oficial (API do WhatsApp Business) e modelos aprovados.
2. **Status personalizados** (Configurações > Operação): o app ainda usa os status fixos em vários lugares.
3. **Prazos e tempo por serviço**: preencher sozinho o fim do agendamento e o prazo.

## Passo 4 (cobrança) — escrito, aguardando teste real
- Rodar `18_cobranca_completa.sql`, publicar as 4 funções e configurar `RESEND_API_KEY` e `EMAIL_REMETENTE`.
- Testar com o Asaas em modo teste: upgrade, downgrade, cancelamento, bloqueio e recibo.
- Nota fiscal de serviço (Asaas) não foi feita.

## Passo 2 (segurança) — pendente
- Rodar `17_correcoes_auditoria.sql` e repetir `15` e `15b`.
- Buckets públicos (`execucoes-os`, `os_fotos`, `os_pdfs`, `cliente-ausente`): tornar privados com link temporário (muda o código do app).
- Remover do código o provedor Google Maps e a chave (a chave já foi desativada no Google Cloud; excluir de vez).
- Voltar os preços reais dos planos antes de produção (linhas comentadas no `16_protecoes.sql`).

## Outros itens antigos
- Fluxo de "esqueci a senha"; termos de uso e privacidade (LGPD).
- `dart fix --apply` (withOpacity) e trocar `print` por log.
- Imagens em `SemInversao` no modo claro.
- Checklist inteligente (máquina de lavar) sem o cartão de peças; administrador não vê `os_pecas`.
- Deploy no Firebase Hosting.

## Rotas, GPS e regras extras (14/12/2026)
Feito (rodar `20_regras_extras.sql` e `flutter analyze`): velocidade média, margem de trânsito, tempo padrão, intervalo entre OS, retorno, ordenação por horário, expediente por dia, precisão e checkpoint do GPS, exigir deslocamento antes da execução; técnico cancelar/editar valores e OS fora do expediente (no banco).

Ainda NÃO ligado:
- Raio de chegada e encerrar ao chegar
- Valor por km (cálculo automático do deslocamento)
- Rastreamento desligável e exigir GPS ligado
- Alerta de deslocamento longo
- Ponto de partida na base da empresa
- Ordenação por prioridade
- Plano de evolução da função de rota (ver conversa: tempo e dinheiro economizados)
