## Configuracao local do Epic Online Services (EOS), lida fora do git.
## Ordem de busca:
##   1. res://eos_config.cfg (arquivo local em jogo/eos_config.cfg, listado no .gitignore)
##   2. user://eos_config.cfg (celular/iOS ou sobrescrita local)
##   3. Variaveis de ambiente EOS_PRODUCT_ID, EOS_SANDBOX_ID, EOS_DEPLOYMENT_ID, EOS_CLIENT_ID, EOS_CLIENT_SECRET
extends RefCounted

const CAMINHO_PROJETO := "res://eos_config.cfg"
const CAMINHO_USUARIO := "user://eos_config.cfg"
const CAMINHO_EXEMPLO := "jogo/eos_config.cfg"

const CAMPOS := [
	"product_name",
	"product_version",
	"product_id",
	"sandbox_id",
	"deployment_id",
	"client_id",
	"client_secret",
	"encryption_key",
]

const OBRIGATORIOS := ["product_id", "sandbox_id", "deployment_id", "client_id", "client_secret"]

## Caminho extra usado em testes automatizados (sobrescreve a ordem padrao quando definido).
static var caminho_teste := ""

static func ler() -> Dictionary:
	var dados := {
		"product_name": "Rampage Wheels",
		"product_version": "0.1.0",
		"product_id": "",
		"sandbox_id": "",
		"deployment_id": "",
		"client_id": "",
		"client_secret": "",
		"encryption_key": "",
	}
	var fontes := [CAMINHO_PROJETO, CAMINHO_USUARIO] if caminho_teste == "" else [caminho_teste]
	for arq in fontes:
		if not FileAccess.file_exists(arq):
			continue
		var texto := FileAccess.get_file_as_string(arq)
		if texto.length() > 0 and texto.unicode_at(0) == 0xFEFF:
			texto = texto.substr(1)
		var cfg := ConfigFile.new()
		if cfg.parse(texto) == OK:
			for k in CAMPOS:
				var v := str(cfg.get_value("eos", k, "")).strip_edges()
				if v != "":
					dados[k] = v
	if caminho_teste == "":
		var envs := {
			"product_name": "EOS_PRODUCT_NAME",
			"product_version": "EOS_PRODUCT_VERSION",
			"product_id": "EOS_PRODUCT_ID",
			"sandbox_id": "EOS_SANDBOX_ID",
			"deployment_id": "EOS_DEPLOYMENT_ID",
			"client_id": "EOS_CLIENT_ID",
			"client_secret": "EOS_CLIENT_SECRET",
			"encryption_key": "EOS_ENCRYPTION_KEY",
		}
		for k in envs:
			var v := OS.get_environment(envs[k]).strip_edges()
			if v != "":
				dados[k] = v
	return dados

static func configurado() -> bool:
	var d := ler()
	for k in OBRIGATORIOS:
		if str(d.get(k, "")) == "":
			return false
	return true

static func faltando() -> PackedStringArray:
	var d := ler()
	var f := PackedStringArray()
	for k in OBRIGATORIOS:
		if str(d.get(k, "")) == "":
			f.append(k)
	return f

static func criar_credenciais() -> HCredentials:
	var d := ler()
	var c := HCredentials.new()
	c.product_name = str(d.product_name)
	c.product_version = str(d.product_version)
	c.product_id = str(d.product_id)
	c.sandbox_id = str(d.sandbox_id)
	c.deployment_id = str(d.deployment_id)
	c.client_id = str(d.client_id)
	c.client_secret = str(d.client_secret)
	c.encryption_key = str(d.encryption_key)
	return c
