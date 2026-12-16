## Muzzlux Lite (MIT, gennai) ajustado a este jogo, sem mudar o pacote: um no so para rocha,
## metal e madeira, com as cores e os tempos do ARTE.md. O Lite desenha no maximo 4 contatos
## ao mesmo tempo; bater() responde false quando os 4 ainda estao na tela.
extends "res://addons/muzzlux_fx/nodes_3d/muzzlux_impact_3d.gd"

const Arte := preload("res://scripts/tiro_arte.gd")
## o pacote escurece as lascas de proposito (silhueta contra parede clara); aqui elas seguem a paleta
const CLAREIA := 4.0
const RITMO := 4.0 # o pacote dura 1,1 a 1,3 s; o ARTE.md pede 0,18 a 0,26 s
const LINHAS := {&"concrete": &"rocha", &"metal": &"metal", &"wood": &"madeira"}

var perfil := 0
var _livre_em := PackedFloat32Array() # por vaga, no relogio do efeito
var _vez := 0

func _init() -> void:
	autoplay = false
	light_enabled = false
	use_global_wind = false
	max_concurrent = 4
	time_scale = RITMO
	_livre_em.resize(4)
	_livre_em.fill(-1.0)

func _ready() -> void:
	spark_count = Arte.SUPERFICIE[&"metal"].n[perfil] + 2
	debris_count = Arte.SUPERFICIE[&"madeira"].n[perfil] + 2 # o pacote tira 2 nas farpas
	dust_count = [5, 3][perfil]
	# medidas para ler a 10-25 m; o pacote foi feito para camera de primeira pessoa
	size = 1.4
	debris_size = 0.06
	debris_speed = 2.6
	debris_life = 0.75
	spark_speed = 4.2
	spark_life = 1.0
	dust_size = 0.30
	bloom = false # o brilho do ARTE.md ja sai da rajada
	super()
	finished.connect(func(): set_process(false))
	set_process(false)

func bater(pos: Vector3, n: Vector3, linha: StringName, forca: float) -> bool:
	var agora := get_time()
	if not is_processing():
		_livre_em.fill(-1.0)
	if _livre_em[_vez] > agora:
		return false
	_livre_em[_vez] = agora + float(Arte.SUPERFICIE[LINHAS[linha]].vida) * 1.4 * RITMO
	_vez = (_vez + 1) % 4
	set_process(true)
	burst(pos, n, linha, forca)
	return true

func limpar() -> void:
	reset()
	_vez = 0
	_livre_em.fill(-1.0)
	set_process(false)

## O pacote descarta o efeito quando o no sai da tela, e aqui um no atende o mapa todo.
func _extent() -> Vector3:
	return Vector3.ONE * 1000.0

## Mesmas linhas do pacote, com as cores e duracoes do ARTE.md.
func _push_rows() -> void:
	super()
	var linhas := pack_rows()
	for i in IDS.size():
		var d: Dictionary = Arte.SUPERFICIE[LINHAS[IDS[i]]]
		var frag: Color = d.cor_frag.srgb_to_linear() * CLAREIA
		var po: Color = (d.cor if IDS[i] != &"metal" else Color("897d79")).srgb_to_linear() * 1.35
		linhas[0][i] = Vector4(frag.r, frag.g, frag.b, linhas[0][i].w)
		linhas[1][i] = Vector4(po.r, po.g, po.b, linhas[1][i].w)
		linhas[3][i].w = float(d.vida) * RITMO
		linhas[4][i].x = 0.0 # sem o anel no chao
		_row_dur[i] = linhas[3][i].w
	for k in layer_count():
		var m := get_layer_material(k)
		m.set_shader_parameter("surf_a", linhas[0])
		m.set_shader_parameter("surf_b", linhas[1])
		m.set_shader_parameter("surf_d", linhas[3])
		m.set_shader_parameter("surf_e", linhas[4])
