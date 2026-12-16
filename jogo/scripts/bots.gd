## Liga e desliga os bots da arena. B troca o nivel, M mostra as metricas.
## Pela linha de comando: -- --bots=dificil --qtd=4   (niveis: facil medio dificil ultra misto)
extends Node

const Carro := preload("res://scripts/carro.gd")
const Bot := preload("res://scripts/bot.gd")
const MODOS := ["treino", "facil", "medio", "dificil", "ultra", "misto"]
const ORDEM := ["facil", "medio", "dificil", "ultra"]

var combate: Node3D
var modo := "treino"
var quantos := 4
var carro_unico := -1 # 0..3 poe todos no mesmo carro (para comparar niveis)
var _aviso := Label.new()
var _quadro := Label.new()
var _rotulo_t := 0.0

func _ready() -> void:
	var tela := CanvasLayer.new()
	add_child(tela)
	_aviso.position = Vector2(14, 10)
	_aviso.add_theme_font_size_override("font_size", 15)
	_quadro.position = Vector2(14, 60)
	var fonte := SystemFont.new()
	fonte.font_names = PackedStringArray(["Consolas", "monospace"])
	_quadro.add_theme_font_override("font", fonte)
	_quadro.add_theme_font_size_override("font_size", 15)
	for l in [_aviso, _quadro]:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", 6)
		tela.add_child(l)
	_quadro.visible = false
	_escrever_aviso()
	var pedido := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qtd="):
			quantos = clampi(int(a.get_slice("=", 1)), 1, 8)
		elif a.begins_with("--carro="):
			carro_unico = clampi(int(a.get_slice("=", 1)), 0, 3)
		elif a.begins_with("--bots="):
			pedido = a.get_slice("=", 1)
	if pedido in MODOS:
		mudar.call_deferred(pedido)

func _escrever_aviso(extra := "") -> void:
	var nome: String = "desligados" if modo == "treino" else ("um de cada nível" if modo == "misto" else Bot.NIVEIS[modo].nome)
	_aviso.text = "Bots: %s  ·  B troca  ·  M métricas%s" % [nome, extra]

func mudar(novo: String) -> void:
	var salvo: String = combate.metricas.salvar()
	var minha: Node = combate.carro.mira # a mira nao pode ficar presa num carro que vai sumir
	if minha:
		minha.sob_mira = null
		minha.travado = null
	combate.remover_alvos()
	combate.metricas.zerar()
	modo = novo
	if novo == "treino":
		combate.criar_alvos()
	else:
		var bases: Array = combate.arena.pontos_de_partida()
		for i in quantos:
			var nivel: String = ORDEM[i % ORDEM.size()] if novo == "misto" else novo
			var c := Carro.new()
			var b := Bot.new()
			c.arena = combate.arena
			c.combate = combate
			c.modelo = carro_unico if carro_unico >= 0 else i % Carro.MODELOS.size()
			c.piloto = b
			c.mira = b
			b.carro = c
			b.combate = combate
			b.nivel = nivel
			var base: Transform3D = bases[(i + 1) % bases.size()]
			c.transform = base.translated_local(Vector3(6.0 * ((i + 1) / bases.size()), 0, 0))
			combate.add_child(c)
			c.add_child(b)
			var nome := Label3D.new()
			nome.name = "Nome"
			nome.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			nome.position.y = 4.6
			nome.pixel_size = 0.012
			nome.font_size = 64
			nome.outline_size = 16
			nome.modulate = Bot.NIVEIS[nivel].cor
			c.add_child(nome)
			combate.inimigos.append(c)
	_escrever_aviso("  ·  partida anterior salva" if salvo != "" else "")

func _process(delta: float) -> void:
	_rotulo_t -= delta
	if _rotulo_t > 0.0:
		return
	_rotulo_t = 0.2
	for i in combate.inimigos.size():
		var c: Node3D = combate.inimigos[i]
		var nome: Label3D = c.get_node_or_null("Nome")
		if nome:
			nome.text = "Bot %d · %s\n%d" % [i + 1, Bot.NIVEIS[c.piloto.nivel].nome, ceili(c.vida)]
			nome.visible = not c.morto
	if _quadro.visible:
		_quadro.text = "%d:%02d de partida\n%s" % [int(combate.metricas.tempo) / 60, int(combate.metricas.tempo) % 60, combate.metricas.tabela()]

func _unhandled_key_input(evento: InputEvent) -> void:
	if not (evento is InputEventKey and evento.pressed and not evento.echo):
		return
	if evento.physical_keycode == KEY_B:
		mudar(MODOS[(MODOS.find(modo) + 1) % MODOS.size()])
	elif evento.physical_keycode == KEY_M:
		_quadro.visible = not _quadro.visible
		_rotulo_t = 0.0

func _exit_tree() -> void:
	combate.metricas.salvar()
