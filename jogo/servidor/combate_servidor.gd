## Mesma balistica/dano do jogo; eventos saem somente da simulacao do servidor.
extends "res://scripts/combate.gd"
const VfxServidor := preload("res://servidor/vfx_servidor.gd")
signal evento(dados: Dictionary)
signal ferido(autor: int, vitima: int, valor: float, arma: String)
var _danos := {} # [autor, vitima] -> dano acumulado desde o ultimo snapshot
var _arde := {} # carro -> instante do ultimo aviso de labareda

func _init() -> void:
	vfx.free()
	vfx = VfxServidor.new()
	vfx.saida = self

func _ready() -> void:
	super()
	for no in [susto, faiscas, destrocos]:
		no.set_process(false)
		no.set_physics_process(false)
	abatido.connect(_abate)

func _abate(autor: Node3D, vitima: Node3D, arma: String) -> void:
	evento.emit({"tipo": "abate", "autor": autor.get_meta("car", -1), "vitima": vitima.get_meta("car", -1), "arma": arma})

func disparar(autor: CollisionObject3D, de: Vector3, direcao: Vector3, tipo: String, velocidade: float, dano: float, alvo: Node3D = null, duracao := 2.5) -> void:
	super(autor, de, direcao, tipo, velocidade, dano, alvo, duracao)
	var t: Dictionary = _tiros.back()
	var dir: Vector3 = t.dir
	evento.emit({"tipo": "tiro", "n": t.rastro, "autor": autor.get_meta("car", -1), "arma": tipo,
		"lado": int(autor._ativa) if autor.get("_ativa") != null else 0,
		"p": [de.x, de.y, de.z], "dir": [dir.x, dir.y, dir.z], "v": velocidade, "dur": t.resta,
		"queda": t.queda, "alcance": BALISTICA[tipo][0] * t.alcance_mult})

## Posicao dos foguetes em voo (os teleguiados fazem curva).
func foguetes() -> Array:
	var r := []
	for t in _tiros:
		if t.tipo == "missil":
			r.append([t.rastro, snappedf(t.pos.x, 0.01), snappedf(t.pos.y, 0.01), snappedf(t.pos.z, 0.01),
				snappedf(t.vel.x, 0.1), snappedf(t.vel.y, 0.1), snappedf(t.vel.z, 0.1)])
	return r

func causar(alvo: Node3D, dano: float, autor: Node3D, nitro := NITRO_POR_DANO, arma := "") -> float:
	var real := super(alvo, dano, autor, nitro, arma)
	if real > 0.0:
		var par := [autor.get_meta("car", -1), alvo.get_meta("car", -1)]
		_danos[par] = _danos.get(par, 0.0) + real
		ferido.emit(par[0], par[1], real, arma)
	return real

func soltar_danos() -> void:
	for par in _danos:
		evento.emit({"tipo": "dano", "autor": par[0], "vitima": par[1], "d": snappedf(_danos[par], 0.1)})
	_danos.clear()

func explodir(pos: Vector3, tamanho: float, estilo := "") -> void:
	evento.emit({"tipo": "explosao", "p": [pos.x, pos.y, pos.z], "tam": tamanho, "estilo": estilo})

func foguete_acertou(pos: Vector3, _no_jogador: bool, estilo := "") -> void:
	evento.emit({"tipo": "foguete", "p": [pos.x, pos.y, pos.z], "estilo": estilo})

func _som_passando(_t: Dictionary, _de: Vector3, _ate: Vector3) -> void:
	pass

func _arder(alvo: Node3D) -> void:
	var agora := Time.get_ticks_msec()
	if agora - int(_arde.get(alvo, -1000)) >= 200:
		_arde[alvo] = agora
		evento.emit({"tipo": "arde", "vitima": alvo.get_meta("car", -1)})
