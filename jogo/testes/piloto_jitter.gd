## Rede instavel de celular (atraso irregular e perda) com comando analogico: o anfitriao tem de aplicar em
## cada passo o mesmo comando que o aparelho usou. Passo trocado vira correcao e a camera treme.
extends SceneTree

const Piloto := preload("res://servidor/piloto_remoto.gd")

func _init() -> void:
	var falhas := 0
	for caso in [["sem redundancia", 3], ["com redundancia", 9]]:
		var trocados := _rodar(caso[1])
		print("%s: %.1f%% dos passos com comando trocado" % [caso[0], trocados * 100.0])
		if caso[1] == 9 and trocados > 0.02:
			falhas += 1
	print("falhas=%d" % falhas)
	quit(falhas)

func _rodar(janela: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var p: Node = Piloto.new()
	var feitos := []     # comando do aparelho por passo
	var no_ar := []      # [chega_no_tick, pacote]
	var trocados := 0
	var simulados := 0
	var ultimo_entregue := 0
	for tick in 3600:
		feitos.append([1.0, 0.0, snappedf(sin(tick * 0.07), 0.001), 0]) # volante analogico, sempre mexendo
		if feitos.size() % 3 == 0 and rng.randf() > 0.03:
			no_ar.append([tick + rng.randi_range(2, 7), {"seq": feitos.size(), "l": feitos.slice(-janela)}])
		for m in no_ar.filter(func(x): return x[0] <= tick):
			if m[1].seq > ultimo_entregue: # unreliable_ordered: o que chega fora de ordem e descartado
				ultimo_entregue = m[1].seq
				p.aplicar(m[1])
		no_ar = no_ar.filter(func(x): return x[0] > tick)
		p.sem_input += 1
		for i in p.passos_neste_tick():
			p.proximo()
			if p.seq > 0 and p.seq <= feitos.size():
				simulados += 1
				if not is_equal_approx(p.forca("direita") - p.forca("esquerda"), feitos[p.seq - 1][2]):
					trocados += 1
	p.free()
	return float(trocados) / maxi(simulados, 1)
