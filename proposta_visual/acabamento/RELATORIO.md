# Acabamento Visual · Buggy (`carro.glb`)

**Estrutura 100% preservada, acabamento refeito.** Nenhuma peça foi removida, fundida, movida, engrossada, alargada ou substituída por pintura. Todos os 393 elementos 3D originais (rebites, frestas laterais, aletas traseiras, pás da turbina, anéis, cravos dos pneus, molas, mangueiras, antena e parafusos) permanecem em malha, com as cores originais do Buggy.

- Folha comparativa completa: [comparacao_buggy_antes_depois.png](comparacao_buggy_antes_depois.png)
- Perto · Frente: [antes_perto_frente.png](antes_perto_frente.png) → [depois_perto_frente.png](depois_perto_frente.png)
- Perto · Trás: [antes_perto_traseira.png](antes_perto_traseira.png) → [depois_perto_traseira.png](depois_perto_traseira.png)
- Mesmo enquadramento de `proposta_visual/antes`: [antes_frente_arena.png](antes_frente_arena.png) → [depois_frente_arena.png](depois_frente_arena.png) · [antes_traseira_arena.png](antes_traseira_arena.png) → [depois_traseira_arena.png](depois_traseira_arena.png)
- Sombra plena do cânion (correção do preto na sombra): [antes_sombra.png](antes_sombra.png) → [depois_sombra.png](depois_sombra.png)

## 1. Comprovação de estrutura idêntica (medida no Godot 4.6.1)

Comparação direta entre o `carro.glb` original (`553eb99`) e o novo `carro.glb` importado no Godot:

| Nó | Pivô local (m) | Desvio de pivô | Caixa delimitadora `size` (m) | Desvio máx. AABB | Peças 3D (antes → depois) | Superfícies (antes → depois) | Triângulos (antes → depois) |
|---|---|---:|---|---:|---:|---:|---:|
| `corpo` | `(0,0000; 0,0000; 0,0000)` | `0,0000 m` | `(3,1600; 2,0800; 4,4350)` | `0,00 mm` | `143 → 143` | `9 → 9` | `16.100 → 17.940` (`+1.840`) |
| `roda_fd` | `(1,2400; 0,6200; -1,1200)` | `0,0000 m` | `(0,6784; 1,2742; 1,3410)` | `0,00 mm` | `53 → 53` | `5 → 5` | `3.468 → 3.964` (`+496`) |
| `roda_fe` | `(-1,2400; 0,6200; -1,1200)` | `0,0000 m` | `(0,6784; 1,2742; 1,3410)` | `0,00 mm` | `53 → 53` | `5 → 5` | `3.468 → 3.964` (`+496`) |
| `roda_td` | `(1,3200; 0,7400; 1,1200)` | `0,0000 m` | `(0,7704; 1,5218; 1,6038)` | `0,00 mm` | `53 → 53` | `5 → 5` | `3.484 → 4.028` (`+544`) |
| `roda_te` | `(-1,3200; 0,7400; 1,1200)` | `0,0000 m` | `(0,7704; 1,5218; 1,6038)` | `0,00 mm` | `53 → 53` | `5 → 5` | `3.484 → 4.028` (`+544`) |
| `torre` | `(0,0000; 1,3200; 0,8200)` | `0,0000 m` | `(0,9200; 1,2300; 0,9200)` | `0,00 mm` | `16 → 16` | `6 → 6` | `1.236 → 1.428` (`+192`) |
| `torre/arma_d` | `(0,8200; 0,7200; -0,0800)` | `0,0000 m` | `(0,9280; 0,7750; 1,8100)` | `0,00 mm` | `11 → 11` | `5 → 5` | `1.964 → 2.220` (`+256`) |
| `torre/arma_e` | `(-0,8200; 0,7200; -0,0800)` | `0,0000 m` | `(0,9280; 0,7750; 1,8100)` | `0,00 mm` | `11 → 11` | `5 → 5` | `1.964 → 2.220` (`+256`) |
| **Total** | **8 nós idênticos** | **`0,0000 m`** | **Caixas idênticas** | **`0,00 mm`** | **`393 → 393`** | **`45 → 45`** | **`35.168 → 39.792` (`+4.624` / `+13,1%`)** |

- **Por que os triângulos subiram `+4.624` (`+13,1%`):** no script original, toda peça `< 0,50 m` (tronco do atirador, banco, viseiras, ponteiras de escape, copos de farol, miras, raios das rodas, ogivas) tinha o chanfro existente rebaixado para **1 segmento** (`45°` chapado). Essas peças passaram a usar **2 segmentos** mantendo exatamente a mesma largura de chanfro (os 144 cravos pequenos de borracha fosca mantiveram 1 segmento suavizado para poupar ~9.200 triângulos).

## 2. Acabamento PBR e correção do preto na sombra

Os 10 materiais originais foram mantidos separados (`StandardMaterial3D`), corrigindo a carga metálica excessiva na pintura e no vidro:

| Material | Papel no Buggy | Cor base sRGB | Metallic (antes → depois) | Roughness (antes → depois) | Clearcoat no GLB (`KHR_materials_clearcoat`) | Emissão |
|---|---|---|---:|---:|---|---|
| `pintura` | Casco, capô, para-lamas, tronco/capacete do atirador, raios | `#1E5CD6` | `0,55 → 0,12` | `0,28 → 0,40` | `0,65 / 0,16` | — |
| `pintura_escura` | Cofres laterais, tampa traseira, pedestal da torre, tubos dos lançadores | `#183E94` | `0,55 → 0,12` | `0,35 → 0,44` | `0,45 / 0,20` | — |
| `laranja` | Faixas, capacete do motorista, ogivas, molas, cubos, antena | `#F48E1E` | `0,30 → 0,10` | `0,40 → 0,38` | `0,62 / 0,16` | — |
| `chassi` | Chassi, para-choque, aletas, frestas, bocais traseiros, miras | `#3E4654` | `0,60 → 0,86` | `0,50 → 0,38` | desligado | — |
| `aco` | Gaiola, aros, anéis, escapamentos, braços, rebites | `#B4BCC6` | `0,90 → 0,90` | `0,32 → 0,28` | desligado | — |
| `bronze` | Cúpula da turbina, ponteiras de escape | `#AC6E40` | `0,75 → 0,85` | `0,42 → 0,35` | desligado | — |
| `borracha` | Pneus e 144 cravos em V | `#1D1F24` | `0,00 → 0,00` | `0,92 → 0,90` | desligado (`spec 0,35`) | — |
| `visor` | Para-brisa, viseiras e lentes das miras | `#66D4FF` | `0,60 → 0,00` | `0,08 → 0,10` | `0,70 / 0,08` | — |
| `farol` | 2 faróis dianteiros | `#FFECB0` | `0,00 → 0,00` | `0,30 → 0,20` | desligado | `3,0` |
| `lanterna` | 2 lanternas traseiras | `#FF3424` | `0,00 → 0,00` | `0,30 → 0,20` | desligado | `2,4` |

> Nota para a Etapa 3 (Godot Engineer): o exportador glTF do Blender grava `KHR_materials_clearcoat` e `KHR_materials_specular` no `carro.glb`, mas o importador nativo de cena do Godot 4.6.1 mantém `clearcoat_enabled = false` por padrão até ser ativado em script/importação da Etapa 3. Mesmo sem clearcoat ativo no importador padrão, a redução de `metallic` (`0,55 → 0,12` na pintura e `0,60 → 0,00` no visor) e o gunmetal `#3E4654` (`metallic 0,86`) já eliminam os blocos pretos na sombra.

## 3. Sombreamento, oclusão de frestas e realce de quinas

- **Correção de artefatos de sombreamento:** removido o ruído aleatório por canto de face (`random.random()` por loop no `carro.py` antigo), que criava manchas triangulares/quadriculadas nos capacetes e escapamentos; ajustado o ângulo de suavização (`52°` em caixas/cilindros com **`Weighted Normal`** `weight=100, keep_sharp=True`, eliminando normais estufadas nos painéis planos; `68°` em anéis/tubos/esferas, eliminando as facetas hexagonais nos anéis de aço).
- **Textura assada (`2048×2048` sRGB compartilhada pelos 8 materiais não emissivos):**
  - **Oclusão nas frestas (Cycles AO, 48 amostras, raio `0,38 m`, faixa `0,54..1,00`):** sombra de contato suave sob para-lamas, parafusos da torre, rebites, frestas laterais, aletas do motor, anéis dos lançadores, pás da turbina e cravos dos pneus.
  - **Realce sutil nas quinas (`#FFE8CF`, `8%–17%`):** calculado analiticamente na crista central dos chanfros (zero ruído, zero vazamento nos painéis planos) e cancelado dentro de cavidades.
  - **Gradiente vertical (`0,90..1,05`) e poeira leve na base (`#D8A873`, até `Z = 0,62 m`):** assenta a parte baixa e os pneus na areia sem lavar o azul-cobalto.

## 4. Verificação no Godot

- Cenas, iluminação, scripts de gameplay e física intocados; nenhum commit realizado.
- Testes automatizados executados em modo `--headless`: `mira.gd` (`falhas=0`), `colisoes.gd` (`falhas=0`) e `razor.gd` (`falhas=0`).
