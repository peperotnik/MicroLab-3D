class_name Mpu6050Behavior
extends ComponentBehavior
## GY-521 / MPU6050 6-axis IMU (3-axis accelerometer + 3-axis gyroscope + die temperature)
## over real I2C on BusManager / Wire.
##
## Features:
## - Dynamic AD0 address selection resolved from live solved MNA voltage:
##   V(AD0) - V(GND) >= 2.0 V -> 0x69, else 0x68 (refreshed post-MNA and on every I2C lookup).
## - Authentic register map:
##   0x1B GYRO_CONFIG (FS_SEL 0..3 -> +/-250/500/1000/2000 deg/s)
##   0x1C ACCEL_CONFIG (AFS_SEL 0..3 -> +/-2g/4g/8g/16g)
##   0x3B..0x40 ACCEL_XOUT_H..ZOUT_L (16-bit signed big-endian gravity vector + shake impulse)
##   0x41..0x42 TEMP_OUT_H..L (16-bit signed big-endian: raw = int((temp_c - 36.53) * 340.0))
##   0x43..0x48 GYRO_XOUT_H..ZOUT_L (16-bit signed big-endian angular rates)
##   0x6B PWR_MGMT_1 (defaults to 0x40 sleep; write 0x00 to wake; resets on Stop Sim)
##   0x75 WHO_AM_I (always 0x68)
## - Full auto-increment multi-byte Wire.requestFrom(addr, 14) burst reads from 0x3B.
## - All tilt, gyro, level, and shake controls are strictly transient live inputs (never dirty,
##   never push Undo, never trigger res:// copy-on-edit or autosave).

const SIM_TYPE: String = "mpu6050"
const STATE: StringName = &"mpu6050"

const PITCH_INPUT: StringName = &"mpu_pitch_deg"
const ROLL_INPUT: StringName = &"mpu_roll_deg"
const GYRO_X_INPUT: StringName = &"mpu_gyro_x"
const GYRO_Y_INPUT: StringName = &"mpu_gyro_y"
const GYRO_Z_INPUT: StringName = &"mpu_gyro_z"
const LEVEL_INPUT: StringName = &"mpu_level"
const SHAKE_INPUT: StringName = &"mpu_shake"

const ADDR_LOW: int = 0x68
const ADDR_HIGH: int = 0x69
const WHO_AM_I_VALUE: int = 0x68
const AD0_HIGH_THRESHOLD_V: float = 2.0
const DEFAULT_MIN_V: float = 3.0

## Register addresses
const REG_GYRO_CONFIG: int = 0x1B
const REG_ACCEL_CONFIG: int = 0x1C
const REG_ACCEL_XOUT_H: int = 0x3B
const REG_ACCEL_XOUT_L: int = 0x3C
const REG_ACCEL_YOUT_H: int = 0x3D
const REG_ACCEL_YOUT_L: int = 0x3E
const REG_ACCEL_ZOUT_H: int = 0x3F
const REG_ACCEL_ZOUT_L: int = 0x40
const REG_TEMP_OUT_H: int = 0x41
const REG_TEMP_OUT_L: int = 0x42
const REG_GYRO_XOUT_H: int = 0x43
const REG_GYRO_XOUT_L: int = 0x44
const REG_GYRO_YOUT_H: int = 0x45
const REG_GYRO_YOUT_L: int = 0x46
const REG_GYRO_ZOUT_H: int = 0x47
const REG_GYRO_ZOUT_L: int = 0x48
const REG_PWR_MGMT_1: int = 0x6B
const REG_WHO_AM_I: int = 0x75

const PWR_MGMT_1_DEFAULT: int = 0x40
const PWR_MGMT_1_SLEEP_BIT: int = 0x40
const PWR_MGMT_1_RESET_BIT: int = 0x80

const ACCEL_LSB_PER_G: Array[float] = [16384.0, 8192.0, 4096.0, 2048.0]
const GYRO_LSB_PER_DPS: Array[float] = [131.0, 65.5, 32.8, 16.4]

const DEFAULT_DIE_TEMP_C: float = 25.0
const SHAKE_DURATION_SEC: float = 0.25
const SHAKE_PEAK_G := Vector3(1.2, -0.8, 0.6)

## 3D geometry in mm (converted via Units inside PartMesh).
const PCB_BOTTOM_MM: float = 0.0
const PCB_TOP_MM: float = 1.6
const HEADER_HEIGHT_MM: float = 2.5
const HOLE_X_MM: float = 7.8
const HOLE_Z_MM: float = -5.2
const HOLE_RADIUS_MM: float = 1.4
const QFN_Z_MM: float = -1.1
const LED_POS_MM := Vector2(6.2, -3.5)

const PCB_COLOR := Color(0.025, 0.145, 0.36)
const LED_OFF_COLOR := Color(0.07, 0.22, 0.09)
const LED_ON_COLOR := Color(0.18, 0.90, 0.28)
## Subtle green power glow strictly below bloom threshold (2.9) -> zero parasitic bloom.
const LED_ENERGY: float = 2.0

var is_powered: bool = false
var vcc_v: float = 0.0
var ad0_v: float = 0.0
var active_address: int = ADDR_LOW

var pwr_mgmt_1: int = PWR_MGMT_1_DEFAULT
var accel_config: int = 0x00
var gyro_config: int = 0x00
var _reg_pointer: int = 0x00

## Transient live sensor state (never saved, never pushes Undo, resets on Stop Sim).
var pitch_deg: float = 0.0
var roll_deg: float = 0.0
var gyro_dps := Vector3.ZERO
var die_temp_c: float = DEFAULT_DIE_TEMP_C
var _shake_sec: float = 0.0

var led_material: StandardMaterial3D = null
var _bus_manager: BusManager = null


func get_required_pins() -> PackedStringArray:
	return ["VCC", "GND", "SCL", "SDA", "XDA", "XCL", "AD0", "INT"]


func parse_simulation(_sim_raw: Dictionary, sim_clean: Dictionary, _errors: PackedStringArray) -> bool:
	sim_clean["min_v"] = sim_clean.get("min_v", DEFAULT_MIN_V)
	return true


# ---------------------------------------------------------------------------
# 3D Procedural Visual (Blue GY-521 PCB, QFN-24 MPU6050, X/Y Silkscreen Arrows,
# SMD bypass caps, tiny green power LED, and 8-pin 2.54 mm male header)
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	led_material = StandardMaterial3D.new()
	led_material.roughness = 0.62
	led_material.metallic = 0.0
	PartMesh.add_piece(parent, data, "PowerLed", _draw_led, led_material)
	_show_led()


## The 8-pin header is part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var top: float = PCB_TOP_MM
	var hw: float = dims.x * 0.5
	var hd: float = dims.z * 0.5
	var white: Material = PartMaterials.silk()
	var gold: Material = PartMaterials.gold()
	var tin: Material = PartMaterials.tin()
	var laser: Material = PartMaterials.laser()

	var outline := PackedVector2Array([
		Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd),
	])
	var holes := PackedVector2Array([
		Vector2(-HOLE_X_MM, HOLE_Z_MM), Vector2(HOLE_X_MM, HOLE_Z_MM),
	])
	body.drilled_board(
		PartMaterials.solder_mask(PCB_COLOR, 0.62), PartMaterials.board_edge(),
		outline, top - PCB_BOTTOM_MM, PCB_BOTTOM_MM, holes, HOLE_RADIUS_MM
	)
	for hx: float in [-HOLE_X_MM, HOLE_X_MM]:
		silk.disc(gold, HOLE_RADIUS_MM + 0.55, HOLE_RADIUS_MM, Vector3(hx, top, HOLE_Z_MM))

	# Central QFN-24 MPU6050 IC package (4.0 x 0.9 x 4.0 mm) + edge pads + pin-1 dot
	body.box(
		PartMaterials.epoxy(), Vector3(4.0, 0.9, 4.0),
		Vector3(0.0, top + 0.45, QFN_Z_MM), 0.08
	)
	for i: int in 6:
		var offset: float = (float(i) - 2.5) * 0.55
		for side: float in [-1.0, 1.0]:
			body.box(tin, Vector3(0.28, 0.16, 0.35), Vector3(offset, top + 0.08, QFN_Z_MM + side * 2.08))
			body.box(tin, Vector3(0.35, 0.16, 0.28), Vector3(side * 2.08, top + 0.08, QFN_Z_MM + offset))
	silk.disc(laser, 0.26, 0.0, Vector3(-1.35, top + 0.9, QFN_Z_MM - 1.35), 14)
	silk.text(laser, "MPU", 0.72, Vector3(0.2, top + 0.9, QFN_Z_MM - 0.35), 2.8)
	silk.text(laser, "6050", 0.68, Vector3(0.2, top + 0.9, QFN_Z_MM + 0.55), 2.8)

	# Onboard 3.3 V SOT-23 regulator & SMD bypass caps / I2C pull-up resistors
	BoardDetails.chip(body, Vector3(2.8, 0.9, 1.4), 6.2, -0.6, top, 3)
	BoardDetails.passive(body, 6.2, 1.6, top, true, false, 1.4)
	BoardDetails.passive(body, -3.5, -4.8, top, true, false, 1.4)
	BoardDetails.passive(body, 3.5, -4.8, top, true, false, 1.4)
	BoardDetails.passive(body, -3.0, 1.7, top, false, false, 1.4)
	BoardDetails.passive(body, 0.0, 1.7, top, false, false, 1.4)
	BoardDetails.passive(body, 3.0, 1.7, top, false, false, 1.4)

	# Power LED base
	BoardDetails.led_base(body, LED_POS_MM.x, LED_POS_MM.y, top)
	silk.text(white, "PWR", 0.65, Vector3(8.5, top, LED_POS_MM.y), 2.0)

	# Clean silkscreen X/Y axis arrows (built from plain rectangular marks -> zero triangulator issues)
	var origin_x: float = -7.2
	var origin_z: float = 0.6
	var arrow_len: float = 3.0
	# +X axis shaft & chevron head
	silk.mark(white, Vector2(arrow_len, 0.24), Vector3(origin_x + arrow_len * 0.5, top, origin_z))
	_draw_arrow_head(silk, white, Vector3(origin_x + arrow_len, top, origin_z), 0.0)
	silk.text(white, "X", 0.95, Vector3(origin_x + arrow_len + 0.9, top, origin_z), 1.4)
	# +Y (board -Z) axis shaft & chevron head
	silk.mark(white, Vector2(0.24, arrow_len), Vector3(origin_x, top, origin_z - arrow_len * 0.5))
	_draw_arrow_head(silk, white, Vector3(origin_x, top, origin_z - arrow_len), PI * 0.5)
	silk.text(white, "Y", 0.95, Vector3(origin_x, top, origin_z - arrow_len - 0.95), 1.4)

	silk.text(white, "GY-521", 1.05, Vector3(0.0, top, -5.6), 6.2)

	# 8-pin 2.54 mm male header row along +Z edge (plastic top strictly at top + 2.5 = 4.1 mm)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, top, HEADER_HEIGHT_MM)
		BoardDetails.pin(body, gold, pos_mm.x, pos_mm.z, top + HEADER_HEIGHT_MM, pos_mm.y)
		silk.text(
			white, pin["id"], 0.78, Vector3(pos_mm.x, top, pos_mm.z - 2.45), BoardDetails.LABEL_WIDTH_MM
		)


static func _draw_arrow_head(silk: PartMesh, mat: Material, tip_mm: Vector3, dir_rad: float) -> void:
	const WING_LEN_MM: float = 0.95
	const WING_W_MM: float = 0.24
	for sign_ang: float in [-1.0, 1.0]:
		var ang: float = dir_rad + PI + sign_ang * deg_to_rad(32.0)
		var mid: Vector3 = tip_mm + Vector3(cos(ang), 0.0, -sin(ang)) * (WING_LEN_MM * 0.45)
		silk.at = Transform3D(Basis(Vector3.UP, ang), mid)
		silk.mark(mat, Vector2(WING_LEN_MM, WING_W_MM), Vector3.ZERO)
	silk.at = Transform3D.IDENTITY


func _draw_led(piece: PartMesh) -> void:
	piece.box(
		PartMaterials.white_plastic(), Vector3(1.1, 0.45, 0.9),
		Vector3(LED_POS_MM.x, PCB_TOP_MM + 0.52, LED_POS_MM.y), 0.12
	)


func _show_led() -> void:
	if led_material == null:
		return
	led_material.albedo_color = LED_ON_COLOR if is_powered else LED_OFF_COLOR
	led_material.emission_enabled = is_powered
	led_material.emission = LED_ON_COLOR if is_powered else Color.BLACK
	led_material.emission_energy_multiplier = LED_ENERGY if is_powered else 0.0


# ---------------------------------------------------------------------------
# I2C Slave Integration & Dynamic AD0 Address Resolution
# ---------------------------------------------------------------------------
func bind_bus_manager(bus: BusManager) -> void:
	_bus_manager = bus


func get_i2c_device() -> Dictionary:
	return {
		"address": active_address,
		"get_address": resolve_active_i2c_address,
		"sda": "SDA",
		"scl": "SCL",
		"gnd": "GND",
		"on_write": _on_i2c_write,
		"on_read": _on_i2c_read,
		"is_powered": _is_i2c_ready,
	}


func get_active_i2c_address() -> int:
	return active_address


## Re-resolves active 7-bit I2C address from live solved MNA voltage (and live MCU drivers on AD0):
## V(AD0) - V(GND) >= 2.0 V -> 0x69, else 0x68. Called both post-MNA and on every I2C lookup/scan.
func resolve_active_i2c_address() -> int:
	if _bus_manager != null and component != null:
		var live_ad0_v: float = _bus_manager.get_pin_voltage_above_gnd(component.instance_id, "AD0", "GND")
		if not is_nan(live_ad0_v):
			ad0_v = live_ad0_v
			active_address = ADDR_HIGH if live_ad0_v >= AD0_HIGH_THRESHOLD_V else ADDR_LOW
			return active_address
		else:
			ad0_v = 0.0
			active_address = ADDR_LOW
			return active_address
	active_address = ADDR_HIGH if ad0_v >= AD0_HIGH_THRESHOLD_V else ADDR_LOW
	return active_address


func _is_i2c_ready() -> bool:
	return is_powered


func _reset_registers() -> void:
	pwr_mgmt_1 = PWR_MGMT_1_DEFAULT
	accel_config = 0x00
	gyro_config = 0x00
	_reg_pointer = 0x00


func is_sleeping() -> bool:
	return (pwr_mgmt_1 & PWR_MGMT_1_SLEEP_BIT) != 0


func get_accel_fs_sel() -> int:
	return (accel_config >> 3) & 0x03


func get_gyro_fs_sel() -> int:
	return (gyro_config >> 3) & 0x03


func get_accel_lsb_per_g() -> float:
	return ACCEL_LSB_PER_G[get_accel_fs_sel()]


func get_gyro_lsb_per_dps() -> float:
	return GYRO_LSB_PER_DPS[get_gyro_fs_sel()]


func get_shake_vector_g() -> Vector3:
	if _shake_sec <= 0.0:
		return Vector3.ZERO
	var ratio: float = clampf(_shake_sec / SHAKE_DURATION_SEC, 0.0, 1.0)
	return SHAKE_PEAK_G * ratio


## Returns live 3-axis acceleration vector in g:
## pitch=0, roll=0 -> (0, 0, +1g); pitch=90 -> (+1g, 0, 0); roll=90 -> (0, +1g, 0) + shake impulse.
func get_accel_g() -> Vector3:
	var p: float = deg_to_rad(pitch_deg)
	var r: float = deg_to_rad(roll_deg)
	var cp: float = cos(p)
	return Vector3(sin(p), sin(r) * cp, cos(r) * cp) + get_shake_vector_g()


func get_raw_accel() -> Vector3i:
	if not is_powered or is_sleeping():
		return Vector3i.ZERO
	var scale: float = get_accel_lsb_per_g()
	var g: Vector3 = get_accel_g()
	return Vector3i(
		clampi(roundi(g.x * scale), -32768, 32767),
		clampi(roundi(g.y * scale), -32768, 32767),
		clampi(roundi(g.z * scale), -32768, 32767)
	)


func get_raw_temp() -> int:
	if not is_powered or is_sleeping():
		return 0
	return clampi(int((die_temp_c - 36.53) * 340.0), -32768, 32767)


func get_raw_gyro() -> Vector3i:
	if not is_powered or is_sleeping():
		return Vector3i.ZERO
	var scale: float = get_gyro_lsb_per_dps()
	return Vector3i(
		clampi(roundi(gyro_dps.x * scale), -32768, 32767),
		clampi(roundi(gyro_dps.y * scale), -32768, 32767),
		clampi(roundi(gyro_dps.z * scale), -32768, 32767)
	)


func _on_i2c_write(bytes: PackedByteArray) -> void:
	if not is_powered or bytes.is_empty():
		return
	_reg_pointer = int(bytes[0]) & 0xFF
	for i: int in range(1, bytes.size()):
		_write_register(_reg_pointer, int(bytes[i]) & 0xFF)
		_reg_pointer = (_reg_pointer + 1) & 0xFF


func _on_i2c_read(quantity: int) -> PackedByteArray:
	var out := PackedByteArray()
	if not is_powered or quantity <= 0:
		return out
	out.resize(quantity)
	for i: int in quantity:
		out[i] = _read_register(_reg_pointer)
		_reg_pointer = (_reg_pointer + 1) & 0xFF
	return out


func _write_register(reg: int, value: int) -> void:
	match reg:
		REG_PWR_MGMT_1:
			if (value & PWR_MGMT_1_RESET_BIT) != 0:
				_reset_registers()
			else:
				pwr_mgmt_1 = value & 0x7F
		REG_ACCEL_CONFIG:
			accel_config = value & 0xFF
		REG_GYRO_CONFIG:
			gyro_config = value & 0xFF


func _read_register(reg: int) -> int:
	match reg:
		REG_WHO_AM_I:
			return WHO_AM_I_VALUE
		REG_PWR_MGMT_1:
			return pwr_mgmt_1
		REG_ACCEL_CONFIG:
			return accel_config
		REG_GYRO_CONFIG:
			return gyro_config
		REG_ACCEL_XOUT_H:
			return _hi_byte(get_raw_accel().x)
		REG_ACCEL_XOUT_L:
			return _lo_byte(get_raw_accel().x)
		REG_ACCEL_YOUT_H:
			return _hi_byte(get_raw_accel().y)
		REG_ACCEL_YOUT_L:
			return _lo_byte(get_raw_accel().y)
		REG_ACCEL_ZOUT_H:
			return _hi_byte(get_raw_accel().z)
		REG_ACCEL_ZOUT_L:
			return _lo_byte(get_raw_accel().z)
		REG_TEMP_OUT_H:
			return _hi_byte(get_raw_temp())
		REG_TEMP_OUT_L:
			return _lo_byte(get_raw_temp())
		REG_GYRO_XOUT_H:
			return _hi_byte(get_raw_gyro().x)
		REG_GYRO_XOUT_L:
			return _lo_byte(get_raw_gyro().x)
		REG_GYRO_YOUT_H:
			return _hi_byte(get_raw_gyro().y)
		REG_GYRO_YOUT_L:
			return _lo_byte(get_raw_gyro().y)
		REG_GYRO_ZOUT_H:
			return _hi_byte(get_raw_gyro().z)
		REG_GYRO_ZOUT_L:
			return _lo_byte(get_raw_gyro().z)
	return 0x00


static func _hi_byte(signed_16: int) -> int:
	return (signed_16 >> 8) & 0xFF


static func _lo_byte(signed_16: int) -> int:
	return signed_16 & 0xFF


# ---------------------------------------------------------------------------
# Transient Live Inputs & Headless Getters/Setters
# ---------------------------------------------------------------------------
func set_orientation(pitch: float, roll: float) -> void:
	if is_finite(pitch):
		pitch_deg = clampf(pitch, -90.0, 90.0)
	if is_finite(roll):
		roll_deg = clampf(roll, -90.0, 90.0)


func set_gyro_dps(gx: float, gy: float, gz: float) -> void:
	if is_finite(gx):
		gyro_dps.x = clampf(gx, -2000.0, 2000.0)
	if is_finite(gy):
		gyro_dps.y = clampf(gy, -2000.0, 2000.0)
	if is_finite(gz):
		gyro_dps.z = clampf(gz, -2000.0, 2000.0)


func set_die_temp_c(temp_c: float) -> void:
	if is_finite(temp_c):
		die_temp_c = clampf(temp_c, -40.0, 85.0)


func get_die_temp_c() -> float:
	return die_temp_c


func level_orientation() -> void:
	pitch_deg = 0.0
	roll_deg = 0.0
	gyro_dps = Vector3.ZERO
	_shake_sec = 0.0


func trigger_shake() -> void:
	_shake_sec = SHAKE_DURATION_SEC


func get_mpu6050_state() -> Dictionary:
	return {
		"powered": is_powered,
		"vcc_v": vcc_v,
		"ad0_v": ad0_v,
		"address": active_address,
		"sleeping": is_sleeping(),
		"pwr_mgmt_1": pwr_mgmt_1,
		"accel_config": accel_config,
		"gyro_config": gyro_config,
		"pitch_deg": pitch_deg,
		"roll_deg": roll_deg,
		"gyro_dps": gyro_dps,
		"accel_g": get_accel_g(),
		"die_temp_c": die_temp_c,
		"raw_accel": get_raw_accel(),
		"raw_temp": get_raw_temp(),
		"raw_gyro": get_raw_gyro(),
		"shaking": _shake_sec > 0.0,
	}


func reset_visuals() -> void:
	is_powered = false
	vcc_v = 0.0
	ad0_v = 0.0
	active_address = ADDR_LOW
	_reset_registers()
	level_orientation()
	die_temp_c = DEFAULT_DIE_TEMP_C
	_show_led()


func get_live_input(key: StringName) -> float:
	match key:
		PITCH_INPUT:
			return pitch_deg
		ROLL_INPUT:
			return roll_deg
		GYRO_X_INPUT:
			return gyro_dps.x
		GYRO_Y_INPUT:
			return gyro_dps.y
		GYRO_Z_INPUT:
			return gyro_dps.z
		SHAKE_INPUT:
			return 1.0 if _shake_sec > 0.0 else 0.0
	return 0.0


func set_live_inputs(values: Dictionary) -> bool:
	if component != null and component.is_ghost:
		return false
	if values.has(LEVEL_INPUT) and float(values[LEVEL_INPUT]) >= 0.5:
		level_orientation()
	if values.has(PITCH_INPUT):
		set_orientation(float(values[PITCH_INPUT]), roll_deg)
	if values.has(ROLL_INPUT):
		set_orientation(pitch_deg, float(values[ROLL_INPUT]))
	if values.has(GYRO_X_INPUT):
		set_gyro_dps(float(values[GYRO_X_INPUT]), gyro_dps.y, gyro_dps.z)
	if values.has(GYRO_Y_INPUT):
		set_gyro_dps(gyro_dps.x, float(values[GYRO_Y_INPUT]), gyro_dps.z)
	if values.has(GYRO_Z_INPUT):
		set_gyro_dps(gyro_dps.x, gyro_dps.y, float(values[GYRO_Z_INPUT]))
	if values.has(SHAKE_INPUT) and float(values[SHAKE_INPUT]) >= 0.5:
		trigger_shake()
	# Orientation / gyro / shake changes do not alter MNA voltages, so no full circuit re-solve needed.
	return false


func get_readouts() -> Dictionary:
	var g: Vector3 = get_accel_g()
	var state_text: String = tr("Unpowered")
	if is_powered:
		state_text = tr("Sleeping") if is_sleeping() else tr("Active")
	return {
		"MpuAddressLabel": "0x%02X (%s)" % [
			active_address,
			"AD0 HIGH" if active_address == ADDR_HIGH else "AD0 LOW",
		],
		"MpuAccelLabel": "%+.2f, %+.2f, %+.2f g" % [g.x, g.y, g.z],
		"MpuStateLabel": state_text,
	}


func is_live_selectable() -> bool:
	return true


# ---------------------------------------------------------------------------
# Shake Decay & Circuit Evaluation
# ---------------------------------------------------------------------------
func has_motion() -> bool:
	return true


func advance_motion(sec: float) -> bool:
	if _shake_sec <= 0.0:
		return false
	_shake_sec = maxf(0.0, _shake_sec - maxf(sec, 0.0))
	return true


func evaluate(solution: CircuitSolution) -> void:
	var vcc_st: Dictionary = solution.get_pin_state(component.instance_id, "VCC")
	var gnd_st: Dictionary = solution.get_pin_state(component.instance_id, "GND")
	var ad0_st: Dictionary = solution.get_pin_state(component.instance_id, "AD0")
	var diff_v: float = CircuitSolution.get_difference_v(vcc_st, gnd_st)
	vcc_v = 0.0 if is_nan(diff_v) else diff_v
	var next_powered: bool = solution.is_module_powered(component)
	if is_powered and not next_powered:
		_reset_registers()
	is_powered = next_powered
	var diff_ad0: float = CircuitSolution.get_difference_v(ad0_st, gnd_st)
	ad0_v = 0.0 if is_nan(diff_ad0) else diff_ad0
	active_address = ADDR_HIGH if ad0_v >= AD0_HIGH_THRESHOLD_V else ADDR_LOW
	_show_led()
	solution.report(STATE, component, get_mpu6050_state())


func cut_power(solution: CircuitSolution) -> void:
	is_powered = false
	vcc_v = 0.0
	ad0_v = 0.0
	active_address = ADDR_LOW
	_reset_registers()
	_show_led()
	solution.report(STATE, component, get_mpu6050_state())
