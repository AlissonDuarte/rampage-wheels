## Catalogo dos poderes das esferas de poder.
## Dados (categoria, duracao, usos, quem aciona no duo, regras de alcance) e icones vetoriais da HUD.
## Efeitos: Tiro inversor e Cortina de fumaça (carro/combate); os demais em efeitos_poder.gd.
extends RefCounted

const AZUL := "azul"
const VERMELHO := "vermelho"
const VERDE := "verde"
const ROXO := "roxo"
const DOURADO := "dourado"
## Cortina de fumaça: bots e mira/torre automatica so escolhem o carro oculto a esta distancia ou menos (m).
const RAIO_FUMACA := 12.0
## Pesos do sorteio da esfera vermelha (BALANCEAMENTO_BUGGY.md §1): mais Munição extra.
const PESOS_VERMELHO := {"municao_extra": 45, "recarga_rapida": 16, "tiro_forte": 15, "granadas": 12, "minas": 12}
const PESOS_VERMELHO_PIEDADE := {"municao_extra": 85, "recarga_rapida": 4, "tiro_forte": 4, "granadas": 4, "minas": 3}
const LIMIAR_PIEDADE_MUNICAO := 0.40
## Teto de alcance do foguete com Tiro aprimorado / Sobrecarga (105 * 1,35 = 142 -> 130 m).
const TETO_ALCANCE_MISSIL := 130.0

## Cor de cada categoria (a mesma das esferas da arena) e os poderes que ela pode sortear.
const CATEGORIAS := {
	AZUL: {"nome": "Utilitário", "cor": Color("2fa8ff"), "poderes": ["turbo", "fantasma", "em_chamas", "pulo"]},
	VERMELHO: {"nome": "Bélico", "cor": Color("ff4a3d"), "poderes": ["municao_extra", "recarga_rapida", "tiro_forte", "granadas", "minas"]},
	VERDE: {"nome": "Ajuda", "cor": Color("3ee07a"), "poderes": ["reparo", "escudo", "nitro_cheio", "reforco"]},
	ROXO: {"nome": "Especial", "cor": Color("b45cff"), "poderes": ["troca_lugar", "tiro_inversor", "baixa_gravidade", "iscas"]},
	DOURADO: {"nome": "Dourado", "cor": Color("ffc21f"), "poderes": ["cortina_fumaca", "sobrecarga"]},
}

## "duracao" em segundos (0 = nao e temporario); "usos" (0 = nao e por uso);
## "quem" = quem aciona no duo de dois jogadores ("motorista" = movimento/defesa, "atirador" = ataque).
## "icone" e o desenho em desenhar_icone(); cada poder tem um icone proprio alem da cor.
const PODERES := {
	# Azul: utilitarios
	"turbo": {"nome": "Turbo", "categoria": AZUL, "duracao": 6.0, "usos": 0, "quem": "motorista", "icone": "turbo"},
	"fantasma": {"nome": "Fantasma", "categoria": AZUL, "duracao": 6.0, "usos": 0, "quem": "motorista", "icone": "fantasma"},
	"em_chamas": {"nome": "Em chamas", "categoria": AZUL, "duracao": 8.0, "usos": 0, "quem": "motorista", "icone": "em_chamas"},
	"pulo": {"nome": "Pulo", "categoria": AZUL, "duracao": 0.0, "usos": 1, "quem": "motorista", "icone": "pulo"},
	# Vermelha: belicos
	"municao_extra": {"nome": "Munição extra", "categoria": VERMELHO, "duracao": 0.0, "usos": 0, "quem": "atirador", "icone": "municao_extra", "imediato": true},
	"recarga_rapida": {"nome": "Recarga rápida", "categoria": VERMELHO, "duracao": 15.0, "usos": 0, "quem": "atirador", "icone": "recarga_rapida"},
	"tiro_forte": {"nome": "Tiro aprimorado", "categoria": VERMELHO, "duracao": 15.0, "usos": 0, "quem": "atirador", "icone": "tiro_forte", "bonus_dano": 0.40, "bonus_alcance": 0.35},
	"granadas": {"nome": "Granadas", "categoria": VERMELHO, "duracao": 0.0, "usos": 3, "quem": "atirador", "icone": "granadas"},
	"minas": {"nome": "Minas", "categoria": VERMELHO, "duracao": 0.0, "usos": 5, "quem": "atirador", "icone": "minas"},
	# Verde: ajuda
	"reparo": {"nome": "Reparo", "categoria": VERDE, "duracao": 0.0, "usos": 0, "quem": "motorista", "icone": "reparo", "imediato": true, "cura": 0.40},
	"escudo": {"nome": "Escudo", "categoria": VERDE, "duracao": 15.0, "usos": 0, "quem": "motorista", "icone": "escudo", "absorcao": 80.0},
	"nitro_cheio": {"nome": "Nitro cheio", "categoria": VERDE, "duracao": 0.0, "usos": 0, "quem": "motorista", "icone": "nitro_cheio", "imediato": true},
	"reforco": {"nome": "Reforço", "categoria": VERDE, "duracao": 0.0, "usos": 0, "quem": "motorista", "icone": "reforco", "imediato": true, "vida_extra": 0.25, "ate_morrer": true},
	# Roxa: especiais
	"troca_lugar": {"nome": "Troca de lugar", "categoria": ROXO, "duracao": 0.0, "usos": 1, "quem": "motorista", "icone": "troca_lugar"},
	"tiro_inversor": {"nome": "Tiro inversor", "categoria": ROXO, "duracao": 6.0, "usos": 0, "quem": "atirador", "icone": "tiro_inversor", "inverte": 6.0, "armado": 10.0},
	"baixa_gravidade": {"nome": "Baixa gravidade", "categoria": ROXO, "duracao": 10.0, "usos": 0, "quem": "motorista", "icone": "baixa_gravidade"},
	"iscas": {"nome": "Iscas", "categoria": ROXO, "duracao": 12.0, "usos": 0, "quem": "atirador", "icone": "iscas"},
	# Dourada: so na esfera do topo da montanha
	"cortina_fumaca": {"nome": "Cortina de fumaça", "categoria": DOURADO, "duracao": 10.0, "usos": 0, "quem": "motorista", "icone": "cortina_fumaca", "oculta": true, "raio_visivel": 12.0},
	"sobrecarga": {"nome": "Sobrecarga", "categoria": DOURADO, "duracao": 20.0, "usos": 0, "quem": "atirador", "icone": "sobrecarga"},
}

## Fundo escuro dos selos de icone; tambem e a cor dos "furos" dos desenhos.
const FUNDO_ICONE := Color("0d1420")

static func cor(categoria: String) -> Color:
	return CATEGORIAS.get(categoria, {}).get("cor", Color.WHITE)

static func poderes_da(categoria: String) -> Array:
	return CATEGORIAS.get(categoria, {}).get("poderes", [])

static func quem_aciona(id: String) -> String:
	return str(PODERES.get(id, {}).get("quem", ""))

## Multiplicador de alcance das armas (Tiro aprimorado e Sobrecarga: +35% configuravel em PODERES.tiro_forte.bonus_alcance).
static func fator_alcance(autor: Variant) -> float:
	var p: Variant = autor.get("poder") if autor != null else null
	if p != null and (p.ativo_id("tiro_forte") or p.ativo_id("sobrecarga")):
		return 1.0 + float(PODERES.tiro_forte.bonus_alcance)
	return 1.0

## O carro esta como Fantasma agora? (nao leva tiro nem bate, mas tambem nao atira)
static func esta_fantasma(alvo: Variant) -> bool:
	var p: Variant = alvo.get("poder") if alvo != null else null
	return p != null and p.ativo_id("fantasma")

## O carro esta com a Cortina de fumaça ativa?
static func esta_oculto(alvo: Variant) -> bool:
	return alvo != null and alvo.has_method("oculto") and bool(alvo.oculto())

## Regra da Cortina de fumaça: oculto so deixa de valer para quem esta a RAIO_FUMACA (12 m) ou menos.
## "de" e o ponto de quem observa (o centro do carro que mira, ou a camera).
static func oculto_para(alvo: Variant, de: Vector3) -> bool:
	if not esta_oculto(alvo):
		return false
	return (alvo.centro() as Vector3).distance_to(de) > RAIO_FUMACA

## Sorteia um poder da categoria da esfera. Sem rng usa o gerador global.
## Para esferas vermelhas usa pesos (mais Munição extra; com piedade_municao=true sobe para 85%).
static func sortear(categoria: String, rng: RandomNumberGenerator = null, piedade_municao := false) -> String:
	var lista: Array = poderes_da(categoria)
	if lista.is_empty():
		return ""
	if categoria == VERMELHO:
		var tabela: Dictionary = PESOS_VERMELHO_PIEDADE if piedade_municao else PESOS_VERMELHO
		var soma := 0
		for id in lista:
			soma += int(tabela.get(id, 25))
		var r: int = rng.randi_range(0, soma - 1) if rng != null else randi_range(0, soma - 1)
		var acc := 0
		for id in lista:
			acc += int(tabela.get(id, 25))
			if r < acc:
				return str(id)
	var i: int = rng.randi() % lista.size() if rng != null else randi() % lista.size()
	return str(lista[i])

# ---------------------------------------------------------------- icones (desenhados na HUD)

static func _v(c: Vector2, r: float, x: float, y: float) -> Vector2:
	return c + Vector2(x, y) * r

static func _poli(ci: CanvasItem, c: Vector2, r: float, pontos: Array, cor_fig: Color) -> void:
	var p := PackedVector2Array()
	for q in pontos:
		p.append(c + Vector2(float(q[0]), float(q[1])) * r)
	ci.draw_colored_polygon(p, cor_fig)

## Desenha o icone do poder dentro de um _draw() (raio r em pixels, centrado em c).
## Todos os poderes tem um desenho diferente, para nao depender da cor (daltonismo).
static func desenhar_icone(ci: CanvasItem, id: String, c: Vector2, r: float, cor_fig: Color) -> void:
	var dados: Dictionary = PODERES.get(id, {})
	var qual: String = str(dados.get("icone", id))
	match qual:
		"turbo":
			_poli(ci, c, r, [[0.15, -1.1], [-0.65, 0.15], [-0.05, 0.15], [-0.2, 1.1], [0.65, -0.2], [0.05, -0.2]], cor_fig)
		"fantasma":
			var g := PackedVector2Array()
			for i in 13:
				var a := PI + PI * i / 12.0
				g.append(_v(c, r, cos(a) * 0.58, sin(a) * 0.58 - 0.05))
			for q in [[0.58, 0.52], [0.38, 0.76], [0.38, 0.5], [0.19, 0.78], [0.0, 0.5], [-0.19, 0.78], [-0.38, 0.5], [-0.38, 0.76], [-0.58, 0.52]]:
				g.append(_v(c, r, float(q[0]), float(q[1])))
			ci.draw_colored_polygon(g, cor_fig)
			ci.draw_circle(_v(c, r, -0.21, -0.14), r * 0.11, FUNDO_ICONE)
			ci.draw_circle(_v(c, r, 0.21, -0.14), r * 0.11, FUNDO_ICONE)
		"em_chamas":
			_poli(ci, c, r, [[0.0, -1.05], [0.18, -0.62], [0.44, -0.32], [0.62, 0.02], [0.6, 0.42], [0.36, 0.8], [0.0, 0.98],
				[-0.36, 0.8], [-0.6, 0.42], [-0.62, 0.02], [-0.46, -0.3], [-0.22, -0.48], [-0.16, -0.8]], cor_fig)
			_poli(ci, c, r, [[0.0, -0.12], [0.24, 0.22], [0.21, 0.52], [0.0, 0.72], [-0.21, 0.52], [-0.24, 0.22]], cor_fig.darkened(0.4))
		"pulo":
			_poli(ci, c, r, [[0.0, -1.0], [-0.72, -0.28], [-0.72, 0.0], [-0.22, -0.52], [-0.22, 0.55], [0.22, 0.55], [0.22, -0.52], [0.72, 0.0], [0.72, -0.28]], cor_fig)
			ci.draw_rect(Rect2(_v(c, r, -0.8, 0.76), Vector2(1.6, 0.2) * r), cor_fig)
		"municao_extra":
			for k in [-1.0, 0.0, 1.0]:
				var x: float = k * 0.52
				ci.draw_rect(Rect2(_v(c, r, x - 0.19, -0.15), Vector2(0.38, 0.95) * r), cor_fig)
				ci.draw_circle(_v(c, r, x, -0.2), 0.2 * r, cor_fig)
		"recarga_rapida":
			var centro := _v(c, r, 0.0, 0.02)
			var raio := 0.56 * r
			ci.draw_arc(centro, raio, deg_to_rad(-55.0), deg_to_rad(245.0), 28, cor_fig, 0.24 * r, true)
			var a := deg_to_rad(245.0)
			var p := centro + Vector2(cos(a), sin(a)) * raio
			var dir := Vector2(-sin(a), cos(a))
			var perp := Vector2(-dir.y, dir.x)
			ci.draw_colored_polygon(PackedVector2Array([p + dir * 0.46 * r, p + perp * 0.34 * r, p - perp * 0.34 * r]), cor_fig)
		"tiro_forte":
			ci.draw_rect(Rect2(_v(c, r, -0.47, -0.3), Vector2(0.64, 1.1) * r), cor_fig)
			ci.draw_circle(_v(c, r, -0.15, -0.35), 0.32 * r, cor_fig)
			for seg in [[[0.32, -0.55], [0.84, -0.9]], [[0.38, -0.2], [0.94, -0.2]], [[0.32, 0.15], [0.82, 0.46]]]:
				ci.draw_line(_v(c, r, seg[0][0], seg[0][1]), _v(c, r, seg[1][0], seg[1][1]), cor_fig, 0.16 * r, true)
		"granadas":
			# Silhueta frontal da granada de mao: gomos (grade), colarinho, alavanca a esquerda e anel a direita.
			var oval := PackedVector2Array()
			for i in 20:
				var a := TAU * i / 20.0
				oval.append(_v(c, r, cos(a) * 0.54, 0.24 + sin(a) * 0.62))
			ci.draw_colored_polygon(oval, cor_fig)
			for yy in [0.06, 0.42]:
				ci.draw_line(_v(c, r, -0.58, yy), _v(c, r, 0.58, yy), FUNDO_ICONE, 0.09 * r, true)
			for xx in [-0.20, 0.20]:
				ci.draw_line(_v(c, r, xx, -0.34), _v(c, r, xx, 0.84), FUNDO_ICONE, 0.09 * r, true)
			ci.draw_rect(Rect2(_v(c, r, -0.24, -0.56), Vector2(0.48, 0.22) * r), cor_fig)
			ci.draw_rect(Rect2(_v(c, r, -0.20, -0.76), Vector2(0.44, 0.18) * r), cor_fig)
			ci.draw_polyline(PackedVector2Array([_v(c, r, -0.18, -0.68), _v(c, r, -0.56, -0.44), _v(c, r, -0.68, 0.28)]), cor_fig, 0.16 * r, true)
			ci.draw_arc(_v(c, r, 0.46, -0.54), 0.20 * r, 0.0, TAU, 16, cor_fig, 0.10 * r, true)
		"minas": # mina vista de cima: disco com pinos e luz no meio
			for i in 8:
				var a := TAU * i / 8.0
				ci.draw_line(c, c + Vector2(cos(a), sin(a)) * r * 0.96, cor_fig, 0.2 * r, true)
			ci.draw_circle(c, 0.62 * r, cor_fig)
			ci.draw_circle(c, 0.3 * r, FUNDO_ICONE)
			ci.draw_circle(c, 0.14 * r, cor_fig)
		"reparo":
			ci.draw_rect(Rect2(_v(c, r, -0.74, -0.23), Vector2(1.48, 0.46) * r), cor_fig)
			ci.draw_rect(Rect2(_v(c, r, -0.23, -0.74), Vector2(0.46, 1.48) * r), cor_fig)
		"escudo":
			_poli(ci, c, r, [[-0.64, -0.7], [0.64, -0.7], [0.64, -0.05], [0.52, 0.36], [0.3, 0.68], [0.0, 0.92], [-0.3, 0.68], [-0.52, 0.36], [-0.64, -0.05]], cor_fig)
			_poli(ci, c, r, [[-0.36, -0.46], [0.36, -0.46], [0.36, -0.08], [0.28, 0.22], [0.15, 0.44], [0.0, 0.6], [-0.15, 0.44], [-0.28, 0.22], [-0.36, -0.08]], FUNDO_ICONE)
		"nitro_cheio":
			ci.draw_rect(Rect2(_v(c, r, -0.42, -0.32), Vector2(0.84, 1.18) * r), cor_fig)
			_poli(ci, c, r, [[-0.42, -0.32], [-0.2, -0.62], [0.2, -0.62], [0.42, -0.32]], cor_fig)
			ci.draw_rect(Rect2(_v(c, r, -0.2, -0.82), Vector2(0.4, 0.24) * r), cor_fig)
			ci.draw_rect(Rect2(_v(c, r, -0.28, -0.98), Vector2(0.56, 0.18) * r), cor_fig)
			ci.draw_circle(_v(c, r, -0.12, 0.02), 0.11 * r, FUNDO_ICONE)
			ci.draw_circle(_v(c, r, 0.14, 0.2), 0.15 * r, FUNDO_ICONE)
			ci.draw_circle(_v(c, r, -0.04, 0.5), 0.12 * r, FUNDO_ICONE)
		"reforco":
			_poli(ci, c, r, [[0.0, 0.88], [-0.72, 0.14], [-0.86, -0.28], [-0.68, -0.68], [-0.34, -0.78], [0.0, -0.48], [0.34, -0.78], [0.68, -0.68], [0.86, -0.28], [0.72, 0.14]], cor_fig)
			ci.draw_rect(Rect2(_v(c, r, -0.25, 0.0), Vector2(0.5, 0.15) * r), FUNDO_ICONE)
			ci.draw_rect(Rect2(_v(c, r, -0.075, -0.2), Vector2(0.15, 0.45) * r), FUNDO_ICONE)
		"troca_lugar":
			ci.draw_rect(Rect2(_v(c, r, -0.78, -0.44), Vector2(1.25, 0.22) * r), cor_fig)
			_poli(ci, c, r, [[0.94, -0.33], [0.4, -0.72], [0.4, 0.06]], cor_fig)
			ci.draw_rect(Rect2(_v(c, r, -0.47, 0.22), Vector2(1.25, 0.22) * r), cor_fig)
			_poli(ci, c, r, [[-0.94, 0.33], [-0.4, 0.72], [-0.4, -0.06]], cor_fig)
		"tiro_inversor":
			# Projetil indo para a direita e uma seta curva voltando para a esquerda (controle invertido).
			ci.draw_rect(Rect2(_v(c, r, -0.82, -0.52), Vector2(1.05, 0.34) * r), cor_fig)
			ci.draw_circle(_v(c, r, 0.3, -0.35), 0.17 * r, cor_fig)
			ci.draw_arc(_v(c, r, 0.0, 0.26), 0.46 * r, 0.0, PI, 24, cor_fig, 0.17 * r, true)
			_poli(ci, c, r, [[-0.46, -0.1], [-0.69, 0.33], [-0.23, 0.33]], cor_fig)
		"cortina_fumaca":
			# Nuvem de fumaça em camadas (o carro fica escondido atrás dela).
			for puff in [[-0.5, 0.22, 0.32], [-0.12, -0.08, 0.42], [0.34, 0.08, 0.36], [0.6, 0.32, 0.22], [-0.3, 0.44, 0.32], [0.1, 0.38, 0.38]]:
				ci.draw_circle(_v(c, r, float(puff[0]), float(puff[1])), float(puff[2]) * r, cor_fig)
		"baixa_gravidade":
			ci.draw_circle(_v(c, r, 0.0, -0.02), 0.46 * r, cor_fig)
			var anel := PackedVector2Array()
			var ang := -0.38
			for i in 41:
				var t := TAU * i / 40.0
				var ex: float = cos(t) * 0.96
				var ey: float = sin(t) * 0.3
				anel.append(_v(c, r, ex * cos(ang) - ey * sin(ang), ex * sin(ang) + ey * cos(ang) + 0.02))
			ci.draw_polyline(anel, cor_fig, 0.13 * r, true)
		"iscas":
			ci.draw_arc(c, 0.78 * r, 0, TAU, 36, cor_fig, 0.17 * r, true)
			ci.draw_arc(c, 0.46 * r, 0, TAU, 28, cor_fig, 0.15 * r, true)
			ci.draw_circle(c, 0.16 * r, cor_fig)
		"sobrecarga":
			var estrela := PackedVector2Array()
			for i in 16:
				var a := -PI * 0.5 + TAU * i / 16.0
				var rad: float = 1.0 if i % 2 == 0 else 0.52
				estrela.append(c + Vector2(cos(a), sin(a)) * r * rad)
			ci.draw_colored_polygon(estrela, cor_fig)
			_poli(ci, c, r * 0.52, [[0.15, -1.1], [-0.65, 0.15], [-0.05, 0.15], [-0.2, 1.1], [0.65, -0.2], [0.05, -0.2]], FUNDO_ICONE)
