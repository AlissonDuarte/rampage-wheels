# Mixagem mobile — Clash of Cars

Escopo: diagnóstico estático de WAV/GDScript e proposta para implementação. Nenhum script alterado.

## Diagnóstico observado

- `scripts/motor.gd` instancia nove AudioStreamPlayer3D por carro: lenta, forte, transmissão, turbina, alívio, estouro, pneus asfalto/terra e pouso. Há ainda 40 vozes 3D globais em `scripts/som.gd`, além de players de recarga por carro. Logo, a cena pode somar dezenas de vozes; o pool global de efeitos permite 40 sobreposições.
- Camada do motor: lenta em -12,5 dB e forte em -6,5 dB, com crossfade de seno/cosseno; bus MotorCarro envia para Mundo/Master e filtro low-pass varia entre 2,2–14,5 kHz. Cada player do motor tem atenuação espacial 15 m/130 m.
- Pneus: asfalto -9 dB × nível linear; terra (inclui areia) -10,5 dB × nível. O nível de terra chega a 0,52 só por rolagem acima de 12 km/h, e até 1,0 em escorregada. Em nível 1, o arquivo de terra tem RMS medido -13,4 dBFS/pico -2,5 dBFS; sedan -15,9/-4,2 dBFS; buggy -12,4/-1,9 dBFS. Como o motor também mistura camadas, o ruído de solo pode competir/mascarar.
- Arquivos são loops: pneus terra 2,4 s; asfalto 2,2 s; motores sedan 6,0 s, buggy 2,7 s; turbo enchendo 0,82 s. Todos WAV 44,1 kHz. RMS/pico são medição de amostra, não LUFS integrado; LUFS não foi medido. Loops ativados em runtime; não confirmei emenda por escuta.
- A faixa de impulso não tem som específico aparente no inventário de `motor.gd`; `carro.acelerado()` adiciona +0,12 ao tom do motor e turbina +2,5 dB durante turbo/nitro. A origem do barulho alto de seta precisa de associação no outro código/recurso: não identifiquei um asset com nome de seta no inventário.
- Não consegui reproduzir/escutar nem medir LUFS integrado. Sem iPhone real e sem execução do jogo, níveis finais no dispositivo e quantidade simultânea efetiva de carros/vozes não foram validados.

## Alvos de mix (volume relativo por barramento)

Valores de bus (dB, 0 dB = referência), ajustar por playtest:
| Bus | Alvo |
|---|---:|
| Master | -1 dBTP (limiter ceiling); sem ganho positivo |
| Motor (carro local) | 0 dB |
| Superfície | -15 dB |
| Efeitos | -4 dB |
| Poderes/boosts | -9 dB |
| UI | -6 dB |
| Música | -12 dB |

Hierarquia local: motor como referência; areia/terra contínua 12–18 dB abaixo do motor (começar em -16 dB relativo), boost/impulso 12–18 dB abaixo do motor (começar em -14 dB relativo). Impactos pontuais podem subir acima disso brevemente; não devem ficar em loop.

## Processamento e curvas sugeridos

1. Criar buses Master, Motor, Superficie, Efeitos, Poderes, UI e Música. Encaminhar cada fonte explicitamente; manter atenuação 3D nos carros/bots não locais.
2. Ducking: detector de envelope do MotorCarro reduz Superficie em até 5 dB e Poderes em até 4 dB quando o motor está ativo; ataque 40 ms, release 250 ms, nunca duckar o bus Motor. Se sidechain nativo não estiver disponível, aplicar ganho de bus por envelope RMS do motor.
3. Master: compressor ratio 2:1, threshold -12 dBFS, ataque 10 ms, release 120 ms, makeup 0 dB; limiter final ceiling -1 dBTP. Redução média de ganho abaixo de 3 dB; limiter só nos picos. Confirmar suporte/ordem de efeitos na versão Godot alvo.
4. Areia: low-pass 3,5–5 kHz (começar 4,2 kHz), high-pass 160–220 Hz (começar 180 Hz), remover subgrave e reservar região de presença do motor (700 Hz–2 kHz). Evitar filtro no bus compartilhado com motor.
5. Curvas: motor volume +2 dB do idle ao regime de carga, com piso audível; pitch vinculado suavemente ao RPM entre 0,85–1,25×, boosts limitados a +0,05× extra. Superfície pela velocidade com curva suave: zero até 8 km/h, transição 8–28, teto 0,35 (não 1,0), com nível máximo de bus em -15 dB relativo. Setas: one-shot discreto a -14 dB relativo ao motor, sem ganho extra sustentado durante boost.
6. Cross-fade de piso 150–300 ms (sugestão 220 ms), equal-power; ao trocar de superfície, não tocar dois loops em nível cheio. Considere uma única camada de rolamento com variações de timbre.
7. Limitar a 24 vozes globais (ou 32 se testes em aparelhos médios forem estáveis); reservar 2 para UI e 4 para sons do jogador, descartar/reutilizar efeitos de menor prioridade. 40 players + loops por carro podem pesar em disputa e mix.
8. iPhone 11: alto-falante pequeno não reproduz subgrave; motor deve ter harmônicos audíveis em 700 Hz–3 kHz. Evite elevar grave para dar corpo. Em fones, conferir aspereza e sibilância; preservar headroom e testar mono.
9. Carros/bots remotos: atenuação inversa 3D, início da queda perto de 12–15 m, alcance 80–110 m para motores e filtro progressivo com distância; não duplicar som 2D local/remoto. Priorizar veículo do jogador.

## Implementação sugerida, sem código alterado

Começar baixando apenas o nível máximo do loop de terra/areia e do cue de seta, adicionar buses separados e ducking leve, então ajustar em aparelho. Os WAVs existentes têm material utilizável; novos arquivos não são necessários antes desse balanceamento. Se o teste ainda revelar areia áspera, gerar uma variação curta filtrada a partir do material licenciado existente, preservando os originais.



## Phantom — prioridade mobile (correção do dono, 19/12/2026)

Phantom do menu = Interceptador interno, arma metralha, `calmo=true`; usa `motor_sedan_lento.wav`/`motor_sedan.wav` e `pneu_terra.wav`. Os trims abaixo foram repassados pelo AUDIO DESIGNER copy 2 e conferidos no código pelo GODOT ENGINEER. Aplicar apenas ao Phantom no mobile; PC e demais carros preservados.

- Motor: -3 dB adicionais; com o perfil calmo existente, total -4,5 dB na lenta e -6 dB na forte em relação ao padrão. Preservar os arquivos e o caráter do motor.
- Solo: -10 dB adicionais, teto 0,35, rampa de 150 ms, HPF 180 Hz e LPF 4,2 kHz. Considerar -12 dB somente se A/B no aparelho ainda mascarar.
- Não há cue próprio de seta no Phantom: `calmo=true` já desliga turbina/blow-off. Tratar o salto de pitch do motor, sem inventar efeito nem mudar outros carros.
- Refino em submix exclusivo, sem reforço de subgraves. Validar em iPhone, fones e mono; não houve escuta no aparelho.

A proposta global anterior permanece como referência futura; esta iteração respeita a restrição por carro e plataforma acima.

## Iscas de poder (19/12/2026)

Dois one-shots procedurais próprios (CC0-1.0, WAV 44,1 kHz 16-bit mono), leves para `AudioStreamPlayer3D`, sem apagar nenhum arquivo existente:

| Arquivo | Evento | Duração | Pico / RMS | Volume sugerido (Godot) | Pitch |
|---|---|---:|---:|---:|---|
| `sons/isca_pop.wav` | Spawn da isca (pop 0–0,25 s) | 100 ms | -6,00 / -16,70 dBFS | -12 dB (mobile: -15 dB) | `randf_range(0.95, 1.05)` (±5%) |
| `sons/isca_estouro.wav` | Estouro aos 4,0 s ou destruição | 150 ms | -8,00 / -22,79 dBFS | -14 dB (mobile: -17 dB) | `randf_range(0.95, 1.05)` (±5%) |

Notas de mixagem:
- Encaminhar para o bus `Poderes` (ou `Efeitos` se `Poderes` ainda não existir).
- Como as iscas podem sair a cada 1,6 s, os níveis sugeridos ficam discretos (-12 a -17 dB) e abaixo do motor local para não repetir o mascaramento no mobile.
- `isca_pop.wav`: sino sintético suave subindo +5 semitons (A5 → D6). `isca_estouro.wav`: "pffft" descendente (920 → 210 Hz) com ruído filtrado.
- Sem loop; descartar/reutilizar player se houver mais de 3 iscas simultâneas. Atenuação 3D sugerida: `unit_size` 8–10 m, `max_distance` 60 m.
- Não ouvi os arquivos nem testei no iPhone real; validação por medição (duração, pico e RMS).

## Coleta e recusa de esfera de poder (19/12/2026)

Dois one-shots procedurais próprios (CC0-1.0, WAV 44,1 kHz 16-bit mono), sem apagar `poder_coleta_*.wav` nem `poder_ignorada.wav` existentes:

| Arquivo | Evento | Duração | Pico / RMS | Volume sugerido (Godot) | Pitch |
|---|---|---:|---:|---:|---|
| `sons/esfera_coleta.wav` | Coleta de esfera de poder | 140 ms | -8,00 / -18,77 dBFS | -10 dB (mobile: -12 dB) | `1.0` (ou leve variação por cor, ±1 a ±2 semitons) |
| `sons/esfera_recusa.wav` | Esfera ignorada (já há poder guardado) | 110 ms | -10,00 / -20,33 dBFS | -14 dB (mobile: -16 dB) | `randf_range(0.97, 1.03)` |

Notas de mixagem:
- Encaminhar para o bus `Poderes` (ou `UI` para a coleta do jogador local, se quiser garantir clareza sobre o motor).
- Para bots, tocar apenas quando próximos (`max_distance` 45 m, volume -6 dB extra) ou manter só no jogador local.
- `esfera_coleta.wav`: chime ascendente curto (E5 → B5). `esfera_recusa.wav`: pulso duplo descendente abafado (G4 → Eb4), discreto.
- Os arquivos antigos `poder_coleta_{azul,dourado,roxo,verde,vermelho}.wav` e `poder_ignorada.wav` permanecem intactos caso prefira usá-los por cor.
- Não ouvi os arquivos nem testei no iPhone real; validação por medição (duração, pico e RMS).

## Música (23/12/2026)

Bus `Musica` em -12 dB, criado por `scripts/musica.gd`. Menu, garagem e loja: `musica_menu.ogg` sem recomeçar entre telas. Partida: três camadas sincronizadas; a tensão entra na metade (6 s) e a reta final em 80%, nos últimos 90 s ou com o líder a 3 pontos da meta (8 s), sempre no começo de um compasso e sem voltar atrás. Menu ↔ partida: passagem de 1 s; fim da partida: some em 1,5 s. Falta ouvir em fone e no alto-falante do iPhone, com motor e tiros.
