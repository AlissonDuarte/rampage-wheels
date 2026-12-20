# Granada de mao low-poly (poder Granadas e Sobrecarga) — ART DIRECTOR

## Arquivos entregues
- **Modelo pronto p/ Godot:** `jogo/modelos/granada.glb` (`392,7 KB`, glTF 2.0 binario com texturas PBR `512x512` empacotadas dentro do `.glb`).
- **Script gerador Blender 5.3 (reprodutivel em background):** `arte/granada.py` (`blender --background --python arte/granada.py`).
- **Renders de conferencia (`768x768`) e copia do atlas de cor:**
  - `proposta_vfx/granada_3_4.png` (mesmo angulo 3/4 da referencia)
  - `proposta_vfx/granada_frente.png` (silhueta frontal completa: alavanca + corpo + anel)
  - `proposta_vfx/granada_topo.png` (vista superior: capuz, dorso escovado, anel bronze e 8 colunas de gomos)
  - `proposta_vfx/granada_atlas_cor.png` (copia de inspecao da BaseColor `512x512`)

## Metricas da malha e escala
| Item | Valor exato |
|---|---|
| Hierarquia no `.glb` | **1 unico `MeshInstance3D` (`Granada`)**, **1 primitiva / 1 surface**, **1 material PBR (`granada_pbr`)** = **1 draw call** |
| Geometria | **`1.789` vertices / `3.244` triangulos** (dentro da meta `<= 3.000-4.000` tris; normais ponderadas por area) |
| Origem / pivo | **`(0, 0, 0)` no centro geometrico da esfera dos gomos** (giro em voo equilibrado sem bambolear fora de centro) |
| Escala real (`1 un = 1 m`, `+Y` cima no Godot) | **Altura total `Y` = `9,12 cm`** (`-0,0349 m` na calota inferior ate `+0,0564 m` no capuz); diametro do corpo `Z` = `6,87 cm`; largura `X` c/ alavanca e anel = `7,86 cm` |
| Texturas PBR (`512x512`) | BaseColor sRGB + Metallic/Roughness Non-Color empacotadas no `.glb` (`island_margin = 0,010` / ~5 px para nao sangrar nos mipmaps distantes) |

## Acabamento visual (fiel a referencia)
- **Corpo e colarinho:** ferro pintado em verde-oliva (`#808C20` / `#6A7619`, `metallic 0,05`, `roughness 0,42`) dividido em **24 gomos retangulares curvos chanfrados** (3 faixas x 8 colunas, malha 100% em quads no topo sem vincos diagonais) + lascas discretas amarelo-oliva (`#B6C43C`) nos gomos superiores e **sulcos estreitos e profundos** com AO assado escuro (`#22280A`).
- **Capuz, rebite e alavanca lateral (`-X`):** perfil em U estampado que acompanha a curvatura esquerda do corpo; abas laterais e rebite redondo central em aco fosfatizado marrom-grafite escuro (`#524446`, `metallic 0,68`, `roughness 0,48`) e dorso/dobra superior com desgaste de **aco escovado claro** (`#C0BCC0`, `metallic 0,90`, `roughness 0,26`).
- **Pino e anel puxador (`+X`):** olhal lateral direito com **anel toroidal em bronze envelhecido** (`#7C5438` c/ reflexo `#BA8C66`, `metallic 0,85-0,93`, `roughness 0,25-0,36`) inclinado sobre o ombro direito.

## Integracao recomendada no Godot (`GODOT ENGINEER`)
- **Reuso de malha (custo mobile minimo):** carregar `res://modelos/granada.glb` uma unica vez (`static var`), extrair o `Mesh` do `MeshInstance3D` `Granada` (que ja traz o material `granada_pbr` na surface 0) e atribuir esse mesmo `Mesh` compartilhado a cada projétil `MeshInstance3D`, com `cast_shadow = SHADOW_CASTING_SETTING_OFF`, `visibility_range_end = 95.0` (mobile) / `140.0` (PC) e **sem `OmniLight3D`**.
- **Tamanho legivel em combate (10-50 m) e giro:** como o modelo esta em escala real (`9,12 cm`) e a esfera provisoria antiga tinha `0,40 m` de diametro (`radius = 0.2`), aplicar `scale = Vector3.ONE * 3.8` a `4.2` (`~35-38 cm` visiveis em 3a pessoa; ou `2.8-3.5x` conforme leitura nas fotos `1560x720`) e girar em voo ao redor da propria origem `(0,0,0)`: ex. `no.rotate_x(10.0 * delta)` + `no.rotate_z(5.5 * delta)`. Para destacar no deserto/sombra sem luz dinamica, opcionalmente somar `emission_enabled = true` muito leve (`#4A5412`, `multiplier = 0.18`) na copia unica do material compartilhado se ficar escura contra o asfalto.
- **Icone vetorial 2D (`Poderes.desenhar_icone` para `"granadas"`):** desenhar silhueta frontal reconhecivel — oval central dividido por 2 sulcos horizontais e 2 verticais na cor `FUNDO_ICONE` (grade de gomos), colarinho curto em cima, alavanca curva descendo a esquerda e pequeno aro circular a direita.

## Nao verificado
`granada.glb` foi auditado e renderizado no Blender 5.3 Cycles, mas ainda nao foi instanciado na cena do Godot 4.6.1 nem medido em iPhone 11 fisico. Nenhum `.gd` foi editado.
