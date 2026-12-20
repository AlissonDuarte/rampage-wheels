## Partida online (fase 1): manda a posicao do meu carro ao backend (20 vezes por segundo) e mostra os
## carros dos outros jogadores, suavizados. Ainda sem dano nem tiros entre jogadores: o backend so repassa.
extends Node

const Carro := preload("res://scripts/carro.gd")
const Etiqueta := preload("res://scripts/etiqueta.gd")

const ENVIO := 0.05          # 20 Hz
const ATRASO := 0.12         # os outros carros sao mostrados 120 ms no passado, para suavizar
const SEM_NOTICIA := 4.0     # segundos sem receber de um jogador: some do mapa
const TENTATIVAS := 5

## Piloto que nao aperta nada: o carro remoto so obedece ao que chega pela rede.
class PilotoParado extends Node:
	func forca(_qual: String) -> float:
		return 0.0

var combate: Node3D
var carro: CharacterBody3D   # meu carro
var dados := {}              # Perfil.online: url, match_id, car, token, apelido
var estado := "conectando"   # conectando, online, caiu
var meu_car := -1
var ping_ms := -1.0
var remotos := {}            # indice do carro -> {"no", "buf", "ultimo", "nome"}
var recebidos := 0           # mensagens "state" recebidas (para testes)
var enviados := 0

var _ws := WebSocketPeer.new()
var _aberto := false
var _t_envio := 0.0
var _t_ping := 0.0
var _tentativa := 0
var _t_retomar := 0.0
var _rotulo := Label.new()

func _ready() -> void:
	var tela := CanvasLayer.new()
	tela.layer = 5
	add_child(tela)
	_rotulo.position = Vector2(14, 34)
	_rotulo.add_theme_font_size_override("font_size", 15)
	_rotulo.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_rotulo.add_theme_constant_override("outline_size", 6)
	_rotulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tela.add_child(_rotulo)
	_conectar()
	_escrever()

func _exit_tree() -> void:
	if _aberto:
		_ws.close()

func _conectar() -> void:
	var base := str(dados.get("url", "")).replace("https://", "wss://").replace("http://", "ws://")
	_ws = WebSocketPeer.new()
	var alvo := "%s/v1/match/ws?match_id=%s&token=%s" % [base, str(dados.get("match_id", "")), str(dados.get("token", ""))]
	_aberto = _ws.connect_to_url(alvo) == OK
	estado = "conectando"

func _physics_process(delta: float) -> void:
	if _aberto:
		_ws.poll()
		var s := _ws.get_ready_state()
		if s == WebSocketPeer.STATE_OPEN:
			if estado != "online":
				estado = "online"
				_tentativa = 0
				_escrever()
			while _ws.get_available_packet_count() > 0:
				_receber(_ws.get_packet().get_string_from_utf8())
			_enviar(delta)
		elif s == WebSocketPeer.STATE_CLOSED:
			_aberto = false
			estado = "caiu"
			_t_retomar = 2.0
			_escrever()
	elif estado == "caiu" and _tentativa < TENTATIVAS:
		_t_retomar -= delta
		if _t_retomar <= 0.0:
			_tentativa += 1
			_conectar()
	_mostrar_remotos(delta)

func _enviar(delta: float) -> void:
	_t_envio += delta
	_t_ping += delta
	if _t_ping >= 2.0:
		_t_ping = 0.0
		_ws.send_text(JSON.stringify({"type": "ping", "data": {"t": Time.get_ticks_msec()}}))
	if _t_envio < ENVIO or carro == null or not is_instance_valid(carro):
		return
	_t_envio = 0.0
	var q := Quaternion(carro.global_transform.basis.orthonormalized())
	var p := carro.global_position
	var torre := 0.0
	if carro._torre:
		torre = carro._torre.rotation.y
	var corpo := {"p": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)],
		"q": [snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001), snappedf(q.w, 0.001)],
		"v": snappedf(carro.velocidade, 0.1), "t": snappedf(torre, 0.01), "m": carro.modelo}
	_ws.send_text(JSON.stringify({"type": "state", "data": corpo}))
	enviados += 1

func _receber(txt: String) -> void:
	var m = JSON.parse_string(txt)
	if not m is Dictionary:
		return
	var d = m.get("data", {})
	if not d is Dictionary:
		return
	match str(m.get("type", "")):
		"welcome":
			meu_car = int(d.get("car", -1))
		"peer_left":
			_tirar(int(d.get("car", -1)))
		"pong":
			ping_ms = float(Time.get_ticks_msec() - int(d.get("t", 0)))
			_escrever()
		"state":
			var idx := int(d.get("car", -1))
			if idx < 0 or idx == meu_car:
				return
			_guardar(idx, d.get("d", {}))
			recebidos += 1

func _guardar(idx: int, d) -> void:
	if not d is Dictionary or not d.get("p") is Array or not d.get("q") is Array:
		return
	var p: Array = d.p
	var q: Array = d.q
	if p.size() < 3 or q.size() < 4:
		return
	var agora := Time.get_ticks_msec() / 1000.0
	if not remotos.has(idx):
		_criar(idx, int(d.get("m", 0)), Vector3(p[0], p[1], p[2]), Quaternion(q[0], q[1], q[2], q[3]))
		_escrever()
	var r: Dictionary = remotos[idx]
	r.ultimo = agora
	r.buf.append({"t": agora, "p": Vector3(p[0], p[1], p[2]), "q": Quaternion(q[0], q[1], q[2], q[3]).normalized(), "v": float(d.get("v", 0.0)), "torre": float(d.get("t", 0.0))})
	while r.buf.size() > 12:
		r.buf.pop_front()

func _criar(idx: int, modelo: int, pos: Vector3, rot: Quaternion) -> void:
	var c := Carro.new()
	var piloto := PilotoParado.new()
	c.arena = combate.arena
	c.combate = combate
	c.modelo = clampi(modelo, 0, Carro.MODELOS.size() - 1)
	c.piloto = piloto
	c.mira = piloto
	c.remoto = true
	c.transform = Transform3D(Basis(rot), pos)
	combate.add_child(c)
	c.add_child(piloto)
	var nome := "Jogador %d" % (idx + 1)
	var etiqueta := Etiqueta.new()
	etiqueta.name = "Etiqueta"
	etiqueta.texto = nome
	etiqueta.cor = Color("4dd2ff")
	c.add_child(etiqueta)
	remotos[idx] = {"no": c, "buf": [], "ultimo": Time.get_ticks_msec() / 1000.0, "nome": nome}

func _tirar(idx: int) -> void:
	if remotos.has(idx):
		var c: Node = remotos[idx].no
		if is_instance_valid(c):
			c.queue_free()
		remotos.erase(idx)
		_escrever()

func _mostrar_remotos(delta: float) -> void:
	var agora := Time.get_ticks_msec() / 1000.0
	var quando := agora - ATRASO
	for idx in remotos.keys():
		var r: Dictionary = remotos[idx]
		if agora - float(r.ultimo) > SEM_NOTICIA:
			_tirar(idx)
			continue
		var buf: Array = r.buf
		if buf.is_empty() or not is_instance_valid(r.no):
			continue
		var a: Dictionary = buf[0]
		var b: Dictionary = buf[buf.size() - 1]
		for i in range(buf.size() - 1):
			if float(buf[i + 1].t) >= quando:
				a = buf[i]
				b = buf[i + 1]
				break
		var f := 1.0
		if float(b.t) > float(a.t):
			f = clampf((quando - float(a.t)) / (float(b.t) - float(a.t)), 0.0, 1.0)
		var pos: Vector3 = (a.p as Vector3).lerp(b.p, f)
		var rot: Quaternion = (a.q as Quaternion).slerp(b.q, f)
		(r.no as Node3D).call("pose_remota", Transform3D(Basis(rot), pos), lerpf(float(a.v), float(b.v), f), lerp_angle(float(a.torre), float(b.torre), f), delta)

func _escrever() -> void:
	var txt := ""
	match estado:
		"online":
			txt = "ONLINE · %d jogador(es) na arena" % (remotos.size() + 1)
			if ping_ms >= 0.0:
				txt += " · %d ms" % int(ping_ms)
		"caiu":
			txt = "Conexão perdida…" if _tentativa < TENTATIVAS else "Sem conexão com a partida."
		_:
			txt = "Conectando à partida…"
	_rotulo.text = txt
	_rotulo.add_theme_color_override("font_color", Color("4dff94") if estado == "online" else Color("ffb347"))
