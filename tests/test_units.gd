extends SceneTree
## Headless unit tests for scripts/core/units.gd.
## Run: godot --headless --path . --script res://tests/test_units.gd
## Exit code 0 = all passed, 1 = failure.

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_check_f("MM_TO_UNITS", Units.MM_TO_UNITS, 0.1)
	_check_f("UNITS_TO_MM", Units.UNITS_TO_MM, 10.0)
	_check_f("mm(10) == 1 unit", Units.mm(10.0), 1.0)
	_check_f("mm(750) bench height", Units.mm(750.0), 75.0)
	_check_f("to_mm(140)", Units.to_mm(140.0), 1400.0)
	_check_f("m(5) room width", Units.m(5.0), 500.0)
	_check_f("gravity in units", Units.mm(Units.GRAVITY_MM_S2), 981.0)
	_check_v3("mm_v3 bench", Units.mm_v3(1400.0, 750.0, 700.0), Vector3(140.0, 75.0, 70.0))
	_check_v3("mm_vec", Units.mm_vec(Vector3(10.0, 20.0, 30.0)), Vector3(1.0, 2.0, 3.0))
	_check_v3("round trip", Units.to_mm_v3(Units.mm_v3(123.0, 456.0, 789.0)), Vector3(123.0, 456.0, 789.0))
	_check_f("project gravity matches Units",
		float(ProjectSettings.get_setting("physics/3d/default_gravity")),
		Units.mm(Units.GRAVITY_MM_S2))

	for action: String in ["move_forward", "move_back", "move_left", "move_right",
			"move_up", "move_down", "sprint", "toggle_camera", "menu_back"]:
		_checks += 1
		if not InputMap.has_action(action) or InputMap.action_get_events(action).is_empty():
			_failures += 1
			printerr("FAIL: input action missing or unbound: ", action)

	if _failures == 0:
		print("=== Unit Conversion Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Unit Conversion Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check_f(label: String, got: float, expected: float) -> void:
	_checks += 1
	if not is_equal_approx(got, expected):
		_failures += 1
		printerr("FAIL: %s — got %s, expected %s" % [label, got, expected])


func _check_v3(label: String, got: Vector3, expected: Vector3) -> void:
	_checks += 1
	if not got.is_equal_approx(expected):
		_failures += 1
		printerr("FAIL: %s — got %s, expected %s" % [label, got, expected])
