# STYLE_LOCK — Carros de Clash of Cars (Gate 1)

Direção visual travada para as etapas 2 (modelos/texturas) e 3 (Godot). Consumo direto: valores em metros, graus e parâmetros Godot (`StandardMaterial3D`). Nada aqui altera física, controles, colisão ou gameplay.

> **Base de partida:** lida dos GLB atuais (`jogo/modelos/*.glb`) e dos scripts `arte/*.py`, `carro.gd`, `arena.gd`. Os limiares de contraste da seção 4 são **metas de design a medir na Etapa 3**; não houve medição em jogo neste Gate 1.

## 0. Invariantes técnicas (contrato com o código atual)

- **Nomes e hierarquia de nós preservados.** O jogo procura por nome e usa os pivôs atuais:
  - Buggy (`carro.glb`): `corpo`; `torre` → `arma_e`, `arma_d`; rodas `roda_fe`, `roda_fd`, `roda_te`, `roda_td`.
  - Mini Tanque (`tanque.glb`): `chassi`, `detalhes`, `turbina`; `torre` → `arma_e`, `arma_d`; `roda_e0..e5`, `roda_d0..d5`; `elo` (malha única repetida pelo MultiMesh: 46 instâncias por lado, passo 0,255 m, caminho fixo).
  - Sedã (`interceptador.glb`): `chassi`, `detalhes`; `torre` → `arma_d` → `canos`; `roda_fe`, `roda_fd`, `roda_te`, `roda_td`.
  - Razor (`razor.glb`): `chassi`, `detalhes`; `torre` → `arma_e`, `arma_d`; `roda_fe`, `roda_fd`, `roda_te`, `roda_td`.
- **Pivôs no lugar.** Roda: malha centrada na origem do nó (o jogo gira em X, esterça as dianteiras em Y e move em Y pela suspensão). `torre`: gira em Y na base. `arma_e/d`: recuam em +Z e abaixam em X na recarga. `canos` (Sedã): gira em Z no próprio eixo. `elo`: origem no caminho; não mudar formato do caminho.
- **Bocas e chamas fixas** (coordenadas atuais de `MODELOS`, em `carro.gd`). Engrossar armas é sempre radial, mantendo o eixo e o plano da boca.

| Carro | Bocas (local da `torre`) | Fogo (local do carro) |
|---|---|---|
| Buggy | (`±0,82`; `0,72`; `−1,15`) | (`±0,60`; `0,95`; `2,22`) |
| Mini Tanque | (`±1,34`; `0,44`; `−1,65`) | (`0`; `1,81`; `2,98`) |
| Sedã | (`0`; `0,42`; `−1,25`) | (`±0,50`; `0,60`; `2,70`) |
| Razor | (`±0,27`; `0,40`; `−1,14`) | (`±0,42`; `0,52`; `2,72`) |

- **Materiais:** usar `StandardMaterial3D` (`BaseMaterial3D`). `destrocos.gd` duplica materiais `BaseMaterial3D`, liga transparência e some em 2 s; `ShaderMaterial` nos carros quebra esse efeito. `ferro_velho.gd` reaproveita `carro.glb` e `interceptador.glb` como sucata queimada.
- **Colisão:** cápsula de `carro.gd` intocada; nenhuma medida visual entra em física.

## 1. Direção estética

### «Brutamontes de Brinquedo» — **C 70% + A 30%, B 0%**

- **Base C (formas e superfície):** veículos de brinquedo bélico robustos, com volumes contínuos, bevels largos e massas generosas em rodas, esteiras e armas. Pintura **acetinada** de cor de identidade forte, com decalques, oclusão, realce de quina e poeira de deserto **assados na textura**.
- **Acabamento A (só no verniz):** camada de **clearcoat controlado** sobre lataria pintada e vidros, para o sol quente e o céu do deserto desenharem um brilho de showroom nas formas — é o que dá o polimento «arcade combat» e ajuda o carro a se destacar na sombra.
- **B descartado:** nada de desgaste tático, riscos, ferrugem ou sujeira pesada. O cenário é parque de diversões no deserto, claro e colorido; grunge escureceria a leitura à distância e gastaria textura à toa no celular.
- **Três regras de massa:** (1) silhueta antes de greeble — o carro tem de ser reconhecível em preto chapado; (2) profundidade vem de AO, curvatura e quinas assadas, **não de SSAO**; (3) detalhe pequeno é tinta, não malha.

## 2. Proporção e silhueta

### 2.1 Regras gerais

| Classe de peça | Raio de bevel | Segmentos | Acabamento |
|---|---:|---:|---|
| Casco, capô, cabine, torre/torreta, lançador, turbina, tambor (≥ 0,9 m) | 0,065–0,10 m | 3 | Smooth + Weighted Normal |
| Painéis médios: para-lamas, escudos, caixas de arma/pente, aros, bocais, caixas de carga (0,3–0,9 m) | 0,035–0,055 m | 2 | Smooth + Weighted Normal |
| Peças pequenas de silhueta: dentes, garras, presas, pontas de foguete, bocais, porcas-espinho | 0,012–0,025 m (ou ponta arredondada) | 1 | Só onde define a silhueta |
| Micro-detalhes < 0,12 m: rebites, parafusos, frestas, ripas finas, guias, emblemas | — | — | **Removidos da malha; pintados na textura** |
| Hastes/tubos/antenas | ≥ 0,02 m de raio (senão remover ou fundir) | — | Redondos, sem bevel |

- Shade Auto Smooth a **40°** + modificador **Weighted Normal** aplicado. Nenhuma aresta convexa de lataria/cabine/torre exportada com bevel de 1 segmento: **eliminar o rebaixamento para 1 segmento feito hoje na exportação de `tanque.py`**, que também afeta o que chega ao GLB.
- Regra prática de fusão: peça < 0,12 m some; entre 0,12 e 0,25 m só fica se for gancho de silhueta; acima disso, agrupar em painéis contínuos com uma junta/chanfro onde havia peças soltas.

### 2.2 Buggy (`carro.glb`) — azul-cobalto, gaiola aberta, 2 lançadores-tubo, 4 rodões cravudos

- **Pneus:** largura dianteira **0,54 → 0,65 m (+20%)**, traseira **0,65 → 0,75 m (+16%)**; raio externo mantido (≈ 0,60 / 0,71 m; pivôs fixos). Aro visível 0,55R → 0,60R; 6 raios com largura 0,07 → 0,105 m. **36 cravos finos por pneu → 16 blocos-chevron fundidos ao pneu** (2 fileiras de 8, altura ≤ 0,03 m).
- **Para-lamas:** 5 placas por roda → **1 arco contínuo por roda**; largura 0,56 → 0,68 m (+21%) para cobrir o pneu, espessura 0,07 → 0,09 m; bevel 0,055 m / 2 segs. Friso laranja vira decalque.
- **Lançadores:** Ø 0,42 → **0,50 m** (raio 0,21 → 0,25 m, +19%); comprimento e eixo mantidos. 3 anéis finos → 2 cintas de reforço fundidas (0,09 m de largura, relevo 0,025 m); ogiva laranja +18% (raio 0,14 → 0,17 m). Por braço: 1 lançador fundido (tubo + cintas + berço + blocos de fixação).
- **Casco e greebles:** casco + capô + 2 cofres + cobertura do motor → **1 monobloco pintado contínuo**; 20 rebites, 8 frestas laterais, 5 aletas traseiras e as 2 faixas laranja soltas → pintados/removidos. Turbina dianteira: Ø 0,91 → **1,05 m (+15%)**; 8 pás finas + 12 rebites + 3 anéis → **6 pás grossas integradas + 2 aros fundidos**, cúpula em Cobre. Gaiola: tubos 0,05/0,045 → **0,065/0,058 m (+30%)**. Escapamentos r 0,10 → 0,12 m e ponteiras 0,135 → 0,155 m (ponta mantida em `fogo`). Antena r 0,015 → 0,022 m.
- **Bevel:** monobloco 0,08–0,10 m / 3 segs; para-lamas, lançadores e turbina 0,045–0,06 m / 2 segs.

### 2.3 Mini Tanque (`tanque.glb`) — cunha baixa sobre esteiras largas, torre-cogumelo alta, 2 canhões gêmeos

- **Esteira:** `elo` continua 1 malha; passo e caminho fixos. Sapata **0,80 → 0,96 m de largura (+20%, só em X)**; espessura e passo mantidos para não afundar no chão. 3 peças/superfícies → **2 superfícies (gunmetal + borracha)**, ≤ 176 tris por elo. **Saias blindadas:** por lado 4 placas + 4 fendas + 8 rebites → **1 painel contínuo**, espessura 0,11 → 0,15 m (+36%; face externa x ≈ 2,075 m); fendas e rebites pintados; bevel 0,045 m / 2 segs.
- **Rodas internas:** manter os 12 nós e pivôs; 72 rebites (6 por roda) e anéis finos → pintados. Rodas não crescem (ficam sob as saias).
- **Canhões:** seção da caixa 0,44 × 0,46 → **0,52 × 0,54 m (+18%)**, comprimento mantido; cano r 0,17 → **0,21 m (+24%)**, alma r 0,085 → 0,105 m; freio de boca r 0,235 → 0,27 m. 3 anéis por cano → 2 nervuras fundidas ao cano; pente 0,30 × 0,40 × 0,56 → **0,36 × 0,44 × 0,62 m (+20%)**. Por arma: 1 corpo fundido (caixa + cano + jaqueta + pente + tampa).
- **Torre e coluna:** torre octogonal **+8% em X/Y** (raio maior 1,02/1,12 → 1,10/1,21 m); bevel 0,055 → 0,075 m / 3 segs; escotilha r 0,34 → 0,38 m. 12 rebites e antena → removidos/pintados; 2 anéis finos da coluna (r 0,045) → 2 anéis de 0,06 m fundidos à coluna. **Novo emissivo:** fenda do visor de mira e anel interno da turbina em Ciano do Tanque (seção 3).
- **Casco e acessórios:** 3 volumes do casco → **2** (casco inferior gunmetal + convés azul; blindagem frontal escura integrada, sem placa flutuante), bevel 0,09–0,10 m / 3 segs. Lâmina frontal: 6 dentes + lâmina + ganchos + 2 argolas → **1 lâmina fundida com 4 dentes maiores** (largura 0,17 → 0,24 m) e 2 ganchos; bevel 0,05 m / 2 segs. 2 caixas de carga (3 peças cada) → 2 caixas fundidas com tampa pintada. Escapamentos r 0,14 → 0,16 m; 3 anéis por tubo → 1 faixa fundida. Turbina: aros 0,37/0,49 → **0,42/0,54 m**, 8 pás → **6 pás mais grossas** (largura 0,055 → 0,08 m) fundidas ao difusor; eixo e boca traseira mantidos.

### 2.4 Sedã (`interceptador.glb`) — cupê alto blindado, lâmina em V, 2 faróis de caça, metralhadora de 6 canos, estepe

- **Pneus:** largura **0,46 → 0,56 m (+22%)**, raio externo 0,52 m mantido; aro 0,27 → 0,30 m (+11%); 5 raios com largura 0,07 → 0,10 m; cubo 0,13 → 0,16 m; **32 micro-blocos por pneu → 16 blocos de banda fundidos ao pneu**. Estepe: mesmas regras, escala 0,82 → 0,88 (+7%).
- **Para-lamas:** 4 arcos atuais mantidos; seção 0,40 → **0,52 m (+30%)** para cobrir o pneu (face externa x ≈ 1,41 m); gunmetal; bevel 0,05 m / 2 segs.
- **Metralhadora (pivôs `torre` → `arma_d` → `canos` intactos):** caixa 0,30 × 0,66 × 0,28 → **0,36 × 0,72 × 0,34 m (+20%)**; 6 canos r 0,038 → **0,052 m (+36%)**, comprimento e plano da boca mantidos; 2 anéis finos → 1 abraçadeira dupla fundida ao feixe; tambor lateral laranja +17%.
- **Frente:** moldura + 7 barras → **1 grade de 5 barras grossas** (largura 0,055 → 0,085 m) fundida. Faróis duplos: por lado, 2 cilindros + 2 aros → **1 cápsula fundida com 2 lentes âmbar embutidas**. Lâmina em V: 2 metades + 2 frisos + 8 presas + 2 hastes → **1 lâmina contínua em aço com 6 presas maiores** (raio 0,065 → 0,09 m; comprimento 0,20 → 0,24 m), espessura +25%, bevel 0,06 m / 2 segs; 2 lanças frontais r 0,07 → 0,09 m.
- **Capô, teto e traseira:** 2 grelhas laterais (2 bases + 12 ripas) + 2 canais + tomada central (6 peças) → **3 peças**: 2 painéis de grade escuros com 4 ripas fundidas cada (eram 6 finas) + 1 tomada de ar robusta (+15%, bevel 0,07 m / 3 segs). Chapa do teto fundida à cabine; 4 pinos traseiros do teto e o chicote fino → removidos; 2 faróis de caça (6 peças) → 2 cápsulas com lente âmbar embutida. Por lado: soleira + 2 barras + 2 tampas → **1 estribo tubular** (r 0,065 → 0,09 m, +38%); placa de porta + 3 fendas + 4 rebites (8 peças) → **1 painel laranja-escuro rente ao corpo**, fendas e rebites pintados. Aerofólio: 2 apoios r 0,045 → 0,06 m; asa +25% de espessura. Escapamentos r 0,11 → 0,14 m, ponteiras cobre mantidas; lanternas traseiras âmbar com altura 0,14 → 0,18 m.
- **Bevel:** monobloco 0,075 m / 3 segs; para-lamas 0,05 m / 2; lâmina 0,06 m / 2; cápsulas/grades 0,03–0,04 m / 2.

### 2.5 Razor (`razor.glb`) — cunha prateada de capô longo, mandíbula dentada, asa alta, 2 lança-chamas com tambores vermelhos

- **Pneus:** largura dianteira **0,38 → 0,48 m (+26%)**, traseira **0,50 → 0,62 m (+24%)**; diâmetro externo ≈ 1,01 m mantido (pivôs fixos). Aro 0,315 → 0,345 m (+10%); 5 lâminas de serra com largura 0,075 → 0,11 m (+47%) e espessura 0,020 → 0,035 m; cubo 0,10 → 0,13 m; porca-espinho r 0,062 → 0,075 m. **36 micro-blocos por pneu → 18 blocos-chevron fundidos ao pneu.**
- **Para-lamas/arcos:** alargar para fora acompanhando os pneus — dianteiro face externa 1,17 → **1,28 m** (meia-largura 0,15 → 0,24 m em x = 1,04); traseiro 1,25 → **1,36 m** (0,20 → 0,30 m em x = 1,06); raios de arco mantidos; bevel 0,045 m / 2 segs. **Teto fastback, tampa traseira, asa e para-lamas/arcos passam a Grafite** (massa escura no topo e nos recortes); capô, laterais e portas ficam Prata.
- **Mandíbula e cara:** 17 dentes/espinhos → **13 maiores** (5 inferiores r 0,135 → 0,165 m; 4 superiores r 0,10 → 0,125 m; 2 presas de canto; 2 presas das colunas). Mandíbulas superior e inferior fundidas (2 peças) + 2 colunas parafusadas (bevel 0,045 m / 2 segs); friso de 12 micro-barras → gravado na textura. Caveira 0,78 → **0,92 (+18%)**; 4 micro-dentes, narina e órbitas → pintados, mantendo as 2 pupilas emissivas. **Olhos emissores: altura +25%, comprimento +10%** (mais área laranja visível).
- **Motor e capô:** 8 mangueiras finas r 0,03 → **4 mangueiras r 0,048 m (+60% de diâmetro)**; 6 aletas do compressor → 3 aletas grossas fundidas; 3 bocas (6 peças) → 1 bloco de admissão com 3 furos escuros; tampa cromada +15% (0,46 → 0,53 m); 8 venezianas do capô → 4 (2 por lado); 6 espinhos de para-lama → 4 (2 por lado, r 0,062 → 0,075 m); 6 guelras → 4 (2 por lado).
- **Cabine e laterais:** janelas laterais com 10 barras finas por lado → **3 lâminas blindadas** (0,035 m de espessura × 0,09 m de altura) fundidas à moldura sobre 1 vidro; grade da porta com 9 barras → **1 painel escuro com 4 lâminas fundidas**; venezianas do vigia 5 → 3 lâminas largas; rebites e frisos soltos → pintados. Por lado: 3 tubos de escape laterais r 0,052 → **0,068 m (+31%)** → **1 coletor de 3 bocas fundido**.
- **Asa e traseira:** 6 peças da asa → **1 asa fundida** (plano + bordo + 2 endplates + 2 suportes), espessura 0,055 → 0,07 m (+27%); 4 espinhos da asa → 2 (1 por lado, comprimento +30%); 4 lâminas do difusor fundidas ao para-choque; 2 ponteiras r 0,112 → 0,14 m (+25%). Lanternas: manter as 3 células por lado, agora emissivas de verdade (seção 3).
- **Torre e lança-chamas (pivôs `torre`, `arma_e`, `arma_d` fixos):** caixa 0,17 × 0,42 × 0,19 → **0,22 × 0,48 × 0,24 m**; tubo r 0,052 → **0,068 m (+31%)**; jaqueta r 0,088 → 0,108 m, comprimento mantido, **24 micro-furos por arma → 0** (2 cintas em relevo + furos pintados); bocal de cobre r máx. 0,125 → 0,155 m (+24%); chama piloto r 0,024 → 0,032 m. Tambores: r 0,135 → **0,155 m (+15%)**, comprimento 0,60 → 0,66 m, afastamento ±0,155 → ±0,19 m; 10 peças → 2 tambores fundidos (cintas em relevo). 2 espinhos da torre → removidos. Por arma: 1 corpo fundido (caixa + tubo + jaqueta + bocal).
- **Bevel:** monobloco 0,07 m / 3 segs; mandíbulas, colunas e asa 0,045–0,055 m / 2; lança-chamas e tambores 0,03–0,04 m / 2.

## 3. Paleta e valores PBR

### 3.1 Materiais compartilhados

Todos os valores para `StandardMaterial3D`. Hex em sRGB. **Lataria é pintura com carga metálica baixa** (metallic baixo): o erro atual é metallic 0,40–0,95 na pintura, que apaga o difuso e transforma carro na sombra em bloco preto.

| Material | Onde | Base Color | Metallic | Roughness | Clearcoat / CC Rough | Emissão (hex × energia) |
|---|---|---|---:|---:|---|---|
| **Pintura de identidade** | lataria principal | ver 3.2 | 0.12 | 0.45 | 0.65 / 0.16 | — |
| **Pintura de acento** | pontas dos foguetes, crista do capacete e molas do Buggy; tambores do Razor | Laranja Buggy `#FF8A1A`; Vermelho-bomba Razor `#C42F22` | 0.10 | 0.40 | 0.62 / 0.16 | — |
| **Pintura secundária escura** | painéis de contraste (Buggy, Razor) | ver 3.2 | 0.12 | 0.50 | 0.45 / 0.20 | — |
| **Metal escuro / canhões (gunmetal)** | chassi, canos, grades, esteiras metálicas, aros | `#434B57` | 0.88 | 0.38 | desligado | — |
| **Aço claro / cromados** | lâminas, dentes, barras, aros, ponteiras | `#B7C1CC` | 0.92 | 0.30 | desligado | — |
| **Cobre queimado** | cúpula da turbina do Buggy, bocais e ponteiras do Razor | `#B56A3C` | 0.85 | 0.36 | desligado | — |
| **Borracha** | pneus, sapatas, mangueiras, cravos | `#1D1F24` | 0.00 | 0.90 | desligado | — |
| **Vidro fumê** | janelas, visores, capôs-vidro (opaco) | `#172633` | 0.00 | 0.10 | 0.70 / 0.06 | — |
| **Vidro ciano** | viseira/capota do piloto e para-brisa do Buggy | `#5CCBFA` | 0.00 | 0.12 | 0.70 / 0.08 | — |
| **Osso** | caveira do Razor | `#E4D7B8` | 0.00 | 0.62 | desligado | — |

- **Razor (Prata):** mesma família da pintura de identidade, mas Metallic **0.22**, Roughness 0.42, Clearcoat 0.65 / CC Roughness 0.15 — teto do limite para conservar o ar prateado sem virar espelho.
- Borracha com `metallic_specular` 0.35 (dieletros restantes no padrão 0.5). Clearcoat **nunca** em borracha, metal, osso ou cobre.
- Todos os emissivos usam `emission_energy_multiplier` ≥ 2.2 e albedo igual à cor de emissão (sem textura).

| Emissivo | Onde | Cor de emissão (hex) | Energia |
|---|---|---|---:|
| **Branco-quente** | faróis do Buggy | `#FFE2A8` | 3.0 |
| **Vermelho-lanterna** | lanternas do Buggy e do Razor | `#FF2E22` | 2.2 |
| **Âmbar de sinalização** | faróis dianteiros, 2 faróis de caça, lanternas e lente da arma do Sedã | `#FF9A1C` | 2.4 |
| **Ciano do Tanque** *(novo)* | fenda do visor de mira + anel interno da turbina | `#3FBCFF` | 2.2 |
| **Laranja-brasa** | olhos do Razor e pupilas da caveira | `#FF5518` | 3.0 |
| **Azul-piloto** | chama piloto do Razor | `#3D9CFF` | 2.6 |

### 3.2 Cor de identidade e blocos de cor por carro

As três cores principais atuais foram mantidas. Exceções justificadas: **Razor** sobe o valor da prata porque deixa de ser espelho metálico; **azuis escuros** do Buggy sobem para não sumir na sombra.

| Carro | Identidade (mantida) | Secundária / massa escura | Acento e decalque (textura) | Assinatura emissiva |
|---|---|---|---|---|
| **Buggy** | **Azul Cobalto `#1E5CD7`** | Azul Profundo `#163F9E` (era `#0C3181`) em pods, torre e lançadores; gunmetal/borracha | Laranja `#FF8A1A`: faixa central do capô de 0,30 m (já existia) + 2 chevrons de 0,08 m nos para-lamas dianteiros; pontas dos foguetes e capacete | Branco-quente nos faróis + Vermelho-lanterna; viseira em Vidro ciano |
| **Mini Tanque** | **Azul-aço `#2A589C`** | Gunmetal no casco inferior, canos, esteiras e turbina; Aço claro em aros/rebites | Azul-gelo `#B9D2F2`: 2 faixas de 0,07 m nas caixas de carga (1 por lado) | **Ciano `#3FBCFF`** no visor de mira e no núcleo da turbina (única adição de emissivo a um carro) |
| **Sedã** | **Laranja-ferrugem `#C9461C`** | Gunmetal em para-lamas, grade, chassi, arma; borracha; vidro fumê | Creme `#FFE0A6`: 2 faixas de 0,08 m no capô; aço claro nas barras/estribos | Âmbar nos 4 faróis dianteiros, 2 de caça, lanternas e lente da arma |
| **Razor** | **Prata pintada `#B4BECB`** (era `#A3ABB5` com metallic 0.95) | Grafite `#2C3440` no teto, tampa, asa e para-lamas; gunmetal no chassi/ferragens; vermelho-bomba nos tambores | Grafite: 2 faixas de 0,09 m (vão 0,10 m) no capô prateado; cobre nos escapes; osso na caveira | Laranja-brasa nos olhos e na caveira; Vermelho-lanterna atrás; Azul-piloto na chama piloto |

### 3.3 Textura assada (Etapa 2) — regras de arte

- **1 atlas de cor `BaseColor` 1024×1024 sRGB por carro** (o mesmo para arena e garagem; sem normal map obrigatório). ORM 512×512 opcional para variação de rough/metal; se usado, canal AO = 1 (o AO já está assado no albedo, sem escurecer duas vezes).
- **AO de fresta:** multiplicar o albedo por 0,60–0,70 em cavidades profundas (sob para-lamas, grades, atrás de rodas, junções) e nunca abaixo de 0,45 — sombra, não buraco.
- **Curvatura / quina:** realce quente `#FFE8CF` misturado 12–18% nas arestas convexas externas (faixa de 0,03–0,06 m), sobretudo nas que olham para cima; côncavas ganham 0,70× de AO. É o que mantém o volume do bevel legível sem luz.
- **Gradiente vertical:** topo da lataria +10 a +14% de valor; parte inferior −18 a −25% de valor e leve deslocamento para a areia.
- **Poeira de deserto `#D8A873`:** 12–22% de opacidade no terço inferior (some até ~35% da altura do carro), concentrada atrás das rodas/esteiras; nunca cobre a cor de identidade acima de 22%.
- **Decalques:** só em tinta, bordas ≥ 0,04 m, sem cruzar quina de bevel; sem letras miúdas. Cores de decalque (creme, azul-gelo) não são materiais PBR.
- **Unlit obrigatório:** renderizar cada GLB só com o albedo (sem luz, mundo cinza neutro) e ainda ler painéis, volumes, bevel e recortes. Sem highlights de luz direcional assados por engano.

## 4. Legibilidade em dois contextos

### 4.1 Métrica comum (ambos os contextos)

Capturas PNG sRGB 1280×720, FOV vertical 68°, sem HUD, tonemap do jogo. Luminância relativa WCAG por pixel: `Y = 0,2126·R + 0,7152·G + 0,0722·B` com canais linearizados (`c/12,92` se `c ≤ 0,04045`; senão `((c+0,055)/1,055)^2,4`). Razão de contraste `CR = (Y_claro + 0,05) / (Y_escuro + 0,05)`.

- **Máscara da silhueta:** pixels do carro (diferença entre captura com e sem o carro, ou máscara anotada); exclui aura, poeira e partículas.
- **Anel de fundo:** 16 px de espessura imediatamente ao redor da silhueta, para fora (começa 8 px depois do contorno).
- **ROI de lataria:** 2 retângulos de 32×32 px em painéis pintados (um voltado para o sol, outro para a sombra), sem emissivo nem reflexo especular direto; reportar medianas de 3 quadros.
- **Massa:** `CR(mediana da silhueta, mediana do anel de fundo)`.
- **Contorno:** pares de pixels 3 px dentro × 3 px fora do contorno, amostrados a cada 8 px do perímetro; percentual de pares com `CR ≥ alvo`.

### 4.2 Arena diurna de deserto

Contexto: sol quente baixo (33°) + céu HDR de amanhecer, ACES, MSAA do projeto, **SSAO desligado**, **sem Glow na Arena** (evita clarões brancos à distância e custa FPS). A poeira atmosférica só começa a 80,5 m no PC (59,5 m no móvel), portanto **até 70 m o contraste depende de material e cor, não da neblina**. A 70 m, FOV 68°, 1280×720, os carros têm ~20–32 px de largura; a 35 m, ~40–64 px.

| Critério | Alvo numérico | Como verificar |
|---|---|---|
| **A1 · Piso de sombra** | Carro inimigo em sombra plena (túnel/subterrâneo ou sombra de paredão) a 10–15 m: `Y` mediano da lataria pintada **≥ 0,07** (≈ sRGB 0,31 / `#4F4F4F`; L* ≈ 37) e percentil 90 do ROI **≥ 0,18** (verniz/quina/emissivo ainda desenham o volume). | Mediana e P90 dos ROIs de lataria na captura de sombra. |
| **A2 · Teto de luz** | Lataria pintada sob sol direto: `Y` mediano **≤ 0,62** (Razor prata **≤ 0,68**); pixels estourados (qualquer canal = 255) ≤ 3% do ROI. | Mediana e contagem de clipping nos ROIs ao sol. |
| **A3 · Contraste próximo/médio (10–35 m)** | Em sol sobre areia e em sombra, vistos de frente-3/4 e traseira-3/4: **CR de massa ≥ 3,0:1** *ou* **≥ 60% do perímetro com CR de contorno ≥ 3,0:1**. | Capturas em 3 distâncias e 2 ângulos; aplicar a métrica 4.1. |
| **A4 · Contraste ao longe (45–70 m)** | Em 45, 60 e 70 m, nas mesmas condições: **CR de massa ≥ 2,5:1** *ou* contorno ≥ 50% com CR ≥ 2,5:1 em 45 m; **≥ 2,0:1** em 60–70 m; largura da silhueta **≥ 20 px** a 70 m. | Capturas nas três distâncias; medir largura e CR. |
| **A5 · Emissivos** | Em dia, pixels emissivos ≤ 12% da área da silhueta (acento, não dominância); à noite/túnel continuam reconhecíveis, sem halo (Glow OFF na Arena). | Contagem de pixels saturados/emissivos na máscara; inspeção visual. |

- **Rota para o Razor no sol:** prata luminosa sobre areia luminosa não passa por massa; passa por **contorno**, com o topo grafite, para-lamas/arcos escuros, pneus, vidros e sombra sob o carro. Se nem massa nem contorno passarem, escurecer a prata para `#AAB4C2` antes de mexer em luz.
- **Não fazer na Arena:** religar SSAO, adicionar luz por carro, baixar o ambiente global para «dar contraste», usar outlines de tela (não existe sistema). O ganho vem de metallic baixo na pintura, clearcoat, AO/curvatura assados e paleta.

### 4.3 Garagem — tela de apresentação (ainda não existe no jogo)

Cena própria para 1 carro herói em plataforma giratória. O objetivo é ler acabamento, material e silhueta em repouso, sem desafios de gameplay.

- **Fundo:** radial `#2B323F` no centro atrás do carro → `#14181F` nas bordas (Y ≈ 0,032 → 0,009); **nunca preto puro**. Sem elementos competitivos atrás da silhueta.
- **Palco:** disco raso chanfrado (0,04 m), diâmetro ≈ 1,15× o comprimento do carro, material acetinado `#3A4250` (Roughness 0.55, Metallic 0.10) com anel fino claro/emissivo de 0,05 m na borda separando o disco do fundo; sombra de contato suave sob o carro (assada ou decalque — **não** SSAO).
- **Luz de 3 pontos** (fixa em relação à câmera; o carro gira no disco; intensidades relativas):

| Luz | Cor | Direção | Intensidade relativa |
|---|---|---|---:|
| Key quente frontal/diagonal | `#FFE1C0` | 35° de elevação, 35° à esquerda da câmera | 1.0 |
| Rim fria traseira | `#8FBEFF` | 22° de elevação, 150° atrás à direita | 1.8–2.0 |
| Base (turntable) | `#FFD8B8` | luz suave difusa subindo do disco | 0.35–0.45 |
| Ambiente/IBL | neutro frio | céu/IBL de estúdio, sem sombras direcionais | ~0.25 |

- **Glow:** ligado somente na garagem, threshold HDR **1.0**, bloom curto (0,05–0,10); halo não se estende mais de 24 px do emissor a 720p. Opcional no celular: os critérios abaixo não dependem dele.
- **Luz fria de recorte não é desculpa para lavar a cor:** a prata continua prata, o laranja continua laranja; sem filtro global azulado.

| Critério (garagem) | Alvo numérico | Como verificar |
|---|---|---|
| **G1 · Recorte** | Em 8 poses (0°, 45° … 315°) e nos 4 carros: **CR(mediana da silhueta, fundo local) ≥ 4,0:1**; fundo sempre com 0,009 ≤ `Y` ≤ 0,035. | Capturas das 8 poses; máscara + anel de fundo. |
| **G2 · Volume no lado da sombra** | Lataria no lado oposto ao key: `Y` mediano **≥ 0,10**; faixa de 2% da silhueta no contorno sombreado com `Y ≥ 2×` o da lataria sombreada adjacente em **≥ 90%** do perímetro; pixels com `Y < 0,01` dentro da silhueta ≤ 1%. | ROIs no lado sombreado + perfil de luminância do contorno. |
| **G3 · Brilho controlado** | Highlight de clearcoat estourado (canal > 240) ocupa **≤ 5%** da silhueta; nenhum painel inteiro vira branco. | Contagem de pixels no topo da faixa nos ROIs de lataria. |
| **G4 · Emissivo** | Todos os emissores da seção 3 acesos com a energia tabelada; halo permite ler a cor de emissão dentro de 24 px; ROI de pintura a 40 px do emissor mantém matiz e `Y ≤ 0,65`. | Inspeção + ROIs ao redor de faróis/olhos. |

## 5. Critérios de aceite

### 5.1 Gate 2 — Modelos e texturas (Etapa 2)

1. **Contrato (§0) intacto:** mesmos nomes, hierarquia e pivôs (tolerância 1 mm); malhas de roda centradas no pivô; `elo` em malha única; eixos passando pelas bocas da tabela §0 e ponteiras de escape alinhadas ao `fogo`.
2. **Silhueta e bevel:** todas as medidas da seção 2 conferidas no GLB exportado (tolerância ±3%); inspeção em matcap e em normal map não mostra quina de 90° estourada nas formas principais; bevels exportados com 2–3 segmentos (sem rebaixamento para 1), Weighted Normal aplicado, sem escadinha de sombreamento.
3. **Micro-peças:** nenhuma peça solta < 0,12 m sobrando (fora os ganchos de silhueta listados: dentes, garras, presas, pontas, porcas-espinho); todas as fusões «era → vira» da seção 2 aplicadas; contagens de peças soltas reduzidas conforme a seção 2.
4. **Paleta:** materiais nomeados conforme 3.1/3.2; hex da lataria principal conferido; textura sem highlight direcional assado; dentro dos limites de AO, curvatura, gradiente, poeira e largura de decalque (3.3).
5. **Teste Unlit:** render só do albedo, mundo cinza neutro, frente-3/4 e traseira-3/4 de cada carro: painéis, volume do bevel e recortes continuam legíveis; sem manchas escuras fora de fresta nem halo claro em quina.
6. **Atlas/UV:** 1 BaseColor 1024² sRGB por carro (ORM 512² opcional com AO = 1); densidade ≥ 128 px/m nas áreas pintadas; sem costura visível em painel herói; cores medianas dos painéis dentro de ±8% sRGB do hex alvo.
7. **Orçamento (tetos duros):**

| Carro | Triângulos hoje | Teto Etapa 2 | Draw calls hoje | Teto | Materiais hoje | Teto |
|---|---:|---:|---:|---:|---:|---:|
| Buggy | 35.168 | ≤ 35.168 | 45 | ≤ 45 | 10 | ≤ 10 |
| Mini Tanque | 55.248 (39.056 + 16.192 dos 92 elos) | ≤ 55.248 | 71 (65 + 6 dos 2 MultiMesh) | ≤ 71 | 5 | ≤ 5 |
| Sedã | 31.516 | ≤ 31.516 | 35 | ≤ 35 | 7 | ≤ 6 |
| Razor | 57.972 | ≤ 57.972 | 47 | ≤ 47 | 13 | ≤ 12 |

8. **Entrega:** por carro, relatório curto com triângulos antes/depois por malha, draw calls/materiais, lista de peças fundidas/removidas e capturas matcap + unlit (frente-3/4 e traseira-3/4).

### 5.2 Gate 3 — Godot (Etapa 3)

1. **Materiais:** todos os carros usam `StandardMaterial3D` com os valores das seções 3.1–3.2 (inspeção automática de recurso: lataria metallic 0.10–0.22, roughness 0.40–0.50, clearcoat 0.45–0.65; borracha metallic 0.0 / roughness 0.90; metais 0.85–0.92; emissivos exatamente com as energias da tabela, todas ≥ 2.2). Nenhum `ShaderMaterial` nos carros.
2. **Diferenciação sob luz direcional:** na mesma captura, pneu é fosco sem brilho especular, metal tem reflexo nítido e direcional, lataria tem highlight de clearcoat largo e controlado (G3), emissivos mantêm a cor. Zero «blocos pretos» na sombra (A1).
3. **Arena:** `ssao_enabled = false`, Glow desligado, ACES e ambiente de céu mantidos, **sem luz nova por carro**; critérios A1–A5 aprovados para os 4 carros no protocolo 4.1/4.2 (10, 15, 35, 45, 60 e 70 m; sol, sombra e túnel; frente-3/4 e traseira-3/4).
4. **Garagem:** cena de apresentação funcional com fundo/palco/luz de 3 pontos da seção 4.3; critérios G1–G4 aprovados nos 4 carros em 8 poses; Glow restrito aos emissores; capturas de pelo menos frente-3/4 e traseira-3/4 entregues (o dono pediu a cena; ela ainda não existia no início da missão).
5. **Desempenho:** na GTX 1650, 1280×720, mesma rota/qualidade de captura da linha de base pré-Etapa 3: FPS médio e 1% low com queda ≤ 5%; sem SSAO; draw calls por carro dentro do teto da tabela 5.1; uma única leitura de BaseColor por carro em cache. No celular, export Android/teste real ainda não existe: registrar como não verificado e manter o orçamento de triângulos, sem Glow obrigatório.
6. **Regressões visuais:** explosão de cada carro ainda lança destroços que quicam e somem em ~2 s (materiais `BaseMaterial3D`); rodas giram/esterçam, esteiras correm, torre mira, armas recuam/abaixam, `canos` do Sedã gira, chamas de nitro saem alinhadas ao `fogo`; sucata queimada do ferro-velho continua aparecendo.
7. **Limpeza:** Godot 4.6.1 carrega os 4 GLBs, a Arena e a Garagem sem `ERROR` nem `WARNING` novos; nenhuma constante de `FISICA`/`MODELOS` (vida, dano, munição, bocas, fogo, rodas) ou de controles alterada; nenhum commit nesta Etapa 1.

---

**Registro do Gate 1:** somente este documento foi escrito. Não foram alterados código, scripts de arte nem modelos; não houve commit. Não foram medidos FPS nem contraste em jogo: baselines numéricos acima vêm da leitura dos GLB/scripts atuais, e os limiares A1–A5/G1–G4 são alvos para a Etapa 3.
