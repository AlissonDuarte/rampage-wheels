## Skins dos carros: uma textura alternativa por carro (o desenho do modelo nao muda).
## Chave = arq do carro ("carro" = Buggy). A equipada de cada carro fica no Perfil. Preco 0 = ja vem liberada;
## a venda/desbloqueio ainda nao existe, entao toda skin listada pode ser equipada.
extends RefCounted

const Perfil := preload("res://scripts/perfil.gd")

const LISTA := {
	"carro": [
		{"id": "padrao", "nome": "PADRÃO", "tex": "", "icone": "carro", "preco": 0},
		{"id": "neon_roxo", "nome": "NEON ROXO", "tex": "res://modelos/skins/carro_neon_roxo.png", "icone": "skins/carro_neon_roxo", "preco": 0},
	],
}
static var _cache := {}

static func do_carro(arq: String) -> Array:
	return LISTA.get(arq, [{"id": "padrao", "nome": "PADRÃO", "tex": "", "icone": arq, "preco": 0}])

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
			if not base is StandardMaterial3D:
				continue
			var chave := "%s|%d" % [s.id, base.get_instance_id()]
			if not _cache.has(chave):
				var novo: StandardMaterial3D = (base as StandardMaterial3D).duplicate()
				novo.albedo_texture = tex
				_cache[chave] = novo
			malha.set_surface_override_material(i, _cache[chave])
