## Aperta os botoes do carro com o ultimo input recebido do dono dele (mesma interface do bot: forca(acao)).
extends Node

var nivel := "humano" # metricas.gd pergunta
var seq := 0 # ultimo input aplicado; volta no "ack" do snapshot
var sem_input := 0 # passos de fisica desde o ultimo input
var _botoes := {}

func forca(acao: String) -> float:
	return _botoes.get(acao, 0.0)

func soltar() -> void:
	_botoes.clear()

## Valida e guarda o input. Devolve false se for malformado, repetido ou atrasado.
func aplicar(d: Variant) -> bool:
	if not d is Dictionary:
		return false
	for campo in ["seq", "a", "f", "d"]:
		var v: Variant = d.get(campo, 0.0)
		if not (v is float or v is int) or not is_finite(v):
			return false
	for campo in ["derrapar", "nitro"]:
		if not d.get(campo, false) is bool:
			return false
	var novo := int(d.get("seq", 0))
	if novo <= seq:
		return false
	seq = novo
	sem_input = 0
	var volante := clampf(d.get("d", 0.0), -1.0, 1.0) # positivo = direita
	_botoes = {
		"acelerar": clampf(d.get("a", 0.0), 0.0, 1.0),
		"frear": clampf(d.get("f", 0.0), 0.0, 1.0),
		"direita": maxf(volante, 0.0),
		"esquerda": maxf(-volante, 0.0),
		"derrapar": 1.0 if d.get("derrapar", false) else 0.0,
		"nitro": 1.0 if d.get("nitro", false) else 0.0,
	}
	return true
