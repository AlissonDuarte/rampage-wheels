## Fundo e carro equipado da tela inicial. O fundo e a arte do deserto do dono (menu/palco/palco_<a|b>.jpg, com dois carros
## nas rampas) e o carro e um recorte ja assado (menu/palco/heroi_<carro>_<skin>.jpg) que cai em cima da plataforma da arte
## com sombra, luz e poeira certas: o menu nao carrega nenhum modelo 3D. Quem faz as imagens: testes/fundo_menu.gd e
## arte/tela_inicial/palco_pos.py. Skin sem recorte usa o do carro padrao.
extends Control

const Carro := preload("res://scripts/carro.gd")
const Skins := preload("res://scripts/skins.gd")
const Escapes := preload("res://scripts/escapes.gd")

const ASPECTO := 1920.0 / 1080.0 # largura / altura do fundo assado
# telas mais largas (iPhone 19,5:9) cortam em cima e embaixo: esta parte do corte sai do ceu
const CORTE_CEU := 0.8
# variante do fundo pelo carro em destaque: os dois das rampas nunca repetem o do meio
const VARIANTE := {"carro": "a", "interceptador": "a", "tanque": "b", "razor": "b", "tanuki": "b"}
const RAMPAS := {"a": ["razor", "tanque"], "b": ["interceptador", "carro"]}
# parte do fundo coberta pelo recorte do carro (fracao da imagem assada; igual a REC em palco_pos.py)
const RECORTE := Rect2(0.29, 0.30, 0.40, 0.56)

var pronto := false # o carro esta na tela
var _fundo: TextureRect
var _tela: TextureRect

## Carro do jogo como na partida: skin (a equipada ou `skin`), escapamentos e esteira parada (o tanque).
static func carro_3d(nome: String, com_skin := true, skin := "") -> Node3D:
	var caminho := "res://modelos/%s.glb" % nome
	if not ResourceLoader.exists(caminho):
		return null
	var rec := load(caminho)
	if not rec is PackedScene:
		return null
	var cena: PackedScene = Skins.cena_de(rec, nome, skin) if com_skin else rec
	var n: Node = cena.instantiate()
	if not n is Node3D:
		n.free()
		return null
	var elo: Node = n.find_child("elo", true, false)
	if elo is MeshInstance3D: # monta a esteira parada em volta das rodas
		var volta: float = Carro.volta_da_esteira()
		var quantos := roundi(volta / Carro.PASSO)
		for x in [-Carro.BITOLA, Carro.BITOLA]:
			for k in quantos:
				var copia := MeshInstance3D.new()
				copia.mesh = elo.mesh
				copia.transform = Carro.pose_do_elo(volta * k / quantos, x)
				n.add_child(copia)
		elo.visible = false
	if com_skin:
		Skins.aplicar(n as Node3D, nome, skin)
	Escapes.abrir(n as Node3D, nome)
	return n

static func recorte_de(nome: String, skin: String) -> String:
	return "res://menu/palco/heroi_%s_%s.jpg" % [nome, skin if skin != "" else "padrao"]

func _imagem(nome: String, caminho: String) -> TextureRect:
	var t := TextureRect.new()
	t.name = nome
	t.texture = load(caminho)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	return t

## Poe o fundo e o carro na tela. Retorna false se nem o recorte padrao do carro existe (a tela usa a foto PNG).
func mostrar(nome: String, skin: String) -> bool:
	_fundo = _imagem("FundoPalco", "res://menu/palco/palco_%s.jpg" % VARIANTE.get(nome, "a"))
	var c := recorte_de(nome, skin)
	if not ResourceLoader.exists(c):
		c = recorte_de(nome, "padrao")
	if ResourceLoader.exists(c):
		_tela = _imagem("VitrineRecorte", c)
		pronto = true
	resized.connect(_encaixar)
	_encaixar()
	return pronto

## O fundo cobre a tela mantendo a proporcao; o recorte cai no lugar exato dele.
func _encaixar() -> void:
	var t := Vector2(maxf(size.x, size.y * ASPECTO), 0)
	t.y = t.x / ASPECTO
	_fundo.position = (size - t) * Vector2(0.5, CORTE_CEU)
	_fundo.size = t
	if _tela:
		_tela.position = _fundo.position + RECORTE.position * t
		_tela.size = RECORTE.size * t
