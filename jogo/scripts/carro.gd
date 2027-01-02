## Carro da arena. Direcao "simcade" (estilo Forza): pneus com angulo de deriva, carga por roda,
## circulo de aderencia, inercia de giro, tracao por eixo e assistencias leves para teclado e toque.
extends CharacterBody3D

const VEL_RE := 9.0
const G := 9.81 # peso nos pneus; a queda dos saltos usa GRAVIDADE
const SUBPASSOS := 6
# volante, calibrado pela curva do pacote rvce-fun: o angulo maximo cai com (1 / (1 + v / V_VOLANTE))^2
const ANGULO_VOLANTE := 0.70 # rad, parado
const V_VOLANTE := 30.0 # m/s
const ADERENCIA_CURVA := 2.4 # aderencia de jogo: vira como se espera, sem mudar arrancada nem freio
# valores que arena.terreno_em devolve na agua e no gelo
const PISO_AGUA := Vector2(0.62, 6.0)
const ADERENCIA_GELO := 3.01
# asfalto molhado: derrapa um pouco mais que o seco, sem rodar
const MOLHADO_TRASEIRA := 0.97 # aderencia lateral de tras
const MOLHADO_ESTAB := 0.9 # controle contra rodopio
const MOLHADO_ESTEIRA := 0.73 # o quanto as lagartas seguram de lado
# por material sob cada roda: [aderencia relativa, arrasto m/s2, ondulacao em metros]
const PISOS := {
	&"asfalto": [1.0, 0.0, 0.0], &"asfalto_molhado": [0.97, 0.0, 0.0], &"rocha": [0.92, 0.1, 0.02], &"madeira": [0.88, 0.0, 0.008], &"metal": [0.82, 0.0, 0.0],
	&"areia": [0.82, 0.5, 0.028], &"grama": [0.80, 0.3, 0.022], &"lama": [0.60, 1.5, 0.038], &"neve": [0.50, 0.5, 0.016], &"agua": [0.65, 1.7, 0.03],
}
# forca do motor por marcha, em fracao da forca de arrancada
const TORQUE_MARCHA := [1.0, 0.93, 0.82, 0.72, 0.64, 0.57]
# Atributos de cada carro.
# vmax m/s sem bonus (setas e nitro vao alem); arranque m/s2; mu do pneu; traseira = parte da tracao atras;
# eixos = entre-eixos; bitola; cg = altura do centro de massa; frente = posicao do centro de massa (0 = no
# eixo da frente); curso = quanto o volante esterca; estab = controle contra rodopio; inercia = preguica para
# girar; drift = facilidade de derrapar de traseira (0..1); terreno = quanto o chao ruim atrapalha;
# obstaculo = quanto perde ao passar por cima de coisas; curva = ganho de aderencia nas curvas;
# agua e gelo = fracao da velocidade maxima ali (1 = nao e afetado); quem e afetado no gelo tambem derrapa
const FISICA := {
	"Buggy": {"mola": 2.3, "amort": 0.50, "vmax": 33.49, "arranque": 7.52, "mu": 1.55, "traseira": 0.55, "eixos": 2.4, "bitola": 1.9, "cg": 0.38, "frente": 0.50,
		"curso": 1.00, "estab": 11.0, "inercia": 1.0, "drift": 0.4, "terreno": 0.25, "obstaculo": 0.75,
		"curva": 1.16, "curva_agua": 1.35, "agua": 0.65, "gelo": 1.0},
	"Mini Tanque": {"mola": 2.7, "amort": 0.60, "vmax": 29.41, "arranque": 8.08, "mu": 1.45, "traseira": 0.5, "eixos": 3.2, "bitola": 3.1, "cg": 0.70, "frente": 0.50,
		"curso": 1.0, "estab": 7.0, "inercia": 1.0, "drift": 0.1, "terreno": 0.55, "obstaculo": 0.2,
		"curva": 0.94, "agua": 1.0, "gelo": 1.0,
		# freio das lagartas: morde forte; acima de "trava" (m/s) elas travam e o tanque escorrega
		"freio": 1.8, "trava": Vector2(22.0, 29.0), "freio_travado": 0.85},
	"Interceptador": {"mola": 1.8, "amort": 0.55, "vmax": 34.52, "arranque": 9.29, "mu": 1.22, "traseira": 0.70, "eixos": 3.0, "bitola": 1.9, "cg": 0.48, "frente": 0.48,
		"curso": 1.14, "estab": 9.0, "inercia": 1.0, "drift": 0.2, "terreno": 1.0, "obstaculo": 1.0,
		"curva": 1.45, "curva_agua": 1.0, "agua": 0.55, "gelo": 0.65},
	"Razor": {"mola": 2.8, "amort": 0.48, "vmax": 35.71, "arranque": 9.60, "mu": 1.75, "traseira": 0.68, "eixos": 3.2, "bitola": 1.9, "cg": 0.42, "frente": 0.50,
		"curso": 1.49, "estab": 6.0, "inercia": 0.85, "drift": 1.0, "terreno": 1.15, "obstaculo": 1.1,
		"curva": 1.33, "curva_agua": 1.0, "agua": 0.55, "gelo": 0.65},
	# caminhonete antiga, alta e pesada de frente: anda bem na terra, pouco derrapa
	"Tanuki": {"mola": 2.4, "amort": 0.56, "vmax": 33.0, "arranque": 8.6, "mu": 1.5, "traseira": 0.6, "eixos": 2.5, "bitola": 1.9, "cg": 0.55, "frente": 0.52,
		"curso": 1.1, "estab": 9.0, "inercia": 1.05, "drift": 0.3, "terreno": 0.6, "obstaculo": 0.55,
		"curva": 1.2, "curva_agua": 1.0, "agua": 0.7, "gelo": 0.8},
}
const GRAVIDADE := 26.0
const LIMITE_SUBIDA_NATURAL := 7.0 # m/s; rampas oficiais e poderes usam o impulso explicito
const SUBIDA_PULO := 2.0 # m/s subindo: a partir daqui o carro decola quando o chao acaba
const MARCHAS := [0.0, 22.0, 42.0, 63.0, 86.0, 116.0, 165.0]
const Superficies := preload("res://scripts/superficies.gd")
const Skins := preload("res://scripts/skins.gd")
const Escapes := preload("res://scripts/escapes.gd")
# fogo = bocas de escape; raio_roda gira a roda na velocidade certa; vel/acel/giro = peso do veiculo
const MODELOS := [
	{"nome": "Buggy", "cena": preload("res://modelos/carro.glb"), "raio_roda": 0.53, "raio_corpo": 0.95, "comprimento": 3.6,
		"fogo": [Vector3(-0.7, 1.78, 1.83), Vector3(0.7, 1.78, 1.83)], "largura_fogo": 0.2, "camera": Vector2(8.6, 3.1),
		"rodas": ["roda_fe", "roda_fd", "roda_te", "roda_td"], "esteira": false, "vel": 0.98, "acel": 1.0, "giro": 1.0, "alcance": 2.4,
		"vida": 180.0, "arma": "missil", "municao": 1, "reserva": 7, "dano": 42.0, "intervalo": 0.45, "recarga": 3.1, "tiro_vel": 80.0, "alcance_tiro": 105.0,
		"pentes": 2, "bocas": [Vector3(-0.37, 0.41, -0.71), Vector3(0.37, 0.41, -0.71)]},
	{"nome": "Mini Tanque", "cena": preload("res://modelos/tanque.glb"), "raio_roda": 0.4, "raio_corpo": 1.75, "comprimento": 6.2,
		"fogo": [Vector3(-1.1, 3.25, 2.44), Vector3(0.94, 3.34, 2.24)], "largura_fogo": 0.24, "camera": Vector2(13.0, 6.2),
		"rodas": ["roda_e0", "roda_e1", "roda_e2", "roda_e3", "roda_e4", "roda_e5", "roda_d0", "roda_d1", "roda_d2", "roda_d3", "roda_d4", "roda_d5"],
		"esteira": true, "vel": 0.9, "acel": 0.55, "giro": 0.95, "alcance": 3.4,
		"vida": 265.0, "arma": "espingarda", "municao": 4, "reserva": 40, "dano": 4.5, "intervalo": 0.42, "recarga": 3.7, "tiro_vel": 120.0, "alcance_tiro": 42.0,
		"pentes": 2, "alterna": true, "contra_fogo": 0.75, "bocas": [Vector3(-1.28, 1.22, -2.01), Vector3(1.6, 1.2, -1.37)]},
	{"nome": "Interceptador", "cena": preload("res://modelos/interceptador.glb"), "raio_roda": 0.51, "raio_corpo": 1.15, "comprimento": 5.0,
		"fogo": [Vector3(-0.25, 0.56, 2.45), Vector3(0.25, 0.56, 2.45)], "largura_fogo": 0.22, "camera": Vector2(10.0, 4.0),
		"rodas": ["roda_fe", "roda_fd", "roda_te", "roda_td"], "esteira": false, "vel": 1.04, "acel": 0.85, "giro": 0.9, "alcance": 2.8, "calmo": true,
		"vida": 250.0, "arma": "metralha", "municao": 50, "reserva": 300, "dano": 2.9, "intervalo": 0.05, "recarga": 3.0, "tiro_vel": 170.0, "alcance_tiro": 70.0,
		"pentes": 1, "bocas": [Vector3(0, 0.55, -1.34)]},
	# dentes = o bico crava no alvo e o faz derrapar (combate.gd, dentada); municao = decimos de segundo de fogo
	{"nome": "Razor", "cena": preload("res://modelos/razor.glb"), "raio_roda": 0.54, "raio_corpo": 1.1, "comprimento": 5.4,
		"fogo": [Vector3(-1.04, 2.01, 1.54), Vector3(1.04, 2.01, 1.54)], "largura_fogo": 0.2, "camera": Vector2(9.6, 3.6),
		"rodas": ["roda_fe", "roda_fd", "roda_te", "roda_td"], "esteira": false, "vel": 1.1, "acel": 1.35, "giro": 1.15, "alcance": 2.8, "dentes": true,
		"vida": 190.0, "arma": "chama", "municao": 30, "reserva": 180, "dano": 10.4, "intervalo": 0.095, "recarga": 2.6, "tiro_vel": 32.0, "alcance_tiro": 12.0,
		"pentes": 1, "bocas": [Vector3(-0.29, 0.41, -1.2), Vector3(0.29, 0.41, -1.2)]},
	# gatilho lanca mina grudenta na direcao da mira pelo lancador no teto (armas_tanuki.gd);
	# pancada = batendo num inimigo, empurra e lanca uma granada para tras
	{"nome": "Tanuki", "cena": preload("res://modelos/tanuki.glb"), "raio_roda": 0.585, "raio_corpo": 1.15, "comprimento": 4.8,
		"fogo": [Vector3(-1.41, 1.85, 2.3), Vector3(1.41, 1.85, 2.3)], "largura_fogo": 0.3, "camera": Vector2(10.4, 4.2),
		"rodas": ["roda_fe", "roda_fd", "roda_te", "roda_td"], "esteira": false, "vel": 1.0, "acel": 1.0, "giro": 1.05, "alcance": 2.8,
		"pancada": true, "torre_em": Vector3(0.93, 1.71, 2.16),
		"vida": 220.0, "arma": "mina", "municao": 3, "reserva": 0, "dano": 35.0, "intervalo": 0.5, "recarga": 8.0, "tiro_vel": 36.0, "alcance_tiro": 38.0,
		"pentes": 1, "bocas": [Vector3(0, 0.32, -1.8), Vector3(0, 0.32, -1.8)]},
]
# caminho da esteira em (frente, altura); sai de arte/tanque.py
const BITOLA := 1.672
const PASSO := 0.2805
const ESTEIRA := [Vector2(-1.584, 0.073), Vector2(1.452, 0.073), Vector2(1.98, 0.145), Vector2(2.442, 0.337), Vector2(2.706, 0.568),
	Vector2(2.818, 0.871), Vector2(2.785, 1.201), Vector2(2.574, 1.432), Vector2(2.244, 1.498), Vector2(-2.376, 1.498), Vector2(-2.706, 1.432),
	Vector2(-2.911, 1.135), Vector2(-2.911, 0.818), Vector2(-2.706, 0.508), Vector2(-2.376, 0.284), Vector2(-1.98, 0.132)]

static func volta_da_esteira() -> float:
	var total := 0.0
	for i in ESTEIRA.size():
		total += ESTEIRA[i].distance_to(ESTEIRA[(i + 1) % ESTEIRA.size()])
	return total

## Onde fica o elo que esta a d metros do comeco do caminho, no lado x.
static func pose_do_elo(d: float, x: float) -> Transform3D:
	d = fposmod(d, volta_da_esteira())
	var i := 0
	while d > ESTEIRA[i].distance_to(ESTEIRA[(i + 1) % ESTEIRA.size()]):
		d -= ESTEIRA[i].distance_to(ESTEIRA[(i + 1) % ESTEIRA.size()])
		i += 1
	var a: Vector2 = ESTEIRA[i]
	var t: Vector2 = (ESTEIRA[(i + 1) % ESTEIRA.size()] - a).normalized()
	var p: Vector2 = a + t * d
	var frente := Vector3(0, t.y, -t.x)
	var para_fora := Vector3(0, -t.x, -t.y)
	return Transform3D(Basis((-para_fora).cross(-frente), -para_fora, -frente), Vector3(x, p.y, -p.x))

var velocidade := 0.0
var vida := 0.0
var municao := 0 # total carregado
var nitro := 0.0 # 0..100, enche causando ou levando dano
var usando_nitro := false
var _pente: Array[int] = [] # cartuchos em cada arma independente
var _recarga: Array[float] = [] # segundos que faltam, por arma
var _reserva: Array[int] = [] # cartuchos guardados de cada arma
var _ativa := 0 # arma em uso (o tanque leva duas espingardas)
var _armas_nos: Array[Node3D] = [] # pecas que recuam e abaixam ao recarregar
var _repouso: Array[Vector3] = []
var _recuo: Array[float] = [0.0, 0.0]
var _lancador_torreta: Node3D # lancador fisico de minas no teto do Tanuki
var _lancador_arma: Node3D
var _lancador_boca: Node3D
var _recuo_lancador := 0.0
var _canos: Node3D
var _sons_recarga: Array[AudioStreamPlayer3D] = [] # acompanham o carro, um por arma
const Motor := preload("res://scripts/motor.gd")
const Sirene := preload("res://scripts/sirene.gd")
var _nome_recarga := {"missil": "recarga_foguete", "espingarda": "recarga_escopeta", "metralha": "recarga_metralha", "chama": "recarga_chama", "serra": "recarga_foguete"}
var morto := false
var renasce := 0.0
var combate: Node3D
var mira: Node # lugar do atirador; quando ativo, a arma segue a camera
var autoridade_remota := false # cliente prediz so movimento; combate vem do snapshot
var torre_remota := false # duo: motorista recebe o giro da torre do atirador pelo snapshot
var skin_rede := "" # vazio: perfil local/bot; rede usa id explicito, inclusive padrao
var remoto := false # carro de outro jogador (online): so mostra a pose que chega pela rede, sem fisica
var nome := "" # online: nome no kill feed
var pedido_poder := false # online: o botao de poder vai para o servidor
var sem_dano := false # partida no servidor de movimento (fase 2): o dano local fica desligado
var pedido_base := false # o jogador local pediu "voltar a base" (voltar_base.gd); vale no proximo passo
var desvio_visual := Vector3.ZERO # online: a carroceria fica onde estava e alcanca a correcao do servidor aos poucos
const ESPERA_BASE := 2.5 # segundos entre duas voltas a base
var _espera_base := 0.0
var piloto: Node # quem aperta os botoes no lugar do teclado/toque (bot); null = jogador deste aparelho
var vida_max := 0.0
var _cadencia := 0.0
var _torre: Node3D
var modelo := 0
var _colisao := CollisionShape3D.new()
var arena: Node3D
var turbo := 0.0 # segundos de turbo restantes
## Faixa de setas no sentido contrario (valores para ajustar jogando):
const SETA_LIMIAR := 0.3 # cosseno entre o carro e a seta: acima acelera, abaixo de -0,3 freia, no meio nada
const SETA_FREIO_CORTE := 0.45 # parte da velocidade perdida na hora
const SETA_FREIO_TETO := 0.55 # velocidade maxima enquanto dura, em fracao da normal
const SETA_FREIO_TEMPO := 1.5 # s, contados da saida da faixa
const SETA_FREIO_ARRASTO := 1.6 # 1/s: quao rapido o que passa do teto se perde
var freio_seta := 0.0 # segundos de freio da seta restantes
const CortinaFumaca := preload("res://scripts/cortina_fumaca.gd")
const AuraPoder := preload("res://scripts/aura_poder.gd")
var _cortina: GPUParticles3D
var poder := PoderDoCarro.new() # poder das esferas (etapa 1: esqueleto; jogador e bots tem o seu)
var _tempo_invertido := 0.0 # segundos de controles de direcao invertidos (etapa 2: Tiro inversor)
const CONTROLES_INVERSOS := {"acelerar": "frear", "frear": "acelerar", "esquerda": "direita", "direita": "esquerda"}
var _lancamento := 0.0
var _giro_roda := 0.0
var _esterco := 0.0
var _elos: Array[MultiMesh] = [] # esquerda, direita
var _andado := [0.0, 0.0]
var _comprimento := 0.0
var _chamas: Array[MeshInstance3D] = []
var partida := Transform3D()
var _visual := Node3D.new()
var _rodas: Array[Node3D] = []
var _no_chao := false
var _subida := 0.0
const LancaChamas := preload("res://scripts/lanca_chamas.gd")
const Poderes := preload("res://scripts/poderes.gd")
const PoderDoCarro := preload("res://scripts/poder_do_carro.gd")
const Poeira := preload("res://scripts/poeira.gd")
var _chama: Node3D # jato do lanca-chamas (so no carro que tem)
var _soprando := 0.0 # segundos ate o jato apagar
var soprando_rede := false # sala/online: o anfitriao diz que este carro esta com o lanca-chamas ligado
var _rodando := 0.0 # segundos derrapando sem controle
var _rodopio := 0.0 # rad/s enquanto derrapa
var _rodou := 0.0 # segundos desde o comeco da derrapagem
var _imune := 0.0 # segundos sem poder levar outra mordida de rodopiar
var _arrasto_mira := 0.0 # quanto o rodopio ainda pode arrastar a mira (rad)
# mordida do Razor: virar contra o giro encurta o rodopio (ate ~40%), depois do tranco inicial
const TRANCO := 0.35
const ARRASTO_MIRA := 1.0 # quanto do giro a camera do atirador acompanha (0 desliga)
const ARRASTO_MAX := PI * 1.5 # menos que uma volta: a mira nunca volta sozinha ao lugar
const GUARDA := 3.0 # protecao depois de rodar
var _poeira := Poeira.new()
# telemetria fisica (inspirada no VitaVehicle / G-RCP2) lida pelo motor e pelo painel
var rpm := 900.0
var marcha := 1
var carga_motor := 0.0
var freio_motor := 0.0
var patinando := 0.0
var derrapando := 0.0
var esforco_cambio := 0.0
var pressao_turbo := 0.0
var _brilho_freio := 0.0 # s de fumaca e pneu cantando no freio da seta (so aparencia)
var corte_troca := 0.0
var no_limitador := false
var impacto_pouso := 0.0
var estouro_escape := false
var _volante := 0.0
var _guinada := 0.0 # rad/s de giro do chassi, positivo = para a direita
var _ax := 0.0 # aceleracao sentida pelo chassi (frente e direita)
var _ay := 0.0
var _esterco_real := 0.0 # angulo das rodas da frente, positivo = direita
var _freando := false
var _patina_fis := 0.0 # quanto o motor passa da aderencia
var _desliza: Array[float] = [0.0, 0.0, 0.0, 0.0] # escorregamento por roda: FE, FD, TE, TD
var _rodas_base: Array[Vector3] = []
var _chao_roda: Array[float] = [0.0, 0.0, 0.0, 0.0] # altura do solo sob cada roda, FE, FD, TE, TD
var _piso_roda: Array[StringName] = [&"asfalto", &"asfalto", &"asfalto", &"asfalto"]
var _vel_arremesso := 0.0
var _vel_adern := 0.0
var _espera_batida := 0.0
var _espera_raspa := 0.0
const MarcasPneu := preload("res://scripts/marcas_pneu.gd")
var _marcas := MarcasPneu.new()
var _pausa_re := 0.0
var _punta_taco := 0.0
var _combustivel_escape := 0.0
var _brilho_estouro := 0.0
var _espera_estouro := 0.0
var _mola_y := 0.0
var _vel_mola := 0.0
var _arremesso := 0.0
var _adernamento := 0.0
var _vel_y_ant := 0.0
var _tempo_fis := 0.0
var _mat_chama_nitro := StandardMaterial3D.new()
var _mat_chama_estouro := StandardMaterial3D.new()
var _fumaca_pneus: Array[GPUParticles3D] = []
var _mat_fumaca_cor: StandardMaterial3D

func _ready() -> void:
	add_child(Motor.new())
	if piloto == null:
		add_child(Sirene.new())
	_colisao.rotation.x = PI * 0.5
	add_child(_colisao)
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.45
	floor_constant_speed = true
	add_child(_visual)
	add_child(_poeira)
	add_child(_marcas)
	add_child(AuraPoder.new())
	_montar()
	partida = global_transform

## Os modelos vem de arte/carro.py, tanque.py e interceptador.py (Blender).
var _bocas_skin: Array = []

func _montar() -> void:
	poder.limpar() # trocou de carro (ou primeiro monte): comeca sem poder
	_tempo_invertido = 0.0
	for filho in _visual.get_children():
		filho.queue_free()
	_rodas.clear()
	_chamas.clear()
	_fumaca_pneus.clear()
	var dados: Dictionary = MODELOS[modelo]
	var arq_base := str(dados.cena.resource_path.get_file().get_basename())
	var skin_id := Skins.id_de(self)
	var no: Node3D = Skins.cena_de(dados.cena, arq_base, skin_id).instantiate()
	_bocas_skin = Skins.ajuste(arq_base, "bocas", dados.bocas, skin_id)
	_visual.add_child(no)
	Skins.aplicar(no, arq_base, skin_id)
	_aplicar_rim(no)
	Escapes.abrir(no, str(dados.cena.resource_path.get_file().get_basename()))
	_rodas_base.clear()
	for nome in dados.rodas:
		var roda := no.find_child(nome, true, false) as Node3D
		if roda == null: # skin com modelo proprio, de esteira fixa no casco: nao ha roda para girar
			continue
		_rodas.append(roda)
		_rodas_base.append(roda.position)
	_elos.clear()
	var elo_no := no.find_child("elo", true, false) as MeshInstance3D
	if dados.esteira and elo_no != null:
		_montar_esteiras(elo_no)
	var dados_fogo := dados.duplicate()
	dados_fogo.fogo = Skins.ajuste(arq_base, "fogo", dados.get("fogo", []), skin_id)
	_montar_escapes_e_pneus(dados_fogo)
	var forma := CapsuleShape3D.new()
	forma.radius = dados.raio_corpo
	forma.height = dados.comprimento
	_colisao.shape = forma
	_colisao.position.y = dados.raio_corpo
	_torre = no.find_child("torre", true, false)
	if _torre == null: # carro sem torre (Tanuki): um ponto fixo no cano traseiro, de onde sai a granada
		_torre = Node3D.new()
		_torre.name = "torre"
		_torre.position = dados.get("torre_em", Vector3(0, 1.5, 0))
		no.add_child(_torre)
	_lancador_torreta = null
	_lancador_arma = null
	_lancador_boca = null
	_recuo_lancador = 0.0
	if dados.arma == "mina":
		var lanc: Dictionary = preload("res://scripts/armas_tanuki.gd").montar_lancador(no)
		_lancador_torreta = lanc.torreta
		_lancador_arma = lanc.arma
		_lancador_boca = lanc.boca
	_lento = 0.0
	vida = dados.vida
	vida_max = dados.vida
	nitro = 0.0
	_canos = no.find_child("canos", true, false)
	_armas_nos.clear()
	_repouso.clear()
	for nome in ["arma_e", "arma_d"]:
		var arma: Node3D = no.find_child(nome, true, false)
		if arma:
			_armas_nos.append(arma)
			_repouso.append(arma.position)
	_municiar()
	_zerar_fisica()
	if _chama:
		_chama.queue_free()
		_chama = null
	if dados.arma == "chama":
		_chama = LancaChamas.new()
		add_child(_chama)

## Boca da arma agora (em coordenadas do mundo) para efeitos de tiro vindos da rede.
func boca_rede(lado := 0, acionar_recuo := false) -> Dictionary:
	var dados: Dictionary = MODELOS[modelo]
	var i := clampi(lado, 0, maxi(_bocas_skin.size() - 1, 0))
	var boca: Vector3 = _torre.global_transform * _bocas_skin[i] if _torre and is_instance_valid(_torre) and i < _bocas_skin.size() else global_position
	var arma: Node3D = _armas_nos[i] if i < _armas_nos.size() else (_torre if _torre and is_instance_valid(_torre) else self)
	var fora: int = 1 if int(dados.pentes) == 1 else i * 2 - 1
	if acionar_recuo and i < _recuo.size():
		_recuo[i] = 0.05 if dados.arma == "metralha" else 0.22
	return {"boca": boca, "arma": arma, "fora": fora, "lado": i}

## Carro de outro jogador: aplica a pose recebida (a rede ja suavizou) e gira rodas e torre.
func pose_remota(t: Transform3D, vel: float, torre: float, delta: float) -> void:
	global_transform = t
	velocidade = vel
	if _torre:
		_torre.rotation.y = torre
	if _lancador_torreta:
		_lancador_torreta.rotation.y = torre
	var dados: Dictionary = MODELOS[modelo]
	_giro_roda = fposmod(_giro_roda - vel * delta / float(dados.raio_roda), TAU)
	for r in _rodas:
		r.rotation = Vector3(_giro_roda, 0.0, 0.0)
	_jato_do_cliente(soprando_rede and not morto, null)

## Velocidade atual, para quem bate medir a pancada relativa (os alvos de treino tambem tem).
## Velocidade de antes do ultimo move_and_slide (a pancada do Tanuki mede por ela, nao pela velocidade ja amassada pela colisao).
var vel_batida := Vector3.ZERO

func deslocamento() -> Vector3:
	return velocity

## Levou uma dentada: o carro escorrega na direcao da pancada e roda; volante e pedais quase nao respondem.
func derrapar(impulso: Vector3, giro: float, segundos: float) -> void:
	velocity.x += impulso.x
	velocity.z += impulso.z
	_rodopio = giro
	_rodando = segundos
	_rodou = 0.0
	_arrasto_mira = 0.0
	_poeira.emitting = true

## Mordida do Razor: quase nao sai do lugar ("sobra" e o embalo que fica) e rodopia no proprio eixo,
## arrastando a camera do atirador junto. Devolve false se ainda esta protegido do ultimo rodopio.
func mordida(impulso: Vector3, giro: float, segundos: float, sobra: float, rodopia: bool) -> bool:
	if _imune > 0.0:
		return false
	velocity.x *= sobra
	velocity.z *= sobra
	derrapar(impulso, giro, segundos)
	if rodopia:
		_imune = segundos + GUARDA
		_arrasto_mira = ARRASTO_MAX
	return true

## Para que lado esta rodando (+1 = esquerda), 0 se nao esta.
func rodopio() -> float:
	return signf(_rodopio) if _rodando > 0.0 else 0.0

func tempo_rodando() -> float:
	return _rodou if _rodando > 0.0 else 0.0

## Passou por cima de um obstaculo (caixote, tambor): perde embalo conforme o carro.
func tropecar() -> void:
	var f: Dictionary = FISICA[MODELOS[modelo].nome]
	var sobra := 1.0 - 0.35 * float(f.obstaculo)
	velocity.x *= sobra
	velocity.z *= sobra
	velocidade *= sobra
	turbo *= sobra
	_vel_mola -= 1.2 * float(f.obstaculo)

func sem_controle() -> bool:
	return _rodando > 0.0

func _montar_escapes_e_pneus(dados: Dictionary) -> void:
	_mat_chama_nitro.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_chama_nitro.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_chama_nitro.albedo_color = Color(0.25, 0.85, 1.0, 0.82)
	_mat_chama_estouro.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_chama_estouro.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_chama_estouro.albedo_color = Color(1.0, 0.62, 0.14, 0.92)
	var larg: float = dados.get("largura_fogo", 0.2)
	for boca_pos in dados.get("fogo", []):
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = larg * 0.55
		cone.height = 0.75
		cone.radial_segments = 8
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = _mat_chama_nitro
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation.x = PI * 0.5
		mi.position = boca_pos + Vector3(0, 0, 0.36)
		mi.visible = false
		_visual.add_child(mi)
		_chamas.append(mi)
	# poeira e fumaca macia dos pneus traseiros (ou esteiras) conforme derrapagem e terreno
	_mat_fumaca_cor = StandardMaterial3D.new()
	_mat_fumaca_cor.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_fumaca_cor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_fumaca_cor.vertex_color_use_as_albedo = true
	_mat_fumaca_cor.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mat_fumaca_cor.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mat_fumaca_cor.albedo_texture = _textura_fumaca()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.05, 1.05)
	quad.material = _mat_fumaca_cor
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0, 0.45, 1.0)
	proc.spread = 28.0
	proc.initial_velocity_min = 1.2
	proc.initial_velocity_max = 3.2
	proc.gravity = Vector3(0, 0.65, 0)
	proc.damping_min = 2.0
	proc.damping_max = 3.5
	proc.scale_min = 0.55
	proc.scale_max = 1.45
	proc.angle_min = 0.0
	proc.angle_max = 360.0
	var curva_esc := Curve.new()
	curva_esc.add_point(Vector2(0.0, 0.45))
	curva_esc.add_point(Vector2(0.45, 1.0))
	curva_esc.add_point(Vector2(1.0, 1.35))
	var tex_esc := CurveTexture.new()
	tex_esc.curve = curva_esc
	proc.scale_curve = tex_esc
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.18, 0.65, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.48), Color(1, 1, 1, 0.24), Color(1, 1, 1, 0.0)])
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	proc.color_ramp = tex
	var z_tras: float = dados.comprimento * 0.34
	var x_roda: float = BITOLA if dados.esteira else dados.raio_corpo * 0.92
	for s in [-1.0, 1.0]:
		var p := GPUParticles3D.new()
		p.amount = 8 if preload("res://scripts/mobile.gd").ativo() else 16
		p.lifetime = 0.55
		p.explosiveness = 0.05
		p.visibility_range_end = 95.0
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.process_material = proc
		p.draw_pass_1 = quad
		p.position = Vector3(x_roda * s, 0.16, z_tras)
		p.emitting = false
		_visual.add_child(p)
		_fumaca_pneus.append(p)

static var _tex_fumaca: ImageTexture

## Textura radial macia (128x128 com mipmaps) compartilhada entre todos os carros para eliminar fumaca quadrada/pixelada.
static func _textura_fumaca() -> ImageTexture:
	if _tex_fumaca != null:
		return _tex_fumaca
	const TAM := 128
	var img := Image.create(TAM, TAM, false, Image.FORMAT_RGBA8)
	var c := (TAM - 1) * 0.5
	for y in TAM:
		for x in TAM:
			var dx := (x - c) / c
			var dy := (y - c) / c
			# Soma leve de 3 lobulos para nuvem estilizada organica sem bordas duras
			var d0 := sqrt(dx * dx + dy * dy)
			var d1 := sqrt((dx + 0.16) * (dx + 0.16) + (dy - 0.10) * (dy - 0.10))
			var d2 := sqrt((dx - 0.14) * (dx - 0.14) + (dy + 0.12) * (dy + 0.12))
			var a := clampf(1.0 - smoothstep(0.18, 0.96, d0), 0.0, 1.0)
			a = maxf(a, clampf(1.0 - smoothstep(0.10, 0.72, d1), 0.0, 1.0) * 0.78)
			a = maxf(a, clampf(1.0 - smoothstep(0.10, 0.72, d2), 0.0, 1.0) * 0.78)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	img.generate_mipmaps()
	_tex_fumaca = ImageTexture.create_from_image(img)
	return _tex_fumaca

## Rim light (Fresnel barato embutido) nos materiais do carro para destacar o chassi escuro do asfalto.
static func _aplicar_rim(raiz: Node) -> void:
	for n in raiz.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(s)
			if m == null:
				m = mi.mesh.surface_get_material(s)
			if m is StandardMaterial3D:
				var sm := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				if sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not sm.rim_enabled:
					sm.rim_enabled = true
					sm.rim = 0.36
					sm.rim_tint = 0.45
					mi.set_surface_override_material(s, sm)

func reserva_total() -> int:
	var total := 0
	for n in _reserva:
		total += n
	return total

## 0..1 do pente que esta sendo trocado (o mais adiantado).
func recarga_feita() -> float:
	var feita := 0.0
	for t in _recarga:
		if t > 0.0:
			feita = maxf(feita, 1.0 - t / MODELOS[modelo].recarga)
	return feita

func _municiar() -> void:
	_calar_recargas()
	var dados: Dictionary = MODELOS[modelo]
	_pente.clear()
	_recarga.clear()
	_reserva.clear()
	for i in dados.pentes:
		_pente.append(dados.municao)
		_recarga.append(0.0)
		_reserva.append(dados.reserva)
	_ativa = 0
	_recuo = [0.0, 0.0]
	municao = dados.municao * dados.pentes

## Os elos sao um so modelo repetido ao longo do caminho, para poderem correr.
func _montar_esteiras(elo: MeshInstance3D) -> void:
	_comprimento = volta_da_esteira()
	for lado in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = elo.mesh
		mm.instance_count = roundi(_comprimento / PASSO)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		_visual.add_child(mmi)
		_elos.append(mm)
		_posicionar_elos(lado)
	elo.visible = false

func _posicionar_elos(lado: int) -> void:
	var mm := _elos[lado]
	var x := -BITOLA if lado == 0 else BITOLA
	for k in mm.instance_count:
		mm.set_instance_transform(k, pose_do_elo(_comprimento * k / mm.instance_count + _andado[lado], x))

func trocar_modelo() -> void:
	modelo = (modelo + 1) % MODELOS.size()
	_montar()

## Faixa de setas: tranco imediato e velocidade extra por alguns segundos.
func acelerar_turbo() -> void:
	if turbo <= 0.0:
		var frente := -global_transform.basis.z
		velocidade = maxf(velocidade, 36.0 * MODELOS[modelo].vel)
		velocity.x = frente.x * velocidade
		velocity.z = frente.z * velocidade
	turbo = 2.0
	freio_seta = 0.0

## Quanto o carro vai no sentido da seta (1 = a favor, -1 = contra). Vale para onde ele anda, e nao para onde aponta,
## que em derrapagem e de re e diferente; quase parado, vale a frente.
func sentido_da_seta(dir: Vector2) -> float:
	var anda := Vector2(velocity.x, velocity.z)
	if anda.length() > 3.0:
		return anda.normalized().dot(dir)
	var frente := -global_transform.basis.z
	return Vector2(frente.x, frente.z).normalized().dot(dir)

## O carro esta em cima de uma faixa de setas. Devolve true quando o freio comeca (para o efeito).
func pisar_seta(dir: Vector2) -> bool:
	var sentido := sentido_da_seta(dir)
	var frente := -global_transform.basis.z
	if sentido > SETA_LIMIAR:
		if velocidade >= 0.0 and Vector2(frente.x, frente.z).dot(dir) > 0.0: # o tranco empurra para a frente do carro
			acelerar_turbo()
		return false
	if sentido >= -SETA_LIMIAR or Vector2(velocity.x, velocity.z).length() < 1.0:
		return false
	var comecou := freio_seta <= 0.0
	freio_seta = SETA_FREIO_TEMPO
	turbo = 0.0
	if comecou:
		velocity.x *= 1.0 - SETA_FREIO_CORTE
		velocity.z *= 1.0 - SETA_FREIO_CORTE
		velocidade *= 1.0 - SETA_FREIO_CORTE
	return comecou

## So o que se ve e ouve no freio da seta: mergulho, faiscas, fumaca, risco no chao e pneu cantando (tudo ja
## existia no jogo). Nao mexe em "derrapando", que tira precisao da mira.
func efeito_freio_seta() -> void:
	_vel_arremesso -= 1.0
	_brilho_freio = 0.6
	var faiscas: Variant = combate.get("faiscas") if combate else null
	if faiscas:
		var meia: float = BITOLA if MODELOS[modelo].esteira else float(FISICA[MODELOS[modelo].nome].bitola) * 0.5
		var frente := -global_transform.basis.z
		for x in [-meia, meia]:
			faiscas.raspar(global_transform * Vector3(x, 0.1, 0.8), frente, 0.6)

func centro() -> Vector3:
	return global_position + Vector3(0, MODELOS[modelo].raio_corpo, 0)

## Turbo da pista ou nitro da barra.
func acelerado() -> bool:
	return turbo > 0.0 or usando_nitro

func receber(dano: float) -> void:
	if sem_dano:
		return
	vida -= dano
	if vida <= 0.0:
		vida = 0.0
		morto = true
		poder.cancelar() # morreu: perde o poder guardado e cancela o efeito ativo
		_atualizar_cortina()
		_tempo_invertido = 0.0 # morreu: controles voltam ao normal
		_calar_recargas()
		_rodando = 0.0
		_imune = 0.0
		_poeira.emitting = false
		if _chama:
			_chama.parar()
		renasce = combate.RENASCE
		combate.destrocos.soltar(_visual)
		combate.explodir(global_position, 2.0 if modelo == 1 else 1.4, Skins.estilo_de(self))
		_visual.visible = false
		turbo = 0.0
		freio_seta = 0.0

func _renascer() -> void:
	morto = false
	poder.limpar() # renasce sem o poder perdido na morte
	_tempo_invertido = 0.0
	_visual.visible = true
	vida = MODELOS[modelo].vida
	_municiar()
	nitro = 0.0
	_lento = 0.0
	freio_seta = 0.0
	global_transform = partida
	velocity = Vector3.ZERO
	velocidade = 0.0
	rpm = 900.0
	marcha = 1
	_zerar_fisica()
	_mola_y = 0.0
	_vel_mola = 0.0
	_arremesso = 0.0
	_adernamento = 0.0

## Gira a torre para o alvo (automatica) ou para a mira (manual). Devolve o alvo escolhido (null no manual).
func _mirar_torre(delta: float, dados: Dictionary) -> Node3D:
	var alcance_tiro: float = dados.alcance_tiro * Poderes.fator_alcance(self)
	var alvo: Node3D = combate.alvo_para(centro(), -global_transform.basis.z, alcance_tiro, 180.0, self)
	var angulo := 0.0
	if alvo:
		var local: Vector3 = _visual.global_basis.inverse() * (alvo.centro() - centro())
		angulo = atan2(-local.x, -local.z)
	if mira and mira.ativa: # manual: a torre persegue a mira com velocidade limitada
		alvo = null
		var para: Vector3 = _visual.global_basis.inverse() * (mira.destino() - centro())
		var falta := wrapf(atan2(-para.x, -para.z) - _torre.rotation.y, -PI, PI)
		var passo: float = mira.GIRO_ARMA[dados.arma] * delta
		_torre.rotation.y += clampf(falta, -passo, passo)
	elif not sem_controle(): # rodopiando, a torre automatica gira junto com o carro
		_torre.rotation.y = lerp_angle(_torre.rotation.y, angulo, 1.0 - exp(-9.0 * delta))
	return alvo

func _jato_do_cliente(ligado: bool, alvo: Node3D) -> void:
	if _chama == null:
		return
	if ligado:
		_jatos(MODELOS[modelo], alvo)
	else:
		_chama.acompanhar(global_position)
		_chama.parar()

## Atirador: a torre segue o alvo mais proximo; segurar o gatilho atira em sequencia.
func _armas(delta: float) -> void:
	var dados: Dictionary = MODELOS[modelo]
	if autoridade_remota:
		var alvo_r: Node3D = null if torre_remota else _mirar_torre(delta, dados)
		_animar_armas(delta)
		if _chama != null:
			_jato_do_cliente(not morto and _segura("atirar") and _pente[0] > 0, alvo_r)
		return
	_cadencia = maxf(_cadencia - delta, 0.0)
	_imune = maxf(_imune - delta, 0.0)
	if dados.arma == "mina":
		_minas(delta, dados)
		return
	for i in _pente.size():
		if _recarga[i] > 0.0:
			_recarga[i] -= delta
			if _recarga[i] <= 0.0:
				var poe := mini(dados.municao - _pente[i], _reserva[i])
				_pente[i] += poe
				_reserva[i] -= poe
				combate.som.tocar("pronta", _torre.global_position)
	# arma em uso vazia: passa para a outra, se ela estiver carregada
	if _pente[_ativa] <= 0 and _pente.size() > 1 and _pente[1 - _ativa] > 0:
		_ativa = 1 - _ativa

	var alvo: Node3D = _mirar_torre(delta, dados)
	_animar_armas(delta)

	if _segura("atirar") and _cadencia <= 0.001 and _pente[_ativa] > 0:
		if dados.arma == "chama":
			_soprar(dados, alvo)
		else:
			_atirar(dados, alvo)
	elif _apertou("atirar") and _pente[_ativa] <= 0:
		combate.som.tocar("vazio", _torre.global_position)
	municao = 0
	for n in _pente:
		municao += n
	if _chama:
		_soprando -= delta
		if _soprando > 0.0:
			_jatos(dados, alvo)
		else:
			_chama.acompanhar(global_position)
			_chama.parar()

## Posicao mundial da boca externa do lancador de minas no teto do Tanuki.
func boca_lancador_mina() -> Vector3:
	if _lancador_boca != null and is_instance_valid(_lancador_boca):
		return _lancador_boca.global_position
	return global_transform * Vector3(0.0, 4.28, -0.68)

## Tanuki: gira o lancador no teto na direcao da mira e lanca a mina pela boca externa do cano.
## As cargas voltam sozinhas, uma a cada "recarga" segundos, ate o maximo ("municao").
func _minas(delta: float, dados: Dictionary) -> void:
	if _pente[0] < dados.municao:
		if _recarga[0] <= 0.0:
			_recarga[0] = dados.recarga
		_recarga[0] -= delta
		if _recarga[0] <= 0.0:
			_pente[0] += 1
			_recarga[0] = dados.recarga if _pente[0] < dados.municao else 0.0
			combate.som.tocar("pronta", global_position + Vector3.UP)
	else:
		_recarga[0] = 0.0
	var alcance: float = float(dados.alcance_tiro) * Poderes.fator_alcance(self)
	var alvo: Node3D = null if (mira and mira.ativa) else combate.alvo_para(centro(), -global_transform.basis.z, alcance, 75.0, self)
	if _lancador_torreta != null and is_instance_valid(_lancador_torreta):
		if mira and mira.ativa:
			var para_m: Vector3 = _visual.global_basis.inverse() * (mira.destino() - _lancador_torreta.global_position)
			var falta := wrapf(atan2(-para_m.x, -para_m.z) - _lancador_torreta.rotation.y, -PI, PI)
			var passo: float = maxf(float(mira.GIRO_ARMA.get("mina", 6.0)), 6.0) * delta
			_lancador_torreta.rotation.y += clampf(falta, -passo, passo)
		elif not sem_controle():
			var ang_alvo := 0.0
			if alvo != null:
				var para_a: Vector3 = _visual.global_basis.inverse() * (alvo.centro() - _lancador_torreta.global_position)
				ang_alvo = atan2(-para_a.x, -para_a.z)
			_lancador_torreta.rotation.y = lerp_angle(_lancador_torreta.rotation.y, ang_alvo, 1.0 - exp(-10.0 * delta))
		if _torre != null:
			_torre.rotation.y = _lancador_torreta.rotation.y
	_animar_armas(delta)
	if _segura("atirar") and _cadencia <= 0.001 and _pente[0] > 0 and combate.get("tanuki") != null:
		_cadencia = dados.intervalo
		_pente[0] -= 1
		var origem: Vector3 = boca_lancador_mina()
		var destino: Vector3
		if mira and mira.ativa:
			destino = mira.destino()
		elif alvo != null:
			destino = alvo.centro()
		else:
			var frente_cano := -_lancador_torreta.global_basis.z if (_lancador_torreta != null and is_instance_valid(_lancador_torreta)) else -global_transform.basis.z
			destino = origem + frente_cano * (alcance * 0.85) + Vector3.DOWN * 2.4
		_recuo_lancador = 0.20
		combate.tanuki.lancar_mina(self, origem, destino)
	elif _apertou("atirar") and _pente[0] <= 0:
		combate.som.tocar("vazio", global_position + Vector3.UP)
	municao = _pente[0]

## Lentidao (mina e serra): o teto de velocidade cai pela metade por alguns segundos.
const LENTIDAO := 0.5
var _lento := 0.0

func atrasar(segundos: float) -> void:
	if morto or sem_dano:
		return
	_lento = maxf(_lento, segundos)
	velocity.x *= 0.55
	velocity.z *= 0.55
	velocidade *= 0.55

func esta_lento() -> bool:
	return _lento > 0.0

## Lanca-chamas: um gole de combustivel a cada decimo de segundo, pelos dois bicos juntos.
func _soprar(dados: Dictionary, alvo: Node3D) -> void:
	_cadencia = dados.intervalo
	_pente[0] -= 1
	_soprando = dados.intervalo + 0.06
	var b := _bicos(dados, alvo)
	combate.soprar(self, (b[0][0] + b[0][1]) * 0.5, ((b[1][0] + b[1][1]) as Vector3).normalized(), dados.dano)
	if _pente[0] <= 0 and _reserva[0] > 0:
		_recarga[0] = dados.recarga
		_som_recarga(0, dados)

## [bocas, direcoes] dos dois bicos neste instante.
func _bicos(dados: Dictionary, alvo: Node3D) -> Array:
	var bocas := []
	var direcoes := []
	for i in 2:
		var boca: Vector3 = _torre.global_transform * _bocas_skin[i]
		var d: Vector3 = -_torre.global_basis.z
		if mira and mira.get("ativa") == true: # o carro remoto tem um piloto parado no lugar da mira
			d = direcao_manual(boca)
		elif alvo: # a torre ainda pode estar girando: so a altura e corrigida
			var ate: Vector3 = alvo.centro() - boca
			d = (Vector3(d.x, 0, d.z).normalized() * Vector2(ate.x, ate.z).length() + Vector3(0, ate.y, 0)).normalized()
		bocas.append(boca)
		direcoes.append(d)
	return [bocas, direcoes]

func _jatos(dados: Dictionary, alvo: Node3D) -> void:
	var b := _bicos(dados, alvo)
	var livres := []
	var alc_chama: float = combate.BALISTICA.chama[1] * Poderes.fator_alcance(self)
	_chama.alcance = alc_chama
	for i in 2:
		livres.append(combate.livre_ate(self, b[0][i], b[1][i], alc_chama))
		_recuo[i] = 0.03 + randf() * 0.02 # treme com a pressao
	_chama.soprar(global_position, b[0], b[1], livres)

func _atirar(dados: Dictionary, alvo: Node3D) -> void:
	_cadencia = dados.intervalo
	_pente[_ativa] -= 1
	var lado := _ativa # com duas armas, cada uma dispara do seu lado
	var boca: Vector3 = _torre.global_transform * _bocas_skin[lado]
	var direcao: Vector3 = (alvo.centro() - boca).normalized() if alvo else -_torre.global_basis.z
	if mira and mira.ativa:
		direcao = direcao_manual(boca)
		alvo = mira.travado # so o foguete usa
	_recuo[lado] = 0.05 if dados.arma == "metralha" else 0.22
	var tipo: String = "chumbo" if dados.arma == "espingarda" else dados.arma
	var fora: int = 1 if dados.pentes == 1 else lado * 2 - 1 # -1 esquerda, 1 direita
	combate.vfx.atirador_local = piloto == null and mira != null and mira.ativa
	var arma: Node3D = _armas_nos[lado] if lado < _armas_nos.size() else _torre # abaixa na recarga, e o fio vai junto
	if dados.arma != "serra": # o disco que sai e o proprio efeito
		combate.vfx.disparo(tipo, boca, direcao, self, fora, arma)
	match dados.arma:
		"serra":
			pass
		"missil":
			combate.som.distante("foguete_tiro", boca)
		"espingarda":
			combate.som.distante("escopeta", boca)
		_:
			combate.som.rajada(self, boca)
	match dados.arma:
		"serra":
			combate.tanuki.lancar_serra(self, boca, direcao, dados.tiro_vel)
		"espingarda": # 8 bagos espalhados
			for i in 8:
				var espalha := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * 0.045
				combate.disparar(self, boca, (direcao + espalha).normalized(), "chumbo", dados.tiro_vel, dados.dano, null, 0.4)
		"metralha":
			var espalha := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.02
			combate.disparar(self, boca, (direcao + espalha).normalized(), "metralha", dados.tiro_vel, dados.dano)
		_:
			combate.disparar(self, boca, direcao, dados.arma, dados.tiro_vel, dados.dano, alvo)
	if dados.get("alterna", false):
		# um tiro de cada lado; so recarrega quando os dois esvaziam, e os dois juntos
		var outra := 1 - lado
		if _pente[outra] > 0:
			_ativa = outra
		elif _pente[lado] <= 0:
			_ativa = 0
			for i in _pente.size():
				if _reserva[i] > 0:
					_recarga[i] = dados.recarga
					combate.vfx.fumegar(self, tipo, i * 2 - 1, dados.recarga)
			if reserva_total() > 0:
				_som_recarga(0, dados)
	elif _pente[_ativa] <= 0 and _reserva[_ativa] > 0:
		_recarga[_ativa] = dados.recarga
		if tipo == "chumbo":
			combate.vfx.fumegar(self, tipo, fora, dados.recarga)
		_som_recarga(lado, dados)

## Para onde sai o tiro manual: vai ao ponto mirado, mas so se a torre ja chegou la.
func direcao_manual(boca: Vector3) -> Vector3:
	var d: Vector3 = mira.destino() - boca
	var cano := -_torre.global_basis.z
	var plano_cano := Vector3(cano.x, 0, cano.z).normalized()
	var plano := Vector3(d.x, 0, d.z)
	if plano_cano.angle_to(plano) < deg_to_rad(12.0):
		return d.normalized()
	return (plano_cano * plano.length() + Vector3(0, d.y, 0)).normalized()

## Ponto onde os canos estao apontando agora, a mesma distancia da mira.
func ponto_dos_canos() -> Vector3:
	if MODELOS[modelo].arma == "mina":
		if _lancador_boca != null and _lancador_torreta != null and is_instance_valid(_lancador_boca):
			var b: Vector3 = _lancador_boca.global_position
			var d: Vector3 = mira.destino() - b
			var cano: Vector3 = -_lancador_torreta.global_basis.z
			var plano_c := Vector3(cano.x, 0.0, cano.z).normalized()
			var plano_d := Vector3(d.x, 0.0, d.z)
			if plano_c.angle_to(plano_d) < deg_to_rad(12.0):
				return mira.destino()
			return b + (plano_c * plano_d.length() + Vector3(0.0, d.y, 0.0))
		return mira.destino()
	var boca: Vector3 = _torre.global_transform * Vector3(0, _bocas_skin[0].y, _bocas_skin[0].z)
	return boca + direcao_manual(boca) * boca.distance_to(mira.destino())

func _som_recarga(lado: int, dados: Dictionary) -> void:
	if piloto != null and preload("res://scripts/mobile.gd").ativo():
		return
	while _sons_recarga.size() <= lado:
		var v := AudioStreamPlayer3D.new()
		add_child(v)
		_sons_recarga.append(v)
	var s := _sons_recarga[lado]
	combate.som.ajustar(s, _nome_recarga[dados.arma])
	s.pitch_scale = 1.0 # o tempo tem de bater com a recarga
	s.position = Vector3(_bocas_skin[lado].x, 1.5, 0)
	s.play()

func _calar_recargas() -> void:
	for s in _sons_recarga:
		s.stop()

## Recuo a cada tiro, arma abaixada enquanto recarrega e canos girando.
func _animar_armas(delta: float) -> void:
	for i in _armas_nos.size():
		var k := mini(i, _recarga.size() - 1)
		_recuo[i] = move_toward(_recuo[i], 0.0, delta * 1.4)
		_armas_nos[i].position = _repouso[i] + Vector3(0, 0, _recuo[i])
		var baixa := -0.55 if _recarga[k] > 0.0 else 0.0
		_armas_nos[i].rotation.x = lerp_angle(_armas_nos[i].rotation.x, baixa, 1.0 - exp(-10.0 * delta))
	if _canos and _segura("atirar") and _pente[0] > 0:
		_canos.rotate_z(28.0 * delta)
	if _lancador_arma != null and is_instance_valid(_lancador_arma):
		_recuo_lancador = move_toward(_recuo_lancador, 0.0, delta * 1.4)
		_lancador_arma.position.z = _recuo_lancador

## Tiro inversor (etapa 2): troca acelerar<->frear e esquerda<->direita por "segundos".
## A troca acontece na leitura dos controles (_forca/_segura), depois do input: vale igual
## para o jogador local no PC (teclado/mouse) e no celular (toque, que tambem aperta as
## acoes do InputMap) e para os botoes que o bot aperta (piloto.forca). Atirar, derrapar,
## nitro, mira e reiniciar nao mudam.
func inverter_controles(segundos: float) -> void:
	_tempo_invertido = maxf(segundos, 0.0)

func controles_invertidos() -> bool:
	return _tempo_invertido > 0.0

## Acao que o carro vai ler de fato agora (a inversa, se o Tiro inversor estiver valendo).
func acao_efetiva(acao: String) -> String:
	if _tempo_invertido > 0.0 and CONTROLES_INVERSOS.has(acao):
		return CONTROLES_INVERSOS[acao]
	return acao

func _forca(acao: String) -> float:
	var qual := acao_efetiva(acao)
	return piloto.forca(qual) if piloto else Input.get_action_strength(qual)

func _segura(acao: String) -> bool:
	var qual := acao_efetiva(acao)
	return piloto.forca(qual) > 0.5 if piloto else Input.is_action_pressed(qual)

## Botoes de um toque (trocar de carro, voltar a base, gatilho vazio): so o jogador do aparelho.
func _apertou(acao: String) -> bool:
	return piloto == null and Input.is_action_just_pressed(acao)

## Cortina de fumaca ligada: os outros nao veem o carro (minimapa, etiqueta, mira) a mais de 12 m.
func oculto() -> bool:
	return not morto and poder.ativo_id("cortina_fumaca")

func _atualizar_cortina() -> void:
	var quer := oculto()
	if quer and _cortina == null:
		_cortina = CortinaFumaca.new()
		add_child(_cortina)
	if _cortina and quer != _cortina.emitting:
		if quer:
			_cortina.soltar()
		else:
			_cortina.parar()

## Aciona o poder guardado (tecla Q no PC, botao PODER no celular; testes chamam direto).
## Ponto de extensao do duo: "quem" pode ser "motorista" (movimento/defesa) ou "atirador"
## (ataque); vazio = o jogador local de hoje, que responde pelo carro inteiro.
## Poderes.quem_aciona(id) diz de quem e o poder guardado.
func usar_poder(quem := "") -> bool:
	if morto:
		return false
	if autoridade_remota:
		pedido_poder = true
		return false
	return poder.usar(quem)

## Plataforma de mola.
func lancar(forca: float) -> void:
	_lancamento = forca

func _physics_process(delta: float) -> void:
	if remoto:
		return
	_tempo_fis += delta
	_espera_base = maxf(_espera_base - delta, 0.0)
	impacto_pouso = 0.0
	estouro_escape = false
	var acel_in := _forca("acelerar")
	var freio_in := _forca("frear")
	var gas := acel_in - freio_in
	var giro_bruto := _forca("direita") - _forca("esquerda")
	var derrapa := _segura("derrapar")
	var chao := is_on_floor()
	var frente := -global_transform.basis.z
	var direita := global_transform.basis.x
	var dados: Dictionary = MODELOS[modelo]
	if morto:
		renasce -= delta
		poder.cancelar()
		_tempo_invertido = 0.0
		velocity = Vector3.ZERO
		velocidade = 0.0
		usando_nitro = false
		carga_motor = 0.0
		freio_motor = 0.0
		patinando = 0.0
		derrapando = 0.0
		pressao_turbo = 0.0
		if renasce <= 0.0 and not autoridade_remota:
			_renascer()
		return
	# Poder das esferas (etapa 1: so o esqueleto: tempo restante, usos e registro).
	if not autoridade_remota:
		poder.atualizar(delta)
	_atualizar_cortina()
	_tempo_invertido = maxf(_tempo_invertido - delta, 0.0)
	if InputMap.has_action("poder") and _apertou("poder"):
		usar_poder()
	usando_nitro = _segura("nitro") and nitro > 0.0 and chao
	if usando_nitro:
		nitro = maxf(nitro - 30.0 * delta, 0.0)

	var piso: Vector2 = arena.terreno_em(global_position)
	turbo = maxf(turbo - delta, 0.0)
	freio_seta = maxf(freio_seta - delta, 0.0)
	_brilho_freio = maxf(_brilho_freio - delta, 0.0)
	_lento = maxf(_lento - delta, 0.0)
	corte_troca = maxf(corte_troca - delta, 0.0)
	_punta_taco = maxf(_punta_taco - delta, 0.0)
	_pausa_re = maxf(_pausa_re - delta, 0.0)
	_brilho_estouro = maxf(_brilho_estouro - delta, 0.0)
	_espera_estouro = maxf(_espera_estouro - delta, 0.0)

	# volante progressivo: o teclado vira um giro de mao, e volta rapido ao inverter
	var taxa_volante := lerpf(9.0, 4.5, clampf(absf(velocidade) / 24.0, 0.0, 1.0)) # rapido: toque curto vira pouco
	if absf(giro_bruto) < 0.01:
		taxa_volante = 12.0
	elif giro_bruto * _volante < -0.02:
		taxa_volante = 18.0
	elif absf(giro_bruto) < 0.95:
		taxa_volante = 14.0 # alavanca ou toque: acompanha o dedo
	if dados.esteira:
		taxa_volante *= 1.6 # o tanque responde na hora
	_volante = move_toward(_volante, giro_bruto, taxa_volante * delta)

	var normal_chao := get_floor_normal() if chao else Vector3.UP
	var subindo := clampf(-frente.dot(normal_chao), -0.6, 0.6) if chao else 0.0
	var rotacao := _dirigir(delta, dados, piso, chao, subindo, gas, derrapa)
	frente = -global_transform.basis.z
	direita = global_transform.basis.x
	var v_long := Vector3(velocity.x, 0.0, velocity.z).dot(frente)
	var v_lat := Vector3(velocity.x, 0.0, velocity.z).dot(direita)
	# leve downforce em alta velocidade mantem o carro firme nas ondulacoes sem cortar saltos
	var downforce := (0.12 * absf(v_long)) if (chao and _lancamento <= 0.0 and velocity.y <= 0.5) else 0.0
	velocity.y -= (GRAVIDADE + downforce) * delta
	var lancamento_ativo := _lancamento > 0.0
	if lancamento_ativo:
		velocity.y = _lancamento
		_lancamento = 0.0
		floor_snap_length = 0.0
		_no_chao = false
	elif velocity.y <= 0.0:
		# subindo rapido, o "grude" no chao fica desligado: na crista o carro sai voando em vez de descer colado
		# na outra face (0,45 m por passo seguravam descidas de ate 40 graus a 30 m/s)
		floor_snap_length = 0.0 if _subida > SUBIDA_PULO else 0.45
	_vel_y_ant = velocity.y
	var antes_batida := velocity
	vel_batida = velocity
	move_and_slide()
	_bater(delta, antes_batida)
	arena.interagir(self)
	_armas(delta)

	if is_on_wall(): # encostado, o giro morre
		velocidade = velocity.dot(-global_transform.basis.z)
		_guinada *= exp(-3.0 * delta)
	# Carroceria e correcao de penetracao podem subir o corpo, mas nao sao rampas.
	var contato_carro := false
	for i in get_slide_collision_count():
		if combate.eh_carro(get_slide_collision(i).get_collider()):
			contato_carro = true
			break
	if not lancamento_ativo:
		if contato_carro:
			velocity.y = minf(velocity.y, maxf(antes_batida.y, 0.0))
		elif _no_chao and not is_on_floor():
			var subida := minf(_subida, LIMITE_SUBIDA_NATURAL)
			var vertical := maxf(antes_batida.y, subida if subida > SUBIDA_PULO else 0.0)
			velocity.y = vertical if subida > SUBIDA_PULO else minf(velocity.y, vertical)
	# detecta pouso para comprimir a suspensao e avisar o audio
	var pousou := not _no_chao and is_on_floor()
	if pousou and _vel_y_ant < -3.2:
		var queda := minf(-_vel_y_ant, 22.0)
		impacto_pouso = clampf((queda - 3.0) / 14.0, 0.15, 1.0)
		_vel_mola -= clampf(queda * 0.16, 0.35, 2.2)
	if (chao or lancamento_ativo) and not is_on_floor() and (velocity.y > SUBIDA_PULO or contato_carro or lancamento_ativo):
		if combate.get("carro") == self:
			var des := get_tree().root.get_node_or_null("Desempenho")
			if des and des.habilitado:
				des.registrar_vertical({
					"origem": "fisica", "y": snappedf(global_position.y, 0.001),
					"vy_antes": snappedf(antes_batida.y, 0.001), "vy_depois": snappedf(velocity.y, 0.001),
					"subida_anterior": snappedf(_subida, 0.001), "contato_carro": contato_carro,
					"impulso_explicito": lancamento_ativo,
				})
	_no_chao = is_on_floor()
	_subida = 0.0
	if _no_chao and not contato_carro:
		var normal := get_floor_normal()
		# Projeta o embalo horizontal na inclinacao; ignora subida de recuperacao
		# em emendas da malha, degraus e reconciliacoes da rede.
		var tangente_y := -(velocity.x * normal.x + velocity.z * normal.z) / maxf(normal.y, 0.01)
		_subida = clampf(minf(get_real_velocity().y, tangente_y), 0.0, LIMITE_SUBIDA_NATURAL)

	_atualizar_trem_de_forca(delta, dados, piso, subindo, acel_in, freio_in, _freando, derrapa)
	_atualizar_suspensao_e_efeitos(delta, dados, frente, direita, v_long, v_lat, rotacao)

	if _apertou("trocar"):
		trocar_modelo()

	# voltar a base: o jogador segura R ou o botao (voltar_base.gd); no servidor vem no input ("voltar")
	var voltar: bool = pedido_base or (piloto != null and piloto.forca("voltar") > 0.5)
	pedido_base = false
	if voltar and pode_voltar_base():
		_espera_base = ESPERA_BASE
		_ir_para_base()
	elif (piloto and _segura("reiniciar")) or global_position.y < -20.0: # bot encalhado ou caiu do mapa
		_ir_para_base()

## Estado escondido que o proximo passo de fisica usa, alem de pose e velocidades. O servidor de partida manda o
## do proprio carro a cada snapshot, para a predicao do cliente nao seguir errando depois de uma correcao
## (marcha com histerese, ondulacao do piso pelo relogio, volante progressivo, rodopio, esperas).
const ESTADO_FISICO := ["_volante", "_ax", "_ay", "marcha", "corte_troca", "_pausa_re", "_no_chao", "_subida", "_lancamento",
	"_rodando", "_rodopio", "_rodou", "_imune", "_espera_base", "_espera_batida", "_tempo_fis", "_tempo_invertido", "floor_snap_length"]

func estado_fisico() -> Array:
	var lista := []
	for nome in ESTADO_FISICO:
		lista.append(get(nome))
	return lista

## Soma ao estado atual a diferenca entre o servidor e o previsto para o mesmo passo (texto da rede: numeros
## podem chegar como float).
func corrigir_estado_fisico(servidor: Array, previsto: Array) -> void:
	if servidor.size() != ESTADO_FISICO.size() or previsto.size() != ESTADO_FISICO.size():
		return
	for i in ESTADO_FISICO.size():
		var nome: String = ESTADO_FISICO[i]
		var atual: Variant = get(nome)
		if atual is bool:
			if bool(servidor[i]) != bool(previsto[i]):
				set(nome, bool(servidor[i]))
		elif atual is int:
			set(nome, clampi(atual + int(servidor[i]) - int(previsto[i]), 1, 6) if nome == "marcha" else atual + int(servidor[i]) - int(previsto[i]))
		else:
			var novo_v := float(atual) + float(servidor[i]) - float(previsto[i])
			set(nome, maxf(novo_v, 0.0) if nome == "floor_snap_length" else novo_v)

## Pode voltar a base agora: vivo, fora da espera entre duas voltas e sem estar no ar (preso em pedras vale).
func pode_voltar_base() -> bool:
	return not morto and _espera_base <= 0.0 and not no_ar()

## No ar de verdade: sem chao e sem nada a 2 m abaixo do carro (saltos e quedas, nao um carro encalhado).
func no_ar() -> bool:
	if is_on_floor():
		return false
	var consulta := PhysicsRayQueryParameters3D.create(centro(), centro() + Vector3.DOWN * (MODELOS[modelo].raio_corpo + 2.0))
	consulta.exclude = [get_rid()]
	consulta.hit_from_inside = true # encalhado numa pedra o raio nasce dentro dela
	return get_world_3d().direct_space_state.intersect_ray(consulta).is_empty()

## Segundos que faltam para poder voltar a base de novo.
func espera_base() -> float:
	return _espera_base

## Na base de partida, virado para a frente e parado.
func _ir_para_base() -> void:
	global_transform = partida
	velocity = Vector3.ZERO
	velocidade = 0.0
	turbo = 0.0
	freio_seta = 0.0
	_zerar_fisica()
	_mola_y = 0.0
	_vel_mola = 0.0

func _zerar_fisica() -> void:
	_subida = 0.0
	_lancamento = 0.0
	floor_snap_length = 0.45
	_volante = 0.0
	_guinada = 0.0
	_ax = 0.0
	_ay = 0.0
	_esterco_real = 0.0
	_patina_fis = 0.0
	_desliza.fill(0.0)
	_chao_roda.fill(0.0)
	_piso_roda.fill(&"asfalto")
	_vel_arremesso = 0.0
	_vel_adern = 0.0
	_marcas.limpar()

## Aderencia do piso em relacao ao asfalto, a partir do valor da arena (11 asfalto ... 3 gelo).
func _atrito_piso(piso: Vector2) -> float:
	return clampf(lerpf(0.30, 1.0, (piso.y - 3.0) / 8.0), 0.30, 1.0)

## Curva do pneu (formula magica simplificada): sobe ate ~12 graus e depois escorrega um pouco.
func _pneu(deriva: float, rigidez: float) -> float:
	return sin(1.45 * atan(rigidez * deriva))

## Move o carro no plano e gira o chassi. Devolve o giro em rad/s (positivo = esquerda).
func _dirigir(delta: float, dados: Dictionary, piso: Vector2, chao: bool, subindo: float,
		gas: float, mao: bool) -> float:
	var f: Dictionary = FISICA[dados.nome]
	var eixos: float = f.eixos
	var dist_f: float = eixos * f.frente # centro de massa ate o eixo da frente
	var dist_t: float = eixos - dist_f
	var u := Vector3(velocity.x, 0.0, velocity.z).dot(-global_transform.basis.z) # para a frente
	var v := Vector3(velocity.x, 0.0, velocity.z).dot(global_transform.basis.x) # para a direita
	_freando = false
	_patina_fis = 0.0
	_desliza.fill(0.0)

	if _rodando > 0.0: # levou uma dentada: sem tracao nem pneu, so roda e perde embalo
		_rodou += delta
		# volante positivo = direita: segura um rodopio para a esquerda (positivo), e vice-versa
		var contra := clampf(_volante * signf(_rodopio), 0.0, 1.0) if _rodou > TRANCO else 0.0
		_rodando -= delta * (1.0 + contra)
		_rodopio *= exp(-(1.1 + 1.4 * contra) * delta)
		var giro := _rodopio - _volante * 0.4
		rotate_y(giro * delta)
		if mira and mira.ativa and _arrasto_mira > 0.0:
			var puxa := clampf(giro * delta * ARRASTO_MIRA, -_arrasto_mira, _arrasto_mira)
			_arrasto_mira -= absf(puxa)
			mira.arrastar(puxa)
		var solto := Vector3(velocity.x, 0.0, velocity.z)
		solto = solto.move_toward(Vector3.ZERO, 9.0 * delta)
		velocity.x = solto.x
		velocity.z = solto.z
		velocidade = solto.dot(-global_transform.basis.z)
		_guinada = -giro * 0.4
		_desliza.fill(1.0)
		if _rodando <= 0.0:
			_poeira.emitting = false
		return giro

	if not chao: # no ar: mantem a velocidade, o giro morre devagar
		_guinada *= exp(-0.8 * delta)
		_ax = move_toward(_ax, 0.0, 60.0 * delta)
		_ay = move_toward(_ay, 0.0, 60.0 * delta)
		rotate_y(-_guinada * delta)
		velocidade = Vector3(velocity.x, 0.0, velocity.z).dot(-global_transform.basis.z)
		return -_guinada

	# agua e gelo: cada carro sente de um jeito
	var na_agua := piso.is_equal_approx(PISO_AGUA)
	var no_gelo := piso.y <= ADERENCIA_GELO
	var lento_ali: float = float(f.agua) if na_agua else (float(f.gelo) if no_gelo else 1.0)
	var escorrega := no_gelo and lento_ali < 1.0
	var molhado := Superficies.molhado(piso)
	var imune := (na_agua or no_gelo) and lento_ali >= 1.0
	if imune:
		piso = Vector2(1.0, 9.0)
	var ader_curva: float = 1.0 if escorrega else ADERENCIA_CURVA * float(f.get("curva_agua", f.curva) if na_agua else f.curva)
	var estab: float = float(f.estab) * (lerpf(1.0, 0.35, absf(_volante)) if escorrega else (MOLHADO_ESTAB if molhado else 1.0))

	# chao ruim pesa conforme o carro: o buggy quase nao sente
	var ruim: float = f.terreno
	var mu: float = f.mu * (1.0 - (1.0 - _atrito_piso(piso)) * lerpf(1.0, ruim, 0.5))
	var teto: float = f.vmax * lerpf(1.0, piso.x, 0.7)
	if piso.x < 1.0:
		teto = f.vmax * (1.0 - minf((1.0 - piso.x) * 1.4, 0.45) * ruim)
	var teto_re: float = VEL_RE * piso.x
	if lento_ali < 1.0:
		teto = minf(teto, float(f.vmax) * lento_ali)
	if _lento > 0.0: # pisou numa mina
		teto *= LENTIDAO
		lento_ali *= LENTIDAO
	var limite_nitro := 1.0
	if freio_seta > 0.0: # passou contra as setas: nem o nitro passa do teto
		teto *= SETA_FREIO_TETO
		teto_re *= SETA_FREIO_TETO
		limite_nitro = SETA_FREIO_TETO

	# motor e freio: aceleracao pedida no sentido do carro
	var motor := 0.0
	var freio := 0.0
	if turbo > 0.0 or usando_nitro:
		var alvo_nitro: float = (44.0 if turbo > 0.0 else 46.0) * float(dados.vel) * lento_ali * limite_nitro
		motor = maxf(f.arranque * 1.5, 13.0) * clampf((alvo_nitro - u) / 6.0, 0.0, 1.0)
	elif (u > 0.6 and gas < -0.05) or (u < -0.6 and gas > 0.05):
		freio = absf(gas)
		_freando = true
	elif gas > 0.05:
		var forca: float = f.arranque * TORQUE_MARCHA[marcha - 1]
		if corte_troca > 0.0:
			forca *= 0.35
		motor = forca * gas * clampf(1.0 - pow(maxf(u, 0.0) / teto, 4.0), 0.0, 1.0)
	elif gas < -0.05 and _pausa_re <= 0.0:
		motor = f.arranque * 0.65 * gas * clampf(1.0 + u / teto_re, 0.0, 1.0)

	# volante: menos curso em alta velocidade; peso na frente (freando) da mais resposta, como no rvce-fun
	var curso := ANGULO_VOLANTE * pow(1.0 / (1.0 + absf(u) / V_VOLANTE), 2.0)
	var peso_frente: float = clampf(G * dist_t / eixos - _ax * float(f.cg) / eixos, G * 0.15, G * 0.85) / (G * dist_t / eixos)
	curso = minf(curso * clampf(1.0 + 0.6 * (peso_frente - 1.0), 0.85, 1.3), 0.60) * float(f.curso)
	var drift: float = f.drift
	var comando := _volante * curso

	# o que cada roda pisa: apoio por eixo (roda no ar segura menos), arrasto e puxao para o lado mais pesado
	var apoio := Vector2.ZERO
	var medio := 0.0
	var arrasto_piso := 0.0
	var puxada := 0.0
	for i in 4:
		var piso_i: Array = PISOS.get(_piso_roda[i], PISOS[&"asfalto"])
		var contato: float = float(piso_i[0]) * clampf(1.0 + _chao_roda[i] * 1.6 * ruim, 0.55, 1.1)
		if i < 2:
			apoio.x += contato * 0.5
		else:
			apoio.y += contato * 0.5
		medio += float(piso_i[0]) * 0.25
		arrasto_piso += float(piso_i[1]) * 0.25
		puxada += float(piso_i[1]) * (-0.25 if i % 2 == 0 else 0.25)
	apoio /= maxf(medio, 0.1) # a aderencia geral do terreno ja vem em mu
	arrasto_piso *= 0.0 if imune else ruim
	puxada *= 0.0 if imune else ruim

	var h := delta / SUBPASSOS
	var giro_total := 0.0
	for passo in SUBPASSOS:
		var rapidez := Vector2(u, v).length()
		var sentido := signf(u) if absf(u) > 0.05 else signf(motor)
		# assistencia de contra-esterco: as rodas ajudam a apontar para onde o carro vai
		var escape := atan2(v, maxf(absf(u), 3.0)) if u > 3.0 else 0.0
		var trava := 0.60 * maxf(float(f.curso), 1.0)
		var sobra := signf(escape) * maxf(absf(escape) - 0.12, 0.0) # so ajuda quando a traseira sai de verdade
		var delta_rodas := clampf(comando + (0.0 if mao else clampf(sobra * lerpf(0.7, 0.9, drift), -0.35, 0.35)), -trava, trava)
		_esterco_real = delta_rodas

		if dados.esteira:
			# lagartas: giro pela diferenca entre os lados, quase sem escorregar de lado
			var giro_max := minf(1.5 * float(dados.giro), mu * ader_curva * G / maxf(absf(u), 1.0)) # rapido, abre a curva
			# rapido demais no freio: esteiras travadas seguram menos e quase nao obedecem ao volante
			var travada := 0.0
			if freio > 0.0:
				travada = smoothstep(f.trava.x, f.trava.y, absf(u))
				giro_max *= 1.0 - 0.45 * travada
			var alvo_giro: float = _volante * giro_max * (1.0 if u > -2.0 else -1.0)
			_guinada = move_toward(_guinada, alvo_giro, 18.0 * h)
			var mordida_freio: float = lerpf(f.freio, f.freio_travado, travada)
			var acel_t := motor - freio * mordida_freio * mu * G * sentido - subindo * G * 0.25
			if absf(gas) < 0.05:
				acel_t -= sentido * minf(4.0, rapidez / h)
			if freio_seta > 0.0:
				acel_t -= sentido * minf(maxf(absf(u) - teto, 0.0) * SETA_FREIO_ARRASTO, absf(u) / h)
			u += (acel_t + v * _guinada) * h
			v += -u * _guinada * h
			v = move_toward(v, 0.0, mu * G * ader_curva * (1.3 * MOLHADO_ESTEIRA if molhado else 1.3) * h)
			# o mergulho da carroceria nao cresce com o freio mais forte
			_ax = lerpf(_ax, clampf(acel_t, -mu * G, mu * G), 1.0 - exp(-12.0 * h))
			_ay = lerpf(_ay, u * _guinada, 1.0 - exp(-12.0 * h))
			if passo == SUBPASSOS - 1:
				_desliza.fill(travada if rapidez > 4.0 else 0.0) # fumaca, marcas e chiado
		else:
			# carga em cada eixo: freio joga o peso para a frente, arrancada para tras
			var carga_f: float = clampf(G * dist_t / eixos - _ax * float(f.cg) / eixos, G * 0.15, G * 0.85)
			var carga_t := G - carga_f
			# entre os lados, a roda de fora recebe mais carga e aproveita menos por quilo
			var troca_lado: float = clampf(absf(_ay) * float(f.cg) / float(f.bitola) / G, 0.0, 0.48)
			var perda := 1.0 - 0.16 * pow(troca_lado * 2.0, 2.0)
			var ader_f := mu * carga_f * perda * apoio.x
			var ader_t := mu * carga_t * perda * 1.04 * apoio.y

			var fx_f: float = motor * (1.0 - float(f.traseira))
			var fx_t: float = motor * float(f.traseira)
			if freio > 0.0:
				fx_f = -sentido * freio * mu * G * 0.66
				fx_t = -sentido * freio * mu * G * 0.34
			var base_long := maxf(absf(u), 2.5)
			var deriva_t := atan2(v - dist_t * _guinada, base_long)
			if not mao and not escorrega: # controle de tracao: traseira saindo, o motor alivia
				fx_t *= 1.0 - clampf((absf(deriva_t) - 0.12) / 0.25, 0.0, 0.7) * (1.0 - 0.6 * drift)
			# pneu pedido alem do limite: patina (ou o ABS segura)
			if absf(fx_t) > ader_t * 0.82:
				if freio <= 0.0:
					_patina_fis = maxf(_patina_fis, clampf((absf(fx_t) / (ader_t * 0.82) - 1.0) * 2.2, 0.0, 1.0))
				fx_t = signf(fx_t) * ader_t * 0.82
			fx_f = clampf(fx_f, -ader_f * 0.90, ader_f * 0.90)

			var lat_t := sqrt(maxf(ader_t * ader_t - fx_t * fx_t, ader_t * ader_t * 0.20))
			if mao and not acelerado(): # freio de mao: trava atras e solta a traseira
				fx_t = -sentido * ader_t * lerpf(0.55, 0.15, drift) # carro de drift nao perde o embalo
				lat_t = ader_t * lerpf(0.42, 0.30, drift)
			var lat_f := sqrt(maxf(ader_f * ader_f - fx_f * fx_f, ader_f * ader_f * 0.30))

			lat_f *= ader_curva
			lat_t *= minf(1.6, ader_curva) if mao else ader_curva
			if escorrega: # no gelo a traseira segura menos que a frente: o carro sai de lado
				lat_t *= 0.75
				lat_f *= 1.15
			elif molhado: # asfalto molhado: a traseira se solta um pouco e volta sozinha
				lat_t *= MOLHADO_TRASEIRA
			var deriva_f := atan2(v + dist_f * _guinada, base_long) - delta_rodas * (1.0 if u >= -0.5 else -1.0)
			var fy_f := -lat_f * _pneu(deriva_f, 11.0)
			var fy_t := -lat_t * _pneu(deriva_t, 13.0)

			var forca_x := fx_f * cos(delta_rodas) + fx_t - fy_f * sin(delta_rodas) * sentido * 0.3 # virar quase nao rouba velocidade
			var forca_y := fy_f * cos(delta_rodas)
			forca_x -= subindo * G * (0.3 if motor != 0.0 else 0.85)
			# arrasto, rolamento e freio-motor
			var arrasto := 0.0009 * u * u + 0.2 + arrasto_piso
			if absf(gas) < 0.05 and not acelerado():
				arrasto += 1.5
			if lento_ali < 1.0: # entrou rapido demais: a agua segura de uma vez, a neve aos poucos
				arrasto += maxf(absf(u) - teto, 0.0) * (1.6 if na_agua else 0.5)
			if freio_seta > 0.0:
				arrasto += maxf(absf(u) - teto, 0.0) * SETA_FREIO_ARRASTO
			forca_x -= sentido * minf(arrasto, absf(u) / h)
			var forca_lado := forca_y + fy_t

			u += (forca_x + v * _guinada) * h
			v += (forca_lado - u * _guinada) * h
			# inercia de giro (raio de giracao ao quadrado)
			_guinada += (dist_f * forca_y - dist_t * fy_t) / (dist_f * dist_t * float(f.inercia)) * h
			_guinada += puxada * clampf(u / 15.0, -1.0, 1.0) * h # um lado na lama puxa o carro
			# controle de estabilidade: segura o rodopio que o volante nao pediu
			if not mao and rapidez > 4.0:
				var limite := mu * ader_curva * G / maxf(absf(u), 3.0) * (1.6 if escorrega else 1.0) # no gelo gira mais do que agarra
				var pedido := _volante * minf(absf(u) * tan(curso) / eixos, limite) * signf(u)
				_guinada = lerpf(_guinada, pedido, minf(estab * h, 1.0))
			# manobra lenta: segue a geometria das rodas, sem deriva
			var lento := 1.0 - clampf((rapidez - 1.5) / 3.5, 0.0, 1.0)
			if lento > 0.0:
				var giro_geo := u * tan(delta_rodas) / eixos
				_guinada = lerpf(_guinada, giro_geo, minf(lento * 20.0 * h, 1.0))
				v = lerpf(v, giro_geo * dist_t, minf(lento * 20.0 * h, 1.0))

			_ax = lerpf(_ax, forca_x, 1.0 - exp(-12.0 * h))
			_ay = lerpf(_ay, forca_lado, 1.0 - exp(-12.0 * h))

			if passo == SUBPASSOS - 1 and rapidez > 4.0:
				var solta_f := clampf((absf(deriva_f) - 0.16) / 0.22, 0.0, 1.0)
				var solta_t := clampf((absf(deriva_t) - 0.14) / 0.22, 0.0, 1.0)
				if mao:
					solta_t = maxf(solta_t, 0.8)
				if freio > 0.85:
					solta_f = maxf(solta_f, 0.45)
					solta_t = maxf(solta_t, 0.45)
				solta_t = maxf(solta_t, _patina_fis)
				_desliza.assign([solta_f, solta_f, solta_t, solta_t])

		# parado sem pedal: nao fica deslizando
		if absf(gas) < 0.05 and Vector2(u, v).length() < 0.35 and absf(subindo) < 0.18:
			u = 0.0
			v = 0.0
		# o freio para em zero antes de a re engatar
		if freio > 0.0 and absf(u) < 0.6:
			u = 0.0
			_pausa_re = 0.10
			freio = 0.0
		giro_total += _guinada * h
		rotate_y(-_guinada * h)

	var plano := -global_transform.basis.z * u + global_transform.basis.x * v
	velocity.x = plano.x
	velocity.z = plano.z
	velocidade = u
	return -giro_total / delta

## Simula RPM fisico, trocas de marcha, patinada, freio-motor, turbina e pipoco de escape.
func _atualizar_trem_de_forca(delta: float, dados: Dictionary, piso: Vector2, subindo: float,
		acel_in: float, freio_in: float, freando_forte: bool, derrapa: bool) -> void:
	var kmh_chao := Vector2(velocity.x, velocity.z).length() * 3.6
	var re := velocidade < -0.5
	var pediu_gas := acel_in if velocidade >= -0.4 else freio_in
	if dados.esteira:
		pediu_gas = maxf(pediu_gas, absf(_volante) * 0.6 if kmh_chao < 8.0 else 0.0)
	if acelerado():
		pediu_gas = 1.0

	# patinada e derrapagem vem dos pneus (no ar, a roda gira livre)
	var escorrega_piso := clampf((10.5 - piso.y) / 8.0, 0.0, 1.0)
	var destraciona := 0.0
	if _no_chao and pediu_gas > 0.25:
		destraciona = _patina_fis
	elif not _no_chao and pediu_gas > 0.1:
		destraciona = pediu_gas
	patinando = move_toward(patinando, destraciona, delta * (6.5 if destraciona > patinando else 3.5))

	var freio_arrasto := clampf(kmh_chao / 90.0, 0.0, 0.6) if (_no_chao and freando_forte) else 0.0
	var derrapa_alvo := 0.0
	if _no_chao:
		derrapa_alvo = maxf(freio_arrasto, _desliza.max())
		if derrapa and dados.esteira and kmh_chao > 22.0:
			derrapa_alvo = 0.75
	derrapando = move_toward(derrapando, derrapa_alvo, delta * (8.0 if derrapa_alvo > derrapando else 4.5))

	# troca de marchas com corte de carga na subida e rev-match na reducao
	var escala_m := maxf(float(dados.vel), 0.7)
	var marcha_ant := marcha
	if not re and _no_chao:
		while marcha < 6 and kmh_chao >= float(MARCHAS[marcha]) * escala_m:
			marcha += 1
		while marcha > 1 and kmh_chao < (float(MARCHAS[marcha - 1]) - 4.5) * escala_m:
			marcha -= 1
	if marcha > marcha_ant:
		corte_troca = 0.10
		if rpm > 5600.0 and _combustivel_escape > 0.35 and _espera_estouro <= 0.0 and not dados.esteira and not dados.get("calmo", false):
			estouro_escape = true
			_brilho_estouro = 0.12
			_espera_estouro = 0.45
			_combustivel_escape = 0.1
	elif marcha < marcha_ant and kmh_chao > 14.0:
		_punta_taco = 0.16

	# giro alvo pelas rodas + patinada + comportamento solto no ar
	var ini_m: float = float(MARCHAS[marcha - 1]) * escala_m
	var fim_m: float = float(MARCHAS[marcha]) * escala_m
	var ganho_pat := (24.0 if escorrega_piso > 0.3 else 9.0) if _no_chao else 65.0
	var kmh_motor := kmh_chao + patinando * ganho_pat
	var fracao := clampf((kmh_motor - ini_m) / maxf(fim_m - ini_m, 1.0), 0.0, 1.12)
	var rpm_alvo := lerpf(900.0 if marcha == 1 else 3150.0, 7450.0, clampf(fracao, 0.0, 1.0))
	if re:
		rpm_alvo = lerpf(950.0, 5200.0, clampf(kmh_motor / (33.0 * escala_m), 0.0, 1.0))
	if not _no_chao:
		rpm_alvo = lerpf(1100.0, 7950.0, pediu_gas) if pediu_gas > 0.05 else maxf(rpm - 2600.0 * delta, 950.0)
	elif kmh_chao < 1.0 and pediu_gas <= 0.05:
		marcha = 1
		rpm_alvo = 900.0
	elif kmh_chao < 2.0 and pediu_gas > 0.05:
		rpm_alvo = maxf(rpm_alvo, 900.0 + 1800.0 * pediu_gas)
	if corte_troca > 0.0:
		rpm_alvo *= 0.78
	elif _punta_taco > 0.0:
		rpm_alvo = maxf(rpm_alvo, 5600.0)
	if acelerado():
		rpm_alvo = maxf(rpm_alvo, 6700.0)

	no_limitador = rpm_alvo > 7650.0 and pediu_gas > 0.3
	if no_limitador:
		rpm_alvo = 7720.0 + 220.0 * sin(_tempo_fis * 62.0)
	var taxa_rpm := 15.0 if rpm_alvo > rpm else (8.5 if _no_chao else 4.5)
	rpm = lerpf(rpm, clampf(rpm_alvo, 850.0, 8000.0), 1.0 - exp(-taxa_rpm * delta))

	# carga do motor vs. vacuo de freio-motor (quando embalado sem acelerador)
	var esforco_subida := clampf(subindo * 1.4, 0.0, 0.45) if (kmh_chao > 4.0 and velocidade >= 0.0) else 0.0
	var carga_alvo := clampf(pediu_gas + esforco_subida * (0.4 + 0.6 * pediu_gas), 0.0, 1.0)
	if corte_troca > 0.0:
		carga_alvo *= 0.2
	elif _punta_taco > 0.0:
		carga_alvo = maxf(carga_alvo, 0.65)
	carga_motor = move_toward(carga_motor, carga_alvo, delta * (10.0 if carga_alvo > carga_motor else 11.5))

	var vacuo_alvo := clampf((rpm - 2100.0) / 4800.0, 0.0, 1.0) * clampf(1.0 - pediu_gas * 2.5, 0.0, 1.0)
	if not _no_chao or kmh_chao < 8.0:
		vacuo_alvo = 0.0
	freio_motor = move_toward(freio_motor, vacuo_alvo, delta * 7.0)

	# acumulo de combustivel rico -> pipoco no escape ao tirar o pe em giro alto (backfire do G-RCP2)
	_combustivel_escape = clampf(_combustivel_escape + (carga_motor * 0.55 - 0.22) * delta, 0.0, 1.0)
	if pediu_gas < 0.12 and rpm > 5400.0 and _combustivel_escape > 0.48 and _espera_estouro <= 0.0 and not dados.esteira and not dados.get("calmo", false):
		estouro_escape = true
		_brilho_estouro = 0.12
		_espera_estouro = 0.65
		_combustivel_escape = 0.08

	# pressao do turbo e esforco mecanico da transmissao
	var psi_alvo := clampf((rpm - 2600.0) / 4600.0, 0.0, 1.0) * carga_motor
	if acelerado():
		psi_alvo = 1.0
	pressao_turbo = move_toward(pressao_turbo, psi_alvo, delta * (2.8 if psi_alvo > pressao_turbo else 6.0))
	var cambio_alvo := clampf(kmh_chao / 110.0, 0.0, 1.0) * (0.28 + 0.52 * carga_motor + 0.35 * freio_motor + esforco_subida * 0.5)
	esforco_cambio = move_toward(esforco_cambio, clampf(cambio_alvo, 0.0, 1.0), delta * 6.0)

## Suspensao mola-amortecedor, transferencia de peso (mergulho/inclinacao), rodas e poeira.
func _atualizar_suspensao_e_efeitos(delta: float, dados: Dictionary, frente: Vector3, _direita: Vector3,
		v_long: float, v_lat: float, rotacao: float) -> void:
	var acel_long := clampf(_ax, -16.0, 16.0)
	var acel_lat := clampf(-_ay, -16.0, 16.0)
	var rigidez := 0.55 if dados.esteira else (1.15 if modelo == 0 else 0.88)

	# suspensao: cada roda procura o seu chao; a carroceria e uma massa sobre as quatro molas
	var f: Dictionary = FISICA[dados.nome]
	var cima := get_floor_normal() if _no_chao else Vector3.UP
	_sentir_rodas(dados, f, cima, absf(v_long))
	var piso_mat: StringName = _piso_roda[2] if _no_chao else &"asfalto"
	var w := TAU * float(f.mola)
	var amort: float = 2.0 * float(f.amort) * w
	var alvo_h := 0.0
	var alvo_arremesso := clampf(acel_long * 0.0062 * rigidez, -0.08, 0.07)
	var alvo_aderna := clampf(-acel_lat * 0.008 * rigidez, -0.11, 0.11)
	if _no_chao: # o terreno inclina o carro: frente x tras e esquerda x direita
		alvo_h = (_chao_roda[0] + _chao_roda[1] + _chao_roda[2] + _chao_roda[3]) * 0.25
		alvo_arremesso += (_chao_roda[0] + _chao_roda[1] - _chao_roda[2] - _chao_roda[3]) * 0.5 / float(f.eixos)
		alvo_aderna += (_chao_roda[1] + _chao_roda[3] - _chao_roda[0] - _chao_roda[2]) * 0.5 / float(f.bitola)
	else: # no ar o nariz acompanha a trajetoria
		alvo_arremesso = clampf(velocity.y * 0.012, -0.14, 0.14)
		alvo_aderna = 0.0
	_vel_mola += ((alvo_h - _mola_y) * w * w - _vel_mola * amort) * delta
	_mola_y = clampf(_mola_y + _vel_mola * delta, -0.24, 0.18)
	_vel_arremesso += ((alvo_arremesso - _arremesso) * w * w - _vel_arremesso * amort) * delta
	_arremesso = clampf(_arremesso + _vel_arremesso * delta, -0.16, 0.16)
	_vel_adern += ((alvo_aderna - _adernamento) * w * w - _vel_adern * amort) * delta
	_adernamento = clampf(_adernamento + _vel_adern * delta, -0.16, 0.16)
	_visual.position = global_basis.inverse() * desvio_visual + Vector3(0.0, _mola_y, 0.0)

	var lado := frente.cross(cima).normalized()
	var alvo_base := Basis(lado, cima, lado.cross(cima)).orthonormalized()
	alvo_base = alvo_base * Basis.from_euler(Vector3(_arremesso, 0.0, _adernamento))
	_visual.global_basis = _visual.global_basis.orthonormalized().slerp(alvo_base.orthonormalized(), 1.0 - exp(-18.0 * delta))

	var mostra_nitro := acelerado()
	var mostra_estouro := _brilho_estouro > 0.0
	for chama in _chamas:
		chama.visible = mostra_nitro or mostra_estouro
		if chama.visible:
			chama.material_override = _mat_chama_nitro if mostra_nitro else _mat_chama_estouro
			var comp := randf_range(0.8, 1.45) if mostra_nitro else randf_range(0.45, 0.85)
			chama.scale = Vector3(1.0, comp, 1.0)

	# cor e emissao da fumaca/poeira das rodas conforme o terreno
	if _mat_fumaca_cor and not _fumaca_pneus.is_empty():
		var fora_estrada := piso_mat in [&"areia", &"grama", &"lama", &"neve", &"agua"]
		var cor_p := Color(0.86, 0.88, 0.92, 0.5)
		match piso_mat:
			&"areia": cor_p = Color(0.86, 0.70, 0.48, 0.55)
			&"lama": cor_p = Color(0.42, 0.30, 0.20, 0.6)
			&"grama": cor_p = Color(0.58, 0.52, 0.36, 0.48)
			&"neve": cor_p = Color(0.94, 0.96, 1.0, 0.58)
			&"agua": cor_p = Color(0.75, 0.90, 0.98, 0.55)
			&"asfalto_molhado": cor_p = Color(0.72, 0.80, 0.90, 0.38)
		_mat_fumaca_cor.albedo_color = cor_p
		var emite := _no_chao and ((fora_estrada and absf(v_long) > 9.5) or derrapando > 0.38 or _brilho_freio > 0.0 or patinando > 0.42)
		for p in _fumaca_pneus:
			p.emitting = emite

	var vel_roda := v_long + patinando * 10.0 * signf(velocidade if absf(velocidade) > 0.2 else 1.0)
	_giro_roda = fposmod(_giro_roda - vel_roda * delta / float(MODELOS[modelo].raio_roda), TAU)
	_esterco = lerpf(_esterco, -_esterco_real if absf(velocidade) > 1.0 else -_volante * 0.5, 1.0 - exp(-14.0 * delta))
	for i in _rodas.size():
		_rodas[i].rotation = Vector3(_giro_roda, _esterco if i < 2 and not dados.esteira else 0.0, 0.0)
		if not dados.esteira: # suspensao: a carroceria balanca e a roda continua no chao
			var p := _rodas_base[i]
			var carroceria := p.x * _adernamento - p.z * _arremesso + _mola_y
			var k := (0 if p.z < 0.0 else 2) + (0 if p.x < 0.0 else 1)
			_rodas[i].position.y = p.y + (clampf(_chao_roda[k] - carroceria, -0.22, 0.22) if _no_chao else -0.1)
	_marcar_pneus(dados, piso_mat)
	for n in _elos.size():
		var v := vel_roda + rotacao * BITOLA * (-1.0 if n == 0 else 1.0)
		if absf(v) > 0.05:
			_andado[n] = fposmod(_andado[n] - v * delta, _comprimento)
			_posicionar_elos(n)

## Borracha no asfalto e sulcos na terra, onde o pneu escorrega.
func _marcar_pneus(dados: Dictionary, piso_mat: StringName) -> void:
	var f: Dictionary = FISICA[dados.nome]
	var meia: float = BITOLA if dados.esteira else float(f.bitola) * 0.5
	var normal := get_floor_normal() if _no_chao else Vector3.UP
	for i in 4:
		var onde := Vector3(-meia if i % 2 == 0 else meia, 0.0, float(f.eixos) * (-0.5 if i < 2 else 0.5))
		var forca := 0.0
		if _no_chao:
			forca = maxf(derrapando, 0.8 if _brilho_freio > 0.0 else 0.0) if dados.esteira else maxf(maxf(_desliza[i], patinando if i >= 2 else 0.0), 0.8 if _brilho_freio > 0.0 else 0.0)
		_marcas.registrar_roda(i, global_transform * onde, normal, global_transform.basis.x,
			0.6 if dados.esteira else 0.36, forca, piso_mat)

## Um raio por roda: altura do solo em relacao ao plano do carro e material pisado.
func _sentir_rodas(dados: Dictionary, f: Dictionary, cima: Vector3, rapidez: float) -> void:
	var meia: float = BITOLA if dados.esteira else float(f.bitola) * 0.5
	var espaco := get_world_3d().direct_space_state
	for i in 4:
		var onde := global_transform * Vector3(-meia if i % 2 == 0 else meia, 0.0, float(f.eixos) * (-0.5 if i < 2 else 0.5))
		if not _no_chao:
			_chao_roda[i] = -0.12
			continue
		var consulta := PhysicsRayQueryParameters3D.create(onde + cima * 0.8, onde - cima * 0.8)
		consulta.exclude = [get_rid()]
		var bate := espaco.intersect_ray(consulta)
		if not bate:
			_chao_roda[i] = -0.22
			continue
		_piso_roda[i] = Superficies.de(bate, false)
		var alto: float = (bate.position - onde).dot(cima)
		var ondula: float = PISOS.get(_piso_roda[i], PISOS[&"asfalto"])[2]
		alto += sin(_tempo_fis * (15.0 + rapidez * 0.9) + i * 1.9) * ondula * clampf(rapidez / 18.0, 0.0, 1.0)
		_chao_roda[i] = clampf(alto, -0.22, 0.22)

## Batidas e raspadas. A forca vem da velocidade relativa: dois carros lado a lado no mesmo embalo
## nao se machucam. Forte quica, gira pelo ponto do impacto, sacode, solta faiscas e tira vida.
func _bater(delta: float, antes: Vector3) -> void:
	_espera_batida = maxf(_espera_batida - delta, 0.0)
	_espera_raspa = maxf(_espera_raspa - delta, 0.0)
	# o motor de fisica zera o embalo num raspao: aqui o carro segue deslizando ao longo do obstaculo
	var desliza := Vector3(antes.x, 0.0, antes.z)
	var encostou := false
	for i in get_slide_collision_count():
		var parede := get_slide_collision(i).get_normal()
		if parede.y > 0.5:
			continue
		parede = Vector3(parede.x, 0.0, parede.z).normalized()
		desliza -= parede * minf(desliza.dot(parede), 0.0)
		encostou = true
	# as vezes o motor para o carro num raspao sem listar a parede: ela so aparece aqui
	if is_on_wall():
		var encosto := get_wall_normal()
		encosto = Vector3(encosto.x, 0.0, encosto.z).normalized()
		desliza -= encosto * minf(desliza.dot(encosto), 0.0)
		encostou = true
	if encostou:
		velocity.x = desliza.x * 0.99
		velocity.z = desliza.z * 0.99
	for i in get_slide_collision_count():
		var bate := get_slide_collision(i)
		var n := bate.get_normal()
		if n.y > 0.5:
			continue # chao e rampas
		n.y = 0.0
		n = n.normalized()
		var quem: Object = bate.get_collider()
		var carro_alvo: bool = combate.eh_carro(quem)
		var relativa: Vector3 = antes - (quem.deslocamento() if carro_alvo else Vector3.ZERO)
		relativa.y = 0.0
		var forca: float = -relativa.dot(n) # velocidade contra o obstaculo
		var faiscas: Variant = combate.get("faiscas")
		if forca < 3.0:
			var deslizando: float = (relativa + n * forca).length()
			if faiscas and deslizando > 6.0 and _espera_raspa <= 0.0:
				_espera_raspa = 0.11
				faiscas.raspar(bate.get_position(), relativa.normalized(), deslizando / 30.0)
			continue
		if _espera_batida > 0.0:
			continue
		_espera_batida = 0.25
		var frente := -global_transform.basis.z
		var direita := global_transform.basis.x
		var braco := bate.get_position() - global_position
		var torque := braco.dot(frente) * n.dot(direita) - braco.dot(direita) * n.dot(frente)
		velocity += n * forca * 0.28
		_guinada = clampf(_guinada + torque * forca * 0.03, -1.8, 1.8)
		_vel_arremesso += n.dot(frente) * forca * 0.05
		_vel_adern -= n.dot(direita) * forca * 0.05
		var intensidade := clampf((forca - 3.0) / 25.0, 0.0, 1.0)
		var susto: Variant = combate.get("susto")
		if susto and piloto == null: # batida de bot nao treme a camera
			susto.tremer(intensidade * 0.75)
		if faiscas:
			faiscas.batida(bate.get_position(), n, intensidade)
		# o para-choque da frente aguenta mais; de lado doi mais
		var de_frente := -n.dot(frente)
		var lado := 0.7 if de_frente > 0.7 else (1.0 if de_frente < -0.7 else 1.3)
		if carro_alvo:
			combate.batida(quem, forca, n, bate.get_position(), lado, self)
			if forca > 9.0 and not quem.morto and not quem.sem_controle():
				quem.derrapar(-n * forca * 0.45, clampf(-torque * 0.8, -3.0, 3.0), 0.5)
		elif forca > 16.0:
			receber((forca - 16.0) * 0.7 * lado)
			if morto:
				return
