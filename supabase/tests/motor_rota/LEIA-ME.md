# Testes do motor de rotas

O motor (`supabase/functions/_shared/motor_rota.ts`) é um módulo puro:
sem rede, sem banco. Os testes não precisam de nenhuma chave.

Para rodar (precisa de Node 22 ou superior):

    npx tsx --test supabase/tests/motor_rota/motor_rota.test.ts

Se algum dia a regra de roteirização mudar, rode antes de publicar.
