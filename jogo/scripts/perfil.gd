## Escolhas do jogador, guardadas no aparelho.
extends RefCounted

static var arquivo := "user://perfil.cfg"
const CARROS_QTD := 5 # tamanho de Carro.MODELOS (Buggy, Tank, Phantom, Razor, Tanuki)
static var escolhido := 0 # carro equipado, na ordem de Carro.MODELOS
static var skins := {} # arq do carro -> id da skin equipada
static var online := {} # partida online escolhida no menu: url, match_id, car, token (vazio = partida local)
static var animacao := true # animacoes leves do resultado e da tela inicial
static var arena := "deserto" # arena escolhida no menu (arenas.gd) para a partida rapida e a fila
static var de_novo := "" # JOGAR NOVAMENTE depois de uma online: "fila" (volta para a fila) ou "sala" (abre PARTIDA ONLINE)
static var do_menu := false # a partida foi aberta pelo menu (e nao por testes ou ferramentas)

static func carregar() -> void:
	var c := ConfigFile.new()
	if c.load(arquivo) == OK:
		escolhido = clampi(c.get_value("garagem", "carro", 0), 0, CARROS_QTD - 1)
		for k in c.get_section_keys("skins") if c.has_section("skins") else []:
			skins[k] = str(c.get_value("skins", k, "padrao"))
		animacao = bool(c.get_value("opcoes", "animacao", true))
		arena = str(c.get_value("opcoes", "arena", "deserto"))

static func salvar() -> void:
	var c := ConfigFile.new()
	c.set_value("garagem", "carro", escolhido)
	for k in skins:
		c.set_value("skins", k, skins[k])
	c.set_value("opcoes", "animacao", animacao)
	c.set_value("opcoes", "arena", arena)
	c.save(arquivo)

## Liga ou desliga as animacoes e guarda so esta opcao: a partida pode ter aberto sem carregar o resto do perfil.
static func mudar_animacao(liga: bool) -> void:
	animacao = liga
	var c := ConfigFile.new()
	c.load(arquivo)
	c.set_value("opcoes", "animacao", liga)
	c.save(arquivo)

static func skin_de(arq: String) -> String:
	return str(skins.get(arq, "padrao"))
