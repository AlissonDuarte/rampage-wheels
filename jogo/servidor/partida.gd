## Servidor de partida autoritativo (fase 2: movimento). Um processo por partida, sem janela:
##   godot --headless --path jogo res://servidor/partida.tscn -- --config=partida.json
## Contrato de lancamento e protocolo: backend/docs/SERVIDOR_PARTIDA.md, secao "Fase 2".
extends Node3D

const ArmasTanuki := preload("res://scripts/armas_tanuki.gd")
const Skins := preload("res://scripts/skins.gd")
const Arenas := preload("res://scripts/arenas.gd")
const CarroServidor := preload("res://servidor/carro_servidor.gd")
const CombateServidor := preload("res://servidor/combate_servidor.gd")
const MiraRemota := preload("res://servidor/mira_remota.gd")
const PilotoRemoto := preload("res://servidor/piloto_remoto.gd")
const Resultado := preload("res://servidor/resultado.gd")
const BotServidor := preload("res://servidor/bot_servidor.gd")
const EsferasPoder := preload("res://scripts/esferas_poder.gd")
const EfeitosPoder := preload("res://scripts/efeitos_poder.gd")

const TICK_HZ := 60
const PASSOS_POR_SNAP := 3 # 60 Hz / 3 = 20 Hz
const SEM_INPUT := 30 # passos (0,5 s) sem input: solta os pedais
const MSG_MAX := 512 # bytes
const MSG_POR_S := 60
const FILA_MAX := 65536 # bytes parados na saida: o cliente esta lento, pula snapshots
## Passos (60/s) entre o ultimo snapshot enviado e o ultimo que o aparelho disse ter recebido. Acima disso ha fila no
## caminho (Nginx, Docker, rede), que FILA_MAX nao enxerga: para de enviar ate o aparelho alcancar.
const ATRASO_MAX := 45
const APERTO_MAX_MS := 5000 # tempo para completar o handshake
const PENDENTES_MAX := 16

const SAIDA_CONFIG := 2
const SAIDA_PORTA := 3
# codigos de fechamento do WebSocket
const WS_FIM := 4000
const WS_TOKEN := 4401
const WS_PARTIDA := 4404
const WS_SUBSTITUIDO := 4409
const WS_EXCESSO := 4429

## Roda depois dos carros, para o snapshot sair com a pose deste mesmo passo.
class Depois extends Node:
	var chamar: Callable
	func _physics_process(_d: float) -> void:
		chamar.call()

var modo_p2p := false
var cfg := {"porta": 0, "udp_porta": -1, "bind": "127.0.0.1", "match_id": "", "arena": "", "assentos": [], "espera_s": 60.0, "vazio_s": 30.0, "max_s": 900.0, "nitro": 0.0, "bases": [], "participantes": [], "nivel_bots": "medio", "poderes_teste": [], "regras": {}, "finish_url": "", "poses": []}
var arena: Node3D
var combate: Node3D
var carros := {} # car_index -> CarroServidor
var assentos: Array[Dictionary] = []
var tick := 0
var eventos: Array = []
var evento_seq := 0
var placar := {}
var atiradores := {}
var bots := {} # car_index -> BotServidor
var esferas_poder: Node
var efeitos_poder: Node
var resultado := Resultado.new()
var fim := {} # placar final; vazio enquanto a partida corre
var _antes := {} # carro -> [posicao, vida, geracao] do tick anterior
var _ativacoes := {} # carro -> poderes ja acionados

var _srv := TCPServer.new()
var _enet: ENetConnection = null
var _udp_porta := 0
var _enet_pendentes := {} # ENetPacketPeer -> ate_ms
var _pendentes: Array[Dictionary] = [] # {ws, ate}
var _saindo: Array[Dictionary] = [] # conexoes fechando: {ws, ate}
var _alguem_entrou := false
const ESPERA_JOGADORES := 45.0 # s: sala P2P, limite para quem nao termina de carregar nao prender os outros
var _esperando := 0.0
var _vazio_desde := 0
var _inicio_us := 0
var _durou: PackedInt32Array = [] # us gastos por passo
var _bytes := 0
var _snaps := 0

func _ready() -> void:
	if modo_p2p:
		process_physics_priority = -100
		_preparar_assentos_p2p()
		_montar()
		var p2p := get_node_or_null("/root/SalaP2P")
		if p2p:
			p2p.pacote_servidor.connect(_ao_pacote_p2p)
			p2p.cliente_saiu.connect(_ao_cliente_p2p_saiu)
		_vazio_desde = Time.get_ticks_msec()
		set_physics_process(true)
		return
	Engine.max_fps = TICK_HZ # sem isto o modo headless roda solto e toma um nucleo inteiro
	Engine.physics_ticks_per_second = TICK_HZ
	process_physics_priority = -100 # le a rede antes de os carros andarem
	set_physics_process(false)
	var erro := _ler_config()
	if erro != "":
		printerr("SERVIDOR_ERRO config: ", erro)
		get_tree().quit(SAIDA_CONFIG)
		return
	for nome in ["Mixagem", "Diagnostico", "Desempenho", "QualidadeMobile"]:
		var no := get_node_or_null("/root/" + nome)
		if no:
			no.set_process(false)
			no.set_physics_process(false)
	_montar()
	# a porta so abre com tudo pronto: conectar nela serve de healthcheck
	if _srv.listen(int(cfg.porta), str(cfg.bind)) != OK:
		printerr("SERVIDOR_ERRO porta ocupada ou invalida: ", cfg.porta)
		get_tree().quit(SAIDA_PORTA)
		return
	var quer_udp := int(cfg.porta) if int(cfg.udp_porta) < 0 else int(cfg.udp_porta)
	if quer_udp > 0:
		var en := ENetConnection.new()
		var max_peers := maxi(assentos.size() * 2 + PENDENTES_MAX, 32)
		if en.create_host_bound(str(cfg.bind), quer_udp, max_peers, 2, 0, 0) == OK:
			_enet = en
			_udp_porta = en.get_local_port()
		else:
			printerr("SERVIDOR_AVISO udp indisponivel na porta ", quer_udp)
	_vazio_desde = Time.get_ticks_msec()
	set_physics_process(true)
	print("SERVIDOR_PRONTO ", JSON.stringify({"porta": _srv.get_local_port(), "udp_porta": _udp_porta, "match_id": cfg.match_id}))

func _exit_tree() -> void:
	if _enet != null:
		_enet.destroy()
		_enet = null
	if modo_p2p:
		var p2p := get_node_or_null("/root/SalaP2P")
		if p2p:
			if p2p.pacote_servidor.is_connected(_ao_pacote_p2p):
				p2p.pacote_servidor.disconnect(_ao_pacote_p2p)
			if p2p.cliente_saiu.is_connected(_ao_cliente_p2p_saiu):
				p2p.cliente_saiu.disconnect(_ao_cliente_p2p_saiu)

func _preparar_assentos_p2p() -> void:
	cfg.arena = Arenas.id(str(cfg.get("arena", Arenas.PADRAO)))
	assentos.clear()
	for a in cfg.assentos:
		if not a is Dictionary:
			continue
		assentos.append({
			"car": int(a.get("car", 0)),
			"role": str(a.get("role", "driver")),
			"token": str(a.get("token", "")),
			"modelo": int(a.get("modelo", -1)),
			"peer_id": int(a.get("peer_id", 0)),
			"conectado": false,
			"ws": null,
			"enet": null,
			"zip": true,
			"visto": -1,
			"enviado": 0,
			"credito": float(MSG_POR_S),
			"excesso": 0,
			"evento_seq": 0,
		})

# ---------------------------------------------------------------- configuracao

func _ler_config() -> String:
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			args[a.substr(2).get_slice("=", 0)] = a.substr(a.find("=") + 1) if "=" in a else ""
	if args.has("config"):
		var lido: Variant = JSON.parse_string(FileAccess.get_file_as_string(args.config))
		if not lido is Dictionary:
			return "arquivo ausente ou JSON invalido"
		for k in cfg:
			if lido.has(k):
				cfg[k] = lido[k]
	if args.has("porta"):
		cfg.porta = args.porta
	if args.has("partida"):
		cfg.match_id = args.partida
	for k in ["arena", "bind", "udp_porta", "espera_s", "vazio_s", "max_s", "nitro"]:
		if args.has(k):
			cfg[k] = args[k]
	if args.has("tokens"): # teste a mao: um motorista por token, carros 0, 1, 2...
		cfg.assentos = []
		for t in str(args.tokens).split(",", false):
			cfg.assentos.append({"car": cfg.assentos.size(), "role": "driver", "token": t})
	if int(cfg.porta) < 1 or int(cfg.porta) > 65535:
		return "porta invalida"
	if str(cfg.match_id) == "":
		return "match_id vazio"
	if not cfg.arena is String or not Arenas.existe(cfg.arena):
		return "arena desconhecida: %s" % cfg.arena
	cfg.arena = Arenas.id(cfg.arena)
	if not cfg.assentos is Array or cfg.assentos.is_empty():
		return "sem assentos"
	var tokens := {}
	var lugares := {}
	for a in cfg.assentos:
		if not a is Dictionary:
			return "assento invalido"
		var car := int(a.get("car", -1))
		var papel := str(a.get("role", "driver"))
		var token := str(a.get("token", ""))
		var modelo := int(a.get("modelo", -1))
		if car < 0 or car >= Arenas.dados(cfg.arena).max_carros or not papel in ["driver", "gunner"] or token == "" or modelo >= CarroServidor.MODELOS.size():
			return "assento invalido (carro %d)" % car
		if tokens.has(token) or lugares.has([car, papel]):
			return "token ou lugar repetido (carro %d)" % car
		tokens[token] = true
		lugares[[car, papel]] = true
		assentos.append({"car": car, "role": papel, "token": token, "modelo": modelo, "ws": null, "enet": null, "credito": float(MSG_POR_S), "excesso": 0})
	return ""

func _montar() -> void:
	arena = Arenas.criar(cfg.arena)
	arena.name = "Arena"
	arena.so_fisica = true
	add_child(arena)
	arena.set_process(false) # so anima enfeites
	combate = CombateServidor.new()
	combate.arena = arena
	combate.evento.connect(_evento)
	var bases: Array[Transform3D] = arena.pontos_de_partida()
	var lugares: Array[Dictionary] = assentos.duplicate()
	var humanos := {} # carros com motorista humano
	for a in assentos:
		if a.role == "driver":
			humanos[int(a.car)] = true
	var de_bot := {}
	if cfg.participantes is Array:
		for p in cfg.participantes:
			if p is Dictionary and p.get("bot", false) == true and str(p.get("role", "")) == "driver":
				var car := int(p.get("car", -1))
				if car >= 0 and car < Arenas.dados(cfg.arena).max_carros and not humanos.has(car):
					de_bot[car] = true
					lugares.append({"car": car, "role": "driver", "modelo": car % CarroServidor.MODELOS.size()})
	lugares.sort_custom(func(x, y): return int(x.car) < int(y.car))
	for a in lugares:
		if carros.has(a.car):
			if a.role == "driver" and a.modelo >= 0:
				carros[a.car].modelo = a.modelo
			continue
		var c := CarroServidor.new()
		c.arena = arena
		c.combate = combate
		c.modelo = maxi(a.modelo, 0)
		c.skin_rede = "padrao"
		c.set_meta("car", int(a.car))
		placar[int(a.car)] = {"car": int(a.car), "kills": 0, "deaths": 0, "saldo": 0}
		if de_bot.has(int(a.car)):
			var bot := BotServidor.new()
			bot.carro = c
			bot.combate = combate
			bot.nivel = str(cfg.nivel_bots) if BotServidor.NIVEIS.has(str(cfg.nivel_bots)) else "medio"
			c.modelo = int(a.car) % CarroServidor.MODELOS.size()
			c.piloto = bot
			c.mira = bot
			c._armas_tick = true # o bot anda um passo por tick: as armas tambem
			c.add_child(bot)
			bots[int(a.car)] = bot
		else:
			c.piloto = PilotoRemoto.new()
			c.add_child(c.piloto)
			c.mira = MiraRemota.new()
			c.mira.carro = c
			c.mira.combate = combate
			c.mira.entrada = c.piloto
			c.add_child(c.mira)
		c.transform = bases[a.car % bases.size()]
		if a.car < cfg.bases.size(): # so para teste: carros na mesma base, um a frente do outro
			c.transform = bases[int(cfg.bases[a.car]) % bases.size()].translated_local(Vector3(0, 0, -12.0 * a.car))
		if a.car < cfg.poses.size(): # so para teste: [x, z, graus, andar] da largada de cada carro
			var po: Array = cfg.poses[a.car]
			c.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(po[2]))), Vector3(float(po[0]), arena.altura_em(float(po[0]), float(po[1]), float(po[3]) if po.size() > 3 else 0.0) + 1.0, float(po[1])))
		carros[a.car] = c
		if combate.carro == null:
			combate.carro = c
		else:
			combate.inimigos.append(c)
	add_child(combate)
	if not bots.is_empty():
		print("SERVIDOR_BOTS nivel=%s n=%d" % [bots.values()[0].nivel, bots.size()])
	for c in carros.values():
		add_child(c)
		c.set_physics_process(false) # humano: o passo vem do piloto; bot: liga quando alguem entrar
		c.nitro = float(cfg.nitro) # so para teste: sem dano, nada enche a barra nesta fase
	for a in assentos:
		if a.role == "gunner":
			var entrada := PilotoRemoto.new()
			entrada.so_gatilho = true
			add_child(entrada)
			atiradores[int(a.car)] = entrada
	esferas_poder = EsferasPoder.new()
	esferas_poder.combate = combate
	esferas_poder.coletada.connect(func(car: Node3D, i: int, _poder: String): _evento({"tipo": "coleta", "autor": car.get_meta("car", -1), "orb": i}))
	add_child(esferas_poder)
	efeitos_poder = EfeitosPoder.new()
	efeitos_poder.combate = combate
	combate.poderes = efeitos_poder
	add_child(efeitos_poder)
	for i in mini(cfg.poderes_teste.size(), carros.size()): # so para teste: comeca com um poder guardado
		if carros.has(i):
			carros[i].poder.guardar(str(cfg.poderes_teste[i]))
	for bot in bots.values():
		bot.set_physics_process(false)
	for no in [esferas_poder, efeitos_poder, combate.tanuki]:
		no.set_physics_process(false) # o mundo so comeca com o primeiro jogador
	var lista: Array = cfg.participantes if cfg.participantes is Array and not cfg.participantes.is_empty() else assentos
	resultado.configurar(cfg.regras, lista.map(func(p): return {"car": int(p.get("car", -1)), "role": str(p.get("role", "driver")), "bot": p.get("bot", false)}), str(cfg.finish_url))
	add_child(resultado)
	combate.ferido.connect(resultado.dano)
	esferas_poder.coletada.connect(func(car: Node3D, _i: int, _poder: String): resultado.esfera(car.get_meta("car", -1)))
	var depois := Depois.new()
	depois.process_physics_priority = 100
	depois.chamar = _fim_do_passo
	add_child(depois)

# ---------------------------------------------------------------- rede

func _physics_process(delta: float) -> void:
	_inicio_us = Time.get_ticks_usec()
	tick += 1
	if not modo_p2p:
		_aceitar()
		_atender_enet(delta)
		for a in assentos:
			if a.ws != null:
				_atender(a, delta)
	else:
		for a in assentos:
			if a.get("conectado", false):
				a.credito = minf(a.credito + MSG_POR_S * delta, MSG_POR_S)
	if modo_p2p and not _alguem_entrou: # sala: ninguem anda ate todos terem carregado
		_esperando += delta
		_liberar_partida()
		return
	# cada carro anda pelo seu piloto: um passo por input, na ordem em que o cliente simulou
	for c in carros.values():
		if bots.has(int(c.get_meta("car"))):
			_bot_atirador(int(c.get_meta("car")))
			continue
		c.piloto.sem_input += 1
		if c.piloto.sem_input > SEM_INPUT:
			c.piloto.soltar()
		if c.morto:
			c._physics_process(delta) # respawn avanca uma vez por tick do servidor
			continue
		for i in c.piloto.passos_neste_tick():
			c.piloto.proximo()
			c._physics_process(delta)
		var car_id: int = c.get_meta("car")
		var entrada: Node = c.piloto
		if atiradores.has(car_id):
			for a in assentos:
				if int(a.car) == car_id and a.role == "gunner" and _assento_ativo(a):
					entrada = atiradores[car_id]
					entrada.sem_input += 1
					if entrada.sem_input > SEM_INPUT:
						entrada.soltar()
					break
		c.mira.entrada = entrada
		c.mira.ler_intencao()
		var tiro_motorista: bool = c.piloto.tiro
		c.piloto.tiro = entrada.tiro
		c.armas_tick(delta)
		c.piloto.tiro = tiro_motorista
		var duo: bool = entrada != c.piloto
		if c.piloto.pedido_poder:
			c.piloto.pedido_poder = false
			c.usar_poder("motorista" if duo else "")
		if duo and entrada.pedido_poder:
			entrada.pedido_poder = false
			c.usar_poder("atirador")

func _bot_atirador(car: int) -> void:
	var bot: Node = bots[car]
	bot.atirador = null
	for a in assentos:
		if int(a.car) == car and a.role == "gunner" and _assento_ativo(a):
			var e: Node = atiradores[car]
			e.sem_input += 1
			if e.sem_input > SEM_INPUT:
				e.soltar()
			bot.atirador = e
			if e.pedido_poder:
				e.pedido_poder = false
				carros[car].usar_poder("atirador")

func _comecar_mundo() -> void:
	for no in [esferas_poder, efeitos_poder, combate.tanuki]:
		no.set_physics_process(true)
	for car in bots:
		bots[car].set_physics_process(true)
		carros[car].set_physics_process(true)

func _aceitar() -> void:
	var agora := Time.get_ticks_msec()
	while _srv.is_connection_available():
		var tcp := _srv.take_connection()
		if _pendentes.size() >= PENDENTES_MAX:
			tcp.disconnect_from_host()
			continue
		tcp.set_no_delay(true)
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 16384
		ws.outbound_buffer_size = FILA_MAX * 2
		if ws.accept_stream(tcp) == OK:
			_pendentes.append({"ws": ws, "ate": agora + APERTO_MAX_MS})
	for p in _pendentes.duplicate():
		p.ws.poll()
		var st: int = p.ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			_pendentes.erase(p)
			_identificar(p.ws)
		elif st == WebSocketPeer.STATE_CLOSED or agora > p.ate:
			_pendentes.erase(p)
	for s in _saindo.duplicate():
		s.ws.poll()
		if s.ws.get_ready_state() == WebSocketPeer.STATE_CLOSED or agora > s.ate:
			_saindo.erase(s)

func _fechar(ws: WebSocketPeer, codigo: int, motivo: String) -> void:
	ws.close(codigo, motivo)
	_saindo.append({"ws": ws, "ate": Time.get_ticks_msec() + 2000})

func _identificar(ws: WebSocketPeer) -> void:
	var q := {}
	for par in ws.get_requested_url().get_slice("?", 1).split("&", false):
		q[par.get_slice("=", 0)] = par.substr(par.find("=") + 1).uri_decode()
	if str(q.get("match_id", "")) != str(cfg.match_id):
		_fechar(ws, WS_PARTIDA, "partida desconhecida")
		return
	for a in assentos:
		if a.token != str(q.get("token", "")):
			continue
		var voltou: bool = a.ws != null or a.enet != null
		if a.ws != null: # mesmo jogador em outra conexao: vale a nova
			_fechar(a.ws, WS_SUBSTITUIDO, "conectado em outro lugar")
			a.ws = null
		if a.enet != null:
			_fechar_enet(a.enet, WS_SUBSTITUIDO)
			a.enet = null
		a.ws = ws
		a.zip = str(q.get("z", "")) == "1" # app novo aceita snapshot comprimido
		a.visto = -1 # -1: ainda nao informou (app antigo nunca informa e recebe tudo)
		a.enviado = 0
		a.credito = float(MSG_POR_S)
		a.excesso = 0
		a.evento_seq = evento_seq
		if not _alguem_entrou:
			_comecar_mundo()
		_alguem_entrou = true
		var c: CharacterBody3D = carros[a.car]
		if a.role == "driver":
			c.piloto.recomecar() # cada conexao recomeca a contagem em 1
			_escolher_visual(a, c, q)
		elif atiradores.has(int(a.car)):
			atiradores[int(a.car)].recomecar()
		var outros := []
		for o in assentos:
			if o != a and _assento_ativo(o):
				outros.append({"car": o.car, "role": o.role, "bot": false})
		for car in bots:
			outros.append({"car": car, "role": "driver", "bot": true})
		_mandar(ws, "welcome", {"car": a.car, "role": a.role, "tick": tick, "tick_hz": TICK_HZ, "snap_hz": TICK_HZ / PASSOS_POR_SNAP, "peers": outros, "combate": true, "arena": cfg.arena, "gente": _gente()})
		if not fim.is_empty():
			_mandar(ws, "fim", fim)
		if not voltou:
			_avisar(a, "peer_joined")
		return
	_fechar(ws, WS_TOKEN, "token invalido")

## Primeira escolha do motorista; reconectar nao permite trocar modelo/skin no meio da partida.
func _escolher_visual(a: Dictionary, c: CharacterBody3D, q: Dictionary) -> void:
	if a.get("visual_escolhido", false):
		return
	# na sala P2P o pedido chega por JSON, que devolve numero como float ("2.0" nao passa no is_valid_int)
	var bruto: Variant = q.get("modelo", "")
	var pedido := str(int(bruto)) if bruto is float else str(bruto)
	if a.modelo < 0 and pedido.is_valid_int():
		a.modelo = clampi(int(pedido), 0, CarroServidor.MODELOS.size() - 1)
	var modelo := maxi(int(a.modelo), 0)
	var arq := str(CarroServidor.MODELOS[modelo].cena.resource_path.get_file().get_basename())
	var skin := Skins.normalizar(arq, q.get("skin", "padrao"))
	a.visual_escolhido = true
	resultado.visuais[int(a.car)] = {"modelo": modelo, "skin": skin}
	if c.modelo != modelo or c.skin_rede != skin:
		c.modelo = modelo
		c.skin_rede = skin
		c._montar()
		c.nitro = float(cfg.nitro)
		if a.car < cfg.poderes_teste.size():
			c.poder.guardar(str(cfg.poderes_teste[a.car]))

func _atender(a: Dictionary, delta: float) -> void:
	var ws: WebSocketPeer = a.ws
	ws.poll()
	a.credito = minf(a.credito + MSG_POR_S * delta, MSG_POR_S)
	while ws.get_available_packet_count() > 0:
		var pacote := ws.get_packet()
		if a.credito < 1.0:
			a.excesso += 1
			if a.excesso > MSG_POR_S * 5:
				_soltar_assento(a)
				_fechar(ws, WS_EXCESSO, "mensagens demais")
				return
			continue
		a.credito -= 1.0
		if pacote.size() > MSG_MAX or not ws.was_string_packet():
			continue
		var json := JSON.new() # parse_string sujaria o log a cada mensagem ruim
		if json.parse(pacote.get_string_from_utf8()) != OK or not json.data is Dictionary:
			continue
		match json.data.get("type"):
			"input":
				var entrada_d: Variant = json.data.get("data")
				if entrada_d is Dictionary and entrada_d.get("visto") is float:
					a.visto = int(entrada_d.visto)
				if a.role == "driver": # o atirador so assiste nesta fase
					carros[a.car].piloto.aplicar(json.data.get("data"))
				elif atiradores.has(int(a.car)):
					atiradores[int(a.car)].aplicar(json.data.get("data"))
			"ping":
				var d: Variant = json.data.get("data")
				_mandar(ws, "pong", {"t": d.get("t") if d is Dictionary else null})
	if ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_soltar_assento(a)

## O carro fica na arena, sem ninguem nos pedais; o mesmo token volta para ele.
func _soltar_assento(a: Dictionary) -> void:
	a.ws = null
	a.enet = null
	if a.role == "driver":
		carros[a.car].piloto.soltar()
	_avisar(a, "peer_left")

func _assento_ativo(a: Dictionary) -> bool:
	return bool(a.get("conectado", false)) if modo_p2p else (a.ws != null or a.enet != null)

func _fechar_enet(peer: ENetPacketPeer, codigo: int) -> void:
	if peer != null and peer.get_state() != ENetPacketPeer.STATE_DISCONNECTED:
		peer.peer_disconnect_later(codigo)
	if _enet != null:
		_enet.flush()

func _mandar_enet(peer: ENetPacketPeer, tipo: String, dados: Dictionary, confiavel := true, sem_ordem := false) -> void:
	if peer == null or peer.get_state() != ENetPacketPeer.STATE_CONNECTED:
		return
	var bytes := PackedByteArray([0])
	bytes.append_array(JSON.stringify({"type": tipo, "data": dados}).to_utf8_buffer())
	if confiavel:
		peer.send(0, bytes, ENetPacketPeer.FLAG_RELIABLE)
	elif sem_ordem:
		peer.send(1, bytes, ENetPacketPeer.FLAG_UNSEQUENCED)
	else:
		peer.send(1, bytes, ENetPacketPeer.FLAG_UNRELIABLE_FRAGMENT)

func _decodificar_enet(pacote: PackedByteArray) -> Variant:
	if pacote.size() < 2:
		return null
	var corpo := pacote.slice(1)
	if pacote[0] == 1:
		corpo = corpo.decompress_dynamic(1 << 16, FileAccess.COMPRESSION_DEFLATE)
	elif pacote[0] != 0:
		return null
	var json := JSON.new()
	if json.parse(corpo.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return null
	return json.data

func _identificar_enet(peer: ENetPacketPeer, d: Dictionary) -> void:
	if str(d.get("match_id", "")) != str(cfg.match_id):
		_fechar_enet(peer, WS_PARTIDA)
		return
	var token := str(d.get("token", ""))
	for a in assentos:
		if a.token != token:
			continue
		var voltou: bool = a.ws != null or a.enet != null
		if a.ws != null:
			_fechar(a.ws, WS_SUBSTITUIDO, "conectado em outro lugar")
			a.ws = null
		if a.enet != null and a.enet != peer:
			_fechar_enet(a.enet, WS_SUBSTITUIDO)
			a.enet = null
		a.enet = peer
		a.zip = int(d.get("z", 1)) != 0
		a.visto = -1
		a.enviado = 0
		a.credito = float(MSG_POR_S)
		a.excesso = 0
		a.evento_seq = evento_seq
		if not _alguem_entrou:
			_comecar_mundo()
		_alguem_entrou = true
		var c: CharacterBody3D = carros[a.car]
		if a.role == "driver":
			c.piloto.recomecar()
			_escolher_visual(a, c, {"modelo": d.get("modelo", ""), "skin": str(d.get("skin", "padrao"))})
		elif atiradores.has(int(a.car)):
			atiradores[int(a.car)].recomecar()
		var outros := []
		for o in assentos:
			if o != a and _assento_ativo(o):
				outros.append({"car": o.car, "role": o.role, "bot": false})
		for car in bots:
			outros.append({"car": car, "role": "driver", "bot": true})
		_mandar_enet(peer, "welcome", {"car": a.car, "role": a.role, "tick": tick, "tick_hz": TICK_HZ, "snap_hz": TICK_HZ / PASSOS_POR_SNAP, "peers": outros, "combate": true, "arena": cfg.arena, "gente": _gente()}, true)
		if not fim.is_empty():
			_mandar_enet(peer, "fim", fim, true)
		if not voltou:
			_avisar(a, "peer_joined")
		if _enet != null:
			_enet.flush()
		return
	_fechar_enet(peer, WS_TOKEN)

func _atender_enet(delta: float) -> void:
	if _enet == null:
		return
	var agora := Time.get_ticks_msec()
	for a in assentos:
		if a.enet != null:
			a.credito = minf(a.credito + MSG_POR_S * delta, MSG_POR_S)
	for p in _enet_pendentes.keys():
		if agora > int(_enet_pendentes[p]):
			_enet_pendentes.erase(p)
			if p.get_state() != ENetPacketPeer.STATE_DISCONNECTED:
				p.peer_disconnect_now(WS_TOKEN)
	var flushear := false
	while _enet != null:
		var ev := _enet.service(0)
		var tipo: int = int(ev[0])
		if tipo == ENetConnection.EVENT_NONE or tipo == ENetConnection.EVENT_ERROR:
			break
		var peer: ENetPacketPeer = ev[1]
		if tipo == ENetConnection.EVENT_CONNECT:
			if _enet_pendentes.size() >= PENDENTES_MAX:
				peer.peer_disconnect_now(WS_EXCESSO)
			else:
				peer.set_timeout(16, 4000, 12000)
				_enet_pendentes[peer] = agora + APERTO_MAX_MS
		elif tipo == ENetConnection.EVENT_DISCONNECT:
			_enet_pendentes.erase(peer)
			for a in assentos:
				if a.enet == peer:
					_soltar_assento(a)
					break
		elif tipo == ENetConnection.EVENT_RECEIVE:
			var pacote := peer.get_packet()
			var dono: Variant = null
			for a in assentos:
				if a.enet == peer:
					dono = a
					break
			if dono == null:
				if not _enet_pendentes.has(peer) or pacote.size() > MSG_MAX * 2:
					continue
				var msg: Variant = _decodificar_enet(pacote)
				if msg is Dictionary and str(msg.get("type", "")) == "hello" and msg.get("data") is Dictionary:
					_enet_pendentes.erase(peer)
					_identificar_enet(peer, msg.data)
				continue
			if dono.credito < 1.0:
				dono.excesso += 1
				if dono.excesso > MSG_POR_S * 5:
					_soltar_assento(dono)
					_fechar_enet(peer, WS_EXCESSO)
				continue
			dono.credito -= 1.0
			if pacote.size() > MSG_MAX:
				continue
			var msg: Variant = _decodificar_enet(pacote)
			if not msg is Dictionary:
				continue
			match str(msg.get("type", "")):
				"input":
					var entrada_d: Variant = msg.get("data")
					if entrada_d is Dictionary and (entrada_d.get("visto") is float or entrada_d.get("visto") is int):
						dono.visto = int(entrada_d.visto)
					if dono.role == "driver":
						carros[dono.car].piloto.aplicar(entrada_d)
					elif atiradores.has(int(dono.car)):
						atiradores[int(dono.car)].aplicar(entrada_d)
				"ping":
					var d: Variant = msg.get("data")
					_mandar_enet(peer, "pong", {"t": d.get("t") if d is Dictionary else null}, false, true)
					flushear = true
	if flushear and _enet != null:
		_enet.flush()

func _mandar_assento(a: Dictionary, tipo: String, dados: Dictionary, confiavel := true) -> void:
	if modo_p2p:
		var p2p := get_node_or_null("/root/SalaP2P")
		if p2p and a.get("conectado", false):
			var txt := JSON.stringify({"type": tipo, "data": dados})
			var bytes := PackedByteArray([0])
			bytes.append_array(txt.to_utf8_buffer())
			p2p.mandar_para_cliente(int(a.get("peer_id", 0)), bytes, confiavel)
		return
	if a.enet != null:
		_mandar_enet(a.enet, tipo, dados, confiavel)
		if _enet != null:
			_enet.flush()
		return
	if a.ws != null:
		_mandar(a.ws, tipo, dados)

func _ao_pacote_p2p(peer_id: int, dados: PackedByteArray) -> void:
	if not modo_p2p or dados.is_empty():
		return
	var a: Variant = null
	for item in assentos:
		if int(item.get("peer_id", 0)) == peer_id:
			a = item
			break
	if a == null:
		return
	var txt := dados.slice(1).get_string_from_utf8() if dados[0] == 0 else dados.get_string_from_utf8()
	var json := JSON.new()
	if json.parse(txt) != OK or not json.data is Dictionary:
		return
	var tipo := str(json.data.get("type", ""))
	var d: Variant = json.data.get("data", {})
	match tipo:
		"hello":
			if a.conectado: # o aparelho repete o hello ate ter resposta: nao zera nada
				_dar_boas_vindas(a)
				return
			a.conectado = true
			a.visto = -1
			a.enviado = 0
			a.credito = float(MSG_POR_S)
			a.excesso = 0
			a.evento_seq = evento_seq
			var c: CharacterBody3D = carros[a.car]
			if a.role == "driver":
				c.piloto.recomecar()
				if d is Dictionary:
					_escolher_visual(a, c, {"modelo": d.get("modelo", ""), "skin": str(d.get("skin", "padrao"))})
			elif atiradores.has(int(a.car)):
				atiradores[int(a.car)].recomecar()
			_dar_boas_vindas(a)
			if not _alguem_entrou:
				_liberar_partida()
			if not fim.is_empty():
				_mandar_assento(a, "fim", fim)
		"input":
			if d is Dictionary and (d.get("visto") is float or d.get("visto") is int):
				a.visto = int(d.visto)
			if a.role == "driver":
				carros[a.car].piloto.aplicar(d)
			elif atiradores.has(int(a.car)):
				atiradores[int(a.car)].aplicar(d)
		"ping":
			_mandar_assento(a, "pong", {"t": d.get("t") if d is Dictionary else null})

func _dar_boas_vindas(a: Dictionary) -> void:
	var outros := []
	for o in assentos:
		if o != a and _assento_ativo(o):
			outros.append({"car": o.car, "role": o.role, "bot": false})
	for car in bots:
		outros.append({"car": car, "role": "driver", "bot": true})
	_mandar_assento(a, "welcome", {"car": a.car, "role": a.role, "tick": tick, "tick_hz": TICK_HZ, "snap_hz": TICK_HZ / PASSOS_POR_SNAP, "peers": outros, "combate": true, "arena": cfg.arena, "gente": _gente(), "espera": not _alguem_entrou})

## Sala P2P: o mundo so comeca quando todos os aparelhos (o do anfitriao inclusive) terminaram de carregar.
func _liberar_partida() -> void:
	var prontos := 0
	for a in assentos:
		if a.conectado:
			prontos += 1
		elif int(a.peer_id) > 0 and not a.get("saiu", false) and _esperando < ESPERA_JOGADORES:
			return
	if prontos == 0:
		return
	_comecar_mundo()
	_alguem_entrou = true
	for a in assentos:
		_mandar_assento(a, "comecar", {})

func _ao_cliente_p2p_saiu(peer_id: int) -> void:
	for a in assentos:
		if int(a.get("peer_id", 0)) == peer_id:
			a.conectado = false
			a["saiu"] = true
			if a.role == "driver":
				carros[a.car].piloto.soltar()
			_avisar(a, "peer_left")

func _avisar(a: Dictionary, tipo: String) -> void:
	for o in assentos:
		if o != a and _assento_ativo(o):
			_mandar_assento(o, tipo, {"car": a.car, "role": a.role})

## Quem esta em cada assento, para o placar: [carro, papel, e bot, nome]. O nome so existe se o backend mandar "nome" em participantes.
func _gente() -> Array:
	var lista: Array = cfg.participantes if cfg.participantes is Array and not cfg.participantes.is_empty() else assentos
	return lista.map(func(p): return [int(p.get("car", -1)), str(p.get("role", "driver")), p.get("bot", false) == true, str(p.get("nome", "")).left(24)])

func _mandar(ws: WebSocketPeer, tipo: String, dados: Dictionary) -> void:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify({"type": tipo, "data": dados}))

# ---------------------------------------------------------------- snapshot e fim

func _fim_do_passo() -> void:
	if not is_physics_processing():
		return
	for i in carros:
		var p: RefCounted = carros[i].poder
		if p.ativacoes != _ativacoes.get(i, 0):
			_ativacoes[i] = p.ativacoes
			_evento({"tipo": "poder", "autor": i, "poder": p.ultimo_acionado})
	if tick % PASSOS_POR_SNAP == 0:
		combate.soltar_danos()
		_enviar_snapshot()
	if _alguem_entrou:
		_contar()
	_durou.append(Time.get_ticks_usec() - _inicio_us)
	if tick % TICK_HZ == 0:
		_ver_se_acabou()

func _enviar_snapshot() -> void:
	var lista := []
	for i in carros:
		lista.append(_pose(i, carros[i]))
	var quebrados := [] # caixotes e tambores partidos agora (indice em arena._quebraveis)
	for i in arena._quebraveis.size():
		if not arena._quebraveis[i][0].visible:
			quebrados.append(i)
	var orbs := [] # esferas coletadas, esperando voltar
	for i in esferas_poder.esferas.size():
		if not esferas_poder.esferas[i].ativa:
			orbs.append(i)
	var granadas := [] # em voo: [id, x, y, z]
	for g in efeitos_poder._granadas + combate.tanuki.granadas:
		var gp: Vector3 = g.no.global_position
		granadas.append([g.no.get_instance_id(), snappedf(gp.x, 0.01), snappedf(gp.y, 0.01), snappedf(gp.z, 0.01)])
	var iscas := [] # [id, carro dono, x, y, z]
	for i in efeitos_poder.iscas:
		if is_instance_valid(i) and not i.morto:
			var ip: Vector3 = i.global_position
			iscas.append([i.get_instance_id(), i.dono.get_meta("car", -1), snappedf(ip.x, 0.01), snappedf(ip.y, 0.01), snappedf(ip.z, 0.01)])
	var corpo := '%s,"qb":%s,"orbs":%s,"gr":%s,"iscas":%s,"ms":%s' % [JSON.stringify(lista), JSON.stringify(quebrados),
		JSON.stringify(orbs), JSON.stringify(granadas), JSON.stringify(iscas), JSON.stringify(combate.foguetes())] # igual para todos
	for l in resultado.ranking(): # mesma ordem e mesmo saldo que decidem o fim da partida
		if placar.has(l.car):
			placar[l.car].saldo = l.saldo
			placar[l.car].pos = l.pos
	var jogo := [snappedf(maxf(resultado.duracao_s - resultado.tempo, 0.0), 0.1), resultado.alvo_pontos]
	var mandou_enet := false
	for a in assentos:
		if modo_p2p:
			if not a.get("conectado", false):
				continue
			if int(a.get("visto", -1)) >= 0 and int(a.get("enviado", 0)) - int(a.visto) > ATRASO_MAX:
				continue
		elif a.enet != null:
			if a.enet.get_state() != ENetPacketPeer.STATE_CONNECTED:
				continue
		else:
			if a.ws == null or a.ws.get_ready_state() != WebSocketPeer.STATE_OPEN or a.ws.get_current_outbound_buffered_amount() > FILA_MAX:
				continue
			if int(a.get("visto", -1)) >= 0 and int(a.get("enviado", 0)) - int(a.visto) > ATRASO_MAX:
				continue
		a.enviado = tick
		var ack: int = carros[a.car].piloto.seq if a.role == "driver" else 0
		var novos: Array = eventos.filter(func(e): return int(e.id) > int(a.get("evento_seq", 0)))
		var eu := JSON.stringify(carros[a.car].estado_fisico()) if a.role == "driver" else "[]"
		# minas grudentas (estado: voo, grudada ou plantada; visibilidade por dono aplicada no cliente)
		var minas := []
		for m in combate.tanuki.minas:
			if not is_instance_valid(m.no) or not is_instance_valid(m.dono):
				continue
			var dono: int = m.dono.get_meta("car", -1)
			var mp: Vector3 = m.no.global_position
			var mq: Quaternion = m.no.global_basis.get_rotation_quaternion()
			minas.append([m.no.get_instance_id(), dono, true, mp.x, mp.y, mp.z, mq.x, mq.y, mq.z, mq.w, str(m.get("estado", "plantada"))])
		var serras := [] # [id, estado, dono, vitima, pos e giro] (presa: relativos a lataria da vitima)
		for s in combate.tanuki.serras:
			var tr: Transform3D = s.local if s.estado == ArmasTanuki.PRESA else s.no.global_transform
			var q := tr.basis.get_rotation_quaternion()
			var presa: bool = s.estado == ArmasTanuki.PRESA and is_instance_valid(s.vitima)
			serras.append([s.no.get_instance_id(), s.estado, s.dono.get_meta("car", -1), s.vitima.get_meta("car", -1) if presa else -1,
				snappedf(tr.origin.x, 0.01), snappedf(tr.origin.y, 0.01), snappedf(tr.origin.z, 0.01),
				snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001), snappedf(q.w, 0.001)])
		var meu: CharacterBody3D = carros[a.car]
		var arm := JSON.stringify([meu._pente, meu._reserva, meu._recarga, meu._ativa])
		var eventos_snap: Array = novos
		if not modo_p2p and a.get("enet") != null and not novos.is_empty():
			# eventos (abate, tiro, explosao, coleta) saem confiaveis no canal 0 para nunca se perderem em UDP
			_mandar_enet(a.enet, "ev", {"eventos": novos}, true)
			eventos_snap = []
			mandou_enet = true
		var txt := '{"type":"snap","data":{"tick":%d,"ack":%d,"e":%s,"carros":%s,"eventos":%s,"placar":%s,"jogo":%s,"minas":%s,"serras":%s,"arm":%s}}' % [tick, ack, eu, corpo, JSON.stringify(eventos_snap), JSON.stringify(placar.values()), JSON.stringify(jogo), JSON.stringify(minas), JSON.stringify(serras), arm]
		var tamanho := txt.length()
		if modo_p2p:
			var p2p := get_node_or_null("/root/SalaP2P")
			if p2p:
				var pacote := PackedByteArray([1])
				pacote.append_array(txt.to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE))
				tamanho = pacote.size()
				p2p.mandar_para_cliente(int(a.get("peer_id", 0)), pacote, false)
		elif a.enet != null:
			var pacote := PackedByteArray([1]) if a.get("zip", true) else PackedByteArray([0])
			var dados_snap := txt.to_utf8_buffer()
			pacote.append_array(dados_snap.compress(FileAccess.COMPRESSION_DEFLATE) if a.get("zip", true) else dados_snap)
			tamanho = pacote.size()
			a.enet.send(1, pacote, ENetPacketPeer.FLAG_UNRELIABLE_FRAGMENT)
			mandou_enet = true
		elif a.get("zip", false): # ~3x menor: cabe em ligacoes longas e com perda
			var pacote := txt.to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE)
			tamanho = pacote.size()
			a.ws.send(pacote)
		else:
			a.ws.send_text(txt)
		a.evento_seq = evento_seq
		_bytes += tamanho
		_snaps += 1
	if mandou_enet and _enet != null:
		_enet.flush()

func _pose(i: int, c: CharacterBody3D) -> Dictionary:
	var p := c.global_position
	var q := c.global_basis.get_rotation_quaternion()
	var v := c.velocity
	return {"car": i, "bot": bots.has(i), "vm": c.vida_max, "es": snappedf(efeitos_poder._escudo.get(c, 0.0), 0.1),
		"pw": [c.poder.id, c.poder.ativo, snappedf(c.poder.restante, 0.01), c.poder.usos, c.poder.duracao_total, c.poder.reserva], "m": c.modelo, "skin": Skins.id_de(c), "vida": c.vida, "morto": c.morto, "renasce": c.renasce, "geracao": c.geracao, "municao": c.municao, "sp": c._soprando > 0.0,
		"p": [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)],
		"q": [snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf(q.w, 0.0001)],
		"lv": [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)],
		"v": snappedf(c.velocidade, 0.01), "t": snappedf(c._torre.rotation.y, 0.001),
		# estado escondido que a predicao do cliente precisa para repetir a conta
		"g": snappedf(c._guinada, 0.001), "n": snappedf(c.nitro, 0.1), "tb": snappedf(c.turbo, 0.01), "fs": snappedf(c.freio_seta, 0.01)}

## Distancia, cura e o fim da partida, uma vez por passo.
func _contar() -> void:
	for i in carros:
		var c: CharacterBody3D = carros[i]
		var antes: Array = _antes.get(i, [])
		if not antes.is_empty() and not c.morto and antes[2] == c.geracao:
			var metros: float = (antes[0] as Vector3).distance_to(c.global_position)
			if metros < 5.0: # troca de lugar e volta a base nao contam
				resultado.andou(i, metros)
			if c.vida > antes[1]:
				resultado.cura(i, c.vida - antes[1])
		_antes[i] = [c.global_position, c.vida, c.geracao]
	resultado.tempo += 1.0 / TICK_HZ
	var motivo := resultado.motivo_de_fim()
	if motivo != "":
		_terminar(motivo)

## Congela o mundo, mostra o placar nos aparelhos, grava no backend e sai.
func _terminar(motivo: String) -> void:
	set_physics_process(false)
	for no in [combate, combate.tanuki, esferas_poder, efeitos_poder] + carros.values() + bots.values():
		no.set_physics_process(false)
	fim = {"motivo": motivo, "linhas": resultado.ranking(), "valeu_rank": false if modo_p2p else resultado.vale_rank()}
	_enviar_snapshot() # o ultimo abate vai antes do placar
	for a in assentos:
		if _assento_ativo(a):
			_mandar_assento(a, "fim", fim, true)
	if modo_p2p:
		return
	print("SERVIDOR_PLACAR ", JSON.stringify(fim))
	var gravado: Array = [null]
	(func(): gravado[0] = await resultado.enviar()).call()
	while gravado[0] == null:
		await _atender_no_fim()
	for a in assentos:
		if _assento_ativo(a):
			_mandar_assento(a, "registro", {"ok": gravado[0]}, true)
	var ate := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < ate:
		await _atender_no_fim()
	_encerrar(motivo if gravado[0] else motivo + "_sem_registro")

## Depois do fim: so conexoes (ping e quem reconectar recebe o placar).
func _atender_no_fim() -> void:
	await get_tree().process_frame
	_aceitar()
	_atender_enet(get_process_delta_time())
	for a in assentos:
		if a.ws != null:
			_atender(a, get_process_delta_time())

func _ver_se_acabou() -> void:
	if modo_p2p:
		return
	var agora := Time.get_ticks_msec()
	for a in assentos:
		if a.ws != null or a.enet != null:
			_vazio_desde = agora
	var vazio := (agora - _vazio_desde) / 1000.0
	if tick >= float(cfg.max_s) * TICK_HZ:
		_encerrar("tempo")
	elif not _alguem_entrou and vazio >= float(cfg.espera_s):
		_encerrar("ninguem_entrou")
	elif _alguem_entrou and vazio >= float(cfg.vazio_s):
		_encerrar("vazio")

func _encerrar(motivo: String) -> void:
	set_physics_process(false)
	_srv.stop()
	for a in assentos:
		if a.ws != null:
			a.ws.close(WS_FIM, motivo)
		if a.enet != null:
			_fechar_enet(a.enet, WS_FIM)
	if _enet != null:
		_enet.flush()
	_durou.sort()
	var soma := 0
	for us in _durou:
		soma += us
	print("SERVIDOR_FIM ", JSON.stringify({"motivo": motivo, "ticks": tick,
		"passo_ms_medio": snappedf(soma / 1000.0 / _durou.size(), 0.001), "passo_ms_p99": _durou[int(_durou.size() * 0.99)] / 1000.0,
		"snap_bytes": _bytes / maxi(_snaps, 1), "memoria_mb": snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1)}))
	await get_tree().create_timer(0.3).timeout # deixa o aviso de fechamento sair
	if _enet != null:
		_enet.destroy()
		_enet = null
	get_tree().quit(0)

static func _curto(v: Variant) -> Variant:
	if v is float:
		return snappedf(v, 0.001)
	if v is Array:
		return v.map(_curto)
	return v

func _evento(e: Dictionary) -> void:
	for k in e:
		e[k] = _curto(e[k])
	evento_seq += 1
	e.id = evento_seq
	eventos.append(e)
	if e.tipo == "abate":
		resultado.abate(int(e.autor), int(e.vitima), str(e.arma))
	if eventos.size() > 256:
		eventos.pop_front()
	if e.tipo == "abate":
		if placar.has(int(e.vitima)):
			placar[int(e.vitima)].deaths += 1
		if e.autor != e.vitima and placar.has(int(e.autor)):
			placar[int(e.autor)].kills += 1
