# Gera o par de chaves das notificações push (VAPID).
#  - A chave PÚBLICA aparece na tela: cole em lib\compartilhado\alerta\push_config.dart
#    e também no secret VAPID_PUBLIC_KEY do Supabase.
#  - A chave PRIVADA NÃO aparece: vai direto para a área de transferência (Ctrl+V).
#    Cole no secret VAPID_PRIVATE_KEY (Supabase > Edge Functions > Secrets) e depois
#    copie qualquer outra coisa para limpar a área de transferência.
#  NÃO mande a chave privada para ninguém, nem para o chat.

$curva = [System.Security.Cryptography.ECCurve]::NamedCurves.nistP256
$ec = [System.Security.Cryptography.ECDsa]::Create($curva)
$p = $ec.ExportParameters($true)

function EmBase64Url([byte[]]$bytes) {
  [Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}

$publica = [byte[]](@(4) + $p.Q.X + $p.Q.Y)
$chavePublica = EmBase64Url $publica
$chavePrivada = EmBase64Url $p.D

Set-Clipboard -Value $chavePrivada

Write-Host ''
Write-Host 'CHAVE PÚBLICA (pode mostrar):' -ForegroundColor Green
Write-Host $chavePublica
Write-Host ''
Write-Host 'A chave PRIVADA já está copiada na área de transferência.' -ForegroundColor Yellow
Write-Host 'Cole agora em VAPID_PRIVATE_KEY no Supabase (não mostre a ninguém).'
Write-Host ''
