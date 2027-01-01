# Changelog

All notable changes to MicroLab 3D. Versions follow [Semantic Versioning](https://semver.org).

## [0.9.8]

Motor Drivers & Steppers: an L298N dual H-bridge, a ULN2003 stepper driver, a 28BYJ-48 stepper motor, `#include <Stepper.h>`, two motorized enclosure examples, and a clean launch straight into the main menu. **48 parts, 20 examples, and 22 firmware presets in all.**

### Added

- **3 new motor components (45 → 48 parts):**
  - **L298N Dual H-Bridge Motor Driver:** two channels with `FWD`, `REV`, `BRAKE`, `COAST` and PWM speed control on `ENA`/`ENB` or the `IN` pins, `4.5–24 V` motor supply on `VMS`, onboard 5 V regulator (logic from `5V` or from `VMS` ≥ 6.5 V), internal flyback diodes (no false flyback warnings on motors and relay coils), a red power LED, and burnout above 2 A per channel or 28 V. Live supply and channel readouts in the Inspector while simulating.
  - **ULN2003 Stepper Driver Board:** four open-collector Darlington channels (`IN1`–`IN4` → `OUT1`–`OUT4`) with the internal `COM` clamp, four red phase LEDs `A`–`D`, a 5-pin stepper header, and burnout above 500 mA per channel.
  - **28BYJ-48 5 V Stepper Motor:** four `50 Ω` coils around `COM`, wave, full-step and half-step drive (`4096` half-steps per turn), stall on invalid coil patterns, a brushed metal can with mounting ears, and an off-center shaft with a pointer arm. Panel-mountable with an opening that follows the `8.0 mm` shaft offset. Live angle, steps, speed and active coils in the Inspector.
- **`#include <Stepper.h>`:** 4-pin and 2-pin constructors, `setSpeed(rpm)`, `step(n)` and `version()`. `step()` waits like the real library but never freezes the workshop: the steps happen at their exact times inside a frame, the stepper turns by exactly the commanded angle, and the oscilloscope sees each pulse. Each stepper takes `28 B` of SRAM.
- **2 new board-aware firmware presets (20 → 22):** *L298N DC Motor Control* and *28BYJ-48 Stepper Sweep* across all six boards.
- **2 new motorized enclosure examples (18 → 20):** *Motor Speed & Reverse Box* (`19_l298n_dc_motor_controller`, Nano V3 on a perfboard in a printed case, L298N from four AA cells through a lid power switch, DC motor with propeller, speed knob, reverse button and RGB status LED) and *Stepper Turntable Dial* (`20_stepper_turntable_dial`, Nano V3 on a perfboard in a printed case, ULN2003 + 28BYJ-48 pointer dial with `+45°` / `-45°` buttons and a 16×2 I2C LCD showing the live angle). Both export watertight `.stl` base, lid and print plate.
- **English & Ukrainian:** all new parts, Inspector readouts, presets and examples are translated into both languages, and the Parts drawer finds them by either name.

### Changed

- **Clean launch:** the default engine boot splash is gone. The app opens on a background in the color of the main menu and goes straight into it, without a logo or a flash.
- **Built-in examples stay untouched while you play:** flipping a toggle switch or turning a potentiometer while simulating a built-in example no longer makes a copy of it or saves anything.

## [0.9.5]

Pro Input & Sensors: rotary encoder, 4×4 membrane keypad, DHT22 climate sensor, MPU6050 6-axis IMU over real I2C, richer C/C++ sketch features (`?:`, `String` methods, `isnan()`), three new hardware-bound libraries, and two showcase examples. **45 parts, 18 examples, and 20 firmware presets in all.**

### Added

- **4 new input & sensor components (41 → 45 parts):**
  - **KY-040 Rotary Encoder:** 20-detent incremental quadrature encoder with built-in `10 kΩ` pull-ups on `CLK`/`DT` and active-low `SW` push button. Turn the knob in 3D (`LMB`/`RMB` or `Shift` + wheel) or via the Inspector while simulating to emit 2-bit Gray-code pulses decoded by polling or `attachInterrupt()`. Breadboard-, perfboard-, and panel-mountable with circular shaft cutout.
  - **4×4 Membrane Keypad:** 16-key passive matrix keypad (`R1`–`R4`, `C1`–`C4`) modeled as a genuine `10 Ω` / `100 MΩ` MNA switch matrix for authentic row/column scanning and multimeter continuity checks. Click individual keys in 3D or in the Inspector while simulating; panel-mountable with rectangular front cutout.
  - **DHT22 Temp & Humidity Sensor:** digital climate sensor (`-40..+80 °C`, `0–100 % RH`, `3.3–5.5 V`) with live Inspector sliders and Cold / Room / Tropical presets, breadboard-, perfboard-, and panel-mountable with vented front grille cutout.
  - **MPU6050 6-Axis IMU (GY-521):** blue breakout board with 5 V-tolerant I2C interface, dynamic `AD0` address selection (`0x68` when LOW/floating, `0x69` when driven HIGH `>= 2.0 V`), authentic register map (`WHO_AM_I`, `PWR_MGMT_1`, `ACCEL_CONFIG`, `GYRO_CONFIG`, 14-byte burst reads `0x3B..0x48`), live Pitch/Roll/Gyro/Level/Shake controls, and oscilloscope I2C bus decoding.
- **Sketch compiler & runtime upgrades (`McuCompiler` / `McuRuntime`):**
  - Right-associative short-circuiting **ternary conditional operator (`?:`)**.
  - **`String` methods:** `.length()`, `.charAt()`, `.substring()`, `.indexOf()`, in-place `.trim()`, `.toInt()`, `.toFloat()`, `.equals()`, plus 2-argument `String(num, decimals)` formatting.
  - **`isnan()` / `NAN`** and const-sized 2D arrays (`char keys[ROWS][COLS]`).
  - **3 new hardware-bound wrapper libraries** with realistic Flash/SRAM accounting: `#include <Keypad.h>`, `#include <DHT.h>`, and `#include <MPU6050.h>` (routed through real `Wire` / `BusManager` I2C).
- **4 new board-aware firmware presets (16 → 20):** *Rotary Encoder Counter*, *4×4 Keypad PIN Reader*, *DHT22 Climate Monitor*, and *MPU6050 Tilt & Gyro Monitor* across all six boards.
- **2 new showcase examples (16 → 18):** *Keypad Code Lock* (`17_keypad_code_lock`, Uno R3 + 4×4 keypad + 16×2 I2C LCD + SG90 bolt servo + piezo buzzer + green/red status LEDs) and *DHT22 Weather Station* (`18_dht22_weather_station`, Uno R3 + DHT22 + KY-040 interrupt encoder + MPU6050 IMU + 16×2 LCD on a shared I2C bus with saved oscilloscope probes).
- **English & Ukrainian:** all new parts, Inspector controls, compiler messages, presets, and examples are fully localized in both languages with bilingual Parts drawer search.

### Changed

- **Lazy-mounted Inspector sections:** specialized component sections (I2C address, motion, transistor, relay, motor, rotary encoder, keypad, DHT22, MPU6050) are created only while a matching part is selected and freed immediately on deselect, keeping the idle Inspector lean (`450 / 500` nodes) with zero leaks.
- **Preset dropdown:** capped height in the Code Editor so all 20 presets scroll cleanly without overlapping the selector bar.

## [0.9.0]

Multi-board I2C, SPI, and UART communication, oscilloscope live bus decoding, five new panel-mountable displays, and two showcase examples. **41 parts, 16 examples, and 16 firmware presets in all.**

### Added

- **Real I2C, SPI, and UART board-to-board buses (`BusManager`):**
  - **I2C (`Wire.h`):** master and slave modes (`begin(addr)`, `onReceive`, `onRequest`, custom pins `Wire.begin(sda, scl)`), ACK/NACK over real wired nets, and common-GND enforcement. I2C bus scanners detect both slave boards and built-in I2C displays (`0x3C` OLED, `0x27`/`0x3F` 16×2 LCD).
  - **SPI (`SPI.h` + software SPI):** hardware master transfers (`transfer`, `transfer16`, `SPISettings`), `MOSI` ↔ `MISO` loopback, active-LOW `CS` gating, and peripheral device hooks.
  - **UART (`Serial`, `Serial1`, `SoftwareSerial.h`):** TX → RX crossover between boards, baud mismatch detection with garbled bytes + non-blocking warning, and common-GND enforcement while keeping the Serial Monitor intact.
- **Oscilloscope Live Bus Decoder (`LiveBusDecoder`):** compact collapsible **Bus** bar in the oscilloscope header supporting `I2C`, `SPI`, and `UART` decoding matched by electrical net root, rendering aligned protocol pills (`S`, `0x27 W ACK`, `TX:0x55 / RX:0x00`, `'H' 0x48`) alongside synthesized bit waveforms without triggering autosave or example copies.
- **5 new panel-mountable display components (36 → 41 parts):**
  - **16×2 Character LCD (I2C):** HD44780 + PCF8574 backpack with Inspector-configurable `0x27` / `0x3F` I2C address, 5×8 dot matrix, 8 custom character slots, `LiquidCrystal_I2C.h`, and dynamic backlight MNA current.
  - **1.8" Color SPI TFT (160×128):** RGB565 ST7735-compatible color display driven via `Adafruit_GFX.h` + `Adafruit_ST7735.h` or `TFT.h` with streamed SPI SRAM (~96 B, runs on 2 KB AVR boards), 3.3–5.5 V supply, 5 V-tolerant logic, `BL` backlight control, and dirty-flagged per-instance texture updates.
  - **8×8 LED Matrix Module (MAX7219):** 64-dot red matrix over 3-wire SPI (`LedControl.h`), intensity control, dynamic MNA current (up to 325 mA), and live SPI bus decoding.
  - **4-Digit 7-Segment Display (TM1637):** 4-digit red clock display with center colon (`TM1637Display.h`) over proprietary 2-wire `CLK`/`DIO` (intentionally invisible to I2C scanners) and dynamic MNA current.
  - **WS2812B 12-LED RGB Ring:** circular 12-LED addressable ring with `DOUT` → `DIN` daisy-chaining to additional rings or strips (up to 64 LEDs) and dynamic MNA current.
- **5 new board-aware firmware presets (11 → 16):** *8×8 Matrix Icon*, *TM1637 4-Digit Clock*, *WS2812B 12-LED Ring Spinner*, *16×2 LCD Status*, and *1.8" TFT Dashboard* across all six boards.
- **2 new showcase examples (14 → 16):** *Dual Board UART LCD* (`15_dual_board_uart_lcd`, two Nano V3 boards streaming live DS18B20 temperature over UART to a 16×2 I2C LCD and TM1637 with saved UART/I2C scope probes) and *Color TFT Matrix Dashboard* (`16_color_tft_matrix_dashboard`, Uno R3 + KY-023 joystick driving a 160×128 color SPI TFT, 8×8 LED matrix, and 12-LED WS2812B ring with saved SPI scope probes).
- **English & Ukrainian:** the new parts, bus decoder, firmware presets and examples are translated into both languages, and the Parts drawer finds them by either name.

## [0.8.5]

The Gadget Pack: six parts that sense, move and light up, four examples that play with them, and four starter sketches. 36 parts and 14 examples in all.

### Added

- **English & Ukrainian localization (`en` / `uk`):** live **Language** selector in **Settings** (`English` / `Українська`, saved in settings and switching the whole app immediately without restarting). Translates all menus, dialogs, Workshop HUD, panels, Enclosure Studio, live simulation/compiler diagnostics, all 36 components (names, descriptions, specs, compatibility notes, and units), all 14 built-in examples (names, descriptions, and badges), and the `F1` Controls & Shortcuts reference.
- **Bilingual parts search:** searching the Parts drawer matches localized Ukrainian names and descriptions as well as canonical English names and component IDs (such as `резистор`, `uno`, or `ws2812b`).
- **KY-023 Thumb Joystick:** two axes and a push button. While the circuit runs, drag the pad in the Inspector and the stick on the bench follows. It springs back when you stop.
- **Photoresistor (LDR GL5528):** from 1 MΩ in the dark to 500 Ω in bright light, with a **Light Level** slider that also works while simulating. The level is saved in the project. Too much power in bright light burns it out.
- **HC-SR501 PIR Motion Sensor:** click its lens while simulating and `OUT` goes to 3.3 V for 3 seconds, or keep something moving with **Hold Motion**. It needs at least 4.5 V.
- All three plug into a breadboard or perfboard and fit into the lid or a wall of an enclosure.
- **DC Motor 3–6 V with Propeller:** its speed follows the voltage, also with PWM through a MOSFET, and swapping its wires turns it the other way. The Inspector shows RPM, direction and current. More than 7.5 V burns it out.
- **WS2812B 8-LED RGB Strip:** drive it from a sketch with `#include <Adafruit_NeoPixel.h>`. It draws more current the brighter it is, and goes dark when the supply cannot keep up.
- **7-Segment Display (1 Digit):** ten legs that fit across the center trench of the breadboard. Give each segment a 220 Ω resistor, or it burns out.
- **In sketches:** `uint16_t`, `int16_t`, `uint32_t` and `int32_t`, with the range of the real types.
- **Four new example projects**, 14 in total: *Mini Console Joystick OLED* (a game in a printed case), *Smart Fan Thermostat*, *Night Motion Alarm* and *WS2812B 7 Segment Indicator*. Play with their joystick, sliders, motion sensor and button while they run; the examples stay as they are.
- **Four new sketch presets** for all six boards: *Joystick + OLED Game*, *WS2812B Rainbow*, *LDR + PIR Alarm* and *7-Segment Counter*.

### Changed

- **UI typography:** switched the interface font to upright static **Fira Sans** weights (`Regular`, `Medium`, `SemiBold`, `Bold`) for crisp Cyrillic and technical glyph rendering (`Ґ Є І Ї Ω µ ° × ·`), paired with **JetBrains Mono** for code and readouts.
- **Controls guide (`F1`):** updated shortcut explanations for `v0.8.5` instruments, Enclosure Studio, panel-mount rotation, and autosave, while keeping physical keyboard keycaps unchanged across languages.
- The list of examples in **Projects** has its own scroll bar.
- Moving the **Temperature** slider while a built-in example runs no longer makes a copy of it.

### Fixed

- The **New Workshop** card in **Projects** was squeezed to a thin bar, with its words unreadable, while there were no saved projects.

### Known limitations

- The DC motor has no back-EMF: it draws the same current at rest and at full speed, and makes no voltage spike.
- Flipping a switch, turning a potentiometer or moving the **Distance** slider in a built-in example still makes a copy of it in your projects.

## [0.8.0]

Lab instruments: a four-channel oscilloscope and an adjustable bench power supply.

### Added

- **Bench Power Supply 30V 3A:** the 30th part. 0–30 V and 0.01–3 A on a floating output, with constant voltage and constant current. Set both in the Inspector, also while the circuit runs, watch volts, amperes and watts on its display, and switch it with the `OUT` button on the front. A bare LED at 20 mA stays alive; turn the limit up and it burns.
- **Four-channel oscilloscope** (`O`): clip CH1 to CH4 and REF onto any pin, breadboard hole or perfboard pad, also while simulating. The window shows the voltages over time, from 100 µs to 1 s per division, with Vmin, Vmax, Vpp, Vavg, frequency, period and duty.
- **Fast signals with exact edges:** PWM at the frequency of the board (490 and 980 Hz on the Uno and Nano, 1 kHz on ESP32 and STM32), `tone()`, servo pulses, and TRIG and ECHO of the HC-SR04. Behind a resistor and a capacitor you see the ripple.
- **Cursors** for time (ΔT, 1/ΔT) and voltage (ΔV) that you can drag, and a **Math** line for `CH1 − CH2`, for example the voltage across a diode.
- **The probes and settings of the oscilloscope are saved in the project.** Looking at a circuit with it is no change: it starts no autosave and makes no copy of an example.
- **Trigger** on a rising or falling edge in the modes Auto, Normal and Single, **Run / Stop**, DC and AC coupling, and an **Auto** button that finds good settings.
- REF makes it differential. Without REF, voltages count from the ground of the circuit.
- The probes follow their part when it is moved, rotated or flipped, and stay clipped when the simulation stops.

### Changed

- **Tools:** the soldering iron, the multimeter and the oscilloscope share one tile in the dock. Point at it or click it to open its menu. The keys `3`, `M` and `O` still work directly.
- **Board names:** *Arduino Uno* is now listed as *Uno R3 (ATmega328P)* and *Arduino Nano* as *Nano V3 (ATmega328P)*. Projects are not affected, and searching `arduino` still finds both.
- `VIN` of an Uno or Nano now warns above 12 V, and well above that the board burns out.

### Known limitations

- A board draws no current, so the display of the bench supply does not count what a board, or a load on its pins, takes through `VIN`.
- Where a period would be less than a few pixels wide, PWM shows as its average voltage: from 20 ms per division at 490 Hz.
- At the ends of its range, the multimeter shows a servo signal about 0.1 V away from the average on the oscilloscope.

## [0.7.0]

A new circuit solver: batteries that stack, capacitors, diodes, transistors and a relay, parts that burn out, and boards and modules that know their data sheets.

### Added

- **2N2222 transistor, IRLZ44N MOSFET and 5V relay:** switch 9 V loads from a GPIO pin. The transistor amplifies 100 times and needs a base resistor, the MOSFET opens fully from 3.3 V, and the relay clicks over from `NC` to `NO` after 8 ms. The Inspector shows their state, current and voltage.
- **Parts can burn out while simulating.** Too much current, power or voltage heats them up: first they smoke, about a second later they turn black and stop working. The message names the limit, such as `71 mA through pin D8, it takes 40 mA at most`. On a board only the pin burns out. Stop repairs everything.
- **No common GND:** a warning when a pin drives a circuit with a supply of its own and nothing joins their grounds. Separate circuits side by side do not cause it.
- **Missing flyback diode:** a warning when a relay coil is switched off without a diode across it.
- **Capacitors:** an electrolytic one (1 µF to 10,000 µF) and a ceramic one (10 pF to 10 µF), with presets in the Inspector. They charge and discharge in real time while simulating, through whatever is wired to them, and the Inspector shows their voltage. Stop empties them.
- **1N4007 diode:** conducts one way with about 0.7 V of drop and blocks the other way.
- **1.5V AA Battery Holder:** the 23rd part. Its two ends belong to no ground, so holders can be stacked: 3 cells give 4.5 V, and 4 to 8 cells start an Arduino Uno or Nano on `VIN`.
- **Hardware specs:** all parts have specs and a fuller description. The parts drawer shows them in one line, such as `16 MHz · 32 KB Flash · 2 KB SRAM · 5V` or `5V · PWM`, and its tooltips say what a part works with and what it does not.
- **Inspector cards:** **Hardware Specs** for boards, with bars for Flash and SRAM, and **Specs & Compatibility** for all other parts, with restrictions on an amber note.
- **Compatibility warnings while simulating:** too much or too little voltage for a module, and 5 V signals on 3.3 V pins. They appear below the top bar, in the Inspector and in the Serial Monitor, clear when the wiring is fixed, and never stop the simulation.
- **Flash and SRAM budgets:** the code editor shows how full the board is, and the Serial Monitor has the summary of the Arduino IDE, with a warning above 75% of the SRAM. The display library takes its real 1,024 bytes.
- **`EEPROM.h`:** `read`, `write`, `update`, `length`, and `begin` / `commit` for ESP32 sketches. The content is kept after a reset, in copies of the board and in the project file. **Clear EEPROM** in the Inspector can be undone.

### Changed

- **Circuits follow time:** `analogRead()`, the multimeter and the pin labels see a capacitor charge, and `analogWrite()` through a resistor and a capacitor becomes a steady voltage. LEDs and buzzers still see the full voltage of each PWM pulse.
- **New circuit solver:** supplies can stand between any two points, add up in a row and have an internal resistance (AA 0.15 Ω, 9 V battery 1 Ω, 5 V supply 0.05 Ω), so their voltage drops a little under load.
- An LED without a resistor, a 9 V battery on a 5 V module or a 5 V signal on an ESP32 pin now ends the part, not only with a warning.
- **Grounds are no longer connected by themselves.** Two circuits share a ground only where a wire joins them. A project that ran without that wire now needs it. All examples have it.
- **Short circuits** between supplies are found by their current, such as a closed ring of cells or a 9 V battery across an AA cell.
- **The multimeter** measures between any two points of one circuit, also without a ground. Between two separate circuits it shows `---` and says why.
- A sketch that needs more Flash or SRAM than its board has no longer starts. This mostly concerns the 2 KB of the Arduino Uno and Nano. Long texts fit again as `F("text")`.
- On the Arduino Uno and Nano, `analogWrite()` only dims on pins 3, 5, 6, 9, 10 and 11. On other pins, values below 128 are LOW and all others HIGH, with one warning per pin.
- An HC-SR04 can now also be read through a voltage divider on `ECHO`.
- The **Ultrasonic Alert** sketch now says to power the HC-SR04 from 5 V, and on 3.3 V boards how to divide `ECHO`.
- **Examples:** *ESP32-C3 Sensor Station* and *Studio Robo Head* now run their HC-SR04 from 5 V, with 1 kΩ and 2 kΩ in front of `ECHO`. All ten examples run without a single warning. Copies you made of them earlier are not changed.

### Known limitations

- Flash is an estimate, because the sketch runs as bytecode. SRAM counts global variables, texts and libraries, but not the stack.
- A relay coil without a flyback diode gets a warning; the voltage spike itself is not simulated.
- The circuit is calculated in steps of 1 ms. PWM gives the average voltage and the right brightness, not the single pulses.
- Temperatures follow a simple model, meant to show what would burn.
- A crowded bench with a capacitor on a PWM pin can run slower than real time, while the picture stays smooth.

## [0.6.9]

A warmer workshop that looks after your work: new paper-and-keycap interface, projects that save themselves and a main menu in front of the running workbench.

### Added

- **Autosave:** **New Workshop** asks for a name, and from then on the project is saved about two seconds after each change and when you leave. A badge at the top shows the state. **Save As…** is in the pause menu.
- **Your own copy of examples:** the examples are only read. Your first change to one goes into a copy.
- **Live main menu:** your last project, or the robot head, runs on the bench behind the menu. **Continue** opens it, and three cards open recent projects and examples.
- **Gallery of projects:** a **+** card, saved projects with pictures, deleting with a question first, and all ten examples below.
- **Dock and drawers:** tools at the bottom with small animated icons, a parts drawer, wire colors and quick settings. The Inspector slides in with a selection and can be pinned.
- **Two lighting modes:** **Daylight Studio** and **Warm Desk Lamp**.
- **Music pause button** between the two track arrows.
- **Resizable code editor:** drag its upper edge or the divider of the serial monitor, or expand it with one click.
- **`Ctrl` + drag in the Enclosure Studio:** stretch one side of a shape with a Move handle, or scale both sides with a Scale handle.
- **Small motions:** parts drop onto the bench, new wires swing, and short scenes play while the workshop or the Studio loads.

### Changed

- The interface is cream paper and ink, and the Enclosure Studio has warm dark colors.
- State is shown by flat icons with their own shapes instead of lamps.
- **Open Project** is now called **Projects**.

### Fixed

- The flipped perfboard no longer flickers.
- With a high code editor, messages move beside the multimeter instead of covering it.

### Removed

- The background video of the old main menu.

### Known limitations

- The picture of a project is the view of its camera when it was saved, so a small circuit can look tiny in it.
- The color chosen for new wires is not kept for the next start.
- When a save fails while the window is being closed, the last changes are lost.

## [0.6.8]

Build your own case: the Enclosure Studio puts simple shapes together around your circuit, and the result is ready for a 3D printer.

### Added

- **Enclosure Studio:** a workspace of its own with a 220 × 220 mm print bed. A see-through copy of your circuit shows where every part and opening is. Open it from the enclosure panel. The workbench stays exactly as you left it, and a running simulation waits for you.
- **Six shapes:** box, rounded box, cylinder, wedge, tube and dome. Each one is solid or a hole, and belongs to the base or the lid. The order in the list decides what a hole cuts.
- **A quick start:** **Start from Auto-Box** turns the plain box of your circuit into shapes you can change, and **Hollow** makes room inside of a shape.
- **Handles:** move, rotate and scale with `G`, `R` and `S`, in steps or finer with `Shift`. Exact values in millimeters go into the Inspector. Duplicate, mirror, hide and lock shapes as you need.
- **Made for your circuit:** standoffs and the openings for ports, displays, buttons, LEDs and sensors are put in for you. Each can be switched off.
- **Closed solids:** base and lid are checked and repaired whenever you change something, and the bar says whether they are watertight and how large they are.
- **On the workbench:** the finished case sits around the running circuit, closed or see-through. Switch between it and the plain box at any time; both are kept.
- **Saved, undoable and exported:** shapes are part of the project file and of Undo / Redo. Base, lid and print plate are saved as `.stl` files. Older projects open unchanged.
- **An example project:** *Studio Robo Head* is a robot with an ultrasonic sensor for eyes and a display for a mouth. It smiles wider the closer you get. A button on its head switches to the distance in centimeters.

### Known limitations

- Shapes that you have changed do not follow the circuit when parts move. Standoffs and openings do.
- The automatic openings are as deep as the wall of the plain box. Where you make the wall thicker, add a hole of your own.
- Parts of a layer that do not touch each other are printed as separate pieces, without a warning.
- There are no rounded edges for boxes that were cut, and no import of other 3D models.

## [0.6.5]

Shape the case with the mouse: pull its walls, put displays and buttons on the lid, round the corners and stamp your own openings.

### Added

- **Parts on the lid and walls:** fix displays, buttons, switches, LEDs, potentiometers, distance sensors and buzzers to any face with **Mount to Enclosure Face** in the Inspector. Their openings and wires follow, and they keep working through the closed case. Drag them along the face and press `R` to turn them.
- **Handles on the case:** drag a wall or the lid to make room on that side only. The circuit stays where it is.
- **Corner styles:** classic, chamfered or rounded, with a radius from 1 to 8 mm.
- **Stamp Mode:** cut circles, rectangles and vents into any face with a click. Openings of parts can be hidden.
- **Warning for deep ports:** the panel says when a USB port or power jack is more than 6 mm behind its wall.
- **Saved, undoable and exported:** all of this is part of the project file, of Undo / Redo and of the `.stl` files. Older projects open unchanged.

### Changed

- *Perfboard OLED Enclosure Gadget* has rounded corners, its display, button, switch and LED on the lid, and a USB port close to the wall.
- The ESP32-C3 SuperMini can reach over the edge of the perfboard's pads with its USB end. `5V`, `GND`, `GPIO5` and `GPIO6` have no pad then; wires still go on top of them.

### Fixed

- An opening next to a round corner of the lid could come out 0.1 mm too small.

### Known limitations

- The cap of a button on the lid or a wall ends one wall thickness inside of its hole.
- A stamped opening cannot be moved. Delete it and stamp it again.

## [0.6.0]

Put your soldered circuit into a case: MicroLab 3D designs the box, shows the circuit running inside of it, and exports it for a 3D printer.

### Added

- **Enclosures:** the box button in the top bar opens a panel that designs a printed case around your perfboard, with standoffs, a lid and openings for ports, displays, buttons, LEDs and sensors. Set the walls, padding, clearance, standoffs, lip and vent slots. The case follows every change on the bench.
- **`.stl` export:** save the base, the lid, or a print plate with both. The files are in millimeters, stand flat on the print bed, and are checked to be closed solids before they are written.
- **The circuit in its case:** see it see-through, base only, with a lifted lid or closed. The circuit sits on the standoffs and keeps running: click buttons and switches through the openings, and see the LED and the display through the lid.
- **Four filament colors** for the preview: Matte Charcoal, Lab White, Signal Amber and Deep Slate.
- **Saved with the project:** the case is part of the project file and of Undo / Redo. Older projects open unchanged.
- **Mounting holes:** the standoffs of the case fit the four 3.2 mm holes in the corners of the perfboard.
- **An example project:** *Perfboard OLED Enclosure Gadget* is a focus timer with an ESP32-C3, a display, a button, a switch and an LED. It is soldered without a single loose wire and comes with its case.

### Known limitations

- A case is made for one perfboard. Projects with a breadboard get none.
- The tallest part decides the height of the case, so a flat display next to an upright switch lies deep below its opening. Look at it from above.
- The floor is closed: there is no battery hatch, and no screw holes for an Arduino Uno.
- Parts are not checked against each other, and no room is added for wires.

## [0.5.0]

Sketches speak much more Arduino C++, with the Servo and Adafruit display libraries built in, and there is an Arduino Uno to run them on.

### Added

- **Arduino Uno:** the 22nd part, with female headers that take DuPont plugs, a wired `ICSP` header, a RESET button to click, and live `ON` and `L` LEDs. It runs from USB or from 6–12 V on `VIN`.
- **More of the Arduino language:** arrays with one or two dimensions, `switch`, the bit operators, `byte`, `uint8_t`, `char`, `sizeof`, and binary, hex and character literals. Using an array outside of its size stops the sketch with a message that names the array and the line.
- **`#define`, `#undef`, `#ifdef`, `#ifndef` and `#include`** in sketches. Errors still name the right line.
- **`Servo.h`:** `Servo` objects with `attach()`, `write()`, `writeMicroseconds()`, `read()`, `attached()` and `detach()` turn the SG90.
- **`Adafruit_SSD1306.h`:** sketches for the Adafruit library draw text and shapes on the 128 × 64 pixels of the OLED, which shows them after `display.display()`.
- **`tone()` and `noTone()`:** play melodies on the piezo buzzer, on 5 V and 3.3 V boards.
- **`constrain()`, `abs()` and `micros()`.**
- **Serial input:** type below the serial monitor and send text to the sketch, which reads it with `Serial.available()`, `read()`, `peek()`, `readString()`, `readStringUntil()`, `parseInt()` and `parseFloat()`.
- **Interrupts:** `attachInterrupt()`, `detachInterrupt()`, `digitalPinToInterrupt()`, `noInterrupts()` and `interrupts()`, for buttons, switches and other signals.
- **Tabs in the code editor:** split a sketch into `helper.h` or `.ino` tabs. They are saved with the project and copied with the board.
- **Errors in the editor:** the line with the error is marked, in the right tab, and stays marked after Stop until you edit the code.
- **Two example projects:** *Uno Radar OLED* sweeps a servo, draws a radar on the display and beeps when something is close. *Uno Serial Interrupt Synth* plays songs from its own tab, pauses with a button and takes commands from the serial monitor.
- **ESP32-WROOM-32 on boards:** it plugs into the breadboard across the trench, and into the perfboard, where its pins need solder. On the perfboard the last pins at the USB end, `5V` among them, have no pad; wires still go on top of them.
- **Complete pin headers:** the ESP32-S3 (42 pins) and the Blue Pill (40 pins plus the 4-pin `SWD` header) have a pin in every position, and the Arduino Nano has its 6 `ICSP` pins. All can be wired, and new GPIOs work in sketches. Older projects open unchanged.
- **RESET and BOOT buttons:** click RESET on any programmable board while simulating to restart its sketch. Hold BOOT on an ESP32 board to pull `GPIO0` (`GPIO9` on the C3) to GND.
- **BOOT0 / BOOT1 jumpers on the Blue Pill:** click a yellow jumper to move it. With BOOT0 on 1 the board starts its bootloader instead of the sketch, as a real one does.
- **On-board LEDs:** the RGB LED of the ESP32-S3 (`GPIO48`, white only) and `PC13` of the Blue Pill light up, so Blink works without extra parts.

### Changed

- The Blue Pill and the ESP32-S3 stand on pins that point down, like boards made for breadboards. On top they have flat, soldered pads. The `SWD` header of the Blue Pill lies flat.
- Wire connectors sit where real ones do: pushed over male pins down to the plastic, or with their tip in a hole or pad. There is no gap any more.
- LEDs stand on longer leads, so the plugs and wires on them no longer go into the lens.
- **Detailed 3D models:** all 18 parts that used to be simple shapes now look like the real ones: boards, power sources, OLED display, LEDs, resistors, button, potentiometer, toggle switch, buzzer, DS18B20, HC-SR04, servo and perfboard. Chips, connectors, legs and markings are there and readable. Sizes and pins are the same, so saved projects open and work as before.
- The perfboard names its rows and columns on all four sides, on both faces.
- The 220 Ω resistor is beige and the 10 kΩ one blue, like carbon film and metal film resistors.
- The power LED of the ESP32-S3 and the Blue Pill lights up while the board has power.

### Speed

Measured with the debug build on an Intel Core i5-13420H. A frame at 60 fps has 16.7 ms.

- A busy sketch (64 array cells with bit operators and a `switch`, and a new OLED picture in every frame) takes about 1.8 ms per frame, or 2.3 ms with the circuit and the parts. That is about 2.4 million instructions per second.
- Sketches of 60 to 110 lines with tabs and libraries compile in 6 to 9 ms.
- With the processor clocked down, the same work took up to four times as long.

### Known limitations

- Sketches get 4 ms per frame. One that needs more runs slower than real time, and the 3D view stays smooth.
- A loop that never waits is never interrupted, and its clock stands still. Put a `delay(1)` into loops like `while (Serial.available() == 0) {}`.
- No pointers, `struct`, `static`, `do` or `?:`, and no macros with parameters. Other libraries than the built-in ones are refused by name.

## [0.4.0]

Parts now plug into boards, and a circuit can run from a battery.

### Added

- **Through-hole mounting:** 15 parts plug into the holes of the breadboard and perfboard, also across the breadboard's center trench. Breadboard contacts work at once, perfboard legs once they are soldered. Mounted parts move, turn and flip with their board.
- **Arduino Nano:** 5 V logic, a 10-bit ADC and starter sketches. It fits the breadboard and the perfboard.
- **9 V battery and toggle switch:** the switch keeps its position, and a click flips it while the simulation runs.
- **USB Power and VIN:** every programmable board has a USB Power switch in the Inspector. With it off, the Nano runs from 6–12 V on `VIN`, for example from the battery through the switch. The sketch starts again whenever power returns.
- **Resistor values:** set any value from 1 Ω to 10 MΩ. The color bands follow. A list offers common standard values.
- **Wire bends:** route a jumper wire over up to 16 points, given in mm in the Inspector.
- **Two example projects:** an Arduino Nano on a 9 V battery with a switch, a resistor and an LED, once plugged into a breadboard and once soldered on a perfboard.
- **Component JSON:** optional `mount` for parts with legs, `logic_v` and `adc_max` for boards with another logic level or ADC range, and optional `enclosure_cutouts` in mm.
- **Translations:** groundwork for a Ukrainian and English interface. No translation is included yet.

### Changed

- Clicking a resistor or a programmable board while simulating now selects it, so that its value or USB power can be changed. It used to turn the camera.
- Parts with legs can no longer be placed through a board: they snap into its holes or are refused.
- Each kind of part now has its own behavior class. Parts, simulation and saved projects work as before.
- Projects saved with 0.3.0 open unchanged: boards are on USB, and resistors keep 220 Ω and 10 kΩ.

### Known limitations

- Boards draw no current of their own, so a battery never runs empty or sags.
- Wire bends are edited as numbers and stay in place when a part moves. Wires are not checked against the parts they pass.
- The ESP32-WROOM-32, the servo and the power supplies do not plug into boards.

## [0.3.0]

First public version.

### Added

- **Workbench:** 3D room with an ESD mat, Orbit and First-Person cameras, grid snap (2.54 / 1 / 5 mm), exact coordinates in the Inspector, duplicate, and Undo / Redo for 100 steps.
- **18 parts:** ESP32-WROOM-32, ESP32-S3, ESP32-C3 SuperMini and STM32 Blue Pill boards, 5 V supply, 830-point breadboard, 50 × 70 mm perfboard, LEDs, resistors, button, potentiometer, buzzer, OLED, DS18B20, HC-SR04 and SG90 servo.
- **Wiring:** jumper wires with DuPont ends, live nets and short circuit warnings.
- **Soldering:** joints, bridges and buses on the perfboard, a board that flips over, and solder smoke.
- **Live simulation:** DC circuit solver with LED brightness, overcurrent warnings, voltage dividers and PWM, plus a multimeter for voltage, resistance and continuity.
- **Sketches:** code editor with Arduino-style syntax, starter sketches, serial monitor, and calls for the OLED (text and pixel graphics), DS18B20, HC-SR04 and servo.
- **Projects:** save and load as `.microlab.json`, and four built-in examples in **Open Project**: Robot Eyes, PWM Dimmer, Perfboard Soldered LED and Sensor Station.
- **Main menu:** looping background footage (`assets/video/menu_bg.ogv`) over a drawn backdrop.
- **Look and sound:** graphite and amber interface with the Inter and JetBrains Mono fonts, procedural materials, soft glow, short animations and synthesized sounds, with an ambient music playlist by Scott Buckley (`.ogg` files in `assets/audio/`, see [CREDITS.md](CREDITS.md)) that has controls in the main menu and the workshop.
- **Pause menu and help:** Settings and a Controls Reference (`F1` or **?**) inside the workshop.
- Windows export preset, app icon (placeholder), license, credits and contribution guide.

### Known limitations

- Circuits are solved as DC. There are no capacitors, inductors or signal timing.
- Sketches support a subset of Arduino C++: no `#include`, arrays, `switch` or bit operators.
