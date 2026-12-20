## Skins. godot --headless --path jogo --script res://testes/skins.gd  (com -- --foto salva imagens em ../capturas)
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")
const Skins := preload("res://scripts/skins.gd")
const Carro := preload("res://scripts/carro.gd")

var falhas := 0
var foto := false

func _initialize() -> void:
	foto = "--foto" in OS.get_cmdline_user_args()
	Perfil.arquivo = "user://perfil_teste_skins.cfg" # nunca mexe no perfil de quem joga
	DirAccess.remove_absolute(Perfil.arquivo)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func esperar(n := 4) -> void:
	for i in n:
		await process_frame

func _salvar(nome: String) -> void:
	if not foto:
		return
	await esperar(30)
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

func clicar(p: Vector2) -> void:
	var mexeu := InputEventMouseMotion.new()
	mexeu.position = p
	root.push_input(mexeu, true)
	for apertou in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = apertou
		ev.position = p
		root.push_input(ev, true)
	await process_frame

## Caminho da textura da skin, se alguma peca do no a usa ("" se nenhuma).
func _textura(no: Node) -> String:
	for mi in no.find_children("*", "MeshInstance3D", true, false):
		var malha := mi as MeshInstance3D
		if malha.mesh == null:
			continue
		for i in malha.mesh.get_surface_count():
			var m: Material = malha.get_active_material(i)
			if m is StandardMaterial3D and (m as StandardMaterial3D).albedo_texture != null:
				var c := (m as StandardMaterial3D).albedo_texture.resource_path
				if "skins/" in c:
					return c
	return ""

func _rodar() -> void:
	# dados
	var lista := Skins.do_carro("carro")
	ver(lista.size() == 2 and lista[1].id == "neon_roxo", "Buggy tem Padrao e Neon Roxo")
	ver(Skins.do_carro("tanque").size() == 1, "outros carros so tem Padrao")
	ver(Perfil.skin_de("carro") == "padrao", "sem escolha: padrao")
	Perfil.skins["carro"] = "neon_roxo"
	Perfil.salvar()
	Perfil.skins.clear()
	Perfil.carregar()
	ver(Perfil.skin_de("carro") == "neon_roxo", "a skin equipada e salva e lida de volta")
	ver(ResourceLoader.exists("res://modelos/skins/carro_neon_roxo.png") and ResourceLoader.exists("res://menu/skins/carro_neon_roxo.png"), "texturas da skin existem")
	# partida: o Buggy sai com a skin
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await esperar(25)
	main.combate.remover_alvos()
	main.mira.sentar(false)
	var carro: CharacterBody3D = main.carro
	ver(carro.modelo == 0 and _textura(carro._visual).ends_with("carro_neon_roxo.png"), "partida: Buggy usa a textura Neon Roxo")
	carro.trocar_modelo()
	await esperar(5)
	ver(not _textura(carro._visual).ends_with("carro_neon_roxo.png"), "outro carro nao pega a skin do Buggy")
	carro.trocar_modelo(); carro.trocar_modelo(); carro.trocar_modelo()
	await esperar(5)
	ver(carro.modelo == 0 and _textura(carro._visual).ends_with("carro_neon_roxo.png"), "voltando ao Buggy a skin continua")
	if foto:
		var p := Vector3(90, main.arena.altura(90, 150) + 0.15, 150)
		main._camera_livre = true
		carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)).rotated(Vector3.UP, 0.0), p)
		carro.velocity = Vector3.ZERO
		carro.velocidade = 0.0
		main.camera.global_position = p + Vector3(5.2, 3.6, 7.6)
		main.camera.look_at(p + Vector3(0, 0.9, 0))
		await _salvar("skin_partida")
	main.queue_free()
	await esperar(5)
	# garagem: aba SKINS
	Perfil.skins.clear()
	change_scene_to_file("res://menu.tscn")
	await esperar(10)
	var menu: Control = current_scene
	var t: Vector2 = menu.size
	var m: float = menu._margem()
	await clicar(Vector2(m + 75, t.y - 72))
	await esperar(10)
	ver(menu.tela == "garagem" and menu.aba == "carros", "garagem abre na aba CARROS")
	await clicar(Vector2(m + 59, 112.0 + 2 * 136 + 60)) # categoria SKINS
	await esperar(10)
	ver(menu.aba == "skins", "categoria SKINS abre a lista de skins")
	await _salvar("skin_garagem_aba")
	var livre: float = t.x - m - 314 - (m + 134)
	var n := 2
	var lw: float = minf(196.0, (livre - (n - 1) * 14) / n)
	var lx: float = (m + 134) + (livre - (n * lw + (n - 1) * 14)) * 0.5
	await clicar(Vector2(lx + 1 * (lw + 14) + lw * 0.5, t.y - 80)) # Neon Roxo
	await esperar(12)
	ver(Perfil.skin_de("carro") == "neon_roxo", "tocar no cartao equipa a skin")
	ver(_textura(menu._garagem) .ends_with("carro_neon_roxo.png"), "o carro do palco 3D troca para a skin")
	await _salvar("skin_garagem_neon")
	await clicar(Vector2(lx + lw * 0.5, t.y - 80)) # Padrao
	await esperar(12)
	ver(Perfil.skin_de("carro") == "padrao" and not _textura(menu._garagem).ends_with("carro_neon_roxo.png"), "voltar ao Padrao tira a skin")
	DirAccess.remove_absolute(Perfil.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas > 0 else 0)
