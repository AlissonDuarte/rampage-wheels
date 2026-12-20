# Razor Flames no Godot

A skin usa o GLB otimizado de `7ba82c1`, sem alterar o modelo base, a física, o perfil salvo ou os poderes. O carrossel solicita a cena em segundo plano ao abrir as skins do Razor e mantém a cena carregada depois de usá-la. Se o perfil já inicia equipado ou o toque chega antes da leitura terminar, o primeiro acesso ainda pode esperar. A chamada para equipar, após 12 quadros na aba, levou 2,21 ms em PC e 2,08 ms no perfil móvel simulado. Isso mede a chamada, sem contar a animação e o primeiro quadro renderizado.

## Verificação visual e física

- Garagem e partida em 1280 × 720 e 844 × 390 com controles de toque. O carrossel mostra PADRÃO e RAZOR FLAMES. Há um ícone transparente de 271 × 214.
- Chassi em escala unitária, comprimento de 5,397 m nos dois GLBs. O novo contorno varia com os espinhos e para-lamas. Os quatro pivôs de roda coincidem com os originais. As malhas projetam sombra conforme a configuração anterior, agora com outra silhueta.
- Cápsula de colisão preservada com raio de 1,10 m, comprimento de 5,40 m e centro em (0, 1,10, 0). Centro de massa da física a 0,42 m. Giro de rodas e torre confirmado. Com a torre a 1,2 rad, as bocas locais ficaram em (±0,312, 0,320, −1,300), a cerca de 1–2 cm da frente das malhas.
- Os dois dragões lançam chamas. Quatro escapes usam o turbo azul normal do jogo. Aura, escudo, cortina de fumaça e explosão com 29 destroços apareceram nas capturas. A bolha do escudo deixa parte das rodas e do aerofólio fora, sem mudar a proteção. A pintura lateral é mais simples e os faróis são mais luminosos que na foto.

## Desempenho

Godot 4.6.1 no PC com GTX 1650, renderizador Mobile, 1560 × 720, escala 3D 0,85, MSAA 2×, sombra de 1024, sem sincronização vertical. FPS pelo relógio real. O passo de 60 Hz fixa a simulação. Não houve teste em iPhone 11, teste térmico nem geração de aplicativo assinado.

| Medição | Razor padrão | Razor Flames |
|---|---:|---:|
| Triângulos da malha | 6.415 | 33.122 |
| GLB em bytes | 3.789.072 | 3.996.988 |
| Pacote de dados do preset iOS em bytes | 96.849.832 | 100.414.672 |
| Combate em movimento, FPS médios | 99,48 | 101,59 |
| Chamadas de desenho no fim do combate medido | 655 | 601 |
| Primitivas no último quadro de combate | 2.988.118 | 1.085.802 |
| Memória de vídeo no último quadro em bytes | 511.220.496 | 522.005.120 |
| Mesmo quadro de combate, FPS médios | 165,80 | 140,94 |
| Mesmo quadro, chamadas de desenho | 511 | 511 |
| Mesmo quadro, primitivas | 787.863 | 867.984 |
| Mesmo quadro, tempo médio da GPU em ms | 4,88 | 5,98 |

O pacote cresceu 3.564.840 bytes. A comparação usa `fbd163b` e a integração sobre `7ba82c1`, com a Night City ausente nas duas versões. Os arquivos PCK foram exportados com `--export-pack iOS`.

O teste em movimento mediu 360 quadros de combate com quatro bots por versão. Os efeitos variaram entre as partidas e o último quadro teve 610 e 224 partículas orçadas, respectivamente. A diferença de FPS em movimento não permite concluir que a skin acelera o jogo. A medição de controle pausou a mesma cena com quatro inimigos e alternou só o visual, na ordem padrão, Flames, Flames e padrão. Foram 240 quadros por trecho após 50 de aquecimento. A Flames custou 80.121 primitivas a mais nas passagens de renderização e reduziu a taxa em cerca de 15% nesse enquadramento. O tempo das duas amostras da Flames variou entre 6,60 e 7,59 ms por quadro. Para medir memória, use os processos separados do teste em movimento, pois o controle mantém os dois carros em memória.

## Reprodução

Use o mesmo comando com `--skin=padrao` e `--skin=razor_flames`, em pastas separadas.

```powershell
& $godot --path jogo --position -4000,-4000 --rendering-method mobile --fixed-fps 60 --resolution 1560x720 --audio-driver Dummy --script res://testes/perfil_mobile.gd -- --perfil-mobile --foto --modelo=3 --skin=razor_flames --saida=$destino
```

Para as capturas, use janela sem foco com o modo de janela em zero em uma cópia isolada. Os testes `skins`, `menu`, `toque`, `desempenho` e `mixagem` terminaram com zero falhas. O teste de desempenho exige `-- --metricas` e relógio real. O teste de skins usa `--fixed-fps 60` para as transições. A troca rápida do Buggy registrou uma referência liberada e o encerramento registrou recursos ainda em uso. Ambos os registros também ocorreram na base sem as duas skins.