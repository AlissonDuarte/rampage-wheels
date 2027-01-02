## Tela de carregamento: cobre a troca de cena e, ja na arena, desenha uma vez (atras dela) os
## efeitos que so apareceriam no meio do combate, para o aparelho preparar os shaders antes.
## Sem tempo de enfeite: a barra anda pelas etapas de verdade e a tela sai quando tudo terminou.
extends CanvasLayer

const NOME := "TelaCarga"
const TITULO := preload("res://fontes/RobotoCondensed-Black.ttf")
const MEDIA := preload("res://fontes/RobotoCondensed-Medium.ttf")
const Arenas := preload("res://scripts/arenas.gd")
const Perfil := preload("res://scripts/perfil.gd")
const Tela := preload("res://scripts/tela.gd")
const Explosao := preload("res://scripts/explosao.gd")
const ImpactoFoguete := preload("res://scripts/impacto_foguete.gd")
const Labareda := preload("res://scripts/labareda.gd")
const LancaChamas := preload("res://scripts/lanca_chamas.gd")
const CortinaFumaca := preload("res://scripts/cortina_fumaca.gd")
const Faiscas := preload("res://scripts/faiscas.gd")
const EfeitosTiro := preload("res://scripts/efeitos_tiro.gd")
const EfeitosPoder := preload("res://scripts/efeitos_poder.gd")
const ArmasTanuki := preload("res://scripts/armas_tanuki.gd")
const DOURADO := Color("e3b765")

static var _ultimo := {"arq": "carro", "carro": "BUGGY", "arena": ""}
static var _guardados := {} # materiais ja aquecidos: soltos, o Godot joga o shader fora

var _raiz: Control
var _barra: ColorRect
var _etapa: Label
var _saindo := false

## Abre (ou reaproveita) a tela. Sem argumentos, repete a ultima.
static func abrir(arvore: SceneTree, arq := "", carro := "", arena := "") -> CanvasLayer:
	if arq != "":
		_ultimo = {"arq": arq, "carro": carro, "arena": arena}
	var tela := arvore.root.get_node_or_null(NOME) as CanvasLayer
	if tela == null or tela.get("_saindo"):
		if tela:
			tela.free()
		tela = new()
		tela.name = NOME
		arvore.root.add_child(tela)
	return tela

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_raiz = Control.new()
	_raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_raiz.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_raiz)
	var fundo := ColorRect.new()
	fundo.color = Color("070b10")
	_cheio(fundo)
	var arq: String = _ultimo.arq
	var skin: String = Perfil.skin_de(arq)
	var caminho := "res://menu/palco/heroi_%s_%s.jpg" % [arq, skin]
	if not ResourceLoader.exists(caminho):
		caminho = "res://menu/palco/heroi_%s_padrao.jpg" % arq
	if ResourceLoader.exists(caminho):
		var foto := TextureRect.new()
		foto.texture = load(caminho)
		foto.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		foto.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_cheio(foto)
	_sombra(Vector2(0.5, 1.0), Vector2(0.5, 0.35), 0.96) # pe escuro para o texto
	_sombra(Vector2(0.0, 0.5), Vector2(0.6, 0.5), 0.7)
	var logo := TextureRect.new()
	logo.texture = load("res://menu/logo_inicio.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.position = Vector2(56, 34)
	logo.size = Vector2(300, 130)
	_raiz.add_child(logo)
	var arena: String = _ultimo.arena if _ultimo.arena != "" else Arenas.da_partida()
	_texto(Arenas.nome(arena).to_upper(), 76, Color("fff4dd"), TITULO, -230, 90)
	_texto(str(_ultimo.carro), 28, DOURADO, MEDIA, -140, 36)
	var dicas := ["Segure o NITRO para uma arrancada extra.", "DERRAPAR é o freio de mão: use nas curvas fechadas."]
	dicas += ["Toque no velocímetro para abrir o placar.", "No modo manual, TRAVAR firma a mira."] if Tela.toque() \
		else ["Segure Tab para ver o placar.", "Aperte R para voltar à base."]
	_texto(dicas.pick_random(), 22, Color("b9c2cc"), MEDIA, -100, 30)
	_etapa = _texto("CARREGANDO A ARENA", 20, Color("f7dfae"), MEDIA, -100, 30)
	_etapa.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var trilho := ColorRect.new()
	trilho.color = Color(1, 1, 1, 0.14)
	_raiz.add_child(trilho)
	trilho.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	trilho.offset_left = 56
	trilho.offset_right = -56
	trilho.offset_top = -52
	trilho.offset_bottom = -44
	_barra = ColorRect.new()
	_barra.color = DOURADO
	trilho.add_child(_barra)
	_barra.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	progresso(0.15)
	get_tree().create_timer(90.0).timeout.connect(fechar) # nunca prender ninguem aqui

func _cheio(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _sombra(de: Vector2, ate: Vector2, forca: float) -> void:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.02, 0.03, 0.05, forca), Color(0.02, 0.03, 0.05, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = de
	t.fill_to = ate
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cheio(r)

func _texto(texto: String, tam: int, cor: Color, fonte: Font, topo: float, alto: float) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_override("font", fonte)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_raiz.add_child(l)
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_left = 56
	l.offset_right = -56
	l.offset_top = topo
	l.offset_bottom = topo + alto
	return l

func progresso(p: float) -> void:
	_barra.anchor_right = clampf(p, 0.0, 1.0)

func aguardar_jogadores() -> void:
	_etapa.text = "AGUARDANDO OS JOGADORES"

func fechar() -> void:
	if _saindo:
		return
	_saindo = true
	progresso(1.0)
	_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := create_tween()
	t.tween_property(_raiz, "modulate:a", 0.0, 0.25)
	t.tween_callback(queue_free)

## Chamado pela arena ja montada: desenha cada efeito uma vez, atras desta tela.
func aquecer(cena: Node3D, carro: Node3D) -> void:
	progresso(0.6)
	_etapa.text = "PREPARANDO OS EFEITOS"
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var raiz := Node3D.new()
	raiz.name = "Aquecimento"
	cena.add_child(raiz)
	var centro := camera.global_position - camera.global_basis.z * 9.0
	raiz.global_position = centro
	var frente := -camera.global_basis.z

	var explosao := Explosao.new()
	explosao.tamanho = 0.3
	raiz.add_child(explosao)
	var impacto := ImpactoFoguete.new()
	raiz.add_child(impacto)
	var labareda := Labareda.new()
	raiz.add_child(labareda)
	labareda.set_process(false)
	labareda.emitting = true
	var chamas := LancaChamas.new()
	raiz.add_child(chamas)
	chamas.soprar(centro, [centro, centro], [frente, frente], [8.0, 8.0])
	var cortina := CortinaFumaca.new()
	raiz.add_child(cortina)
	cortina.soltar()
	var faiscas := Faiscas.new()
	raiz.add_child(faiscas)
	for p in faiscas.find_children("*", "GPUParticles3D", true, false):
		p.global_position = centro
		p.emitting = true

	var tiros := EfeitosTiro.new()
	tiros.jogador = carro
	raiz.add_child(tiros)
	for tipo in ["metralha", "chumbo", "missil"]:
		tiros.disparo(tipo, centro, frente, carro)
		tiros.rastro(tipo, centro, frente, 20.0, 1.0, carro)
		tiros.impacto(tipo, -1, centro, Vector3.UP, &"metal")

	var bolha := MeshInstance3D.new()
	var esfera := SphereMesh.new()
	esfera.radial_segments = 12
	esfera.rings = 6
	var casco := ShaderMaterial.new()
	casco.shader = EfeitosPoder.ESCUDO_SH
	esfera.material = casco
	bolha.mesh = esfera
	raiz.add_child(bolha)
	for sh_coleta in [preload("res://shaders/coleta_succao.gdshader"), preload("res://shaders/coleta_anel.gdshader")]:
		var m_col := MeshInstance3D.new()
		m_col.mesh = esfera
		var mat_col := ShaderMaterial.new()
		mat_col.shader = sh_coleta
		m_col.material_override = mat_col
		raiz.add_child(m_col)
	EfeitosPoder._garantir_granada()
	if EfeitosPoder._malha_granada:
		var granada := MeshInstance3D.new()
		granada.mesh = EfeitosPoder._malha_granada
		granada.material_override = EfeitosPoder._mat_granada
		raiz.add_child(granada)
	raiz.add_child(ArmasTanuki.MINA_GLB.instantiate())
	raiz.add_child(ArmasTanuki.SERRA_GLB.instantiate())
	var tanuki := ArmasTanuki.new()
	var presa: GPUParticles3D = tanuki._faiscas_presa()
	raiz.add_child(presa)
	presa.emitting = true
	tanuki.free()

	var inicio := Time.get_ticks_msec()
	var quadros := 0
	while quadros < 45 or Time.get_ticks_msec() - inicio < 700: # alguns efeitos saem com atraso
		await get_tree().process_frame
		if not is_instance_valid(raiz):
			return
		quadros += 1
		progresso(0.6 + 0.4 * minf(quadros / 45.0, 1.0))
		if quadros > 600:
			break
	chamas.parar()
	_guardar(raiz)
	raiz.visible = false
	for filho in raiz.get_children():
		if filho != explosao and filho != impacto: # estes dois tem relogios proprios
			filho.queue_free()
	get_tree().create_timer(10.0).timeout.connect(raiz.queue_free) # a explosao some sozinha em 9 s

func _guardar(no: Node) -> void:
	var achados: Array = []
	if no is GeometryInstance3D:
		achados.append(no.material_override)
	if no is GPUParticles3D:
		achados.append(no.process_material)
		for i in no.draw_passes:
			var m: Mesh = no.get_draw_pass_mesh(i)
			if m:
				for s in m.get_surface_count():
					achados.append(m.surface_get_material(s))
	if no is MultiMeshInstance3D and no.multimesh and no.multimesh.mesh:
		var mm: Mesh = no.multimesh.mesh
		for s in mm.get_surface_count():
			achados.append(mm.surface_get_material(s))
	if no is MeshInstance3D and no.mesh:
		for s in no.mesh.get_surface_count():
			achados.append(no.get_active_material(s))
	for m in achados:
		if m:
			_guardados[m] = true
	for filho in no.get_children():
		_guardar(filho)
