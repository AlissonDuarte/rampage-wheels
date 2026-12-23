## Musica do jogo (autoload). Menu: um loop que nao recomeca entre inicio, garagem, loja e salas. Partida: tres camadas do
## mesmo tamanho tocando juntas (AudioStreamSynchronized); a tensao e a reta final entram conforme a partida anda e nao
## voltam. Carrega os arquivos so quando alguem pede: o servidor de partida nunca pede.
extends Node

const BUS := &"Musica"
const BUS_DB := -12.0 # sons/MIXAGEM.md
const MENU := "res://sons/musica_menu.ogg"
const Arenas := preload("res://scripts/arenas.gd")
const CAMADAS := Arenas.CATALOGO.deserto.musica # trilha padrao; cada arena pode ter a sua
const CRUZA := 1.0 # s: menu <-> partida
const SAIDA := 1.5 # s: fim da partida
const RAMPA := [0.0, 6.0, 8.0] # s de cada camada
const COMPASSO: float = Arenas.CATALOGO.deserto.compasso
const TENSAO := 0.5
const FINAL := 0.8
const FINAL_S := 90.0 # s que faltam
const FINAL_LIDER := 17.0 / 20.0 # 17 pontos na meta de 20
const MUDO := 0.0001 # -80 dB

var tocando := "" # "menu", "partida" ou "" (silencio)
var nivel := [1.0, 0.0, 0.0] # volume linear de cada camada
var ligada := [true, false, false]
var _espera := [0.0, 0.0, 0.0] # s ate o proximo compasso
var _duracao := 0.0
var faixas: Array = [] # arquivos das camadas carregadas
var compasso := COMPASSO
var _menu: AudioStreamPlayer
var _partida: AudioStreamPlayer
var _sinc: AudioStreamSynchronized
var _k := {} # tocador -> volume linear
var _vel := {} # tocador -> quanto o volume muda por segundo

static func de(no: Node) -> Node:
	return no.get_tree().root.get_node_or_null("Musica") if no.is_inside_tree() else null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # segue na pausa e no resultado
	set_process(false)

func _tocador(nome: String) -> AudioStreamPlayer:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
		AudioServer.set_bus_volume_db(AudioServer.bus_count - 1, BUS_DB)
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	var t := AudioStreamPlayer.new()
	t.name = nome
	t.bus = BUS
	add_child(t)
	_k[t] = 0.0
	_vel[t] = 0.0
	return t

## Telas do menu. Chamar de novo com a musica do menu tocando nao faz nada.
func menu() -> void:
	if tocando == "menu":
		return
	tocando = "menu"
	if _menu == null:
		_menu = _tocador("Menu")
		_menu.stream = load(MENU)
	if not _menu.playing:
		_menu.play()
	_ir(_menu, 1.0 / CRUZA)
	_ir(_partida, -1.0 / CRUZA)

## [camadas, compasso] da arena; enquanto a trilha dela nao estiver no jogo, toca a padrao.
static func trilha(arena: String) -> Array:
	var a := Arenas.dados(arena)
	return [a.musica, a.compasso] if a.musica.all(func(f): return ResourceLoader.exists(f)) else [CAMADAS, COMPASSO]

## Comeco de uma partida: sempre do inicio, so com a base, na trilha da arena.
func partida(arena := "") -> void:
	tocando = "partida"
	if _partida == null:
		_partida = _tocador("Partida")
	var t := trilha(arena)
	if faixas != t[0]:
		faixas = t[0]
		compasso = t[1]
		_sinc = AudioStreamSynchronized.new()
		_sinc.stream_count = faixas.size()
		for i in faixas.size():
			_sinc.set_sync_stream(i, load(faixas[i]))
		_partida.stream = _sinc
	nivel = [1.0, 0.0, 0.0]
	ligada = [true, false, false]
	_duracao = 0.0
	for i in faixas.size():
		_volume(i)
	_k[_partida] = 0.0
	_partida.volume_db = linear_to_db(MUDO)
	_partida.play()
	_ir(_partida, 1.0 / CRUZA)
	_ir(_menu, -1.0 / CRUZA)

## Placar da partida: s que faltam, pontos do lider e a meta. So sobe: se o lider perder pontos a camada fica.
func progresso(resta: float, lider: int, meta: int) -> void:
	if tocando != "partida" or resta < 0.0: # treino e relay nao tem fim
		return
	_duracao = maxf(_duracao, resta)
	var pontos := float(lider) / maxi(meta, 1)
	var p := maxf(1.0 - resta / maxf(_duracao, 1.0), pontos)
	if p >= TENSAO:
		_ligar(1)
	if p >= FINAL or resta <= FINAL_S or pontos >= FINAL_LIDER:
		_ligar(1) # a reta final toca por cima da tensao
		_ligar(2)

func encerrar() -> void:
	if tocando != "partida":
		return
	tocando = ""
	_ir(_partida, -1.0 / SAIDA)

func _ligar(i: int) -> void:
	if ligada[i]:
		return
	ligada[i] = true
	_espera[i] = compasso - fmod(_partida.get_playback_position(), compasso)

func _ir(t: AudioStreamPlayer, vel: float) -> void:
	if t:
		_vel[t] = vel
		set_process(true)

func _volume(i: int) -> void:
	_sinc.set_sync_stream_volume(i, linear_to_db(maxf(nivel[i], MUDO)))

func _process(dt: float) -> void:
	dt = minf(dt, 0.1) # a troca de cena trava um instante: a passagem nao pode pular
	var mexe := tocando == "partida"
	for t: AudioStreamPlayer in _k:
		if _vel[t] == 0.0:
			continue
		_k[t] = clampf(_k[t] + _vel[t] * dt, 0.0, 1.0)
		t.volume_db = linear_to_db(maxf(_k[t], MUDO))
		if _k[t] <= 0.0 and _vel[t] < 0.0:
			t.stop()
		if _k[t] <= 0.0 or _k[t] >= 1.0:
			_vel[t] = 0.0
		mexe = true
	if tocando == "partida":
		for i in [1, 2]:
			if ligada[i] and nivel[i] < 1.0:
				_espera[i] -= dt
				if _espera[i] <= 0.0:
					nivel[i] = minf(nivel[i] + dt / RAMPA[i], 1.0)
					_volume(i)
	set_process(mexe)
