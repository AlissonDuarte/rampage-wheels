## Partida online. Dois modos:
## - "servidor" (fase 2): o servidor de partida (jogo/servidor) e a autoridade do movimento. Este aparelho manda
##   os botoes de cada passo de fisica (20 mensagens por segundo, 3 passos cada), simula o proprio carro na hora
##   (predicao) e, a cada snapshot, compara com o que tinha previsto para o mesmo passo (ack) e corrige a diferenca.
##   A carroceria alcanca a correcao aos poucos (carro.desvio_visual). Sem dano nesta fase.
## - "relay" (fase 1): manda a posicao do meu carro ao backend e ele repassa. Vale quando a partida nao tem
##   servidor (server_addr vazio ou o stub) ou quando ele nao atende.
## Os carros dos outros jogadores sao mostrados ATRASO no passado, interpolados, nos dois modos.
## Protocolo: backend/docs/SERVIDOR_PARTIDA.md, secao 9.
extends Node

const Skins := preload("res://scripts/skins.gd")
const Online := preload("res://scripts/online.gd")
const Perfil := preload("res://scripts/perfil.gd")
const Carro := preload("res://scripts/carro.gd")
const Etiqueta := preload("res://scripts/etiqueta.gd")
const FimPartida := preload("res://scripts/fim_partida.gd")
const MundoRede := preload("res://scripts/mundo_rede.gd")

const ENVIO := 0.05          # 20 Hz
const ATRASO := 0.12         # os outros carros sao mostrados 120 ms no passado, para suavizar
const ATRASO_SERVIDOR := 0.1 # servidor: 100 ms atras do relogio do servidor (2 snapshots)
const EXTRAPOLA_MAX := 0.3   # s: sem snapshot novo (perda no TCP), segue a velocidade por ate isso
const SEM_NOTICIA := 4.0     # segundos sem receber de um jogador: some do mapa
const TENTATIVAS := 5
const PASSOS_POR_ENVIO := 3  # servidor: 60 passos por segundo, 20 mensagens
const REPETIR_P2P := 9       # passos por mensagem na sala (sem reenvio): um pacote perdido vai no seguinte
const TELEPORTE := 4.0       # m: erro maior que isso nao e suavizado, o carro vai direto para onde o servidor diz
const SUAVE := 10.0          # 1/s: quao rapido a carroceria alcanca a correcao
const DESVIO_MAX := 2.5      # m
## Passos de fisica que um quadro travado pode repor (~130 ms, o padrao do motor). Repor segundos de uma vez
## trava o celular de novo; o que passar disso a reconciliacao com o servidor corrige.
const PASSOS_POR_QUADRO := 8
const ESPERA_SERVIDOR := 5.0 # s tentando o servidor antes de cair para o relay
const ESPERA_UDP := 2.5 # s tentando ENet/UDP antes de cair automaticamente para WebSocket
const SEM_VOLTA := [4401, 4404, 4409] # o servidor recusou: nao adianta reconectar

## Piloto que nao aperta nada: o carro remoto so obedece ao que chega pela rede.
class PilotoParado extends Node:
	func forca(_qual: String) -> float:
		return 0.0

var combate: Node3D
var carro: CharacterBody3D   # meu carro
var dados := {}              # Perfil.online: url, match_id, car, token, servidor, token_servidor
var modo := "relay"          # "servidor" ou "relay"
var estado := "conectando"   # conectando, online, caiu
var papel := "driver"
var meu_car := -1
var ping_ms := -1.0
var _tick_visto := 0 # tick do ultimo snapshot recebido
var remotos := {}            # indice do carro -> {"no", "buf", "ultimo", "nome"}
var mundo := MundoRede.new()
var tela_fim := FimPartida.new()
var acabou := false
var placar: Array = []
var tempo_resta := -1.0 # s ate o fim, do servidor; -1 = servidor antigo, que nao manda
var alvo_pontos := 20
var gente: Array = [] # [carro, papel, e bot, nome] de cada assento; vazio com servidor antigo
var _evento_seq := 0
var _geracao := -1
var recebidos := 0           # mensagens "state" recebidas (para testes)
var enviados := 0
# predicao (modo servidor)
var seq := 0                 # ultimo passo simulado e enviado
var ack := 0                 # ultimo passo confirmado pelo servidor
var estat := {"snaps": 0, "erros": PackedFloat32Array(), "teleportes": 0, "passo_visual_max": 0.0, "sincronias": 0, "voltas_base": 0}
var _volta_seq := 0 # seq em que pedimos "voltar a base": o salto vem do servidor, nao e previsto aqui
var pose_servidor := Vector3.INF # ultima posicao do meu carro segundo o servidor (testes)
var _hist := {}              # seq -> estado previsto do meu carro depois daquele passo
var _a_enviar: Array = []
var _recentes: Array = []
var _t_hello := 0.0 # sala: repete o hello ate o anfitriao (que pode estar carregando) responder
var _respondeu := false
var _sincronizado := false
var _t_conectando := 0.0
var _abriu := false
var _relogio := -INF         # relogio do servidor menos o daqui, pelo snapshot que chegou mais rapido

## Grava o estado do meu carro depois de cada passo (roda depois do carro).
class Depois extends Node:
	var rede: Node
	func _physics_process(_d: float) -> void:
		rede._gravar_passo()

var _ws := WebSocketPeer.new()
var _enet: ENetConnection = null
var _peer: ENetPacketPeer = null
var transporte := "" # "udp", "ws", "p2p" ou "relay"
var _udp_falhou := false
var _aberto := false
var _p2p := false
var _aviso_host: Control
var _t_envio := 0.0
var _t_ping := 0.0
var _tentativa := 0
var _t_retomar := 0.0
var _rotulo := Label.new()
var _passos_antes := 0
var _proxima_vertical_us := 0

func _ready() -> void:
	process_physics_priority = -10 # le a rede e os botoes antes de o carro andar
	_p2p = bool(dados.get("p2p", false))
	mundo.rede = self
	add_child(mundo)
	tela_fim.url = "" if _p2p else (str(dados.get("url", "")) if modo_servidor_previsto() else "")
	add_child(tela_fim)
	modo = "servidor" if _tem_servidor() else "relay"
	if carro:
		_modo_autoridade(modo == "servidor")
	if modo == "servidor":
		_passos_antes = Engine.max_physics_steps_per_frame
		Engine.max_physics_steps_per_frame = PASSOS_POR_QUADRO
	var depois := Depois.new()
	depois.rede = self
	depois.process_physics_priority = 10
	add_child(depois)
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

func modo_servidor_previsto() -> bool:
	return _tem_servidor()

func _exit_tree() -> void:
	if _passos_antes > 0:
		Engine.max_physics_steps_per_frame = _passos_antes
	if _p2p:
		var p2p := get_node_or_null("/root/SalaP2P")
		if p2p:
			if p2p.pacote_cliente.is_connected(_ao_pacote_p2p):
				p2p.pacote_cliente.disconnect(_ao_pacote_p2p)
			if p2p.anfitriao_caiu.is_connected(_ao_anfitriao_caiu):
				p2p.anfitriao_caiu.disconnect(_ao_anfitriao_caiu)
	elif _enet != null:
		_fechar_udp()
	elif _aberto:
		_ws.close()

## Extrai {"host": ..., "port": int} de "udp://host:porta", "?udp=host:porta" ou dados.udp.
func _destino_udp() -> Dictionary:
	var bruto := str(dados.get("udp", "")).strip_edges()
	var s := str(dados.get("servidor", "")).strip_edges()
	if bruto == "":
		if s.begins_with("udp://"):
			bruto = s.substr(6).get_slice("/", 0).get_slice("?", 0)
		elif "?" in s:
			for par in s.get_slice("?", 1).split("&", false):
				if par.get_slice("=", 0) == "udp":
					bruto = par.substr(par.find("=") + 1).uri_decode().strip_edges()
					break
	if bruto == "" or not ":" in bruto:
		return {}
	var sep := bruto.rfind(":")
	var host := bruto.substr(0, sep).trim_prefix("[").trim_suffix("]")
	var p_str := bruto.substr(sep + 1)
	if host == "" or not p_str.is_valid_int():
		return {}
	var porta := int(p_str)
	if porta < 1 or porta > 65535:
		return {}
	return {"host": host, "port": porta}

func _tem_ws() -> bool:
	var s := str(dados.get("servidor", ""))
	return s.begins_with("ws") and str(dados.get("token_servidor", "")) != "" and not "match.local" in s and not "match.test" in s

## A partida tem servidor de verdade? O stub do backend (match.local) nao conta.
func _tem_servidor() -> bool:
	if _p2p:
		return true
	return str(dados.get("token_servidor", "")) != "" and (_tem_ws() or not _destino_udp().is_empty())

func _fechar_udp() -> void:
	if _peer != null and _peer.get_state() != ENetPacketPeer.STATE_DISCONNECTED:
		_peer.peer_disconnect_later(0)
	if _enet != null:
		_enet.flush()
		_enet.destroy()
	_peer = null
	_enet = null
	_aberto = false
	if transporte == "udp":
		transporte = ""

func _mandar_udp(obj: Dictionary, confiavel := true, sem_ordem := false) -> void:
	if _peer == null or _peer.get_state() != ENetPacketPeer.STATE_CONNECTED:
		return
	var bytes := PackedByteArray([0])
	bytes.append_array(JSON.stringify(obj).to_utf8_buffer())
	if confiavel:
		_peer.send(0, bytes, ENetPacketPeer.FLAG_RELIABLE)
	elif sem_ordem:
		_peer.send(1, bytes, ENetPacketPeer.FLAG_UNSEQUENCED)
	else:
		_peer.send(1, bytes, ENetPacketPeer.FLAG_UNRELIABLE_FRAGMENT)
	if _enet != null:
		_enet.flush()

func _falhar_udp(codigo: int) -> void:
	_fechar_udp()
	if acabou:
		_tentativa = TENTATIVAS
		_rotulo.visible = false
		return
	if codigo in SEM_VOLTA:
		estado = "caiu"
		_tentativa = TENTATIVAS
		_escrever()
		return
	if not _abriu:
		_udp_falhou = true
		if _tem_ws():
			print("rede: UDP falhou (%d), caindo para WebSocket" % codigo)
			_conectar()
		else:
			_cair_para_relay()
		return
	estado = "caiu"
	_t_retomar = 2.0
	_escrever()

func _conectar() -> void:
	if _p2p:
		transporte = "p2p"
		var p2p := get_node_or_null("/root/SalaP2P")
		if p2p == null or not p2p.ativo:
			_ao_anfitriao_caiu("Sem conexão com a sala.")
			return
		if not p2p.pacote_cliente.is_connected(_ao_pacote_p2p):
			p2p.pacote_cliente.connect(_ao_pacote_p2p)
		if not p2p.anfitriao_caiu.is_connected(_ao_anfitriao_caiu):
			p2p.anfitriao_caiu.connect(_ao_anfitriao_caiu)
		estado = "conectando" # ate o "comecar" do anfitriao
		_abriu = true
		_tentativa = 0
		_recomecar_predicao()
		_respondeu = false
		if carro:
			carro.set_physics_process(false)
		_mandar_hello()
		_escrever()
		return
	if modo == "servidor" and not _udp_falhou:
		var udp := _destino_udp()
		if not udp.is_empty():
			_fechar_udp()
			var en := ENetConnection.new()
			if en.create_host(1, 2, 0, 0) == OK:
				var p := en.connect_to_host(str(udp.host), int(udp.port), 2, 0)
				if p != null:
					_enet = en
					_peer = p
					transporte = "udp"
					_aberto = true
					_t_conectando = 0.0
					estado = "conectando"
					_escrever()
					return
				en.destroy()
			_udp_falhou = true
			if not _tem_ws():
				_cair_para_relay()
				return
	if modo == "servidor" and not _tem_ws():
		_cair_para_relay()
		return
	_ws = WebSocketPeer.new()
	transporte = "ws" if modo == "servidor" else "relay"
	var alvo := ""
	if modo == "servidor":
		var s := str(dados.get("servidor", ""))
		alvo = "%s%smatch_id=%s&token=%s&modelo=%d&skin=%s&z=1" % [s, "&" if "?" in s else "?", str(dados.get("match_id", "")).uri_encode(),
			str(dados.get("token_servidor", "")).uri_encode(), carro.modelo if carro else 0, Skins.id_de(carro).uri_encode()]
	else:
		var base := str(dados.get("url", "")).replace("https://", "wss://").replace("http://", "ws://")
		alvo = "%s/v1/match/ws?match_id=%s&token=%s" % [base, str(dados.get("match_id", "")), str(dados.get("token", ""))]
	_aberto = _ws.connect_to_url(alvo) == OK
	_t_conectando = 0.0
	estado = "conectando"

func _mandar_hello() -> void:
	_t_hello = 0.5
	_mandar_p2p({"type": "hello", "data": {"modelo": carro.modelo if carro else 0, "skin": Skins.id_de(carro)}}, true)

## Sala P2P: todos carregaram, o carro pode andar.
func _comecar() -> void:
	if estado != "conectando":
		return
	estado = "online"
	if carro:
		carro.set_physics_process(true)
	_escrever()

## O servidor de partida nao atendeu: segue pelo relay do backend (fase 1).
func _cair_para_relay() -> void:
	modo = "relay"
	if carro:
		carro.remoto = false
		_modo_autoridade(false)
		carro.desvio_visual = Vector3.ZERO
	_tentativa = 0
	_conectar()

func _mandar_p2p(obj: Dictionary, confiavel := true) -> void:
	var p2p := get_node_or_null("/root/SalaP2P")
	if p2p == null:
		return
	var bytes := PackedByteArray([0])
	bytes.append_array(JSON.stringify(obj).to_utf8_buffer())
	p2p.mandar_para_servidor(bytes, confiavel)

func _ao_pacote_p2p(pacote: PackedByteArray) -> void:
	if pacote.is_empty():
		return
	var corpo := pacote.slice(1)
	if pacote[0] == 1:
		corpo = corpo.decompress_dynamic(1 << 20, FileAccess.COMPRESSION_DEFLATE)
	_receber(corpo.get_string_from_utf8())

func _ao_anfitriao_caiu(motivo: String) -> void:
	if acabou or _aviso_host != null:
		return
	estado = "anfitriao_caiu"
	_tentativa = TENTATIVAS
	if carro and is_instance_valid(carro):
		carro.set_physics_process(false)
		carro.velocity = Vector3.ZERO
	_escrever()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var camada := CanvasLayer.new()
	camada.layer = 30
	add_child(camada)
	var fundo := ColorRect.new()
	fundo.name = "AvisoAnfitriao"
	fundo.color = Color(0.03, 0.04, 0.07, 0.84)
	fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	camada.add_child(fundo)
	_aviso_host = fundo
	var caixa := PanelContainer.new()
	caixa.custom_minimum_size = Vector2(560, 240)
	caixa.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	caixa.offset_left = -280
	caixa.offset_top = -120
	caixa.offset_right = 280
	caixa.offset_bottom = 120
	fundo.add_child(caixa)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 18)
	caixa.add_child(vb)
	var titulo := Label.new()
	titulo.text = "ANFITRIÃO DESCONECTADO"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 28)
	titulo.add_theme_color_override("font_color", Color("ff9a8a"))
	vb.add_child(titulo)
	var desc := Label.new()
	desc.text = motivo if motivo != "" else "O anfitrião saiu da sala ou perdeu a conexão."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 19)
	desc.add_theme_color_override("font_color", Color("f1f4f6"))
	vb.add_child(desc)
	var btn := Button.new()
	btn.name = "BotaoVoltarMenu"
	btn.text = "VOLTAR AO MENU"
	btn.custom_minimum_size = Vector2(240, 56)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(func():
		var p2p := get_node_or_null("/root/SalaP2P")
		if p2p:
			p2p.sair_sala_async()
		Perfil.online = {}
		get_tree().paused = false
		get_tree().change_scene_to_file("res://menu.tscn"))
	vb.add_child(btn)

func _physics_process(delta: float) -> void:
	if _p2p:
		if estado == "conectando" and not _respondeu:
			_t_hello -= delta
			if _t_hello <= 0.0:
				_mandar_hello()
		if estado == "online" and not acabou:
			_enviar(delta)
			_passo_de_input()
			_torre_atirador(delta)
		_mostrar_remotos(delta)
		return
	if transporte == "udp" and _enet != null:
		while _enet != null:
			var ev := _enet.service(0)
			var tipo: int = int(ev[0])
			if tipo == ENetConnection.EVENT_NONE:
				break
			elif tipo == ENetConnection.EVENT_ERROR:
				_falhar_udp(0)
				break
			elif tipo == ENetConnection.EVENT_CONNECT:
				_peer = ev[1]
				_peer.set_timeout(16, 4000, 12000)
				_mandar_udp({"type": "hello", "data": {
					"match_id": str(dados.get("match_id", "")),
					"token": str(dados.get("token_servidor", "")),
					"modelo": carro.modelo if carro else 0,
					"skin": Skins.id_de(carro),
					"z": 1,
				}}, true)
			elif tipo == ENetConnection.EVENT_RECEIVE:
				var p: ENetPacketPeer = ev[1]
				var pacote := p.get_packet()
				if not pacote.is_empty():
					var corpo := pacote.slice(1)
					if pacote[0] == 1:
						corpo = corpo.decompress_dynamic(1 << 20, FileAccess.COMPRESSION_DEFLATE)
					_receber(corpo.get_string_from_utf8())
			elif tipo == ENetConnection.EVENT_DISCONNECT:
				_falhar_udp(int(ev[2]))
				break
		if _enet != null:
			if estado == "online":
				_enviar(delta)
				if modo == "servidor" and not acabou:
					_passo_de_input()
					_torre_atirador(delta)
			else:
				_t_conectando += delta
				if _t_conectando > ESPERA_UDP:
					print("rede: UDP sem resposta em %.1f s, trocando para WebSocket" % ESPERA_UDP)
					_fechar_udp()
					_udp_falhou = true
					if _tem_ws():
						_conectar()
					elif not _abriu:
						_cair_para_relay()
					else:
						estado = "caiu"
						_t_retomar = 2.0
						_escrever()
		_mostrar_remotos(delta)
		return
	if _aberto:
		_ws.poll()
		var s := _ws.get_ready_state()
		if s == WebSocketPeer.STATE_OPEN:
			if estado != "online":
				estado = "online"
				_abriu = true
				_tentativa = 0
				_recomecar_predicao()
				_escrever()
			while _ws.get_available_packet_count() > 0:
				var pacote := _ws.get_packet()
				if not _ws.was_string_packet(): # snapshot comprimido
					pacote = pacote.decompress_dynamic(1 << 20, FileAccess.COMPRESSION_DEFLATE)
				_receber(pacote.get_string_from_utf8())
			_enviar(delta)
			if modo == "servidor" and not acabou:
				_passo_de_input()
				_torre_atirador(delta)
		elif s == WebSocketPeer.STATE_CLOSED:
			_aberto = false
			if acabou: # fechamento esperado: o placar continua na tela
				_tentativa = TENTATIVAS
				_rotulo.visible = false
				return
			estado = "caiu"
			_t_retomar = 2.0
			if modo == "servidor" and not _abriu:
				_cair_para_relay() # nunca abriu: o servidor nao existe ou nao responde
			elif modo == "servidor" and _ws.get_close_code() in SEM_VOLTA:
				_tentativa = TENTATIVAS
			elif modo == "relay" and not _abriu:
				_conferir_conta()
			_escrever()
		elif modo == "servidor":
			_t_conectando += delta
			if _t_conectando > ESPERA_SERVIDOR:
				_ws.close()
				if not _abriu:
					_cair_para_relay()
				else: # reconexao pendurada: larga e tenta de novo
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

## O relay recusou a conexao: se foi por falta de conta, volta ao menu, que abre a tela de entrar/criar conta.
func _conferir_conta() -> void:
	var acesso := str(dados.get("token", ""))
	var base := str(dados.get("url", ""))
	if not base.begins_with("http") or acesso == "":
		return
	var texto := await Online.motivo_do_ws(self, "%s/v1/match/ws?match_id=%s&token=%s" % [base, str(dados.get("match_id", "")), acesso], acesso)
	if texto == "" or not is_inside_tree():
		return
	Online.recado = texto
	Online.esquecer_sessao(Online.arquivo_padrao, base)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://menu.tscn")

func _enviar(delta: float) -> void:
	_t_envio += delta
	_t_ping += delta
	if _t_ping >= 2.0:
		_t_ping = 0.0
		var msg_ping := {"type": "ping", "data": {"t": Time.get_ticks_msec()}}
		if _p2p:
			_mandar_p2p(msg_ping, false)
		elif transporte == "udp":
			_mandar_udp(msg_ping, false, true)
		else:
			_ws.send_text(JSON.stringify(msg_ping))
	if modo == "servidor" or _t_envio < ENVIO or carro == null or not is_instance_valid(carro):
		return
	_t_envio = 0.0
	var q := Quaternion(carro.global_transform.basis.orthonormalized())
	var p := carro.global_position
	var torre := 0.0
	if carro._torre:
		torre = carro._torre.rotation.y
	var corpo := {"p": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)],
		"q": [snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001), snappedf(q.w, 0.001)],
		"v": snappedf(carro.velocidade, 0.1), "t": snappedf(torre, 0.01), "m": carro.modelo, "skin": Skins.id_de(carro)}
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
			if transporte == "udp" and estado != "online":
				estado = "online"
				_abriu = true
				_tentativa = 0
				_recomecar_predicao()
			meu_car = int(d.get("car", -1))
			papel = str(d.get("role", "driver"))
			gente = d.gente if d.get("gente") is Array else []
			if modo == "servidor" and carro:
				carro.remoto = papel == "gunner"
				carro.torre_remota = false
				if papel == "driver":
					for g in gente:
						if g is Array and g.size() >= 3 and int(g[0]) == meu_car and str(g[1]) == "gunner" and not bool(g[2]):
							carro.torre_remota = true
							break
			if _p2p:
				_respondeu = true
				if not d.get("espera", false):
					_comecar()
			elif transporte == "udp":
				_escrever()
		"ev":
			for e in d.get("eventos", []):
				_evento(e)
		"comecar":
			if _p2p:
				_comecar()
		"peer_left":
			if modo == "relay": # no servidor o carro de quem saiu continua na arena
				_tirar(int(d.get("car", -1)))
		"fim":
			acabou = true
			carro.set_physics_process(false)
			carro.velocity = Vector3.ZERO
			tela_fim.mostrar(d, meu_car)
		"registro":
			tela_fim.registrado(bool(d.get("ok", false)))
		"snap":
			_snapshot(d)
		"pong":
			ping_ms = float(Time.get_ticks_msec() - int(d.get("t", 0)))
			_escrever()
		"state":
			var idx := int(d.get("car", -1))
			if idx < 0 or idx == meu_car:
				return
			_guardar(idx, d.get("d", {}))
			recebidos += 1

# ---------------------------------------------------------------- predicao (modo servidor)

func _recomecar_predicao() -> void:
	seq = 0 # o servidor recomeca a contagem a cada conexao
	_tick_visto = 0
	_t_ping = 1.8
	ack = 0
	_hist.clear()
	_a_enviar.clear()
	_recentes.clear()
	_evento_seq = 0
	_sincronizado = false
	_relogio = -INF
	_volta_seq = 0

## Botoes deste passo: os mesmos que o carro vai ler logo depois (carro._forca, sem piloto).
func _passo_de_input() -> void:
	if carro == null:
		return
	seq += 1
	var bits := (1 if Input.is_action_pressed("derrapar") else 0) | (2 if Input.is_action_pressed("nitro") else 0)
	if carro.pedido_base:
		# a volta a base e um comando: o servidor decide (pode estar no ar ou na recarga la) e o carro salta quando
		# o snapshot chegar. Prever o salto aqui faria dois teleportes quando o servidor aplica um passo depois.
		bits |= 4
		carro.pedido_base = false
		_volta_seq = seq
	if carro.pedido_poder or (carro.remoto and Input.is_action_just_pressed("poder")):
		bits |= 8
		carro.pedido_poder = false
	_a_enviar.append([snappedf(Input.get_action_strength("acelerar"), 0.001), snappedf(Input.get_action_strength("frear"), 0.001),
		snappedf(Input.get_action_strength("direita") - Input.get_action_strength("esquerda"), 0.001), bits])
	if _a_enviar.size() >= PASSOS_POR_ENVIO:
		var comando := {"seq": seq, "l": _a_enviar.slice(-30), "tiro": Input.is_action_pressed("atirar"),
			"visto": _tick_visto} # o servidor segura o envio se este aparelho ficar para tras
		if carro.mira and carro.mira.ativa:
			var dir: Vector3 = (carro.mira.destino() - carro.centro()).normalized()
			comando.mira = [snappedf(dir.x, 0.0001), snappedf(dir.y, 0.0001), snappedf(dir.z, 0.0001)]
		var msg_in := {"type": "input", "data": comando}
		if _p2p:
			_recentes.append_array(_a_enviar)
			_recentes = _recentes.slice(-REPETIR_P2P)
			comando.l = _recentes
			_mandar_p2p(msg_in, false)
		elif transporte == "udp":
			_recentes.append_array(_a_enviar)
			_recentes = _recentes.slice(-REPETIR_P2P)
			comando.l = _recentes
			_mandar_udp(msg_in, false)
		else:
			_ws.send_text(JSON.stringify(msg_in))
		_a_enviar.clear()
		enviados += 1

func _gravar_passo() -> void:
	if modo != "servidor" or estado != "online" or seq == 0 or _hist.has(seq) or carro == null:
		return
	_hist[seq] = {"p": carro.global_position, "yaw": carro.global_rotation.y, "lv": carro.velocity, "v": carro.velocidade,
		"g": carro._guinada, "n": carro.nitro, "tb": carro.turbo, "fs": carro.freio_seta, "e": carro.estado_fisico()}
	if _hist.size() > 240: # 4 s sem confirmacao: algo esta muito errado, nao guarda para sempre
		_hist.erase(_hist.keys().min())

func _snapshot(d: Dictionary) -> void:
	estat.snaps += 1
	_tick_visto = int(d.get("tick", 0))
	var t_srv := float(d.get("tick", 0)) / 60.0
	# a estimativa so cresce com um snapshot mais rapido; desce 10 ms por segundo se a rede ficar mais lenta
	# segue o snapshot mais rapido, mas sem pulos: adiantar o relogio de uma vez faz os outros carros darem um salto
	var alvo := t_srv - Time.get_ticks_msec() / 1000.0
	if _relogio == -INF or absf(alvo - _relogio) > 0.5:
		_relogio = alvo
	elif alvo > _relogio:
		_relogio = minf(alvo, _relogio + 0.002)
	else:
		_relogio -= 0.0005
	for c in d.get("carros", []):
		if not c is Dictionary:
			continue
		var idx := int(c.get("car", -1))
		if idx == meu_car:
			_vital(carro, c)
			mundo.carro_estado(carro, c)
			_reconciliar(c, int(d.get("ack", 0)), d.get("e", []) if d.get("e") is Array else [])
		elif idx >= 0:
			_guardar(idx, c, t_srv)
			if remotos.has(idx):
				_vital(remotos[idx].no, c)
				mundo.carro_estado(remotos[idx].no, c)
				_freio_remoto(remotos[idx].no, float(c.get("fs", 0.0)))
				if bool(c.get("bot", false)) and not str(remotos[idx].nome).begins_with("Bot"):
					_batizar(idx, "Bot %d" % (idx + 1))
			recebidos += 1
	placar = d.get("placar", [])
	if d.get("jogo") is Array and d.jogo.size() >= 2:
		tempo_resta = float(d.jogo[0])
		alvo_pontos = int(d.jogo[1])
	for e in d.get("eventos", []):
		_evento(e)
	mundo.snapshot(d)
	if d.get("qb") is Array:
		_caixotes(d.qb)

## Outro carro entrou contra uma faixa de setas: faiscas nele e o pulso na faixa.
func _freio_remoto(no: Node3D, resta: float) -> void:
	if resta > 0.0 and no.freio_seta <= 0.0:
		no.efeito_freio_seta()
		var arena: Node = combate.arena
		var p := Vector2(no.global_position.x, no.global_position.z)
		for i in arena._turbos.size():
			if p.distance_to(arena._turbos[i][0]) < 14.0:
				arena.avisar_contra(i)
	no.freio_seta = resta

## Caixotes e tambores como o servidor diz. Os que este carro acabou de partir (a predicao chega antes do
## snapshot) ficam partidos ate o servidor confirmar.
func _caixotes(quebrados: Array) -> void:
	var arena: Node = combate.arena if combate else null
	if arena == null or not "_quebraveis" in arena:
		return
	var lista: Array = arena._quebraveis
	var partido := {}
	for i in quebrados:
		if (i is float or i is int) and int(i) >= 0 and int(i) < lista.size():
			partido[int(i)] = true
	var agora := Time.get_ticks_msec() / 1000.0
	var folga := 0.5 + maxf(ping_ms, 0.0) / 1000.0
	for i in lista.size():
		var q: Array = lista[i]
		if partido.has(i) and q[0].visible:
			q[0].visible = false
			q[2] = agora + 20.0
			if q.size() < 4 or q[3].tipo == "barricada":
				arena._estilhacar(q[0].position) # barril e carga: o efeito vem do evento de explosao
		elif not partido.has(i) and not q[0].visible and agora - (float(q[2]) - 20.0) > folga:
			q[0].visible = true

static func _vetor(a: Variant) -> Vector3:
	return Vector3(a[0], a[1], a[2]) if a is Array and a.size() >= 3 else Vector3.ZERO

## Compara o que o servidor diz do passo "ack" com o que este aparelho previu para o mesmo passo e leva a
## diferenca para o estado atual (os passos ainda nao confirmados andam juntos). A carroceria fica para tras
## e alcanca aos poucos.
func _reconciliar(c: Dictionary, novo_ack: int, escondido: Array) -> void:
	if carro == null or not c.get("q") is Array or c.q.size() < 4:
		return
	var p := _vetor(c.get("p"))
	var q: Array = c.q
	var yaw := Basis(Quaternion(q[0], q[1], q[2], q[3]).normalized()).get_euler().y
	if papel == "gunner":
		var antes: Vector3 = carro.global_position
		_sincronizar(c, p, yaw)
		carro.desvio_visual = (antes - p).limit_length(DESVIO_MAX)
		return
	if carro.torre_remota and carro._torre and c.has("t"):
		carro._torre.rotation.y = lerp_angle(carro._torre.rotation.y, float(c.t), 0.6)
	# ack maior que o meu seq: o servidor tinha passado a frente (engasgo daqui) e esta voltando
	if novo_ack < ack and ack <= seq:
		return
	ack = novo_ack
	pose_servidor = p
	var h: Dictionary = _hist.get(ack, {})
	if h.is_empty():
		# antes do primeiro input confirmado: so acerta se estiver longe (comeco da partida, outra base)
		if not _sincronizado and carro.global_position.distance_to(p) > 1.0:
			_sincronizar(c, p, yaw)
			carro.corrigir_estado_fisico(escondido, carro.estado_fisico())
		_sincronizado = true
		return
	_sincronizado = true
	var dp := p - (h.p as Vector3)
	if _volta_seq > 0 and ack >= _volta_seq and dp.length() > TELEPORTE and p.distance_to(carro.partida.origin) < 3.0:
		estat.voltas_base += 1 # o servidor levou o carro para a base, como pedido
		_volta_seq = 0
		_sincronizar(c, p, yaw)
		carro.corrigir_estado_fisico(escondido, carro.estado_fisico())
		return
	if _volta_seq > 0 and ack >= _volta_seq + 120:
		_volta_seq = 0 # 2 s depois o servidor nao levou: recusou (no ar, recarga)
	estat.erros.append(dp.length())
	if dp.length() > 0.1 and estat.get("grandes", []).size() < 300: # para os testes acharem a causa
		if not estat.has("grandes"):
			estat.grandes = []
		estat.grandes.append([ack, snappedf(dp.length(), 0.01), (h.p as Vector3).snapped(Vector3.ONE * 0.1), p.snapped(Vector3.ONE * 0.1), snappedf(float(h.v), 0.1)])
	var dyaw := angle_difference(float(h.yaw), yaw)
	var dlv := _vetor(c.get("lv")) - (h.lv as Vector3)
	var dv := float(c.get("v", 0.0)) - float(h.v)
	var dg := float(c.get("g", 0.0)) - float(h.g)
	var dn := float(c.get("n", 0.0)) - float(h.n)
	var dtb := float(c.get("tb", 0.0)) - float(h.tb)
	var dfs := float(c.get("fs", 0.0)) - float(h.fs)
	var y_antes := carro.global_position.y
	var vy_antes := carro.velocity.y
	var visual_y_antes: float = carro.desvio_visual.y
	var pedido_y := dp.y
	var salto_de_posicao := dp.length() > TELEPORTE
	if salto_de_posicao:
		# erro grande: desloca de uma vez, mas a partir de onde o carro esta agora. Ir para a pose "p" (passada)
		# deixava o aparelho atrasado pela ida e volta: em velocidade o erro seguinte passava de novo do limite e o
		# carro voltava para tras varias vezes, parecendo flutuar.
		estat.teleportes += 1
		print("rede: correcao grande de %.1f m no passo %d (previsto %s, servidor %s)" % [dp.length(), ack, h.p, p])
		var novo: Vector3 = carro.global_position + dp
		var chao: float = carro.arena.altura_em(novo.x, novo.z, p.y)
		if novo.y < chao - 0.5 and p.y > carro.arena.altura_em(p.x, p.z, p.y) - 0.5: # nao enterra (fora dos tuneis)
			novo.y = chao + 0.3
		dp = novo - carro.global_position
		carro.global_basis = Basis(Vector3.UP, dyaw) * carro.global_basis
		carro.global_position = novo
		carro.desvio_visual = Vector3.ZERO
	elif dp.length() > 0.0005 or absf(dyaw) > 0.0005:
		# anda ate a pose corrigida em vez de pular: um pulo para dentro do chao ou de uma pedra faz o motor
		# empurrar o carro para fora no passo seguinte, e esse empurrao vira velocidade de subida (o carro decola).
		# O que ficar faltando (bloqueado) volta como erro no proximo snapshot.
		var antes := carro.global_position
		carro.global_basis = Basis(Vector3.UP, dyaw) * carro.global_basis
		var resto := dp
		for i in 4: # desliza pelo chao e pelas paredes como o motor faz, sem entrar nelas
			var bateu := carro.move_and_collide(resto)
			if bateu == null:
				break
			resto = bateu.get_remainder().slide(bateu.get_normal())
			if resto.length() < 0.001:
				break
		carro.move_and_collide(Vector3.ZERO) # girar pode encostar a ponta numa pedra: sai dela ja, fora do passo
		dp = carro.global_position - antes
		carro.desvio_visual = (carro.desvio_visual - dp).limit_length(DESVIO_MAX)
	carro.velocity += dlv
	carro.velocidade += dv
	carro._guinada += dg
	carro.nitro = clampf(carro.nitro + dn, 0.0, 100.0)
	carro.turbo = maxf(carro.turbo + dtb, 0.0)
	carro.freio_seta = maxf(carro.freio_seta + dfs, 0.0)
	var e_prev: Array = h.e
	carro.corrigir_estado_fisico(escondido, e_prev)
	var aplicado_y := carro.global_position.y - y_antes
	if maxf(absf(pedido_y), absf(aplicado_y)) >= 0.12 or absf(dlv.y) >= 0.9 or (not carro.is_on_floor() and absf(vy_antes) >= 2.5):
		var agora_us := Time.get_ticks_usec()
		# Registra todas as correcoes grandes e amostra decolagens/ar a 5 Hz.
		if agora_us >= _proxima_vertical_us or absf(aplicado_y) >= 0.6:
			var des := get_tree().root.get_node_or_null("Desempenho")
			if des and des.habilitado:
				_proxima_vertical_us = agora_us + 200000
				des.registrar_vertical({
					"origem": "rede", "ack": ack, "seq": seq, "transporte": transporte,
					"y_previsto": snappedf(float(h.p.y), 0.001), "y_servidor": snappedf(p.y, 0.001),
					"y_antes": snappedf(y_antes, 0.001), "y_pedido": snappedf(pedido_y, 0.001),
					"y_aplicado": snappedf(aplicado_y, 0.001), "reposicao_direta": salto_de_posicao,
					"vy_antes": snappedf(vy_antes, 0.001), "vy_aplicado": snappedf(dlv.y, 0.001),
					"visual_y": snappedf(float(carro.desvio_visual.y) - visual_y_antes, 0.001),
					"no_chao": carro.is_on_floor(),
				})
	for k in _hist.keys():
		if k <= ack:
			_hist.erase(k)
		else:
			var e: Dictionary = _hist[k]
			e.p += dp
			e.yaw += dyaw
			e.lv += dlv
			e.v += dv
			e.g += dg
			e.n += dn
			e.tb += dtb
			e.fs += dfs
			if escondido.size() == e_prev.size(): # o previsto dos passos seguintes leva a mesma correcao
				var futuro: Array = e.e
				for i in futuro.size():
					if futuro[i] is bool:
						if bool(escondido[i]) != bool(e_prev[i]):
							futuro[i] = bool(escondido[i])
					else:
						futuro[i] += escondido[i] - e_prev[i]

## Vai direto para o estado do servidor (comeco da partida ou erro grande demais para suavizar).
func _sincronizar(c: Dictionary, p: Vector3, yaw: float) -> void:
	estat.sincronias += 1
	carro.global_transform = Transform3D(Basis(Vector3.UP, yaw), p)
	carro.velocity = _vetor(c.get("lv"))
	carro.velocidade = float(c.get("v", 0.0))
	carro._guinada = float(c.get("g", 0.0))
	carro.nitro = float(c.get("n", 0.0))
	carro.turbo = float(c.get("tb", 0.0))
	carro.freio_seta = float(c.get("fs", 0.0))
	if carro.torre_remota and carro._torre and c.has("t"):
		carro._torre.rotation.y = float(c.t)
	carro.desvio_visual = Vector3.ZERO
	_hist.clear()

## Duo: o atirador nao simula o movimento do carro (remoto=true), mas gira a propria torre localmente.
func _torre_atirador(delta: float) -> void:
	if papel == "gunner" and carro and is_instance_valid(carro) and not carro.morto:
		var alvo: Node3D = carro._mirar_torre(delta, carro.MODELOS[carro.modelo])
		carro._animar_armas(delta)
		if carro._chama != null:
			carro._jato_do_cliente(Input.is_action_pressed("atirar") and carro._pente[0] > 0, alvo)

func _process(delta: float) -> void:
	if carro and carro.desvio_visual != Vector3.ZERO:
		var antes: Vector3 = carro.desvio_visual
		carro.desvio_visual *= exp(-SUAVE * delta)
		if carro.desvio_visual.length() < 0.002:
			carro.desvio_visual = Vector3.ZERO
		estat.passo_visual_max = maxf(estat.passo_visual_max, antes.distance_to(carro.desvio_visual))

# ---------------------------------------------------------------- carros dos outros

## t_servidor: instante do snapshot no relogio do servidor; sem ele (relay), vale a hora da chegada.
func _guardar(idx: int, d, t_servidor := -1.0) -> void:
	if not d is Dictionary or not d.get("p") is Array or not d.get("q") is Array:
		return
	var p: Array = d.p
	var q: Array = d.q
	if p.size() < 3 or q.size() < 4:
		return
	var agora := Time.get_ticks_msec() / 1000.0
	var modelo := clampi(int(d.get("m", 0)), 0, Carro.MODELOS.size() - 1)
	var arq := str(Carro.MODELOS[modelo].cena.resource_path.get_file().get_basename())
	var skin := Skins.normalizar(arq, d.get("skin", "padrao"))
	if remotos.has(idx) and (remotos[idx].no.modelo != modelo or remotos[idx].no.skin_rede != skin):
		_tirar(idx)
	if not remotos.has(idx):
		_criar(idx, modelo, Vector3(p[0], p[1], p[2]), Quaternion(q[0], q[1], q[2], q[3]), skin)
		_escrever()
	var r: Dictionary = remotos[idx]
	r.ultimo = agora
	# 8 m entre dois snapshots (50 ms) nao e direcao: renasceu, voltou a base ou trocou de lugar. Vai direto.
	if not r.buf.is_empty() and (r.buf.back().p as Vector3).distance_to(Vector3(p[0], p[1], p[2])) > TELEPORTE * 2.0:
		r.buf.clear()
		r.erase("mostrado")
		r.erase("desvio")
		r.saltos_servidor = int(r.get("saltos_servidor", 0)) + 1
	r.buf.append({"t": t_servidor if t_servidor >= 0.0 else agora, "p": Vector3(p[0], p[1], p[2]), "q": Quaternion(q[0], q[1], q[2], q[3]).normalized(),
		"v": float(d.get("v", 0.0)), "torre": float(d.get("t", 0.0)), "lv": _vetor(d.get("lv"))})
	while r.buf.size() > 12:
		r.buf.pop_front()

func _criar(idx: int, modelo: int, pos: Vector3, rot: Quaternion, skin := "padrao") -> void:
	var c := Carro.new()
	var piloto := PilotoParado.new()
	c.arena = combate.arena
	c.combate = combate
	c.modelo = clampi(modelo, 0, Carro.MODELOS.size() - 1)
	c.piloto = piloto
	c.mira = piloto
	c.remoto = true
	c.sem_dano = modo == "servidor"
	c.autoridade_remota = modo == "servidor"
	c.skin_rede = Skins.normalizar(str(Carro.MODELOS[c.modelo].cena.resource_path.get_file().get_basename()), skin)
	c.transform = Transform3D(Basis(rot), pos)
	combate.add_child(c)
	c.add_child(piloto)
	var nome := "Jogador %d" % (idx + 1)
	var etiqueta := Etiqueta.new()
	etiqueta.name = "Etiqueta"
	etiqueta.texto = nome
	etiqueta.cor = Color("4dd2ff")
	c.add_child(etiqueta)
	c.nome = nome
	remotos[idx] = {"no": c, "buf": [], "ultimo": Time.get_ticks_msec() / 1000.0, "nome": nome}
	if modo == "servidor": # minimapa, mira e kill feed enxergam os outros carros
		combate.inimigos.append(c)

func _batizar(idx: int, nome: String) -> void:
	remotos[idx].nome = nome
	remotos[idx].no.nome = nome
	var etiqueta: Node = remotos[idx].no.get_node("Etiqueta")
	etiqueta.texto = nome
	if etiqueta.is_node_ready():
		etiqueta._nome.text = nome

func _tirar(idx: int) -> void:
	if remotos.has(idx):
		var c: Node = remotos[idx].no
		combate.inimigos.erase(c)
		if is_instance_valid(c):
			c.queue_free()
		remotos.erase(idx)
		_escrever()

func _mostrar_remotos(delta: float) -> void:
	if modo == "servidor" and _relogio == -INF:
		return # reconectando: ficam onde estavam ate chegar o primeiro snapshot
	var agora := Time.get_ticks_msec() / 1000.0
	var quando := agora - ATRASO
	if modo == "servidor":
		quando = agora + _relogio - ATRASO_SERVIDOR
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
		if modo == "servidor" and quando > float(b.t) and b == buf[buf.size() - 1]: # snapshot atrasado: segue em frente
			pos += (b.lv as Vector3) * minf(quando - float(b.t), EXTRAPOLA_MAX)
		if modo == "servidor":
			# depois de um buraco nos snapshots (TCP segura tudo atras de um pacote perdido) o alvo pula:
			# o carro mostrado absorve o pulo e chega nele em ~0,2 s, sem teletransporte (salvo pulos enormes)
			var esperado: Vector3 = r.get("mostrado", pos) + (b.lv as Vector3) * delta
			var desvio: Vector3 = r.get("desvio", Vector3.ZERO)
			var pulo := esperado - (pos + desvio)
			if pulo.length() > 0.25 and pulo.length() < TELEPORTE * 2.0:
				desvio += pulo
			elif pulo.length() >= TELEPORTE * 2.0:
				desvio = Vector3.ZERO # volta a base, renasceu: vai direto
			desvio *= exp(-SUAVE * delta)
			r.desvio = desvio
			pos += desvio
			r.mostrado = pos
		(r.no as Node3D).call("pose_remota", Transform3D(Basis(rot), pos), lerpf(float(a.v), float(b.v), f), lerp_angle(float(a.torre), float(b.torre), f), delta)

func _escrever() -> void:
	var txt := ""
	match estado:
		"online":
			var via := " · UDP" if transporte == "udp" else (" · WS" if transporte == "ws" else "")
			txt = "ONLINE · %d jogador(es) na arena%s" % [remotos.size() + 1, via]
			if ping_ms >= 0.0:
				txt += " · %d ms" % int(ping_ms)
		"anfitriao_caiu":
			txt = "Anfitrião desconectado."
		"caiu":
			txt = "Conexão perdida…" if _tentativa < TENTATIVAS else "Sem conexão com a partida."
		_:
			txt = "Conectando à partida…"
	_rotulo.text = txt
	_rotulo.add_theme_color_override("font_color", Color("4dff94") if estado == "online" else Color("ffb347"))

func _modo_autoridade(ativo: bool) -> void:
	carro.sem_dano = ativo
	carro.autoridade_remota = ativo
	combate.autoridade_remota = ativo
	combate.tanuki.set_physics_process(not ativo)
	var esferas := get_parent().get_node_or_null("EsferasPoder")
	if esferas:
		esferas.set_physics_process(not ativo)
	if combate.poderes:
		combate.poderes.set_physics_process(not ativo)

func _vital(c: Node3D, d: Dictionary) -> void:
	if not d.has("vida"):
		return # servidor fase 2 antigo
	c.vida = float(d.vida)
	c.morto = bool(d.get("morto", false))
	c.renasce = float(d.get("renasce", 0.0))
	c.municao = int(d.get("municao", c.municao))
	if c != carro:
		c.soprando_rede = bool(d.get("sp", false))
	c._visual.visible = not c.morto
	if c == carro:
		var geracao := int(d.get("geracao", 0))
		if _geracao >= 0 and geracao != _geracao:
			var q: Array = d.q
			_sincronizar(d, _vetor(d.p), Basis(Quaternion(q[0], q[1], q[2], q[3])).get_euler().y)
		_geracao = geracao

func _carro_id(idx: int) -> Node3D:
	return carro if idx == meu_car else (remotos[idx].no if remotos.has(idx) else null)

func _evento(e: Dictionary) -> void:
	if int(e.get("id", 0)) <= _evento_seq:
		return
	_evento_seq = int(e.id)
	var autor := _carro_id(int(e.get("autor", -1)))
	if e.get("tipo") == "abate":
		var vitima := _carro_id(int(e.get("vitima", -1)))
		if autor and vitima:
			combate.abatido.emit(autor, vitima, str(e.arma))
	else:
		mundo.evento(e)
