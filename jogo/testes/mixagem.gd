## Executar em PC e com -- --perfil-mobile. Compara cada carro com o caminho original.
extends SceneTree

const Motor := preload("res://scripts/motor.gd")
const Mix := preload("res://scripts/mixagem.gd")
const Mobile := preload("res://scripts/mobile.gd")
var falhas := 0

func ver(ok: bool, texto: String) -> void:
	print("ok " if ok else "FALHA ", texto)
	falhas += int(not ok)

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	var jogo: Node = load("res://main.tscn").instantiate()
	root.add_child(jogo)
	current_scene = jogo
	jogo.get_node("Bots").mudar("treino")
	jogo.combate.remover_alvos()
	for i in 30:
		await physics_frame
	var motor: Node
	for n in jogo.carro.get_children():
		if n.get_script() == Motor:
			motor = n
	var dados_ab := []
	var master_antes := AudioServer.get_bus_effect_count(0)
	for modelo in 4:
		jogo.carro.modelo = modelo
		var dados: Dictionary = jogo.carro.MODELOS[modelo]
		motor._trocar(dados.arma)
		var alvo: bool = Mobile.ativo() and modelo == 2
		ver(motor._phantom_mobile == alvo, "perfil isolado " + str(dados.nome))
		ver(motor._forte.bus == (&"PhantomMotor" if alvo else &"MotorCarro"), "bus de motor " + str(dados.nome))
		ver(motor._pneu_terra.bus == (&"PhantomSolo" if alvo else &"Mundo"), "bus de solo " + str(dados.nome))
		ver(is_equal_approx(motor.nivel_rolagem(150.0, 0.0), 0.35 if alvo else 0.52), "rolagem maxima " + str(dados.nome))
		ver(is_equal_approx(motor.nivel_rolagem(150.0, 1.0), 0.35 if alvo else 0.95), "derrapada maxima " + str(dados.nome))
		var ganho_motor := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(motor._forte.bus))
		var ganho_solo := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(motor._pneu_terra.bus))
		ver(is_equal_approx(ganho_motor, -3.0 if alvo else 0.0) and is_equal_approx(ganho_solo, -10.0 if alvo else 0.0), "trims exatos " + str(dados.nome))
		dados_ab.append({"carro": dados.nome, "mobile": Mobile.ativo(), "motor_extra_db": ganho_motor, "solo_extra_db": ganho_solo, "rolagem_max": motor.nivel_rolagem(150.0, 0.0), "derrapada_max": motor.nivel_rolagem(150.0, 1.0)})
	ver(AudioServer.get_bus_effect_count(0) == master_antes and master_antes == 1, "Master original preservado (limiter existente)")
	ver(jogo.combate.som._vozes.size() == 40, "pool global original preservado")
	if Mobile.ativo():
		var mix: Node = root.get_node("Mixagem")
		ver(AudioServer.get_bus_effect(AudioServer.get_bus_index("PhantomSolo"), 0).cutoff_hz == 180.0 and AudioServer.get_bus_effect(AudioServer.get_bus_index("PhantomSolo"), 1).cutoff_hz == 4200.0, "filtros so no solo Phantom")
		for i in 60:
			mix.atualizar_ducking(0.1, 1.0 / 60.0)
		ver(mix.duck_solo_db >= -5.0 and mix.duck_solo_db < -4.9, "ducking Phantom limitado a 5 dB")
		ver(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Mundo")) == 0.0 and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("MotorCarro")) == 0.0, "ducking nao afeta outros carros")
		for i in 180:
			mix.atualizar_ducking(0.0, 1.0 / 60.0)
		ver(absf(mix.duck_solo_db) < 0.1, "ducking recupera no silencio")
		ver(not motor._phantom_mobile, "trocar de carro restaura roteamento original")
	print("MIX ", JSON.stringify(dados_ab))
	current_scene = null
	jogo.queue_free()
	await process_frame
	await process_frame
	print("FIM falhas=", falhas)
	quit(falhas)
