## Permite reproduzir os mesmos caminhos mobile no PC: -- --perfil-mobile.
extends RefCounted

static var _testado := false
static var _ativo := false

static func ativo() -> bool:
	if not _testado:
		_ativo = OS.has_feature("mobile") or "--perfil-mobile" in OS.get_cmdline_user_args()
		_testado = true
	return _ativo
