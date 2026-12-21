# Online — etapa 0: skins remotas

Base 3cdc731 + contrato backend e4fe9a7. Branch online-autoritativo; sem push, build ou VPS.

- Relay envia `skin` junto de `m`; clientes antigos/ids desconhecidos usam `padrao`.
- Servidor aceita `?skin=` do motorista na primeira conexao, valida pelo catalogo do modelo, preserva na reconexao e publica no snapshot. O atirador nao troca a skin.
- Remotos usam cena propria/textura/bocas/escapes da skin e cores de tracer/explosao. O perfil local nao contamina os outros carros. Mudanca de modelo/skin no relay recria o visual.
- Sirene permanece local: o relay ainda nao transmite acelerador/nitro. Os tiros/impactos em rede pertencem a etapa 1; esta etapa prepara a identidade dos efeitos.

Validacao Godot 4.6.1 headless: skins_rede, skins, menu, colisoes com --fixed-fps 60; rede --local e servidor (WebSocket real local, dois clientes): todos FIM falhas=0 e saida 0. Servidor terminou sem ERROR e sem tokens no log. Skins/menu ainda exibem os avisos de recursos/callbacks ja conhecidos; nao sao logs totalmente limpos.

Teste do dono: apos integrar o commit Godot e e4fe9a7, entrar com dois clientes, equipar Night City/POLICE/URUTU ou textura Buggy e conferir o outro carro. Reiniciar conexao deve preservar a skin. Sem iPhone real/captura visual nesta entrega.

VPS: nenhuma acao executada. Para o relay validar formato, publicar o backend e4fe9a7 pelo fluxo normal; o relay antigo opaco ja encaminha o campo. Servidor de partida continua opcional/desligado, nao habilitar como combate completo nesta etapa.
