## Bateria de simulacao de partidas so com bots (5 carros, FFA, esferas ligadas, rampas novas).
## Nao altera nenhuma regra do jogo; apenas coleta dados e encerra ao fim do tempo configurado.
## Uso: godot --headless --fixed-fps 60 --path jogo --script res://testes/bateria_partidas.gd -- --partida_id=misto_00 --modo=misto --minutos=15 --semente=1001 --niveis=facil,medio,dificil,ultra,facil --carros=0,1,2,3,0 --saida=C:/x.json
extends SceneTree

const Carro := preload("res://scripts/carro.gd")
const Bot := preload("res://scripts/bot.gd")
const Etiqueta := preload("res://scripts/etiqueta.gd")

var _eventos: Array = []
var _tempo_partida := 0.0
var _carros: Array = []
var _slot_de := {} # instance_id -> slot 0..4
var _coletas := {} # slot -> int
var _id_poder_ant := {} # slot -> String
var _poderes_usados := {} # slot -> int
var _ativ_ant := {} # slot -> int
var _tempo_fuga := {} # slot -> float
var _tempo_lento := {} # slot -> float
var _cruzou: Array = [] # slot -> {"20": t, "30": t, "40": t, "50": t}
var _linha_tempo: Array = []
var _esferas: Node

func _initialize() -> void:
	var op := {
		"partida_id": "",
		"modo": "misto", # misto | ultra | alto | facil | medio | dificil
		"minutos": "15",
		"semente": "1001",
		"rodizio": "0",
		"carro": "-1",
		"niveis": "", # lista separada por virgula (opcional, garante nivel antes de _ready)
		"carros": "", # lista de indices 0..3 separada por virgula (opcional, garante modelo antes de _ready)
		"saida": "",
		"cena": "res://main.tscn",
		"realtime": "0",
	}
	for a in OS.get_cmdline_user_args():
		if a == "--realtime":
			op["realtime"] = "1"
		elif "=" in a:
			op[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	seed(int(op.semente))
	var main: Node3D = load(str(op.cena)).instantiate()
	root.add_child(main)
	_rodar.call_deferred(main, op)

func _on_abatido(autor: Node3D, vitima: Node3D, arma: String) -> void:
	var ia := int(_slot_de.get(autor.get_instance_id(), -1)) if autor != null else -1
	var iv := int(_slot_de.get(vitima.get_instance_id(), -1)) if vitima != null else -1
	if ia < 0 and iv < 0:
		return
	_eventos.append({"t": snappedf(_tempo_partida, 0.01), "abatedor": ia, "vitima": iv, "arma": arma})
	if ia >= 0 and ia != iv:
		_checar_cruzamento(ia)

func _pontos_slot(m: Node, slot: int) -> int:
	var c: Node3D = _carros[slot]
	var d: Dictionary = m.dados.get(c.get_instance_id(), {})
	return 2 * int(d.get("abates", 0)) - int(d.get("mortes", 0))

func _checar_cruzamento(slot: int) -> void:
	var m: Node = _carros[0].combate.metricas
	var pts := _pontos_slot(m, slot)
	var reg: Dictionary = _cruzou[slot]
	for alvo in [20, 30, 40, 50]:
		var chave := str(alvo)
		if pts >= alvo and reg[chave] == null:
			reg[chave] = snappedf(_tempo_partida, 0.01)

func _gravar_snapshot(m: Node) -> void:
	var pts := []
	var abts := []
	var mrts := []
	var dists := []
	for s in _carros.size():
		var d: Dictionary = m.dados.get(_carros[s].get_instance_id(), {})
		var k := int(d.get("abates", 0))
		var mo := int(d.get("mortes", 0))
		abts.append(k)
		mrts.append(mo)
		pts.append(2 * k - mo)
		dists.append(snappedf(float(d.get("distancia", 0.0)), 0.1))
	_linha_tempo.append({"t": snappedf(_tempo_partida, 0.1), "saldos": pts, "abates": abts, "mortes": mrts, "distancias": dists})

func _spawnar_explicito(main: Node3D, niveis: Array, carros_idx: Array) -> void:
	# Reproduz exatamente bots.gd::mudar(), mas definindo modelo e nivel ANTES de _ready().
	var combate: Node3D = main.combate
	var bots: Node = main.get_node("Bots")
	var minha: Node = combate.carro.mira
	if minha:
		minha.sob_mira = null
		minha.travado = null
	combate.remover_alvos()
	combate.metricas.zerar()
	bots.modo = "misto"
	var bases: Array = combate.arena.pontos_de_partida()
	for i in niveis.size():
		var nivel := str(niveis[i])
		var mod_i := int(carros_idx[i])
		var c := Carro.new()
		var b := Bot.new()
		c.arena = combate.arena
		c.combate = combate
		c.modelo = mod_i
		c.piloto = b
		c.mira = b
		b.carro = c
		b.combate = combate
		b.nivel = nivel
		var base: Transform3D = bases[(i + 1) % bases.size()]
		c.transform = base.translated_local(Vector3(6.0 * ((i + 1) / bases.size()), 0, 0))
		combate.add_child(c)
		c.add_child(b)
		var etiqueta := Etiqueta.new()
		etiqueta.name = "Etiqueta"
		etiqueta.texto = "Bot %d · %s" % [i + 1, Bot.NIVEIS[nivel].nome]
		etiqueta.cor = Bot.NIVEIS[nivel].cor
		c.add_child(etiqueta)
		combate.inimigos.append(c)

func _on_poder_mudou(slot: int, pc: Variant) -> void:
	var id_now := str(pc.id)
	if str(_id_poder_ant.get(slot, "")) == "" and id_now != "":
		_coletas[slot] = int(_coletas[slot]) + 1
	_id_poder_ant[slot] = id_now

func _rodar(main: Node3D, op: Dictionary) -> void:
	for i in 5:
		await physics_frame
	# Jogador fica fora: 5 bots disputam FFA como na partida real.
	main.mira.sentar(false)
	main.carro.morto = true
	main.carro.renasce = 1e9
	main.carro.global_position = Vector3(0, -15, 0)

	var bots: Node = main.get_node("Bots")
	var modo: String = str(op.modo)
	var niveis_arg: PackedStringArray = str(op.niveis).split(",", false) if str(op.niveis) != "" else PackedStringArray()
	var carros_arg: PackedStringArray = str(op.carros).split(",", false) if str(op.carros) != "" else PackedStringArray()

	if niveis_arg.size() == 5 and carros_arg.size() == 5:
		var nv := []
		var cr := []
		for i in 5:
			nv.append(niveis_arg[i])
			cr.append(int(carros_arg[i]))
		_spawnar_explicito(main, nv, cr)
	else:
		bots.quantos = 5
		bots.rodizio = int(op.rodizio)
		bots.carro_unico = int(op.carro)
		var modo_base := "misto" if modo == "misto" else ("dificil" if modo == "alto" else modo)
		bots.mudar(modo_base)

	_esferas = main.get("esferas_poder")
	if _esferas != null and _esferas.get("rng") != null:
		_esferas.rng.seed = int(op.semente) + 7919

	_carros = main.combate.inimigos.duplicate()
	var niveis_alto := ["dificil", "ultra", "dificil", "ultra", "dificil"]
	for i in _carros.size():
		var c: Node3D = _carros[i]
		var b: Node = c.get("piloto")
		if niveis_arg.size() != 5 and modo == "alto" and b != null:
			b.nivel = niveis_alto[(i + int(op.rodizio)) % niveis_alto.size()]
		_slot_de[c.get_instance_id()] = i
		_coletas[i] = 0
		_poderes_usados[i] = 0
		_tempo_fuga[i] = 0.0
		_tempo_lento[i] = 0.0
		_id_poder_ant[i] = str(c.poder.id) if c.get("poder") != null else ""
		_ativ_ant[i] = int(c.poder.ativacoes) if c.get("poder") != null else 0
		if c.get("poder") != null:
			c.poder.mudou.connect(_on_poder_mudou.bind(i, c.poder))
		_cruzou.append({"20": null, "30": null, "40": null, "50": null})

	main.combate.abatido.connect(_on_abatido)
	var m: Node = main.combate.metricas
	m.zerar()
	_tempo_partida = 0.0
	var dur_s := float(op.minutos) * 60.0
	var dt := 1.0 / 60.0
	var total_passos := int(round(dur_s * 60.0))
	var prox_snap := 30.0
	var realtime := str(op.realtime) == "1"
	var t_wall0 := Time.get_ticks_usec()
	_gravar_snapshot(m)

	for passo in total_passos:
		await physics_frame
		_tempo_partida = float(passo + 1) * dt
		# Detecta poderes acionados e metricas de fuga/lentidao sem tocar scripts do jogo.
		for i in _carros.size():
			var c: Node3D = _carros[i]
			if c.get("poder") != null:
				var a_now := int(c.poder.ativacoes)
				if a_now > int(_ativ_ant[i]):
					_poderes_usados[i] = int(_poderes_usados[i]) + (a_now - int(_ativ_ant[i]))
					_ativ_ant[i] = a_now
			if not c.morto and c.renasce <= 0.0:
				var pos: Vector3 = c.global_position
				var rival_55 := false
				var rival_25 := false
				for j in _carros.size():
					if j == i:
						continue
					var o: Node3D = _carros[j]
					if o.morto:
						continue
					var d2 := pos.distance_squared_to(o.global_position)
					if d2 <= 3025.0:
						rival_55 = true
						if d2 <= 625.0:
							rival_25 = true
							break
				var b: Node = c.get("piloto")
				if b != null and rival_55 and c.vida_max > 0.0:
					var lim_foge := float(Bot.NIVEIS[b.nivel].foge)
					if lim_foge > 0.0 and (c.vida / c.vida_max) < lim_foge:
						_tempo_fuga[i] = float(_tempo_fuga[i]) + dt
				if not rival_25 and c.velocity.length() <= 4.0:
					_tempo_lento[i] = float(_tempo_lento[i]) + dt
		if _tempo_partida >= prox_snap:
			_gravar_snapshot(m)
			prox_snap += 30.0
		if realtime:
			var alvo_us := int(_tempo_partida * 1000000.0)
			var falta_us := alvo_us - (Time.get_ticks_usec() - t_wall0)
			if falta_us > 1000:
				OS.delay_usec(falta_us)

	if _linha_tempo.is_empty() or absf(float(_linha_tempo[-1].t) - _tempo_partida) > 1.0:
		_gravar_snapshot(m)

	# Calcula posicao_final pelo saldo (desempate: mais abates, menos mortes, mais dano).
	var ordem := []
	for i in _carros.size():
		ordem.append(i)
	ordem.sort_custom(func(a: int, b: int) -> bool:
		var da: Dictionary = m.dados.get(_carros[a].get_instance_id(), {})
		var db: Dictionary = m.dados.get(_carros[b].get_instance_id(), {})
		var ka := int(da.get("abates", 0))
		var kb := int(db.get("abates", 0))
		var ma := int(da.get("mortes", 0))
		var mb := int(db.get("mortes", 0))
		var sa := 2 * ka - ma
		var sb := 2 * kb - mb
		if sa != sb: return sa > sb
		if ka != kb: return ka > kb
		if ma != mb: return ma < mb
		return float(da.get("dano_causado", 0.0)) > float(db.get("dano_causado", 0.0))
	)
	var pos_de := {}
	for r in ordem.size():
		pos_de[ordem[r]] = r + 1

	var bots_out := []
	for i in _carros.size():
		var c: Node3D = _carros[i]
		var d: Dictionary = m.dados.get(c.get_instance_id(), {})
		var k := int(d.get("abates", 0))
		var mo := int(d.get("mortes", 0))
		var b: Node = c.get("piloto")
		bots_out.append({
			"partida_id": str(op.partida_id),
			"semente": int(op.semente),
			"duracao_s": snappedf(_tempo_partida, 0.1),
			"slot": i,
			"bot_id": "bot_%d" % (i + 1),
			"posicao_final": int(pos_de[i]),
			"nome": str(d.get("nome", "Bot %d" % (i + 1))),
			"nivel": str(b.nivel if b != null else d.get("nivel", "?")),
			"carro": str(c.MODELOS[c.modelo].nome),
			"carro_modelo": int(c.modelo),
			"abates": k,
			"mortes": mo,
			"saldo": 2 * k - mo,
			"dano_causado": snappedf(float(d.get("dano_causado", 0.0)), 0.1),
			"dano_batida": snappedf(float(d.get("dano_batida", 0.0)), 0.1),
			"dano_recebido": snappedf(float(d.get("dano_recebido", 0.0)), 0.1),
			"disparos": int(d.get("disparos", 0)),
			"acertos": int(d.get("acertos", 0)),
			"tempo_vivo_s": snappedf(float(d.get("tempo_vivo", 0.0)), 0.1),
			"distancia_m": snappedf(float(d.get("distancia", 0.0)), 0.1),
			"nitro_gasto": snappedf(float(d.get("nitro_gasto", 0.0)), 0.1),
			"setas": int(d.get("setas", 0)),
			"esferas_coletadas": int(_coletas[i]),
			"poderes_usados": int(_poderes_usados[i]),
			"tempo_fuga_s": snappedf(float(_tempo_fuga[i]), 0.1),
			"tempo_lento_s": snappedf(float(_tempo_lento[i]), 0.1),
			"cruzou": _cruzou[i],
		})

	var wall_s := (Time.get_ticks_usec() - t_wall0) / 1000000.0
	var out_obj := {
		"partida_id": str(op.partida_id),
		"semente": int(op.semente),
		"duracao_s": snappedf(_tempo_partida, 0.1),
		"wall_s": snappedf(wall_s, 0.2),
		"opcoes": op,
		"bots": bots_out,
		"eventos_abate": _eventos,
		"linha_tempo": _linha_tempo,
	}
	if str(op.saida) != "":
		var f := FileAccess.open(str(op.saida), FileAccess.WRITE)
		f.store_string(JSON.stringify(out_obj))
		f.close()
	print("BATERIA_OK id=%s modo=%s min=%s semente=%s rt=%s wall=%.1fs abates=%d" % [op.partida_id, modo, op.minutos, op.semente, op.realtime, wall_s, _eventos.size()])
	m.zerar() # nao polui user://metricas
	quit(0)
