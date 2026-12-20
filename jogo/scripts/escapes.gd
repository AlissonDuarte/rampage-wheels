## Abertura dos canos de escape. O modelo do Buggy tem os canos com a ponta fechada (um disco liso):
## aqui se poe, em cada ponta, um aro de metal e o miolo escuro, como a boca de um escape de verdade.
## Vale para qualquer skin, porque nao mexe na textura. Usado na partida (carro.gd) e na garagem (garagem.gd).
extends RefCounted

## Por carro (arq do .glb): centro da ponta, eixo do cano (para fora) e raio da ponta, no espaco do modelo.
## O lado esquerdo e o espelho do direito.
const CANOS := {
	"carro": {"centro": Vector3(0.69, 1.775, 1.806), "eixo": Vector3(-0.076, 0.537, 0.84), "raio": 0.09},
}

static var _mat_aro: StandardMaterial3D
static var _mat_miolo: StandardMaterial3D

static func _materiais() -> void:
	if _mat_aro != null:
		return
	_mat_aro = StandardMaterial3D.new()
	_mat_aro.albedo_color = Color(0.30, 0.29, 0.29)
	_mat_aro.metallic = 0.85
	_mat_aro.roughness = 0.38
	_mat_miolo = StandardMaterial3D.new()
	_mat_miolo.albedo_color = Color(0.012, 0.01, 0.01)
	_mat_miolo.roughness = 1.0
	_mat_miolo.metallic_specular = 0.1

## Poe a abertura nos canos do carro `arq`, como filhos do modelo `no` (andam e escalam junto com ele).
static func abrir(no: Node3D, arq: String) -> void:
	if not CANOS.has(arq) or no.has_node("AberturaEscape_D"):
		return
	_materiais()
	var d: Dictionary = CANOS[arq]
	for lado in [1.0, -1.0]:
		var raiz := Node3D.new()
		raiz.name = "AberturaEscape_D" if lado > 0.0 else "AberturaEscape_E"
		var eixo: Vector3 = Vector3(d.eixo.x * lado, d.eixo.y, d.eixo.z).normalized()
		raiz.position = Vector3(d.centro.x * lado, d.centro.y, d.centro.z)
		raiz.basis = Basis(Quaternion(Vector3.UP, eixo))
		var r: float = d.raio
		# miolo escuro, um fio acima da ponta
		var disco := CylinderMesh.new()
		disco.top_radius = r * 0.82
		disco.bottom_radius = r * 0.82
		disco.height = 0.004
		disco.radial_segments = 24
		disco.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = disco
		mi.material_override = _mat_miolo
		mi.position = Vector3(0, 0.006, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		raiz.add_child(mi)
		# aro: borda de metal em volta da boca
		var aro := TorusMesh.new()
		aro.inner_radius = r * 0.80
		aro.outer_radius = r * 1.06
		aro.rings = 24
		aro.ring_segments = 10
		var ar := MeshInstance3D.new()
		ar.mesh = aro
		ar.material_override = _mat_aro
		ar.position = Vector3(0, 0.004, 0)
		ar.scale = Vector3(1, 0.7, 1)
		ar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		raiz.add_child(ar)
		no.add_child(raiz)
