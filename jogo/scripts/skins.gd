## Skins dos carros: uma textura alternativa por carro (o desenho do modelo nao muda).
## Chave = arq do carro ("carro" = Buggy). A equipada de cada carro fica no Perfil. Preco 0 = ja vem liberada;
## a venda/desbloqueio ainda nao existe, entao toda skin listada pode ser equipada.
extends RefCounted

const Perfil := preload("res://scripts/perfil.gd")

const LISTA := {
	"carro": [
		{"id": "padrao", "nome": "PADRÃO", "tex": "", "icone": "carro", "preco": 0},
		{"id": "neon_roxo", "nome": "CYBERWAVE", "tex": "res://modelos/skins/carro_neon_roxo.png", "icone": "skins/carro_neon_roxo", "preco": 0, "explosao": "neon"},
		{"id": "ferrugem", "nome": "WASTELAND", "tex": "res://modelos/skins/carro_ferrugem.png", "icone": "skins/carro_ferrugem", "preco": 0, "explosao": "gasolina"},
	],
	"interceptador": [
		{"id": "padrao", "nome": "PADRÃO", "tex": "", "icone": "interceptador", "preco": 0},
		{"id": "night_city", "nome": "NIGHT CITY", "tex": "", "cena": "res://modelos/phantom_night_city.glb", "icone": "skins/phantom_night_city", "preco": 0,
			"tracer": Color("b445ff"), # balas com rastro violeta, como os frisos
			"bocas": [Vector3(0, 0.432, -1.265)],
			# pontas do escapamento lateral, um par por lado
			"fogo": [Vector3(-1.15, 0.62, 0.68), Vector3(-1.15, 0.55, 0.68),
				Vector3(1.15, 0.62, 0.68), Vector3(1.15, 0.55, 0.68)]},
		# modelo proprio de viatura (geometria e textura do dono)
		{"id": "police", "nome": "POLICE", "tex": "", "cena": "res://modelos/phantom_police.glb", "icone": "skins/phantom_police", "preco": 0,
			"sirene": true, # acima de 120 km/h, com intervalos (sirene.gd)
			"bocas": [Vector3(0, 0.412, -1.26)],
			# fim dos canos laterais, um par por lado
			"fogo": [Vector3(-1.12, 0.70, 0.57), Vector3(-1.12, 0.63, 0.57),
				Vector3(1.12, 0.70, 0.57), Vector3(1.12, 0.63, 0.57)]},
	],
	"tanque": [
		{"id": "padrao", "nome": "PADRÃO", "tex": "", "icone": "tanque", "preco": 0},
		# modelo proprio (tanque_urutu.glb, de tank_3d_skin_v2: malha reduzida a ~70 mil triangulos com a textura original); esteira fixa no casco; bocas/fogo sao do desenho novo
		{"id": "urutu_x", "nome": "URUTU-X", "tex": "", "cena": "res://modelos/tanque_urutu.glb", "icone": "skins/tanque_urutu_x", "preco": 0,
			"bocas": [Vector3(-0.27, 0.50, -3.3), Vector3(0.273, 0.50, -3.3)],
			"fogo": [Vector3(-0.98, 2.8, 2.8)]},
	],
	"razor": [
		{"id": "padrao", "nome": "PADRÃO", "tex": "", "icone": "razor", "preco": 0},
		{"id": "razor_flames", "nome": "RAZOR FLAMES", "tex": "", "cena": "res://modelos/razor_flames.glb", "icone": "skins/razor_flames", "preco": 0,
			"bocas": [Vector3(-0.312, 0.32, -1.30), Vector3(0.312, 0.32, -1.30)],
			"fogo": [Vector3(-1.10, 1.75, 1.56), Vector3(1.10, 1.75, 1.56),
				Vector3(-1.25, 1.645, 1.56), Vector3(1.25, 1.645, 1.56)]},
		{"id": "razor_punk", "nome": "RAZOR PUNK", "tex": "", "cena": "res://modelos/razor_punk.glb", "icone": "skins/razor_punk", "preco": 0,
			"bocas": [Vector3(-0.203, 0.332, -1.095), Vector3(0.203, 0.332, -1.095)],
			"fogo": [Vector3(-0.822, 1.746, 1.467), Vector3(0.822, 1.746, 1.467),
				Vector3(-0.84, 1.586, 1.585), Vector3(0.84, 1.586, 1.585)]},
	],
}
static var _cache := {}

## Id validado por catalogo; nunca interpreta caminhos recebidos pela rede.
static func normalizar(arq: String, id: Variant) -> String:
	return str(achar(arq, id if id is String else "padrao").id)

## Skin explicita da rede tem precedencia. Bots sem skin ficam no padrao.
static func id_de(no: Variant) -> String:
	if no == null or not is_instance_valid(no) or no.get("MODELOS") == null:
		return "padrao"
	var arq := str(no.MODELOS[no.modelo].cena.resource_path.get_file().get_basename())
	var recebida: Variant = no.get("skin_rede")
	if recebida is String and recebida != "":
		return normalizar(arq, recebida)
	if no.get("piloto") != null or no.get("remoto") == true:
		return "padrao"
	return normalizar(arq, Perfil.skin_de(arq))

static func estilo_de(no: Variant) -> String:
	if no == null or not is_instance_valid(no) or no.get("MODELOS") == null:
		return ""
	var arq := str(no.MODELOS[no.modelo].cena.resource_path.get_file().get_basename())
	return str(achar(arq, id_de(no)).get("explosao", ""))

static func tracer_de(no: Variant) -> Color:
	if no == null or not is_instance_valid(no) or no.get("MODELOS") == null:
		return Color(0, 0, 0, 0)
	var arq := str(no.MODELOS[no.modelo].cena.resource_path.get_file().get_basename())
	return achar(arq, id_de(no)).get("tracer", Color(0, 0, 0, 0))

## Cor de fogo (vermelho -> amarelo) vira roxo-azul neon: vermelho = violeta, laranja = azul eletrico,
## amarelo/branco = ciano claro. Cinzas (fumaca, ferro) ficam azul-violeta escuros.
static func neon(c: Color) -> Color:
	if c.s < 0.22:
		return Color.from_hsv(0.72, 0.55 if c.v < 0.7 else 0.12, c.v, c.a)
	var t := clampf(c.h / 0.15, 0.0, 1.0)
	var h := lerpf(0.80, 0.53, t)
	var s := c.s * (1.0 - 0.30 * clampf((c.v - 0.85) / 0.15, 0.0, 1.0))
	return Color.from_hsv(h, clampf(s, 0.0, 1.0), minf(c.v * 1.05, 1.0), c.a)

## Fogo de gasolina (skin Ferrugem, estilo Mad Max): vermelho forte e saturado; fumaca e cinzas viram preto de oleo.
static func gasolina(c: Color) -> Color:
	if c.s < 0.22:
		if c.v > 0.85: # branco do clarao: laranja bem claro
			return Color.from_hsv(0.05, 0.5, c.v, c.a)
		return Color.from_hsv(0.0, 0.2, c.v * 0.4, c.a)
	if c.v < 0.5: # fumaca marrom ou vinho escuro: quase preta
		return Color.from_hsv(0.02, 0.5, c.v * 0.5, c.a)
	return Color.from_hsv(c.h * 0.12, clampf(c.s * 1.3 + 0.25, 0.0, 1.0), c.v, c.a)

static func do_carro(arq: String) -> Array:
	return LISTA.get(arq, [{"id": "padrao", "nome": "PADRÃO", "tex": "", "icone": arq, "preco": 0}])

# Inicia a leitura da Flames apenas ao abrir as skins do Razor. A primeira
# instancia consome o pedido e reusa a cena nas proximas trocas e na partida.
static var _flames: PackedScene
static var _lendo_flames := false

static func preparar_flames() -> void:
	if _flames == null and not _lendo_flames:
		var caminho: String = achar("razor", "razor_flames").cena
		if ResourceLoader.exists(caminho):
			_lendo_flames = ResourceLoader.load_threaded_request(caminho, "PackedScene") == OK

## Cena do carro: a da skin equipada (ou `id`) se ela tiver modelo proprio; senao a base.
static func cena_de(base: PackedScene, arq: String, id := "") -> PackedScene:
	var c := str(achar(arq, id if id != "" else Perfil.skin_de(arq)).get("cena", ""))
	if c != "" and ResourceLoader.exists(c):
		if arq == "razor" and c == achar("razor", "razor_flames").cena:
			if _flames == null:
				_flames = ResourceLoader.load_threaded_get(c) if _lendo_flames else load(c)
				_lendo_flames = false
			return _flames if _flames != null else base
		return load(c)
	return base

## Valor de ajuste do desenho da skin (bocas, fogo); `padrao` se a skin usa o modelo base.
static func ajuste(arq: String, chave: String, padrao: Variant, id := "") -> Variant:
	var s := achar(arq, id if id != "" else Perfil.skin_de(arq))
	if str(s.get("cena", "")) == "":
		return padrao
	return s.get(chave, padrao)

static func achar(arq: String, id: String) -> Dictionary:
	for s in do_carro(arq):
		if s.id == id:
			return s
	return do_carro(arq)[0]

## Poe a textura da skin (a equipada, ou `id`) em todas as pecas do carro instanciado `no`.
static func aplicar(no: Node3D, arq: String, id := "") -> void:
	var s := achar(arq, id if id != "" else Perfil.skin_de(arq))
	if s.tex == "" or not ResourceLoader.exists(s.tex):
		return
	var tex: Texture2D = load(s.tex)
	for mi in no.find_children("*", "MeshInstance3D", true, false):
		var malha: MeshInstance3D = mi
		if malha.mesh == null:
			continue
		for i in malha.mesh.get_surface_count():
			var base: Material = malha.get_active_material(i)
			if not base is StandardMaterial3D or (base as StandardMaterial3D).albedo_texture == null:
				continue # so troca peca que usa a textura do carro (borracha e ferro sao cor lisa)
			var chave := "%s|%d" % [s.id, base.get_instance_id()]
			if not _cache.has(chave):
				var novo: StandardMaterial3D = (base as StandardMaterial3D).duplicate()
				novo.albedo_texture = tex
				_cache[chave] = novo
			malha.set_surface_override_material(i, _cache[chave])
