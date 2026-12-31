## Online com servidor: desenha o mundo que o servidor simula (poderes, esferas, minas, granadas, iscas,
## foguetes, explosoes e sons). Nada daqui causa dano nem decide coisa alguma.
extends Node

const Isca := preload("res://scripts/isca_poder.gd")
const ArmasTanuki := preload("res://scripts/armas_tanuki.gd")
const Superficies := preload("res://scripts/superficies.gd")

var rede: Node # rede_partida.gd
var _rastros := {} # id do tiro no servidor -> {id, ate}
var _granadas := {} # id -> {no, alvo}
var _iscas := {} # id -> Isca
var _minas := {} # id -> entrada em combate.tanuki.minas
var _serras := {} # id -> entrada em combate.tanuki.serras
var _escudos := {} # carro -> dano que o escudo ainda absorve
var _ultimo_disparo := {} # autor_id -> physics_frame do ultimo clarao de espingarda (evita 8 claroes por tiro)
var estat := {"coletas": 0, "poderes": 0, "tiros": 0, "impactos": 0, "explosoes": 0, "minas": 0, "serras": 0, "granadas": 0, "iscas": 0}

var combate: Node3D:
	get:
		return rede.combate

func _esferas() -> Node:
	return rede.get_parent().get_node_or_null("EsferasPoder")

static func _v(a: Variant) -> Vector3:
	return Vector3(a[0], a[1], a[2]) if a is Array and a.size() >= 3 else Vector3.ZERO

## Estado de um carro no snapshot: poder guardado/ativo, vida maxima e escudo.
func carro_estado(c: Node3D, d: Dictionary) -> void:
	var pw: Variant = d.get("pw")
	if not pw is Array or pw.size() < 5:
		return
	c.vida_max = float(d.get("vm", c.vida_max))
	_escudos[c] = float(d.get("es", 0.0))
	var p: RefCounted = c.poder
	var reserva := str(pw[5]) if pw.size() > 5 else "" # servidor antigo nao manda
	var mudou: bool = p.id != str(pw[0]) or p.reserva != reserva or p.ativo != bool(pw[1]) or p.usos != int(pw[3])
	p.id = str(pw[0])
	p.reserva = reserva
	p.ativo = bool(pw[1])
	p.restante = float(pw[2])
	p.usos = int(pw[3])
	p.duracao_total = float(pw[4])
	if mudou:
		p.mudou.emit()

func snapshot(d: Dictionary) -> void:
	var carro: Node3D = rede.carro
	var arm: Variant = d.get("arm")
	if arm is Array and arm.size() == 4 and (arm[0] as Array).size() == carro._pente.size():
		for i in carro._pente.size():
			carro._pente[i] = int(arm[0][i])
			carro._reserva[i] = int(arm[1][i])
			carro._recarga[i] = float(arm[2][i])
		carro._ativa = int(arm[3])
	var esf := _esferas()
	if esf and d.get("orbs") is Array:
		var fora := {}
		for i in d.orbs:
			fora[int(i)] = true
		for i in esf.esferas.size():
			var orb: Dictionary = esf.esferas[i]
			orb.ativa = not fora.has(i)
			(orb.no as Node3D).visible = orb.ativa
	for f in d.get("ms", []):
		if f is Array and f.size() == 7 and _rastros.has(int(f[0])):
			combate.vfx.mover(_rastros[int(f[0])].id, Vector3(f[1], f[2], f[3]), Vector3(f[4], f[5], f[6]))
	_por_granadas(d.get("gr", []))
	_por_iscas(d.get("iscas", []))
	_por_minas(d.get("minas", []))
	_por_serras(d.get("serras", []))

func _por_granadas(lista: Array) -> void:
	var vivas := {}
	for g in lista:
		var id := int(g[0])
		var p := Vector3(g[1], g[2], g[3])
		vivas[id] = true
		if not _granadas.has(id):
			var no: MeshInstance3D = combate.tanuki._malha_granada()
			combate.add_child(no)
			no.global_position = p
			_granadas[id] = {"no": no, "alvo": p}
			estat.granadas += 1
		_granadas[id].alvo = p
	for id in _granadas.keys():
		if not vivas.has(id):
			_granadas[id].no.queue_free()
			_granadas.erase(id)

func _por_iscas(lista: Array) -> void:
	var vivas := {}
	for i in lista:
		var id := int(i[0])
		vivas[id] = true
		if not _iscas.has(id):
			var no := Isca.new()
			no.dono = rede._carro_id(int(i[1]))
			combate.add_child(no)
			no.global_position = Vector3(i[2], i[3], i[4])
			_iscas[id] = no
			estat.iscas += 1
			if combate.poderes:
				combate.poderes.iscas.append(no)
	for id in _iscas.keys():
		if not vivas.has(id):
			if is_instance_valid(_iscas[id]):
				_iscas[id].gastar()
			_iscas.erase(id)

func _por_minas(lista: Array) -> void:
	var tanuki: Node3D = combate.tanuki
	var vivas := {}
	for x in lista:
		var id := int(x[0])
		vivas[id] = true
		var dono: Node3D = rede._carro_id(int(x[1]))
		var pos := Vector3(x[3], x[4], x[5])
		var quat := Quaternion(x[6], x[7], x[8], x[9]).normalized()
		var estado := str(x[10]) if x.size() > 10 else "plantada"
		if not _minas.has(id):
			var vis: Dictionary = tanuki.criar_visual_mina()
			var no: Node3D = vis.no
			tanuki.add_child(no)
			no.global_position = pos
			no.global_basis = Basis(quat)
			var m := {
				"no": no, "luz": vis.luz, "halo": vis.halo, "mat_luz": vis.mat_luz, "mat_halo": vis.mat_halo,
				"dono": dono, "idade": 0.0, "fusivel": 0.0, "fase": 0.0, "estado": estado,
				"visivel": bool(x[2]), "alvo_pos": pos, "alvo_quat": quat,
			}
			_minas[id] = m
			tanuki.minas.append(m)
			tanuki._mostrar(m)
			estat.minas += 1
		var m: Dictionary = _minas[id]
		m.alvo_pos = pos
		m.alvo_quat = quat
		if m.visivel != bool(x[2]) or m.dono != dono or str(m.estado) != estado:
			if estado == "grudada" and str(m.estado) != "grudada":
				m.fusivel = 0.0
			m.visivel = bool(x[2])
			m.dono = dono
			m.estado = estado
			tanuki._mostrar(m)
	for id in _minas.keys():
		if not vivas.has(id):
			tanuki._tirar(_minas[id])
			_minas.erase(id)

func _por_serras(lista: Array) -> void:
	var tanuki: Node3D = combate.tanuki
	var vivas := {}
	for x in lista:
		var id := int(x[0])
		var estado := int(x[1])
		var vitima: Node3D = rede._carro_id(int(x[3]))
		var tr := Transform3D(Basis(Quaternion(x[7], x[8], x[9], x[10]).normalized()), Vector3(x[4], x[5], x[6]))
		if estado == ArmasTanuki.PRESA and vitima == null:
			continue
		vivas[id] = true
		if not _serras.has(id):
			var nova: Dictionary = tanuki.nova_serra(rede._carro_id(int(x[2])))
			nova.no.global_transform = tr
			nova.alvo = tr.origin
			_serras[id] = nova
			estat.serras += 1
		var s: Dictionary = _serras[id]
		if estado == ArmasTanuki.VOANDO:
			s.alvo = tr.origin
			s.no.global_basis = tr.basis
		elif estado == ArmasTanuki.PRESA and s.estado != ArmasTanuki.PRESA:
			s.local = tr
			tanuki.mostrar_presa(s, vitima)
		elif estado == ArmasTanuki.NO_CHAO and s.estado != ArmasTanuki.NO_CHAO:
			tanuki.mostrar_no_chao(s, tr)
	for id in _serras.keys():
		if not vivas.has(id):
			tanuki.tirar_serra(_serras[id])
			_serras.erase(id)

func evento(e: Dictionary) -> void:
	var autor: Node3D = rede._carro_id(int(e.get("autor", -1)))
	var vitima: Node3D = rede._carro_id(int(e.get("vitima", -1)))
	match str(e.get("tipo", "")):
		"tiro":
			if autor:
				var arma_tipo := str(e.arma)
				var de_srv := _v(e.p)
				var dir := _v(e.dir)
				var lado := int(e.get("lado", autor._ativa if autor.get("_ativa") != null else 0))
				var quadro := Engine.get_physics_frames()
				var primeiro := arma_tipo != "chumbo" or int(_ultimo_disparo.get(autor.get_instance_id(), -1)) != quadro
				if arma_tipo == "chumbo":
					_ultimo_disparo[autor.get_instance_id()] = quadro
				var boca := de_srv
				var arma_no: Node3D = autor
				var fora := 1
				if autor.has_method("boca_rede") and not autor.get("morto") and autor.get("_torre") != null:
					var info: Dictionary = autor.boca_rede(lado, primeiro and autor == rede.carro)
					boca = info.boca
					arma_no = info.arma
					fora = int(info.fora)
				var id: int = combate.vfx.rastro(arma_tipo, boca, dir, float(e.v), float(e.dur), autor, Vector2(float(e.alcance), float(e.queda)))
				_rastros[int(e.n)] = {"id": id, "ate": Time.get_ticks_msec() + int(float(e.dur) * 1000.0) + 500}
				if primeiro:
					combate.vfx.atirador_local = rede.carro != null and rede.carro.mira != null and rede.carro.mira.ativa
					combate.vfx.disparo(arma_tipo, boca, dir, autor, fora, arma_no)
					match arma_tipo:
						"missil":
							combate.som.distante("foguete_tiro", boca)
						"chumbo":
							combate.som.distante("escopeta", boca)
						_:
							combate.som.rajada(autor, boca)
				estat.tiros += 1
		"impacto":
			var r: Dictionary = _rastros.get(int(e.n), {})
			var p := _v(e.p)
			combate.vfx.impacto(str(e.arma), r.get("id", -1), p, _v(e.nm), StringName(str(e.s)), vitima, autor)
			_rastros.erase(int(e.n))
			if str(e.arma) != "missil":
				combate.som.tocar("bala_lataria" if vitima == rede.carro else ("impacto_metal" if str(e.s) == "metal" else "impacto_areia"), p, 0.05)
			estat.impactos += 1
		"fim":
			if _rastros.has(int(e.n)):
				combate.vfx.acabar(_rastros[int(e.n)].id)
				_rastros.erase(int(e.n))
		"explosao":
			combate.explodir(_v(e.p), float(e.tam), str(e.estilo))
			estat.explosoes += 1
		"foguete":
			combate.foguete_acertou(_v(e.p), rede.carro.centro().distance_to(_v(e.p)) < 2.5, str(e.estilo))
			estat.explosoes += 1
		"arde":
			if vitima:
				combate._arder(vitima)
		"dano":
			if vitima == rede.carro and autor:
				combate.atingido.emit(autor, float(e.d))
		"poder":
			if autor and combate.poderes:
				var pid := str(e.get("poder", ""))
				if pid != "":
					combate.poderes.tocar(pid, autor)
				estat.poderes += 1
				if is_inside_tree():
					var des := get_tree().root.get_node_or_null("Desempenho")
					if des and des.habilitado:
						des.marcar_evento("poder", str(e.id))
		"coleta":
			var esf := _esferas()
			var i := int(e.get("orb", -1))
			if autor and esf and i >= 0 and i < esf.esferas.size():
				var orb: Dictionary = esf.esferas[i]
				var meu: bool = autor == rede.carro
				esf.efeito_coleta.coletar((orb.no as Node3D).global_position, float(orb.raio), str(orb.categoria), orb.cor, autor, not meu)
				if meu:
					esf._hud_aviso("animar_coleta", orb.cor)
				estat.coletas += 1

func _physics_process(delta: float) -> void:
	if rede.modo != "servidor":
		return
	for s in _serras.values():
		if s.estado == ArmasTanuki.VOANDO:
			s.no.global_position = (s.no.global_position as Vector3).lerp(s.alvo, minf(delta * 25.0, 1.0))
	combate.tanuki.animar_serras(delta)
	for g in _granadas.values():
		g.no.global_position = (g.no.global_position as Vector3).lerp(g.alvo, minf(delta * 25.0, 1.0))
		g.no.rotate_x(10.0 * delta)
	var tanuki_no: Node3D = combate.tanuki
	for m in _minas.values():
		if is_instance_valid(m.no):
			var alpha := minf(delta * 25.0, 1.0)
			m.no.global_position = (m.no.global_position as Vector3).lerp(m.alvo_pos as Vector3, alpha)
			var q_atual: Quaternion = m.no.global_basis.get_rotation_quaternion()
			m.no.global_basis = Basis(q_atual.slerp(m.alvo_quat as Quaternion, alpha))
			if str(m.estado) == "grudada":
				m.fusivel = float(m.fusivel) + delta
			tanuki_no.atualizar_pulso(m, delta)
	var agora := Time.get_ticks_msec()
	for n in _rastros.keys():
		if agora > int(_rastros[n].ate):
			_rastros.erase(n)
	if combate.poderes:
		for c in _escudos.keys():
			if is_instance_valid(c):
				combate.poderes.apresentar(c, _escudos[c], delta)
			else:
				_escudos.erase(c)
