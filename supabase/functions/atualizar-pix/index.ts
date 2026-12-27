// Busca (ou busca de novo) o QR Code Pix da cobrança em aberto da empresa
// de quem está logado, para o app mostrar o Pix sem sair do sistema.
//
// Publicar com:  npx supabase functions deploy atualizar-pix --no-verify-jwt

import { asaas, ErroAsaas } from "../_shared/asaas.ts";
import {
  clienteAdmin,
  corsHeaders,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from "../_shared/comum.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return resposta({ erro: "Método não permitido." }, 405);
  }

  try {
    const usuario = await usuarioAutenticado(req);
    const db = clienteAdmin();

    const { data: perfil } = await db
      .from("perfis")
      .select("empresa_id")
      .or(`id.eq.${usuario.id},user_id.eq.${usuario.id}`)
      .limit(1)
      .maybeSingle();

    const empresaId = perfil?.empresa_id as string | undefined;

    if (!empresaId) {
      throw new ErroNegocio(403, "Nenhuma empresa vinculada a este usuário.");
    }

    const { data: cobranca } = await db
      .from("pagamentos_assinatura")
      .select("gateway_pagamento_id")
      .eq("empresa_id", empresaId)
      .eq("metodo", "PIX")
      .in("status", ["pendente", "vencido"])
      .order("criado_em", { ascending: false })
      .limit(1)
      .maybeSingle();

    if (!cobranca?.gateway_pagamento_id) {
      throw new ErroNegocio(404, "Nenhuma cobrança Pix em aberto.", "sem_cobranca");
    }

    const qr = await asaas.qrCodePix(cobranca.gateway_pagamento_id);

    await db
      .from("pagamentos_assinatura")
      .update({
        pix_copia_cola: qr.payload,
        pix_qr_base64: qr.encodedImage,
        pix_expira_em: qr.expirationDate ?? null,
      })
      .eq("gateway", "asaas")
      .eq("gateway_pagamento_id", cobranca.gateway_pagamento_id);

    return resposta({
      ok: true,
      pix: {
        copia_cola: qr.payload,
        qr_base64: qr.encodedImage,
        expira_em: qr.expirationDate ?? null,
      },
    });
  } catch (e) {
    if (e instanceof ErroNegocio) {
      return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    }

    if (e instanceof ErroAsaas) {
      console.error("ASAAS pix", e.status, JSON.stringify(e.detalhes));

      return resposta(
        { erro: `Asaas: ${e.message}`, codigo: "gateway" },
        502,
      );
    }

    console.error("atualizar-pix:", e);

    if (e instanceof Error && e.message.includes("ASAAS_")) {
      return resposta({ erro: e.message, codigo: "config" }, 500);
    }

    return resposta({ erro: "Erro inesperado.", codigo: "interno" }, 500);
  }
});