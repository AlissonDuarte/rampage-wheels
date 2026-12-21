## O mesmo bot do jogo. No duo, um atirador humano assume o gatilho e a mira; o bot so dirige.
extends "res://scripts/bot.gd"
var atirador: Node # piloto_remoto.gd do atirador humano conectado, ou null

func forca(acao: String) -> float:
	if atirador and acao == "atirar":
		return 1.0 if atirador.tiro else 0.0
	return super(acao)

func destino() -> Vector3:
	if atirador and atirador.manual:
		return carro.centro() + atirador.alvo_mira * 120.0
	return super()

func travada() -> bool:
	return atirador.manual if atirador else super()
