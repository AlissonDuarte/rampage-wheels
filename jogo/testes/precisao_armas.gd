## Instrumentacao de precisao de armas, recarga, municao e causa da morte (sem alterar regras).
## Uso (bateria FFA):
##   godot --headless --fixed-fps 60 --path jogo --script res://testes/precisao_armas.gd -- --partida_id=p00 --modo=misto --minutos=5 --semente=3001 --niveis=facil,medio,dificil,ultra,facil --carros=0,1,2,3,0 --saida=C:/x.json
## Uso (precisao pura contra alvo parado):
##   godot --headless --fixed-fps 60 --path jogo --script res://testes/precisao_armas.gd -- --modo=estatico --carro=0 --nivel=ultra --distancia=20 --segundos=35 --semente=4001 --saida=C:/e.json
extends SceneTree

const Carro := preload("res://scripts/carro.gd")
const Bot := preload("res://scripts/bot.gd")
const Etiqueta := preload("res://scripts/etiqueta.gd")

const FAIXAS := ["0-10", "10-20", "20-35", "35+"]

class Telemetria extends RefCounted:
	var slots := {} # instance_id -> slot
	var stats: Array = [] # slot -> dict
	var tempo := 0.0
	var _ultimo_tiro := {} # slot -> float
	var _ultimo_quadro_tiro := {} # slot -> int (para contar rajadas da espingarda)
	var _in_vida := {} # slot -> float
	var _vivo_ant := {} # slot -> bool
	var _ultimo_sopro_dist := {} # slot -> float
	var _ultimo_sopro_faixa := {} # slot -> String

	func iniciar(carros: Array) -> void:
		slots.clear()
		stats.clear()
		for i in carros.size():
			var c: Node3D = carros[i]
			slots[c.get_instance_id()] = i
			_ultimo_tiro[i] = -1.0
			_ultimo_quadro_tiro[i] = -1
			_in_vida[i] = 0.0
			_vivo_ant[i] = true
			var faixas := {}
			for f in FAIXAS:
				faixas[f] = {"disp": 0, "acert": 0, "dano": 0.0}
			stats.append({
				"disparos": 0,
				"disparos_rajada": 0,
				"acertos_carro": 0,
				"erros_chao": 0,
				"erros_obstaculo": 0,
				"erros_expirado": 0,
				"erros_isca": 0,
				"erros_ar": 0,
				"dano_direto": 0.0,
				"dano_splash": 0.0,
				"intervalos_soma_s": 0.0,
				"intervalos_qtd": 0,
				"tempo_recarga_s": 0.0,
				"tempo_sem_municao_s": 0.0,
				"dist_tiro_soma": 0.0,
				"dist_tiro_qtd": 0,
				"dist_acerto_soma": 0.0,
				"dist_acerto_qtd": 0,
				"faixas": faixas,
				"tiros_com_alvo": 0,
				"tiros_sem_alvo": 0,
				"tiros_mira_ativa": 0,
				"tiros_teleguiados": 0,
				"expirado_vida_soma_s": 0.0,
				"expirado_qtd": 0,
				"tempo_1a_morte_s": -1.0,
				"vidas_duracao_s": [],
				"mortes_por_arma": {},
				"mortes_por_carro": {},
				"mortes_evento": 0,
				"abates_evento": 0,
			})

	func _faixa(d: float) -> String:
		if d < 10.0: return "0-10"
		if d < 20.0: return "10-20"
		if d < 35.0: return "20-35"
		return "35+"

	func _dist_alvo_de(autor: Node3D) -> float:
		if autor == null:
			return -1.0
		var p: Variant = autor.get("piloto")
		if p != null and p.alvo != null and is_instance_valid(p.alvo) and not p.alvo.morto:
			return autor.centro().distance_to(p.alvo.centro())
		return -1.0

	func registrar_tiro(tiro_d: Dictionary) -> void:
		var autor: Node3D = tiro_d.get("autor")
		if autor == null or not slots.has(autor.get_instance_id()):
			return
		var s := int(slots[autor.get_instance_id()])
		var st: Dictionary = stats[s]
		st["disparos"] = int(st["disparos"]) + 1
		var q := Engine.get_physics_frames()
		if int(_ultimo_quadro_tiro[s]) != q:
			_ultimo_quadro_tiro[s] = q
			st["disparos_rajada"] = int(st["disparos_rajada"]) + 1
			var ult := float(_ultimo_tiro[s])
			if ult >= 0.0:
				st["intervalos_soma_s"] = float(st["intervalos_soma_s"]) + (tempo - ult)
				st["intervalos_qtd"] = int(st["intervalos_qtd"]) + 1
			_ultimo_tiro[s] = tempo
		var dist_alvo := _dist_alvo_de(autor)
		var p: Variant = autor.get("piloto")
		var tem_alvo: bool = dist_alvo >= 0.0
		if tem_alvo:
			st["tiros_com_alvo"] = int(st["tiros_com_alvo"]) + 1
			st["dist_tiro_soma"] = float(st["dist_tiro_soma"]) + dist_alvo
			st["dist_tiro_qtd"] = int(st["dist_tiro_qtd"]) + 1
		else:
			st["tiros_sem_alvo"] = int(st["tiros_sem_alvo"]) + 1
		if p != null and p.has_method("travada") and p.travada():
			st["tiros_mira_ativa"] = int(st["tiros_mira_ativa"]) + 1
		if tiro_d.get("alvo") != null:
			st["tiros_teleguiados"] = int(st["tiros_teleguiados"]) + 1
		var fx := _faixa(dist_alvo if tem_alvo else 999.0)
		tiro_d["_fx"] = fx
		tiro_d["_dist_alvo"] = dist_alvo
		st["faixas"][fx]["disp"] = int(st["faixas"][fx]["disp"]) + 1

	func registrar_impacto(tiro_d: Dictionary, bate: Dictionary, veiculo: bool, dano_real: float, eh_isca := false) -> void:
		var autor: Node3D = tiro_d.get("autor")
		if autor == null or not slots.has(autor.get_instance_id()):
			return
		var s := int(slots[autor.get_instance_id()])
		var st: Dictionary = stats[s]
		var fx: String = str(tiro_d.get("_fx", "35+"))
		if eh_isca:
			st["erros_isca"] = int(st["erros_isca"]) + 1
			return
		if veiculo:
			st["acertos_carro"] = int(st["acertos_carro"]) + 1
			st["dano_direto"] = float(st["dano_direto"]) + dano_real
			var d_imp: float = (tiro_d.get("de") as Vector3).distance_to(bate.get("position"))
			st["dist_acerto_soma"] = float(st["dist_acerto_soma"]) + d_imp
			st["dist_acerto_qtd"] = int(st["dist_acerto_qtd"]) + 1
			st["faixas"][fx]["acert"] = int(st["faixas"][fx]["acert"]) + 1
			st["faixas"][fx]["dano"] = float(st["faixas"][fx]["dano"]) + dano_real
		else:
			var n: Vector3 = bate.get("normal", Vector3.ZERO)
			if n.y > 0.7:
				st["erros_chao"] = int(st["erros_chao"]) + 1
			else:
				st["erros_obstaculo"] = int(st["erros_obstaculo"]) + 1

	func registrar_expirado(tiro_d: Dictionary) -> void:
		var autor: Node3D = tiro_d.get("autor")
		if autor == null or not slots.has(autor.get_instance_id()):
			return
		var s := int(slots[autor.get_instance_id()])
		var st: Dictionary = stats[s]
		st["erros_expirado"] = int(st["erros_expirado"]) + 1
		st["expirado_vida_soma_s"] = float(st["expirado_vida_soma_s"]) + float(tiro_d.get("idade", 0.0))
		st["expirado_qtd"] = int(st["expirado_qtd"]) + 1

	func registrar_splash(autor: Node3D, dano_real: float) -> void:
		if autor == null or not slots.has(autor.get_instance_id()):
			return
		var s := int(slots[autor.get_instance_id()])
		stats[s]["dano_splash"] = float(stats[s]["dano_splash"]) + dano_real

	func registrar_sopro_acerto(autor: Node3D, dist: float, dano_real: float) -> void:
		if autor == null or not slots.has(autor.get_instance_id()):
			return
		var s := int(slots[autor.get_instance_id()])
		var st: Dictionary = stats[s]
		st["dano_direto"] = float(st["dano_direto"]) + dano_real
		st["dist_acerto_soma"] = float(st["dist_acerto_soma"]) + dist
		st["dist_acerto_qtd"] = int(st["dist_acerto_qtd"]) + 1
		var fx := _faixa(dist)
		st["faixas"][fx]["acert"] = int(st["faixas"][fx]["acert"]) + 1
		st["faixas"][fx]["dano"] = float(st["faixas"][fx]["dano"]) + dano_real

	func registrar_sopro(autor: Node3D, acertou: bool) -> void:
		if autor == null or not slots.has(autor.get_instance_id()):
			return
		var s := int(slots[autor.get_instance_id()])
		var st: Dictionary = stats[s]
		st["disparos"] = int(st["disparos"]) + 1
		st["disparos_rajada"] = int(st["disparos_rajada"]) + 1
		var ult := float(_ultimo_tiro[s])
		if ult >= 0.0:
			st["intervalos_soma_s"] = float(st["intervalos_soma_s"]) + (tempo - ult)
			st["intervalos_qtd"] = int(st["intervalos_qtd"]) + 1
		_ultimo_tiro[s] = tempo
		var dist_alvo := _dist_alvo_de(autor)
		var p: Variant = autor.get("piloto")
		if dist_alvo >= 0.0:
			st["tiros_com_alvo"] = int(st["tiros_com_alvo"]) + 1
			st["dist_tiro_soma"] = float(st["dist_tiro_soma"]) + dist_alvo
			st["dist_tiro_qtd"] = int(st["dist_tiro_qtd"]) + 1
		else:
			st["tiros_sem_alvo"] = int(st["tiros_sem_alvo"]) + 1
		if p != null and p.has_method("travada") and p.travada():
			st["tiros_mira_ativa"] = int(st["tiros_mira_ativa"]) + 1
		var fx := _faixa(dist_alvo if dist_alvo >= 0.0 else 999.0)
		st["faixas"][fx]["disp"] = int(st["faixas"][fx]["disp"]) + 1
		if acertou:
			st["acertos_carro"] = int(st["acertos_carro"]) + 1
		else:
			st["erros_ar"] = int(st["erros_ar"]) + 1

	func registrar_morte(autor: Node3D, vitima: Node3D, arma: String) -> void:
		if vitima != null and slots.has(vitima.get_instance_id()):
			var sv := int(slots[vitima.get_instance_id()])
			var stv: Dictionary = stats[sv]
			stv["mortes_evento"] = int(stv["mortes_evento"]) + 1
			var a_key := arma if arma != "" else "desconhecida"
			stv["mortes_por_arma"][a_key] = int(stv["mortes_por_arma"].get(a_key, 0)) + 1
			var c_key := "desconhecido"
			if autor != null and autor.get("modelo") != null:
				c_key = str(autor.MODELOS[autor.modelo].nome)
			stv["mortes_por_carro"][c_key] = int(stv["mortes_por_carro"].get(c_key, 0)) + 1
			if float(stv["tempo_1a_morte_s"]) < 0.0:
				stv["tempo_1a_morte_s"] = snappedf(tempo, 0.1)
		if autor != null and slots.has(autor.get_instance_id()) and autor != vitima:
			var sa := int(slots[autor.get_instance_id()])
			stats[sa]["abates_evento"] = int(stats[sa]["abates_evento"]) + 1

	func passo(carros: Array, dt: float) -> void:
		tempo += dt
		for i in carros.size():
			var c: Node3D = carros[i]
			var st: Dictionary = stats[i]
			var vivo: bool = not c.morto
			if vivo and not bool(_vivo_ant[i]):
				_in_vida[i] = tempo
				_ultimo_tiro[i] = -1.0
			elif not vivo and bool(_vivo_ant[i]):
				(st["vidas_duracao_s"] as Array).append(snappedf(tempo - float(_in_vida[i]), 0.1))
			_vivo_ant[i] = vivo
			if not vivo:
				continue
			var carregando: bool = c.recarga_feita() > 0.0
			var sem_mun: bool = int(c.municao) <= 0 and int(c.reserva_total()) <= 0
			if carregando:
				st["tempo_recarga_s"] = float(st["tempo_recarga_s"]) + dt
			if sem_mun:
				st["tempo_sem_municao_s"] = float(st["tempo_sem_municao_s"]) + dt

	func fechar_vidas(carros: Array) -> void:
		for i in carros.size():
			if bool(_vivo_ant[i]):
				(stats[i]["vidas_duracao_s"] as Array).append(snappedf(tempo - float(_in_vida[i]), 0.1))

var _tel := Telemetria.new()

func _initialize() -> void:
	var op := {
		"partida_id": "",
		"modo": "misto", # misto | estatico
		"minutos": "5",
		"segundos": "35",
		"distancia": "20",
		"semente": "3001",
		"carro": "0",
		"nivel": "ultra",
		"niveis": "",
		"carros": "",
		"saida": "",
	}
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			op[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	seed(int(op.semente))
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	if str(op.modo) == "estatico":
		_rodar_estatico.call_deferred(main, op)
	else:
		_rodar_ffa.call_deferred(main, op)

func _spawnar_explicito(main: Node3D, niveis: Array, carros_idx: Array) -> void:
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

func _serializar_bot(c: Node3D, i: int, d: Dictionary, st: Dictionary, op: Dictionary, dur_s: float) -> Dictionary:
	var k := int(d.get("abates", 0))
	var mo := int(d.get("mortes", 0))
	var disp := int(st["disparos"])
	var acert := int(st["acertos_carro"])
	var dano_dir := float(st["dano_direto"])
	var vidas: Array = st["vidas_duracao_s"]
	var vida_sum := 0.0
	for v in vidas:
		vida_sum += float(v)
	var b: Node = c.get("piloto")
	var fx_out := {}
	for f in FAIXAS:
		var fd: Dictionary = st["faixas"][f]
		fx_out[f] = {"disp": int(fd["disp"]), "acert": int(fd["acert"]), "dano": snappedf(float(fd["dano"]), 0.1)}
	return {
		"partida_id": str(op.partida_id),
		"semente": int(op.semente),
		"duracao_s": snappedf(dur_s, 0.1),
		"slot": i,
		"nivel": str(b.nivel if b != null else d.get("nivel", "?")),
		"carro": str(c.MODELOS[c.modelo].nome),
		"carro_modelo": int(c.modelo),
		"arma": str(c.MODELOS[c.modelo].arma),
		"abates": k,
		"mortes": mo,
		"saldo": 2 * k - mo,
		"dano_causado": snappedf(float(d.get("dano_causado", 0.0)), 0.1),
		"dano_direto": snappedf(dano_dir, 0.1),
		"dano_splash": snappedf(float(st["dano_splash"]), 0.1),
		"dano_batida": snappedf(float(d.get("dano_batida", 0.0)), 0.1),
		"dano_recebido": snappedf(float(d.get("dano_recebido", 0.0)), 0.1),
		"dano_por_acerto": snappedf(dano_dir / float(acert) if acert > 0 else 0.0, 0.2),
		"disparos": disp,
		"disparos_rajada": int(st["disparos_rajada"]),
		"acertos_carro": acert,
		"precisao_pct": snappedf(100.0 * float(acert) / float(disp) if disp > 0 else 0.0, 0.2),
		"erros_chao": int(st["erros_chao"]),
		"erros_obstaculo": int(st["erros_obstaculo"]),
		"erros_expirado": int(st["erros_expirado"]),
		"erros_isca": int(st["erros_isca"]),
		"erros_ar": int(st["erros_ar"]),
		"intervalo_tiro_medio_s": snappedf(float(st["intervalos_soma_s"]) / float(st["intervalos_qtd"]) if int(st["intervalos_qtd"]) > 0 else 0.0, 0.001),
		"tempo_recarga_s": snappedf(float(st["tempo_recarga_s"]), 0.1),
		"tempo_sem_municao_s": snappedf(float(st["tempo_sem_municao_s"]), 0.1),
		"tempo_vivo_s": snappedf(float(d.get("tempo_vivo", 0.0)), 0.1),
		"distancia_m": snappedf(float(d.get("distancia", 0.0)), 0.1),
		"dist_media_tiro_m": snappedf(float(st["dist_tiro_soma"]) / float(st["dist_tiro_qtd"]) if int(st["dist_tiro_qtd"]) > 0 else 0.0, 0.1),
		"dist_media_acerto_m": snappedf(float(st["dist_acerto_soma"]) / float(st["dist_acerto_qtd"]) if int(st["dist_acerto_qtd"]) > 0 else 0.0, 0.1),
		"tiros_com_alvo": int(st["tiros_com_alvo"]),
		"tiros_sem_alvo": int(st["tiros_sem_alvo"]),
		"tiros_mira_ativa": int(st["tiros_mira_ativa"]),
		"tiros_teleguiados": int(st["tiros_teleguiados"]),
		"expirado_qtd": int(st["expirado_qtd"]),
		"expirado_vida_media_s": snappedf(float(st["expirado_vida_soma_s"]) / float(st["expirado_qtd"]) if int(st["expirado_qtd"]) > 0 else 0.0, 0.01),
		"tempo_1a_morte_s": float(st["tempo_1a_morte_s"]),
		"vida_media_s": snappedf(vida_sum / float(vidas.size()) if vidas.size() > 0 else 0.0, 0.1),
		"vidas_duracao_s": vidas,
		"mortes_por_arma": st["mortes_por_arma"],
		"mortes_por_carro": st["mortes_por_carro"],
		"faixas": fx_out,
	}

func _rodar_ffa(main: Node3D, op: Dictionary) -> void:
	for i in 5:
		await physics_frame
	main.mira.sentar(false)
	main.carro.morto = true
	main.carro.renasce = 1e9
	main.carro.global_position = Vector3(0, -15, 0)
	var niveis_arg: PackedStringArray = str(op.niveis).split(",", false)
	var carros_arg: PackedStringArray = str(op.carros).split(",", false)
	var nv := []
	var cr := []
	for i in 5:
		nv.append(niveis_arg[i] if i < niveis_arg.size() else ["facil", "medio", "dificil", "ultra", "medio"][i])
		cr.append(int(carros_arg[i]) if i < carros_arg.size() else i % 4)
	_spawnar_explicito(main, nv, cr)
	var esferas: Node = main.get("esferas_poder")
	if esferas != null and esferas.get("rng") != null:
		esferas.rng.seed = int(op.semente) + 7919
	var carros: Array = main.combate.inimigos.duplicate()
	_tel.iniciar(carros)
	main.combate.telemetria = _tel
	var m: Node = main.combate.metricas
	m.zerar()
	var dt := 1.0 / 60.0
	var dur_s := float(op.minutos) * 60.0
	var passos := int(round(dur_s * 60.0))
	var t0 := Time.get_ticks_usec()
	for _p in passos:
		await physics_frame
		_tel.passo(carros, dt)
	_tel.fechar_vidas(carros)
	var bots_out := []
	for i in carros.size():
		var c: Node3D = carros[i]
		bots_out.append(_serializar_bot(c, i, m.dados.get(c.get_instance_id(), {}), _tel.stats[i], op, dur_s))
	var wall_s := (Time.get_ticks_usec() - t0) / 1e6
	var out_obj := {
		"partida_id": str(op.partida_id),
		"modo": "misto",
		"semente": int(op.semente),
		"duracao_s": dur_s,
		"wall_s": snappedf(wall_s, 0.2),
		"bots": bots_out,
	}
	if str(op.saida) != "":
		var f := FileAccess.open(str(op.saida), FileAccess.WRITE)
		f.store_string(JSON.stringify(out_obj))
		f.close()
	print("PRECISAO_OK id=%s min=%s wall=%.1fs" % [op.partida_id, op.minutos, wall_s])
	m.zerar()
	quit(0)

func _rodar_estatico(main: Node3D, op: Dictionary) -> void:
	# Teste de precisao pura: 1 bot atirador parado em area plana vs 1 alvo parado a distancia fixa.
	for i in 5:
		await physics_frame
	main.mira.sentar(false)
	main.carro.morto = true
	main.carro.renasce = 1e9
	main.carro.global_position = Vector3(0, -15, 0)
	var combate: Node3D = main.combate
	combate.remover_alvos()
	combate.metricas.zerar()
	var mod_i := int(op.carro)
	var nivel := str(op.nivel)
	var dist := float(op.distancia)
	var dur_s := float(op.segundos)
	# Escolhe uma reta aberta e plana (sem pilar/pedra) usando raycast na altura do cano.
	var candidatos := [Vector2(-118.0, 125.0), Vector2(120.0, 115.0), Vector2(-140.0, 40.0), Vector2(140.0, -50.0), Vector2(0.0, 180.0)]
	var p0 := Vector2(120.0, 115.0)
	var dir_e := Vector2(1.0, 0.0)
	var espaco := combate.get_world_3d().direct_space_state
	var achou := false
	for cand in candidatos:
		for d_ang in [0.0, PI * 0.5, PI, -PI * 0.5]:
			var dv := Vector2.from_angle(d_ang)
			var p1: Vector2 = cand + dv * dist
			if p1.length() > 250.0:
				continue
			var ya: float = combate.arena.altura(cand.x, cand.y)
			var yb: float = combate.arena.altura(p1.x, p1.y)
			if absf(ya - yb) > 2.0:
				continue
			var rq := PhysicsRayQueryParameters3D.create(Vector3(cand.x, ya + 1.5, cand.y), Vector3(p1.x, yb + 1.5, p1.y))
			if not espaco.intersect_ray(rq):
				p0 = cand
				dir_e = dv
				achou = true
				break
		if achou:
			break
	var p_alvo := p0 + dir_e * dist
	var y0: float = combate.arena.altura(p0.x, p0.y)
	var y1: float = combate.arena.altura(p_alvo.x, p_alvo.y)
	var yaw_e := atan2(-dir_e.x, -dir_e.y)

	var atir := Carro.new()
	var b := Bot.new()
	atir.arena = combate.arena
	atir.combate = combate
	atir.modelo = mod_i
	atir.piloto = b
	atir.mira = b
	b.carro = atir
	b.combate = combate
	b.nivel = nivel
	atir.transform = Transform3D(Basis(Vector3.UP, yaw_e), Vector3(p0.x, y0 + 0.1, p0.y))
	combate.add_child(atir)
	atir.add_child(b)
	combate.inimigos.append(atir)

	var alvo := Carro.new()
	alvo.arena = combate.arena
	alvo.combate = combate
	alvo.modelo = 2 # Interceptador como alvo padrao (tamanho medio)
	alvo.transform = Transform3D(Basis(Vector3.UP, yaw_e + PI * 0.5), Vector3(p_alvo.x, y1 + 0.1, p_alvo.y))
	combate.add_child(alvo)
	combate.inimigos.append(alvo)

	# Desliga esfera de poder e fixa ambos no lugar (so mede tiro puro sem fuga/obstaculo).
	var esferas: Node = main.get("esferas_poder")
	if esferas:
		esferas.set_physics_process(false)
	var carros := [atir, alvo]
	_tel.iniciar(carros)
	combate.telemetria = _tel
	var m: Node = combate.metricas
	m.zerar()
	var dt := 1.0 / 60.0
	var passos := int(round(dur_s * 60.0))
	var pos_atir := atir.global_position
	var pos_alvo := alvo.global_position
	for _p in passos:
		# Mantem atirador e alvo imoveis e alvo vivo (nao altera dispersao/dano/recarga).
		atir.global_position = pos_atir
		atir.velocity = Vector3.ZERO
		atir.global_rotation = Vector3(0.0, yaw_e, 0.0)
		alvo.global_position = pos_alvo
		alvo.velocity = Vector3.ZERO
		alvo.vida = alvo.vida_max
		alvo.morto = false
		await physics_frame
		_tel.passo(carros, dt)
	_tel.fechar_vidas(carros)
	var st: Dictionary = _tel.stats[0]
	var bot_d := _serializar_bot(atir, 0, m.dados.get(atir.get_instance_id(), {}), st, op, dur_s)
	bot_d["distancia_fixa_m"] = dist
	var out_obj := {
		"partida_id": str(op.partida_id),
		"modo": "estatico",
		"distancia_fixa_m": dist,
		"carro": bot_d["carro"],
		"nivel": nivel,
		"duracao_s": dur_s,
		"atirador": bot_d,
	}
	if str(op.saida) != "":
		var f := FileAccess.open(str(op.saida), FileAccess.WRITE)
		f.store_string(JSON.stringify(out_obj))
		f.close()
	print("ESTATICO_OK carro=%s nivel=%s dist=%.0fm disp=%d acert=%d (%.1f%%) recarga=%.1fs sem_mun=%.1fs" % [
		bot_d["carro"], nivel, dist, bot_d["disparos"], bot_d["acertos_carro"], bot_d["precisao_pct"], bot_d["tempo_recarga_s"], bot_d["tempo_sem_municao_s"]
	])
	m.zerar()
	quit(0)
