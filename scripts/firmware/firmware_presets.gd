class_name FirmwarePresets
extends RefCounted
## Arduino starter sketches, filled in with pins that exist on the header of the chosen board.
## They only use what McuRuntime can run.

const PRESET_IDS: PackedStringArray = [
	"blink", "button_led", "pot_dimmer", "oled_hello", "temp_monitor", "servo_sweep",
	"ultrasonic_alert", "joystick_game", "strip_rainbow", "night_alarm", "digit_counter",
]
const PRESET_NAMES: Dictionary = {
	"blink": "Blink",
	"button_led": "Button LED",
	"pot_dimmer": "Potentiometer Dimmer",
	"oled_hello": "OLED Hello",
	"temp_monitor": "Temperature Monitor",
	"servo_sweep": "Servo Sweep",
	"ultrasonic_alert": "Ultrasonic Alert",
	"joystick_game": "Joystick + OLED Game",
	"strip_rainbow": "WS2812B Rainbow",
	"night_alarm": "LDR + PIR Alarm",
	"digit_counter": "7-Segment Counter",
}

## Component pin IDs used by the presets, per board.
## - builtin_led: the pin behind LED_BUILTIN.
## - pot: an ADC input. dimmer_led: a PWM output (PC13 on the STM32F103 has no PWM).
## - temp: the data pin (DQ) of a DS18B20. servo: a PWM output for the PWM pin of a servo.
## - trig, echo: the TRIG and ECHO pins of an HC-SR04.
## - joy_x, joy_y: ADC inputs for VRX and VRY of a KY-023. joy_sw: its SW pin.
## - strip: DIN of a WS2812B strip. light: an ADC input for a photoresistor.
## - motion: OUT of an HC-SR501. alarm: an output. seg_a to seg_g: the segments of a 7-segment display.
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
		"joy_x": "GPIO1_ADC",
		"joy_y": "GPIO2_ADC",
		"joy_sw": "GPIO4",
		"strip": "GPIO5",
		"light": "GPIO1_ADC",
		"motion": "GPIO6",
		"alarm": "GPIO7",
		"seg_a": "GPIO4",
		"seg_b": "GPIO5",
		"seg_c": "GPIO6",
		"seg_d": "GPIO7",
		"seg_e": "GPIO15",
		"seg_f": "GPIO16",
		"seg_g": "GPIO17",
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
		"joy_x": "GPIO34_ADC",
		"joy_y": "GPIO35_ADC",
		"joy_sw": "GPIO4",
		"strip": "GPIO13_MOSI",
		"light": "GPIO34_ADC",
		"motion": "GPIO27",
		"alarm": "GPIO26",
		"seg_a": "GPIO13_MOSI",
		"seg_b": "GPIO14_SCK",
		"seg_c": "GPIO27",
		"seg_d": "GPIO26",
		"seg_e": "GPIO25",
		"seg_f": "GPIO33",
		"seg_g": "GPIO32",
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
		"joy_x": "GPIO0_ADC",
		"joy_y": "GPIO1_ADC",
		"joy_sw": "GPIO3_ADC",
		"strip": "GPIO10",
		"light": "GPIO0_ADC",
		"motion": "GPIO3_ADC",
		"alarm": "GPIO10",
		"seg_a": "GPIO0_ADC",
		"seg_b": "GPIO1_ADC",
		"seg_c": "GPIO3_ADC",
		"seg_d": "GPIO4_SCK",
		"seg_e": "GPIO5_MISO",
		"seg_f": "GPIO6_MOSI",
		"seg_g": "GPIO7_CS",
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
		"joy_x": "PA0_ADC",
		"joy_y": "PA1_ADC",
		"joy_sw": "PB12",
		"strip": "PA8",
		"light": "PA0_ADC",
		"motion": "PB13",
		"alarm": "PB14",
		"seg_a": "PA2",
		"seg_b": "PA3",
		"seg_c": "PA4_NSS",
		"seg_d": "PA5_SCK",
		"seg_e": "PA6_MISO",
		"seg_f": "PA7_MOSI",
		"seg_g": "PB0",
	},
	"arduino_nano": {
		"builtin_led": "D13",
		"led": "D3",
		"button": "D2",
		"pot": "A0",
		"dimmer_led": "D3",
		"sda": "A4_SDA",
		"scl": "A5_SCL",
		"temp": "D4",
		"servo": "D9",
		"trig": "D7",
		"echo": "D8",
		"joy_x": "A0",
		"joy_y": "A1",
		"joy_sw": "D2",
		"strip": "D6",
		"light": "A0",
		"motion": "D2",
		"alarm": "D7",
		"seg_a": "D5",
		"seg_b": "D6",
		"seg_c": "D7",
		"seg_d": "D8",
		"seg_e": "D9",
		"seg_f": "D10",
		"seg_g": "D11",
	},
	"arduino_uno": {
		"builtin_led": "D13",
		"led": "D3",
		"button": "D2",
		"pot": "A0",
		"dimmer_led": "D3",
		"sda": "A4",
		"scl": "A5",
		"temp": "D4",
		"servo": "D9",
		"trig": "D7",
		"echo": "D8",
		"joy_x": "A0",
		"joy_y": "A1",
		"joy_sw": "D2",
		"strip": "D6",
		"light": "A0",
		"motion": "D2",
		"alarm": "D7",
		"seg_a": "D5",
		"seg_b": "D6",
		"seg_c": "D7",
		"seg_d": "D8",
		"seg_e": "D9",
		"seg_f": "D10",
		"seg_g": "D11",
	},
}

## Boards whose on-board LED sits between 3V3 and the pin, so it is lit while the pin is LOW.
const ACTIVE_LOW_LED_BOARDS: PackedStringArray = ["esp32_c3_supermini", "stm32_bluepill"]

## For every board that has no text of its own.
const DEFAULT_TEXT: Dictionary = {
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
const int POT_PIN = {pot};  // {pot_id}: wiper, outer pins to {supply_id} and GND
const int LED_PIN = {dimmer_led};  // {dimmer_led_id}: LED anode through 220 ohm, cathode to GND
const int ADC_MAX = {adc_max};  // analogRead() returns 0 to {adc_max}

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
// SSD1306 128 x 64 over I2C: VCC to {supply_id}, GND to GND,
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
// DS18B20: VCC to {supply_id}, GND to GND, DQ to {temp_id}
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
// HC-SR04: VCC to 5V, GND to GND, TRIG to {trig_id}, ECHO to {echo_id}{echo_note}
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

const JOYSTICK_GAME_CODE: String = """// Joystick + OLED Game - {board}
// KY-023: VCC to {supply_id}, GND to GND, VRX to {joy_x_id}, VRY to {joy_y_id}, SW to {joy_sw_id}
// SSD1306 128 x 64: VCC to {supply_id}, GND to GND, SDA to {sda_id}, SCL to {scl_id}
// Tilt the stick to collect the crosses, and keep away from the ball. Press it to start over.
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>

const int STICK_X_PIN = {joy_x};  // {joy_x_id}
const int STICK_Y_PIN = {joy_y};  // {joy_y_id}
const int STICK_SW_PIN = {joy_sw};  // {joy_sw_id}
const int ADC_MAX = {adc_max};  // analogRead() returns 0 to {adc_max}
const int TOP_Y = 11;  // the score is above this line

Adafruit_SSD1306 display(128, 64, &Wire, -1);

float x = 64;
float y = 40;
int targetX = 100;
int targetY = 28;
float ballX = 10;
float ballY = 20;
float ballStepX = 1.6;
float ballStepY = 1.1;
int score = 0;
bool isOver = false;

// -1.0 to 1.0, and 0 around the middle
float readAxis(int pin) {
  float tilt = analogRead(pin) * 2.0 / ADC_MAX - 1.0;
  if (abs(tilt) < 0.1) return 0;
  return tilt;
}

void restart() {
  x = 64;
  y = 40;
  ballX = 10;
  ballY = 20;
  score = 0;
  isOver = false;
}

void play() {
  x = constrain(x + readAxis(STICK_X_PIN) * 4, 3, 124);
  y = constrain(y + readAxis(STICK_Y_PIN) * 4, TOP_Y + 4, 60);
  if (abs(x - targetX) < 7 && abs(y - targetY) < 7) {
    score++;
    targetX = random(8, 120);
    targetY = random(TOP_Y + 8, 56);
  }
  if (score == 0) return;  // the ball waits for the first point
  ballX += ballStepX;
  ballY += ballStepY;
  if (ballX < 4 || ballX > 123) ballStepX = -ballStepX;
  if (ballY < TOP_Y + 4 || ballY > 60) ballStepY = -ballStepY;
  if (abs(x - ballX) < 6 && abs(y - ballY) < 6) isOver = true;
}

void draw() {
  display.clearDisplay();
  display.setCursor(0, 0);
  display.print(F("SCORE "));
  display.print(score);
  display.drawLine(0, TOP_Y - 2, 127, TOP_Y - 2, SSD1306_WHITE);
  if (isOver) {
    display.setCursor(37, 24);
    display.print(F("GAME OVER"));
    display.setCursor(19, 40);
    display.print(F("press the stick"));
  } else {
    display.drawLine(targetX - 3, targetY, targetX + 3, targetY, SSD1306_WHITE);
    display.drawLine(targetX, targetY - 3, targetX, targetY + 3, SSD1306_WHITE);
    display.fillCircle(int(ballX), int(ballY), 3, SSD1306_WHITE);
    display.fillRect(int(x) - 3, int(y) - 3, 7, 7, SSD1306_WHITE);
  }
  display.display();
}

void setup() {
  pinMode(STICK_SW_PIN, INPUT_PULLUP);
  display.begin(SSD1306_SWITCHCAPVCC, 0x3C);
  display.setTextSize(1);
  display.setTextColor(SSD1306_WHITE);
}

void loop() {
  if (digitalRead(STICK_SW_PIN) == LOW) restart();
  if (!isOver) play();
  draw();
  delay(40);
}
"""

const STRIP_RAINBOW_CODE: String = """// WS2812B Rainbow - {board}
// WS2812B strip: VCC to {supply_id}, GND to GND, DIN to {strip_id}
#include <Adafruit_NeoPixel.h>

const int STRIP_PIN = {strip};  // {strip_id}
const int LEDS = 8;
const int BRIGHTNESS = 60;  // of 255: a full white LED takes 60 mA

Adafruit_NeoPixel strip(LEDS, STRIP_PIN, NEO_GRB + NEO_KHZ800);
int hue = 0;

void setup() {
  Serial.begin(115200);
  strip.begin();
  strip.setBrightness(BRIGHTNESS);
  strip.show();
  Serial.println("Rainbow ready");
}

void loop() {
  // The color wheel has 65536 steps, and the strip shows one turn of it
  for (int i = 0; i < LEDS; i++) {
    strip.setPixelColor(i, strip.ColorHSV(hue * 256L + i * 65536L / LEDS));
  }
  strip.show();
  hue = (hue + 1) % 256;
  delay(20);
}
"""

const NIGHT_ALARM_CODE: String = """// LDR + PIR Alarm - {board}
// Photoresistor: {supply_id} to {light_id}, 10 kOhm from {light_id} to GND. The darker, the lower it reads
// HC-SR501: VCC to 5V, GND to GND, OUT to {motion_id}
// Alarm: LED through 220 ohm or a buzzer from {alarm_id} to GND
const int LIGHT_PIN = {light};  // {light_id}
const int MOTION_PIN = {motion};  // {motion_id}
const int ALARM_PIN = {alarm};  // {alarm_id}
const int ADC_MAX = {adc_max};  // analogRead() returns 0 to {adc_max}
const int DARK_BELOW = ADC_MAX / 5;

bool wasAlarm = false;

void setup() {
  Serial.begin(115200);
  pinMode(MOTION_PIN, INPUT);
  pinMode(ALARM_PIN, OUTPUT);
  Serial.println("Alarm ready");
}

void loop() {
  bool isDark = analogRead(LIGHT_PIN) < DARK_BELOW;
  bool isAlarm = isDark && digitalRead(MOTION_PIN) == HIGH;
  digitalWrite(ALARM_PIN, isAlarm);
  if (isAlarm != wasAlarm) {
    if (isAlarm) Serial.println("ALERT: motion in the dark");
    else Serial.println("All quiet");
    wasAlarm = isAlarm;
  }
  delay(50);
}
"""

const DIGIT_COUNTER_CODE: String = """// 7-Segment Counter - {board}
// Common cathode display: COM to GND, and each segment through 220 ohm:
// A to {seg_a_id}, B to {seg_b_id}, C to {seg_c_id}, D to {seg_d_id}, E to {seg_e_id}, F to {seg_f_id}, G to {seg_g_id}
const int SEGMENT_PINS[] = {{seg_a}, {seg_b}, {seg_c}, {seg_d}, {seg_e}, {seg_f}, {seg_g}};
// One bit for each segment, A is the lowest
const byte DIGITS[] = {0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F};

int digit = 0;

void showDigit(int number) {
  for (int i = 0; i < 7; i++) {
    digitalWrite(SEGMENT_PINS[i], (DIGITS[number] >> i) & 1);
  }
}

void setup() {
  Serial.begin(115200);
  for (int i = 0; i < 7; i++) pinMode(SEGMENT_PINS[i], OUTPUT);
}

void loop() {
  showDigit(digit);
  Serial.println(digit);
  digit = (digit + 1) % 10;
  delay(1000);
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
	"joystick_game": JOYSTICK_GAME_CODE,
	"strip_rainbow": STRIP_RAINBOW_CODE,
	"night_alarm": NIGHT_ALARM_CODE,
	"digit_counter": DIGIT_COUNTER_CODE,
}


static func has_board(component_id: String) -> bool:
	return BOARD_PINS.has(component_id)


## Returns the preset's sketch for a board, or "" when the board or preset is unknown.
static func get_code(preset_id: String, board: ComponentData) -> String:
	if board == null or not has_board(board.id) or not PRESET_CODE.has(preset_id):
		return ""
	var values: Dictionary = (
		STM32_TEXT if board.id.begins_with("stm32") else DEFAULT_TEXT
	).duplicate()
	values["board"] = board.name
	values["adc_max"] = board.get_adc_max()
	# analogRead() only covers its whole range when the parts run at the logic level
	values["supply_id"] = "5V" if is_equal_approx(board.get_logic_v(), 5.0) else "3V3"
	if ACTIVE_LOW_LED_BOARDS.has(board.id):
		values["builtin_led_note"] = "It lights up while the pin is LOW."
	var pins: Dictionary = BOARD_PINS[board.id]
	for role: String in pins:
		values[role] = get_arduino_pin(pins[role])
		values[role + "_id"] = pins[role]
	# The HC-SR04 runs on 5 V, so its ECHO is too much for a 3.3 V pin
	values["echo_note"] = "" if is_equal_approx(board.get_logic_v(), 5.0) else (
		"\n// ECHO sends 5 V: 1 kOhm in line to %s, 2 kOhm from that pin to GND" % pins["echo"]
	)
	return String(PRESET_CODE[preset_id]).format(values)


## How a sketch writes a header pin: "GPIO21_SDA" is 21, "PA0_ADC" is PA0, "D13" is 13 and "A4_SDA" is A4.
## "" for other pins.
static func get_arduino_pin(pin_id: String) -> String:
	var regex := RegEx.create_from_string("GPIO(?<pin>\\d+)|^(?<pin>P[A-C]\\d+)|^D(?<pin>\\d+)$|^(?<pin>A\\d+)")
	var found: RegExMatch = regex.search(pin_id)
	return found.get_string("pin") if found != null else ""
