## Varias partidas no mesmo processo. Cada uma fica num SubViewport com mundo proprio (own_world_3d): fisica,
## raios e colisoes nao se misturam, mas cenas, malhas e scripts carregados sao do processo todo (memoria uma vez so).
##   godot --headless --path jogo res://servidor/anfitriao.tscn -- --vagas=8
## Le uma partida por linha do stdin, no mesmo JSON do --config de partida.gd:
##   {"cmd": "partida", "config": {...}}      sobe uma partida (cada uma na sua porta)
##   {"cmd": "drenar"}                         para de ler o stdin e sai quando a ultima acabar (deploy sem derrubar)
## e escreve no stdout, uma linha por evento:
##   ANFITRIAO_PRONTO {"vagas": 8}
##   SERVIDOR_PRONTO {"porta": 9101, "match_id": "..."}     (a mesma linha do processo sozinho)
##   PARTIDA_SAIU {"match_id": "...", "codigo": 0}           (0 = acabou limpa; 2 = config; 3 = porta; 5 = sem vaga ou
##                                                            drenando; 6 = pedido invalido ou match_id repetido)
## Quando o stdin fecha (o backend caiu), drena do mesmo jeito.
extends Node

const Partida := preload("res://servidor/partida.gd")
const SAIDA_SEM_VAGA := 5
const SAIDA_PEDIDO := 6

var vagas := 8
var partidas := {} # match_id -> SubViewport

var _leitor := Thread.new()
var _trava := Mutex.new()
var _linhas: PackedStringArray = []
var _stdin_fechou := false
var _drenando := false

func _ready() -> void:
	Engine.max_fps = Partida.TICK_HZ # sem isto o modo headless roda solto e toma um nucleo inteiro
	Engine.physics_ticks_per_second = Partida.TICK_HZ
	Partida.desligar_autoloads(get_tree())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vagas="):
			vagas = maxi(int(a.get_slice("=", 1)), 1)
	_leitor.start(_ler_stdin)
	print("ANFITRIAO_PRONTO ", JSON.stringify({"vagas": vagas}))

## Thread: o stdin bloqueia. Cada chamada devolve uma linha; vazio = fechou. Depois de "drenar" para de ler, senao
## ficaria presa na leitura e o processo nao conseguiria sair.
func _ler_stdin() -> void:
	while true:
		var linha := OS.read_string_from_stdin(1 << 20)
		var fim := linha == "" or _e_drenar(linha)
		_trava.lock()
		if linha == "":
			_stdin_fechou = true
		else:
			_linhas.append(linha)
		_trava.unlock()
		if fim:
			return

static func _e_drenar(linha: String) -> bool:
	var d: Variant = JSON.parse_string(linha) if linha.contains("drenar") else null
	return d is Dictionary and d.get("cmd") == "drenar"

func _process(_delta: float) -> void:
	_trava.lock()
	var novas := _linhas
	_linhas = PackedStringArray()
	var fechou := _stdin_fechou
	_trava.unlock()
	for l in novas:
		_pedido(l.strip_edges())
	if (fechou or _drenando) and partidas.is_empty():
		set_process(false)
		_leitor.wait_to_finish()
		get_tree().quit(0)

func _pedido(linha: String) -> void:
	if linha == "":
		return
	if _e_drenar(linha):
		_drenando = true
		return
	var json := JSON.new()
	if json.parse(linha) != OK or not json.data is Dictionary or json.data.get("cmd") != "partida" or not json.data.get("config") is Dictionary:
		printerr("ANFITRIAO_ERRO pedido invalido") # sem ecoar a linha: tem tokens
		return
	var cfg: Dictionary = json.data.config
	var id := str(cfg.get("match_id", ""))
	if id == "" or partidas.has(id):
		_saiu(id, SAIDA_PEDIDO)
		return
	if partidas.size() >= vagas or _drenando:
		_saiu(id, SAIDA_SEM_VAGA)
		return
	var mundo := SubViewport.new()
	mundo.name = "Partida_%d" % partidas.size()
	mundo.own_world_3d = true
	mundo.render_target_update_mode = SubViewport.UPDATE_DISABLED # headless nao desenha; nem tenta
	mundo.size = Vector2i(2, 2)
	mundo.audio_listener_enable_3d = false
	var p := Partida.new()
	p.name = "Partida"
	p.config_pronta = cfg
	p.saiu.connect(_tirar.bind(id, mundo), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	mundo.add_child(p)
	partidas[id] = mundo
	add_child(mundo) # _ready da partida: monta a arena e abre a porta (SERVIDOR_PRONTO)

func _tirar(codigo: int, id: String, mundo: SubViewport) -> void:
	if partidas.get(id) == mundo:
		partidas.erase(id)
	mundo.queue_free()
	_saiu(id, codigo)

func _saiu(id: String, codigo: int) -> void:
	print("PARTIDA_SAIU ", JSON.stringify({"match_id": id, "codigo": codigo}))
