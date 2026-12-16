# Acabamento visual — Mini Tanque, Sedã (Interceptador) e Razor

**Estrutura 100% preservada, mesmos materiais e cores da família original, acabamento refeito.** Nenhuma peça foi removida, fundida, engrossada, alargada, movida ou substituída por pintura. Nós, hierarquia, pivôs, caixas delimitadoras, peças 3D, superfícies e triângulos são **idênticos aos originais** nos três carros, medidos no Godot 4.6.1.

- Folhas comparativas: [Tanque](comparacao_tanque_antes_depois.png) · [Interceptador](comparacao_interceptador_antes_depois.png) · [Razor](comparacao_razor_antes_depois.png)
- Fotos soltas em `proposta_visual/acabamento/`: `<carro>_antes_<vista>.png` → `<carro>_depois_<vista>.png`, nas vistas `perto_frente`, `perto_traseira`, `frente_arena`, `traseira_arena` e `sombra`.
- Auditoria bruta (antes e depois, nó por nó): [auditoria_estrutura_antes.txt](auditoria_estrutura_antes.txt), [auditoria_estrutura_depois.txt](auditoria_estrutura_depois.txt) e [auditoria_diferencas.txt](auditoria_diferencas.txt).

## 1. O que foi feito (o mesmo acabamento do Buggy)

- **Materiais PBR separados:** pintura com `metallic` baixo (0,12) e verniz no GLB; metal/ferro com `metallic` alto e rugosidade própria; borracha fosca (`metallic 0`, `roughness 0,90`, `specular 0,35`); vidro não metálico (`metallic 0`, `roughness 0,10`, com verniz). Os emissivos existentes (âmbar do Sedã; olho, lanterna e piloto do Razor) foram preservados **exatamente** como no original — mesma cor base, cor de emissão, força e rugosidade. Nenhum material emissivo novo.
- **Sombreamento:** faces planas com normais ponderadas (`Weighted Normal`, `FACE_AREA`, peso 100, `keep_sharp`) e suavização a 52°; anéis, tubos, esferas e mangueiras a 66°. Sem o ruído aleatório do Buggy antigo (os scripts do Tanque/Sedã/Razor nunca tiveram esse ruído).
- **Textura assada por carro (`2048×2048` sRGB, embutida no GLB e extraída pelo Godot):**
  - Oclusão nas frestas: Cycles AO, 48 amostras, raio `0,38 m`, faixa `0,54..1,00` (multiplicada à cor base).
  - Realce quente nas quinas (`#FFE8CF`): calculado na crista dos chanfros, cancelado em cavidades (o `k_quina` de cada material varia de `0,08` a `0,16`).
  - Gradiente vertical (`0,90..1,05`) e poeira leve na base (`#D8A873`): Tanque até `Z = 0,92 m` (topo `3,8 m`); Sedã até `0,68 m` (topo `2,4 m`); Razor até `0,64 m` (topo `2,15 m`).
  - O elo da esteira do Tanque é assado isolado (fora da sombra da barriga) para repetir limpo nas 92 posições.

### Chanfro: mantido o original de 1 segmento (desvio consciente em relação ao Buggy)

O Buggy original já usava 2–3 segmentos e só precisou suavizar peças pequenas. Os scripts do Tanque, Sedã e Razor, ao contrário, **forçavam todos os chanfros para 1 segmento na exportação**. Tentei subir peças maiores para 2 segmentos como no Buggy; o resultado medido no Godot foi rejeitado:

- `tanque/chassi` passou a ter vértices em `Y = 0` (AABB `2,98 m` em vez de `2,5566 m`), e `arma_d`/`arma_e` alargaram `0,005 m` por lado;
- `interceptador/chassi` idem (`2,025 m` em vez de `1,625 m`) e a `turbina` do Tanque e `torre` do Razor ganharam geometria inválida em peças torneadas (vértices na origem);
- `razor/detalhes` e `arma_d`/`arma_e` mudaram alguns milímetros.

Como a regra acima de tudo é **estrutura idêntica**, todos os chanfros ficaram com **1 segmento, exatamente como no original**. Isso significa zero triângulo novo e silhueta bit a bit preservada. O ganho visual vem do PBR, das normais ponderadas, do AO, das quinas e da poeira.

## 2. Comprovação de estrutura (Godot 4.6.1, original `65d82e7` × novo)

Método: `--import` e auditoria `--headless` com o mesmo script para os dois conjuntos; peças = componentes conexos por posição de vértice; AABB = caixa delimitadora local de cada `MeshInstance3D`. Em **todos** os nós abaixo, `pivô`, `aabb_pos`, `aabb_size`, `peças`, `superfícies` e `triângulos` são iguais antes e depois (desvio `0,0000 m` / `0,00 mm`).

### Mini Tanque — `tanque.glb` (5 materiais, 68 superfícies, 19 nós)

| Nó | Pivô local (m) | Caixa `size` (m) | Peças | Superf. | Triângulos |
|---|---|---|---:|---:|---:|
| `chassi` | `(0; 0; 0)` | `(4,1900; 2,5566; 5,3505)` | 43 | 3 | 3.492 |
| `detalhes` | `(0; 0; 0)` | `(4,1660; 2,0807; 5,4584)` | 78 | 3 | 10.088 |
| `elo` | `(0; 0; 0)` | `(0,8000; 0,1850; 0,2295)` | 4 | 3 | 176 |
| `roda_d0`…`roda_d3` (4×) | `(1,55; 0,54; +1,35 / +0,45 / −0,45 / −1,35)` | `(0,6500; 0,6894; 0,7000)` | 11 cada | 4 cada | 1.328 cada |
| `roda_e0`…`roda_e3` (4×) | `(−1,55; 0,54; +1,35 / +0,45 / −0,45 / −1,35)` | `(0,6500; 0,6894; 0,7000)` | 11 cada | 4 cada | 1.328 cada |
| `roda_d4`, `roda_d5` | `(1,55; 0,86; +2,12 / −2,12)` | `(0,6500; 0,9900; 0,9431)` | 21 cada | 3 cada | 1.768 cada |
| `roda_e4`, `roda_e5` | `(−1,55; 0,86; +2,12 / −2,12)` | `(0,6500; 0,9900; 0,9431)` | 21 cada | 3 cada | 1.768 cada |
| `torre` | `(0; 2,98; 0,15)` | `(1,8721; 1,4050; 2,2573)` | 11 | 4 | 1.268 |
| `torre/arma_d` | `(1,34; 0,40; −0,02)` | `(0,7550; 1,1758; 2,5750)` | 13 | 4 | 1.976 |
| `torre/arma_e` | `(−1,34; 0,40; −0,02)` | `(0,7550; 1,1758; 2,5750)` | 13 | 4 | 1.976 |
| `turbina` | `(0; 1,74; 2,52)` | `(1,1803; 1,1749; 0,9072)` | 13 | 3 | 2.560 |
| **Total** | **19 nós idênticos** | | **mesmas peças** | **68 → 68** | **39.232 → 39.232 (+0)** |

- **Elo da esteira:** `176 → 176` triângulos, `4 → 4` peças. O Godot instancia o mesmo nó `elo` 92 vezes; o custo total exibido é `39.232 + 91 × 176 = 55.248` triângulos, o mesmo de antes (`+0`). O GLB cresceu de `1.462.324` para `3.794.772` bytes por causa da textura embutida, não de geometria.

### Sedã / Interceptador — `interceptador.glb` (7 materiais, 35 superfícies, 9 nós)

| Nó | Pivô local (m) | Caixa `size` (m) | Peças | Superf. | Triângulos |
|---|---|---|---:|---:|---:|
| `chassi` | `(0; 0; 0)` | `(2,6800; 1,6250; 5,2785)` | 83 | 7 | 5.616 |
| `detalhes` | `(0; 0; 0)` | `(2,7215; 2,2958; 5,4651)` | 120 | 4 | 10.968 |
| `roda_fd` | `(1,12; 0,52; −1,40)` | `(0,5600; 1,0400; 1,0400)` | 42 | 4 | 3.172 |
| `roda_fe` | `(−1,12; 0,52; −1,40)` | `(0,5600; 1,0400; 1,0400)` | 42 | 4 | 3.172 |
| `roda_td` | `(1,12; 0,52; 1,35)` | `(0,5600; 1,0400; 1,0400)` | 42 | 4 | 3.172 |
| `roda_te` | `(−1,12; 0,52; 1,35)` | `(0,5600; 1,0400; 1,0400)` | 42 | 4 | 3.172 |
| `torre` | `(0; 2,03; 0,55)` | `(0,6800; 0,3900; 0,6800)` | 3 | 2 | 632 |
| `torre/arma_d` | `(0; 0,42; 0)` | `(0,7500; 0,4200; 1,0096)` | 7 | 4 | 484 |
| `torre/arma_d/canos` | `(0; 0; 0)` | `(0,2460; 0,2423; 0,7200)` | 8 | 2 | 1.128 |
| **Total** | **9 nós idênticos** | | **mesmas peças** | **35 → 35** | **31.516 → 31.516 (+0)** |

- GLB: `1.524.856` → `3.341.312` bytes (textura embutida).

### Razor — `razor.glb` (13 materiais, 47 superfícies, 9 nós)

| Nó | Pivô local (m) | Caixa `size` (m) | Peças | Superf. | Triângulos |
|---|---|---|---:|---:|---:|
| `chassi` | `(0; 0; 0)` | `(2,5500; 1,6187; 5,4559)` | 68 | 6 | 5.672 |
| `detalhes` | `(0; 0; 0)` | `(2,7600; 1,7311; 5,9650)` | 216 | 7 | 26.172 |
| `roda_fd` | `(1,08; 0,53; −1,46)` | `(0,5500; 1,0600; 1,0600)` | 46 | 4 | 3.756 |
| `roda_fe` | `(−1,08; 0,53; −1,46)` | `(0,5500; 1,0600; 1,0600)` | 46 | 4 | 3.756 |
| `roda_td` | `(1,12; 0,53; 1,36)` | `(0,6700; 1,0600; 1,0600)` | 46 | 4 | 3.756 |
| `roda_te` | `(−1,12; 0,53; 1,36)` | `(0,6700; 1,0600; 1,0600)` | 46 | 4 | 3.756 |
| `torre` | `(0; 1,70; 0,50)` | `(0,6800; 0,5717; 1,1350)` | 13 | 4 | 3.016 |
| `torre/arma_d` | `(0,27; 0,40; −0,08)` | `(0,3631; 0,2925; 1,5433)` | 35 | 7 | 4.044 |
| `torre/arma_e` | `(−0,27; 0,40; −0,08)` | `(0,3631; 0,2925; 1,5433)` | 35 | 7 | 4.044 |
| **Total** | **9 nós idênticos** | | **mesmas peças** | **47 → 47** | **57.972 → 57.972 (+0)** |

- GLB: `2.301.696` → `4.135.640` bytes (textura embutida).

## 3. Materiais: antes → depois

Valores lidos do GLB importado no Godot. Onde a cor base agora vem da textura assada, a cor sRGB indicada é a do material de origem gravada no atlas. `coat` = verniz (`KHR_materials_clearcoat`); como no Buggy, o importador nativo do Godot 4.6.1 mantém `clearcoat_enabled = false` até a Etapa 3 ativá-lo — as fotos já mostram o ganho sem verniz ativo, e o verniz é bônus quando ligado.

**Mini Tanque** (5 materiais, 5 preservados; nenhum emissivo novo)

| Material | Cor base sRGB | Metallic | Roughness | Observação |
|---|---|---|---:|---|
| `Mat_Armor_Blue` | `#2A589C` (igual) | 0,45 → **0,12** | 0,42 → 0,43 | pintura; `coat 0,65/0,16` |
| `Mat_Metal_Gunmetal` | `#4A4E54` → `#4A505A` | 0,85 → 0,86 | 0,45 → 0,38 | casco inferior, coluna, turbina |
| `Mat_Metal_Steel` | `#8A8F96` → `#9CA3AE` | 0,90 → 0,90 | 0,35 → 0,29 | aço das esteiras, aros, rebites |
| `Mat_Accent_Dark` | `#141619` → `#2D323B` | 0,20 → **0,78** | 0,60 → 0,44 | passa a ler como metal escuro, não borrão preto |
| `Mat_Rubber_Tire` | `#1E1F22` → `#1D1F24` | 0,00 → 0,00 | 0,88 → 0,90 | fosco, `spec 0,35` |

**Sedã / Interceptador** (7 materiais, 7 preservados; 1 emissivo existente intacto)

| Material | Cor base sRGB | Metallic | Roughness | Observação |
|---|---|---|---:|---|
| `Mat_Armor_Orange` | `#C9461C` (igual) | 0,40 → **0,12** | 0,42 → 0,42 | pintura laranja; `coat 0,65/0,16` |
| `Mat_Metal_Gunmetal` | `#4A4E54` → `#4A505A` | 0,85 → 0,86 | 0,45 → 0,38 | para-lamas, para-choque, suportes |
| `Mat_Accent_Dark` | `#141619` → `#2D323B` | 0,20 → **0,78** | 0,60 → 0,44 | grades, peças internas |
| `Mat_Glass_Dark` | `#22364A` → `#1A2B3C` | 0,65 → **0,00** | 0,12 → 0,10 | vidro não metálico; `coat 0,70/0,06` |
| `Mat_Metal_Steel` | `#8A8F96` → `#9CA3AE` | 0,90 → 0,90 | 0,35 → 0,29 | aço |
| `Mat_Rubber_Tire` | `#1E1F22` → `#1D1F24` | 0,00 → 0,00 | 0,88 → 0,90 | fosco |
| `Mat_Light_Amber` | `#FFA21F` (igual) | 0,00 (igual) | 0,30 (igual) | **emissivo intacto:** emissão `(1,0; 0,33; 0,01) × 1,60` |

**Razor** (13 materiais, 13 preservados; 3 emissivos existentes intactos)

| Material | Cor base sRGB | Metallic | Roughness | Observação |
|---|---|---|---:|---|
| `Mat_Armor_Silver` | `#A3ABB5` → `#AEB6C2` | 0,95 → **0,24** | 0,25 → 0,36 | prata continua prata, sem virar espelho/grafite; `coat 0,65/0,15` |
| `Mat_Armor_Silver_Dark` | `#6E757E` → `#737B86` | 0,92 → **0,32** | 0,32 → 0,38 | painéis secundários; `coat 0,50/0,18` |
| `Mat_Fuel_Red` | `#B3261A` → `#BA281C` | 0,35 → **0,12** | 0,38 → 0,38 | tambores de combustível; `coat 0,62/0,16` |
| `Mat_Iron_Dark` | `#2C2F34` → `#353A42` | 0,75 → 0,84 | 0,48 → 0,40 | ferro |
| `Mat_Metal_Steel` | `#8A8F96` → `#9CA3AE` | 0,90 → 0,90 | 0,35 → 0,29 | aço |
| `Mat_Burnt_Copper` | `#B4632C` (igual) | 0,85 → 0,85 | 0,35 → 0,35 | cobre queimado |
| `Mat_Tooth_Steel` | `#E9ECEF` (igual) | 0,85 → 0,88 | 0,20 → 0,22 | dentes da mandíbula |
| `Mat_Bone` | `#D9CDB2` → `#DDD1B6` | 0,00 → 0,00 | 0,62 → 0,62 | caveira |
| `Mat_Glass_Dark` | `#141C26` → `#15202B` | 0,65 → **0,00** | 0,10 → 0,10 | vidro; `coat 0,70/0,06` |
| `Mat_Rubber_Tire` | `#1E1F22` → `#1D1F24` | 0,00 → 0,00 | 0,88 → 0,90 | pneus |
| `Mat_Light_Eye` | `#FF5A1E` (igual) | 0,00 (igual) | 0,30 (igual) | **emissivo intacto:** `(1,0; 0,16; 0,01) × 2,60` |
| `Mat_Light_Tail` | `#C4120C` (igual) | 0,00 (igual) | 0,30 (igual) | **emissivo intacto:** `(1,0; 0,01; 0,005) × 0,70` |
| `Mat_Pilot_Blue` | `#4AA8FF` (igual) | 0,00 (igual) | 0,30 (igual) | **emissivo intacto:** `(0,08; 0,35; 1,0) × 2,20` |

Todos os tons não emissivos foram mantidos na mesma família (azul, laranja, prata, vermelho, vidro escuro); os ajustes de hex são de poucos níveis na maioria, com o maior deslocamento no `Mat_Accent_Dark` (`#141619` → `#2D323B`, +25 a +34 por canal) para o metal escuro ler como material e não como borrão preto — mesmo critério do Buggy aprovado, cujo `chassi` também clareou (`#262830` → `#3E4654`). Nenhum emissivo foi acrescentado ou alterado.

## 4. Leitura visual (mesma câmera, mesma cena e luz)

- **Tanque:** o azul deixa de estourar em branco/azul-preto e aparece com gradiente suave; blinded plates, coluna da torre e turbina separam chumbo de aço; parafusos e frestas das saias ganham sombra de contato; a base e os elos pegam poeira discreta. Na sombra plena o azul continua legível.
- **Sedã:** o laranja fica mais denso e aveludado; para-lamas, capô e para-choque deixam de se confundir em marrom/preto; grade, barras, faróis âmbar e pneus se destacam; o cinza do para-choque dianteiro deixa de parecer plástico.
- **Razor:** o prata metálico demais (0,95) que ficava quase preto na sombra vira prata claro com brilho suave; mandíbula, dentes, espinhos, caveira, tambores vermelhos e cobre leem separados; lanternas, olho e chama piloto mantêm exatamente o brilho original.
- **Efeitos da arena:** nas fotos amplas aparecem anéis/efeitos móveis da própria arena (inclusive a forma roxa na foto de sombra, já presente no `antes`); são da cena, não dos modelos. Câmera e luz são as mesmas dos arquivos `antes`.

## 5. Testes no Godot 4.6.1 (modelos finais importados)

| Teste | Comando | Resultado |
|---|---|---|
| Mira | `--headless --path jogo --script res://testes/mira.gd` | **13 ok, `FIM falhas=0`** |
| Colisões | `--headless --path jogo --script res://testes/colisoes.gd` | **6 ok, `FIM falhas=0`** |
| Razor | `--headless --path jogo --script res://testes/razor.gd` | **18 ok, `FIM falhas=0`** |

- O teste `razor.gd` em headless emite `Parameter "material" is null` do renderizador **dummy** (`material_get_instance_shader_parameters`). Isso já acontecia com os GLBs originais: rodei o mesmo teste numa cópia limpa de `65d82e7` e ela teve 8 ocorrências contra 7 nos modelos novos; os 18 `ok` e `falhas=0` são iguais. Não é erro novo dos modelos.
- Também são pré-existentes os avisos de UID da textura externa de grama (`assets/plantas/psx/grass_01_medium.glb`) e o aviso de recursos em uso ao encerrar o `colisoes.gd`.

## 6. O que não pôde ser verificado

- O verniz (`KHR_materials_clearcoat`) não é ativado pelo importador nativo do Godot 4.6.1; fica gravado no GLB para a Etapa 3. As capturas são com o importador padrão, sem verniz ativo.
- Sem teste em celular físico; as capturas são de PC (1600×900).
- Não abri o jogo manualmente em janela para jogar uma partida; a validação é a importação real do projeto, as capturas na arena via `carro.gd` real e os três testes automáticos.

## 7. Arquivos alterados e gerados

- Código de arte (não commitado): `arte/tanque.py` (helpers compartilhados por `exec` com os outros dois), `arte/interceptador.py`, `arte/razor.py`.
- Modelos reexportados: `jogo/modelos/tanque.glb`, `interceptador.glb`, `razor.glb`.
- O import do Godot extraiu as texturas embutidas ao lado dos GLBs: `tanque_tanque_acabamento.png`, `interceptador_interceptador_acabamento.png`, `razor_razor_acabamento.png` (`2048×2048` RGB) e seus `.import`.
- Relatório, folhas comparativas, fotos e auditorias nesta pasta `proposta_visual/acabamento/`.
- Nenhuma cena, luz, script de gameplay, física ou constante foi alterada. Nenhum commit feito. O `--import` reescreveu temporariamente finais de linha de `.import` em `jogo/menu/`; esses arquivos foram restaurados ao estado do git (sem diferença).
