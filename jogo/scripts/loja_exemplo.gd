## CONTEUDO PROVISORIO DA LOJA: precos, raridades, selos e premios de EXEMPLO, so para montar a tela. Falta o dono aprovar.
## Nada daqui e cobrado nem liberado: quem manda em preco e saldo e o servidor, quando a loja existir de verdade.
extends RefCounted

## moeda: "gems", "coins" ou "brl" (reais, em centavos). "de" = preco cheio (o selo de desconto sai da conta).
## prazo: "dia" (vira a meia-noite do aparelho) ou "semana" (vira na segunda-feira); so as ofertas tem.
const SKINS := [
	{"carro": "razor", "skin": "razor_flames", "raridade": "lendaria", "moeda": "gems", "de": 1200, "preco": 840, "prazo": "dia"},
	{"carro": "tanque", "skin": "urutu_x", "raridade": "lendaria", "moeda": "gems", "preco": 1200, "novo": true, "prazo": "semana"},
	{"carro": "interceptador", "skin": "night_city", "raridade": "epica", "moeda": "gems", "de": 650, "preco": 520, "prazo": "semana"},
	{"carro": "carro", "skin": "neon_roxo", "raridade": "epica", "moeda": "gems", "preco": 600},
	{"carro": "interceptador", "skin": "police", "raridade": "rara", "moeda": "coins", "de": 4000, "preco": 3000, "prazo": "semana"},
	{"carro": "razor", "skin": "razor_punk", "raridade": "rara", "moeda": "gems", "preco": 350},
	{"carro": "carro", "skin": "ferrugem", "raridade": "comum", "moeda": "coins", "preco": 1500},
]
const OFERTA_DO_DIA := "razor_flames"
const OFERTAS := ["urutu_x", "night_city", "police"]

## PROVISORIO. "selo" = faixa no canto; "arte" = menu/loja/gemas_<arte>.png. O MELHOR VALOR tem de ser o de mais gemas por real (o teste confere).
const PACOTES := [
	{"gemas": 80, "bonus": 0, "moeda": "brl", "preco": 490, "arte": "1"},
	{"gemas": 500, "bonus": 0, "moeda": "brl", "preco": 2490, "arte": "2"},
	{"gemas": 1200, "bonus": 100, "moeda": "brl", "preco": 5490, "arte": "3", "selo": "MAIS POPULAR"},
	{"gemas": 2500, "bonus": 300, "moeda": "brl", "preco": 10990, "arte": "4"},
	{"gemas": 6500, "bonus": 1000, "moeda": "brl", "preco": 27990, "arte": "5"},
	{"gemas": 14000, "bonus": 3000, "moeda": "brl", "preco": 54990, "arte": "6", "selo": "MELHOR VALOR"},
]
## PROVISORIO: faixa de cima dos pacotes. O servidor precisa saber quem ja comprou.
const PRIMEIRA_COMPRA := {"gemas": 1200, "bonus": 1200, "moeda": "brl", "preco": 5490, "arte": "oferta", "selo": "x2", "primeira": true, "prazo": "semana"}

const PASSE := {"moeda": "brl", "preco": 1990, "niveis": 30, "carro": "carro", "skin": "neon_roxo",
	# nivel, moeda ("skin" = a skin do passe), quantidade
	"premios": [[1, "coins", 200], [5, "gems", 20], [10, "coins", 500], [15, "gems", 40], [20, "coins", 800], [25, "gems", 60], [30, "skin", 0]]}

static func skin(id: String) -> Dictionary:
	for i in SKINS:
		if i.skin == id:
			return i
	return {}
