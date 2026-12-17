## Celular ou PC, e as margens seguras (entalhe e barra de baixo do iPhone).
extends RefCounted

static var forcar_toque := false # usado pelos testes

static func toque() -> bool:
	return forcar_toque or OS.has_feature("mobile") or "--toque" in OS.get_cmdline_user_args()

## Margens em unidades da interface: x = esquerda, y = topo, z = direita, w = baixo.
static func margens(c: Control) -> Vector4:
	var m := Vector4(12, 12, 12, 12)
	if not OS.has_feature("mobile"):
		return m
	var janela := Vector2(DisplayServer.window_get_size())
	var segura := DisplayServer.get_display_safe_area()
	if janela.x <= 0 or janela.y <= 0 or segura.size.x <= 0:
		return m
	var escala := c.get_viewport_rect().size / janela
	m.x = maxf(m.x, segura.position.x * escala.x)
	m.y = maxf(m.y, segura.position.y * escala.y)
	m.z = maxf(m.z, (janela.x - segura.end.x) * escala.x)
	m.w = maxf(m.w, (janela.y - segura.end.y) * escala.y)
	return m
