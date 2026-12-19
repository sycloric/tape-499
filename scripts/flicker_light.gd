extends Light3D
## Мерцающая лампа: лёгкий «гул», редкие провалы или почти мёртвая лампа.

@export var hum_amount: float = 0.06
@export_range(0.0, 1.0) var flicker_chance_per_sec: float = 0.12
## Лампа почти всегда выключена и лишь иногда вспыхивает.
@export var dead_mode: bool = false
@export var emissive_mesh: GeometryInstance3D

var _base_energy := 1.0
var _burst := 0.0
var _hold := 0.0
var _value := 1.0
var _t := 0.0
var _mat: StandardMaterial3D
var _mat_base := 1.0
var _value_calm := 1.0  # щадящий режим: сглаженная яркость


func _ready() -> void:
	_base_energy = light_energy
	if emissive_mesh and emissive_mesh.get("material") is StandardMaterial3D:
		_mat = (emissive_mesh.get("material") as StandardMaterial3D).duplicate()
		emissive_mesh.set("material", _mat)
		_mat_base = _mat.emission_energy_multiplier


func _process(delta: float) -> void:
	_t += delta
	var f := 1.0 - hum_amount * (0.5 + 0.5 * sin(_t * 47.0 + sin(_t * 3.1) * 2.0))
	if dead_mode:
		f *= 0.0
	if _burst <= 0.0 and randf() < flicker_chance_per_sec * delta:
		_burst = randf_range(0.15, 0.9)
	if _burst > 0.0:
		_burst -= delta
		_hold -= delta
		if _hold <= 0.0:
			_hold = randf_range(0.02, 0.09)
			if dead_mode:
				_value = randf_range(0.3, 1.0) if randf() < 0.5 else 0.0
			else:
				_value = randf_range(0.0, 0.5) if randf() < 0.6 else 1.0
		f = _value if dead_mode else f * _value
	if Settings.calm():  # щадящий режим: без гула и провалов, только медленные волны
		var slow := 1.0 - hum_amount * (0.5 + 0.5 * sin(_t * 1.1))
		if _burst > 0.0:
			slow *= 0.5
		if dead_mode:
			slow = 0.25 + 0.2 * (0.5 + 0.5 * sin(_t * 0.9)) if _burst > 0.0 else 0.0
		_value_calm = Settings.calm_follow(_value_calm, slow, delta, 2.5)
		f = _value_calm
	else:
		_value_calm = f
	light_energy = _base_energy * f
	if _mat:
		_mat.emission_energy_multiplier = _mat_base * f
