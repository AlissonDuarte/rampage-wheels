# Clash of Cars · Etapa 2
**Quatro modelos entregues para revisão.** Todos respeitam os três tetos de custo. Os 45 nós mantêm nomes, relação pai–filho, rotação, escala e posição local do original de `7286410` (tolerância de posição de 1 mm). Não houve alteração de gameplay, cenas ou iluminação do projeto.

[Quarteto no Godot](godot_quarteto.png) · [Comparação de todas as vistas](prova.png)

## Custo por carro

| Modelo | Triângulos antes → depois | Chamadas antes → depois | Materiais antes → depois |
|---|---:|---:|---:|
| Buggy | 35.168 → 25.887 | 45 → 39 | 10 → 10 |
| Mini Tanque | 55.248 → 33.326 | 71 → 70 | 5 → 5 |
| Sedã | 31.516 → 23.660 | 35 → 26 | 7 → 6 |
| Razor | 57.972 → 28.758 | 47 → 32 | 13 → 12 |

Contagem direta de índices do GLB dividida por três. Chamadas estimadas por superfície na malha completa, sem passes extras de sombra. No tanque, contam 92 elos e dois MultiMesh. Cada elo passou de 176 para 88 triângulos e de três para duas superfícies.

## Mudanças por malha

Os números abaixo são triângulos por unidade. A folha de inspeção segue a mesma ordem dos carros. Cada par mostra frente e traseira em três quartos, primeiro sem luz, depois com material de estudo e por fim com as normais. Cada vista tem um PNG individual de 1280 × 720.

### Buggy
- `corpo` 16.100 → 10.895 · `torre` 1.236 → 1.312 · `arma_e/d` 1.964 → 2.048 cada.
- `roda_fe/fd` 3.468 → 2.396 cada · `roda_te/td` 3.484 → 2.396 cada.
- Casco, cofres, capô e tampa num perfil contínuo. Quatro arcos inteiros com chevrons dianteiros, gaiola mais grossa e turbina de seis pás. Faixa e grelha em tinta. Rebites soltos removidos. Os pneus de 0,65 e 0,75 m têm 16 blocos integrados cada.

### Mini Tanque
- `chassi` 3.492 → 4.638 · `detalhes` 10.088 → 1.744 · `torre` 1.268 → 1.528 · `turbina` 2.560 → 2.128 · `arma_e/d` 1.976 → 1.860 cada.
- `roda_e0..3/d0..3` 1.328 → 956 cada · `roda_e4..5/d4..5` 1.768 → 956 cada · `elo` 176 → 88.
- Dois volumes no casco, saia contínua por lado com rebites e fendas pintados, caixas com tampa pintada, lâmina com quatro dentes e ganchos integrados. Torre octogonal ampliada, visor e núcleo ciano. Eliminados antena e rebites das rodas. Sapata de 0,96 m. A inclinação traseira absorve a diferença de 7 cm entre pivô e centro do escape.

### Sedã
- `chassi` 5.616 → 4.068 · `detalhes` 10.968 → 7.464 · `torre` 632 → 392 · `arma_d` 484 → 628 · `canos` 1.128 → 1.700 · quatro rodas 3.172 → 2.352 cada.
- Teto integrado à cabine, grade de cinco barras, cápsulas de faróis, lâmina em V com seis presas, estribos contínuos e uma tomada de ar. Fendas e rebites das portas em tinta. Removidos pinos e chicote. Pneus de 0,56 m com 16 blocos e estepe a 88%.

### Razor
- `chassi` 5.672 → 3.856 · `detalhes` 26.172 → 10.030 · `torre` 3.016 → 2.760 · `arma_e/d` 4.044 → 1.228 cada · quatro rodas 3.756 → 2.414 cada.
- Teto, arcos e asa em grafite. Mandíbula de 13 pontas, rosto da caveira pintado com pupilas emissivas, quatro mangueiras e três aletas. Asa e difusor unidos por volume, seis lanternas vermelhas. Removidos microfuros em geometria e espinhos da torre. Pneus de 0,48 e 0,62 m com 18 blocos.

## Validação visual e limites

| Pintura | Alvo | Mediana visível sem luz | Projeção principal |
|---|---|---|---:|
| Buggy | #1E5CD7 | #1F5ED7 | 140 px/m |
| Mini Tanque | #2A589C | #2A589C | 129 px/m |
| Sedã | #C9461C | #CA481D | 140 px/m |
| Razor | #B4BECB | #AFB8C4 | 140 px/m |

Medição pela máscara do material de identidade em `corpo` ou `chassi` nas duas vistas sem luz. Desvio máximo por canal de 3,6%. Cada GLB contém uma imagem sRGB de 1024². As áreas simétricas e pequenos acabamentos reutilizam ilhas. Oclusão local por raios, gradiente de altura, realce quente de quina e poeira estão no albedo. Os emissivos usam cor própria. Densidade conferida pela razão de áreas UV/3D das superfícies pintadas. Microtriângulos degenerados de união não servem para aferir densidade.

**Ajustes ao guia.** Para impedir que os dois chanfros se cruzem, o arco de 90 mm do Buggy usa cerca de 43 mm por borda, ante 55 mm pedidos. A asa de 70 mm do Razor usa 32 mm, ante 45–55 mm. O limitador de sobreposição também atua nos encontros estreitos. Os volumes principais têm dois ou três segmentos, suavização a 40° e normais ponderadas. Há perfis contínuos, uniões booleanas e peças encaixadas na mesma malha, como aros, coletores e persianas. Nem todo encaixe é uma solda topológica. Alguns microdetalhes foram suprimidos ou simplificados em tinta. Não certifiquei individualmente cada medida secundária dentro de ±3%.

## Verificação no Godot

- A foto de 1920 × 1080 usa os GLBs importados e as esteiras do jogo em um estúdio temporário. O cenário do jogo permanece intacto. A importação, o menu em Forward+ e as capturas abriram sem erro ou aviso no registro final.
- `mira.gd`, `razor.gd` e `colisoes.gd` foram executados pelo console com `--headless --path jogo --script res://testes/<nome>.gd`. Os três terminaram com `FIM falhas=0` e código 0.
- A arena já avisava sobre o identificador da textura de grama. O teste do Razor já registrava material nulo no renderizador sem janela. Em colisões, recursos WAV às vezes ficam em uso ao sair. Reproduzi também com os GLBs originais, em um teste temporário com os mesmos modelos carregados em memória. Não identifiquei erro novo dos carros.
- Em `arte/`, executar cada gerador com Blender em segundo plano. Os quatro dependem de `oficina.py` e agora escrevem diretamente o GLB com o atlas. Arquivos .blend e renders antigos não foram regenerados. O Godot extrai os PNGs e metadados em `jogo/modelos/`.
- Não medi desempenho em celular, contraste de arena ou iluminação de garagem nesta etapa. Sem commit.
