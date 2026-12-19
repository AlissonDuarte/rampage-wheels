# Desempenho mobile — 19/12/2026

## Capturar no iPhone

A telemetria liga automaticamente em builds mobile, inclusive release. Segure **três dedos parados por 0,9 s**, encostados juntos (até 0,25 s entre eles), para abrir/fechar o painel. Também existe a flag de execução `--metricas` no PC. O gesto observa toques sem impedir dirigir/atirar; use com o carro parado. O painel permite escolher situação manual e salvar. Sem painel, grava automaticamente janelas de até 5 segundos por cena/situação.

No app **Arquivos > No meu iPhone > Rampage Wheels > logs**, envie `desempenho.txt` e `desempenho.jsonl` junto de `diagnostico.txt`. O TXT contém as últimas 48 janelas; JSONL preserva sessões, com rotação. Faça 15–20 s parado, 15–20 s dirigindo na areia, combate contra quatro bots (cinco carros ao todo) e use poderes. Marque a situação no seletor para comparar trechos completos: a classificação automática de combate só detecta projéteis/fogo presentes. Suspender o app fecha a janela sem contar o tempo em segundo plano.

FPS médio = frames/tempo real; mínimo = inverso do pior frame; 1% low = inverso da média do 1% de frames mais lentos (ao menos um frame). `--fixed-fps 60` fixa o delta da simulação e **não limita nem mede FPS real**. Draw calls (envios de desenho), primitivas, objetos e VRAM (memória estimada pelo renderizador) representam o último frame da janela. CPU é monitor amostrado do Godot. Censo uma vez por segundo: emissores habilitados/visíveis na árvore, orçamento configurado de partículas, luzes habilitadas e quantas têm sombra, players criados/tocando. Essas contagens não afirmam quantas partículas individuais ainda vivem nem quais luzes a GPU efetivamente desenhou. Zero pode significar contador indisponível; headless não mede GPU.

## Reproduzir no PC

`testes/perfil_mobile.gd` percorre quatro situações numa sequência curta com seed fixa. Use cópia de teste, janela sem foco e fora da tela. `--perfil-mobile` habilita os mesmos caminhos de densidade, partículas e visibilidade usados no celular; `--rendering-method mobile` sozinho não aplica os overrides de export mobile. O script fixa MSAA 2× e o atlas configurado `.mobile`. Exemplos em PowerShell (defina `$godot` para o executável console):

```powershell
& $godot --path <copia-do-jogo> --windowed --position -32000,-32000 --resolution 1560x720 --rendering-method mobile --fixed-fps 60 --script res://testes/perfil_mobile.gd -- --perfil-mobile --foto --saida=<pasta-absoluta>
```

Para isolar custos, há `--sombra=1024` e `--escala=0.85`. Cada resultado inclui quatro séries de 360 frames. A sequência testa o estado inicial frio (compilação de shaders incluída); repetir aquece o cache. Compare frio com frio ou aquecido com aquecido. Nenhuma dessas medidas garante desempenho no A13/iPhone 11.

Referências: [contadores do RenderingServer](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html), [escala de resolução](https://docs.godotengine.org/en/stable/tutorials/3d/resolution_scaling.html).

## Base inicial

GTX 1650, Vulkan Mobile, 1560×720, sem cap/vsync, MSAA 2×, escala 1, sombra 2048. Dados brutos e fotos em `antes/`. Outro teste Godot headless começou durante esta execução: há interferência possível de CPU; os números são diagnósticos, não prova de ganho. O primeiro combate também compilou shaders (pior frame 838 ms). Uma referência aquecida será usada nas comparações.

O export iOS já habilita acesso a `user://` pelo app Arquivos; não precisa mudar assinatura nem preset para enviar os relatórios.

## Otimização (segundo commit)

Mudanças medidas em sequência: `base_quente` → `sombra1024` (só atlas) → `escala085` (só escala, mantém sombra) → `otimizado` (suspensão de emissores decorativos longe da câmera, minimapa a 10 Hz, reconstrução de marcas a 30 Hz com buffer 96 em vez de 220 fatias por roda). Dados de cada etapa ficam nas respectivas pastas. Nada muda o tick de física, alcance/dano/controles, inteligência dos bots ou regras do minimapa.

| Etapa / situação | Frame real médio (ms) | GPU render média (ms) | Memória de vídeo (MiB) | Orçamento de partículas emitindo |
|---|---:|---:|---:|---:|
| Base aquecida, parado | 4,53 | 2,95 | 298,3 | 1962 |
| Sombra 1024, parado | 3,83 | 2,95 | 292,3 | 1962 |
| Escala 0,85, parado | 3,70 | 2,37 | 282,9 | 1962 |
| Emissores/UI, parado | 3,92 | 2,37 | 282,9 | 54 |
| Base aquecida, combate | 10,65 | 4,01 | 502,9 | 2396 |
| Sombra 1024, combate | 10,18 | 3,70 | 497,1 | 2412 |
| Escala 0,85, combate | 9,85 | 3,04 | 487,7 | 2412 |
| Emissores/UI, combate | 9,64 | 3,03 | 486,1 | 504 |

Os estados de combate podem divergir por aleatoriedade/ordem de eventos. O custo GPU e a memória diminuíram; o ganho de FPS/CPU **não está isolado** por causa do processo headless paralelo e dos picos de compilação/primeiro uso. Parado, manter o censo/suspensão custa um pouco de CPU neste PC; a redução importante é o orçamento de simulação remota de partículas, não uma aceleração comprovada do frame. Em `otimizado`, combate: média 103,7 FPS, 1% low 26,8 FPS, pior frame 78,3 ms. Ainda há engasgos; não afirmo 60 estáveis.

Em mobile real, a escala começa em 0,85, desce em passos de 0,05 até 0,75 após duas janelas de aproximadamente 2 s acima de 19 ms/frame, e recupera após seis abaixo de 16,9 ms/frame. Há espera após carregar, retornar do fundo e trocar escala. Vsync padrão permanece, limite 60 FPS só no mobile real. A interface 2D fica nítida na resolução nativa. No benchmark com `--fixed-fps`, a adaptação fica desligada para comparar escala fixa. O teste `qualidade_mobile.gd` verifica limites, histerese e parar/retomar partículas por distância/visibilidade.

### Auditoria e decisões

- Renderizador: `mobile` já era override correto de iOS. MSAA valor 1 significa **2×**, PC valor 2 significa 4×; mantidos. Atlas mobile 2048→1024. Filtro de sombra mobile baixo já existia; sol já usa duas cascatas, até 70 m mobile, sem SSAO na arena.
- Anisotropia: o valor de enum 4 atual corresponde a 16×, não 4×; mantida para não alterar leitura das estradas sem ensaio específico. Escala usa bilinear; FSR tem custo próprio e ficou como alternativa a avaliar no aparelho. ASTC/ETC2 já habilitados; confirmar formato efetivo no export iOS requer build/aparelho, não foi feito aqui. `export_presets.cfg` auditado e preservado (inclui Arquivos e exclui testes).
- Partículas: GPU preservada; não mover carga para CPU. Binbun já tem malhas de esfera simplificadas e 24 partículas por círculo/6 por esfera no mobile. Agora os emissores decorativos distantes/ocultos deixam de emitir, com histerese e verificação a cada 0,25 s; partículas vivas terminam sua vida. Neve distante também para. Chamas/tiros/cortina/fumaça de pneus não entram nesse corte. Pools de tiros/cápsulas/flash/impactos e ausência de luzes de tiro no mobile já existiam.
- Geometria: arena já junta materiais por blocos, vegetação usa MultiMesh/limites por distância. Colisões e raycasts de tiro/rodas/bots preservados para não alterar gameplay. Bots já escalonam percepção por tempo de reação e têm só quatro rivais neste ensaio; não foi encontrado motivo para reduzir frequência de física/IA.
- Minimap: só redesenho 10 Hz no mobile; `visiveis()` continua calculando regras atuais. Marcas: buffer menor e reconstrução 30 Hz; nenhuma criação de nó por roda. Faíscas já têm pool e quantidade mobile reduzida. Explosões e alguns efeitos de primeiro uso ainda alocam nós: possível origem dos picos, exigem perfil no iPhone antes de reescrever seus ciclos de vida.
- Garagem: ambiente/spotlights e materiais preservados nesta tarefa. Telemetria registra também menu, mas o ensaio de quatro situações mede arena. O custo da garagem não foi comparado separadamente.

Capturas de qualidade/legibilidade: `antes/*.png` e `otimizado/*.png`; 1560×720 no PC, escala final 0,85. Não há inspeção em tela de iPhone nem ensaio térmico/sustentado.

## Toque (terceiro commit)

Corrigido acelerador/gatilho/nitro presos ao iOS cancelar toques, suspender o app ou perder foco. Pressionar a GUI de pausa/diagnóstico não dispara comandos no jogo atrás dela; soltar continua sendo tratado mesmo sobre uma GUI. Posição, zona morta, curva do analógico e sensibilidade de mira foram preservadas: não há evidência de aparelho para retuná-las. Entrada e redesenho de cada evento continuam imediatos; só atualização visual periódica de anéis/munição é limitada a 30 Hz (antes redesenhava todos os botões a cada frame).

Teste `toque.gd`: inclui analógico, tiro/nitro simultâneos, pausa, mira, poder e seus tempos, botões sem sobreposição, cancelamento do sistema, release sobre popup e bloqueio de arma atrás do popup. Perfil depois: `toque/perfil.json`. Parado passou de 3,92 para 3,35 ms/frame, GPU 2,37→2,41 ms; combate 9,64→8,79 ms, GPU 3,03→3,42 ms. Com a interferência de CPU e estados de combate distintos, são observações, não ganho isolado atribuído ao toque. Latência ponta a ponta e conforto no iPhone não medidos.

## Phantom mobile (quarto commit, escopo corrigido pelo dono)

**Versão final:** somente o Phantom no mobile recebe ajustes de áudio. Phantom no menu é o nome interno Interceptador, sedã de metralhadora com `calmo=true`. PC e os outros três carros permanecem no caminho original de fontes, volumes, curvas, atenuação e buses. O plano de mixagem global foi retirado antes do commit para respeitar a correção do dono. O pool global continua em 40; não foram aplicados os ganhos globais de Efeitos/UI/Música nem um compressor novo no Master. `mixagem/` contém uma exploração descartada; não representa a versão entregue.

Segui a seção Phantom da especificação `jogo/sons/MIXAGEM.md`: trim adicional -3 dB no motor, -10 dB no solo, teto de rolamento/derrapagem 0,35, rampa 150 ms. Somando o perfil calmo que já existia, lenta fica -4,5 dB e forte -6 dB em relação aos motores padrão. Fontes originais preservadas: `motor_sedan_lento.wav`, `motor_sedan.wav`, `pneu_terra.wav`. Nenhum WAV novo foi colocado no jogo.

Os buses PhantomMotor/PhantomMotorRemoto/PhantomSolo enviam para um submix próprio e depois Mundo. Solo tem passa-altas 180 Hz e passa-baixas 4,2 kHz; não filtra outros carros. RMS real do motor local aciona ducking (abaixamento automático) de até 5 dB só no solo Phantom, ataque 40 ms/release 250 ms. Compressor 2:1/-12 dB e limiter digital -1 dB ficam exclusivamente no submix Phantom, sem makeup/pregain. Ataque do compressor é 2 ms porque o Godot limita a propriedade a 2000 µs; 10 ms não cabe. O limiter original do Master foi preservado. Não foi medido true-peak analógico nem redução média do compressor. Referências: [compressor](https://docs.godotengine.org/en/stable/classes/class_audioeffectcompressor.html), [hard limiter](https://docs.godotengine.org/en/stable/classes/class_audioeffecthardlimiter.html).

**Setas:** `carro.gd::acelerar_turbo()` não dispara cue próprio. O Phantom já tinha turbina/blow-off/estouro desativados por `calmo=true`; portanto o ganho +2,5 dB da turbina, presente nos outros motores, não explica este caso. No Phantom mobile, a adição ao alvo de pitch do motor foi suavizada de +0,12 para +0,05 e o solo foi limitado. Não criei uma baforada nova. PC/outros continuam com +0,12 original.

### Comparação digital de áudio

`testes/phantom_audio.gd`, headless com driver Dummy, capturou a saída real do mixer Godot (44,1 kHz estéreo, sem tocar no desktop), em condições controladas iguais: RPM 3500, carga 0,8, câmera fixa, 100,8 km/h, sem bots. Cada amostra contém cerca de 2 s, após 1 s de acomodação. A condição areia força derrapagem; a condição motor silencia apenas os pneus. Arquivos e dados em `audio_pc/` e `audio_mobile/`.

| Condição | PC original RMS / pico (dBFS) | Perfil mobile Phantom RMS / pico |
|---|---:|---:|
| Motor, pneus silenciados | -24,14 / -11,69 | -27,17 / -14,74 |
| Motor + areia | -22,05 / -9,19 | -27,09 / -14,60 |
| Motor + areia + seta | -22,05 / -9,32 | -27,23 / -15,54 |

Motor isolado ficou 3,04 dB mais baixo. Com areia, o conjunto ficou 5,03 dB mais baixo; no PC a areia elevava o RMS em 2,08 dB sobre o motor sozinho, no perfil mobile só 0,09 dB. Pitch com seta: 1,122→1,052. Isso comprova redução digital/roteamento, não conforto auditivo no iPhone. WAVs disponíveis para escuta A/B; não fiz escuta física nem avaliação subjetiva de qualidade, fones ou mono. `analisar_audio.py`/`audio_niveis.json` preservam também a medição estática dos WAVs; as estimativas do ensaio global antigo não representam o perfil final.

### Custo do Phantom

Para comparar, `perfil_mobile.gd` aceita `--modelo=2`. `phantom_antes/` usa o motor original do terceiro commit em cópia isolada; `phantom_depois/` usa a versão final. Mesma escala 0,85, atlas 1024, resolução 1560×720, Mobile/--fixed-fps 60. Outro Godot com o jogo estava aberto na máquina durante essa comparação; não foi fechado nem controlado. A medida de GPU/CPU não isola regressão ou ganho do áudio.

| Situação | Frame real médio antes/depois (ms) | GPU média antes/depois (ms) |
|---|---:|---:|
| Parado | 8,42 / 8,67 | 5,39 / 5,56 |
| Areia | 8,27 / 8,50 | 5,20 / 5,27 |
| Combate, cinco carros | 11,40 / 11,37 | 7,72 / 7,98 |
| Poderes | 11,70 / 12,27 | 8,55 / 9,02 |

No perfil final do Phantom, combate: média 87,95 FPS, 1% low 36,66 FPS, mínimo 16,33 FPS (pior frame 61,25 ms). Ainda há engasgos. A meta de 60 estáveis no iPhone 11 permanece **não verificada**; requer build no aparelho, relatório de trechos e teste térmico. Quantidade de players permaneceu 100 parado/145 no frame de combate; não houve corte global de vozes nesta versão.
## Validação e limites

`TESTES.json` consolida **383 verificações, zero falhas funcionais**, em 17 execuções (16 scripts; mixagem rodada em PC e mobile). Contagens: desempenho 13, qualidade 13, mixagem mobile 31/PC 26, poderes 111, efeitos dos poderes 25, ícones 3, bots 9, toque 28, física 37, mira 13, colisões 6, Razor 23, menu 12, minimapa 6, alarme 13, dano 14. Após restringir o áudio ao Phantom, a suíte de poderes/física/mira/colisões/Razor/menu/minimapa/alarme/dano foi executada de novo; bots e toque também foram conferidos nessa versão. Bots e física usaram `--fixed-fps 60`; bots fez uma partida de três minutos por execução, sem bateria de balanceamento.

O teste de ícones precisa ler pixels reais: em headless ficou esperando `frame_post_draw`; foi encerrado e refeito com GPU, sem foco, fora da tela (3 verificações passaram). O reconhecimento de três dedos, cancelamento do gesto, suspensão/retorno, fórmula de 1% low e arquivos são cobertos por `desempenho.gd`. Houve uma falha inicial no próprio teste de gesto, que simulava um timestamp anterior ao início do processo; o teste foi corrigido para aguardar o relógio real, e passou.

Os logs `.err` foram preservados: há aviso antigo de UID de grama, diagnósticos do RendererDummy (incluindo material nulo em teste de menu) e avisos de RIDs/recursos ainda em uso ao sair em alguns testes. Esses diagnósticos também ocorreram antes do ajuste Phantom; não foram resolvidos nesta entrega e não foram contados como falha de assert. Os testes finais não têm erro de compilação/GDScript. O script auxiliar PowerShell inicialmente classificava `falhas=0` como falha por regex e não retinha exit code; o resumo foi refeito a partir dos marcadores finais/erros e dos logs das execuções corrigidas, sem mudar os asserts. Fontes e logs constam em `TESTES.json`; `consolidar_testes.py` reproduz a consolidação.

Não executado: iPhone físico, TestFlight, temperatura/consumo sustentado, escuta subjetiva de alto-falante/fones/mono, medição LUFS/true-peak/redução média do compressor, perfil separado da garagem e validação de ASTC no pacote iOS. Não rodei `partidas.gd` (bateria de balanceamento) nem uma bateria longa. Não alterei geometria/modelos/cores, física, IA, dano, controles de mira ou presets de export.

## Commits e envio ao iPhone

Commits locais, sem push:

- `e67388c`: métricas de cena/situação e perfil mobile no PC.
- `7c77374`: sombras, escala, partículas decorativas, minimapa e marcas de pneu.
- `b5bead9`: cancelamento de toque/GUI e redesenho dos controles.
- `cf31e0a`: rotação de log em sessão longa, carregamento separado e teste do gesto.
- Áudio Phantom: commit com título **Ajusta somente o audio do Phantom mobile e preserva os demais carros**; hash completo no manifesto da entrega, gerado após o commit.

Para colocar o código no GitHub, o Orquestrador/dono deve revisar os commits pendentes e então executar `git push origin master` no repositório. Esse comando envia também outros commits locais pendentes da branch, portanto revise `git log --oneline origin/master..master` antes. O push simples de master **não dispara o build iOS**: o workflow local `.github/workflows/ios.yml` roda manualmente ou por tag `v*`. Após o envio aprovado: GitHub [Actions do projeto](https://github.com/AlissonDuarte/rampage-wheels/actions) > **iOS - build e TestFlight** > **Run workflow**, usando master. Não criei tag, não executei workflow, não fiz push e não validei credenciais/assinatura/TestFlight. Os arquivos `.github/`, `fastlane/`, `backend/` e `export_presets.cfg` ficaram preservados.

Permanecem em disco uma cópia isolada de teste no workspace do GODOT ENGINEER (`mobile_perfil` com override sem foco), scripts auxiliares de execução e os relatórios/áudios/capturas em `relatorios/mobile`. Os testes também gravaram logs em `user://logs`, CSVs em `user://metricas` e arquivos de perfil de teste no diretório de dados Godot. Nenhum processo de jogo de outra pessoa/agente foi fechado, movido ou controlado.