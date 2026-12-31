## Valores visuais dos tiros, copiados de proposta_vfx/ARTE.md. Ajuste aqui, nao no codigo.
## Pares [PC, celular]. Medidas em metros, tempos em segundos.
extends RefCounted

const NUCLEO := Color("fff7d6") # centro marfim de tudo que brilha
const FORCA_NUCLEO := 2.3 # o ACES da arena escurece; isto devolve o marfim (unica parte aditiva)
const FORCA_COR := 1.35

# celulas de texturas/tiro_atlas.png
const C_ESTRELA := 0 # vista de lado; a vista de frente e a celula seguinte
const C_LEQUE := 2
const C_CONE := 4
const C_TUFO := 6 # e 7
const C_PO_BAIXO := 8
const C_PO_ALTO := 9
const C_LASCA := 10
const C_FOLHA := 11
const C_FAISCA := 12
const C_GRAO := 13
const C_BRILHO := 14
const C_LOBULO := 15
const C_FIO := 16 # e 17
const C_NUVEM := 18 # e 19

# ------------------------------------------------------------ um disparo
const CLARAO := {
	"metralha": {"celula": C_ESTRELA, "cor": Color("ffb536"), "comp": 0.72, "larg": 0.46, "vida": 0.028, "varia": 0.15},
	"chumbo": {"celula": C_LEQUE, "cor": Color("ff812f"), "comp": 1.35, "larg": 1.05, "vida": 0.068, "varia": 0.08},
	"missil": {"celula": C_CONE, "cor": Color("ff6b29"), "comp": 1.10, "larg": 0.80, "vida": 0.090, "varia": 0.08},
}
## Camera do atirador: 65% de opacidade no clarao do proprio jogador. Ela fica atras da torre, que
## tapa o clarao inteiro; "frente" alarga so o plano virado para a camera, ate passar da silhueta.
const CLARAO_LOCAL := 0.65
const CLARAO_FRENTE := {"metralha": 3.6, "chumbo": 1.5, "missil": 1.3}
const FUMACA_LOCAL := 0.5 # opacidade da fumaca dele, na mesma camera (nao tapar a mira)
const CLARAO_PX := 5.0 # largura minima na tela

const RASTRO := {
	"metralha": {"cada": [2, 4], "cor": Color("ffca51"), "filete": Color("98441e"), "comp": 2.8, "larg": 0.055, "some": 0.060},
	"chumbo": {"riscos": [5, 3], "cor": Color("ffab54"), "filete": Color("98441e"), "comp": 1.8, "larg": 0.065, "some": 0.085},
}
const RASTRO_PX := [1.5, 2.0]
const RASTRO_SKIN_MOBILE := 2.0 # rastro colorido de skin no celular
# parametros exclusivos do rastro colorido de skin (Night City): discreto, limpo e legivel na areia clara e em Neo Shangai
const RASTRO_SKIN_CADA := [2, 2]
const RASTRO_SKIN_COMP := 6.8
const RASTRO_SKIN_LARG := 0.105
## Tiros do mesmo autor com intervalo maior que este contam como isolados: rastro e capsula sempre aparecem.
const TIRO_ISOLADO := 0.15

## "vida" e a do ARTE.md (arco no ar, sem chao). "vida_quique" e a usada com QUIQUE ligado:
## em 420 ms a capsula do teto do seda nem chega ao chao.
const QUIQUE := true
const CAPSULA := {
	"metralha": {"cada": [1, 3], "cor": Color("d89c42"), "base": Color("ffe499"), "comp": 0.10, "diam": 0.045, "vida": 0.42, "vida_quique": 1.05},
	"chumbo": {"cada": [1, 1], "cor": Color("90382e"), "base": Color("e6b45a"), "comp": 0.16, "diam": 0.075, "vida": 0.58, "vida_quique": 1.15},
}
const CAPSULA_ALCANCE := [25.0, 15.0]
const CAPSULA_GRAVIDADE := 22.0 # a mesma dos destrocos
const CAPSULA_VOLTA := 0.38 # quanto da velocidade sobra no quique
## Janela de ejecao em relacao a boca: x para o lado, y para cima, z para tras.
const EJECAO := {"metralha": Vector3(0.14, 0.03, 0.75), "chumbo": Vector3(0.16, 0.10, 0.95)}

## Fumaca no disparo. Fica no lugar, sobe e some. "diam" = [ao nascer, ao sumir].
const FUMACA := {
	"metralha": {"cada": [3, 6], "cor": Color("b9b2aa"), "diam": [0.25, 0.60], "vida": 0.45, "opaca": 0.6},
	"chumbo": {"n": [5, 3], "cor": Color("8a7f74"), "diam": [0.8, 2.2], "vida": 0.90, "opaca": 0.62},
	# os tufos do foguete se dividem: um terco para a frente, dois tercos no contra-sopro
	"missil": {"frente": [2, 1], "tras": [4, 2], "cor": Color("cfc8be"), "cor_tras": Color("958b83"), "diam": [0.7, 2.0], "vida": 0.80, "opaca": 0.6},
}
const LANCADOR_COMP := 1.9 # da boca ao fundo do tubo, de onde sai o contra-sopro
## Cano fumegando: fios que nascem na boca enquanto ela esta quente.
const FUMEGA := {
	"metralha": {"depois_de": 5, "dura": 1.2, "cada": [0.07, 0.14], "cor": Color("b9b2aa"), "diam": [0.12, 0.42], "vida": 0.70, "opaca": 0.5},
	"chumbo": {"cada": [0.11, 0.20], "cor": Color("8a7f74"), "diam": [0.12, 0.46], "vida": 0.95, "opaca": 0.5},
}
const CHAMA := {"celula": C_CONE, "cor": Color("ffd78a"), "comp": 0.65, "larg": 0.22}
## O ARTE.md pede 42%; testado contra a areia, sumia (mesma claridade). 0,42 volta ao valor dele.
const FITA := {"cor": Color("756f70"), "opaca": 0.72, "larg": [0.14, 0.48], "vida": 0.38, "trechos": [12, 6]}
const EXPLOSAO := {
	"nucleo": Color("fff1b3"), "nucleo_diam": 1.3, "nucleo_vida": 0.075,
	"lobulo": Color("ff762a"), "lobulos": [5, 3], "volume": 3.0, "lobulo_vida": 0.23,
	"tufo": Color("635d60"), "tufos": [4, 2], "tufo_diam": 4.0, "tufo_vida": 0.65,
}

# ------------------------------------------------------------ contato
## no mesmo alvo e material: raio e janela em que os contatos viram um so
const JUNTA_RAIO := 0.6
const JUNTA_TEMPO := [0.10, 0.15]
const CHUMBO_GRUPOS := [3, 2]
const CHUMBO_RAIO := 1.0
const CHUMBO_ESCALA := 1.25
const CONTATO_PX := 7.0
## Os fragmentos do Muzzlux sao miudos (feitos para primeira pessoa): so ate esta distancia da camera.
## Depois dela, e quando ele esta sem vaga ou fora da pasta, entram os fragmentos proprios. 0 = nunca usar.
const MUZZLUX_ATE := 20.0
const LONGE := 45.0 # daqui em diante, metade dos fragmentos

## nuvem/frag = celulas do atlas. fl = comprimento x largura do fragmento.
## muzz = linha do Muzzlux Lite que faz os fragmentos quando ha vaga.
const SUPERFICIE := {
	&"areia": {"nuvem": C_PO_BAIXO, "cor": Color("b97b4d"), "frag": C_GRAO, "cor_frag": Color("ffe0a1"), "n": [6, 3], "diam": 1.05, "vida": 0.31, "fl": Vector2(0.07, 0.07)},
	&"rocha": {"nuvem": C_TUFO, "cor": Color("897d79"), "frag": C_LASCA, "cor_frag": Color("dcc1a2"), "n": [5, 2], "diam": 0.78, "vida": 0.23, "fl": Vector2(0.12, 0.10), "muzz": &"concrete"},
	&"neve": {"nuvem": C_PO_ALTO, "cor": Color("94aec4"), "frag": C_GRAO, "cor_frag": Color("faffff"), "n": [7, 3], "diam": 1.15, "vida": 0.36, "fl": Vector2(0.08, 0.08)},
	&"asfalto": {"nuvem": C_PO_BAIXO, "cor": Color("57545a"), "frag": C_LASCA, "cor_frag": Color("989292"), "n": [4, 2], "diam": 0.68, "vida": 0.20, "fl": Vector2(0.05, 0.10), "chato": 0.5},
	&"asfalto_molhado": {"nuvem": C_PO_ALTO, "cor": Color("6f8094"), "frag": C_GRAO, "cor_frag": Color("dfefff"), "n": [5, 2], "diam": 0.80, "vida": 0.24, "fl": Vector2(0.09, 0.05)},
	&"grama": {"nuvem": C_PO_BAIXO, "cor": Color("795338"), "frag": C_FOLHA, "cor_frag": Color("b2c54f"), "n": [5, 2], "diam": 0.85, "vida": 0.27, "fl": Vector2(0.16, 0.10)},
	&"metal": {"brilho": 0.32, "brilho_vida": 0.045, "cor": Color("ffac38"), "frag": C_FAISCA, "cor_frag": Color("ffac38"), "n": [8, 4], "diam": 1.20, "vida": 0.175, "fl": Vector2(0.34, 0.045), "muzz": &"metal"},
	&"madeira": {"nuvem": C_TUFO, "cor": Color("d49a5c"), "frag": C_FAISCA, "cor_frag": Color("ffe0a6"), "n": [6, 3], "diam": 0.90, "vida": 0.26, "fl": Vector2(0.26, 0.05), "muzz": &"wood"},
	# fora do ARTE.md (o mapa tem rio e lamacal): derivados de neve e grama, a validar pela arte
	&"agua": {"nuvem": C_PO_ALTO, "cor": Color("9fc4cf"), "frag": C_GRAO, "cor_frag": Color("faffff"), "n": [6, 3], "diam": 1.10, "vida": 0.32, "fl": Vector2(0.12, 0.06)},
	&"lama": {"nuvem": C_PO_BAIXO, "cor": Color("5f4230"), "frag": C_LASCA, "cor_frag": Color("795338"), "n": [5, 2], "diam": 0.85, "vida": 0.27, "fl": Vector2(0.10, 0.08)},
}
const NIVEL_DA_AGUA := -0.45
