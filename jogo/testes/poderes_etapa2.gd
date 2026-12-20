## Efeitos reais dos poderes (etapa 2). godot --headless --fixed-fps 60 --path jogo --script res://testes/poderes_etapa2.gd
extends SceneTree

const Poderes := preload("res://scripts/poderes.gd")
const Carro := preload("res://scripts/carro.gd")
const Bot := preload("res://scripts/bot.gd")

var falhas := 0
var main: Node3D
var carro: CharacterBody3D
var rival: CharacterBody3D
var combate: Node3D

func _initialize() -> void:
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _fis(n: int) -> void:
	for i in n:
		await physics_frame

func _seg(s: float) -> void:
	await _fis(roundi(s * 60.0))

## Zera o jogador e poe o rival a tantos metros a frente, sem poder e com vida de sobra.
func _base(metros := 20.0) -> void:
	for c in [carro, rival]:
		c.poder.limpar()
		c.vida_max = c.MODELOS[c.modelo].vida
		c.vida = c.vida_max
		c.velocity = Vector3.ZERO
	carro.transform = main.arena.pontos_de_partida()[0]
	rival.global_transform = carro.global_transform.translated_local(Vector3(0, 0, -metros))
	rival.piloto.set_physics_process(false)

func _usar(id: String, quem: Node3D = null) -> void:
	var c: Node3D = quem if quem else carro
	c.poder.guardar(id)
	c.usar_poder()

func _rodar() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await _fis(10)
	carro = main.carro
	combate = main.combate
	combate.remover_alvos()
	rival = Carro.new()
	rival.arena = main.arena
	rival.combate = combate
	rival.piloto = Bot.new()
	rival.piloto.carro = rival
	rival.piloto.combate = combate
	rival.piloto.nivel = "facil"
	rival.modelo = 2
	combate.add_child(rival)
	rival.add_child(rival.piloto)
	combate.inimigos.append(rival)
	var ef: Node = main.get_node("EfeitosPoder")
	await _fis(5)

	# ---- sons: todos os arquivos existem e o uso de um poder toca o seu
	for nome in ["turbo", "pulo", "em_chamas", "fantasma", "municao_extra", "recarga_rapida", "tiro_forte", "granadas", "reparo", "escudo", "nitro_cheio", "reforco",
			"troca_lugar", "tiro_inversor", "baixa_gravidade", "iscas", "cortina_fumaca", "sobrecarga", "escudo_absorve", "escudo_quebra", "ignorada",
			"coleta_azul", "coleta_vermelho", "coleta_verde", "coleta_roxo", "coleta_dourado"]:
		if not ResourceLoader.exists("res://sons/poder_%s.wav" % nome):
			ver(false, "falta o som poder_%s.wav" % nome)
	_base()
	_usar("turbo")
	await _fis(2)
	var tocando := combate.find_children("*", "AudioStreamPlayer3D", false, false).filter(func(p): return p.stream != null and p.stream.resource_path.ends_with("poder_turbo.wav") and p.playing)
	ver(tocando.size() == 1, "usar um poder toca o som dele")
	await _seg(7.0)

	# ---- Tiro aprimorado: +40% de dano e +35% de alcance
	_base()
	rival.piloto.set_physics_process(false)
	var v0: float = rival.vida
	combate.causar(rival, 10.0, carro)
	ver(is_equal_approx(v0 - rival.vida, 10.0), "sem poder o dano e o normal")
	ver(is_equal_approx(Poderes.fator_alcance(carro), 1.0), "sem poder o alcance e 1.0x")
	_usar("tiro_forte")
	await _fis(2)
	v0 = rival.vida
	combate.causar(rival, 10.0, carro)
	ver(is_equal_approx(v0 - rival.vida, 14.0), "Tiro aprimorado: 10 vira 14 (+40%)")
	ver(is_equal_approx(Poderes.fator_alcance(carro), 1.35), "Tiro aprimorado: alcance 1.35x (+35%)")
	combate.disparar(carro, carro.centro(), -carro.global_basis.z, "missil", 55.0, 42.0)
	var tiro_tf: Dictionary = combate._tiros[-1]
	ver(is_equal_approx(float(tiro_tf.alcance_mult), 1.35) and float(tiro_tf.resta) > 2.6, "Tiro aprimorado aumenta duracao/alcance do projetil (%.2f s)" % float(tiro_tf.resta))
	combate._tiros.clear()
	combate.vfx.limpar()
	# Chama: rival a ~13 m (fora dos 10 m normais, dentro dos 13.5 m do Tiro aprimorado)
	_base(13.0)
	var sem_tf: float = rival.vida
	combate.soprar(carro, carro.centro(), (rival.centro() - carro.centro()).normalized(), 10.0)
	ver(is_equal_approx(rival.vida, sem_tf), "sem Tiro aprimorado, chama a 13 m nao acerta")
	_usar("tiro_forte")
	await _fis(2)
	combate.soprar(carro, carro.centro(), (rival.centro() - carro.centro()).normalized(), 10.0)
	ver(rival.vida < sem_tf, "com Tiro aprimorado, chama acerta a 13 m (+35% alcance)")
	carro.poder.limpar()
	_usar("sobrecarga")
	await _fis(2)
	ver(is_equal_approx(Poderes.fator_alcance(carro), 1.35), "Sobrecarga herda +35% de alcance")
	var v_sob: float = rival.vida
	combate.soprar(carro, carro.centro(), (rival.centro() - carro.centro()).normalized(), 10.0)
	ver(rival.vida < v_sob, "com Sobrecarga, chama acerta a 13 m")

	# ---- Escudo: absorve 80 e some
	_base()
	_usar("escudo")
	await _fis(2)
	ver(carro.poder.ativo_id("escudo") and ef._bolha.has(carro), "Escudo ativo e com a bolha na tela")
	combate.causar(carro, 50.0, rival)
	ver(is_equal_approx(carro.vida, carro.vida_max), "escudo absorve os primeiros 50 sem tirar vida")
	combate.causar(carro, 50.0, rival)
	ver(is_equal_approx(carro.vida_max - carro.vida, 20.0), "sobram 20 de dano depois dos 80 absorvidos")
	await _fis(3)
	ver(carro.poder.vazio() and not ef._bolha.has(carro) and carro.poder.ultimo_motivo == "quebrou", "escudo quebrado some com a bolha")
	_usar("escudo")
	await _fis(2)
	carro.receber(99999.0)
	await _fis(3)
	ver(not ef._bolha.has(carro), "morrer com escudo tira a bolha")
	await _seg(combate.RENASCE + 1.0)

	# ---- Fantasma
	_base()
	_usar("fantasma")
	await _fis(3)
	var v1: float = rival.vida
	var vc: float = carro.vida
	combate.causar(carro, 30.0, rival)
	ver(is_equal_approx(carro.vida, vc), "Fantasma nao leva dano")
	ver(combate.alvo_para(rival.centro(), -rival.global_basis.z, 60.0, 180.0, rival) != carro, "mira automatica ignora o fantasma")
	var visual: Node = carro._visual
	var no: GeometryInstance3D = visual.find_children("*", "GeometryInstance3D", true, false)[0]
	ver(no.transparency > 0.3, "carro fica transparente")
	carro._cadencia = 0.0
	await _fis(2)
	ver(carro._cadencia > 0.0, "fantasma nao atira")
	await _seg(6.2)
	ver(carro.poder.vazio() and no.transparency == 0.0, "depois de 6 s volta ao normal")
	combate.causar(carro, 30.0, rival)
	ver(carro.vida < vc, "e volta a levar dano")

	# ---- Reparo, Nitro cheio, Reforco, Munição extra
	_base()
	carro.vida = 50.0
	_usar("reparo")
	await _fis(2)
	ver(is_equal_approx(carro.vida, 50.0 + carro.vida_max * 0.4), "Reparo cura 40% da vida maxima")
	_usar("nitro_cheio")
	await _fis(2)
	ver(carro.nitro >= 100.0, "Nitro cheio enche a barra")
	carro.vida = carro.vida_max
	var base: float = carro.vida_max
	_usar("reforco")
	await _fis(2)
	ver(is_equal_approx(carro.vida_max, base * 1.25) and is_equal_approx(carro.vida, base * 1.25), "Reforco: vida maxima +25% e a vida extra vem junto")
	carro.receber(99999.0)
	await _fis(3)
	ver(is_equal_approx(carro.vida_max, base), "morrer volta a vida maxima ao normal")
	await _seg(combate.RENASCE + 1.0)
	_base()
	carro._pente[carro._ativa] = 0
	carro._reserva[carro._ativa] = 0
	_usar("municao_extra")
	await _fis(2)
	var d: Dictionary = carro.MODELOS[carro.modelo]
	ver(carro._pente[0] == d.municao and carro._reserva[0] == d.reserva, "Municao extra enche pente e reserva")

	# ---- Turbo, Pulo, Baixa gravidade
	_base()
	_usar("turbo")
	await _fis(3)
	ver(carro.turbo > 0.1, "Turbo acelera (6 s)")
	await _seg(6.3)
	ver(carro.poder.vazio(), "Turbo acaba")
	_base()
	carro.global_position.y += 0.0
	await _fis(10)
	_usar("pulo")
	var y0 := carro.global_position.y
	var alto := 0.0
	for i in 40:
		await physics_frame
		alto = maxf(alto, carro.global_position.y - y0)
	ver(alto > 2.5, "Pulo: sobe %.1f m" % alto)
	ver(carro.poder.vazio(), "Pulo e de um uso so")
	_base()
	carro.global_position.y += 30.0
	carro.velocity = Vector3.ZERO
	var ya := carro.global_position.y
	await _fis(30)
	var queda_normal := ya - carro.global_position.y
	_base()
	carro.global_position.y += 30.0
	carro.velocity = Vector3.ZERO
	_usar("baixa_gravidade")
	ya = carro.global_position.y
	await _fis(30)
	var queda_baixa := ya - carro.global_position.y
	ver(queda_baixa < queda_normal * 0.7, "Baixa gravidade: cai %.1f m em vez de %.1f m" % [queda_baixa, queda_normal])
	await _seg(10.3)

	# ---- Recarga rapida
	_base()
	carro._recarga[0] = 3.0
	carro._pente[0] = 0
	_usar("recarga_rapida")
	await _seg(1.0)
	ver(carro._recarga[0] < 1.3, "Recarga rapida: 1 s tira cerca de 2 s (resta %.2f)" % carro._recarga[0])
	await _seg(15.5)

	# ---- Em chamas: queima e empurra quem esta perto
	_base(3.5)
	_usar("em_chamas")
	await _seg(1.0)
	ver(rival.vida < rival.vida_max - 3.0, "Em chamas queima o rival perto (%.0f de vida)" % rival.vida)
	
	_base(30.0)
	_usar("em_chamas")
	await _seg(1.0)
	ver(is_equal_approx(rival.vida, rival.vida_max), "quem esta longe nao queima")
	await _seg(8.0)

	# ---- Granadas: 3 usos
	_base(15.0)

	carro.poder.guardar("granadas")
	carro.usar_poder()
	await _fis(2)
	ver(carro.poder.id == "granadas" and carro.poder.usos == 2 and ef._granadas.size() == 1, "Granada lancada, sobram 2")
	var vr: float = rival.vida
	await _seg(3.0)
	ver(ef._granadas.is_empty() and rival.vida < vr, "a granada explode e machuca o rival (%.0f -> %.0f)" % [vr, rival.vida])
	carro.usar_poder()
	carro.usar_poder()
	ver(carro.poder.vazio(), "tres granadas e acabou")
	await _seg(4.0)

	# ---- Troca de lugar
	_base(25.0)
	var pa := carro.global_position
	var pb := rival.global_position
	_usar("troca_lugar")
	await _fis(2)
	ver(carro.global_position.distance_to(pb) < 0.5 and rival.global_position.distance_to(pa) < 0.5, "Troca de lugar: os dois carros trocam de posicao")
	ver(carro.poder.vazio(), "e o poder e gasto")
	for a in combate.inimigos:
		a.receber(99999.0)
	await _fis(3)
	var pc := carro.global_position
	_usar("troca_lugar")
	await _fis(3)
	ver(carro.global_position.distance_to(pc) < 1.0 and carro.poder.id == "troca_lugar", "sem rival vivo, o poder volta para o carro")
	await _seg(5.0)

	# ---- Iscas
	_base(20.0)
	_usar("iscas")
	await _seg(0.3)
	ver(ef.iscas_de_outros(rival).size() >= 1 and ef.iscas_de_outros(carro).is_empty(), "Iscas: aparecem para os rivais, nao para o dono")
	await _seg(12.5)
	await _seg(4.5)
	ver(ef.iscas.is_empty(), "as iscas somem sozinhas")

	# ---- Sobrecarga
	_base(20.0)
	carro._pente[0] = 0
	_usar("sobrecarga")
	await _fis(2)
	ver(carro._pente[0] == carro.MODELOS[carro.modelo].municao, "Sobrecarga enche a municao")
	v0 = rival.vida
	combate.causar(rival, 10.0, carro)
	ver(is_equal_approx(v0 - rival.vida, 14.0), "Sobrecarga: +40% de dano")
	v0 = rival.vida
	await _seg(5.0)
	ver(rival.vida < v0, "Sobrecarga lanca granada sozinha com alvo")
	await _seg(16.0)
	ver(carro.poder.vazio(), "Sobrecarga acaba em 20 s")
	# Sem nenhum rival vivo/a frente, a Sobrecarga tambem lanca a granada a cada 4 s.
	_base(200.0)
	rival.receber(99999.0)
	await _fis(3)
	_usar("sobrecarga")
	var lancou_sem_alvo := false
	for i in roundi(4.5 * 60.0):
		await _fis(1)
		if not ef._granadas.is_empty():
			lancou_sem_alvo = true
			break
	ver(lancou_sem_alvo, "Sobrecarga lanca granada a cada 4 s mesmo sem alvo")
	await _seg(17.0)
	rival._renascer()
	rival.piloto.set_physics_process(false)

	# ---- Bot usa o poder guardado
	_base(15.0)
	rival.poder.guardar("tiro_forte")
	await _seg(6.0)
	ver(rival.poder.ativo_id("tiro_forte"), "bot com rival perto usa o poder sozinho")

	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
