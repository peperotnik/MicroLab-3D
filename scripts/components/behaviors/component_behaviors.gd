class_name ComponentBehaviors
extends RefCounted
## The one place that knows which ComponentBehavior belongs to which part.


const PICOFARAD: float = 0.000000000001
const NANOFARAD: float = 0.000000001
const MICROFARAD: float = 0.000001


## The behavior of a part. Boards are recognized by their pins, all other parts by simulation.type.
static func create(data: ComponentData) -> ComponentBehavior:
	var behavior: ComponentBehavior
	if data.has_perfboard_grid():
		behavior = PerfboardBehavior.new()
	elif data.has_breadboard_grid():
		behavior = BreadboardBehavior.new()
	elif data.is_mcu_board():
		behavior = create_mcu_board(data.id)
	elif data.id == BenchSupplyBehavior.COMPONENT_ID:
		behavior = BenchSupplyBehavior.new()
	else:
		behavior = create_for_type(data.get_sim_type())
	behavior.data = data
	return behavior


## The behavior of a programmable board. Only boards with a look or parts of their own have a class.
static func create_mcu_board(component_id: String) -> McuBoardBehavior:
	match component_id:
		"arduino_nano":
			return ArduinoNanoBehavior.new()
		"arduino_uno":
			return ArduinoUnoBehavior.new()
		"esp32_s3_devkitc":
			return Esp32S3Behavior.new()
		BluePillBehavior.COMPONENT_ID:
			return BluePillBehavior.new()
	return McuBoardBehavior.new()


## The behavior for a simulation.type. Unknown types get the base class, which does nothing.
static func create_for_type(sim_type: String) -> ComponentBehavior:
	match sim_type:
		"led":
			return LedBehavior.new()
		"rgb_led":
			return RgbLedBehavior.new()
		"resistor":
			return ResistorBehavior.new()
		"capacitor_electrolytic":
			return ElectrolyticCapacitorBehavior.new()
		"capacitor_ceramic":
			return CeramicCapacitorBehavior.new()
		"diode":
			return DiodeBehavior.new()
		"transistor_npn":
			return NpnTransistorBehavior.new()
		"mosfet_n":
			return MosfetBehavior.new()
		"relay_spdt":
			return RelayBehavior.new()
		"potentiometer":
			return PotentiometerBehavior.new()
		"button":
			return ButtonBehavior.new()
		"toggle_switch":
			return ToggleSwitchBehavior.new()
		"buzzer":
			return BuzzerBehavior.new()
		"oled_ssd1306":
			return OledBehavior.new()
		"ds18b20":
			return TemperatureSensorBehavior.new()
		"hcsr04":
			return DistanceSensorBehavior.new()
		"servo":
			return ServoBehavior.new()
		"dc_motor":
			return DcMotorBehavior.new()
		L298nDriverBehavior.SIM_TYPE:
			return L298nDriverBehavior.new()
		Uln2003DriverBehavior.SIM_TYPE:
			return Uln2003DriverBehavior.new()
		Stepper28byj48Behavior.SIM_TYPE:
			return Stepper28byj48Behavior.new()
		"ws2812b":
			return Ws2812bBehavior.new()
		"seven_segment":
			return SevenSegmentBehavior.new()
		LedMatrixBehavior.SIM_TYPE:
			return LedMatrixBehavior.new()
		Tm1637Behavior.SIM_TYPE:
			return Tm1637Behavior.new()
		Lcd16x2Behavior.SIM_TYPE:
			return Lcd16x2Behavior.new()
		TftSpiBehavior.SIM_TYPE:
			return TftSpiBehavior.new()
		"joystick":
			return JoystickBehavior.new()
		LdrBehavior.SIM_TYPE:
			return LdrBehavior.new()
		"pir":
			return PirBehavior.new()
		RotaryEncoderBehavior.SIM_TYPE:
			return RotaryEncoderBehavior.new()
		Keypad4x4Behavior.SIM_TYPE:
			return Keypad4x4Behavior.new()
		Dht22Behavior.SIM_TYPE:
			return Dht22Behavior.new()
		Mpu6050Behavior.SIM_TYPE:
			return Mpu6050Behavior.new()
		"power_source":
			return PowerSourceBehavior.new()
		"battery":
			return BatteryBehavior.new()
		BatteryHolderBehavior.SIM_TYPE:
			return BatteryHolderBehavior.new()
		LabSupplyBehavior.SIM_TYPE:
			return LabSupplyBehavior.new()
	return ComponentBehavior.new()


## Returns what is wrong with the state saved in a project entry, worded to follow "Component 'x' ",
## or "". `part` is null when the component is unknown; then only the shape of the fields is checked.
static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	for check: Callable in [
		PotentiometerBehavior.validate_entry,
		TemperatureSensorBehavior.validate_entry,
		Dht22Behavior.validate_entry,
		DistanceSensorBehavior.validate_entry,
		LdrBehavior.validate_entry,
		PerfboardBehavior.validate_entry,
		McuBoardBehavior.validate_entry,
		BluePillBehavior.validate_entry,
		ResistorBehavior.validate_entry,
		CapacitorBehavior.validate_entry,
		ToggleSwitchBehavior.validate_entry,
		LabSupplyBehavior.validate_entry,
		Lcd16x2Behavior.validate_entry,
	]:
		var error: String = check.call(entry, part)
		if not error.is_empty():
			return error
	return ""
