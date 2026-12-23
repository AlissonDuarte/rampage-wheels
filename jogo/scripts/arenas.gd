## Catalogo das arenas: menu, salas, fila, partida, musica e servidor de partida consultam aqui. Para criar uma arena,
## estenda arena_base.gd e acrescente uma entrada. "servidor" e o nome usado no pedido ao backend: o que esta no ar so
## conhece "parque_do_deserto"; o novo aceita os dois e responde "deserto".
extends RefCounted

const Perfil := preload("res://scripts/perfil.gd")
const PADRAO := "deserto"
const CENA := "res://main.tscn" # uma cena so: main.gd troca o script do no Arena
const CATALOGO := {
	"deserto": {
		"nome": "Parque do Deserto", "script": "res://scripts/arena.gd", "servidor": "parque_do_deserto",
		"min_carros": 2, "max_carros": 5, "carros": 5, "pronta": true,
		"musica": ["res://sons/mus_partida_camada1_base.ogg", "res://sons/mus_partida_camada2_tensao.ogg", "res://sons/mus_partida_camada3_final.ogg"],
		"compasso": 1.875, # s (128 BPM, 4/4)
	},
	"neo_shangai": {
		"nome": "Neo Shangai", "script": "res://scripts/arena_neo_shangai.gd", "servidor": "neo_shangai",
		"min_carros": 6, "max_carros": 10, "carros": 8, "pronta": true,
		"musica": ["res://sons/mus_cyber_camada1_base.ogg", "res://sons/mus_cyber_camada2_tensao.ogg", "res://sons/mus_cyber_camada3_final.ogg"],
		"compasso": 2.0, # s (120 BPM, 4/4)
	},
	"fabrica_colapsada": {
		"nome": "Fábrica Colapsada", "script": "res://scripts/fabrica.gd", "servidor": "fabrica_colapsada",
		"min_carros": 2, "max_carros": 5, "carros": 5, "pronta": true,
		"musica": ["res://sons/mus_partida_camada1_base.ogg", "res://sons/mus_partida_camada2_tensao.ogg", "res://sons/mus_partida_camada3_final.ogg"],
		"compasso": 1.875,
	},
}

static var teste := false # mostra tambem as que nao estao prontas

static func existe(id: String) -> bool:
	return id == "" or CATALOGO.has(id) or _apelido(id) != ""

static func _apelido(id: String) -> String:
	for k in CATALOGO:
		if CATALOGO[k].servidor == id:
			return k
	return ""

## O id oficial. Vazio (partidas antigas) e nome desconhecido viram a arena padrao.
static func id(nome: String) -> String:
	if CATALOGO.has(nome):
		return nome
	var k := _apelido(nome)
	return k if k != "" else PADRAO

static func dados(nome: String) -> Dictionary:
	return CATALOGO[id(nome)]

static func nome(qual: String) -> String:
	return dados(qual).nome

static func para_servidor(qual: String) -> String:
	return dados(qual).servidor

static func criar(qual: String) -> Node3D:
	return load(dados(qual).script).new()

## As que o jogador pode escolher.
static func visiveis() -> Array:
	var todas := teste or "--arenas-teste" in OS.get_cmdline_user_args()
	return CATALOGO.keys().filter(func(k): return todas or CATALOGO[k].pronta)

## A arena desta partida: --arena=id (teste), a da partida online ou a escolhida no menu.
static func da_partida() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--arena="):
			return id(a.get_slice("=", 1))
	if not Perfil.online.is_empty():
		return id(str(Perfil.online.get("arena", "")))
	return escolhida() if Perfil.do_menu else PADRAO

## A escolhida no menu; a que saiu do ar volta para a padrao.
static func escolhida() -> String:
	return Perfil.arena if Perfil.arena in visiveis() else PADRAO
