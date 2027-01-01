<p align="center"><img src="docs/banner.svg" alt="MicroLab 3D"></p>

# MicroLab 3D

A 3D electronics workshop built with Godot 4.8. Place boards and parts on a workbench, wire or solder them, write a C/C++ microcontroller sketch, and watch the circuit run.

**Version 0.9.8** · [Changelog](CHANGELOG.md) · [Architecture](docs/architecture.md) · [Contributing](CONTRIBUTING.md) · [Credits](CREDITS.md)

<p align="center">
  <img src="docs/media/demo_console.gif" width="880" alt="A joystick game on the OLED of a handheld console in a printed case"><br>
  <em>A joystick game running on the OLED inside its printed case, then the case is hidden to show the perfboard and wiring.</em>
</p>

## Features

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/media/shot_bench_psu.jpg" alt="Bench power supply lighting an LED"><br>Bench supply in constant current: set to 5 V and 20 mA, it holds the LED at 2.00 V.</td>
    <td width="50%" valign="top"><img src="docs/media/shot_gadgets_ide.jpg" alt="Uno R3 with code editor and serial monitor"><br>Uno R3 driving a 7-segment digit and a WS2812B strip, with the code editor and serial monitor open.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/media/shot_perfboard_solder.jpg" alt="Solder side of a perfboard next to a 9 V battery"><br>The solder side of a perfboard, with joints and buses, powered by a 9 V battery.</td>
    <td width="50%" valign="top"><img src="docs/media/shot_enclosure_studio.jpg" alt="Robot head case in the Enclosure Studio"><br>The robot head example in the Enclosure Studio, with its list of shapes and .stl export buttons.</td>
  </tr>
</table>

<p align="center">
  <img src="docs/media/demo_scope_fan.gif" width="880" alt="Oscilloscope and temperature slider on the fan thermostat example"><br>
  <em>Fan thermostat example: the DS18B20 temperature is changed in the Inspector while the oscilloscope watches Uno pin D9.</em>
</p>

- **Real scale:** every part, hole and pin is placed in millimeters, on a 2.54 mm grid.
- **A cozy workbench:** paper cards and chunky keycaps, a dock at the bottom for parts and tools, and an Inspector that only shows up when you select something. There is a daylight look and a warm desk lamp.
- **English and Ukrainian:** switch languages live in **Settings** without restarting. The entire interface, diagnostics, all 48 parts (with bilingual search in the Parts drawer), all 20 built-in examples, all 22 firmware presets, and the `F1` controls guide are localized and set in Fira Sans and JetBrains Mono.
- **A main menu that is already at work:** your last project runs on the bench behind it. Press **Continue**, or pick a project by its picture.
- **No Save button to remember:** name your project once, and it saves itself.
- **Room for your code:** drag the code editor taller, or widen the serial monitor. The music has a pause button.
- **48 parts:** a 30 V bench power supply, ESP32-WROOM-32, ESP32-S3, ESP32-C3 SuperMini, STM32 Blue Pill, Uno R3 and Nano V3, 9 V battery, 1.5 V AA holder, 5 V supply, 830-point breadboard, perfboard, OLED, 16×2 I2C character LCD, 1.8" 160×128 color SPI TFT, 8×8 MAX7219 LED matrix, 4-digit TM1637 7-segment clock display, 12-LED WS2812B RGB ring, 8-LED WS2812B strip, 1-digit 7-segment display, KY-040 rotary encoder, 4×4 membrane keypad, DHT22 temperature & humidity sensor, MPU6050 6-axis IMU (GY-521), HC-SR04, DS18B20, thumb joystick, photoresistor, PIR motion sensor, SG90 servo, DC motor with propeller, L298N dual H-bridge motor driver, ULN2003 stepper driver, 28BYJ-48 stepper motor, LEDs, buzzer, resistors, potentiometer, button, toggle switch, electrolytic and ceramic capacitors, 1N4007 diode, 2N2222 transistor, IRLZ44N MOSFET and a 5 V relay.
- **Multi-board buses & live bus decoding:** connect boards and peripherals over real electrical I2C (`Wire.h`, master & slave), SPI (`SPI.h` + software SPI), and board-to-board UART (`Serial`, `Serial1`, `SoftwareSerial.h`) with common-GND enforcement and baud mismatch detection. Open the oscilloscope's **Bus** bar to decode live I2C, SPI, and UART frames alongside the waveforms.
- **Motor drivers & steppers:** drive a DC motor forward, backward, braked or coasting at any PWM speed through the L298N dual H-bridge (with its onboard 5 V regulator, internal flyback diodes and power LED), or turn a 28BYJ-48 stepper by exact steps through the ULN2003 board while its four phase LEDs blink along. `#include <Stepper.h>` moves the stepper without freezing the rest of your sketch, and a stepper on the lid of a printed case gets an opening for its off-center shaft.
- **Gadgets that react:** steer with a thumb joystick, shade a photoresistor or wave at the motion sensor, and let a propeller, a WS2812B strip or a 7-segment digit answer. Starter sketches for a tiny game, a rainbow, a night alarm and a counter run on all six boards.
- **Parts that plug in:** push boards and parts with legs into the breadboard, across its center trench too, or into the perfboard and solder them from below. They move, turn and flip together with their board.
- **Wiring and soldering:** jumper wires between any two pins, with bends where you need them, solder joints and buses on the perfboard, and short circuit warnings while you build.
- **Live simulation:** a real circuit solver that works out every voltage and current, with capacitors that charge and discharge over time, LED brightness, PWM, voltage dividers and a multimeter with two probes. See [below](#the-circuit-solver).
- **A four-channel oscilloscope:** clip CH1–CH4 and REF onto any pin and watch PWM edges, ripple behind an RC filter, servo pulses or the echo of the HC-SR04. Drag cursors to read ΔT and ΔV, or show `CH1 − CH2`. Your probes are saved with the project.
- **A bench power supply you can turn up:** 0–30 V with a current limit from 10 mA to 3 A. Dial in 20 mA and even an LED without a resistor survives; it folds back into constant current and the display tells you so.
- **One tile for your tools:** soldering iron, meter and scope pop out of **Tools** in the dock.
- **Battery power:** stack AA cells in series for 3 V, 4.5 V or more, or switch USB Power off and run the Uno R3 or Nano V3 from 6–12 V on `VIN`, from the 9 V battery or a row of five AA cells.
- **Any resistor value:** from 1 Ω to 10 MΩ, and the color bands change with it.
- **Sketches that run:** a code editor with tabs, starter sketches and a serial monitor you can type into. Arrays (including 2D arrays), `switch`, ternary `?:`, `String` methods (`.length()`, `.charAt()`, `.substring()`, `.indexOf()`, `.trim()`, `.toInt()`, `.toFloat()`, `.equals()`), `isnan()`, bit operators, `#define`, interrupts and `tone()` work, and a mistake is marked in the line where it is.
- **Built-in libraries:** `Wire.h`, `SPI.h`, `SoftwareSerial.h`, `Stepper.h`, `Keypad.h`, `DHT.h`, `MPU6050.h`, `LiquidCrystal_I2C.h`, `Adafruit_GFX.h`, `Adafruit_ST7735.h`, `TFT.h`, `LedControl.h`, `TM1637Display.h`, `Servo.h`, `Adafruit_SSD1306.h`, and `EEPROM.h`, plus addressable WS2812B LED control (with `DOUT` → `DIN` daisy-chaining) and short calls for the OLED, DS18B20, HC-SR04, and SG90.
- **Boards with real limits:** Flash, SRAM and PWM pins are those of the real chips, and the workshop tells you when a 5 V part meets a 3.3 V board. See [below](#supported-boards).
- **Printed enclosures:** design a case around your perfboard, with standoffs, a snap-on lid and openings for ports, displays, buttons and LEDs. Run the circuit inside of it, then export the base, the lid or both as `.stl` files in millimeters.
- **Shape the case by hand:** pull walls and lid with 3D handles, fix displays, buttons and LEDs to any face, choose chamfered or rounded corners, and stamp your own openings and vents.
- **Enclosure Studio:** when a plain box is not enough, build your own case around a see-through copy of your circuit, in a warm dark room of its own. Add boxes, ramps, cylinders, tubes and domes, or use them to cut holes, and hold `Ctrl` while dragging to stretch just one side. Standoffs and openings for your parts are put in for you, and the result is a closed solid, ready for `.stl` export.
- **20 example projects**, ready to run from **Projects**:
  - *ESP32-C3 Robot Eyes*, *PWM Dimmer*, *Perfboard Soldered LED* and *ESP32-C3 Sensor Station*
  - *Nano 9V Breadboard* and *Nano Soldered Perfboard*: a Nano V3 on a 9 V battery
  - *Uno Radar OLED*: a sweeping servo, a live radar on the display, and a beep when something gets close
  - *Uno Serial Interrupt Synth*: melodies on the buzzer, a pause button, and commands from the serial monitor
  - *Perfboard OLED Enclosure Gadget*: a focus timer with an ESP32-C3 in a rounded case, with its display and controls on the lid, ready for `.stl` export
  - *Studio Robo Head*: a robot head made in the Enclosure Studio. It sees you with an ultrasonic sensor, smiles wider the closer you get, and says "Oh!" when you are too close
  - *Mini Console Joystick OLED*: a handheld game in a printed case, flown with a thumb joystick
  - *Smart Fan Thermostat*: the warmer it gets, the faster the propeller turns
  - *Night Motion Alarm*: a relay, a lamp and a siren that only go off when it is dark and something moves
  - *WS2812B 7 Segment Indicator*: six light effects on an LED strip, picked with a button and numbered on a digit
  - *Dual Board UART LCD*: two Nano V3 boards linked over `SoftwareSerial` UART streaming live DS18B20 temperature to a 16×2 I2C LCD and a 4-digit TM1637 display, with saved oscilloscope probes for UART and I2C decoding
  - *Color TFT Matrix Dashboard*: an Uno R3 telemetry dashboard where a thumb joystick steers a 160×128 color SPI TFT, an 8×8 MAX7219 LED matrix, and a 12-LED WS2812B ring with saved SPI scope probes
  - *Keypad Code Lock*: an Uno R3 PIN lock with a 4×4 membrane keypad, 16×2 I2C LCD, SG90 bolt servo, piezo buzzer, and green/red status LEDs (default PIN `1234`, `#` submits, `*` re-locks)
  - *DHT22 Weather Station*: an Uno R3 weather and tilt station combining a DHT22 climate sensor, KY-040 rotary encoder (interrupt page cycling + `°C`/`°F` toggle), MPU6050 6-axis IMU, and 16×2 LCD on a shared I2C bus with saved oscilloscope probes
  - *Motor Speed & Reverse Box*: a Nano V3 in a printed case drives a DC motor with propeller through an L298N from four AA cells, with a power switch, a speed knob, a reverse button and an RGB status LED on the lid
  - *Stepper Turntable Dial*: a Nano V3 in a printed case turns a 28BYJ-48 stepper pointer by ±45° per button press through a ULN2003 driver and shows the live angle on a 16×2 I2C LCD

## Supported boards

| Board | MCU | Clock | Flash | SRAM | EEPROM | Logic | ADC |
|---|---|---|---|---|---|---|---|
| Uno R3 (ATmega328P) | ATmega328P | 16 MHz | 32 KB | 2 KB | 1 KB | 5 V | 10-bit |
| Nano V3 (ATmega328P) | ATmega328P | 16 MHz | 32 KB | 2 KB | 1 KB | 5 V | 10-bit |
| ESP32-WROOM-32 DevKit | ESP32-D0WDQ6 | 240 MHz | 4 MB | 520 KB | 4 KB, emulated | 3.3 V | 12-bit |
| ESP32-S3 DevKitC | ESP32-S3 | 240 MHz | 8 MB | 512 KB | 4 KB, emulated | 3.3 V | 12-bit |
| ESP32-C3 SuperMini | ESP32-C3 | 160 MHz | 4 MB | 400 KB | 4 KB, emulated | 3.3 V | 12-bit |
| STM32 Blue Pill | STM32F103C8T6 | 72 MHz | 64 KB | 20 KB | 1 KB, emulated | 3.3 V | 12-bit |

### What the real parts would say

It is easy to wire a 5 V sensor to an ESP32 first and read the data sheet later. So the workshop reads it for you:

- **Memory:** after compiling you see how full Flash and SRAM are, as a microcontroller IDE would show it. The OLED library alone keeps 1 KB in SRAM, which is half of an Uno or Nano. A sketch that does not fit does not start, and the message says by how much. SRAM follows the types of your variables; Flash is an estimate, because the sketch is not compiled for the real chip here.
- **PWM pins:** on the Uno and Nano, `analogWrite()` only dims on 3, 5, 6, 9, 10 and 11. Other pins turn fully on or off, and the serial monitor tells you once.
- **`EEPROM.h`:** what your sketch writes is still there after a reset, a restart and the next time you open the project. **Clear EEPROM** is in the Inspector.
- **3.3 V, 5 V and 9 V:** while the circuit runs, a yellow note appears when parts do not go together: an SG90 or HC-SR04 on the 3.3 V pin, or the 5 V `ECHO` of an HC-SR04 straight on an ESP32. Add a voltage divider and the note goes away. Push it too far and something burns, see below.

## The circuit solver

Press `P` and the whole bench is solved as one circuit, the way the real one would behave:

- **Batteries are just batteries.** Nothing is ground until you make it so, so cells stack up, a cell the wrong way round takes its voltage away, and the multimeter reads between any two points of the same circuit.
- **Time passes.** Capacitors charge and discharge along the curve, so you can build an RC delay, smooth a PWM pin into a steady voltage, or keep a board alive for a moment.
- **Switching parts.** A 1N4007 only conducts one way, a 2N2222 or IRLZ44N switches a bigger load from a GPIO pin, and the relay clicks over its contacts 8 ms after its coil has enough voltage.
- **Common GND.** A board and a second supply need their `GND` pins joined. If they are not, the load stays off and the workshop says **No common GND**. Two circuits that never touch are fine.
- **Magic smoke.** An LED without a resistor, too much current from one pin, 9 V on a 5 V module, 5 V into an ESP32 input, a resistor over its quarter watt or a capacitor the wrong way round: the part heats up, smokes and burns out. Stop the simulation and it is new again.

What it does not do:

- A relay coil without a flyback diode gets a warning, but the voltage spike itself is not simulated. There are no inductors, and the DC motor is a plain load: no back-EMF, and the same current at rest and at full speed.
- The circuit moves in steps of 1 ms, so anything faster than that is averaged or missed. PWM pins give the right brightness and average voltage; only the oscilloscope draws the individual pulses.
- A board draws no current, so the bench supply does not show what your board takes through `VIN`.
- Heat is a simple model for teaching, not a thermal simulation: it says what would burn and roughly how fast.
- A crowded bench with a capacitor on a PWM pin can run slower than real time. The view stays smooth, the circuit just takes a little longer.

## Run it
Prebuilt releases are built and tested on Windows. Running from source in Godot 4.8 should also work on Linux and macOS (if you hit any OS specific issues, please open an issue).

1. Install [Godot 4.8 stable](https://godotengine.org/download) (standard build).
2. Clone this repository.
3. In Godot's Project Manager, choose **Import**, select `project.godot`, and press `F5`.

From a terminal:

```powershell
& "<path to Godot exe>" --path . --import   # once, after cloning
& "<path to Godot exe>" --path .
```

**First steps:** **Projects** → *ESP32-C3 Robot Eyes*, then press `P`.

### Build the Windows app

Install the export templates in Godot (**Editor → Manage Export Templates**), then:

```powershell
New-Item -ItemType Directory -Force exports
& "<path to Godot console exe>" --headless --path . --export-release "Windows Desktop" exports/MicroLab3D.exe
```

Headless verification covers 29 test suites (34,115 checks); see [CONTRIBUTING.md](CONTRIBUTING.md#tests) for the test commands.

## Controls

| Input | Action |
|---|---|
| Drag on empty space, middle drag, wheel | Turn, pan and zoom the Orbit camera |
| `Tab` | Orbit ⇄ First-Person camera |
| `W` `A` `S` `D`, `Q` / `E`, `Shift` | Move, down / up, faster (First-Person) |
| `1` `2` `3` | Select, Wire and Solder tool |
| `C` | Select ⇄ Wire |
| Left click / drag | Select / move a part, connect a wire, solder a pad or bus |
| Right click | Cancel; with the Solder tool: remove solder (`Shift`: the whole bus) |
| `G` / `R` / `F` | Move / rotate by 90° / flip the perfboard |
| Drag a 3D handle on the enclosure (Select tool) | Move that wall or the lid |
| Drag, `G` or `R` on a part of the lid or a wall | Move it along that face, or rotate it by 90° |
| **Circle**, **Rect** or **Vent** in the enclosure panel, then click a face | Stamp Mode: cut an opening (`Esc` or right click: exit) |
| `Ctrl+S` / `Ctrl+Shift+S` | Save / save as |
| `Ctrl+D` / `Delete` | Duplicate / delete |
| `Ctrl+Z` / `Ctrl+Y` | Undo / redo |
| `X` | Grid snap on / off |
| `P` | Start / stop the simulation |
| `M` | Multimeter |
| `O` | Oscilloscope: then click pins to clip the probes (`Esc` or right click: stop clipping) |
| `K` | Code editor |
| `F1` | Controls reference |
| `Esc` | Cancel, close, or open the pause menu |

In the **Enclosure Studio** (enclosure panel → **Open Enclosure Studio**):

| Input | Action |
|---|---|
| Drag on empty space, middle drag or `Shift` + drag, wheel | Turn, pan and zoom. The camera needs only the mouse, no keys |
| Click a shape, click again | Select it, or the one behind it |
| `G` / `R` / `S`, then drag a handle | Move / rotate / scale the shape (`Shift`: small steps) |
| `Ctrl` + drag a Move handle | Stretch only that side of the shape |
| `Ctrl` + drag a Scale handle | Scale both sides around the middle |
| `Ctrl+D` / `Delete` | Duplicate / delete the shape |
| `Ctrl+Z` / `Ctrl+Y` | Undo / redo, back to the last change on the workbench |
| `Esc` | Take back a drag or typed text, then deselect |

While the simulation runs, click a button to press it or a toggle switch to flip it. A potentiometer turns with left / right click or `Shift` + wheel. The `OUT` button of the bench supply switches its output. Select a sensor, resistor or board to change its temperature or distance, resistance, or USB power in the Inspector.

## Projects

Projects are saved as `.microlab.json` files (on Windows, in `%APPDATA%\Godot\app_userdata\MicroLab 3D\projects\`; on Linux/macOS, in Godot's `user://projects/` directory). **New Workshop** asks for a name, and from then on your project is saved by itself about two seconds after each change, and when you leave. The built-in examples are never overwritten: the first change to one creates your own copy there.

## License

MicroLab 3D is **source-available, not open source**. You may use, change and share it for noncommercial purposes under the [PolyForm Noncommercial License 1.0.0](LICENSE). Commercial use needs permission from the maintainer. Models, fonts and the engine have their own licenses, listed in [CREDITS.md](CREDITS.md).
