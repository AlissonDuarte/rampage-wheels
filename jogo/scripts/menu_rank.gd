## Tela de ranking: a escada dos tiers, a posicao atual e quanto falta para a proxima divisao.
extends RefCounted

const Emblema := preload("res://scripts/emblema.gd")
const MenuDiario := preload("res://scripts/menu_diario.gd")
const ROMANOS := ["", "I", "II", "III"]
const MIN_HUMANOS := 3
const SEM_TROFEUS := "Sem troféus: menos de 3 carros com jogadores"
const SEM_TROFEUS_SALA := "Sem troféus: partida personalizada"

static var ultima_sem_rank := false # a ultima partida online deste aparelho nao contou
static var ultima_de_sala := false

static func motivo() -> String:
	return SEM_TROFEUS_SALA if ultima_de_sala else SEM_TROFEUS

## A partida valeu para o rank? O servidor avisa; sem o aviso, conta os carros com jogador no placar.
static func valeu(placar: Dictionary) -> bool:
	if placar.has("valeu_rank"):
		return bool(placar.valeu_rank)
	return placar.get("linhas", []).filter(func(l): return not bool(l.get("bot", false))).size() >= MIN_HUMANOS

## "Cromo II"; tiers sem divisao so o nome.
static func nome(rank: Dictionary) -> String:
	var d := int(rank.get("division", 0))
	return str(rank.get("name", "")) + (" " + ROMANOS[d] if d >= 1 and d <= 3 else "")

## Posicao na escada (maior = melhor), para saber se subiu ou desceu. -1 = tier desconhecido.
static func degrau(rank: Dictionary) -> int:
	var i := Emblema.TIERS.find(str(rank.get("tier", "")))
	return i * 10 + int(rank.get("division", 0)) if i >= 0 else -1

static func valido(d: Variant) -> bool:
	return d is Dictionary and d.has("trophies") and Emblema.TIERS.has(str(d.get("tier", ""))) and d.get("tiers") is Array

## Nome do proximo degrau, pelo que o servidor mandou em "tiers".
static func proximo(rank: Dictionary) -> String:
	var d := int(rank.get("division", 0))
	if d >= 1 and d < 3:
		return "%s %s" % [rank.get("name", ""), ROMANOS[d + 1]]
	var achou := false
	for t in rank.get("tiers", []):
		if achou:
			return str(t.get("name", "")) + (" I" if int(t.get("divisions", 0)) > 0 else "")
		achou = str(t.get("id", "")) == str(rank.get("tier", ""))
	return ""

static func janela(menu: Control) -> void:
	var diario: Node = menu.diario
	var rank: Dictionary = diario.rank
	var tam := Vector2(1120, 600)
	var o: Vector2 = MenuDiario._fundo(menu, tam, "RANKING", "Os troféus sobem e descem a cada partida online")
	if rank.is_empty():
		MenuDiario._indisponivel(menu, o, tam)
		return
	var tiers: Array = rank.tiers
	var passo := (tam.x - 40.0) / maxi(tiers.size(), 1)
	for i in tiers.size():
		var t: Dictionary = tiers[i]
		var id := str(t.get("id", ""))
		var atual := id == str(rank.tier)
		var c: Control = menu._grupo(Rect2(o + Vector2(20 + i * passo + 3, 96 if atual else 104), Vector2(passo - 6, 208 if atual else 192)))
		c.name = "Degrau_" + id
		menu._chapa(c, Rect2(Vector2.ZERO, c.size), "ouro" if atual else "vidro", 12.0)
		var e := Emblema.criar(id, 0, Rect2((c.size.x - 92) * 0.5, 14, 92, 92))
		c.add_child(e)
		var titulo := str(t.get("name", ""))
		var corpo := 21
		while corpo > 12 and menu._largura(titulo, corpo) > c.size.x - 14.0:
			corpo -= 1
		menu._rotulo(c, titulo, Rect2(4, 112, c.size.x - 8, 28), corpo, menu.DOURADO if atual else menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER)
		menu._rotulo(c, "%d+" % int(t.get("min", 0)), Rect2(4, 140, c.size.x - 8, 22), 17, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
		if atual:
			menu._rotulo(c, "VOCÊ", Rect2(4, 170, c.size.x - 8, 24), 19, MenuDiario.VERDE, HORIZONTAL_ALIGNMENT_CENTER)
		if Emblema.TIERS.find(id) > Emblema.TIERS.find(str(rank.tier)):
			e.modulate = Color(0.55, 0.55, 0.6) # ainda nao alcancado
	# posicao atual e barra
	menu._ui.add_child(Emblema.criar(rank.tier, int(rank.get("division", 0)), Rect2(o + Vector2(48, 330), Vector2(150, 150))))
	menu._rotulo(menu._ui, nome(rank), Rect2(o + Vector2(230, 336), Vector2(520, 50)), 42, menu.DOURADO, HORIZONTAL_ALIGNMENT_LEFT, menu.FONTE_TITULO)
	var trofeus := int(rank.trophies)
	menu._foto(menu._ui, menu._icone("trofeu"), Rect2(o + Vector2(820, 344), Vector2(36, 36)))
	menu._rotulo(menu._ui, "%d troféus" % trofeus, Rect2(o + Vector2(864, 344), Vector2(226, 36)), 28)
	var piso := int(rank.get("floor", 0))
	var teto: Variant = rank.get("next_at")
	var parte := clampf(float(trofeus - piso) / maxf(float(teto) - piso, 1.0), 0.0, 1.0) if teto != null else 1.0
	var barra: Control = menu._desenho(menu._ui, Rect2(o + Vector2(230, 404), Vector2(842, 26)), func(c: Control):
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.03, 0.03, 0.04, 0.95))
		c.draw_rect(Rect2(2, 2, (c.size.x - 4) * parte, c.size.y - 4), Emblema.CORES[rank.tier][0])
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("8c8075"), false, 1.5))
	barra.name = "BarraRank"
	barra.set_meta("parte", parte)
	var falta := "Topo da escada alcançado" if teto == null else "Faltam %d troféus para %s" % [maxi(int(teto) - trofeus, 0), proximo(rank)]
	menu._rotulo(menu._ui, falta, Rect2(o + Vector2(230, 438), Vector2(842, 30)), 21, menu.BRANCO_TXT)
	if ultima_sem_rank:
		menu._rotulo(menu._ui, "Última partida — " + motivo(), Rect2(o + Vector2(230, 470), Vector2(842, 28)), 20, Color("ffb347"))
	menu._rotulo(menu._ui, "Só vale troféus com 3 ou mais carros com jogadores (os bots ficam no nível Ultra).", Rect2(o + Vector2(20, 506), Vector2(tam.x - 40, 26)), 18, menu.BRANCO_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
	menu._rotulo(menu._ui, "Por partida: 1º +30  ·  2º +15  ·  3º +5  ·  4º −10  ·  5º −20  ·  abaixo de 300 troféus não se perde",
		Rect2(o + Vector2(20, 536), Vector2(tam.x - 40, 30)), 18, menu.CINZA_TXT, HORIZONTAL_ALIGNMENT_CENTER, menu.FONTE_MEDIA)
