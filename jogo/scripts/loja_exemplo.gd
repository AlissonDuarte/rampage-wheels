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

const PACOTES := [
	{"gemas": 100, "bonus": 0, "moeda": "brl", "preco": 490},
	{"gemas": 300, "bonus": 0, "moeda": "brl", "preco": 1490},
	{"gemas": 500, "bonus": 50, "moeda": "brl", "preco": 2490},
	{"gemas": 1000, "bonus": 150, "moeda": "brl", "preco": 4990},
	{"gemas": 2000, "bonus": 400, "moeda": "brl", "preco": 9990},
	{"gemas": 5000, "bonus": 1250, "moeda": "brl", "preco": 24990},
]

const PASSE := {"moeda": "brl", "preco": 1990, "niveis": 30, "carro": "carro", "skin": "neon_roxo",
	# nivel, moeda ("skin" = a skin do passe), quantidade
	"premios": [[1, "coins", 200], [5, "gems", 20], [10, "coins", 500], [15, "gems", 40], [20, "coins", 800], [25, "gems", 60], [30, "skin", 0]]}

static func skin(id: String) -> Dictionary:
	for i in SKINS:
		if i.skin == id:
			return i
	return {}
