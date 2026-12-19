## Permite reproduzir os mesmos caminhos mobile no PC: -- --perfil-mobile.
extends RefCounted

static func ativo() -> bool:
	return OS.has_feature("mobile") or "--perfil-mobile" in OS.get_cmdline_user_args()
