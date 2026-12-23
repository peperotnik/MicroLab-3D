class_name FirmwarePresets
extends RefCounted
## Arduino starter sketches, filled in with pins that exist on the header of the chosen board.
## They only use what McuRuntime can run.

const PRESET_IDS: PackedStringArray = [
	"blink", "button_led", "pot_dimmer", "oled_hello", "temp_monitor", "servo_sweep",
	"ultrasonic_alert",
]
const PRESET_NAMES: Dictionary = {
	"blink": "Blink",
	"button_led": "Button LED",
	"pot_dimmer": "Potentiometer Dimmer",
	"oled_hello": "OLED Hello",
	"temp_monitor": "Temperature Monitor",
	"servo_sweep": "Servo Sweep",
	"ultrasonic_alert": "Ultrasonic Alert",
}

## Component pin IDs used by the presets, per board.
## - builtin_led: the pin behind LED_BUILTIN.
## - pot: an ADC input. dimmer_led: a PWM output (PC13 on the STM32F103 has no PWM).
## - temp: the data pin (DQ) of a DS18B20. servo: a PWM output for the PWM pin of a servo.
## - trig, echo: the TRIG and ECHO pins of an HC-SR04.
const BOARD_PINS: Dictionary = {
	"esp32_s3_devkitc": {
		"builtin_led": "GPIO48",
		"led": "GPIO2_ADC",
		"button": "GPIO4",
		"pot": "GPIO1_ADC",
		"dimmer_led": "GPIO2_ADC",
		"sda": "GPIO8_SDA",
		"scl": "GPIO9_SCL",
		"temp": "GPIO5",
		"servo": "GPIO38",
		"trig": "GPIO10_CS",
		"echo": "GPIO11_MOSI",
	},
	"esp32_wroom_32": {
		"builtin_led": "GPIO2",
		"led": "GPIO2",
		"button": "GPIO4",
		"pot": "GPIO34_ADC",
		"dimmer_led": "GPIO2",
		"sda": "GPIO21_SDA",
		"scl": "GPIO22_SCL",
		"temp": "GPIO27",
		"servo": "GPIO13_MOSI",
		"trig": "GPIO25",
		"echo": "GPIO26",
	},
	"esp32_c3_supermini": {
		"builtin_led": "GPIO8",
		"led": "GPIO10",
		"button": "GPIO3_ADC",
		"pot": "GPIO0_ADC",
		"dimmer_led": "GPIO10",
		"sda": "GPIO8",
		"scl": "GPIO9_SCL",
		"temp": "GPIO4_SCK",
		"servo": "GPIO5_MISO",
		"trig": "GPIO6_MOSI",
		"echo": "GPIO7_CS",
	},
	"stm32_bluepill": {
		"builtin_led": "PC13",
		"led": "PC13",
		"button": "PA0_ADC",
		"pot": "PA0_ADC",
		"dimmer_led": "PB9",
		"sda": "PB7_SDA",
		"scl": "PB6_SCL",
		"temp": "PB12",
		"servo": "PA1_ADC",
		"trig": "PA6_MISO",
		"echo": "PA7_MOSI",
	},
}

## Boards whose on-board LED sits between 3V3 and the pin, so it is lit while the pin is LOW.
const ACTIVE_LOW_LED_BOARDS: PackedStringArray = ["esp32_c3_supermini", "stm32_bluepill"]

const ESP32_TEXT: Dictionary = {
	"builtin_led_note": "It lights up while the pin is HIGH.",
	"led_wiring": "LED anode through 220 ohm, cathode to GND",
	"led_on": "HIGH",
	"led_off": "LOW",
}
## Button LED on the Blue Pill uses the on-board LED.
const STM32_TEXT: Dictionary = {
	"led_wiring": "on-board LED, lit while the pin is LOW",
	"led_on": "LOW",
	"led_off": "HIGH",
}

const BLINK_CODE: String = """// Blink - {board}
// LED_BUILTIN is the on-board LED on {builtin_led_id}.
// {builtin_led_note}

void setup() {
  Serial.begin(115200);
  pinMode(LED_BUILTIN, OUTPUT);
}

void loop() {
  digitalWrite(LED_BUILTIN, HIGH);
  Serial.println("HIGH");
  delay(500);
  digitalWrite(LED_BUILTIN, LOW);
  Serial.println("LOW");
  delay(500);
}
"""

const BUTTON_LED_CODE: String = """// Button LED - {board}
const int BUTTON_PIN = {button};  // {button_id}: button to GND
const int LED_PIN = {led};  // {led_id}: {led_wiring}

void setup() {
  pinMode(BUTTON_PIN, INPUT_PULLUP);
  pinMode(LED_PIN, OUTPUT);
}

void loop() {
  // The pull-up keeps the pin HIGH until the button connects it to GND
  if (digitalRead(BUTTON_PIN) == LOW) {
    digitalWrite(LED_PIN, {led_on});
  } else {
    digitalWrite(LED_PIN, {led_off});
  }
  delay(10);
}
"""

const POT_DIMMER_CODE: String = """// Potentiometer Dimmer - {board}
const int POT_PIN = {pot};  // {pot_id}: wiper, outer pins to 3V3 and GND
const int LED_PIN = {dimmer_led};  // {dimmer_led_id}: LED anode through 220 ohm, cathode to GND
const int ADC_MAX = 4095;  // analogRead() returns 0 to 4095

void setup() {
  Serial.begin(115200);
  pinMode(LED_PIN, OUTPUT);
}

void loop() {
  int raw = analogRead(POT_PIN);
  int brightness = map(raw, 0, ADC_MAX, 0, 255);
  analogWrite(LED_PIN, brightness);
  Serial.println(brightness);
  delay(50);
}
"""

const OLED_HELLO_CODE: String = """// OLED Hello - {board}
// SSD1306 128 x 64 over I2C: VCC to 3V3, GND to GND,
// SDA to {sda_id}, SCL to {scl_id}

void setup() {
  Serial.begin(115200);
  oled.clear();
  oled.println("Hello, MicroLab 3D!");
  oled.println("SDA: {sda_id}");
  oled.println("SCL: {scl_id}");
  Serial.println("OLED ready");
}

void loop() {
  // Lines are numbered 0 to 3
  oled.print(3, "Uptime: " + String(millis() / 1000) + " s");
  delay(1000);
}
"""

const TEMP_MONITOR_CODE: String = """// Temperature Monitor - {board}
// DS18B20: VCC to 3V3, GND to GND, DQ to {temp_id}
// Optional OLED: SDA to {sda_id}, SCL to {scl_id}
const int TEMP_PIN = {temp};  // {temp_id}
const float DISCONNECTED = -127.0;  // no powered sensor on the pin

void setup() {
  Serial.begin(115200);
  oled.clear();
  oled.print(0, "Temperature");
}

void loop() {
  float tempC = ds18b20.readTempC(TEMP_PIN);
  if (tempC == DISCONNECTED) {
    Serial.println("Sensor not found");
    oled.print(1, "No sensor");
  } else {
    Serial.println("Temperature: " + String(tempC) + " C");
    oled.print(1, String(tempC) + " C");
  }
  delay(500);
}
"""

const SERVO_SWEEP_CODE: String = """// Servo Sweep - {board}
// SG90 servo: VCC to 5V, GND to GND, PWM to {servo_id}
const int SERVO_PIN = {servo};  // {servo_id}
const int STEP_DEG = 2;
const int STEP_MS = 20;

void setup() {
  Serial.begin(115200);
  Serial.println("Servo sweep 0 to 180");
}

void loop() {
  for (int angle = 0; angle <= 180; angle += STEP_DEG) {
    servo.write(SERVO_PIN, angle);
    delay(STEP_MS);
  }
  for (int angle = 180; angle >= 0; angle -= STEP_DEG) {
    servo.write(SERVO_PIN, angle);
    delay(STEP_MS);
  }
}
"""

const ULTRASONIC_ALERT_CODE: String = """// Ultrasonic Alert - {board}
// HC-SR04: VCC to 3V3, GND to GND, TRIG to {trig_id}, ECHO to {echo_id}
// Alert: LED through 220 ohm or a buzzer from {dimmer_led_id} to GND
// Optional OLED: SDA to {sda_id}, SCL to {scl_id}
const int TRIG_PIN = {trig};  // {trig_id}
const int ECHO_PIN = {echo};  // {echo_id}
const int ALERT_PIN = {dimmer_led};  // {dimmer_led_id}
const float ALERT_CM = 20.0;

void setup() {
  Serial.begin(115200);
  pinMode(ALERT_PIN, OUTPUT);
  oled.clear();
  oled.print(0, "Distance");
}

void loop() {
  float cm = hcsr04.readCm(TRIG_PIN, ECHO_PIN);
  if (cm < 0) {  // -1 without a powered sensor on both pins
    digitalWrite(ALERT_PIN, LOW);
    Serial.println("Sensor not found");
    oled.print(1, "No sensor");
    oled.print(2, "");
  } else {
    bool tooClose = cm < ALERT_CM;
    digitalWrite(ALERT_PIN, tooClose);
    Serial.println("Distance: " + String(cm) + " cm");
    oled.print(1, String(cm) + " cm");
    if (tooClose) {
      Serial.println("ALERT: too close");
      oled.print(2, "TOO CLOSE");
    } else {
      oled.print(2, "Clear");
    }
  }
  delay(200);
}
"""

const PRESET_CODE: Dictionary = {
	"blink": BLINK_CODE,
	"button_led": BUTTON_LED_CODE,
	"pot_dimmer": POT_DIMMER_CODE,
	"oled_hello": OLED_HELLO_CODE,
	"temp_monitor": TEMP_MONITOR_CODE,
	"servo_sweep": SERVO_SWEEP_CODE,
	"ultrasonic_alert": ULTRASONIC_ALERT_CODE,
}


static func has_board(component_id: String) -> bool:
	return BOARD_PINS.has(component_id)


## Returns the preset's sketch for a board, or "" when the board or preset is unknown.
static func get_code(preset_id: String, board: ComponentData) -> String:
	if board == null or not has_board(board.id) or not PRESET_CODE.has(preset_id):
		return ""
	var values: Dictionary = (
		STM32_TEXT if board.id.begins_with("stm32") else ESP32_TEXT
	).duplicate()
	values["board"] = board.name
	if ACTIVE_LOW_LED_BOARDS.has(board.id):
		values["builtin_led_note"] = "It lights up while the pin is LOW."
	var pins: Dictionary = BOARD_PINS[board.id]
	for role: String in pins:
		values[role] = get_arduino_pin(pins[role])
		values[role + "_id"] = pins[role]
	return String(PRESET_CODE[preset_id]).format(values)


## How a sketch writes a header pin: "GPIO21_SDA" is 21 and "PA0_ADC" is PA0. "" for other pins.
static func get_arduino_pin(pin_id: String) -> String:
	var regex := RegEx.create_from_string("GPIO(?<pin>\\d+)|^(?<pin>P[A-C]\\d+)")
	var found: RegExMatch = regex.search(pin_id)
	return found.get_string("pin") if found != null else ""
