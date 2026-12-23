class_name Units
extends RefCounted
## Single source of truth for MicroLab 3D scale.
##
## - Data, JSON, UI and docs use MILLIMETERS (mm).
## - 3D world: 1 Godot unit = 10 mm.
##
## Never convert inline (e.g. `* 0.1`); always call these helpers.

## Millimeters -> Godot units.
const MM_TO_UNITS: float = 0.1
## Godot units -> millimeters.
const UNITS_TO_MM: float = 10.0

## Handy metric factors (all relative to mm).
const MM_PER_CM: float = 10.0
const MM_PER_M: float = 1000.0

## Standard gravity in mm/s^2 (9.81 m/s^2). Converted: 981 units/s^2.
const GRAVITY_MM_S2: float = 9810.0


## Converts a length in mm to Godot units.
static func mm(value_mm: float) -> float:
	return value_mm * MM_TO_UNITS


## Builds a Godot-unit Vector3 from three mm components.
static func mm_v3(x_mm: float, y_mm: float, z_mm: float) -> Vector3:
	return Vector3(x_mm, y_mm, z_mm) * MM_TO_UNITS


## Converts a Vector3 expressed in mm to Godot units.
static func mm_vec(v_mm: Vector3) -> Vector3:
	return v_mm * MM_TO_UNITS


## Converts a Vector2 expressed in mm to Godot units.
static func mm_vec2(v_mm: Vector2) -> Vector2:
	return v_mm * MM_TO_UNITS


## Converts a length in Godot units to mm.
static func to_mm(value_units: float) -> float:
	return value_units * UNITS_TO_MM


## Converts a Godot-unit Vector3 to mm.
static func to_mm_v3(v_units: Vector3) -> Vector3:
	return v_units * UNITS_TO_MM


## Converts meters to Godot units (for human-friendly constants like room size).
static func m(value_m: float) -> float:
	return mm(value_m * MM_PER_M)
