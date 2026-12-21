# Capacidade do servidor de partida na VPS

Estimativa para decidir quantas partidas ao mesmo tempo a VPS compartilhada aguenta.
**A VPS não foi medida.** Os números abaixo vêm das medições do servidor de partida
no PC de desenvolvimento (`backend/docs/SERVIDOR_PARTIDA.md`, seção 9.3: Ryzen 7 5700X,
Godot 4.6.1, 60 passos por segundo, 30 s por medida). Antes de fixar limites, rode a
medição na própria VPS (seção 4).

## 0. Carga final com combate (etapa 4, substitui os numeros das secoes 1 e 2)

Medido no PC de desenvolvimento com `jogo/testes/carga.gd`: 5 carros, 10 clientes (5 duplas) dirigindo, atirando e
usando poderes por 90 s, Godot 4.6 do editor, Windows. A VPS continua sem medicao.

| Medida | Com combate | Antes (so movimento) |
| --- | --- | --- |
| CPU por partida | 49% de um nucleo | 40 a 42% |
| Memoria do processo | 345 MB | 330 MB |
| Saida por cliente | 42,6 KB/s (~0,35 Mbit/s) | 14,8 KB/s |
| Passo de fisica | medio 6,7 ms, p99 12,5 ms (limite 16,7 ms) | |

- Partida com 10 clientes: ~426 KB/s (~3,5 Mbit/s) de saida; 6 partidas: ~21 Mbit/s.
- Cada jogador baixa ~30 MB numa partida de 12 min (importa em 4G).
- Partidas simultaneas: `MATCH_CPUS / (0,49 * k)`, maximo 6 pelas portas. Com `MATCH_CPUS=3`: ~6 se k=1, ~3 se k=2.
- Na VPS: `docker compose exec api godot --headless --path /game --script res://testes/carga.gd`
  (a CPU e a memoria do processo sao lidas via PowerShell; no Linux use `docker stats` durante o teste).

## 1. Dados medidos (PC)

| Carros na partida | CPU (fração de um núcleo) | Memória por processo | Saída por cliente |
| --- | --- | --- | --- |
| 1 | 17 a 20% | 330 MB | 3,8 KB/s |
| 2 | 22 a 25% | 330 MB | 6,5 KB/s |
| 5 | 40 a 42% | 330 MB | 14,8 KB/s |

- Carregar a arena leva ~4,6 s (o alocador já conta com isso).
- Os passos de física saem em 60 por segundo em todos os casos.

## 2. Conta por partida (5 carros, o caso pesado)

- **CPU**: 0,41 núcleo no PC. Na VPS, cada vCPU pode render menos que um núcleo do
  PC. Por isso o fator `k` (quantos núcleos de PC vale um vCPU da VPS, inverso):
  `k = 1` (igual) ou `k = 2` (metade) como cenários. Por partida:
  `CPU_partida = 0,41 * k` vCPU.
- **Memória**: 330 MB por processo, mais o da API (pequeno).
- **Banda de saída**: 10 jogadores (5 duplas) recebendo 14,8 KB/s cada ≈ 148 KB/s ≈
  1,2 Mbit/s por partida. Seis partidas simultâneas ≈ 7 Mbit/s de saída.

## 3. Limites que decidem o máximo

| Limite | Valor padrão | Efeito |
| --- | --- | --- |
| Portas (`MATCH_SERVER_PORT_MIN..MAX`) | 9100 a 9105 = **6** | teto absoluto de partidas simultâneas; a partida que passar disso cai no relay |
| CPU do container (`MATCH_CPUS`) | 3 | partidas acima de `MATCH_CPUS / CPU_partida` dividem CPU e perdem o ritmo de 60 Hz |
| Memória do container (`MATCH_MEMORY`) | 3 GB | cabem ~9 processos; com 6 portas, 6 × 330 MB ≈ 2 GB, sobra margem |
| Disco | ~3 GB livres (DEPLOY, passo 13) | imagem da API com Godot + jogo |

Regra prática: **partidas simultâneas seguras ≈ `MATCH_CPUS / (0,41 * k)`, sem passar de 6**.
Com `k = 1`, `MATCH_CPUS=3` dá ~7 (limitado a 6 pelas portas). Com `k = 2`, dá ~3.
Se a VPS tiver pouca CPU livre, o freio é `MATCH_CPUS` (e, se preciso, uma faixa de
portas menor). Trocar a faixa de portas exige mudar também a expressão de
`deploy/nginx-partida.conf`.

## 4. Medir na VPS (decisão do dono)

Dentro do container da API (que já tem o Godot e o jogo), depois de subir com o
`docker-compose.match.yml`:

```bash
docker compose exec api godot --headless --path /game --script res://testes/servidor.gd -- --cpu --carros=5
```

A linha `MEDIDA ... cpu_de_um_nucleo=...` dá a fração de um núcleo **da VPS** para um
processo de 5 carros. Esse número substitui o `0,41` da seção 2 e define `k`.
Repita com `--carros=2` se quiser. A medição dura ~30 s por caso e usa CPU, então faça
fora do horário de pico.

## 5. Estado atual deste documento

- Não há medição na VPS nem a especificação de vCPU/RAM da VPS neste repositório: falta o
  dono informar a VPS (vCPU, RAM, disco livre) para fechar o número.
- Com a VPS compartilhada com outra aplicação, o alocador **não** sabe a carga dela. O
  limite de `MATCH_CPUS` é o único freio automático, por isso ele deve ficar conservador.
- Dev VM (referência, não é a VPS): 8 vCPU, 11,7 GB de RAM, disco 93% usado (3,5 GB
  livres). Limpe imagens antigas antes do build do servidor de partida.
