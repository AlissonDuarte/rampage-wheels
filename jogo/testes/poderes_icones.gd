## Folha de contato dos 18 icones de poder (precisa de janela; renderiza de verdade).
## Uso: godot --path jogo --resolution 1560x720 --script res://testes/poderes_icones.gd -- --foto
## Com --foto salva capturas/poderes_icones.png. Tambem confere que os 18 desenhos sao diferentes
## em brilho (sem contar a cor), o que garante o icone como apoio alem da cor para daltonicos.
extends SceneTree

class Folha extends Control:
	const P := preload("res://scripts/poderes.gd")
	const IDS := ["turbo", "fantasma", "em_chamas", "pulo", "municao_extra", "recarga_rapida", "tiro_forte", "granadas", "minas", "reparo",
		"escudo", "nitro_cheio", "reforco", "troca_lugar", "tiro_inversor", "baixa_gravidade", "iscas", "cortina_fumaca", "sobrecarga"]
	const COLUNAS := 10
	const LINHAS := 2
	var celula := Vector2.ZERO
	var raio := 44.0
	var catalogo: Array = [] # ids do catalogo (ou marca de faltando) para conferir a folha

	func _ready() -> void:
		celula = size / Vector2(COLUNAS, LINHAS)
		var do_catalogo := P.PODERES.keys()
		for id in IDS:
			if not do_catalogo.has(id):
				do_catalogo.append("__faltando_" + id)
		catalogo = do_catalogo

	func centro(i: int) -> Vector2:
		return Vector2((i % COLUNAS + 0.5) * celula.x, (i / COLUNAS + 0.5) * celula.y - 24.0)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("10151f"))
		var fonte := get_theme_default_font()
		for i in IDS.size():
			var id: String = IDS[i]
			var d: Dictionary = P.PODERES[id]
			var cor: Color = P.cor(str(d.categoria))
			var c := centro(i)
			draw_circle(c, raio, Color(cor, 0.2))
			draw_arc(c, raio, 0, TAU, 56, Color(cor, 0.95), 3.0, true)
			P.desenhar_icone(self, id, c, raio * 0.62, Color.WHITE)
			# nome, categoria e regra (duracao/usos/imediato)
			var nome: String = str(d.nome)
			var larg := fonte.get_string_size(nome, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
			draw_string(fonte, Vector2(c.x - larg * 0.5, c.y + raio + 30.0), nome, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
			var cat: String = str(d.categoria)
			var rotulo := str(P.CATEGORIAS[cat].nome)
			var l2 := fonte.get_string_size(rotulo, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			draw_string(fonte, Vector2(c.x - l2 * 0.5, c.y + raio + 50.0), rotulo, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, cor.lightened(0.2))
			var regra := "imediato"
			if float(d.duracao) > 0.0:
				regra = "%d s" % int(d.duracao)
			elif int(d.usos) > 0:
				regra = "%d uso%s" % [int(d.usos), "" if int(d.usos) == 1 else "s"]
			var l3 := fonte.get_string_size(regra, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			draw_string(fonte, Vector2(c.x - l3 * 0.5, c.y + raio + 68.0), regra, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.7))

var folha: Folha
var falhas := 0

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	root.size = Vector2i(1560, 720)
	folha = Folha.new()
	folha.size = Vector2(1560, 720)
	root.add_child(folha)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if "--foto" in OS.get_cmdline_user_args():
		var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
		DirAccess.make_dir_recursive_absolute(pasta)
		img.save_png(pasta.path_join("poderes_icones.png"))
	var esc := 1.0
	if img.get_height() != 720:
		esc = float(img.get_height()) / 720.0
	ver(folha.IDS.size() == 19 and folha.IDS.size() == folha.catalogo.size(), "19 poderes na folha (os mesmos do catalogo)")
	# Só o icone: pixels claros (brancos) dentro do selo. Compara as mascaras duas a duas.
	var mascaras: Array = []
	var tinta_ok := true
	for id in folha.IDS:
		var i: int = folha.IDS.find(id)
		var c: Vector2 = folha.centro(i) * esc
		var r: float = folha.raio * 0.62 * esc + 2.0
		var m := PackedByteArray()
		m.resize(int(r * 2.0) * int(r * 2.0))
		var n := 0
		for y in range(int(-r), int(r)):
			for x in range(int(-r), int(r)):
				var idx := (y + int(r)) * int(r * 2.0) + (x + int(r))
				var p := img.get_pixel(clampi(int(c.x) + x, 0, img.get_width() - 1), clampi(int(c.y) + y, 0, img.get_height() - 1))
				var claro: bool = x * x + y * y <= r * r and maxf(p.r, maxf(p.g, p.b)) > 0.72 and minf(p.r, minf(p.g, p.b)) > 0.62
				m[idx] = 1 if claro else 0
				if claro:
					n += 1
		if n < 25:
			tinta_ok = false
			print("  icone quase vazio: ", id, " pixels=", n)
		mascaras.append(m)
	ver(tinta_ok, "todos os 18 icones desenharam tinta branca visivel")
	var iguais := []
	for a in folha.IDS.size():
		for b in range(a + 1, folha.IDS.size()):
			var ma: PackedByteArray = mascaras[a]
			var mb: PackedByteArray = mascaras[b]
			var iguais_px := 0
			var total := 0
			for k in ma.size():
				if ma[k] != 0 or mb[k] != 0:
					total += 1
					if ma[k] == mb[k]:
						iguais_px += 1
			var semelhanca := float(iguais_px) / maxf(float(total), 1.0)
			if semelhanca > 0.88:
				iguais.append("%s~%s (%.2f)" % [folha.IDS[a], folha.IDS[b], semelhanca])
	ver(iguais.is_empty(), "nenhum par de icones se confunde em brilho (so a cor nao basta)" + (" " + str(iguais) if not iguais.is_empty() else ""))
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
