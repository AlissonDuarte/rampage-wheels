## Um bot: dirige e atira pelo mesmo caminho do jogador (mesmos botoes, mira, dispersao, recarga, nitro,
## setas, rampas e minimapa). O nivel muda so a qualidade da execucao, nunca a vida, o dano ou o carro.
extends "res://scripts/mira.gd"

# reacao s; erro de mira em graus; giro = quao rapido o olho acompanha; gas; visao m; folga = angulo para
# apertar o gatilho (graus); rajada = [atirando, parado] s; trava = distancia a partir da qual trava a mira
# (-1 nunca); antecipa = quanto compensa o movimento do alvo; foge = vida em que recua; esquiva = zigue-zague
const NIVEIS := {
	"facil": {"nome": "Fácil", "cor": Color("7ee081"), "reacao": 0.75, "erro": 7.0, "giro": 2.0, "gas": 0.65, "visao": 55.0, "folga": 14.0,
		"rajada": [0.7, 1.0], "trava": -1.0, "trava_t": 99.0, "trava_tol": 0.0, "trava_cone": 0.0, "busca_mun": 0.0, "antecipa": 0.0, "nitro": false, "mao": false, "setas": false, "minimapa": false, "foge": 0.0, "esquiva": 0.0, "poder": 2.0},
	"medio": {"nome": "Médio", "cor": Color("ffd23f"), "reacao": 0.42, "erro": 3.5, "giro": 4.0, "gas": 0.85, "visao": 75.0, "folga": 9.0,
		"rajada": [1.3, 0.55], "trava": 25.0, "trava_t": 0.8, "trava_tol": 0.25, "trava_cone": 4.0, "busca_mun": 0.25, "antecipa": 0.5, "nitro": true, "mao": false, "setas": false, "minimapa": true, "foge": 0.2, "esquiva": 0.0, "poder": 1.0},
	"dificil": {"nome": "Difícil", "cor": Color("ff8a3d"), "reacao": 0.22, "erro": 1.5, "giro": 8.0, "gas": 1.0, "visao": 95.0, "folga": 6.0,
		"rajada": [2.2, 0.25], "trava": 14.0, "trava_t": 0.5, "trava_tol": 0.35, "trava_cone": 5.0, "busca_mun": 0.40, "antecipa": 0.85, "nitro": true, "mao": true, "setas": true, "minimapa": true, "foge": 0.28, "esquiva": 0.35, "poder": 0.6},
	"ultra": {"nome": "Ultra", "cor": Color("ff3b6b"), "reacao": 0.08, "erro": 0.4, "giro": 16.0, "gas": 1.0, "visao": 130.0, "folga": 4.0,
		"rajada": [99.0, 0.0], "trava": 8.0, "trava_t": 0.35, "trava_tol": 0.5, "trava_cone": 5.0, "busca_mun": 0.40, "antecipa": 1.0, "nitro": true, "mao": true, "setas": true, "minimapa": true, "foge": 0.32, "esquiva": 0.7, "poder": 0.6},
}
# distancia de luta que cada arma prefere (m)
const DISTANCIA := {"chama": 2.0, "espingarda": 11.0, "metralha": 28.0, "missil": 40.0, "serra": 24.0, "mina": 0.0}
# poder Minas: o bot solta quando alguem vem atras a ate MINA_PERSEGUE m, ou logo depois de passar rente a um rival
const MINA_PERSEGUE := 22.0
const MINA_CONE := 0.55 # cos do angulo atras do carro
# Tanuki: lanca mina grudenta no alvo em alcance (pancada continua no corpo a corpo)
const MINA_INTERVALO := 1.1 # s entre dois lancamentos de mina do bot
const BOTS_BUSCAM_MUNICAO := true # liga/desliga busca de esfera vermelha com pouca municao

var nivel := "medio"
var alvo: Node3D
var _botoes := {}
var _ponto := Vector3.ZERO
var _presa := false
var _pensar := 0.0
var _visto := Vector3.ZERO # onde o bot acha que o alvo esta (atrasado pela reacao)
var _rumo := Vector3.ZERO # velocidade do alvo na ultima olhada
var _ve := false
var _erro := Vector3.ZERO
var _destino := Vector3.ZERO
var _ciclo := 0.0
var _parado := 0.0
var _re := 0.0
var _rampa_alvo: Array = [] # [ponta, sobe, ...] enquanto o bot acelera reto por uma rampa
var _rampa_decisao := {} # indice da rampa -> bool (sorteio 30% no medio)
var _encalhes := 0
var _desvio := Vector3.ZERO # ponto de contorno depois de encalhar
var _desvio_t := 0.0
var _marco := Vector3.ZERO # onde estava ha alguns segundos, para saber se saiu do lugar
var _marco_t := 0.0
var _travando := 0.0
var _trav_tol_bot := 0.0
var _relogio := 0.0
var _vida_antes := 0.0
var _apanhando := 0.0
var _lado := 1.0
var _mina_espera := 0.0

# caminho pelos andares (arena.tem_niveis)
var _rota := PackedVector4Array()
var _rota_i := 0
var _rota_t := 0.0
var _via := Vector3.INF # desvio de obstaculo grande
var _via_t := 0.0
var _saltando := false
var _pula := false
var _pula_t := 0.0
var _ronda := true # so em arena com andares: sem ninguem a vista, passeia pelos andares em vez de cacar quem esta longe
var _ronda_t := 25.0

func _ready() -> void:
	super()
	ativa = true
	process_physics_priority = -1 # decide antes de o carro andar
	_lado = 1.0 if randf() < 0.5 else -1.0
	_relogio = randf() * 10.0
	_vagar()

# ---------- o que o carro pergunta
func forca(acao: String) -> float:
	return _botoes.get(acao, 0.0)

func travada() -> bool:
	return _presa and not carro.morto

func destino() -> Vector3:
	return _ponto

## Rodopio: o ponto para onde o bot olha gira junto, e ele o traz de volta no ritmo do nivel.
func arrastar(angulo: float) -> void:
	super(angulo)
	_ponto = carro.centro() + (_ponto - carro.centro()).rotated(Vector3.UP, angulo)

# ---------- decisao
func _physics_process(delta: float) -> void:
	super(delta)
	_botoes.clear()
	_relogio += delta
	if carro.morto:
		alvo = null
		travado = null
		_presa = false
		_vida_antes = 0.0
		return
	var n: Dictionary = NIVEIS[nivel]
	var arma: String = carro.MODELOS[carro.modelo].arma
	if carro.vida < _vida_antes:
		_apanhando = 1.5
	_vida_antes = carro.vida
	_apanhando = maxf(_apanhando - delta, 0.0)
	_pensar -= delta
	if _pensar <= 0.0:
		_pensar = n.reacao * randf_range(0.8, 1.2)
		_olhar(n)
	if alvo and (not is_instance_valid(alvo) or alvo.morto):
		alvo = null
		travado = null
	_atirar(delta, n, arma)
	_dirigir_bot(delta, n, arma)

func _ve_alguem(a: Node3D) -> bool:
	var raio := PhysicsRayQueryParameters3D.create(carro.centro() + Vector3.UP, a.centro() + Vector3.UP * 0.3)
	raio.exclude = [carro.get_rid()]
	var bate := carro.get_world_3d().direct_space_state.intersect_ray(raio)
	return not bate or bate.collider == a

## Escolhe o alvo so com o que um jogador saberia: o que esta a vista e quem o minimapa expoe.
func _olhar(n: Dictionary) -> void:
	var melhor: Node3D = null
	var nota := INF
	var visivel := false
	for a in combate.todos():
		if a == carro or a.morto or Poderes.oculto_para(a, carro.centro()) or Poderes.esta_fantasma(a):
			continue
		var d: float = carro.centro().distance_to(a.centro())
		var ve: bool = d < n.visao and _ve_alguem(a)
		var exposto: bool = n.minimapa and a.vida > a.vida_max * 0.8
		if not ve and not exposto:
			continue
		var valor: float = d + (0.0 if ve else 60.0)
		if nivel == "dificil" or nivel == "ultra": # prefere quem esta para cair
			valor -= (1.0 - a.vida / a.vida_max) * (45.0 if nivel == "ultra" else 25.0)
		if a == alvo:
			valor -= 12.0 # nao fica trocando
		if valor < nota:
			nota = valor
			melhor = a
			visivel = ve
	if melhor != alvo:
		_travando = 0.0
		travado = null
	alvo = melhor
	_ve = visivel
	if alvo:
		_visto = alvo.centro()
		var v: Variant = alvo.get("velocity")
		_rumo = v if v != null else Vector3.ZERO
		var fora: float = carro.centro().distance_to(_visto) * tan(deg_to_rad(n.erro))
		_erro = Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)) * fora

func _atirar(delta: float, n: Dictionary, arma: String) -> void:
	_presa = false
	if arma == "mina":
		_minar(delta, n)
		return
	if alvo == null:
		_ponto = _ponto.lerp(carro.centro() - carro.global_basis.z * 20.0, 1.0 - exp(-3.0 * delta))
		return
	var dados: Dictionary = carro.MODELOS[carro.modelo]
	var dist: float = carro.centro().distance_to(alvo.centro())
	# leva em conta o tempo do projetil e o atraso de quem esta olhando
	var voo: float = dist / dados.tiro_vel
	var quer: Vector3 = _visto + _rumo * (voo + n.reacao * 0.5) * n.antecipa + _erro
	_ponto = _ponto.lerp(quer, 1.0 - exp(-n.giro * delta))
	_presa = n.trava >= 0.0 and dist > n.trava and _ve
	var alcance_max: float = dados.alcance_tiro * Poderes.fator_alcance(carro)
	if arma == "missil":
		alcance_max = minf(alcance_max, Poderes.TETO_ALCANCE_MISSIL)
	if not _ve or dist > alcance_max * (0.9 if arma == "chama" else 1.0):
		_travando = 0.0
		_trav_tol_bot = 0.0
		travado = null
		return
	var cano: Vector3 = -carro._torre.global_basis.z
	var para: Vector3 = _ponto - carro.centro()
	var erro_cano := rad_to_deg(Vector2(cano.x, cano.z).angle_to(Vector2(para.x, para.z)))
	# foguete: trava justa por nivel (cone, tempo e tolerancia em NIVEIS)
	if arma == "missil" and float(n.trava) >= 0.0:
		if absf(erro_cano) < float(n.trava_cone):
			_travando += delta
			_trav_tol_bot = float(n.trava_tol)
			if _travando >= float(n.trava_t):
				travado = alvo
		elif travado != null:
			_trav_tol_bot -= delta
			if _trav_tol_bot <= 0.0:
				_travando = 0.0
				travado = null
		else:
			_travando = 0.0
	else:
		_travando = 0.0
		_trav_tol_bot = 0.0
		travado = null
	_ciclo = fposmod(_ciclo + delta, n.rajada[0] + n.rajada[1])
	var folga: float = n.folga * (2.5 if arma == "chama" or arma == "espingarda" else 1.0)
	if _ciclo < n.rajada[0] and absf(erro_cano) < folga:
		_botoes["atirar"] = 1.0

## So usa o que um jogador veria: carros a vista (as minas dos outros ficam ocultas para ele tambem).
func rival_atras() -> bool:
	var tras: Vector3 = carro.global_basis.z
	for a in combate.todos():
		if a == carro or a.morto or Poderes.esta_fantasma(a) or Poderes.oculto_para(a, carro.centro()):
			continue
		var d: Vector3 = a.global_position - carro.global_position
		var dist := d.length()
		if dist > MINA_PERSEGUE or dist < 1.0:
			continue
		var atras := Vector3(d.x, 0, d.z).normalized().dot(tras)
		if atras > MINA_CONE or (dist < 7.0 and atras > 0.0):
			return true
	return false

## Tanuki: mira no alvo com antecipacao e lanca a mina grudenta quando esta em alcance.
func _minar(delta: float, n: Dictionary) -> void:
	travado = null
	_mina_espera = maxf(_mina_espera - delta, 0.0)
	if alvo == null:
		_ponto = _ponto.lerp(carro.centro() - carro.global_basis.z * 20.0, 1.0 - exp(-3.0 * delta))
		return
	var dados: Dictionary = carro.MODELOS[carro.modelo]
	var dist: float = carro.centro().distance_to(alvo.centro())
	var voo: float = dist / maxf(float(dados.tiro_vel), 1.0)
	var quer: Vector3 = _visto + _rumo * (voo + float(n.reacao) * 0.5) * float(n.antecipa) + _erro
	_ponto = _ponto.lerp(quer, 1.0 - exp(-float(n.giro) * delta))
	if not _ve or _mina_espera > 0.0 or carro.municao <= 0:
		return
	var alcance_max: float = float(dados.alcance_tiro) * Poderes.fator_alcance(carro)
	if dist > alcance_max or dist < 2.0:
		return
	var para_mira: Vector3 = _ponto - carro.centro()
	var para_alvo: Vector3 = quer - carro.centro()
	var erro_mira := absf(rad_to_deg(Vector2(para_mira.x, para_mira.z).angle_to(Vector2(para_alvo.x, para_alvo.z))))
	if erro_mira < maxf(float(n.folga) * 1.6, 8.0):
		_mina_espera = MINA_INTERVALO * randf_range(0.85, 1.35) + float(n.reacao)
		_botoes["atirar"] = 1.0

func _vagar() -> void:
	_destino = combate.arena.ponto_de_ronda()
	_rota_t = 0.0

## Arena com andares: o ponto da vez no caminho ate a meta (w = 1: trecho de salto, pe embaixo e reto).
func _pela_rota(delta: float, pos: Vector3, meta: Vector3, vel: float) -> Vector4:
	var arena: Node3D = combate.arena
	_rota_t -= delta
	_pula_t -= delta
	if _pula_t <= 0.0: # de tempos em tempos resolve se vai topar saltos
		_pula_t = 12.0
		_pula = nivel == "dificil" or nivel == "ultra" or (nivel == "medio" and randf() < 0.3)
	var no_ar: bool = not carro.is_on_floor()
	if _rota_t <= 0.0 and not no_ar and not _saltando:
		_rota_t = randf_range(1.0, 1.5)
		_rota_i = 0
		_rota = PackedVector4Array() if arena.reto(pos, meta) else arena.caminho(pos, meta, _pula)
	if _rota.size() < 2:
		_saltando = false
		return Vector4(meta.x, meta.y, meta.z, 0)
	# em que trecho esta: o mais perto entre o da vez e os dois seguintes
	var melhor := INF
	var perto := pos
	for i in range(_rota_i, mini(_rota_i + 3, _rota.size() - 1)):
		if _saltando and i > _rota_i and _rota[i].w < 0.5:
			break
		var q := Geometry3D.get_closest_point_to_segment(pos, _p3(_rota[i]), _p3(_rota[i + 1]))
		var d := q.distance_squared_to(pos)
		if d < melhor - 0.01:
			melhor = d
			perto = q
			_rota_i = i
	var fim := _rota[_rota_i + 1]
	if fim.w > 0.5: # corrida ou voo
		_saltando = true
		var reta := (_p3(fim) - _p3(_rota[_rota_i])).normalized()
		if _rota[_rota_i].w > 0.5 and not no_ar and pos.distance_to(_p3(_rota[_rota_i])) > 6.0: # pousou
			if not arena.mesmo_nivel(pos.y, fim.y): # nao chegou no andar de cima: por um tempo, vai pela rampa
				_pula = false
				_pula_t = 25.0
			_saltando = false
			_rota_t = 0.0
		elif melhor > 100.0 or _re > 0.0:
			_saltando = false
			_rota_t = 0.0
		var frente := perto + reta * 14.0
		return Vector4(frente.x, frente.y, frente.z, 1)
	_saltando = false
	if melhor > 400.0:
		_rota_t = 0.0
	var falta := 11.0 + vel * 0.5
	var i := _rota_i
	while i < _rota.size() - 1:
		var ate := _p3(_rota[i + 1])
		var d := perto.distance_to(ate)
		if d >= falta or _rota[i + 1].w > 0.5:
			perto = perto.move_toward(ate, falta)
			return Vector4(perto.x, perto.y, perto.z, 0)
		falta -= d
		perto = ate
		i += 1
	return Vector4(meta.x, meta.y, meta.z, 0)

static func _p3(v: Vector4) -> Vector3:
	return Vector3(v.x, v.y, v.z)

## Quanto da para andar nesta direcao (graus, positivo = direita): um raio por lado do carro.
func _livre(graus: float, alcance: float) -> float:
	var dir := -carro.global_basis.z
	dir.y = 0.0
	dir = dir.normalized().rotated(Vector3.UP, -deg_to_rad(graus))
	var lado := dir.cross(Vector3.UP)
	var meia: float = carro.MODELOS[carro.modelo].raio_corpo
	var fora: Array[RID] = []
	for a in combate.todos():
		fora.append(a.get_rid())
	var livre := alcance
	for s in [-meia, meia]:
		var de: Vector3 = carro.global_position + Vector3(0, 0.7, 0) + lado * s
		var raio := PhysicsRayQueryParameters3D.create(de, de + dir * alcance)
		raio.exclude = fora
		var bate := carro.get_world_3d().direct_space_state.intersect_ray(raio)
		if bate and bate.normal.y < 0.6: # rampa nao e parede
			livre = minf(livre, de.distance_to(bate.position))
	return livre

func _dirigir_bot(delta: float, n: Dictionary, arma: String) -> void:
	var pos := carro.global_position
	var vel := Vector2(carro.velocity.x, carro.velocity.z).length()
	var meta := _destino
	var andares: bool = combate.arena.tem_niveis()
	var foge: bool = alvo != null and carro.vida < carro.vida_max * n.foge
	var dist := INF
	if alvo:
		dist = pos.distance_to(alvo.global_position)
	if andares:
		_ronda_t -= delta
		if _ronda_t <= 0.0:
			_ronda_t = randf_range(20.0, 35.0)
			_ronda = randf() < 0.65
	if alvo and not (andares and _ronda and dist > (150.0 if _ve else 90.0)):
		var quer: float = DISTANCIA[arma]
		# Tanuki sem serra (recarregando): parte para a batida, que solta a granada
		var investe: bool = arma == "serra" and carro.municao <= 0 and _ve and not foge and dist < 35.0 and nivel != "facil"
		if foge:
			meta = pos + (pos - alvo.global_position).normalized() * 50.0
		elif arma == "chama" or investe or dist > quer * 1.3 or not _ve or nivel == "facil":
			meta = alvo.global_position
		else: # rodeia o alvo na distancia da arma
			var fora := (pos - alvo.global_position).normalized().rotated(Vector3.UP, 0.7 * _lado)
			meta = alvo.global_position + fora * quer
		if andares and (foge or (_ve and arma != "chama" and not combate.arena.mesmo_nivel(pos.y, alvo.global_position.y))):
			meta.y = pos.y # foge ou rodeia no proprio andar
		if meta.length() > combate.arena.raio() - 20.0: # nao foge contra o paredao
			meta = meta.normalized().rotated(Vector3.UP, 0.8 * _lado) * (combate.arena.raio() - 40.0)
	elif Vector2(pos.x - _destino.x, pos.z - _destino.z).length() < 14.0 and combate.arena.mesmo_nivel(pos.y, _destino.y):
		_vagar()

	# busca esfera vermelha ativa se municao baixa e nenhum rival a <= 40 m (BALANCEAMENTO_BUGGY.md §1)
	if BOTS_BUSCAM_MUNICAO and float(n.busca_mun) > 0.0 and not foge and dist > 40.0 and carro.poder != null and carro.poder.vazio():
		var dm: Dictionary = carro.MODELOS[carro.modelo]
		var total_max: float = float((int(dm.municao) + int(dm.reserva)) * int(dm.pentes))
		if total_max > 0.0 and float(int(carro.municao) + carro.reserva_total()) / total_max <= float(n.busca_mun):
			var cena: Node = get_tree().current_scene if get_tree() else null
			if cena == null and combate != null:
				cena = combate.get_parent()
			var esf_node: Node = cena.get("esferas_poder") if cena != null else null
			if esf_node != null:
				var melhor_pos := Vector3.ZERO
				var menor_d := 150.0
				for orb in esf_node.esferas:
					if orb.ativa and str(orb.categoria) == Poderes.VERMELHO:
						var od: float = pos.distance_to((orb.no as Node3D).global_position)
						if od < menor_d:
							menor_d = od
							melhor_pos = (orb.no as Node3D).global_position
				if menor_d < 150.0:
					meta = melhor_pos
					if andares:
						meta.y = combate.arena.altura_em(meta.x, meta.z, meta.y)

	var na_rampa := false
	var na_rota := false
	if andares:
		var passo := _pela_rota(delta, pos, meta, vel)
		meta = _p3(passo)
		na_rampa = passo.w > 0.5
		na_rota = _rota.size() > 1

	# caminho longo: passa por uma faixa de setas que esteja na frente
	if n.setas and carro.turbo <= 0.0 and pos.distance_to(meta) > 55.0:
		for t in combate.arena._turbos:
			var ate := Vector3(t[0].x, pos.y, t[0].y) - pos
			if combate.arena.mesmo_nivel(pos.y, t[2]) and ate.length() < 30.0 and ate.normalized().dot((meta - pos).normalized()) > 0.85 and ate.normalized().dot(Vector3(t[1].x, 0, t[1].y)) > 0.7:
				meta = pos + ate
				break

	# faixa de setas contra o caminho freia: passa por fora dela (o facil nao repara; colado no alvo nao vale o desvio)
	if nivel != "facil" and _rampa_alvo.is_empty() and dist > 25.0 and not na_rampa:
		var aqui := Vector2(pos.x, pos.z)
		var ate_meta := Vector2(meta.x, meta.z) - aqui
		var rumo := ate_meta.normalized()
		for t in combate.arena._turbos:
			var d: Vector2 = t[0] - aqui
			var falta := d.dot(rumo)
			if combate.arena.mesmo_nivel(pos.y, t[2]) and falta > 0.0 and falta < minf(32.0, ate_meta.length()) and absf(d.cross(rumo)) < 6.0 and rumo.dot(t[1]) < -carro.SETA_LIMIAR:
				var lateral: Vector2 = (t[1] as Vector2).orthogonal()
				var lado_perto := signf((aqui - t[0]).dot(lateral))
				var fora: Vector2 = t[0] + lateral * (lado_perto if lado_perto != 0.0 else _lado) * 7.5
				meta = Vector3(fora.x, pos.y, fora.y)
				break

	# uso de rampas em caminho longo (RAMPAS.md §7): facil nunca, medio 30%, dificil/ultra sempre
	if not na_rota and nivel != "facil" and carro.vida >= carro.vida_max * 0.40 and (travado == null or dist >= 25.0):
		var p2 := Vector2(pos.x, pos.z)
		if not _rampa_alvo.is_empty():
			var d_ponta: float = (p2 - _rampa_alvo[0]).dot(_rampa_alvo[1])
			var lat: float = absf((p2 - _rampa_alvo[0]).cross(_rampa_alvo[1]))
			if d_ponta > 4.0 or lat > 9.0 or d_ponta < -55.0:
				_rampa_alvo = []
			else:
				var alvo_pt: Vector2 = _rampa_alvo[0] if d_ponta < 0.0 else _rampa_alvo[0] + _rampa_alvo[1] * 8.0
				meta = Vector3(alvo_pt.x, pos.y, alvo_pt.y)
				na_rampa = true
		elif pos.distance_to(meta) > 60.0:
			var meta2 := Vector2(meta.x, meta.z)
			for idx in combate.arena._pontas.size():
				var r: Array = combate.arena._pontas[idx]
				var pe: Vector2 = r[0] - r[1] * 16.0
				var dist_pe := p2.distance_to(pe)
				if dist_pe > 45.0 or not combate.arena.mesmo_nivel(pos.y, r[3] - 5.6):
					continue
				var dir_ponta: Vector2 = (r[0] - p2).normalized()
				if dir_ponta.angle_to(r[1]) > deg_to_rad(12.0) or (meta2 - r[0]).dot(r[1]) <= 0.0:
					continue
				if nivel == "medio":
					if not _rampa_decisao.has(idx):
						_rampa_decisao[idx] = randf() < 0.30
					if not _rampa_decisao[idx]:
						continue
				_rampa_alvo = r
				meta = Vector3(pe.x, pos.y, pe.y)
				na_rampa = true
				break
	else:
		_rampa_alvo = []

	# mapa fechado: com obstaculo no meio, vai pelo ponto de passagem (revisto 4 vezes por segundo)
	if not na_rampa and not andares:
		_via_t -= delta
		if _via_t <= 0.0:
			_via_t = 0.25
			var reto := Vector2(meta.x, meta.z)
			var p: Vector2 = combate.arena.desvio(Vector2(pos.x, pos.z), reto)
			_via = Vector3(p.x, pos.y, p.y) if p != reto else Vector3.INF
		if _via.is_finite():
			meta = _via

	# encalhado: contorna por um ponto ao lado; sem sair do lugar por muito tempo, volta a base (tecla R)
	if _desvio_t > 0.0:
		_desvio_t -= delta
		meta = _desvio
	_marco_t += delta
	if _marco_t > 9.0:
		if pos.distance_to(_marco) < 6.0:
			if andares and alvo and _ve and dist < 30.0: # nao esta preso: roda em volta do rival; abre distancia
				_desvio = combate.arena.via_perto(pos + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * 45.0)
				_desvio_t = 3.0
			else:
				_botoes["reiniciar"] = 1.0
			_vagar()
		_marco = pos
		_marco_t = 0.0

	var local: Vector3 = carro.global_basis.inverse() * (meta - pos)
	var ang := atan2(local.x, -local.z) # positivo = para a direita
	var giro := clampf(ang * 2.2, -1.0, 1.0)
	var gas: float = n.gas

	# desvio: entre varias direcoes, a mais livre e mais perto da que leva a meta (reto na rampa)
	var alcance := clampf(6.0 + vel * (0.3 if nivel == "facil" else 0.6), 7.0, 26.0)
	var meio := _livre(0.0, alcance)
	var quer_graus := clampf(rad_to_deg(ang), -90.0, 90.0)
	if na_rampa:
		gas = 1.0
		giro = clampf(ang * 1.6, -0.35, 0.35)
	elif meio < alcance or (absf(quer_graus) > 8.0 and _livre(quer_graus, alcance) < alcance):
		var melhor := -INF
		var escolha := 0.0
		for graus in [-90.0, -60.0, -35.0, -16.0, 0.0, 16.0, 35.0, 60.0, 90.0]:
			var valor := _livre(graus, alcance) / alcance * 2.0 - absf(graus - quer_graus) / 90.0 + (0.05 if graus * _lado > 0.0 else 0.0)
			if valor > melhor:
				melhor = valor
				escolha = graus
		giro = clampf(escolha / 30.0, -1.0, 1.0)
		if meio < alcance * 0.5 and vel > 10.0:
			gas *= 0.35
	elif absf(ang) > 1.1 and vel > 14.0:
		gas *= 0.35
		if n.mao and absf(ang) > 1.7:
			_botoes["derrapar"] = 1.0

	if _apanhando > 0.0 and n.esquiva > 0.0 and arma != "chama":
		giro = clampf(giro + sin(_relogio * 3.4) * n.esquiva, -1.0, 1.0)

	# perto e desalinhado: alivia, senao fica dando voltas em torno do alvo sem nunca apontar para ele
	if dist < 40.0 and not foge and not na_rota and absf(ang) > 0.45 and vel > 11.0 and not (arma == "serra" and carro.municao <= 0):
		gas = 0.0
		if vel > 18.0:
			_botoes["frear"] = 0.7

	# encalhou: da re virando para o outro lado
	if _re > 0.0:
		_re -= delta
		_botoes["frear"] = 1.0
		giro = _lado
	else:
		if vel < 1.5 and gas > 0.3:
			_parado += delta
		else:
			_parado = maxf(_parado - delta, 0.0)
		if _parado > 1.1:
			_parado = 0.0
			_re = 1.3
			_lado = -_lado
			_encalhes += 1
			_desvio = pos + carro.global_basis.x * _lado * 22.0 + carro.global_basis.z * 8.0
			_desvio_t = 3.5
			if andares: # volta para o meio da rua ou da pista e refaz o caminho
				_desvio = combate.arena.via_perto(pos + carro.global_basis.z * 16.0)
				_re = 1.7
				_desvio_t = 2.6
				_rota_t = 0.0
				_saltando = false
			if _encalhes % 2 == 0:
				_vagar()
		_botoes["acelerar"] = gas
		if n.nitro and carro.nitro > 25.0 and absf(ang) < 0.25 and meio >= alcance and (foge or dist > 35.0):
			_botoes["nitro"] = 1.0
	# mordido: passado o susto, vira contra o rodopio (o facil nao sabe)
	if nivel != "facil" and carro.tempo_rodando() > n.reacao:
		giro = carro.rodopio()
	_botoes["direita"] = maxf(giro, 0.0)
	_botoes["esquerda"] = maxf(-giro, 0.0)
