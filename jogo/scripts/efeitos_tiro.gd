## Efeitos de tiro: clarao, rastro, capsulas, impactos e foguete. Tudo sai de reservas fixas:
## um MultiMesh por tipo de efeito, criado uma vez. Um tiro so escreve alguns numeros na
## proxima vaga do anel e o shader anima sozinho; nenhum no nasce ou morre por bala.
##
## Quem chama (ver LEIAME.md):
##   disparo()  uma vez por aperto do gatilho: clarao, capsula, fumaca da arma
##   fumegar()  opcional: o cano solta um fio de fumaca por alguns segundos (recarga do tanque)
##   rastro()   uma vez por projetil; devolve um id (guarde junto do projetil)
##   mover()    a cada passo, so para o foguete
##   impacto()  o projetil bateu: encerra o rastro e faz o contato na superficie
##   acabar()   o projetil sumiu sem bater
extends Node3D

const Arte := preload("res://scripts/tiro_arte.gd")
const Skins := preload("res://scripts/skins.gd")
const ATLAS := preload("res://texturas/tiro_atlas.png")
const MUZZLUX := "res://scripts/impacto_muzzlux.gd" # opcional: sem a pasta do pacote, usa so os efeitos proprios
const SH_RAJADA := preload("res://shaders/tiro_rajada.gdshader")
const SH_CLARAO := preload("res://shaders/tiro_clarao.gdshader")
const SH_RASTRO := preload("res://shaders/tiro_rastro.gdshader")
const SH_FITA := preload("res://shaders/tiro_fita.gdshader")
const SH_CAPSULA := preload("res://shaders/tiro_capsula.gdshader")

# vagas de cada reserva [PC, celular]
const N_RAJADA := [384, 160]
const N_RASTROS := 128
const N_CLAROES := 24
const N_CAPSULAS := [40, 14]
const N_FOGUETES := 8
const N_DISPAROS := 12 # tiros de espingarda acompanhados ao mesmo tempo
const N_JUNTA := 16
const N_CANOS := 12
const LUZES := [2, 0] # luz curta da espingarda, do foguete e da explosao; nada no celular
const ID_FOGUETE := 1 << 40

const VAZIO := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3(-1000, 0, 0), Vector3(-1000, 0, 0))
const FITA_VAZIA := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)

class Disparo:
	var autor := 0
	var quadro := -1
	var rastros := PackedInt32Array()
	var escolhido := true
	var contatos := PackedVector3Array()
	var superficies: Array[StringName] = []

class Cano: # boca quente, soltando fumaca
	var autor: Node3D
	var tipo := ""
	var lado := 0
	var base: Node3D # no que gira com a arma
	var ponto := Vector3.ZERO # boca nas coordenadas dele
	var ate := -1.0
	var proximo := 0.0

class Foguete:
	var no: Node3D
	var vivo := false
	var id := -1
	var vel := Vector3.ZERO
	var ponto := Vector3.ZERO # inicio do trecho de fumaca aberto
	var sentido := Vector3.FORWARD
	var desde := 0.0
	var trecho := 0
	var opaca := 1.0

## Carro do jogador: tem prioridade nos impactos detalhados.
var jogador: Node3D
## true enquanto a camera do atirador esta ativa: o clarao e a fumaca do proprio tiro diminuem.
var atirador_local := false
## Detalhe: 0 = PC, 1 = celular. Mude antes de add_child para testar o perfil do celular no PC.
var perfil := 1 if preload("res://scripts/mobile.gd").ativo() else 0

var _agora := 0.0
var _rajada: MultiMesh
var _claroes: MultiMesh
var _rastros: MultiMesh
var _fitas: MultiMesh
var _capsulas: MultiMesh
var _nos: Array[MultiMeshInstance3D] = [] # rajada, claroes, rastros, fitas, capsulas
var _ate: Array[float] = [-1.0, -1.0, -1.0, -1.0, -1.0] # quando cada reserva fica vazia
var _mats: Array[ShaderMaterial] = []
var _i_rajada := 0
var _i_clarao := 0
var _i_capsula := 0
var _i_rastro := 0
var _i_foguete := 0
var _i_disparo := 0
var _i_junta := 0
# rastros (uma posicao por vaga)
var _r_id := PackedInt64Array()
var _r_de := PackedVector3Array()
var _r_queda := PackedVector2Array()
var _r_vel := PackedVector3Array()
var _r_nasce := PackedFloat32Array()
var _r_fim := PackedFloat32Array()
var _r_some := PackedFloat32Array()
var _r_chumbo := PackedByteArray()
var _r_visivel := PackedByteArray()
var _r_disparo := PackedInt32Array()
var _r_tinta := PackedColorArray() # rastro de skin (alfa 0 = o normal)
var _tintas := {} # autor e modelo -> cor da skin, consultada uma vez so
var _disparos: Array[Disparo] = []
var _foguetes: Array[Foguete] = []
var _luzes: Array[OmniLight3D] = []
var _luz_forca := PackedFloat32Array()
var _i_luz := 0
var _cadencia := {} # autor -> [ultimo tiro, conta, ultimo rastro, conta]
# contatos recentes da metralhadora
var _j_ponto := PackedVector3Array()
var _j_tempo := PackedFloat32Array()
var _j_alvo := PackedInt64Array()
var _j_sup: Array[StringName] = []
var _canos: Array[Cano] = []
var _i_cano := 0
var _muzz: Node3D
var _raio := PhysicsRayQueryParameters3D.new()
## So para conferencia: quantos eventos viraram efeito. {claroes, rastros, capsulas, contatos, juntados, muzzlux, simples}
var contagem := {"claroes": 0, "rastros": 0, "capsulas": 0, "contatos": 0, "juntados": 0, "muzzlux": 0, "simples": 0}

func _ready() -> void:
	top_level = true # as instancias guardam posicoes do mundo
	global_transform = Transform3D.IDENTITY
	process_priority = 1000 # depois de todo mundo que pode atirar neste quadro
	var vagas_fita: int = N_FOGUETES * (Arte.FITA.trechos[perfil] + 1)
	_rajada = _reserva(N_RAJADA[perfil], _placa(), SH_RAJADA, 1, VAZIO)
	_claroes = _reserva(N_CLAROES + N_FOGUETES, _cruz(), SH_CLARAO, 3, VAZIO)
	_rastros = _reserva(N_RASTROS, _traco(), SH_RASTRO, 2, VAZIO)
	_fitas = _reserva(vagas_fita, _placa(), SH_FITA, 0, FITA_VAZIA)
	_capsulas = _reserva(N_CAPSULAS[perfil], _hexagono(), SH_CAPSULA, 0, VAZIO)
	for m in _mats:
		m.set_shader_parameter("atlas", ATLAS)
		m.set_shader_parameter("nucleo", _cor(Arte.NUCLEO) * Arte.FORCA_NUCLEO)
		m.set_shader_parameter("forca_cor", Arte.FORCA_COR)
	var f := Arte.FITA
	_mats[3].set_shader_parameter("cor", Color(f.cor, f.opaca))
	_mats[3].set_shader_parameter("vida", f.vida)
	_mats[3].set_shader_parameter("largura", Vector2(f.larg[0], f.larg[1]))
	_mats[4].set_shader_parameter("gravidade", Arte.CAPSULA_GRAVIDADE)
	_mats[4].set_shader_parameter("volta", Arte.CAPSULA_VOLTA)
	for i in vagas_fita:
		_fitas.set_instance_color(i, Color.WHITE)
	_r_id.resize(N_RASTROS)
	_r_queda.resize(N_RASTROS)
	_r_tinta.resize(N_RASTROS)
	_r_tinta.fill(Color(0, 0, 0, 0))
	_r_id.fill(-1)
	for lista in [_r_de, _r_vel, _r_nasce, _r_fim, _r_some, _r_chumbo, _r_visivel, _r_disparo]:
		lista.resize(N_RASTROS)
	for i in N_DISPAROS:
		_disparos.append(Disparo.new())
	for i in N_CANOS:
		_canos.append(Cano.new())
	_j_ponto.resize(N_JUNTA)
	_j_tempo.resize(N_JUNTA)
	_j_tempo.fill(-1000.0)
	_j_alvo.resize(N_JUNTA)
	_j_sup.resize(N_JUNTA)
	var corpo := _corpo_foguete()
	for i in N_FOGUETES:
		var g := Foguete.new()
		var mi := MeshInstance3D.new()
		mi.mesh = corpo
		mi.visible = false
		add_child(mi)
		g.no = mi
		_foguetes.append(g)
	for i in LUZES[perfil]:
		var luz := OmniLight3D.new()
		luz.light_color = Color("ffb066")
		luz.light_energy = 0.0
		luz.omni_attenuation = 1.4
		luz.visible = false
		add_child(luz)
		_luzes.append(luz)
	_luz_forca.resize(_luzes.size())
	if Arte.MUZZLUX_ATE > 0.0 and ResourceLoader.exists("res://addons/muzzlux_fx/nodes_3d/muzzlux_impact_3d.gd"):
		_muzz = load(MUZZLUX).new()
		_muzz.perfil = perfil
		add_child(_muzz)

# ---------------------------------------------------------------- chamadas do jogo

## Um aperto do gatilho. tipo: "metralha", "chumbo" ou "missil". lado: -1 esquerda, 1 direita, 0 tanto faz.
## arma: no que gira (e abaixa) com a arma, para o cano continuar fumegando no lugar certo (sem ele, usa o autor).
func disparo(tipo: String, boca: Vector3, direcao: Vector3, autor: Node3D, lado := 0, arma: Node3D = null) -> void:
	var local := atirador_local and autor == jogador
	var vel: Vector3 = autor.velocity if autor is CharacterBody3D else Vector3.ZERO
	var a: Dictionary = Arte.CLARAO[tipo]
	var t := randf_range(1.0 - a.varia, 1.0 + a.varia)
	_clarao(_i_clarao, a, boca, direcao, vel, t, a.vida, Arte.CLARAO_LOCAL if local else 1.0, Arte.CLARAO_FRENTE[tipo] if local else 1.0, _tinta(autor) if tipo == "metralha" else Color(0, 0, 0, 0))
	_i_clarao = (_i_clarao + 1) % N_CLAROES
	contagem.claroes += 1
	if tipo != "metralha":
		_luz(boca + direcao * 0.6, 3.0 if tipo == "chumbo" else 2.4, 6.0)
	var c := _conta(autor, 0)
	_fumaca(tipo, boca, direcao, c, Arte.FUMACA_LOCAL if local else 1.0)
	var cano := _cano(autor, tipo, lado)
	cano.base = arma if arma else autor
	cano.ponto = cano.base.global_transform.affine_inverse() * boca
	if tipo == "metralha" and c >= int(Arte.FUMEGA.metralha.depois_de):
		cano.ate = _agora + Arte.FUMEGA.metralha.dura # cada tiro da rajada renova
	elif tipo == "chumbo":
		cano.ate = -1.0
	if Arte.CAPSULA.has(tipo):
		if c % int(Arte.CAPSULA[tipo].cada[perfil]) == 0:
			_capsula(tipo, boca, direcao, vel, autor, lado)

## O cano que acabou de atirar solta um fio de fumaca por tantos segundos (ex.: recarga do tanque).
func fumegar(autor: Node3D, tipo: String, lado: int, segundos: float) -> void:
	var cano := _cano(autor, tipo, lado)
	if cano.base:
		cano.ate = _agora + segundos

## Um projetil saiu. Devolve o id do rastro, ou -1 quando este nao ganha rastro (isso e normal).
func rastro(tipo: String, de: Vector3, direcao: Vector3, velocidade: float, duracao: float, autor: Node3D, queda := Vector2.ZERO) -> int:
	if tipo == "missil":
		return _soltar_foguete(de, direcao * velocidade, autor)
	var tinta := _tinta(autor) if tipo == "metralha" else Color(0, 0, 0, 0)
	var cada_metralha: int = int(Arte.RASTRO_SKIN_CADA[perfil] if tinta.a > 0.0 else Arte.RASTRO.metralha.cada[perfil])
	if tipo == "metralha" and _conta(autor, 2) % cada_metralha != 0:
		return -1
	var i := _i_rastro
	_i_rastro = (i + 1) % N_RASTROS
	_r_id[i] = (_r_id[i] - _r_id[i] % N_RASTROS if _r_id[i] >= 0 else 0) + N_RASTROS + i
	_r_de[i] = de
	_r_queda[i] = queda
	_r_vel[i] = direcao * velocidade
	_r_nasce[i] = _agora
	_r_fim[i] = velocidade * duracao
	_r_chumbo[i] = 1 if tipo == "chumbo" else 0
	_r_some[i] = velocidade * float(Arte.RASTRO[tipo].some)
	_r_visivel[i] = 1
	_r_tinta[i] = tinta
	if tipo == "chumbo":
		# os 8 bagos chegam no mesmo passo; quais aparecem se decide antes de desenhar
		_r_visivel[i] = 0
		var quadro := Engine.get_physics_frames()
		var d := _disparos[_i_disparo]
		if d.quadro != quadro or d.autor != autor.get_instance_id():
			_i_disparo = (_i_disparo + 1) % N_DISPAROS
			d = _disparos[_i_disparo]
			d.quadro = quadro
			d.autor = autor.get_instance_id()
			d.escolhido = false
			d.rastros.clear()
			d.contatos.clear()
			d.superficies.clear()
		d.rastros.append(i)
		_r_disparo[i] = _i_disparo
	else:
		contagem.rastros += 1
	_gravar_rastro(i)
	_ate[2] = maxf(_ate[2], _agora + duracao + 0.1)
	return _r_id[i]

## Nova posicao do foguete (as balas retas nao precisam).
func mover(id: int, pos: Vector3, vel: Vector3) -> void:
	var g := _foguete(id)
	if g:
		g.vel = vel
		g.no.look_at_from_position(pos, pos + vel, _cima(vel))

## O projetil acabou no ar (tempo esgotado).
func acabar(id: int) -> void:
	if id >= ID_FOGUETE:
		_parar_foguete(id)
	# a bala reta ja apaga sozinha no fim do percurso

## O projetil bateu. superficie: ver superficies.gd. alvo: o carro atingido, ou null.
func impacto(tipo: String, id: int, pos: Vector3, normal: Vector3, superficie: StringName, alvo: Node3D = null, autor: Node3D = null) -> void:
	var n := normal if normal.length_squared() > 0.5 else Vector3.UP
	if id >= ID_FOGUETE:
		_parar_foguete(id, pos)
	elif id >= 0 and _r_id[id % N_RASTROS] == id:
		var i := id % N_RASTROS
		_r_fim[i] = (pos - _r_de[i]).dot(_r_vel[i].normalized()) # o traco curva: conta na direcao do tiro
		_r_some[i] = 0.0 # corta no contato; a cauda chega por ultimo
		_gravar_rastro(i)
	if superficie == &"agua":
		pos.y = Arte.NIVEL_DA_AGUA
		n = Vector3.UP
	var importa := autor == jogador or alvo == jogador
	match tipo:
		"missil":
			_contato(pos, n, superficie, 1.0, alvo, false)
			_explosao(pos, n, Skins.estilo_de(autor))
		"chumbo":
			if _cabe_no_tiro(id, pos, superficie, alvo):
				_contato(pos, n, superficie, Arte.CHUMBO_ESCALA, alvo, importa)
			else:
				contagem.juntados += 1
		_:
			if _contato_novo(pos, superficie, alvo):
				_contato(pos, n, superficie, 1.0, alvo, importa)
			else:
				contagem.juntados += 1

## Apaga tudo na hora (troca de partida, remover_alvos).
func limpar() -> void:
	for par in [[_rajada, VAZIO], [_claroes, VAZIO], [_rastros, VAZIO], [_fitas, FITA_VAZIA], [_capsulas, VAZIO]]:
		for i in par[0].instance_count:
			par[0].set_instance_transform(i, par[1])
	_r_id.fill(-1)
	_j_tempo.fill(-1000.0)
	_cadencia.clear()
	_tintas.clear()
	for d in _disparos:
		d.quadro = -1
		d.escolhido = true
	for g in _foguetes:
		_calar(g)
	for cano in _canos:
		cano.autor = null
		cano.base = null
		cano.ate = -1.0
	for k in _luzes.size():
		_luz_forca[k] = 0.0
		_luzes[k].visible = false
	if _muzz:
		_muzz.limpar()
	_ate.fill(-1.0)
	_agora = 0.0

## Nos dos foguetes da reserva. Ponha aqui o AudioStreamPlayer3D do voo, uma vez: ele toca e para junto.
func nos_foguete() -> Array[Node3D]:
	var lista: Array[Node3D] = []
	for g in _foguetes:
		lista.append(g.no)
	return lista

# ---------------------------------------------------------------- a cada quadro

func _process(delta: float) -> void:
	for d in _disparos:
		if not d.escolhido:
			_escolher_riscos(d)
	for i in N_FOGUETES:
		if _foguetes[i].vivo:
			_voar(i)
	for cano in _canos:
		if cano.ate > _agora:
			_fio(cano)
	for k in _luzes.size():
		if _luz_forca[k] > 0.0:
			_luzes[k].light_energy = _luz_forca[k]
			_luzes[k].visible = true
			_luz_forca[k] *= exp(-delta * 22.0)
			if _luz_forca[k] < 0.05:
				_luz_forca[k] = 0.0
				_luzes[k].visible = false
	var parado := true
	for k in _nos.size():
		var ativo := _ate[k] >= _agora
		_nos[k].visible = ativo
		if ativo:
			parado = false
			_mats[k].set_shader_parameter("agora", _agora)
	# o relogio anda depois de usado: o que nascer no proximo quadro e desenhado com idade zero,
	# e por isso um clarao de 28 ms aparece ate a 30 quadros por segundo
	_agora += delta
	if parado and _agora > 300.0:
		limpar() # volta o relogio a zero para nao perder precisao

## Espingarda: mostra o bago do centro e os mais afastados entre si.
func _escolher_riscos(d: Disparo) -> void:
	d.escolhido = true
	var meio := Vector3.ZERO
	for i in d.rastros:
		meio += _r_vel[i].normalized()
	meio = meio.normalized()
	for vez in mini(Arte.RASTRO.chumbo.riscos[perfil], d.rastros.size()):
		var melhor := -1
		var nota := -INF
		for i in d.rastros:
			if _r_visivel[i] == 1:
				continue
			var dir := _r_vel[i].normalized()
			var v := dir.dot(meio)
			if vez > 0:
				v = INF # menor distancia ate um ja escolhido
				for j in d.rastros:
					if _r_visivel[j] == 1:
						v = minf(v, 1.0 - dir.dot(_r_vel[j].normalized()))
			if v > nota:
				nota = v
				melhor = i
		if melhor >= 0:
			_r_visivel[melhor] = 1
			_gravar_rastro(melhor)
			contagem.rastros += 1

# ---------------------------------------------------------------- pecas dos efeitos

func _gravar_rastro(i: int) -> void:
	var chumbo := _r_chumbo[i] == 1
	var a: Dictionary = Arte.RASTRO.chumbo if chumbo else Arte.RASTRO.metralha
	var tinta := _r_tinta[i]
	var de_skin := tinta.a > 0.0
	var comp: float = Arte.RASTRO_SKIN_COMP if de_skin else float(a.comp)
	var larg: float = (Arte.RASTRO_SKIN_LARG if de_skin else float(a.larg)) if _r_visivel[i] == 1 else 0.0
	_rastros.set_instance_transform(i, Transform3D(_r_de[i], _r_vel[i], Vector3(_r_nasce[i], _r_fim[i], comp), Vector3(larg, _px_rastro(de_skin), _r_some[i])))
	# a sobra do alfa leva a queda para o shader: onde comeca (m) e a gravidade
	var cor := _cor(tinta if de_skin else a.cor)
	# borda escura saturada na mesma matiz ancora o rastro de skin contra a areia clara sem sujar a noite
	var filete_srgb: Color = Color.from_hsv(tinta.h, minf(tinta.s * 1.15, 1.0), 0.22) if de_skin else a.filete
	var filete := _cor(filete_srgb)
	cor.a = _r_queda[i].x
	filete.a = _r_queda[i].y
	_rastros.set_instance_color(i, cor)
	_rastros.set_instance_custom_data(i, filete)

## Pixels minimos do traco; negativo marca rastro de skin. Na tela pequena o violeta some na areia clara,
## entao so ele fica mais largo ali (o normal e o PC nao mudam).
func _px_rastro(de_skin: bool) -> float:
	var px: float = Arte.RASTRO_PX[perfil]
	if not de_skin:
		return px
	return -px * (Arte.RASTRO_SKIN_MOBILE if perfil == 1 else 1.0)

## Cor de rastro da skin de quem atira, guardada para nao procurar a cada bala.
func _tinta(autor: Node3D) -> Color:
	if autor == null or autor.get("modelo") == null:
		return Color(0, 0, 0, 0)
	var chave := autor.get_instance_id() * 8 + int(autor.modelo)
	if not _tintas.has(chave):
		_tintas[chave] = Skins.tracer_de(autor)
	return _tintas[chave]

func _clarao(vaga: int, a: Dictionary, boca: Vector3, direcao: Vector3, vel: Vector3, escala: float, vida: float, opaca := 1.0, frente := 1.0, tinta := Color(0, 0, 0, 0)) -> void:
	_claroes.set_instance_transform(vaga, Transform3D(boca, direcao * float(a.comp) * escala, vel, Vector3(_agora, vida, float(a.larg) * escala)))
	var c := _cor(tinta if tinta.a > 0.0 else a.cor)
	c.a = opaca
	_claroes.set_instance_color(vaga, c)
	_claroes.set_instance_custom_data(vaga, Color(a.celula, randf() * TAU, Arte.CLARAO_PX, frente))
	_ate[1] = maxf(_ate[1], _agora + vida)

func _pedaco(pos: Vector3, vel: Vector3, vida: float, lado: float, cresce: float, arrasto: float, grav: float, celula: int, aspecto: float, modo: int, px: float, cor: Color, opaca := 1.0, atraso := 0.0) -> void:
	var i := _i_rajada
	_i_rajada = (i + 1) % _rajada.instance_count
	_rajada.set_instance_transform(i, Transform3D(pos, vel, Vector3(_agora + atraso, vida, grav), Vector3(lado, cresce, arrasto)))
	var c := _cor(cor)
	c.a = opaca
	_rajada.set_instance_color(i, c)
	_rajada.set_instance_custom_data(i, Color(celula, randf() * TAU, aspecto, modo + 2.0 * px))
	_ate[0] = maxf(_ate[0], _agora + atraso + vida)

## Fumaca da arma, diferente em cada uma. Nao herda a velocidade do carro: fica no lugar.
func _fumaca(tipo: String, boca: Vector3, direcao: Vector3, conta: int, opaca: float) -> void:
	var a: Dictionary = Arte.FUMACA[tipo]
	var d0: float = a.diam[0]
	var cresce: float = a.diam[1] / d0
	opaca *= float(a.opaca)
	match tipo:
		"metralha": # fios finos
			if conta % int(a.cada[perfil]) == 0:
				_pedaco(boca + direcao * 0.1, direcao * 1.2 + Vector3.UP * 0.9 + _solto() * 0.35, a.vida, d0, cresce, 3.0, -1.6, Arte.C_FIO + randi() % 2, 1.5, 1, 2.0, a.cor, opaca)
		"chumbo": # nuvem densa empurrada para a frente
			var n: int = a.n[perfil]
			for i in n:
				var vai := direcao * lerpf(3.0, 11.0, float(i) / maxi(n - 1, 1)) + _solto() * 1.3
				_pedaco(boca + direcao * 0.25, vai, a.vida * randf_range(0.8, 1.0), d0 * randf_range(0.85, 1.1), cresce, 5.5, -1.3, Arte.C_NUVEM + i % 2, 0.85, 0, 0, a.cor, opaca)
		"missil": # baforada na frente e jato maior atras do tubo
			for i in int(a.frente[perfil]):
				_pedaco(boca + direcao * 0.2, direcao * (2.5 + i * 2.5) + _solto() * 0.9, a.vida * randf_range(0.8, 1.0), d0 * 0.8, cresce * 0.9, 5.0, -1.2, Arte.C_NUVEM + i % 2, 0.9, 0, 0, a.cor, opaca)
			var n: int = a.tras[perfil]
			for i in n:
				var vai := -direcao * lerpf(4.0, 13.0, float(i) / maxi(n - 1, 1)) + _solto() * 1.1
				_pedaco(boca - direcao * Arte.LANCADOR_COMP, vai, a.vida * randf_range(0.8, 1.0), d0, cresce, 5.0, -1.2, Arte.C_NUVEM + i % 2, 0.9, 0, 0, a.cor_tras, opaca)

func _cano(autor: Node3D, tipo: String, lado: int) -> Cano:
	for c in _canos:
		if c.tipo == tipo and c.lado == lado and is_instance_valid(c.autor) and c.autor == autor:
			return c
	_i_cano = (_i_cano + 1) % N_CANOS
	var novo := _canos[_i_cano]
	novo.autor = autor
	novo.tipo = tipo
	novo.lado = lado
	novo.base = null
	novo.ate = -1.0
	return novo

## Um fio de fumaca subindo da boca, onde ela estiver agora.
func _fio(cano: Cano) -> void:
	if not is_instance_valid(cano.autor) or not is_instance_valid(cano.base) or not cano.base.is_inside_tree() or cano.autor.get("morto") == true:
		cano.ate = -1.0 # carro destruido ou trocado
		return
	if cano.proximo > _agora and cano.proximo < _agora + 1.0:
		return
	var a: Dictionary = Arte.FUMEGA[cano.tipo]
	cano.proximo = _agora + float(a.cada[perfil])
	var local := atirador_local and cano.autor == jogador
	var d0: float = a.diam[0]
	_pedaco(cano.base.global_transform * cano.ponto, Vector3.UP * 0.9 + _solto() * 0.2, a.vida, d0, a.diam[1] / d0, 1.2, -0.8, Arte.C_FIO + randi() % 2, 2.2, 1, 2.0, a.cor, float(a.opaca) * (Arte.FUMACA_LOCAL if local else 1.0))

func _capsula(tipo: String, boca: Vector3, direcao: Vector3, vel: Vector3, autor: Node3D, lado: int) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(boca) > Arte.CAPSULA_ALCANCE[perfil]:
		return
	var a: Dictionary = Arte.CAPSULA[tipo]
	var j: Vector3 = Arte.EJECAO[tipo]
	var fora := direcao.cross(_cima(direcao)).normalized() * (-1.0 if lado < 0 else 1.0)
	var pos := boca + fora * j.x + Vector3.UP * j.y - direcao * j.z
	var v := vel + fora * randf_range(2.2, 3.2) + Vector3.UP * randf_range(2.2, 3.2) - direcao * randf_range(0.2, 0.8)
	var vida: float = a.vida
	var chao := -1000.0
	if Arte.QUIQUE:
		vida = a.vida_quique
		# um raio so, para baixo, no lugar onde ela deve cair
		var cai := pos + Vector3(v.x, 0, v.z) * 0.5
		_raio.from = Vector3(cai.x, pos.y + 0.6, cai.z)
		_raio.to = _raio.from + Vector3.DOWN * 9.0
		_raio.exclude = [autor.get_rid()] if autor is CollisionObject3D else []
		var bate := get_world_3d().direct_space_state.intersect_ray(_raio)
		chao = bate.position.y if bate else pos.y - 30.0
	var i := _i_capsula
	_i_capsula = (i + 1) % _capsulas.instance_count
	_capsulas.set_instance_transform(i, Transform3D(pos, v, Vector3(_agora, vida, chao), Vector3(a.comp, a.diam, randf() * TAU)))
	_capsulas.set_instance_color(i, _cor(a.cor))
	_capsulas.set_instance_custom_data(i, _cor(a.base))
	_ate[4] = maxf(_ate[4], _agora + vida)
	contagem.capsulas += 1

func _contato(pos: Vector3, n: Vector3, superficie: StringName, escala: float, alvo: Node3D, importa: bool) -> void:
	contagem.contatos += 1
	var d: Dictionary = Arte.SUPERFICIE.get(superficie, Arte.SUPERFICIE[&"rocha"])
	var cam := get_viewport().get_camera_3d()
	var dist := cam.global_position.distance_to(pos) if cam else 0.0
	var diam: float = d.diam * escala
	var vida: float = d.vida
	var vel: Vector3 = alvo.velocity if alvo is CharacterBody3D else Vector3.ZERO
	# o que sempre aparece, com no minimo 7 pixels: o brilho (metal) ou a nuvem
	if d.has("brilho"):
		_pedaco(pos + n * 0.06, vel, d.brilho_vida, d.brilho * escala, 0.7, 0.01, 0.0, Arte.C_BRILHO, 1.0, 0, Arte.CONTATO_PX, d.cor)
	var detalhe := 0 # 0 = Muzzlux, 1 = fragmentos proprios
	if not (importa and d.has("muzz") and _muzz and vel.length_squared() < 16.0 and dist < Arte.MUZZLUX_ATE):
		detalhe = 1
	elif _muzz.bater(pos, n, d.muzz, escala):
		contagem.muzzlux += 1
	else:
		contagem.simples += 1 # as quatro vagas do Lite ocupadas: fica so o brilho ou o tufo
		detalhe = 2
	if d.has("nuvem"):
		var cresce := diam * 0.45 * 0.42
		var k := 3.0 / vida
		_pedaco(pos + n * diam * 0.55 * 0.42, n * cresce * k * 1.05 + vel, vida, diam * 0.58, 1.75, k, 0.0, d.nuvem, d.get("chato", 1.0), 1 if d.nuvem != Arte.C_TUFO else 0, Arte.CONTATO_PX, d.cor, 0.9)
	if detalhe != 1:
		return
	var quantos: int = d.n[perfil]
	if dist > Arte.LONGE:
		quantos = ceili(quantos * 0.5)
	var lado := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var frente := n.cross(lado)
	var risco: bool = d.frag == Arte.C_FAISCA
	var fl: Vector2 = d.fl
	var larg := fl.y / 0.3 if risco else fl.y # a faisca ocupa 30% da largura da celula
	var gira := randf() * TAU
	for i in quantos:
		var ang := gira + TAU * (i + randf_range(-0.3, 0.3)) / quantos
		var sobe := randf_range(0.3, 0.85)
		var dir := (lado * cos(ang) + frente * sin(ang)) * sqrt(1.0 - sobe * sobe) + n * sobe
		var longe := diam * 0.5 * randf_range(0.65, 1.1)
		var dura := vida * randf_range(0.75, 1.0)
		var k := 3.0 / dura
		_pedaco(pos + dir * 0.05, dir * longe * k * 1.05 + vel, dura, larg * randf_range(0.8, 1.25), 0.7, k, 9.0, d.frag, fl.x / larg, 1 if risco else 0, 2.0, d.cor_frag)

func _explosao(pos: Vector3, n: Vector3, estilo := "") -> void:
	var e: Dictionary = Arte.EXPLOSAO.duplicate()
	if estilo == "neon": # skin Neon Roxo: o fogo vira roxo-azul
		for k in ["nucleo", "lobulo", "tufo"]:
			e[k] = Skins.neon(e[k])
	elif estilo == "gasolina": # skin Ferrugem: vermelho forte e fumaca preta
		for k in ["nucleo", "lobulo", "tufo"]:
			e[k] = Skins.gasolina(e[k])
	var meio := pos + n * 0.45
	for i in e.tufos[perfil]:
		var dir := (n * 0.5 + _solto()).normalized()
		var d: float = e.tufo_diam * 0.5
		_pedaco(meio + dir * d * 0.2, dir * d * 0.35 * 4.5 + Vector3.UP * 0.8, e.tufo_vida * randf_range(0.85, 1.0), d * 0.55, 1.9, 4.5, 0.0, Arte.C_TUFO + i % 2, 0.95, 0, 0, e.tufo, 0.9, 0.03)
	for i in e.lobulos[perfil]:
		var dir := (n * 0.7 + _solto()).normalized()
		var d: float = e.volume * 0.5
		_pedaco(meio + dir * d * 0.15, dir * d * 0.45 * 13.0, e.lobulo_vida * randf_range(0.85, 1.0), d * 0.6, 1.75, 13.0, 0.0, Arte.C_LOBULO, 1.0, 0, 0, e.lobulo)
	_pedaco(meio, Vector3.ZERO, e.nucleo_vida, e.nucleo_diam, 1.15, 0.01, 0.0, Arte.C_BRILHO, 1.0, 0, Arte.CONTATO_PX, e.nucleo)
	_luz(meio + n * 0.6, 6.0, 10.0)

func _luz(pos: Vector3, forca: float, alcance: float) -> void:
	if _luzes.is_empty():
		return
	_luzes[_i_luz].global_position = pos
	_luzes[_i_luz].omni_range = alcance
	_luz_forca[_i_luz] = forca
	_i_luz = (_i_luz + 1) % _luzes.size()

# ---------------------------------------------------------------- foguete

func _foguete(id: int) -> Foguete:
	if id < ID_FOGUETE:
		return null
	var g := _foguetes[(id - ID_FOGUETE) % N_FOGUETES]
	return g if g.vivo and g.id == id else null

func _soltar_foguete(de: Vector3, vel: Vector3, autor: Node3D) -> int:
	var i := _i_foguete
	_i_foguete = (i + 1) % N_FOGUETES
	var g := _foguetes[i]
	g.id = ID_FOGUETE + i if g.id < 0 else g.id + N_FOGUETES
	g.vivo = true
	g.vel = vel
	g.ponto = de
	g.sentido = vel.normalized()
	g.desde = _agora
	g.opaca = Arte.FUMACA_LOCAL if atirador_local and autor == jogador else 1.0
	for k in Arte.FITA.trechos[perfil] + 1:
		_fitas.set_instance_transform(i * (Arte.FITA.trechos[perfil] + 1) + k, FITA_VAZIA)
	g.no.look_at_from_position(de, de + vel, _cima(vel))
	g.no.visible = true
	for filho in g.no.get_children():
		if filho is AudioStreamPlayer3D:
			filho.play()
	contagem.rastros += 1
	return g.id

func _voar(i: int) -> void:
	var g := _foguetes[i]
	var dir := g.vel.normalized()
	var tras := g.no.global_position - dir * 0.36
	# a chama e um clarao virado para tras, refeito a cada quadro
	_clarao(N_CLAROES + i, Arte.CHAMA, tras, -dir, Vector3.ZERO, randf_range(0.8, 1.2), 0.08)
	_trecho(i, tras, dir)

## Estica o trecho de fumaca aberto ate o foguete; quando ele fica velho, comeca outro.
func _trecho(i: int, ate: Vector3, dir: Vector3) -> void:
	var g := _foguetes[i]
	var total: int = Arte.FITA.trechos[perfil] + 1
	var vaga := i * total + g.trecho
	_fitas.set_instance_transform(vaga, Transform3D(g.ponto, ate, g.sentido * (1.0 + g.desde), dir * (1.0 + _agora)))
	_fitas.set_instance_color(vaga, Color(1, 1, 1, g.opaca))
	_ate[3] = maxf(_ate[3], _agora + Arte.FITA.vida)
	if _agora - g.desde >= Arte.FITA.vida / (total - 1):
		g.trecho = (g.trecho + 1) % total
		g.ponto = ate
		g.sentido = dir
		g.desde = _agora

func _parar_foguete(id: int, pos := Vector3.INF) -> void:
	var g := _foguete(id)
	if g == null:
		return
	if pos.is_finite():
		_trecho((id - ID_FOGUETE) % N_FOGUETES, pos, g.vel.normalized())
	_calar(g)

func _calar(g: Foguete) -> void:
	g.vivo = false
	g.no.visible = false
	for filho in g.no.get_children():
		if filho is AudioStreamPlayer3D:
			filho.stop()

# ---------------------------------------------------------------- economia

## Conta os tiros de um autor; depois de uma pausa recomeca do zero, e o zero sempre aparece.
func _conta(autor: Node3D, qual: int) -> int:
	var chave := autor.get_instance_id() if autor else 0
	if not _cadencia.has(chave):
		_cadencia[chave] = [-1.0, 0, -1.0, 0]
	var c: Array = _cadencia[chave]
	c[qual + 1] = 0 if _agora - c[qual] > Arte.TIRO_ISOLADO else c[qual + 1] + 1
	c[qual] = _agora
	return c[qual + 1]

## Metralhadora: contatos no mesmo alvo e material, perto e em seguida, contam como um.
func _contato_novo(pos: Vector3, superficie: StringName, alvo: Node3D) -> bool:
	var quem := alvo.get_instance_id() if alvo else 0
	var aqui := pos - alvo.global_position if alvo else pos # o alvo anda
	for i in N_JUNTA:
		if _j_alvo[i] == quem and _j_sup[i] == superficie and _agora - _j_tempo[i] < Arte.JUNTA_TEMPO[perfil] and _agora >= _j_tempo[i] and _j_ponto[i].distance_to(aqui) < Arte.JUNTA_RAIO:
			return false
	_j_alvo[_i_junta] = quem
	_j_sup[_i_junta] = superficie
	_j_tempo[_i_junta] = _agora
	_j_ponto[_i_junta] = aqui
	_i_junta = (_i_junta + 1) % N_JUNTA
	return true

## Espingarda: poucos grupos por tiro; o ultimo lugar fica guardado para um carro.
func _cabe_no_tiro(id: int, pos: Vector3, superficie: StringName, alvo: Node3D) -> bool:
	if id < 0 or _r_id[id % N_RASTROS] != id:
		return true
	var d := _disparos[_r_disparo[id % N_RASTROS]]
	if d.contatos.size() >= Arte.CHUMBO_GRUPOS[perfil] - (0 if alvo else 1):
		return false
	for k in d.contatos.size():
		if d.superficies[k] == superficie and d.contatos[k].distance_to(pos) < Arte.CHUMBO_RAIO:
			return false
	d.contatos.append(pos)
	d.superficies.append(superficie)
	return true

# ---------------------------------------------------------------- montagem

static func _cor(c: Color) -> Color:
	return c.srgb_to_linear()

static func _solto() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))

static func _cima(dir: Vector3) -> Vector3:
	return Vector3.RIGHT if absf(dir.normalized().y) > 0.98 else Vector3.UP

func _reserva(vagas: int, malha: Mesh, shader: Shader, prioridade: int, vazio: Transform3D) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = malha
	mm.instance_count = vagas
	var tudo := AABB(Vector3.ONE * -1200.0, Vector3.ONE * 2400.0) # as posicoes so existem no shader
	mm.custom_aabb = tudo
	for i in vagas:
		mm.set_instance_transform(i, vazio)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = prioridade
	var no := MultiMeshInstance3D.new()
	no.multimesh = mm
	no.material_override = mat
	no.custom_aabb = tudo
	no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	no.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(no)
	_nos.append(no)
	_mats.append(mat)
	return mm

static func _malha(v: PackedVector3Array, uv: PackedVector2Array, ind: PackedInt32Array, parte := PackedVector2Array(), nn := PackedVector3Array()) -> ArrayMesh:
	var dados := []
	dados.resize(Mesh.ARRAY_MAX)
	dados[Mesh.ARRAY_VERTEX] = v
	dados[Mesh.ARRAY_TEX_UV] = uv
	dados[Mesh.ARRAY_INDEX] = ind
	if not parte.is_empty():
		dados[Mesh.ARRAY_TEX_UV2] = parte
	if not nn.is_empty():
		dados[Mesh.ARRAY_NORMAL] = nn
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, dados)
	return m

const CANTOS := [Vector2(-0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, -0.5), Vector2(-0.5, -0.5)]

static func _placa(quantas := 1) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var parte := PackedVector2Array()
	var ind := PackedInt32Array()
	for q in quantas:
		for c: Vector2 in CANTOS:
			v.append(Vector3(c.x, c.y, 0))
			uv.append(Vector2(c.x + 0.5, 0.5 - c.y))
			parte.append(Vector2(q, 0))
		for k in [0, 1, 2, 0, 2, 3]:
			ind.append(q * 4 + k)
	return _malha(v, uv, ind, parte)

static func _cruz() -> ArrayMesh:
	return _placa(3)

## Traco afilado: cauda em ponta, ombro perto da frente, bico curto.
static func _traco() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	for p: Vector2 in [Vector2(0.0, 0.12), Vector2(0.82, 1.0), Vector2(1.0, 0.1)]:
		for s in [-0.5, 0.5]:
			v.append(Vector3(s * p.y, 0, 0))
			uv.append(Vector2(s + 0.5, p.x))
	return _malha(v, uv, PackedInt32Array([0, 1, 3, 0, 3, 2, 2, 3, 5, 2, 5, 4]))

## Cilindro de 6 lados, altura 1 e diametro 1; UV2.x = 1 na base metalica.
static func _hexagono() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var nn := PackedVector3Array()
	var parte := PackedVector2Array()
	var ind := PackedInt32Array()
	var poe := func(pts: Array, n: Vector3, p: float) -> void:
		var b := v.size()
		for q in pts:
			v.append(q)
			uv.append(Vector2.ZERO)
			nn.append(n)
			parte.append(Vector2(p, 0))
		for k in range(1, pts.size() - 1):
			ind.append_array(PackedInt32Array([b, b + k, b + k + 1]))
	var anel := func(y: float) -> Array:
		var lista := []
		for i in 6:
			lista.append(Vector3(cos(TAU * i / 6.0) * 0.5, y, sin(TAU * i / 6.0) * 0.5))
		return lista
	var niveis := [anel.call(-0.5), anel.call(-0.2), anel.call(0.5)]
	for k in 2:
		for i in 6:
			var j := (i + 1) % 6
			var a := TAU * (i + 0.5) / 6.0
			poe.call([niveis[k][i], niveis[k][j], niveis[k + 1][j], niveis[k + 1][i]], Vector3(cos(a), 0, sin(a)), 1.0 if k == 0 else 0.0)
	poe.call(niveis[2], Vector3.UP, 0.0)
	var fundo: Array = niveis[0].duplicate()
	fundo.reverse()
	poe.call(fundo, Vector3.DOWN, 1.0)
	return _malha(v, uv, ind, parte, nn)

## Foguete facetado, bico para -Z.
static func _corpo_foguete() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var creme := Color("d9cdb8").srgb_to_linear()
	var laranja := Color("ff8a3d").srgb_to_linear()
	var escuro := Color("4a4652").srgb_to_linear()
	# [z, raio, cor da faixa ate o proximo]
	var perfil_corpo := [[0.36, 0.05, escuro], [0.28, 0.085, creme], [-0.14, 0.085, laranja], [-0.24, 0.085, laranja], [-0.44, 0.0, laranja]]
	for k in perfil_corpo.size() - 1:
		var a: Array = perfil_corpo[k]
		var b: Array = perfil_corpo[k + 1]
		for i in 6:
			var p := func(d: Array, m: int) -> Vector3: return Vector3(cos(TAU * m / 6.0) * d[1], sin(TAU * m / 6.0) * d[1], d[0])
			var q := [p.call(a, i), p.call(a, i + 1), p.call(b, i + 1), p.call(b, i)]
			for t in [[0, 1, 2], [0, 2, 3]]:
				if q[t[0]].is_equal_approx(q[t[1]]) or q[t[1]].is_equal_approx(q[t[2]]):
					continue
				st.set_color(a[2])
				Formas.tri(st, q[t[0]], q[t[1]], q[t[2]], Vector3(0, 0, (a[0] + b[0]) * 0.5))
	for i in 4: # aletas, dos dois lados
		var d := Vector3(cos(PI * 0.5 * i + PI * 0.25), sin(PI * 0.5 * i + PI * 0.25), 0)
		st.set_color(escuro)
		for lado in [-1.0, 1.0]:
			var fora: Vector3 = d.cross(Vector3.BACK) * lado
			Formas.tri(st, d * 0.07 + Vector3(0, 0, 0.12), d * 0.2 + Vector3(0, 0, 0.36), d * 0.07 + Vector3(0, 0, 0.34), -fora)
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	m.surface_set_material(0, mat)
	return m
