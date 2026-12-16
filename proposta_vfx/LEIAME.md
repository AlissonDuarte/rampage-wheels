# Efeitos de tiro: como integrar

Clarão, rastro, cápsulas, impacto por superfície, foguete com fita e **fumaça em cada arma**. Cores, tamanhos e tempos do `ARTE.md` estão em `scripts/tiro_arte.gd`. Fotos em `exemplos/`.

## Integrar em 3 passos

1. Copie `scripts/`, `shaders/`, `texturas/` e `addons/` para dentro de `jogo/`. Nenhum nome bate com arquivo existente.
2. Na raiz do repositório: `git apply proposta_vfx/integracao.patch`. Ele foi feito sobre `d49a291` e mexe só em `combate.gd`, `carro.gd` e `inimigo.gd`. Se `combate.gd` já mudou, faça à mão pela tabela abaixo.
3. Abra o projeto uma vez no editor (ou rode `--headless --import`), para o Godot registrar as classes do Muzzlux e importar o atlas.

## Pontos de integração

| Onde | O que muda |
|---|---|
| `combate.gd` topo e `_ready` | `var vfx := EfeitosTiro.new()`; `vfx.jogador = carro`; `add_child(vfx)`; um `AudioStreamPlayer3D` "foguete_voo" em cada `vfx.nos_foguete()` (toca e para sozinho) |
| `combate.gd` `remover_alvos` | `vfx.limpar()` no lugar dos `queue_free` das balas |
| `combate.gd` `disparar` | saem as esferas e `clarao()`; entra `vfx.rastro(tipo, de, direcao, velocidade, duracao, autor)`. O projétil guarda `pos`, `tipo` e `rastro` em vez de `no` |
| `combate.gd` `_physics_process`, ao bater | `vfx.impacto(tipo, rastro, pos, normal, Superficies.de(bate, veiculo), alvo ou null, autor)` **antes** de `causar()` |
| idem, sem bater | míssil: `vfx.mover(rastro, pos, vel)` a cada passo; fim do tempo: `vfx.acabar(rastro)` |
| `carro.gd` `_atirar` | um `vfx.disparo(tipo, boca, direcao, self, lado, arma)` por tiro, e `vfx.atirador_local = mira.ativa`. Sai o `combate.clarao` da espingarda |
| `carro.gd`, início da recarga do tanque | `vfx.fumegar(self, "chumbo", lado, dados.recarga)` |
| `inimigo.gd`, antes de `disparar` | `vfx.disparo("metralha", boca, direcao, self, 1, _torre)` |

`tipo` é `"metralha"`, `"chumbo"` ou `"missil"`; `lado` é -1 (esquerda) ou 1. `rastro()` devolve -1 quando a bala não ganha traço (no sedã, só 1 a cada 2 tiros no PC e 1 a cada 4 no celular); repasse o -1 normalmente.

**Superfície.** `superficies.gd` deduz o material pela forma da colisão e pela região desta arena. Para outra arena, ou para corrigir um objeto, marque o corpo: `corpo.set_meta("superficie", &"madeira")`. A marca tem prioridade.

## Como fica leve

- Um `MultiMesh` por tipo de efeito, criado uma vez. Um tiro escreve números na próxima vaga e o shader anima; nenhum nó nasce por bala.
- São 28 nós fixos no PC (inclui os sons dos foguetes). Reserva vazia não é desenhada.
- Perfil do celular automático (`OS.has_feature("mobile")`). Para ver no PC: `vfx.perfil = 1` antes do `add_child`.

## Onde me afastei do ARTE.md (tudo em constantes)

| Item | ARTE.md | Aqui | Motivo |
|---|---|---|---|
| Cápsulas | sem colisão, 420/580 ms | quicam, 1,05/1,15 s | o dono pediu quique, e em 420 ms não chegam ao chão. `QUIQUE := false` volta ao ARTE |
| Clarão na câmera do atirador | reduzir a 65% | 65% de opacidade, com a frente mais larga | a torre tapava o clarão inteiro (`CLARAO_FRENTE`) |
| Fita do foguete | 42% | 72% | some contra a areia (`FITA.opaca`) |
| Tufos do foguete no disparo | 3/1 de 0,55 m | substituídos pela seção "Fumaça no disparo" | as duas tabelas se somariam |
| Água e lama | não constam | derivadas de neve e grama | o mapa tem as duas; a arte precisa validar |

**Muzzlux Lite:** usado em rocha, metal e madeira, em contatos do jogador a até 20 m da câmera e com alvo quase parado (`MUZZLUX_ATE`, 0 desliga). De longe os fragmentos dele somem, e ele não acompanha carro em movimento; aí entram os próprios. O pacote não foi alterado: `impacto_muzzlux.gd` só ajusta cores, tempos e o descarte fora da tela. Sem a pasta dele, tudo funciona. Licença MIT em `addons/muzzlux_fx/LICENSE.txt`: mantenha e cite gennai nos créditos.

## Testado (cópia separada, Godot 4.6.1, GTX 1650, 1280×720)

- Instalação limpa pelos 3 passos, com e sem o Muzzlux. Sem erro de script.
- Forward+ e Mobile, perfis PC e celular. No Compatibility, só conferi que aparece.
- Três armas de lado e na câmera do atirador, carro andando a 77–112 km/h, alvos a 14, 40 e 68 m.
- 30 quadros/s: 30 tiros, 30 quadros com clarão.
- Combate automático do jogo, uma rodada, antes e depois: mesmos resultados (alvos destruídos, nitro, renascimento), com diferença só do sorteio dos tiros.
- Custo com 4 sedãs, 2 tanques e 2 buggies atirando juntos: placa de vídeo até +0,12 ms no Forward+ e sem diferença mensurável no Mobile; física +0,3 a +0,7 ms; nós constantes. Parado: zero.
- CPU por chamada: `disparo` 0,10 ms (com cápsula), `impacto` 0,04 ms, `rastro` 0,01 ms.

## Não testado

- **Celular de verdade.** O perfil e o renderizador Mobile rodaram no PC.
- Som do foguete de ouvido (rodei sem áudio), tela ultrawide e cada superfície em combate real. As superfícies foram vistas lado a lado, e a detecção, conferida por raios em 9 pontos e 6 regiões.

## Achado no jogo atual (não mexi)

O sedã dispara **15 tiros/s, não 20**: 30 tiros em 2 s, também no jogo sem este módulo. Em `carro.gd` `_armas`, três passos de 1/60 não zeram exatamente 0,05 s e o tiro espera o quarto. Trocar `_cadencia <= 0.0` por `_cadencia <= 0.001` deve corrigir, mas aumenta o dano por segundo em um terço: é decisão de balanceamento.

## Refazer o atlas

`python arte/gerar_atlas.py` (precisa de Pillow).
