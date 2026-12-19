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
