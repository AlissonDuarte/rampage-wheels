## Autoload de sessao P2P para salas personalizadas via EOSG (HMultiplayer + HLobbies + HP2P)
## e modo ENet local para testes headless sem credenciais EOS.
## Sobrevive a troca de cena entre menu.tscn e main.tscn.
extends Node

signal lobby_mudou
signal partida_iniciada(partida: Dictionary)
signal pacote_servidor(peer_id: int, dados: PackedByteArray)
signal pacote_cliente(dados: PackedByteArray)
signal cliente_saiu(peer_id: int)
signal anfitriao_caiu(motivo: String)

const EosConfig := preload("res://scripts/eos_config.gd")
const Arenas := preload("res://scripts/arenas.gd")

const ALFABETO_CODIGO := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const TAM_CODIGO := 6
const BUCKET_SALAS := "rampage:custom"
const MAX_PARTE := 1000

## "eos" em producao; "enet" em testes locais sem credenciais EOS.
var transporte := "eos"
var enet_porta := 17777
var enet_destino := "127.0.0.1:17777"

var ativo := false
var sou_anfitriao := false
var meu_peer_id := 0
var meu_nome := "PILOTO"
var sala := {} # {code, host_id, mode, arena, fill_bots, bot_difficulty, min_cars, max_cars, state, players}
var partida_ativa := {} # configuracao da partida em andamento (para HostP2P / RedePartida)
var erro_ultimo := ""

var _peers := {} # peer_id -> {id, name, peer_id}
var _conectado_sinais := false
var _em_partida := false
var _partes := {}
var _id_partes := 0
var _expulsos := {} # peer_id de quem o anfitriao tirou desta sala

func _ready() -> void:
	_ligar_sinais()

func _ligar_sinais() -> void:
	if _conectado_sinais:
		return
	var hm := _hm()
	if hm == null:
		return
	hm.peer_joined.connect(_ao_peer_entrou)
	hm.peer_left.connect(_ao_peer_saiu)
	hm.ended.connect(_ao_encerrado)
	_conectado_sinais = true

func _hm() -> Node:
	return get_node_or_null("/root/HMultiplayer")

func _hplat() -> Node:
	return get_node_or_null("/root/HPlatform")

func _hauth() -> Node:
	return get_node_or_null("/root/HAuth")

func _hp2p() -> Node:
	return get_node_or_null("/root/HP2P")

func _hlobbies() -> Node:
	return get_node_or_null("/root/HLobbies")

func _gerar_codigo() -> String:
	var s := ""
	for i in TAM_CODIGO:
		s += ALFABETO_CODIGO[randi() % ALFABETO_CODIGO.length()]
	return s

func meu_id_jogador() -> String:
	var auth := _hauth()
	if transporte == "eos" and auth != null and auth.is_logged_in():
		return str(auth.product_user_id)
	return "peer-%d" % meu_peer_id

## Inicializa o EOS SDK (com credenciais locais fora do git), habilita relay P2P e faz login por Device ID.
func garantir_eos_async(apelido: String) -> bool:
	erro_ultimo = ""
	if transporte != "eos":
		return true
	if not EosConfig.configurado():
		erro_ultimo = "EOS não configurado: preencha %s." % EosConfig.CAMINHO_EXEMPLO
		return false
	var plat := _hplat()
	var auth := _hauth()
	var p2p := _hp2p()
	if plat == null or auth == null:
		erro_ultimo = "Plugin EOSG não está carregado."
		return false
	if not plat.is_ready():
		var creds := EosConfig.criar_credenciais()
		var ok: bool = await plat.setup_eos_async(creds)
		if not ok:
			erro_ultimo = "Não foi possível iniciar o Epic Online Services."
			return false
	if p2p != null:
		p2p.set_relay_control(EOS.P2P.RelayControl.AllowRelays)
	if not auth.is_logged_in():
		var nome := apelido.strip_edges()
		if nome == "":
			nome = "PILOTO"
		var logou: bool = await auth.login_anonymous_async(nome)
		if not logou:
			erro_ultimo = "Falha no login EOS por dispositivo."
			return false
	return true

func criar_sala_async(opcoes: Dictionary, apelido: String) -> bool:
	_ligar_sinais()
	erro_ultimo = ""
	if ativo:
		await sair_sala_async()
	meu_nome = apelido.strip_edges() if apelido.strip_edges() != "" else "PILOTO"
	if not await garantir_eos_async(meu_nome):
		return false
	var hm := _hm()
	if hm == null:
		erro_ultimo = "HMultiplayer indisponível."
		return false
	var arena_id := Arenas.id(str(opcoes.get("arena", Arenas.PADRAO)))
	var max_cars: int = Arenas.dados(arena_id).max_carros
	var modo := str(opcoes.get("mode", "solo"))
	var vagas := max_cars * (2 if modo == "duo" else 1)
	var codigo := _gerar_codigo()
	hm.transport = HMultiplayer.Transport.EOS if transporte == "eos" else HMultiplayer.Transport.ENET
	hm.display_name = meu_nome
	var settings := {"max_players": vagas}
	if transporte == "eos":
		settings["bucket_id"] = BUCKET_SALAS
		settings["attributes"] = {
			"code": codigo,
			"mode": modo,
			"arena": arena_id,
			"state": "lobby",
		}
	else:
		settings["port"] = enet_porta
	var ok: bool = await hm.host_async(settings)
	if not ok:
		erro_ultimo = "Não foi possível criar a sala."
		return false
	ativo = true
	sou_anfitriao = true
	_em_partida = false
	meu_peer_id = 1
	var meu_id := meu_id_jogador()
	_peers.clear()
	_expulsos.clear()
	_peers[1] = {"id": meu_id, "name": meu_nome, "peer_id": 1}
	sala = {
		"code": codigo,
		"host_id": meu_id,
		"mode": modo,
		"arena": arena_id,
		"fill_bots": bool(opcoes.get("fill_bots", true)),
		"bot_difficulty": str(opcoes.get("bot_difficulty", "normal")),
		"min_cars": int(opcoes.get("min_cars", 5)),
		"max_cars": max_cars,
		"state": "lobby",
		"players": [_peers[1]],
	}
	lobby_mudou.emit()
	return true

func entrar_sala_async(codigo: String, apelido: String) -> bool:
	_ligar_sinais()
	erro_ultimo = ""
	if ativo:
		await sair_sala_async()
	meu_nome = apelido.strip_edges() if apelido.strip_edges() != "" else "PILOTO"
	if not await garantir_eos_async(meu_nome):
		return false
	var hm := _hm()
	if hm == null:
		erro_ultimo = "HMultiplayer indisponível."
		return false
	hm.transport = HMultiplayer.Transport.EOS if transporte == "eos" else HMultiplayer.Transport.ENET
	hm.display_name = meu_nome
	var alvo: Variant = enet_destino
	if transporte == "eos":
		var lobbies_node := _hlobbies()
		if lobbies_node == null:
			erro_ultimo = "HLobbies indisponível."
			return false
		var encontrados: Array = await lobbies_node.search_by_attribute_async({"code": codigo})
		if encontrados.is_empty():
			erro_ultimo = "Código inválido ou sala fechada."
			return false
		alvo = encontrados[0]
	var ok: bool = await hm.join_async(alvo)
	if not ok:
		erro_ultimo = "Não foi possível entrar na sala."
		return false
	ativo = true
	sou_anfitriao = false
	_em_partida = false
	meu_peer_id = multiplayer.get_unique_id()
	sala = {
		"code": codigo,
		"host_id": "",
		"mode": "solo",
		"arena": Arenas.PADRAO,
		"fill_bots": true,
		"bot_difficulty": "normal",
		"min_cars": 2,
		"max_cars": Arenas.dados(Arenas.PADRAO).max_carros,
		"state": "lobby",
		"players": [],
	}
	_rpc_pedir_estado.rpc_id(1, meu_nome, meu_id_jogador())
	lobby_mudou.emit()
	return true

func sair_sala_async() -> void:
	var estava_ativo := ativo
	ativo = false
	sou_anfitriao = false
	_em_partida = false
	meu_peer_id = 0
	_peers.clear()
	sala = {}
	partida_ativa = {}
	var hm := _hm()
	if estava_ativo and hm != null and hm.is_active():
		await hm.leave_async()
	lobby_mudou.emit()

## Somente o anfitriao, antes da partida: troca regras da sala (quem chama ja validou em salas.gd).
func editar(novas: Dictionary) -> bool:
	if not ativo or not sou_anfitriao or _em_partida or sala.is_empty():
		return false
	for chave in ["mode", "arena", "fill_bots", "bot_difficulty", "min_cars"]:
		if novas.has(chave):
			sala[chave] = novas[chave]
	sala["max_cars"] = Arenas.dados(str(sala.arena)).max_carros
	var hm := _hm()
	if transporte == "eos" and hm != null and hm.lobby != null:
		hm.lobby.add_attribute("mode", str(sala.mode))
		hm.lobby.add_attribute("arena", str(sala.arena))
		hm.lobby.max_members = int(sala.max_cars) * (2 if sala.mode == "duo" else 1)
		hm.lobby.update_async()
	_publicar_lobby()
	return true

## Somente o anfitriao, antes da partida: tira um jogador da sala.
func expulsar(peer_id: int) -> void:
	if not ativo or not sou_anfitriao or _em_partida or peer_id == 1 or not _peers.has(peer_id):
		return
	var uid := str(_peers[peer_id].id)
	_expulsos[peer_id] = true
	_rpc_expulso.rpc_id(peer_id)
	_peers.erase(peer_id)
	_publicar_lobby()
	await get_tree().create_timer(1.0).timeout # o aviso precisa chegar antes do corte
	if not ativo or not sou_anfitriao or not _expulsos.has(peer_id):
		return
	var hm := _hm()
	if transporte == "eos" and hm != null and hm.lobby != null:
		var membro = hm.lobby.get_member_by_product_user_id(uid)
		if membro != null:
			await membro.kick_async()
	var par := multiplayer.multiplayer_peer
	if par != null and peer_id in multiplayer.get_peers():
		par.disconnect_peer(peer_id)

## Somente o anfitriao chama: monta assentos (humanos + bots) e inicia a partida para todos.
func iniciar_partida_anfitriao() -> bool:
	if not ativo or not sou_anfitriao or sala.is_empty():
		return false
	var arena_id := Arenas.id(str(sala.get("arena", Arenas.PADRAO)))
	var modo := str(sala.get("mode", "solo"))
	var fill_bots := bool(sala.get("fill_bots", true))
	var min_cars := int(sala.get("min_cars", 2))
	var max_cars := int(sala.get("max_cars", Arenas.dados(arena_id).max_carros))
	var dif_map := {"easy": "facil", "normal": "medio", "hard": "dificil"}
	var nivel_bots: String = dif_map.get(str(sala.get("bot_difficulty", "normal")), "medio")

	var ordem := _peers.keys()
	ordem.sort()
	var participantes := []
	var assentos := []
	var carros_ocupados := {}
	for i in ordem.size():
		var pid: int = ordem[i]
		var info: Dictionary = _peers[pid]
		var car_idx := (i / 2) if modo == "duo" else i
		var role := ("gunner" if (i % 2 == 1) else "driver") if modo == "duo" else "driver"
		if car_idx >= max_cars:
			break
		carros_ocupados[car_idx] = true
		participantes.append({
			"peer_id": pid,
			"user_id": str(info.id),
			"nome": str(info.name),
			"car": car_idx,
			"car_index": car_idx,
			"role": role,
			"bot": false,
			"is_bot": false,
		})
		assentos.append({
			"peer_id": pid,
			"car": car_idx,
			"role": role,
			"token": "p2p-%d" % pid,
			"modelo": -1,
		})
	if fill_bots:
		var alvo_carros := clampi(min_cars, 2, max_cars)
		for car_idx in alvo_carros:
			if not carros_ocupados.has(car_idx):
				participantes.append({
					"peer_id": 0,
					"user_id": "",
					"nome": "Bot %d" % (car_idx + 1),
					"car": car_idx,
					"car_index": car_idx,
					"role": "driver",
					"bot": true,
					"is_bot": true,
				})
	var partida := {
		"id": "p2p-%s-%d" % [str(sala.get("code", "")), Time.get_ticks_msec()],
		"mode": modo,
		"arena": arena_id,
		"bot_difficulty": str(sala.get("bot_difficulty", "normal")),
		"nivel_bots": nivel_bots,
		"custom": true,
		"ranked": false,
		"p2p": true,
		"host": true,
		"participants": participantes,
		"participantes": participantes,
		"assentos": assentos,
	}
	sala["state"] = "started"
	_em_partida = true
	partida_ativa = partida
	# Atualiza atributo do lobby EOS para impedir novas entradas durante a partida.
	var hm := _hm()
	if transporte == "eos" and hm != null and hm.lobby != null:
		hm.lobby.add_attribute("state", "started")
		hm.lobby.update_async()
	for pid in ordem:
		if pid != 1:
			var p_cli := partida.duplicate(true)
			p_cli["host"] = false
			_rpc_iniciar_partida.rpc_id(pid, p_cli)
	partida_iniciada.emit(partida)
	return true

# ---------------------------------------------------------------- transporte de partida (Host <-> Clientes)

func mandar_para_servidor(dados: PackedByteArray, confiavel := true) -> void:
	if not ativo:
		return
	if sou_anfitriao:
		pacote_servidor.emit(1, dados)
	elif confiavel:
		_rpc_para_servidor_conf.rpc_id(1, dados)
	else:
		_rpc_para_servidor_rap.rpc_id(1, dados)

func mandar_para_cliente(peer_id: int, dados: PackedByteArray, confiavel := true) -> void:
	if not ativo or not sou_anfitriao:
		return
	if peer_id == 1:
		pacote_cliente.emit(dados)
	elif _peers.has(peer_id):
		if confiavel:
			_rpc_para_cliente_conf.rpc_id(peer_id, dados)
		else:
			_id_partes = (_id_partes + 1) % 256
			for parte in partir(dados, _id_partes):
				_rpc_para_cliente_rap.rpc_id(peer_id, parte)

## O EOS aceita ate 1170 bytes por pacote, contando o cabecalho do RPC: o que passar de MAX_PARTE vai em pedacos
## [2, id, indice, total] + bytes. Perdeu um pedaco, perdeu so aquele snapshot.
static func partir(dados: PackedByteArray, id: int) -> Array[PackedByteArray]:
	if dados.size() <= MAX_PARTE:
		return [dados]
	var partes: Array[PackedByteArray] = []
	var total := ceili(dados.size() / float(MAX_PARTE))
	for i in total:
		var parte := PackedByteArray([2, id, i, total])
		parte.append_array(dados.slice(i * MAX_PARTE, (i + 1) * MAX_PARTE))
		partes.append(parte)
	return partes

## Devolve o pacote inteiro quando o ultimo pedaco chega, ou vazio. A ordem e garantida (unreliable_ordered).
static func juntar(guardado: Dictionary, parte: PackedByteArray) -> PackedByteArray:
	if parte.size() < 4 or parte[0] != 2:
		return parte
	if parte[2] == 0:
		guardado.id = parte[1]
		guardado.prox = 0
		guardado.bytes = PackedByteArray()
	if guardado.get("id", -1) != parte[1] or guardado.get("prox", -1) != parte[2]:
		guardado.clear()
		return PackedByteArray()
	var bytes: PackedByteArray = guardado.bytes
	bytes.append_array(parte.slice(4))
	guardado.bytes = bytes
	guardado.prox += 1
	if guardado.prox < parte[3]:
		return PackedByteArray()
	guardado.clear()
	return bytes

# ---------------------------------------------------------------- sinais do HMultiplayer

func _ao_peer_entrou(peer_id: int) -> void:
	if not ativo or not sou_anfitriao:
		return
	var hm := _hm()
	var nome: String = hm.get_peer_display_name(peer_id) if hm else ""
	if nome == "":
		nome = "Jogador %d" % peer_id
	var uid: String = hm.get_peer_user_id(peer_id) if hm else ""
	if uid == "":
		uid = "peer-%d" % peer_id
	if not _peers.has(peer_id):
		_peers[peer_id] = {"id": uid, "name": nome, "peer_id": peer_id}
	_publicar_lobby()

func _ao_peer_saiu(peer_id: int) -> void:
	if not ativo:
		return
	if sou_anfitriao:
		_peers.erase(peer_id)
		if _em_partida:
			cliente_saiu.emit(peer_id)
		else:
			_publicar_lobby()

func _ao_encerrado(reason: int) -> void:
	if not ativo:
		return
	var era_partida := _em_partida
	var era_cliente := not sou_anfitriao
	ativo = false
	sou_anfitriao = false
	_em_partida = false
	meu_peer_id = 0
	_peers.clear()
	sala = {}
	partida_ativa = {}
	var motivo := "Você saiu da sala."
	match reason:
		HMultiplayer.EndReason.HOST_LEFT:
			motivo = "O anfitrião saiu da sala ou perdeu a conexão."
		HMultiplayer.EndReason.KICKED:
			motivo = "Você foi removido da sala."
		HMultiplayer.EndReason.DISCONNECTED:
			motivo = "Conexão perdida com a sala."
	if era_cliente and reason != HMultiplayer.EndReason.LEFT:
		erro_ultimo = motivo
		if era_partida:
			anfitriao_caiu.emit(motivo)
	lobby_mudou.emit()

func _publicar_lobby() -> void:
	if not sou_anfitriao or sala.is_empty():
		return
	var ordem := _peers.keys()
	ordem.sort()
	var lista := []
	for pid in ordem:
		lista.append(_peers[pid])
	sala["players"] = lista
	for pid in ordem:
		if pid != 1:
			_rpc_estado_lobby.rpc_id(pid, sala)
	lobby_mudou.emit()

# ---------------------------------------------------------------- RPCs

@rpc("any_peer", "call_remote", "reliable")
func _rpc_pedir_estado(nome: String, uid: String) -> void:
	if not sou_anfitriao or not ativo:
		return
	var pid := multiplayer.get_remote_sender_id()
	if _em_partida or _expulsos.has(pid):
		return
	_peers[pid] = {
		"id": uid if uid != "" else "peer-%d" % pid,
		"name": nome.strip_edges() if nome.strip_edges() != "" else "Jogador %d" % pid,
		"peer_id": pid,
	}
	_publicar_lobby()

@rpc("authority", "call_remote", "reliable")
func _rpc_estado_lobby(nova: Dictionary) -> void:
	if sou_anfitriao or not ativo:
		return
	sala = nova
	lobby_mudou.emit()

@rpc("authority", "call_remote", "reliable")
func _rpc_expulso() -> void:
	if sou_anfitriao or not ativo:
		return
	_ao_encerrado(HMultiplayer.EndReason.KICKED)
	var hm := _hm()
	if hm != null and hm.is_active():
		hm.leave_async()

@rpc("authority", "call_remote", "reliable")
func _rpc_iniciar_partida(partida: Dictionary) -> void:
	if sou_anfitriao or not ativo:
		return
	_em_partida = true
	partida_ativa = partida
	partida_iniciada.emit(partida)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_para_servidor_conf(dados: PackedByteArray) -> void:
	if sou_anfitriao and ativo:
		pacote_servidor.emit(multiplayer.get_remote_sender_id(), dados)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_para_servidor_rap(dados: PackedByteArray) -> void:
	if sou_anfitriao and ativo:
		pacote_servidor.emit(multiplayer.get_remote_sender_id(), dados)

@rpc("authority", "call_remote", "reliable")
func _rpc_para_cliente_conf(dados: PackedByteArray) -> void:
	if not sou_anfitriao and ativo:
		pacote_cliente.emit(dados)

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_para_cliente_rap(dados: PackedByteArray) -> void:
	if not sou_anfitriao and ativo:
		var inteiro := juntar(_partes, dados)
		if not inteiro.is_empty():
			pacote_cliente.emit(inteiro)
