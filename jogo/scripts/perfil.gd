## Escolhas do jogador, guardadas no aparelho.
extends RefCounted

static var arquivo := "user://perfil.cfg"
static var escolhido := 0 # carro equipado, na ordem de Carro.MODELOS
static var do_menu := false # a partida foi aberta pelo menu (e nao por testes ou ferramentas)

static func carregar() -> void:
	var c := ConfigFile.new()
	if c.load(arquivo) == OK:
		escolhido = clampi(c.get_value("garagem", "carro", 0), 0, 3)

static func salvar() -> void:
	var c := ConfigFile.new()
	c.set_value("garagem", "carro", escolhido)
	c.save(arquivo)
