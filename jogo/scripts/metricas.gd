## Contagem por carro para testar o balanceamento: abates, mortes, dano, pontaria e uso de recursos.
extends Node

const PASTA := "user://metricas"

var combate: Node3D
var dados := {} # id do carro -> numeros
var tempo := 0.0

func zerar() -> void:
	dados.clear()
	tempo = 0.0

func _de(no: Object) -> Dictionary:
	var id := no.get_instance_id()
	if not dados.has(id):
		var bot: Variant = no.get("piloto")
		var nome := "Você" if no == combate.carro else ("Bot %d" % (combate.inimigos.find(no) + 1) if bot else "Alvo de treino")
		var modelo: Variant = no.get("modelo")
		dados[id] = {"nome": nome, "nivel": bot.nivel if bot else ("jogador" if no == combate.carro else "alvo"),
			"carro": no.MODELOS[modelo].nome if modelo != null else "-", "abates": 0, "mortes": 0, "dano_causado": 0.0, "dano_batida": 0.0, "dano_recebido": 0.0,
			"disparos": 0, "acertos": 0, "tempo_vivo": 0.0, "quedas": [], "distancia": 0.0, "nitro_gasto": 0.0, "setas": 0,
			"_pos": no.global_position, "_nitro": 0.0, "_turbo": 0.0}
	return dados[id]

func tiro(autor: Object) -> void:
	_de(autor).disparos += 1

func acerto(autor: Object) -> void:
	_de(autor).acertos += 1

## Parte do dano causado que veio de batida ou dentada (o resto e da arma).
func batida(autor: Object, valor: float) -> void:
	_de(autor).dano_batida += valor

func dano(autor: Object, alvo: Object, valor: float) -> void:
	var v := _de(alvo)
	if not v.has("_ferido"):
		v._ferido = tempo # primeiro dano desta vida
	if alvo.morto:
		v.quedas.append(snappedf(tempo - v._ferido, 0.1)) # segundos do primeiro dano ate explodir
		v.erase("_ferido")
	_de(autor).dano_causado += valor
	_de(alvo).dano_recebido += valor
	if alvo.morto:
		_de(autor).abates += 1
		_de(alvo).mortes += 1

func _physics_process(delta: float) -> void:
	if combate.autoridade_remota:
		return # online com servidor: quem conta e ele (placar do snapshot)
	tempo += delta
	for c in combate.todos():
		if c.get("modelo") == null:
			continue
		var d := _de(c)
		if not c.morto:
			d.tempo_vivo += delta
			var andou: float = d._pos.distance_to(c.global_position)
			if andou < 5.0: # renascer nao conta
				d.distancia += andou
			if c.usando_nitro:
				d.nitro_gasto += maxf(d._nitro - c.nitro, 0.0)
			if c.turbo > d._turbo:
				d.setas += 1
		d._pos = c.global_position
		d._nitro = c.nitro
		d._turbo = c.turbo

func linhas() -> Array:
	var lista := dados.values().filter(func(d): return d.nivel != "alvo")
	lista.sort_custom(func(a, b): return a.abates * 1000 + a.dano_causado > b.abates * 1000 + b.dano_causado)
	return lista

func tabela() -> String:
	var t := "%-6s %-8s %-12s %4s %4s %6s %6s %5s %6s %5s\n" % ["Quem", "Nível", "Carro", "Abt", "Mort", "Dano", "Levou", "Acer%", "Km", "Setas"]
	for d in linhas():
		t += "%-6s %-8s %-12s %4d %4d %6d %6d %5d %6.2f %5d\n" % [d.nome, d.nivel, d.carro, d.abates, d.mortes, d.dano_causado, d.dano_recebido,
			mini(roundi(100.0 * d.acertos / maxi(d.disparos, 1)), 100), d.distancia / 1000.0, d.setas]
	return t

## Grava um CSV com um carro por linha e devolve o caminho no disco ("" se nao houve partida).
func salvar() -> String:
	if tempo < 5.0 or linhas().is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute(PASTA)
	var caminho := "%s/partida_%s.csv" % [PASTA, Time.get_datetime_string_from_system().replace(":", "-")]
	var f := FileAccess.open(caminho, FileAccess.WRITE)
	var campos := ["nome", "nivel", "carro", "abates", "mortes", "dano_causado", "dano_batida", "dano_recebido", "disparos", "acertos", "tempo_vivo", "distancia", "nitro_gasto", "setas"]
	f.store_csv_line(PackedStringArray(campos + ["duracao_s"]))
	for d in linhas():
		var linha := PackedStringArray()
		for c in campos:
			linha.append(str(snappedf(d[c], 0.1)) if d[c] is float else str(d[c]))
		linha.append(str(roundi(tempo)))
		f.store_csv_line(linha)
	return ProjectSettings.globalize_path(caminho)
