## Regressao da etapa 0: catalogo, montagem remota, isolamento de perfil e handshake.
extends SceneTree
const Skins := preload("res://scripts/skins.gd")
const Carro := preload("res://scripts/carro.gd")
const Rede := preload("res://scripts/rede_partida.gd")
const Partida := preload("res://servidor/partida.gd")
var falhas := 0
func _initialize() -> void:
	rodar.call_deferred()
func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	falhas += 0 if ok else 1
func rodar() -> void:
	var perfil := Skins.Perfil.skins.duplicate()
	Skins.Perfil.skins["interceptador"] = "police"
	var arena := Node3D.new()
	root.add_child(arena)
	var combate := Node3D.new()
	root.add_child(combate)
	# Usa o carro real sem simulacao; _ready monta os mesmos nos da partida.
	for modelo in Carro.MODELOS.size():
		var arq: String = Carro.MODELOS[modelo].cena.resource_path.get_file().get_basename()
		for skin in Skins.do_carro(arq):
			var c := Carro.new()
			c.modelo = modelo
			c.remoto = true
			c.skin_rede = skin.id
			root.add_child(c)
			c.set_physics_process(false)
			var base: PackedScene = Carro.MODELOS[modelo].cena
			ver(c._visual.get_child(0).scene_file_path == skin.get("cena", base.resource_path), "%s/%s cena propria ou base" % [arq, skin.id])
			ver(c._bocas_skin == Skins.ajuste(arq, "bocas", Carro.MODELOS[modelo].bocas, skin.id), "bocas da skin remota")
			ver(Skins.id_de(c) == skin.id, "perfil local nao contamina remoto")
			if skin.id == "night_city":
				ver(Skins.tracer_de(c).a > 0, "Night City remoto conserva tracer")
			if skin.id == "ferrugem":
				ver(Skins.estilo_de(c) == "gasolina", "Ferrugem remoto conserva explosao")
			c.free()
		ver(Skins.normalizar(arq, "inexistente") == "padrao" and Skins.normalizar(arq, ["police"]) == "padrao", "id invalido cai no padrao")
	var c := Carro.new()
	c.modelo = 2
	c.remoto = true
	ver(Skins.id_de(c) == "padrao", "cliente antigo sem skin nao herda POLICE local")
	c.free()
	Skins.Perfil.skins = perfil
	arena.free()
	combate.free()
	await process_frame
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
