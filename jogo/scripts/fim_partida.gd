## Placar final da partida online e o que o jogador ganhou (diferenca no perfil e na carteira do backend).
## A partida local (contra bots) usa mostrar_local: so o desempenho, sem premio e sem falar com o servidor.
extends CanvasLayer

const TelaCarga := preload("res://scripts/tela_carga.gd")
const Musica := preload("res://scripts/musica.gd")
const Online := preload("res://scripts/online.gd")
const Perfil := preload("res://scripts/perfil.gd")
const MenuRank := preload("res://scripts/menu_rank.gd")
const Emblema := preload("res://scripts/emblema.gd")
const PainelFim := preload("res://scripts/painel_fim.gd")
const Carro := preload("res://scripts/carro.gd")
const Skins := preload("res://scripts/skins.gd")
const Desempenho := preload("res://scripts/desempenho.gd")

var url := ""
var _online: Node
var _antes := {}
var _premio: Label
var _trofeus: Label
var _linha_rank: HBoxContainer
var _destaque: Label
var _placar: Dictionary = {}
var _painel: Control
var _carregando: Control
var _local := false
var _saindo := false

const AVISO_SEM_PREMIO := "Sem prêmios por partida: ganhe moedas e gemas no bônus diário e nas missões."

func _ready() -> void:
	layer = 20
	visible = false
	if url.begins_with("http") and not "127.0.0.1:9" in url:
		_online = Online.new()
		add_child(_online)

## {"xp", "level", "coins", "trophies", "rank"} ou vazio se nao deu para consultar. "rank" vazio = indisponivel.
func _saldos() -> Dictionary:
	if _online == null:
		return {}
	_online.url = url
	if not await _online.entrar():
		return {}
	var p: Dictionary = await _online._http(HTTPClient.METHOD_GET, "/v1/profile")
	var w: Dictionary = await _online._http(HTTPClient.METHOD_GET, "/v1/wallet")
	if not p.ok or not w.ok:
		return {}
	var s := {"xp": int(p.dados.get("xp", 0)), "level": int(p.dados.get("level", 1)), "coins": 0, "trophies": 0}
	for c in w.dados.get("wallets", []):
		s[str(c.get("currency", ""))] = int(c.get("balance", 0))
	var k: Dictionary = await _online._http(HTTPClient.METHOD_GET, "/v1/rank")
	s["rank"] = k.dados if k.ok and MenuRank.valido(k.dados) else {}
	return s

func mostrar(placar: Dictionary, meu_car: int) -> void:
	if visible:
		return
	_placar = placar
	visible = true
	var sala := bool(Perfil.online.get("custom", false))
	MenuRank.ultima_de_sala = sala
	MenuRank.ultima_sem_rank = not (bool(Perfil.online.ranked) if Perfil.online.has("ranked") else MenuRank.valeu(placar))
	var linhas := []
	for l in placar.get("linhas", []):
		var car := int(l.car)
		var meu := car == meu_car
		var bot := bool(l.get("bot", false))
		var nome := "Você" if meu else " + ".join(load("res://scripts/placar.gd").nomes(_da_rede("gente", []), car, false, bot))
		var no: Variant = _carro_de(car, meu)
		linhas.append({"pos": int(l.pos), "nome": nome, "meu": meu, "saldo": l.saldo, "kills": l.kills, "deaths": l.deaths, "dano": l.dano,
			"arq": str(no.MODELOS[no.modelo].cena.resource_path.get_file().get_basename()) if no else "", "skin": Skins.id_de(no)})
	var motivo := "META ALCANÇADA" if str(placar.get("motivo", "")) == "alvo" else "TEMPO ESGOTADO"
	_abrir(("SALA PERSONALIZADA · " if sala else "PARTIDA ONLINE · ") + motivo, linhas, false)
	_premio = _rotulo(AVISO_SEM_PREMIO, 16, Color("c9d1d8"))
	_premio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_premio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trofeus = _rotulo("", 21, Color.WHITE)
	_trofeus.visible = false
	_linha_rank = HBoxContainer.new()
	_linha_rank.add_theme_constant_override("separation", 6)
	_linha_rank.visible = false
	for n in [_premio, _trofeus, _linha_rank]:
		_painel.rodape.add_child(n)
	var meus_abates := 0
	for l in linhas:
		if bool(l.get("meu", false)):
			meus_abates = int(l.get("kills", 0))
			break
	_reportar_missoes(meus_abates, 0)
	_finalizar_telemetria(str(placar.get("motivo", "online")))

func _da_rede(campo: String, padrao: Variant) -> Variant:
	var v: Variant = get_parent().get(campo) if get_parent() else null
	return v if v != null else padrao

## No do carro na arena (para o modelo e a skin), ou null se quem estava nele ja saiu.
func _carro_de(car: int, meu: bool) -> Variant:
	var no: Variant = null
	if meu:
		no = _da_rede("carro", null)
	else:
		no = _da_rede("remotos", {}).get(car, {}).get("no")
	return no if is_instance_valid(no) and no.get("MODELOS") != null else null

## Resultado da partida local: linhas de metricas.gd. Nada e gravado nem premiado.
func mostrar_local(metricas: Array) -> void:
	if visible:
		return
	visible = true
	process_mode = Node.PROCESS_MODE_ALWAYS # o jogo fica parado atras
	var linhas := []
	for d in metricas:
		var meu: bool = d.nivel == "jogador"
		var arq := _arq_do_modelo(str(d.get("carro", "")))
		linhas.append({"meu": meu, "nome": "Você" if meu else str(d.nome), "kills": d.abates, "deaths": d.mortes, "saldo": 2 * int(d.abates) - int(d.mortes), "dano": d.dano_causado,
			"arq": arq, "skin": Perfil.skin_de(arq) if meu else "padrao"})
	linhas.sort_custom(func(a, b): # a mesma ordem do placar e do servidor
		if a.saldo != b.saldo:
			return a.saldo > b.saldo
		return a.deaths < b.deaths if a.deaths != b.deaths else a.dano > b.dano)
	for i in linhas.size():
		linhas[i]["pos"] = i + 1
	_abrir("PARTIDA LOCAL CONTRA BOTS", linhas, true)
	var aviso := _rotulo(AVISO_SEM_PREMIO, 16, Color("c9d1d8"))
	aviso.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_painel.rodape.add_child(aviso)
	var meus_abates := 0
	for l in linhas:
		if bool(l.get("meu", false)):
			meus_abates = int(l.get("kills", 0))
			break
	_reportar_missoes(meus_abates, 0)
	_finalizar_telemetria("local")

## Fecha o log da partida atual e, quando habilitado fora de testes isolados, tenta enviar ao R2 sob um loading curto.
func _finalizar_telemetria(motivo: String) -> void:
	var d := Desempenho.de(self)
	if d == null or not d.habilitado:
		return
	d.encerrar_partida(motivo)
	if not d.deve_enviar_auto(url):
		return
	_mostrar_carregando()
	var url_envio := url if url.begins_with("http") else ""
	var envio := {"feito": false}
	(func() -> void:
		await d.enviar_partida_r2(url_envio, 12.0)
		envio.feito = true).call()
	var prazo_ui := get_tree().create_timer(2.8, true, false, true)
	while not envio.feito and prazo_ui.time_left > 0.0 and is_instance_valid(self) and is_inside_tree():
		await get_tree().process_frame
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_esconder_carregando()
	if is_instance_valid(_painel) and Perfil.animacao:
		_painel._entrada()

func _mostrar_carregando() -> void:
	_esconder_carregando()
	var veu := ColorRect.new()
	veu.name = "CarregandoEstatisticas"
	veu.color = Color("070b10", 0.94)
	veu.mouse_filter = Control.MOUSE_FILTER_STOP
	veu.process_mode = Node.PROCESS_MODE_ALWAYS
	veu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veu.add_child(centro)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centro.add_child(col)
	var titulo := _rotulo("Calculando estatísticas…", 34, Color("f7dfae"))
	titulo.name = "TextoCarregando"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(titulo)
	var sub := _rotulo("Preparando placar e dados da partida", 17, Color("a9b4bf"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	add_child(veu)
	_carregando = veu

func _esconder_carregando() -> void:
	if is_instance_valid(_carregando):
		_carregando.queue_free()
	_carregando = null

static func _arq_do_modelo(nome: String) -> String:
	for m in Carro.MODELOS:
		if m.nome == nome:
			return str(m.cena.resource_path.get_file().get_basename())
	return ""

func _abrir(subtitulo: String, linhas: Array, local: bool) -> void:
	Musica.de(self).encerrar()
	for l in linhas:
		var iguais := linhas.filter(func(o): return o.pos == l.pos).size()
		l["rotulo"] = "EMPATE" if iguais > 1 else ("VENCEDOR" if l.pos == 1 else "%dº LUGAR" % l.pos)
	_local = local
	_painel = PainelFim.new()
	_painel.name = "PainelFim"
	_painel.linhas = linhas
	_painel.subtitulo = subtitulo
	_painel.local = local
	_painel.voltar.connect(_voltar)
	_painel.de_novo.connect(_jogar_novamente)
	_destaque = _painel.destaque
	add_child(_painel)
	if is_inside_tree(): # a arena fica toda coberta: nao precisa ser desenhada
		get_viewport().disable_3d = true

func _exit_tree() -> void:
	if _painel:
		get_viewport().disable_3d = false

func _voltar() -> void:
	if _saindo:
		return
	_saindo = true
	var p2p := get_node_or_null("/root/SalaP2P")
	if p2p and p2p.ativo:
		p2p.sair_sala_async()
	Perfil.online = {}
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")

## Local: a mesma arena de novo. Sala P2P: volta para a janela de salas; online: volta para a fila.
func _jogar_novamente() -> void:
	if _saindo:
		return
	if not _local:
		var p2p := get_node_or_null("/root/SalaP2P")
		Perfil.de_novo = "criar" if p2p and p2p.ativo else "fila"
		_voltar()
		return
	_saindo = true
	TelaCarga.abrir(get_tree())
	for i in 3:
		await get_tree().process_frame
	get_tree().paused = false
	get_tree().change_scene_to_file(get_tree().current_scene.scene_file_path)

func _rotulo(texto: String, tam: int, cor: Color) -> Label:
	var r := Label.new()
	_painel._estilo(r, tam, cor, HORIZONTAL_ALIGNMENT_LEFT, _painel.FORTE)
	r.text = texto
	return r

## Partidas nao dao mais premios (moedas, XP, gemas ou trofeus): mantem o aviso no rodape.
func registrado(_ok: bool) -> void:
	if _premio:
		_premio.text = AVISO_SEM_PREMIO

## Avisa o backend para progredir as missoes diarias (com limite diario no servidor), sem premiar a partida.
func _reportar_missoes(abates: int, esferas: int) -> void:
	if Perfil.arquivo != "user://perfil.cfg":
		return
	var Diario := preload("res://scripts/diario.gd")
	var d := Diario.new()
	if url.begins_with("http"):
		d.url = url
	add_child(d)
	d.reportar_partida(abates, esferas)

func _sem_trofeus() -> void:
	_trofeus.text = MenuRank.motivo()
	_trofeus.add_theme_font_size_override("font_size", 16)
	_trofeus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trofeus.custom_minimum_size.x = 190
	_trofeus.add_theme_color_override("font_color", Color("ffb347"))
	_trofeus.visible = true

## Trofeus ganhos ou perdidos, o rank depois da partida e o destaque de promocao ou rebaixamento.
func _mostrar_rank(depois: Dictionary) -> void:
	var dif: int = depois.trophies - _antes.trophies
	_trofeus.text = ("+%d troféus" % dif) if dif > 0 else (("−%d troféus" % -dif) if dif < 0 else "Troféus sem mudança")
	_trofeus.add_theme_color_override("font_color", Color("4dff94") if dif > 0 else (Color("ff7a6b") if dif < 0 else Color("cfc6b9")))
	_trofeus.visible = true
	_trofeus.autowrap_mode = TextServer.AUTOWRAP_OFF
	_trofeus.custom_minimum_size.x = 0
	_trofeus.add_theme_font_size_override("font_size", 21)
	if MenuRank.ultima_sem_rank and dif == 0:
		_sem_trofeus()
	else:
		MenuRank.ultima_sem_rank = false # o servidor mexeu nos trofeus: vale o que ele fez
	var rank: Dictionary = depois.rank
	if rank.is_empty():
		_premio.text += "  ·  %d troféus  ·  rank indisponível" % depois.trophies
		return
	var caixa := Control.new()
	caixa.custom_minimum_size = Vector2(48, 48)
	caixa.add_child(Emblema.criar(rank.tier, int(rank.get("division", 0)), Rect2(0, 0, 48, 48)))
	_linha_rank.add_child(caixa)
	_linha_rank.add_child(_rotulo("%s\n%d troféus" % [MenuRank.nome(rank), int(rank.trophies)], 16, Color("ffd98a")))
	_linha_rank.visible = true
	var antes: Dictionary = _antes.rank
	if antes.is_empty() or MenuRank.degrau(antes) == MenuRank.degrau(rank):
		return
	var subiu := MenuRank.degrau(rank) > MenuRank.degrau(antes)
	_destaque.text = ("▲ PROMOVIDO PARA %s!" if subiu else "▼ REBAIXADO PARA %s") % MenuRank.nome(rank).to_upper()
	_destaque.add_theme_color_override("font_color", Color("ffc21f") if subiu else Color("ff7a6b"))
	_painel._ajustar(_destaque, 300)
	_destaque.visible = true
	if subiu: # pulso curto para comemorar
		var t := caixa.create_tween().set_loops(3)
		caixa.pivot_offset = Vector2(24, 24)
		t.tween_property(caixa, "scale", Vector2.ONE * 1.25, 0.22)
		t.tween_property(caixa, "scale", Vector2.ONE, 0.22)
