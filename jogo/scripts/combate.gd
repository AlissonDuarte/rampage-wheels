## Tiros, dano, explosoes e os carros-alvo de treino.
extends Node3D

signal atingido(autor: Node3D, dano: float) # o carro do jogador levou dano de alguem
signal abatido(autor: Node3D, vitima: Node3D, arma: String) # alguem destruiu um carro (arma: missil, espingarda, metralha, chama, batida, dentes, granada, mina)
const Explosao := preload("res://scripts/explosao.gd")
const Skins := preload("res://scripts/skins.gd")
const Inimigo := preload("res://scripts/inimigo.gd")
const Som := preload("res://scripts/som.gd")
const Destrocos := preload("res://scripts/destrocos.gd")
const EfeitosTiro := preload("res://scripts/efeitos_tiro.gd")
const Superficies := preload("res://scripts/superficies.gd")
const Poderes := preload("res://scripts/poderes.gd")
const RENASCE := 5.0 # segundos (GDD)
const NITRO_POR_DANO := 0.7 # quanto da barra cada ponto de dano da

var autoridade_remota := false
var carro: CharacterBody3D
var arena: Node3D
var inimigos: Array = []
var poderes: Node # efeitos_poder.gd: escudo, tiro forte, fantasma, iscas (pode ser nulo)
var som := Som.new()
# tipo: [X = comeca a cair (m), Y = toca o chao (m), dano cheio ate (m), fracao do dano em Y]
const BALISTICA := {
	"metralha": [70.0, 110.0, 25.0, 0.35],
	"chumbo": [42.0, 60.0, 12.0, 0.3],
	"missil": [105.0, 170.0, 0.0, 1.0],
	"chama": [0.0, 10.0, 5.0, 0.4], # nao e projetil: Y e o alcance do fogo
}
# Splash (dano por proximidade, BALANCEAMENTO_BUGGY.md §2): constantes ajustaveis.
const SPLASH_NUCLEO := 0.25 # fracao do raio com 100% do dano (medida ate a lataria)
const SPLASH_BORDA := 0.70 # fracao do dano na borda do raio (queda linear a partir do nucleo)
const SPLASH_ESCALA := 1.0 # multiplicador global de ajuste fino
const SPLASH_AUTODANO := 0.0 # 0 = sem autodano para quem atirou
const FOGUETE_SPLASH_RAIO := 2.5 # m medidos ate a lataria
# Teleguiado do foguete (BALANCEAMENTO_BUGGY.md §3).
const HOMING_GIRO_RAD := 3.2 # rad/s maximo (~183 graus/s, raio ~25 m a 80 m/s)
const HOMING_SAIDA_RETA := 0.12 # s saindo reto antes de curvar
const HOMING_CONE_COS := 0.1736 # cos(80 graus): perde trava se sair do cone
const HOMING_PERDA_VISAO := 0.5 # s sem linha de visao para perder trava
const HOMING_VISAO_INTERVALO := 1.0 / 15.0 # 15 Hz (barato no mobile)
const ImpactoFoguete := preload("res://scripts/impacto_foguete.gd")
const Susto := preload("res://scripts/susto.gd")
const Faiscas := preload("res://scripts/faiscas.gd")
var faiscas := Faiscas.new()
var susto := Susto.new()
var destrocos := Destrocos.new()
var vfx := EfeitosTiro.new()
var _tiros: Array = [] # {pos, vel, tipo, rastro, dano, autor, alvo, resta, passou}
var _consulta := PhysicsRayQueryParameters3D.new()
const Labareda := preload("res://scripts/labareda.gd")
const DENTES_DANO := 1.9 # dano por m/s na dentada (a batida comum da 1.4)
const DENTES_TROCO := 0.15 # o que volta para quem mordeu (na batida comum, 0.5)
const RAIO_CARRO := 1.1
const NITRO_POR_FOGO := 0.35 # o fogo tira muita vida por segundo: com 0.7 o nitro nunca acabaria
var _fogos := {} # carro -> labaredas
var _batida := {} # par de carros -> descanso entre duas batidas
const Metricas := preload("res://scripts/metricas.gd")
var metricas := Metricas.new()
var telemetria: Object = null # gancho opcional usado apenas por testes/precisao_armas.gd
const ArmasTanuki := preload("res://scripts/armas_tanuki.gd")
var tanuki := ArmasTanuki.new() # minas e granada de pancada do Tanuki

func _ready() -> void:
	tanuki.combate = self
	add_child(tanuki)
	metricas.combate = self
	add_child(metricas)
	susto.combate = self
	add_child(susto)
	add_child(faiscas)
	add_child(som)
	add_child(destrocos)
	vfx.jogador = carro
	add_child(vfx)
	var movel_som: bool = preload("res://scripts/mobile.gd").ativo()
	var nos_fog := vfx.nos_foguete()
	var limite_fog := mini(6, nos_fog.size()) if movel_som else nos_fog.size()
	for idx in limite_fog: # o chiado acompanha o foguete; toca e para com ele
		var voo := AudioStreamPlayer3D.new()
		som.ajustar(voo, "foguete_voo")
		nos_fog[idx].add_child(voo)

## Carros de treino a frente da base: parados, giram a torre e atiram de volta.
func criar_alvos() -> void:
	var base: Transform3D = arena.pontos_de_partida()[0]
	var frente := -base.basis.z
	var lado := base.basis.x
	var lista := [[30.0, 10.0, 0], [46.0, -12.0, 1], [66.0, 13.0, 1], [88.0, -5.0, 0]]
	for d in lista:
		var p: Vector3 = base.origin + frente * d[0] + lado * d[1]
		p.y = arena.altura(p.x, p.z)
		var alvo := Inimigo.new()
		alvo.combate = self
		alvo.tipo = d[2]
		alvo.nome = "Treino %d" % (inimigos.size() + 1)
		alvo.transform = Transform3D(base.basis.rotated(Vector3.UP, PI + d[1] * 0.02), p)
		add_child(alvo)
		inimigos.append(alvo)
	for onde in arena.tocaias():
		var tocaia := Inimigo.new()
		tocaia.combate = self
		tocaia.tipo = 1
		tocaia.nome = "Tocaia"
		tocaia.position = onde
		tocaia.rotation.y = PI * 0.5
		add_child(tocaia)
		inimigos.append(tocaia)

func remover_alvos() -> void:
	for a in inimigos:
		a.queue_free()
		_fogos.erase(a)
	inimigos.clear()
	_tiros.clear()
	vfx.limpar()
	tanuki.limpar()

## Todos os carros da partida: o jogador, os bots ou os alvos de treino.
func todos() -> Array:
	return [carro] + inimigos

func eh_carro(no: Object) -> bool:
	return no != null and (no == carro or inimigos.has(no))

## Na arena com andares a mira automatica nao puxa para quem esta do outro lado de uma laje ou parede.
func _tiro_livre(origem: Vector3, a: Node3D, quem: Node3D) -> bool:
	if not arena or not arena.has_method("tem_niveis") or not arena.tem_niveis():
		return true
	var raio := PhysicsRayQueryParameters3D.create(origem, a.centro() + Vector3.UP * 0.3)
	if quem is CollisionObject3D:
		raio.exclude = [quem.get_rid()]
	var bate := get_world_3d().direct_space_state.intersect_ray(raio)
	return not bate or bate.collider == a or eh_carro(bate.collider)

## Alvo vivo mais proximo dentro do alcance e do angulo (graus para cada lado).
func alvo_para(origem: Vector3, frente: Vector3, alcance: float, angulo: float, quem: Node3D = null) -> Node3D:
	var melhor: Node3D = null
	var menor := alcance
	for a in todos():
		if a.morto or a == (quem if quem else carro) or Poderes.oculto_para(a, origem) or Poderes.esta_fantasma(a):
			continue
		var d: Vector3 = a.centro() - origem
		var dist := d.length()
		if dist < menor and rad_to_deg(frente.angle_to(Vector3(d.x, 0, d.z))) <= angulo and _tiro_livre(origem, a, quem if quem else carro):
			menor = dist
			melhor = a
	if poderes: # as iscas dos outros enganam a mira automatica quando estao mais perto
		for i in poderes.iscas_de_outros(quem if quem else carro):
			var di: Vector3 = i.centro() - origem
			if di.length() < menor and rad_to_deg(frente.angle_to(Vector3(di.x, 0, di.z))) <= angulo and _tiro_livre(origem, i, quem if quem else carro):
				menor = di.length()
				melhor = i
	return melhor

func disparar(autor: CollisionObject3D, de: Vector3, direcao: Vector3, tipo: String, velocidade: float, dano: float, alvo: Node3D = null, duracao := 2.5) -> void:
	var b: Array = BALISTICA[tipo]
	var mira_autor: Variant = autor.get("mira") # jogador e bots: mesma regra de dispersao
	if alvo == null and mira_autor: # o foguete travado nao espalha
		direcao = mira_autor.espalhar(direcao)
	metricas.tiro(autor)
	var mult := Poderes.fator_alcance(autor)
	var x_queda: float = b[0] * mult
	var y_max: float = b[1] * mult
	if tipo == "missil" and x_queda > Poderes.TETO_ALCANCE_MISSIL:
		x_queda = Poderes.TETO_ALCANCE_MISSIL
		y_max = minf(y_max, Poderes.TETO_ALCANCE_MISSIL * 1.35)
	var queda := _gravidade_da_queda(de, direcao, velocidade, x_queda, y_max)
	duracao = minf(duracao * mult, y_max * 1.15 / velocidade) # alcance maximo (cresce junto com Tiro aprimorado/Sobrecarga)
	var rastro := vfx.rastro(tipo, de, direcao, velocidade, duracao, autor, Vector2(x_queda, queda))
	var tiro_d := {"pos": de, "vel": direcao * velocidade, "tipo": tipo, "rastro": rastro, "dano": dano, "autor": autor, "alvo": alvo if tipo == "missil" else null, "resta": duracao, "passou": false,
		"de": de, "dir": direcao, "v": velocidade, "idade": 0.0, "queda": queda, "alcance_mult": mult, "sem_visao": 0.0, "visao_cd": 0.0}
	_tiros.append(tiro_d)
	if telemetria:
		telemetria.registrar_tiro(tiro_d)

## Gravidade que, ligada a partir de X metros, faz o tiro tocar o chao por volta de Y metros.
func _gravidade_da_queda(de: Vector3, dir: Vector3, v: float, x: float, y: float) -> float:
	var em_x := de + dir * x
	var bate := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(em_x + Vector3.UP, em_x + Vector3.DOWN * 200.0))
	var altura: float = em_x.y - bate.position.y if bate else 2.0
	var t := (y - x) / v
	return clampf(2.0 * (maxf(altura, 1.0) + dir.y * v * t) / (t * t), 2.0, 600.0)

## O dano cai com a distancia percorrida desde quem atirou (o do foguete nao).
func dano_a(tipo: String, dano: float, distancia: float, mult := 1.0) -> float:
	var b: Array = BALISTICA[tipo]
	return dano * lerpf(1.0, b[3], clampf((distancia - b[2] * mult) / ((b[1] - b[2]) * mult), 0.0, 1.0))

## Tiro inversor: o primeiro tiro de quem o armou que acertar um carro inverte os controles dele.
func tiro_inversor(autor: Node3D, alvo: Node3D) -> void:
	if not is_instance_valid(autor) or not is_instance_valid(alvo) or alvo == autor or alvo.morto or not alvo.has_method("inverter_controles"):
		return
	var poder: Variant = autor.get("poder")
	if poder and poder.consumir_armado("tiro_inversor"):
		alvo.inverter_controles(float(Poderes.PODERES["tiro_inversor"].inverte))

func causar(alvo: Node3D, dano: float, autor: Node3D, nitro := NITRO_POR_DANO, arma := "") -> float:
	if autoridade_remota:
		return 0.0
	if alvo.morto or alvo == autor or (autor is Inimigo and alvo is Inimigo):
		return 0.0 # sem fogo amigo entre os carros de treino
	if poderes:
		dano = poderes.ajustar_dano(alvo, dano, autor)
		if dano <= 0.0:
			return 0.0
	var real := minf(dano, alvo.vida)
	alvo.receber(real)
	if alvo.morto and real > 0.0:
		abatido.emit(autor, alvo, arma)
		if telemetria:
			telemetria.registrar_morte(autor, alvo, arma)
	metricas.dano(autor, alvo, real)
	if alvo == carro and real > 0.0:
		atingido.emit(autor, real)
	for c in [autor, alvo]: # nitro enche para quem bate e para quem apanha
		if not c is Inimigo:
			c.nitro = minf(c.nitro + real * nitro, 100.0)
	return real

## Encontrao: os dois se machucam, mais quem leva a pancada. velocidade = a de aproximacao entre os
## dois; lado = quanto o lado atingido do carro que bateu agrava o dano dele.
func batida(alvo: Node3D, velocidade: float, normal := Vector3.ZERO, ponto := Vector3.ZERO, lado := 1.0, autor: Node3D = null) -> void:
	if autoridade_remota:
		return
	if autor == null:
		autor = carro
	var par := [autor.get_instance_id(), alvo.get_instance_id()]
	par.sort()
	if _batida.has(par) or velocidade < 4.0 or alvo.morto or autor.morto:
		return
	_batida[par] = 0.8
	if velocidade < 8.0: # encostao: faz barulho mas nao machuca
		return
	# Tanuki: quem bateu de verdade empurra o alvo e solta a granada (o dano da batida segue normal)
	for par_pancada in [[autor, alvo], [alvo, autor]]:
		var bate_q: Node3D = par_pancada[0]
		if bate_q.get("modelo") != null and bate_q.MODELOS[bate_q.modelo].get("pancada", false):
			tanuki.pancada(bate_q, par_pancada[1])
	# os dentes valem para quem estiver de bico, seja qual for o carro que percebeu a batida primeiro
	for par_mordida in [[autor, alvo, normal], [alvo, autor, -normal]]:
		var quem: Node3D = par_mordida[0]
		var vitima: Node3D = par_mordida[1]
		if quem.get("modelo") != null and quem.MODELOS[quem.modelo].get("dentes", false) and dentada(quem, vitima, velocidade, par_mordida[2], ponto):
			metricas.batida(quem, causar(vitima, velocidade * DENTES_DANO, quem, NITRO_POR_DANO, "dentes"))
			metricas.batida(vitima, causar(quem, velocidade * DENTES_TROCO * (lado if quem == autor else 1.0), vitima, NITRO_POR_DANO, "dentes"))
			return
	metricas.batida(autor, causar(alvo, velocidade * 1.4, autor, NITRO_POR_DANO, "batida"))
	metricas.batida(alvo, causar(autor, velocidade * 0.5 * lado, alvo, NITRO_POR_DANO, "batida"))

## Bico com dentes: crava e faz o alvo rodopiar. De lado ele da de uma volta e meia a duas no proprio
## eixo, quase sem sair do lugar (senao fugiria do fogo, que e curto); de frente ou por tras, so rebola.
## Devolve false se a pancada nao foi com o bico de quem bateu.
func dentada(autor: Node3D, alvo: Node3D, velocidade: float, normal: Vector3, ponto: Vector3) -> bool:
	var rumo := -autor.global_basis.z
	rumo = Vector3(rumo.x, 0, rumo.z).normalized()
	var n := Vector3(normal.x, 0, normal.z)
	if n.length() < 0.1 or rumo.dot(-n.normalized()) < 0.5:
		return false
	# 1 = pegou em cheio na lateral do alvo; 0 = na frente ou na traseira
	var lateral := smoothstep(0.35, 0.8, absf((alvo.global_basis.inverse() * n.normalized()).x))
	var forca := clampf(velocidade / 16.0, 0.45, 1.4) # calibrado para a aceleracao atual
	var braco: Vector3 = ponto - alvo.global_position
	var torque := braco.cross(rumo).y # bateu perto da ponta: roda para o lado certo
	var sentido := signf(torque) if absf(torque) > 0.15 else (1.0 if randf() < 0.5 else -1.0)
	if alvo.has_method("mordida"):
		var embalo := clampf((forca - 0.45) / 0.95, 0.0, 1.0)
		var giro := lerpf(1.3 * forca, lerpf(12.5, 16.5, embalo), lateral)
		alvo.mordida(rumo * lerpf(3.0, 4.0, lateral) * minf(forca, 1.2), sentido * giro,
			lerpf(0.55, 1.6, lateral), lerpf(0.75, 0.15, lateral), lateral > 0.5)
	som.tocar("dentes", ponto)
	som.tocar("freio", alvo.centro())
	vfx.impacto("metralha", -1, ponto, normal, &"metal", alvo, autor)
	return true

## Quanto o jato corre nesta direcao antes de bater em parede, chao ou carro (m).
func livre_ate(autor: CollisionObject3D, boca: Vector3, direcao: Vector3, alcance := -1.0) -> float:
	if alcance < 0.0:
		alcance = BALISTICA.chama[1] * Poderes.fator_alcance(autor)
	_consulta.from = boca
	_consulta.to = boca + direcao * alcance
	_consulta.exclude = [autor.get_rid()]
	var bate := get_world_3d().direct_space_state.intersect_ray(_consulta)
	if not bate:
		return alcance
	var lambe := 1.5 if bate.collider == carro or inimigos.has(bate.collider) else 0.5
	return minf(boca.distance_to(bate.position) + lambe, alcance)

## Um sopro do lanca-chamas: queima todo carro dentro do cone que nao esteja atras de uma parede.
func soprar(autor: CollisionObject3D, boca: Vector3, direcao: Vector3, dano: float) -> void:
	metricas.tiro(autor)
	var mult := Poderes.fator_alcance(autor)
	var alc_chama: float = BALISTICA.chama[1] * mult
	var acertou := false
	for alvo in todos():
		if alvo == autor or alvo.morto or Poderes.esta_fantasma(alvo):
			continue
		var d: Vector3 = alvo.centro() - boca
		var ao_longo := d.dot(direcao)
		var perto := maxf(d.length() - RAIO_CARRO, 0.0) # ate a lataria
		if ao_longo < 0.0 or perto > alc_chama:
			continue
		if (d - direcao * ao_longo).length() > RAIO_CARRO + 0.3 + ao_longo * 0.12:
			continue
		_consulta.from = boca
		_consulta.to = alvo.centro()
		_consulta.exclude = [autor.get_rid()]
		var bate := get_world_3d().direct_space_state.intersect_ray(_consulta)
		if bate and bate.collider != alvo and not inimigos.has(bate.collider):
			continue
		var blindagem: float = alvo.MODELOS[alvo.modelo].get("contra_fogo", 1.0) if alvo.get("modelo") != null else 1.0
		var dano_f := causar(alvo, dano_a("chama", dano, perto, mult) * blindagem, autor, NITRO_POR_FOGO, "chama")
		tiro_inversor(autor, alvo)
		_arder(alvo)
		acertou = true
		if telemetria:
			telemetria.registrar_sopro_acerto(autor, perto, dano_f)
	if acertou:
		metricas.acerto(autor)
	if telemetria:
		telemetria.registrar_sopro(autor, acertou)

## Labaredas presas na lataria de quem esta sendo queimado; apagam sozinhas.
func _arder(alvo: Node3D) -> void:
	var fogo: GPUParticles3D = _fogos.get(alvo)
	if fogo == null:
		fogo = Labareda.new()
		alvo.add_child(fogo)
		_fogos[alvo] = fogo
	fogo.atear()

func explodir(pos: Vector3, tamanho: float, estilo := "") -> void:
	som.distante("explosao", pos)
	var e := Explosao.new()
	e.tamanho = tamanho
	e.estilo = estilo
	e.position = pos
	add_child(e)
	if tamanho >= 1.5 and is_inside_tree():
		var des := get_tree().root.get_node_or_null("Desempenho")
		if des and des.habilitado:
			des.marcar_evento("explosao", "%.1f" % tamanho)

## Aplica dano por proximidade (splash) com curva 100% ate SPLASH_NUCLEO e queda linear ate SPLASH_BORDA na borda.
## Distancia medida ate a lataria (max(dist_centro - raio_corpo, 0)). Exclui o alvo de acerto direto.
## Passa por causar(), respeitando Escudo/Fantasma/Reforco/Tiro forte e bloqueio por paredes.
func aplicar_splash(pos: Vector3, normal: Vector3, raio_base: float, dano_base: float, autor: Node3D, arma: String, excluido: Node3D = null) -> void:
	if raio_base <= 0.0 or dano_base <= 0.0 or SPLASH_ESCALA <= 0.0:
		return
	var espaco := get_world_3d().direct_space_state
	var raio_ef: float = raio_base * sqrt(Poderes.fator_alcance(autor))
	var origem := pos + normal.normalized() * 0.5 if normal.length_squared() > 0.01 else pos + Vector3.UP * 0.5
	for a in todos():
		if a == null or not is_instance_valid(a) or a.morto or a == excluido or Poderes.esta_fantasma(a):
			continue
		var eh_auto: bool = (a == autor)
		if eh_auto and SPLASH_AUTODANO <= 0.0:
			continue
		var raio_corpo: float = float(a.MODELOS[a.modelo].raio_corpo) if a.get("modelo") != null and a.get("MODELOS") != null else RAIO_CARRO
		var dist_lat := maxf(a.centro().distance_to(pos) - raio_corpo, 0.0)
		if dist_lat > raio_ef:
			continue
		# Linha de visao barata (no maximo 1 raio por carro vivo dentro do raio da explosao).
		var rq := PhysicsRayQueryParameters3D.create(origem, a.centro())
		if is_instance_valid(autor):
			rq.exclude = [autor.get_rid()]
		var bate_parede := espaco.intersect_ray(rq)
		if bate_parede and bate_parede.collider != a:
			continue
		var nucleo: float = raio_ef * SPLASH_NUCLEO
		var fator := 1.0 if dist_lat <= nucleo else lerpf(1.0, SPLASH_BORDA, clampf((dist_lat - nucleo) / maxf(raio_ef - nucleo, 0.001), 0.0, 1.0))
		var dano_s: float = dano_base * fator * SPLASH_ESCALA * (SPLASH_AUTODANO if eh_auto else 1.0)
		if eh_auto:
			var real_auto := minf(dano_s, a.vida)
			a.receber(real_auto)
			if a.morto and real_auto > 0.0:
				abatido.emit(autor, a, arma)
		else:
			var real_s := causar(a, dano_s, autor, NITRO_POR_DANO, arma)
			if telemetria and telemetria.has_method("registrar_splash"):
				telemetria.registrar_splash(autor, real_s)

func _physics_process(delta: float) -> void:
	for par in _batida.keys():
		_batida[par] -= delta
		if _batida[par] <= 0.0:
			_batida.erase(par)
	var espaco := get_world_3d().direct_space_state
	for i in range(_tiros.size() - 1, -1, -1):
		var t: Dictionary = _tiros[i]
		t.idade += delta
		# o missil persegue o alvo travado (apos HOMING_SAIDA_RETA, com limite de giro, cone e LoS a 15 Hz)
		if t.tipo == "missil" and t.alvo != null and is_instance_valid(t.alvo):
			if t.alvo.morto or Poderes.esta_fantasma(t.alvo):
				t.alvo = null
			elif t.idade >= HOMING_SAIDA_RETA:
				var dif: Vector3 = t.alvo.centro() - t.pos
				var dir_alvo := dif.normalized()
				var vel_dir: Vector3 = t.vel.normalized()
				if vel_dir.dot(dir_alvo) < HOMING_CONE_COS:
					t.alvo = null
				else:
					t.visao_cd = float(t.get("visao_cd", 0.0)) - delta
					if t.visao_cd <= 0.0 and not t.alvo.get("eh_isca"):
						t.visao_cd = HOMING_VISAO_INTERVALO
						var rq_v := PhysicsRayQueryParameters3D.create(t.pos, t.alvo.centro())
						if is_instance_valid(t.autor):
							rq_v.exclude = [t.autor.get_rid()]
						var bate_v := espaco.intersect_ray(rq_v)
						if bate_v and bate_v.collider != t.alvo:
							t.sem_visao = float(t.get("sem_visao", 0.0)) + HOMING_VISAO_INTERVALO
						else:
							t.sem_visao = 0.0
					if float(t.get("sem_visao", 0.0)) > HOMING_PERDA_VISAO:
						t.alvo = null
					else:
						var ang := vel_dir.angle_to(dir_alvo)
						if ang > 0.001:
							var eixo := vel_dir.cross(dir_alvo)
							if eixo.length_squared() > 0.00001:
								var passo_ang := minf(ang, HOMING_GIRO_RAD * delta)
								t.vel = vel_dir.rotated(eixo.normalized(), passo_ang) * t.vel.length()
		var de: Vector3 = t.pos
		var queda_de: float = (minf(BALISTICA[t.tipo][0] * float(t.get("alcance_mult", 1.0)), Poderes.TETO_ALCANCE_MISSIL) if t.tipo == "missil" else BALISTICA[t.tipo][0] * float(t.get("alcance_mult", 1.0))) / t.v # instante em que comeca a cair
		var ate: Vector3
		if t.tipo == "missil":
			if t.alvo == null and t.idade > queda_de: # o teleguiado nao cai
				t.vel.y -= t.queda * delta
			ate = de + t.vel * delta
		else: # conta fechada, igual a do rastro
			var caindo := maxf(t.idade - queda_de, 0.0)
			ate = t.de + t.dir * (t.v * t.idade) + Vector3.DOWN * (0.5 * t.queda * caindo * caindo)
		_consulta.from = de
		_consulta.to = ate
		_consulta.exclude = [t.autor.get_rid()] if is_instance_valid(t.autor) else []
		if poderes:
			_consulta.exclude.append_array(poderes.rids_fantasmas())
			if t.tipo == "missil" and t.alvo != null and is_instance_valid(t.alvo) and not t.alvo.get("eh_isca"):
				var isca: Node3D = poderes.isca_de(t.alvo, t.pos)
				if isca:
					t.alvo = isca # o missil muda para a isca mais perto do alvo
			if t.alvo != null and is_instance_valid(t.alvo) and t.alvo.get("eh_isca") and t.alvo.centro().distance_to(ate) < 1.8:
				if telemetria:
					telemetria.registrar_impacto(t, {"position": ate, "normal": Vector3.UP, "collider": t.alvo}, false, 0.0, true)
				foguete_acertou(t.alvo.centro(), false, Skins.estilo_de(t.autor))
				if is_instance_valid(t.autor):
					aplicar_splash(t.alvo.centro(), Vector3.UP, FOGUETE_SPLASH_RAIO, t.dano, t.autor, "missil", null)
				t.alvo.gastar()
				vfx.acabar(t.rastro)
				_tiros.remove_at(i)
				continue
		var bate := espaco.intersect_ray(_consulta)
		t.resta -= delta
		if bate:
			var quem = bate.collider
			var veiculo: bool = quem == carro or inimigos.has(quem)
			var superficie: StringName = Superficies.de(bate, veiculo)
			vfx.impacto(t.tipo, t.rastro, bate.position, bate.normal, superficie, quem if veiculo else null, t.autor if is_instance_valid(t.autor) else null)
			if veiculo and is_instance_valid(t.autor):
				metricas.acerto(t.autor)
				var dano_real := causar(quem, dano_a(t.tipo, t.dano, t.de.distance_to(bate.position), float(t.get("alcance_mult", 1.0))), t.autor, NITRO_POR_DANO, t.tipo)
				tiro_inversor(t.autor, quem)
				if telemetria:
					telemetria.registrar_impacto(t, bate, true, dano_real)
			elif telemetria:
				telemetria.registrar_impacto(t, bate, false, 0.0)
			if not autoridade_remota and quem.has_meta("peca") and is_instance_valid(t.autor):
				arena.atingir_peca(int(quem.get_meta("peca")), t.dano, t.autor, self)
			if t.tipo == "missil" and is_instance_valid(t.autor):
				aplicar_splash(bate.position, bate.normal, FOGUETE_SPLASH_RAIO, t.dano, t.autor, "missil", quem if veiculo else null)
			_som_batida(bate, superficie, t.dano, t.autor)
		elif t.autor != carro and not t.passou:
			_som_passando(t, de, ate)
		if bate or t.resta <= 0.0:
			if not bate:
				if telemetria:
					telemetria.registrar_expirado(t)
				vfx.acabar(t.rastro)
			_tiros.remove_at(i)
		else:
			t.pos = ate
			if t.tipo == "missil":
				vfx.mover(t.rastro, ate, t.vel)

func _som_batida(bate: Dictionary, superficie: StringName, dano: float, autor: Variant = null) -> void:
	if dano >= 10.0: # foguete explode onde bate
		foguete_acertou(bate.position, bate.collider == carro, Skins.estilo_de(autor))
		return
	if bate.collider == carro:
		som.tocar("bala_lataria", bate.position, 0.035)
		return
	if superficie == &"metal":
		som.tocar("impacto_metal", bate.position, 0.05)
	else:
		som.tocar("impacto_areia" if bate.normal.y > 0.8 else "impacto_rocha", bate.position, 0.05)
		if bate.normal.y <= 0.8 and randf() < 0.25:
			som.tocar("ricochete", bate.position, 0.2)

func foguete_acertou(pos: Vector3, no_jogador: bool, estilo := "") -> void:
	som.distante("foguete_explode", pos)
	var e := ImpactoFoguete.new()
	e.estilo = estilo
	e.position = pos
	add_child(e)
	if no_jogador:
		susto.atordoar()
	else:
		susto.tremer(clampf(1.0 - carro.centro().distance_to(pos) / 30.0, 0.0, 1.0) * 0.7)

## Zunido quando uma bala inimiga cruza perto do carro do jogador sem acertar.
func _som_passando(t: Dictionary, de: Vector3, ate: Vector3) -> void:
	var centro: Vector3 = carro.centro()
	var perto := Geometry3D.get_closest_point_to_segment(centro, de, ate)
	if carro.morto or perto.distance_to(centro) > 7.0 or perto.is_equal_approx(ate):
		return
	t.passou = true
	if not perto.is_equal_approx(de):
		som.tocar("passa", perto, 0.06)
