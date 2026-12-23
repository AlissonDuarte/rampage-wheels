## Esferas de poder (etapa 1): catalogo, coleta, respawn 25 s, um poder por vez, bots, HUD e botao.
## Uso: godot --headless --path jogo --script res://testes/poderes.gd
## Para a contagem de 25 s em segundos reais: --fixed-fps 60 (recomendado).
## Foto opcional da HUD de PC (precisa de janela): ... --script res://testes/poderes.gd -- --foto
extends SceneTree

const Poderes := preload("res://scripts/poderes.gd")
const PoderDoCarro := preload("res://scripts/poder_do_carro.gd")
const Tela := preload("res://scripts/tela.gd")
const ControlesToque := preload("res://scripts/controles_toque.gd")

# id: [categoria, duracao em s, usos]
const ESPERADO := {
	"turbo": ["azul", 6.0, 0], "fantasma": ["azul", 6.0, 0], "em_chamas": ["azul", 8.0, 0], "pulo": ["azul", 0.0, 1],
	"municao_extra": ["vermelho", 0.0, 0], "recarga_rapida": ["vermelho", 15.0, 0], "tiro_forte": ["vermelho", 15.0, 0], "granadas": ["vermelho", 0.0, 3], "minas": ["vermelho", 0.0, 5],
	"reparo": ["verde", 0.0, 0], "escudo": ["verde", 15.0, 0], "nitro_cheio": ["verde", 0.0, 0], "reforco": ["verde", 0.0, 0],
	"troca_lugar": ["roxo", 0.0, 1], "tiro_inversor": ["roxo", 6.0, 0], "baixa_gravidade": ["roxo", 10.0, 0], "iscas": ["roxo", 12.0, 0],
	"cortina_fumaca": ["dourado", 10.0, 0], "sobrecarga": ["dourado", 20.0, 0],
}

var falhas := 0
var foto := false
var main: Node3D
var carro: CharacterBody3D
var esf: Node
var painel: Control
var mira: Node

func _initialize() -> void:
	foto = "--foto" in OS.get_cmdline_user_args()
	root.size = Vector2i(1280, 720)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _fis(n: int) -> void:
	for i in n:
		await physics_frame

func _seg(s: float) -> void:
	await _fis(roundi(s * float(Engine.physics_ticks_per_second)))

func _processar(n := 2) -> void:
	for i in n:
		await process_frame

func _foto(nome: String) -> void:
	if not foto or DisplayServer.get_name() == "headless":
		return
	await _processar(2)
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

func _no_orbita(c: CharacterBody3D, orb: Dictionary) -> void:
	var no: Node3D = orb.no
	c.global_position = no.global_position - Vector3(0, c.MODELOS[c.modelo].raio_corpo, 0)
	c.velocity = Vector3.ZERO
	c.velocidade = 0.0
	c._zerar_fisica()

func _base() -> void:
	carro.global_transform = main.arena.pontos_de_partida()[0]
	carro.velocity = Vector3.ZERO
	carro.velocidade = 0.0
	carro._zerar_fisica()

func _dist_ret(p: Vector2, r: Rect2) -> float:
	return p.distance_to(Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y)))

func _borda(tam: Vector2, p: Vector2) -> float:
	return minf(minf(p.x, tam.x - p.x), minf(p.y, tam.y - p.y))

# ---------------------------------------------------------------- catalogo e estado (sem cena)

func _testar_catalogo() -> void:
	ver(Poderes.PODERES.size() == 19, "catalogo tem os 19 poderes da lista")
	var certo := true
	for id in ESPERADO:
		var e: Array = ESPERADO[id]
		var d: Dictionary = Poderes.PODERES.get(id, {})
		if d.is_empty() or d.categoria != e[0] or not is_equal_approx(float(d.duracao), float(e[1])) or int(d.usos) != int(e[2]):
			certo = false
			print("  divergencia em ", id)
	ver(certo, "categoria, duracao e usos de cada poder conferem com a lista")
	ver(Poderes.poderes_da("azul").size() == 4 and Poderes.poderes_da("vermelho").size() == 5 and Poderes.poderes_da("verde").size() == 4 and Poderes.poderes_da("roxo").size() == 4 and Poderes.poderes_da("dourado").size() == 2, "4 azuis, 5 vermelhos, 4 verdes, 4 roxos e 2 dourados")
	ver(Poderes.cor("azul").is_equal_approx(Color("2fa8ff")) and Poderes.cor("vermelho").is_equal_approx(Color("ff4a3d")) and Poderes.cor("verde").is_equal_approx(Color("3ee07a")) and Poderes.cor("roxo").is_equal_approx(Color("b45cff")) and Poderes.cor("dourado").is_equal_approx(Color("ffc21f")), "cores das categorias iguais as das esferas da arena")
	ver(is_equal_approx(float(Poderes.PODERES.tiro_forte.bonus_dano), 0.40) and is_equal_approx(float(Poderes.PODERES.reparo.cura), 0.40) and is_equal_approx(float(Poderes.PODERES.escudo.absorcao), 80.0) and is_equal_approx(float(Poderes.PODERES.reforco.vida_extra), 0.25) and bool(Poderes.PODERES.reforco.ate_morrer), "numeros dos efeitos guardados nos dados (40%, 80, 25%)")
	ver(is_equal_approx(float(Poderes.PODERES.tiro_inversor.inverte), 6.0) and Poderes.quem_aciona("tiro_inversor") == "atirador" and bool(Poderes.PODERES.cortina_fumaca.get("oculta", false)) and is_equal_approx(float(Poderes.PODERES.cortina_fumaca.duracao), 10.0), "Tiro inversor (6 s, do atirador) e Cortina de fumaça (10 s, oculta o carro) nos dados")
	ver(not Poderes.PODERES.has("ima") and not Poderes.PODERES.has("carro_gigante"), "poderes antigos (Ima, Carro gigante) nao existem mais")
	var icones := {}
	var sem_icone := []
	var dono_ruim := []
	for id in Poderes.PODERES:
		var d: Dictionary = Poderes.PODERES[id]
		icones[str(d.get("icone", ""))] = true
		if str(d.get("icone", "")) == "" or str(d.get("icone", "")) != id:
			sem_icone.append(id)
		if not str(d.get("quem", "")) in ["motorista", "atirador"]:
			dono_ruim.append(id)
	ver(sem_icone.is_empty(), "cada poder tem nome de icone proprio")
	ver(icones.size() == 19, "19 icones diferentes (alem da cor) para daltonismo")
	ver(dono_ruim.is_empty(), "todo poder diz quem aciona no duo (motorista ou atirador)")
	ver(Poderes.quem_aciona("turbo") == "motorista" and Poderes.quem_aciona("tiro_forte") == "atirador" and Poderes.quem_aciona("granadas") == "atirador" and Poderes.quem_aciona("baixa_gravidade") == "motorista", "poderes de ataque no atirador e de movimento no motorista")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var sorteio_ok := true
	for cat in Poderes.CATEGORIAS:
		var vistos := {}
		for i in 200:
			var s := Poderes.sortear(cat, rng)
			if not Poderes.poderes_da(cat).has(s):
				sorteio_ok = false
			vistos[s] = true
		if vistos.size() != Poderes.poderes_da(cat).size():
			sorteio_ok = false
	ver(sorteio_ok, "sorteio so devolve poderes da categoria e todos podem sair")
	ver(Poderes.sortear("inexistente", rng) == "", "categoria invalida nao sorteia nada")

func _testar_estado() -> void:
	var p := PoderDoCarro.new()
	ver(p.vazio() and not p.usar() and not p.guardar("") and not p.guardar("nao_existe"), "poder vazio nao aciona e id invalido nao entra")
	ver(p.guardar("turbo") and not p.guardar("granadas") and p.id == "turbo", "um poder por vez: guardar outro e recusado")
	ver(p.nome() == "Turbo" and p.categoria() == "azul" and p.icone() == "turbo" and p.quem() == "motorista", "dados do poder guardado acessiveis")
	ver(not p.usar("atirador") and p.id == "turbo" and p.ativacoes == 0, "duo: atirador nao aciona poder de motorista")
	ver(p.usar("motorista") and p.ativo and is_equal_approx(p.restante, 6.0) and p.ativacoes == 1 and p.ultimo_acionado == "turbo", "duo: motorista aciona o Turbo e ele comeca com 6 s")
	ver(not p.usar() and p.ativacoes == 1, "nao reativa enquanto o efeito esta ativo")
	p.atualizar(5.9)
	ver(p.ativo and is_equal_approx(p.restante, 0.1), "tempo restante diminui")
	p.atualizar(0.11)
	ver(not p.ativo and p.vazio() and p.ultimo_motivo == "expirou" and p.usos == 0 and p.duracao_total == 0.0, "ao acabar o tempo o poder some")
	var q := PoderDoCarro.new()
	q.guardar("tiro_forte")
	ver(not q.usar("motorista") and q.usar("atirador") and q.ativo and is_equal_approx(q.restante, 15.0), "duo: Tiro aprimorado e do atirador")
	# Todos os 18: temporarios contam e expiram; usos gastam e somem; imediatos registram e saem.
	for id in Poderes.PODERES:
		var d: Dictionary = Poderes.PODERES[id]
		var dur := float(d.get("armado", d.duracao)) # o Tiro inversor fica armado ate 10 s
		var quantos := int(d.usos)
		var c := PoderDoCarro.new()
		if not c.guardar(id):
			ver(false, "guardar " + id)
			continue
		if dur > 0.0:
			var ok: bool = c.usar() and c.ativo and is_equal_approx(c.restante, dur) and is_equal_approx(c.duracao_total, dur)
			c.atualizar(dur - 0.001)
			ok = ok and c.ativo and c.id == id
			c.atualizar(0.002)
			ok = ok and not c.ativo and c.vazio() and c.ultimo_motivo == "expirou" and not c.usar()
			ver(ok, "%s: dura %.0f s, HUD acompanha e depois some" % [d.nome, dur])
		elif quantos > 0:
			var ok2: bool = c.usar() and c.ativacoes == 1 and not c.ativo
			if quantos > 1:
				ok2 = ok2 and c.id == id and c.usos == quantos - 1
			else:
				ok2 = ok2 and c.vazio() and c.usos == 0 and not c.usar()
			for k in quantos - 1:
				ok2 = ok2 and c.usar()
			ok2 = ok2 and c.vazio() and c.usos == 0 and c.ativacoes == quantos and not c.usar()
			ver(ok2, "%s: gasta %d uso(s) e some no ultimo" % [d.nome, quantos])
		else:
			var ok3: bool = c.usar() and c.vazio() and c.ativacoes == 1 and c.ultimo_acionado == id and not c.ativo and c.restante == 0.0 and not c.usar()
			ver(ok3, "%s: imediato, registra o acionamento e sai" % d.nome)
	var k1 := PoderDoCarro.new()
	k1.guardar("escudo")
	k1.usar()
	k1.atualizar(3.0)
	k1.cancelar()
	ver(k1.vazio() and not k1.ativo and k1.restante == 0.0 and k1.ultimo_motivo == "morreu" and k1.cancelamentos == 1, "cancelar na morte limpa poder ativo e tempo restante")
	k1.cancelar()
	ver(k1.cancelamentos == 1, "cancelar de novo nao conta outra morte")
	# reserva: so durante o efeito ativo, uma so, e sobe sozinha
	var z := PoderDoCarro.new()
	ver(z.pode_guardar() and z.guardar("turbo") and not z.pode_guardar() and not z.guardar("escudo") and z.reserva == "", "reserva: com poder guardado sem usar, nao colhe outro")
	z.usar()
	ver(z.pode_guardar() and z.guardar("escudo") and z.id == "turbo" and z.ativo and z.reserva == "escudo" and is_equal_approx(z.restante, 6.0), "reserva: com efeito ativo colhe +1 sem mexer no efeito atual")
	ver(not z.pode_guardar() and not z.guardar("iscas") and z.reserva == "escudo", "reserva: ativo + reserva cheia recusa")
	z.atualizar(6.01)
	ver(z.id == "escudo" and z.reserva == "" and not z.ativo and z.restante == 0.0 and is_equal_approx(z.duracao_total, 15.0) and z.ultimo_motivo == "expirou", "reserva: expirou, a reserva sobe pronta para usar")
	ver(z.usar() and z.guardar("granadas"), "reserva: o segundo efeito e acionado e abre vaga de novo")
	z.quebrar()
	ver(z.id == "granadas" and z.usos == int(Poderes.PODERES.granadas.usos) and not z.ativo and z.ultimo_motivo == "quebrou", "reserva: escudo quebrado sobe a reserva com os usos certos")
	z.limpar()
	z.guardar("tiro_inversor")
	z.usar()
	z.guardar("tiro_inversor")
	ver(z.consumir_armado("tiro_inversor") and z.id == "tiro_inversor" and not z.ativo and not z.consumir_armado("tiro_inversor"), "reserva: acerto armado sobe a reserva, sem gastar a do mesmo tipo")
	z.usar()
	z.guardar("pulo")
	z.cancelar()
	ver(z.vazio() and z.reserva == "" and z.ultimo_motivo == "morreu", "reserva: morrer perde o ativo e a reserva")
	z.guardar("turbo")
	z.usar()
	z.guardar("escudo")
	z.limpar()
	ver(z.vazio() and z.reserva == "", "reserva: renascer ou trocar de carro limpa tudo")

# ---------------------------------------------------------------- cena

func _rodar() -> void:
	_testar_catalogo()
	_testar_estado()
	await _processar(1)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _processar(3)
	await _fis(5)
	carro = main.carro
	esf = main.esferas_poder
	painel = main.find_child("Painel", true, false)
	mira = main.mira
	for a in main.combate.inimigos:
		a._espera = 1e9 # alvos de treino nao atiram durante o teste
	ver(esf != null and painel != null and carro.get("poder") != null, "esferas_poder, painel e poder do carro montados na partida")

	# ---- as 25 esferas existentes viraram coletaveis
	var contagem := {}
	var todas := true
	for orb in esf.esferas:
		contagem[orb.categoria] = int(contagem.get(orb.categoria, 0)) + 1
		var no: Node3D = orb.no
		if not is_instance_valid(no) or not no.visible or not orb.ativa or not (orb.cor as Color).is_equal_approx(Poderes.cor(orb.categoria)):
			todas = false
		if absf(no.position.x - orb.base.x) > 0.001 or absf(no.position.z - orb.base.z) > 0.001:
			todas = false
	ver(esf.esferas.size() == 25 and esf.ativas() == 25, "25 esferas registradas, todas ativas e visiveis (sem particulas novas)")
	ver(int(contagem.get("azul", 0)) == 5 and int(contagem.get("vermelho", 0)) == 8 and int(contagem.get("verde", 0)) == 6 and int(contagem.get("roxo", 0)) == 5 and int(contagem.get("dourado", 0)) == 1, "24 coloridas (5 azuis, 8 vermelhas, 6 verdes, 5 roxas) + 1 dourada")
	ver(todas, "cada esfera comeca na cor da categoria e no lugar")
	var dourada: Dictionary = esf.esferas[24]
	ver(dourada.categoria == "dourado" and is_equal_approx(dourada.base.y, main.arena.ALTURA_MESA + 3.2) and is_equal_approx(float(dourada.raio), 1.5), "dourada e a do topo da montanha (raio 1,5 m)")

	# ---- coleta pelo jogador (esfera 0 = azul)
	var o0: Dictionary = esf.esferas[0]
	_no_orbita(carro, o0)
	await _fis(2)
	var azuis: Array = Poderes.poderes_da("azul")
	ver(not o0.ativa and not (o0.no as Node3D).visible, "jogador encosta na esfera azul e ela some")
	ver(not carro.poder.vazio() and azuis.has(carro.poder.id), "jogador guarda um poder azul (%s)" % carro.poder.id)
	var guardado: String = carro.poder.id
	ver(esf.coletas == 1 and esf.ultima_coleta.get("carro") == carro and esf.ultima_coleta.get("poder") == guardado and esf.ultima_coleta.get("categoria") == "azul", "coleta do jogador registrada com carro, esfera e poder")
	ver(not carro.poder.ativo and o0.resta > 24.5 and o0.resta <= 25.001, "respawn da esfera comecou na contagem de 25 s")
	var retrato0: Dictionary = painel.retrato_poder()
	ver(retrato0.id == guardado and retrato0.nome == Poderes.PODERES[guardado].nome and retrato0.icone == Poderes.PODERES[guardado].icone and not retrato0.ativo, "HUD mostra nome, icone e categoria do poder guardado")

	# ---- respawn em 25 s no mesmo lugar
	_base()
	await _fis(2)
	await _seg(24.3)
	ver(not o0.ativa and not (o0.no as Node3D).visible, "depois de 24,3 s a esfera ainda nao voltou")
	await _seg(0.8)
	var no0: Node3D = o0.no
	ver(o0.ativa and no0.visible and o0.resta == 0.0, "passados 25 s a esfera volta, ativa e visivel")
	ver(absf(no0.position.x - o0.base.x) < 0.001 and absf(no0.position.z - o0.base.z) < 0.001 and absf(no0.position.y - o0.base.y) <= 0.5, "a esfera volta no mesmo lugar")
	ver(esf.ativas() == 25, "as 25 esferas ativas de novo")

	# ---- um poder por vez: com poder guardado, ignora a outra esfera e registra
	var o1: Dictionary = esf.esferas[1] # vermelha
	var ig0: int = esf.ignorados
	_no_orbita(carro, o1)
	await _fis(2)
	ver(o1.ativa and (o1.no as Node3D).visible, "com poder guardado, a esfera vermelha nao some")
	ver(carro.poder.id == guardado and esf.coletas == 1, "o poder guardado continua o mesmo")
	ver(esf.ignorados == ig0 + 1 and esf.ultimo_ignorado.get("carro") == carro and esf.ultimo_ignorado.get("poder") == guardado and esf.ultimo_ignorado.get("categoria") == "vermelho", "escolha de ignorar registrada (contador e ultimo_ignorado)")
	await _fis(4)
	ver(esf.ignorados == ig0 + 1, "ignorar conta uma vez por contato, nao quadro a quadro")
	_base()
	await _fis(2)

	# ---- HUD: nome, icone, cor, usos e tipo dos 18 poderes
	var todos_hud := true
	for id in Poderes.PODERES:
		var d: Dictionary = Poderes.PODERES[id]
		carro.poder.limpar()
		carro.poder.guardar(id)
		var rr: Dictionary = painel.retrato_poder()
		if rr.id != id or rr.nome != d.nome or rr.icone != d.icone or not (rr.cor as Color).is_equal_approx(Poderes.cor(d.categoria)):
			todos_hud = false
		if int(d.usos) > 0 and rr.usos != int(d.usos):
			todos_hud = false
		if bool(d.get("imediato", false)) != bool(rr.imediato):
			todos_hud = false
	ver(todos_hud, "HUD recebe nome, icone, cor, usos e tipo de todos os 18 poderes")
	ver(not painel.retrato_poder().imediato and painel.retrato_poder().usos == 0 and is_equal_approx(float(painel.retrato_poder().duracao), 20.0), "ultimo conferido (Sobrecarga) e temporario de 20 s")

	# ---- tecla Q (PC) usa o poder guardado: Turbo, 6 s contando na HUD
	carro.poder.limpar()
	carro.poder.guardar("turbo")
	await _fis(1)
	var tem_q := false
	for ev in InputMap.action_get_events("poder"):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_Q:
			tem_q = true
	ver(tem_q, "tecla Q registrada na acao poder")
	Input.action_press("poder")
	await _fis(2)
	Input.action_release("poder")
	ver(carro.poder.ultimo_acionado == "turbo" and carro.poder.ativacoes == 1 and carro.poder.ativo, "Q aciona o Turbo guardado")
	ver(carro.poder.restante > 5.9 and carro.poder.restante <= 6.0, "Turbo comeca a contar de 6 s (%.2f s)" % carro.poder.restante)
	var ativo_hud: Dictionary = painel.retrato_poder()
	ver(ativo_hud.ativo and ativo_hud.id == "turbo" and float(ativo_hud.restante) > 5.8 and float(ativo_hud.restante) <= 6.0 and is_equal_approx(float(ativo_hud.duracao), 6.0), "HUD mostra Turbo ativo e tempo restante")
	await _foto("poder_hud_pc")
	await _seg(1.0)
	ver(carro.poder.ativo and carro.poder.restante > 4.8 and carro.poder.restante < 5.1 and float(painel.retrato_poder().restante) < 5.1, "tempo restante corre na HUD (%.2f s)" % carro.poder.restante)
	var antes_gasto: float = carro.poder.restante
	Input.action_press("poder")
	await _fis(2)
	Input.action_release("poder")
	ver(carro.poder.ativacoes == 1 and carro.poder.restante < antes_gasto and carro.poder.restante > antes_gasto - 0.1, "apertar de novo durante o efeito nao reinicia nem gasta")
	await _seg(5.1)
	ver(not carro.poder.ativo and carro.poder.vazio() and carro.poder.ultimo_motivo == "expirou", "aos 6 s o Turbo acaba e sai")
	ver(painel.retrato_poder().id == "" and not painel.retrato_poder().ativo, "HUD volta a sem poder")
	Input.action_press("poder")
	await _fis(2)
	Input.action_release("poder")
	ver(carro.poder.ativacoes == 1 and carro.poder.ultimo_acionado == "turbo", "Q sem poder nao registra acionamento")

	# ---- reserva: anda ate outra esfera com o efeito ativo, e a HUD mostra o mini-slot
	carro.poder.limpar()
	esf = main.esferas_poder
	var orb_r: Dictionary = {}
	for o in esf.esferas:
		if o.ativa:
			orb_r = o
	carro.poder.guardar("turbo")
	_no_orbita(carro, orb_r)
	await _fis(2)
	ver(orb_r.ativa and carro.poder.reserva == "", "esfera e ignorada com poder guardado sem usar")
	carro.poder.usar()
	await _fis(3)
	ver(not orb_r.ativa and carro.poder.id == "turbo" and carro.poder.ativo and Poderes.PODERES.has(carro.poder.reserva), "com o Turbo ativo, a mesma esfera vai para a reserva (%s)" % carro.poder.reserva)
	ver(painel.retrato_poder().reserva == carro.poder.reserva, "HUD recebe a reserva")
	var rr_pc: Rect2 = painel.rect_reserva()
	ver(not rr_pc.intersects(painel.rect_poder()) and Rect2(0, 0, 1280, 720).encloses(rr_pc), "mini-slot PROXIMO ao lado do poder no PC (%s)" % str(rr_pc))
	await _fis(30)
	await _foto("poder_reserva_pc")
	var esperada: String = carro.poder.reserva
	await _seg(6.0)
	ver(carro.poder.id == esperada and not carro.poder.ativo and carro.poder.reserva == "", "acabou o Turbo: a reserva sobe sozinha no jogo")
	carro.poder.limpar()

	# ---- cancelamento ao morrer
	ver(carro.poder.guardar("escudo") and carro.poder.usar(), "Escudo guardado e acionado")
	await _fis(2)
	ver(carro.poder.ativo and carro.poder.restante > 14.8 and carro.poder.restante < 15.0, "Escudo ativo contando de 15 s (%.2f s)" % carro.poder.restante)
	carro.receber(99999.0)
	ver(carro.morto, "carro destruido")
	ver(carro.poder.vazio() and not carro.poder.ativo and carro.poder.restante == 0.0 and carro.poder.cancelamentos == 1 and carro.poder.ultimo_motivo == "morreu", "morrer cancela o poder ativo e o perde")
	ver(painel.retrato_poder().id == "", "HUD fica sem poder depois de morrer")
	var o2: Dictionary = esf.esferas[2] # verde
	_no_orbita(carro, o2)
	await _fis(4)
	ver(o2.ativa and (o2.no as Node3D).visible and carro.poder.vazio(), "carro destruido nao coleta esfera")
	carro._renascer()
	await _fis(3)
	ver(not carro.morto and carro.poder.vazio(), "renasce sem poder")
	ver(carro.poder.guardar("granadas") and not carro.poder.ativo, "Granadas guardadas sem usar")
	carro.receber(99999.0)
	ver(carro.poder.vazio() and carro.poder.cancelamentos == 2 and not carro.poder.ativo, "morrer com poder guardado (sem usar) tambem perde")
	carro._renascer()
	await _fis(3)

	# ---- bot coleta e tambem respeita um poder por vez
	var bots: Node = main.get_node("Bots")
	bots.mudar("facil")
	await _fis(8)
	ver(main.combate.inimigos.size() == 4, "quatro bots na arena")
	var bot: CharacterBody3D = main.combate.inimigos[0]
	ver(bot.get("poder") != null and bot.poder.vazio(), "bot comeca sem poder")
	_base()
	await _fis(2)
	var o3: Dictionary = esf.esferas[3] # roxa
	_no_orbita(bot, o3)
	await _fis(3)
	ver(not o3.ativa and not (o3.no as Node3D).visible, "bot que passa perto coleta a esfera roxa")
	ver(Poderes.poderes_da("roxo").has(bot.poder.id), "bot guarda um poder roxo (%s)" % bot.poder.id)
	ver(esf.ultima_coleta.get("carro") == bot and esf.ultima_coleta.get("poder") == bot.poder.id, "coleta do bot registrada")
	ver(esf.coletas == 3, "tres coletas no total: duas do jogador (uma na reserva) e uma do bot")
	var guardado_bot: String = bot.poder.id
	var ig1: int = esf.ignorados
	var o4: Dictionary = esf.esferas[4] # azul
	_no_orbita(bot, o4)
	await _fis(3)
	ver(o4.ativa and bot.poder.id == guardado_bot and esf.ignorados == ig1 + 1, "bot com poder ignora a outra esfera e mantem a sua")

	# ---- inversao de controles ja preparada para o Tiro inversor (etapa 2; ainda nao ligada a poder)
	_base()
	await _fis(2)
	carro.inverter_controles(6.0)
	ver(carro.controles_invertidos() and carro.acao_efetiva("acelerar") == "frear" and carro.acao_efetiva("frear") == "acelerar" and carro.acao_efetiva("esquerda") == "direita" and carro.acao_efetiva("direita") == "esquerda", "Tiro inversor: acelerar<->frear e esquerda<->direita invertidos na leitura")
	Input.action_press("frear", 0.75)
	Input.action_press("esquerda", 0.8)
	ver(carro._forca("acelerar") > 0.74 and carro._forca("frear") == 0.0 and carro._forca("direita") > 0.79 and carro._forca("esquerda") == 0.0, "jogador local (PC/celular): frear acelera e esquerda vira para a direita")
	Input.action_release("frear")
	Input.action_release("esquerda")
	Input.action_press("atirar", 1.0)
	Input.action_press("derrapar", 1.0)
	ver(carro._segura("atirar") and carro._segura("derrapar") and not carro._segura("acelerar") and not carro._segura("frear"), "atirar e derrapar nao invertem")
	Input.action_release("atirar")
	Input.action_release("derrapar")
	var bot_piloto: Node = bot.piloto
	bot_piloto._botoes.clear()
	bot_piloto._botoes["acelerar"] = 1.0
	bot_piloto._botoes["esquerda"] = 0.6
	bot.inverter_controles(6.0)
	ver(is_equal_approx(bot._forca("frear"), 1.0) and is_equal_approx(bot._forca("direita"), 0.6) and bot._forca("acelerar") == 0.0 and bot._forca("esquerda") == 0.0, "bot: as acoes que ele aperta tambem chegam invertidas")
	bot.inverter_controles(0.0)
	carro.inverter_controles(0.05)
	await _fis(5)
	ver(not carro.controles_invertidos() and carro.acao_efetiva("acelerar") == "acelerar" and carro.acao_efetiva("esquerda") == "esquerda", "terminado o tempo, os controles voltam ao normal")

	# ---- HUD de PC (1280x720): painel de poder nao sobrepoe nada
	await _fis(3)
	Tela.forcar_toque = false
	root.size = Vector2i(1280, 720)
	await _processar(3)
	ver(painel.size.x == 1280.0 and painel.size.y == 720.0, "HUD de PC em 1280x720 (%.0f x %.0f)" % [painel.size.x, painel.size.y])
	var rp: Rect2 = painel.rect_poder()
	ver(Rect2(0, 0, 1280, 720).encloses(rp), "painel de poder dentro da tela no PC (%s)" % str(rp))
	var minimapa: Control = main.find_child("Minimapa", true, false)
	var rm := Rect2(minimapa.position, minimapa.size)
	var meio := 640.0
	var h := 720.0
	var areas_pc := [Vector2(meio, h - 104.0 * 0.74 - 38.0), Vector2(meio - 110.0, h - 176.0 + 61.0), Vector2(meio + 92.0, h - 176.0 + 61.0), Vector2(meio, h - 16.0)]
	var raios_pc := [80.0, 20.0, 20.0, 116.0]
	var encosta := rp.intersects(rm)
	for i in areas_pc.size():
		if _dist_ret(areas_pc[i], rp) <= float(raios_pc[i]):
			encosta = true
	ver(not encosta, "painel de poder nao encosta no velocimetro, vida, pente, nitro nem minimapa")
	var aviso: Control = main.get_node("Bots")._aviso
	ver(aviso.size.y <= 0.0 or not rp.intersects(Rect2(aviso.position, aviso.size)), "painel de poder fica abaixo do aviso dos bots")
	var fonte: Font = painel.get_theme_default_font()
	if fonte == null:
		fonte = ThemeDB.fallback_font
	var x_txt := rp.position.x + 38.0 + 25.0 + 12.0
	var largura_txt := rp.end.x - 12.0 - x_txt
	var cabe := true
	for id in Poderes.PODERES:
		if fonte.get_string_size(str(Poderes.PODERES[id].nome), HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x > largura_txt:
			cabe = false
			print("  nome largo demais no PC: ", Poderes.PODERES[id].nome)
	ver(cabe, "todos os nomes cabem no painel do PC (%.0f px)" % largura_txt)

	# ---- HUD e botoes do celular (1560x720, formato iPhone deitado)
	Tela.forcar_toque = true
	root.size = Vector2i(1560, 720)
	await _processar(3)
	ver(painel.size.x == 1560.0 and painel.size.y == 720.0, "HUD de celular em 1560x720 (%.0f x %.0f)" % [painel.size.x, painel.size.y])
	mira.ativa = true # confere tambem o botao TRAVAR visivel
	var camada := CanvasLayer.new()
	main.add_child(camada)
	var ct: Control = ControlesToque.new()
	ct.mira = mira
	ct.carro = carro
	ct.pausa = main
	camada.add_child(ct)
	await _processar(3)
	ver(ct.size.x == 1560.0 and ct.size.y == 720.0, "controles de toque ocupam a tela 1560x720 (%.0f x %.0f)" % [ct.size.x, ct.size.y])
	carro.poder.limpar()
	ver(not ct.visivel("poder") and not painel.poder_visivel(), "sem poder, botao PODER e painel ficam ocultos no celular")
	carro.poder.guardar("recarga_rapida")
	var visiveis: Array = []
	var todos_botoes := true
	for nome in ct.BOTOES:
		if not ct.visivel(nome):
			continue
		visiveis.append(nome)
		var c0: Vector2 = ct.centro(nome)
		var r0: float = float(ct.BOTOES[nome][0])
		if not Rect2(Vector2.ZERO, ct.size).has_point(c0) or _borda(ct.size, c0) < r0 or ct.peca_em(c0) != nome:
			todos_botoes = false
			print("  botao com problema: ", nome)
	ver(todos_botoes and visiveis.has("poder") and visiveis.has("mirar") and visiveis.has("pausa"), "todos os botoes de toque (incluindo PODER) na tela, dentro da borda e sem sobreposicao")
	var pares_ok := true
	for i in visiveis.size():
		for j in range(i + 1, visiveis.size()):
			var a: String = visiveis[i]
			var b: String = visiveis[j]
			var dist: float = ct.centro(a).distance_to(ct.centro(b))
			if dist <= float(ct.BOTOES[a][0]) + float(ct.BOTOES[b][0]) + 20.0:
				pares_ok = false
				print("  botoes encostados: ", a, " x ", b, " dist ", dist)
	ver(pares_ok, "nenhum par de botoes de toque encosta (folga maior que 20 px)")
	var rp_m: Rect2 = painel.rect_poder()
	ver(Rect2(0, 0, 1560, 720).encloses(rp_m), "painel de poder dentro da tela do celular (%s)" % str(rp_m))
	var r_vida := Rect2(780.0 - 190.0, 18.0, 380.0, 26.0).grow(4.0)
	var r_pausa := Rect2(ct.centro("pausa") - Vector2(34.0, 34.0), Vector2(68.0, 68.0))
	ver(not rp_m.intersects(r_vida), "painel de poder nao encosta na barra de vida do celular")
	ver(not rp_m.intersects(r_pausa.grow(6.0)), "painel de poder nao encosta no botao de pausa")
	ver(not rp_m.intersects(Rect2(minimapa.position, minimapa.size)), "painel de poder nao encosta no minimapa do celular")
	var encosta_botao := false
	for nome in visiveis:
		if _dist_ret(ct.centro(nome), rp_m) <= float(ct.BOTOES[nome][0]) + 8.0:
			encosta_botao = true
	ver(not encosta_botao, "painel de poder nao encosta em nenhum botao de toque")
	ver(_dist_ret(ct.repouso(), rp_m) > ct.RAIO_BASE + 8.0, "painel de poder longe do analogico")
	# reserva no celular: o mini-slot cabe entre o poder e a barra de vida, e os nomes ainda cabem no painel encolhido
	carro.poder.usar()
	carro.poder.guardar("escudo")
	await _processar(2)
	await _foto("poder_reserva_celular")
	var rr_m: Rect2 = painel.rect_reserva()
	ver(not rr_m.intersects(r_vida) and not rr_m.intersects(Rect2(minimapa.position, minimapa.size)) and not rr_m.intersects(r_pausa) and _dist_ret(ct.repouso(), rr_m) > ct.RAIO_BASE + 8.0, "mini-slot PROXIMO livre da vida, da pausa, do minimapa e do analogico (%s)" % str(rr_m))
	var larg_res := rr_m.position.x - 6.0 - 12.0 - (rp_m.position.x + 64.0)
	for id in Poderes.PODERES:
		if fonte.get_string_size(str(Poderes.PODERES[id].nome), HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x > larg_res:
			ver(false, "nome cabe no painel encolhido: " + str(Poderes.PODERES[id].nome))
	var xm := rp_m.position.x + 34.0 + 21.0 + 9.0
	var largura_m := rp_m.end.x - 12.0 - xm
	var cabe_m := true
	for id in Poderes.PODERES:
		if fonte.get_string_size(str(Poderes.PODERES[id].nome), HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x > largura_m:
			cabe_m = false
			print("  nome largo demais no celular: ", Poderes.PODERES[id].nome)
	ver(cabe_m, "todos os nomes cabem no painel do celular (%.0f px)" % largura_m)
	# botao PODER do celular aciona o poder guardado e a HUD mostra o tempo
	carro.poder.limpar()
	carro.poder.guardar("recarga_rapida")
	ct._apertar(20, ct.centro("poder"), true)
	ct._apertar(20, ct.centro("poder"), false)
	ver(carro.poder.ultimo_acionado == "recarga_rapida" and carro.poder.ativo and carro.poder.restante > 14.9, "botao PODER do celular aciona o poder guardado")
	ver(painel.retrato_poder().ativo and painel.retrato_poder().id == "recarga_rapida" and float(painel.retrato_poder().restante) > 14.9, "HUD do celular mostra o poder ativo e o tempo restante")
	await _fis(30)
	ver(carro.poder.ativo and carro.poder.restante < 14.6 and float(painel.retrato_poder().restante) < 14.6, "tempo do poder corre na HUD do celular (%.2f s)" % carro.poder.restante)
	carro.poder.limpar()
	camada.queue_free()
	mira.ativa = false
	Tela.forcar_toque = false
	root.size = Vector2i(1280, 720)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
