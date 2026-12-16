## Aviso de dano: um arco curvo na direcao de quem atingiu (no maximo tres na tela) e uma borda
## de fogo so quando o dano e muito alto ou nao para. So aparencia; o dano esta em combate.gd.
extends ColorRect

const SH := preload("res://shaders/dano.gdshader")
const MAXIMO := 3
const DURA := 1.1 # segundos que o arco fica depois do ultimo acerto
const SOME := 0.45 # e o tempo que leva apagando
const ENTRE_PULSOS := 0.3 # rajada nao pisca a cada bala
const JUNTA := 0.6 # rad: arcos mais proximos que isso viram um so
const PESADO := 0.12 # fracao da referencia, em pouco tempo, que acende a borda
const VIDA_REFERENCIA := 180.0 # a do Buggy: o mesmo dano acende a borda em qualquer carro
const ESFRIA := 0.07 # quanto dessa conta se apaga por segundo
const VERDE := Color(0.2, 1.0, 0.35)
const AMARELO := Color(1.0, 0.78, 0.08)
const VERMELHO := Color(1.0, 0.1, 0.08)

var carro: CharacterBody3D
var camera: Camera3D
var golpes := {} # id de quem atacou -> {no, pos, forca, idade, pulso, perto}
var calor := 0.0 # fracao de vida perdida ha pouco
var borda := 0.0
var _rumo := 0.0
var _fogo := 0.0 # quanto do dano recente veio de lanca-chamas
var _relogio := 0.0
var _mat := ShaderMaterial.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat.shader = SH
	material = _mat
	visible = false

## Cor pela saude que sobrou: verde inteiro, amarelo pela metade, vermelho no fim.
static func cor_da_saude(fracao: float) -> Color:
	if fracao >= 0.5:
		return AMARELO.lerp(VERDE, smoothstep(0.55, 0.75, fracao))
	return VERMELHO.lerp(AMARELO, smoothstep(0.25, 0.42, fracao))

func atingido(autor: Node3D, dano: float) -> void:
	if carro == null or autor == null or autor == carro or carro.vida_max <= 0.0:
		return
	var id := autor.get_instance_id()
	var fracao: float = dano / carro.vida_max
	var g: Dictionary = golpes.get(id, {"forca": 0.0, "pulso": 0.0, "desde_pulso": 99.0})
	g.no = autor
	g.pos = autor.global_position
	g.idade = 0.0
	# de perto o arco e mais grosso e comprido
	g.perto = 1.0 - clampf((carro.global_position.distance_to(autor.global_position) - 8.0) / 40.0, 0.0, 1.0)
	g.forca = minf(g.forca * 0.9 + 0.12 + fracao * 4.0, 1.0)
	if g.desde_pulso >= ENTRE_PULSOS or fracao >= PESADO:
		g.pulso = clampf(0.45 + fracao * 4.0, 0.0, 1.0)
		g.desde_pulso = 0.0
	golpes[id] = g
	calor = minf(calor + dano / VIDA_REFERENCIA, 0.6)
	var chama: bool = autor.get("modelo") != null and autor.MODELOS[autor.modelo].arma == "chama"
	_fogo = lerpf(_fogo, 1.0 if chama else 0.0, clampf(fracao * 8.0, 0.0, 1.0))

func limpar() -> void:
	golpes.clear()
	calor = 0.0
	borda = 0.0
	visible = false

## Angulo na tela: 0 = a frente da camera, positivo para a direita.
func angulo(pos: Vector3) -> float:
	var v := pos - carro.global_position
	var frente := -camera.global_basis.z
	var direita := camera.global_basis.x
	return atan2(v.dot(Vector3(direita.x, 0, direita.z).normalized()), v.dot(Vector3(frente.x, 0, frente.z).normalized()))

## Os arcos a desenhar, do mais forte para o mais fraco, sem dois no mesmo lado.
func arcos() -> Array:
	var lista := []
	for g in golpes.values():
		var apaga := 1.0 - clampf((g.idade - DURA) / SOME, 0.0, 1.0)
		lista.append({"angulo": angulo(g.pos), "forca": g.forca * apaga, "pulso": g.pulso, "perto": g.perto, "peso": g.forca * apaga})
	lista.sort_custom(func(a, b): return a.peso > b.peso)
	var saida := []
	for a in lista:
		if saida.size() >= MAXIMO:
			break
		if saida.all(func(s): return absf(angle_difference(s.angulo, a.angulo)) > JUNTA):
			saida.append(a)
	return saida

func _process(delta: float) -> void:
	if carro == null:
		return
	if carro.morto:
		if visible or not golpes.is_empty():
			limpar()
		return
	_relogio += delta
	for id in golpes.keys():
		var g: Dictionary = golpes[id]
		g.idade += delta
		g.desde_pulso += delta
		g.pulso = move_toward(g.pulso, 0.0, delta * 3.2)
		g.forca = move_toward(g.forca, 0.35, delta * 0.35)
		if is_instance_valid(g.no) and not g.no.get("morto"):
			g.pos = g.no.global_position
		if g.idade > DURA + SOME:
			golpes.erase(id)
	calor = move_toward(calor, 0.0, delta * ESFRIA)
	var quer := clampf((calor - PESADO * 0.75) / 0.2, 0.0, 1.0)
	borda = move_toward(borda, quer, delta * (4.0 if quer > borda else 0.9))
	visible = not golpes.is_empty() or borda > 0.001
	if not visible:
		return
	var vida: float = carro.vida / carro.vida_max
	var cor := cor_da_saude(vida)
	var lista := arcos()
	var dados: Array[Vector4] = []
	var cores: Array[Vector4] = []
	for i in MAXIMO:
		if i < lista.size():
			var a: Dictionary = lista[i]
			dados.append(Vector4(a.angulo, clampf(a.forca * 1.25, 0.0, 1.0), lerpf(0.016, 0.034, a.perto) * lerpf(0.8, 1.2, a.forca), lerpf(0.36, 0.62, a.perto)))
			cores.append(Vector4(cor.r, cor.g, cor.b, a.pulso))
		else:
			dados.append(Vector4.ZERO)
			cores.append(Vector4.ZERO)
	if not lista.is_empty():
		_rumo = lerp_angle(_rumo, lista[0].angulo, 1.0 - exp(-6.0 * delta))
	_mat.set_shader_parameter("tamanho", size)
	_mat.set_shader_parameter("arcos", dados)
	_mat.set_shader_parameter("cores", cores)
	_mat.set_shader_parameter("borda", borda * (0.88 + 0.12 * sin(_relogio * 5.0)))
	_mat.set_shader_parameter("rumo", _rumo)
	_mat.set_shader_parameter("cor_borda", Color(0.72, 0.03, 0.02).lerp(Color(0.95, 0.26, 0.02), _fogo))
	_mat.set_shader_parameter("relogio", _relogio)
