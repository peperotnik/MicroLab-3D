class_name FirmwarePresets
extends RefCounted
## Arduino starter sketches, filled in with pins that exist on the header of the chosen board.
## They only use what McuRuntime can run.

const PRESET_IDS: PackedStringArray = [
	"blink", "button_led", "pot_dimmer", "oled_hello", "temp_monitor", "servo_sweep",
	"ultrasonic_alert", "joystick_game", "strip_rainbow", "night_alarm", "digit_counter",
	"matrix_icon", "tm1637_clock", "ring_spinner", "lcd_status", "tft_dashboard",
	"rotary_encoder", "keypad_pin", "dht22_climate", "mpu6050_tilt",
	"l298n_motor_control", "stepper_sweep",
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
	"matrix_icon": "8×8 Matrix Icon",
	"tm1637_clock": "TM1637 4-Digit Clock",
	"ring_spinner": "WS2812B 12-LED Ring Spinner",
	"lcd_status": "16×2 LCD Status",
	"tft_dashboard": "1.8\" TFT Dashboard",
	"rotary_encoder": "Rotary Encoder Counter",
	"keypad_pin": "4×4 Keypad PIN Reader",
	"dht22_climate": "DHT22 Climate Monitor",
	"mpu6050_tilt": "MPU6050 Tilt & Gyro Monitor",
	"l298n_motor_control": "L298N DC Motor Control",
	"stepper_sweep": "28BYJ-48 Stepper Sweep",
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
		"matrix_din": "GPIO11_MOSI",
		"matrix_clk": "GPIO12_SCK",
		"matrix_cs": "GPIO10_CS",
		"tm_clk": "GPIO4",
		"tm_dio": "GPIO5",
		"ring": "GPIO5",
		"tft_cs": "GPIO10_CS",
		"tft_dc": "GPIO4",
		"tft_rst": "GPIO5",
		"enc_clk": "GPIO4",
		"enc_dt": "GPIO5",
		"enc_sw": "GPIO6",
		"kp_r1": "GPIO4",
		"kp_r2": "GPIO5",
		"kp_r3": "GPIO6",
		"kp_r4": "GPIO7",
		"kp_c1": "GPIO15",
		"kp_c2": "GPIO16",
		"kp_c3": "GPIO17",
		"kp_c4": "GPIO18",
		"dht_data": "GPIO5",
		"mot_ena": "GPIO4",
		"mot_in1": "GPIO5",
		"mot_in2": "GPIO6",
		"stp_in1": "GPIO4",
		"stp_in2": "GPIO5",
		"stp_in3": "GPIO6",
		"stp_in4": "GPIO7",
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
		"matrix_din": "GPIO23_MOSI",
		"matrix_clk": "GPIO18_SCK",
		"matrix_cs": "GPIO5_CS",
		"tm_clk": "GPIO25",
		"tm_dio": "GPIO26",
		"ring": "GPIO13_MOSI",
		"tft_cs": "GPIO5_CS",
		"tft_dc": "GPIO25",
		"tft_rst": "GPIO26",
		"enc_clk": "GPIO25",
		"enc_dt": "GPIO26",
		"enc_sw": "GPIO27",
		"kp_r1": "GPIO13_MOSI",
		"kp_r2": "GPIO14_SCK",
		"kp_r3": "GPIO27",
		"kp_r4": "GPIO26",
		"kp_c1": "GPIO25",
		"kp_c2": "GPIO33",
		"kp_c3": "GPIO32",
		"kp_c4": "GPIO4",
		"dht_data": "GPIO27",
		"mot_ena": "GPIO25",
		"mot_in1": "GPIO26",
		"mot_in2": "GPIO27",
		"stp_in1": "GPIO13_MOSI",
		"stp_in2": "GPIO14_SCK",
		"stp_in3": "GPIO27",
		"stp_in4": "GPIO26",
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
		"matrix_din": "GPIO6_MOSI",
		"matrix_clk": "GPIO4_SCK",
		"matrix_cs": "GPIO7_CS",
		"tm_clk": "GPIO4_SCK",
		"tm_dio": "GPIO5_MISO",
		"ring": "GPIO10",
		"tft_cs": "GPIO7_CS",
		"tft_dc": "GPIO3_ADC",
		"tft_rst": "GPIO10",
		"enc_clk": "GPIO3_ADC",
		"enc_dt": "GPIO4_SCK",
		"enc_sw": "GPIO5_MISO",
		"kp_r1": "GPIO0_ADC",
		"kp_r2": "GPIO1_ADC",
		"kp_r3": "GPIO2_ADC",
		"kp_r4": "GPIO3_ADC",
		"kp_c1": "GPIO4_SCK",
		"kp_c2": "GPIO5_MISO",
		"kp_c3": "GPIO6_MOSI",
		"kp_c4": "GPIO7_CS",
		"dht_data": "GPIO4_SCK",
		"mot_ena": "GPIO10",
		"mot_in1": "GPIO4_SCK",
		"mot_in2": "GPIO5_MISO",
		"stp_in1": "GPIO4_SCK",
		"stp_in2": "GPIO5_MISO",
		"stp_in3": "GPIO6_MOSI",
		"stp_in4": "GPIO7_CS",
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
		"matrix_din": "PA7_MOSI",
		"matrix_clk": "PA5_SCK",
		"matrix_cs": "PA4_NSS",
		"tm_clk": "PB12",
		"tm_dio": "PB13",
		"ring": "PA8",
		"tft_cs": "PA4_NSS",
		"tft_dc": "PB0",
		"tft_rst": "PB12",
		"enc_clk": "PB12",
		"enc_dt": "PB13",
		"enc_sw": "PB14",
		"kp_r1": "PA2",
		"kp_r2": "PA3",
		"kp_r3": "PA4_NSS",
		"kp_r4": "PA5_SCK",
		"kp_c1": "PA6_MISO",
		"kp_c2": "PA7_MOSI",
		"kp_c3": "PB0",
		"kp_c4": "PB1",
		"dht_data": "PB12",
		"mot_ena": "PB9",
		"mot_in1": "PB8",
		"mot_in2": "PB12",
		"stp_in1": "PB12",
		"stp_in2": "PB13",
		"stp_in3": "PB14",
		"stp_in4": "PB15",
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
		"matrix_din": "D11",
		"matrix_clk": "D13",
		"matrix_cs": "D10",
		"tm_clk": "D2",
		"tm_dio": "D3",
		"ring": "D6",
		"tft_cs": "D10",
		"tft_dc": "D9",
		"tft_rst": "D8",
		"enc_clk": "D2",
		"enc_dt": "D3",
		"enc_sw": "D4",
		"kp_r1": "D9",
		"kp_r2": "D8",
		"kp_r3": "D7",
		"kp_r4": "D6",
		"kp_c1": "D5",
		"kp_c2": "D4",
		"kp_c3": "D3",
		"kp_c4": "D2",
		"dht_data": "D4",
		"mot_ena": "D5",
		"mot_in1": "D6",
		"mot_in2": "D7",
		"stp_in1": "D8",
		"stp_in2": "D9",
		"stp_in3": "D10",
		"stp_in4": "D11",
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
		"matrix_din": "D11",
		"matrix_clk": "D13",
		"matrix_cs": "D10",
		"tm_clk": "D2",
		"tm_dio": "D3",
		"ring": "D6",
		"tft_cs": "D10",
		"tft_dc": "D9",
		"tft_rst": "D8",
		"enc_clk": "D2",
		"enc_dt": "D3",
		"enc_sw": "D4",
		"kp_r1": "D9",
		"kp_r2": "D8",
		"kp_r3": "D7",
		"kp_r4": "D6",
		"kp_c1": "D5",
		"kp_c2": "D4",
		"kp_c3": "D3",
		"kp_c4": "D2",
		"dht_data": "D4",
		"mot_ena": "D5",
		"mot_in1": "D6",
		"mot_in2": "D7",
		"stp_in1": "D8",
		"stp_in2": "D9",
		"stp_in3": "D10",
		"stp_in4": "D11",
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

const MATRIX_ICON_CODE: String = """// 8x8 Matrix Icon - {board}
// MAX7219 8x8 LED Matrix: VCC to 5V, GND to GND,
// DIN to {matrix_din_id}, CLK to {matrix_clk_id}, CS to {matrix_cs_id}
#include <LedControl.h>

const int DIN_PIN = {matrix_din};  // {matrix_din_id}
const int CLK_PIN = {matrix_clk};  // {matrix_clk_id}
const int CS_PIN = {matrix_cs};  // {matrix_cs_id}

LedControl lc(DIN_PIN, CLK_PIN, CS_PIN, 1);

const byte HEART[8] = {
  0x00, 0x66, 0xFF, 0xFF, 0xFF, 0x7E, 0x3C, 0x18
};
const byte SMILE[8] = {
  0x3C, 0x42, 0xA5, 0x81, 0xA5, 0x99, 0x42, 0x3C
};

bool showHeart = true;

void drawSprite(const byte sprite[8]) {
  for (int row = 0; row < 8; row++) {
    lc.setRow(0, row, sprite[row]);
  }
}

void setup() {
  Serial.begin(115200);
  lc.shutdown(0, false);
  lc.setIntensity(0, 8);
  lc.clearDisplay(0);
  Serial.println("8x8 Matrix ready");
}

void loop() {
  if (showHeart) {
    drawSprite(HEART);
  } else {
    drawSprite(SMILE);
  }
  showHeart = !showHeart;
  delay(800);
}
"""

const TM1637_CLOCK_CODE: String = """// TM1637 4-Digit Clock - {board}
// TM1637 4-Digit Display: VCC to {supply_id}, GND to GND,
// CLK to {tm_clk_id}, DIO to {tm_dio_id} (2-wire serial, not I2C)
#include <TM1637Display.h>

const int CLK_PIN = {tm_clk};  // {tm_clk_id}
const int DIO_PIN = {tm_dio};  // {tm_dio_id}

TM1637Display display(CLK_PIN, DIO_PIN);

int minutes = 12;
int seconds = 0;
bool colonOn = true;

void setup() {
  Serial.begin(115200);
  display.setBrightness(5, true);
  display.clear();
  Serial.println("TM1637 ready");
}

void loop() {
  int value = minutes * 100 + seconds;
  int dots = 0;
  if (colonOn) {
    dots = 0x40;
  }
  display.showNumberDecEx(value, dots, true);
  colonOn = !colonOn;
  if (colonOn) {
    seconds = (seconds + 1) % 60;
    if (seconds == 0) {
      minutes = (minutes + 1) % 24;
    }
  }
  delay(500);
}
"""

const RING_SPINNER_CODE: String = """// WS2812B 12-LED Ring Spinner - {board}
// WS2812B 12-LED Ring: VCC to 5V, GND to GND, DIN to {ring_id}
// Optional cascade: wire DOUT to the next ring or strip DIN (share GND)
#include <Adafruit_NeoPixel.h>

const int RING_PIN = {ring};  // {ring_id}
const int LEDS = 12;
const int BRIGHTNESS = 80;  // of 255: 12 full-white LEDs draw 720 mA

Adafruit_NeoPixel ring(LEDS, RING_PIN, NEO_GRB + NEO_KHZ800);
int head = 0;
int hue = 0;

void setup() {
  Serial.begin(115200);
  ring.begin();
  ring.setBrightness(BRIGHTNESS);
  ring.show();
  Serial.println("WS2812B Ring ready");
}

void loop() {
  ring.clear();
  for (int trail = 0; trail < 4; trail++) {
    int idx = (head - trail + LEDS) % LEDS;
    int val = 255 - trail * 60;
    ring.setPixelColor(idx, ring.ColorHSV((hue + idx * 16) * 256L, 255, val));
  }
  ring.show();
  head = (head + 1) % LEDS;
  hue = (hue + 6) % 256;
  delay(60);
}
"""

const LCD_STATUS_CODE: String = """// 16x2 LCD Status - {board}
// 16x2 Character LCD (I2C): VCC to 5V, GND to GND,
// SDA to {sda_id}, SCL to {scl_id} (default address 0x27)
#include <Wire.h>
#include <LiquidCrystal_I2C.h>

LiquidCrystal_I2C lcd(0x27, 16, 2);

byte HEART_ICON[8] = {
  0b00000,
  0b01010,
  0b11111,
  0b11111,
  0b01110,
  0b00100,
  0b00000,
  0b00000
};

int ticks = 0;

void setup() {
  Serial.begin(115200);
  lcd.init();
  lcd.backlight();
  lcd.createChar(0, HEART_ICON);
  lcd.setCursor(0, 0);
  lcd.print("MicroLab 3D ");
  lcd.write(0);
  Serial.println("LCD 16x2 ready");
}

void loop() {
  lcd.setCursor(0, 1);
  lcd.print("Uptime: ");
  lcd.print(ticks);
  lcd.print("s   ");
  ticks++;
  delay(1000);
}
"""

const TFT_DASHBOARD_CODE: String = """// 1.8" TFT Dashboard - {board}
// 1.8" Color SPI TFT (160x128): VCC to {supply_id}, GND to GND,
// SCK to {matrix_clk_id}, MOSI to {matrix_din_id},
// CS to {tft_cs_id}, DC to {tft_dc_id}, RST to {tft_rst_id}
#include <SPI.h>
#include <Adafruit_GFX.h>
#include <Adafruit_ST7735.h>

const int TFT_CS_PIN = {tft_cs};  // {tft_cs_id}
const int TFT_DC_PIN = {tft_dc};  // {tft_dc_id}
const int TFT_RST_PIN = {tft_rst};  // {tft_rst_id}

Adafruit_ST7735 tft(TFT_CS_PIN, TFT_DC_PIN, TFT_RST_PIN);

int level = 20;

void drawGauge(int pct) {
  int barW = map(pct, 0, 100, 0, 132);
  tft.fillRect(14, 72, 132, 18, ST77XX_BLACK);
  tft.fillRect(14, 72, barW, 18, ST77XX_GREEN);
  tft.drawRect(12, 70, 136, 22, ST77XX_WHITE);
  tft.setCursor(14, 98);
  tft.setTextColor(ST77XX_YELLOW, ST77XX_BLACK);
  tft.setTextSize(1);
  tft.print("LOAD: ");
  tft.print(pct);
  tft.print("%   ");
}

void setup() {
  Serial.begin(115200);
  tft.initR(INITR_BLACKTAB);
  tft.setRotation(1);
  tft.fillScreen(ST77XX_BLACK);
  tft.fillRect(0, 0, 160, 22, ST77XX_BLUE);
  tft.setCursor(8, 7);
  tft.setTextColor(ST77XX_WHITE);
  tft.setTextSize(1);
  tft.print("MICROLAB TELEMETRY");
  tft.drawFastHLine(0, 23, 160, ST77XX_CYAN);
  tft.fillCircle(28, 46, 12, ST77XX_RED);
  tft.fillTriangle(64, 58, 78, 34, 92, 58, ST77XX_ORANGE);
  tft.setCursor(104, 42);
  tft.setTextColor(ST77XX_CYAN);
  tft.print("SPI OK");
  Serial.println("TFT ready");
}

void loop() {
  drawGauge(level);
  level = (level + 15) % 105;
  delay(400);
}
"""

const ROTARY_ENCODER_CODE: String = """// Rotary Encoder Counter - {board}
// KY-040: VCC to {supply_id}, GND to GND,
// CLK to {enc_clk_id}, DT to {enc_dt_id}, SW to {enc_sw_id}
const int CLK_PIN = {enc_clk};  // {enc_clk_id} (interrupt)
const int DT_PIN = {enc_dt};  // {enc_dt_id}
const int SW_PIN = {enc_sw};  // {enc_sw_id}

volatile int counter = 0;
int lastReported = 0;
bool wasPressed = false;

void onTurn() {
  counter += (digitalRead(DT_PIN) == HIGH) ? 1 : -1;
}

void setup() {
  Serial.begin(115200);
  pinMode(CLK_PIN, INPUT);
  pinMode(DT_PIN, INPUT);
  pinMode(SW_PIN, INPUT_PULLUP);
  attachInterrupt(digitalPinToInterrupt(CLK_PIN), onTurn, FALLING);
  Serial.println("Encoder ready: 0");
}

void loop() {
  if (counter != lastReported) {
    lastReported = counter;
    Serial.println("Count: " + String(lastReported));
  }
  bool pressed = (digitalRead(SW_PIN) == LOW);
  if (pressed && !wasPressed) {
    counter = 0;
    lastReported = 0;
    Serial.println("Reset: 0");
  }
  wasPressed = pressed;
  delay(10);
}
"""

const KEYPAD_PIN_CODE: String = """// 4x4 Keypad PIN Reader - {board}
// 4x4 Keypad: R1..R4 to {kp_r1_id}, {kp_r2_id}, {kp_r3_id}, {kp_r4_id};
// C1..C4 to {kp_c1_id}, {kp_c2_id}, {kp_c3_id}, {kp_c4_id}
#include <Keypad.h>

const byte ROWS = 4;
const byte COLS = 4;
char keys[ROWS][COLS] = {
  {'1', '2', '3', 'A'},
  {'4', '5', '6', 'B'},
  {'7', '8', '9', 'C'},
  {'*', '0', '#', 'D'}
};
{kp_pin_type} rowPins[ROWS] = {{kp_r1}, {kp_r2}, {kp_r3}, {kp_r4}};
{kp_pin_type} colPins[COLS] = {{kp_c1}, {kp_c2}, {kp_c3}, {kp_c4}};

Keypad keypad = Keypad(makeKeymap(keys), rowPins, colPins, ROWS, COLS);
const String SECRET_PIN = "1234";
String entered = "";

void setup() {
  Serial.begin(115200);
  Serial.println("Enter 4-digit PIN (# submit, * clear):");
}

void loop() {
  char key = keypad.getKey();
  if (key != NO_KEY) {
    if (key == '*') {
      entered = "";
      Serial.println("Cleared");
    } else if (key == '#') {
      entered.trim();
      bool ok = entered.equals(SECRET_PIN);
      Serial.println(ok ? "ACCESS GRANTED" : "ACCESS DENIED");
      entered = "";
    } else if (entered.length() < 4) {
      entered += key;
      Serial.println("PIN: " + entered);
    }
  }
  delay(10);
}
"""

const DHT22_CLIMATE_CODE: String = """// DHT22 Climate Monitor - {board}
// DHT22: VCC to {supply_id}, GND to GND, DATA to {dht_data_id}
#include <DHT.h>

const int DHT_PIN = {dht_data};  // {dht_data_id}
DHT dht(DHT_PIN, DHT22);

void setup() {
  Serial.begin(115200);
  dht.begin();
  Serial.println("DHT22 Climate Monitor ready");
}

void loop() {
  float h = dht.readHumidity();
  float t = dht.readTemperature();
  if (isnan(h) || isnan(t)) {
    Serial.println("DHT22 read failed (check VCC, GND, DATA)");
  } else {
    float hi = dht.computeHeatIndex(t, h, false);
    String comfort = (t > 28.0) ? "WARM" : (t < 16.0) ? "COOL" : "COMFY";
    Serial.println(
      "T: " + String(t, 1) + " C | H: " + String(h, 1)
      + " % | HI: " + String(hi, 1) + " C (" + comfort + ")"
    );
  }
  delay(1000);
}
"""

const MPU6050_TILT_CODE: String = """// MPU6050 Tilt & Gyro Monitor - {board}
// GY-521 MPU6050: VCC to {supply_id}, GND to GND,
// SDA to {sda_id}, SCL to {scl_id} (default address 0x68)
#include <Wire.h>
#include <MPU6050.h>

MPU6050 mpu;
int16_t ax = 0;
int16_t ay = 0;
int16_t az = 0;
int16_t gx = 0;
int16_t gy = 0;
int16_t gz = 0;

void setup() {
  Serial.begin(115200);
  Wire.begin();
  mpu.initialize();
  Serial.println(mpu.testConnection() ? "MPU6050 connected" : "MPU6050 not found");
}

void loop() {
  if (mpu.testConnection()) {
    mpu.getMotion6(&ax, &ay, &az, &gx, &gy, &gz);
    float tempC = mpu.getTemperature() / 340.0 + 36.53;
    Serial.println(
      "A(" + String(ax) + "," + String(ay) + "," + String(az) + ") "
      + "G(" + String(gx) + "," + String(gy) + "," + String(gz) + ") "
      + "T:" + String(tempC, 1) + "C"
    );
  } else {
    Serial.println("Waiting for MPU6050...");
  }
  delay(250);
}
"""

const L298N_MOTOR_CONTROL_CODE: String = """// L298N DC Motor Control - {board}
// L298N Driver: VMS to 6-12V supply, 5V to 5V logic, GND to shared GND,
// ENA (PWM) to {mot_ena_id}, IN1 to {mot_in1_id}, IN2 to {mot_in2_id},
// DC Motor across OUT1 and OUT2
const int ENA_PIN = {mot_ena};  // {mot_ena_id} (hardware PWM)
const int IN1_PIN = {mot_in1};  // {mot_in1_id}
const int IN2_PIN = {mot_in2};  // {mot_in2_id}

void setup() {
  Serial.begin(115200);
  pinMode(ENA_PIN, OUTPUT);
  pinMode(IN1_PIN, OUTPUT);
  pinMode(IN2_PIN, OUTPUT);
  analogWrite(ENA_PIN, 0);
  Serial.println("L298N DC Motor Control ready");
}

void loop() {
  // Forward PWM ramp
  digitalWrite(IN1_PIN, HIGH);
  digitalWrite(IN2_PIN, LOW);
  Serial.println("FWD ramp");
  for (int pwm = 90; pwm <= 255; pwm += 55) {
    analogWrite(ENA_PIN, pwm);
    Serial.println("FWD PWM: " + String(pwm));
    delay(400);
  }

  // Active brake
  digitalWrite(IN1_PIN, HIGH);
  digitalWrite(IN2_PIN, HIGH);
  analogWrite(ENA_PIN, 255);
  Serial.println("BRAKE");
  delay(500);

  // Reverse PWM ramp
  digitalWrite(IN1_PIN, LOW);
  digitalWrite(IN2_PIN, HIGH);
  Serial.println("REV ramp");
  for (int pwm = 90; pwm <= 255; pwm += 55) {
    analogWrite(ENA_PIN, pwm);
    Serial.println("REV PWM: " + String(pwm));
    delay(400);
  }

  // Coast stop
  digitalWrite(IN1_PIN, LOW);
  digitalWrite(IN2_PIN, LOW);
  analogWrite(ENA_PIN, 0);
  Serial.println("COAST");
  delay(600);
}
"""

const STEPPER_SWEEP_CODE: String = """// 28BYJ-48 Stepper Sweep - {board}
// ULN2003 Driver: VCC to 5V supply, GND to shared GND,
// IN1 to {stp_in1_id}, IN2 to {stp_in2_id}, IN3 to {stp_in3_id}, IN4 to {stp_in4_id}
// 28BYJ-48 Stepper: COIL1..COIL4 to OUT1..OUT4, COM to COM
#include <Stepper.h>

const int STEPS_PER_REV = 2048;
// 28BYJ-48 uses (pin1, pin3, pin2, pin4) coil order for Stepper.h
Stepper myStepper(STEPS_PER_REV, {stp_in1}, {stp_in3}, {stp_in2}, {stp_in4});

void setup() {
  Serial.begin(115200);
  myStepper.setSpeed(12);
  Serial.println("28BYJ-48 Stepper Sweep ready (12 RPM)");
}

void loop() {
  Serial.println("CW +90 deg (+512 steps)");
  myStepper.step(512);
  delay(500);

  Serial.println("CCW -90 deg (-512 steps)");
  myStepper.step(-512);
  delay(500);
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
	"matrix_icon": MATRIX_ICON_CODE,
	"tm1637_clock": TM1637_CLOCK_CODE,
	"ring_spinner": RING_SPINNER_CODE,
	"lcd_status": LCD_STATUS_CODE,
	"tft_dashboard": TFT_DASHBOARD_CODE,
	"rotary_encoder": ROTARY_ENCODER_CODE,
	"keypad_pin": KEYPAD_PIN_CODE,
	"dht22_climate": DHT22_CLIMATE_CODE,
	"mpu6050_tilt": MPU6050_TILT_CODE,
	"l298n_motor_control": L298N_MOTOR_CONTROL_CODE,
	"stepper_sweep": STEPPER_SWEEP_CODE,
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
	values["kp_pin_type"] = "int" if board.id.begins_with("stm32") else "byte"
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
