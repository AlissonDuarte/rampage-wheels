## O susto de quem esta perto (ou dentro) de uma explosao de foguete: a camera treme,
## a tela clareia e avermelha, o ouvido zumbe e o resto do som fica abafado.
extends CanvasLayer

var combate: Node
var _tremor := 0.0 # 0..1
var _cega := 0.0 # 1 = acabou de levar o foguete
var _surdo := 0.0
var _tela := ColorRect.new()
var _zumbido := AudioStreamPlayer.new()
var _ruido := FastNoiseLite.new()
var _tempo := 0.0

func _ready() -> void:
	_tela.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tela.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tela.visible = false
	add_child(_tela)
	_zumbido.stream = load("res://sons/zumbido.wav")
	_zumbido.volume_db = -9.0
	add_child(_zumbido)

## Explosao por perto: so o tranco, proporcional a distancia.
func tremer(forca: float) -> void:
	_tremor = maxf(_tremor, forca)

## Foguete em cheio no proprio carro.
func atordoar() -> void:
	_tremor = 1.0
	_cega = 1.0
	_surdo = 1.0
	_zumbido.play()

func _abafar() -> void:
	var i := AudioServer.get_bus_index("Mundo")
	if i < 0:
		return
	AudioServer.set_bus_effect_enabled(i, 0, _surdo > 0.0)
	var filtro := AudioServer.get_bus_effect(i, 0) as AudioEffectLowPassFilter
	filtro.cutoff_hz = lerpf(12000.0, 500.0, _surdo * _surdo)

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		var f := _tremor * _tremor * 0.7
		_tempo += delta * 28.0
		camera.h_offset = f * 1.6 * _ruido.get_noise_1d(_tempo * 8.0)
		camera.v_offset = f * 1.6 * _ruido.get_noise_1d(_tempo * 8.0 + 500.0)
	_tremor = maxf(_tremor - delta * 1.1, 0.0)
	_tela.visible = _cega > 0.0
	if _cega > 0.0:
		# estouro branco rapido, depois um vermelho que vai sumindo
		var branco := clampf((_cega - 0.8) * 5.0, 0.0, 1.0)
		var cor := Color(0.75, 0.05, 0.0).lerp(Color(1, 0.95, 0.85), branco)
		cor.a = maxf(branco * 0.9, _cega * 0.4)
		_tela.color = cor
		_cega = maxf(_cega - delta * 0.8, 0.0)
	if _surdo > 0.0:
		_surdo = maxf(_surdo - delta * 0.45, 0.0)
		_abafar()

## Tecla J (so na versao de teste): leva um foguete, para sentir o efeito sem ter quem atire.
func _unhandled_key_input(evento: InputEvent) -> void:
	if OS.is_debug_build() and evento is InputEventKey and evento.pressed and not evento.echo and evento.keycode == KEY_J:
		combate.foguete_acertou(combate.carro.centro(), true)
