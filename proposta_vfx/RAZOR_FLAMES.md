# Razor Flames

![Referência do dono e vistas de estúdio](razor_flames_comparacao.jpg)

Modelo visual em `jogo/modelos/razor_flames.glb`. A fonte é o GLB fornecido pelo dono, preservado na área de trabalho. Rodas, ponteiras, reforços, espinhos e chifres adicionais foram modelados para esta versão.

| Arquivo | Triângulos | Bytes |
|---|---:|---:|
| Original enviado | 1.993.134 | 67.176.064 |
| Razor padrão atual | 6.415 | 3.789.072 |
| Razor Flames | 33.122 | 3.996.988 |

O original era uma superfície contínua. Separei a torre e as armas, retirei as rodas integradas e reduzi a geometria por colapso de arestas. As rodas novas usam raio de 0,54 m, 24 blocos por pneu e miolo com espinho. A corrente dos tanques, as grades, as fendas e os pequenos rebites dependem principalmente da textura. As chamas laterais seguem o desenho mais simples do GLB recebido. Os cortes junto às caixas de roda e à base da torre podem ficar visíveis por baixo.

Dois materiais opacos. Obsidiana usa cor reprojetada do original e emissão laranja seletiva nos olhos, nas bocas, nas fendas e na pintura, em dois PNG de 1024 × 1024 embutidos. Aço e borracha usam cores por vértice. Sem mapa normal. São nove superfícies em oito nós. O custo real depende do renderizador e das passagens de desenho.

## Encaixe no Godot

Frente em −Z, altura em Y, origem do chassi em zero, comprimento 5,40 m. Conferi diretamente no GLB as quatro translações idênticas às do Razor padrão. A torre em (0, 1.838, 0.810) tem arma_e e arma_d como filhas. Pontos sugeridos em metros, com pequena folga na saída.

- Bocas locais à torre — (-0.312, 0.32, -1.30) e (0.312, 0.32, -1.30).
- Escapes principais no carro — (-1.10, 1.75, 1.56) e (1.10, 1.75, 1.56).
- Escapes externos opcionais — (-1.25, 1.645, 1.56) e (1.25, 1.645, 1.56).

Conferência em Blender 5.3, com quatro vistas em razor_flames_frente.png, razor_flames_lado.png, razor_flames_traseira.png e razor_flames_topo.png. Falta validar em jogo o giro, a direção dos efeitos, a importação da emissão e o desempenho no iPhone 11. Esta entrega não altera scripts ou física.
