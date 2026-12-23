<p align="center"><img src="docs/banner.svg" width="100%" alt="MicroLab 3D: 3D electronics workshop and microcontroller simulator"></p>

# MicroLab 3D

A 3D electronics workbench where you wire things up, write a sketch, and watch the circuit run.

**Version 0.3.0** · [Changelog](CHANGELOG.md) · [Architecture](docs/architecture.md) · [Contributing](CONTRIBUTING.md) · [Credits](CREDITS.md)

<p align="center"><img src="docs/media/robot_eyes_demo.gif" width="100%" alt="Wiring an ESP32-C3 SuperMini to an OLED in MicroLab 3D, then running a sketch that draws animated robot eyes"></p>
<p align="center"><em>Wiring an ESP32-C3 SuperMini to an SSD1306 OLED and running the built-in Robot Eyes sketch, with the Serial Monitor open and every pixel of the eyes drawn by the code.</em></p>

## Why I built this

You know the itch. You have an idea for a little gadget, and you want to try it right now. But the ESP32 is in a drawer somewhere, you are out of female-to-female DuPont wires, and the circuit tool you found draws everything as flat symbols that look nothing like the parts on your desk.

I wanted one bench, in 3D, where I could drop an ESP32 or an STM32 next to a breadboard, plug real-looking wires into real pins, write Arduino-style code, and see what happens. Flip a perfboard over and run solder bridges underneath. Poke at a node with a multimeter when something is off. Look at an OLED and see my own text on it.

That last part still gets me. You type `oled.print(0, "hello")`, press `P`, and a tiny screen on a tiny 3D board says hello. Or the SG90 servo swings round because you moved a slider on the ultrasonic sensor. Or you skip the resistor on an LED and the workshop tells you off about overcurrent, which is a lot cheaper than finding out with a real one.

So I built it. Publishing it makes me a bit nervous, to be honest. It is an early version, there are rough edges, and there are whole areas of electronics it knows nothing about yet. But it is far enough along that I would rather hear from other people than keep polishing it alone.

## What works right now (v0.3.0)

The workshop is made with Godot 4.8 and built to millimeter scale, so pin spacing is the real 2.54 mm and parts are the size they should be.

There are 18 parts:

- **Boards:** ESP32-WROOM-32, ESP32-S3, ESP32-C3 SuperMini, STM32 Blue Pill
- **Building surfaces:** 830-point breadboard, 50 × 70 mm perfboard
- **Outputs:** SSD1306 OLED, SG90 servo, red LED, RGB LED, piezo buzzer
- **Inputs and sensors:** HC-SR04 ultrasonic, DS18B20 temperature, potentiometer, tactile button
- **The rest:** 220 Ω and 10k resistors, 5 V supply

What you can do with them:

- Run jumper wires between pins, or solder joints and buses on the perfboard. Press `F` to flip it and see the solder side.
- Start a live DC simulation. Voltages, LED brightness, PWM dimming and voltage dividers are calculated as you go, with warnings for short circuits and overcurrent.
- Write sketches in the built-in code editor and read the output in the Serial Monitor.
- Measure voltage, resistance and continuity with a 3D multimeter and its two probes.
- Open one of four example projects: Robot Eyes, PWM Dimmer, Perfboard Soldered LED and Sensor Station.
- Work with ambient music by Scott Buckley and small workshop clicks and solder sizzles. All of it can be turned down or off.

Here is what that looks like:

| | |
|---|---|
| <img src="docs/media/sensor_station_ide.jpg" alt="Sensor Station project with the code editor and Serial Monitor open"><br>*ESP32-C3 Sensor Station: DS18B20 + HC-SR04 + SG90 servo driven by live Arduino code and Serial Monitor.* | <img src="docs/media/oled_and_buzzer.jpg" alt="ESP32 with an OLED next to a power supply, buzzer and button"><br>*Live I2C OLED status readout alongside a 5 V piezo buzzer and tactile button circuit.* |
| <img src="docs/media/multimeter_esp32_3v3.jpg" alt="Multimeter probes on an ESP32 board, reading 3.30 V"><br>*3D multimeter probing 3.30 V directly across ESP32-WROOM-32 pins during simulation.* | <img src="docs/media/multimeter_psu_5v.jpg" alt="Multimeter probes on the 5 V supply, reading 5.00 V"><br>*Probing 5.00 V on the regulated supply module with live probe tracking.* |

And the limits, so nothing surprises you. The simulation is DC only, with no capacitors, inductors or signal timing. Sketches use a subset of Arduino C++: no `#include`, arrays, `switch` or bit operators yet.

## Under the hood

A nice-looking bench is not much use if the numbers on it are made up. So here is how the parts you can't see work.

- **Real millimeters.** One Godot unit is 10 mm everywhere, and all conversions go through one small file, [`units.gd`](scripts/core/units.gd). Breadboard columns and perfboard pads sit on a 2.54 mm pitch. The 830 breadboard holes and 192 perfboard pads have no physics colliders of their own: the app works out which hole you are pointing at from the grid. The perfboard's pad rings are drawn with one `MultiMeshInstance3D` per side.
- **A real DC solver.** Wires, breadboard strips and solder bridges are merged into nets with Union-Find, and that is also where a `power ↔ gnd` short shows up. Then [`circuit_simulator.gd`](scripts/simulation/circuit_simulator.gd) solves the nodal equations for the voltages. Voltage dividers, LED current, overcurrent warnings and PWM dimming come out of that solution, not out of an "if connected, turn on" flag. LEDs are simplified to a fixed forward drop.
- **Sketches that can't freeze the app.** Your code is compiled to bytecode and runs in a small VM I wrote in GDScript. `millis()` reads a virtual clock, and `delay()` parks the sketch instead of blocking. The same sketch with the same inputs gives the same result every time. Sketches get a fixed slice of each frame, and an accidental `while (true) {}` stops after 2,000 steps with an error that names the line.
- **Tests.** There are 10 headless test suites with 3,526 checks. They cover units, components, wiring and save files, undo/redo, analog parts and the multimeter, perfboard soldering, the MCU runtime, sensors and actuators, the breadboard and OLED, and the UI and release files.

To run all of them in PowerShell, after importing the project once:

```powershell
Get-ChildItem tests\test_*.gd | ForEach-Object { & "<path to Godot console exe>" --headless --path . --script "res://tests/$($_.Name)" }
```

## Where I want to take it

This is the daydream part. None of it is in the app yet, and I am not promising dates.

I want more boards, more sensors and better models. I want the simulation to go deeper, and I want you to be able to put together a whole device instead of only its circuit.

The thing I think about most is an enclosure generator. You finish your messy breadboard idea, and the app wraps a box around it, with holes for the USB port, the screen and the buttons. You export an `.stl`, print it, and now you have a real gadget in your hand.

And the big one: someday I would love to bring MicroLab 3D to Steam, with a proper campaign that teaches electronics and Arduino code by having you build things. Real code, no made-up toy language. The core workshop stays source-available.

## How to download and run

### Windows

1. Go to [Releases](https://github.com/peperotnik/MicroLab-3D/releases/tag/v0.3.0) and download `MicroLab3D-v0.3.0-windows-x64.zip`.
2. Unzip it and run the `.exe`.

The build is not code-signed, so Windows may show a SmartScreen warning the first time.

### From source (Windows, Linux, macOS)

I only build and test on Windows. Running from source on Linux or macOS should work, and if it doesn't, please tell me.

1. Install [Godot 4.8 stable](https://godotengine.org/download) (standard build).
2. Clone this repository.
3. In Godot's Project Manager, choose **Import**, select `project.godot`, and press `F5`.

Or from a terminal:

```powershell
& "<path to Godot exe>" --path . --import   # once, after cloning
& "<path to Godot exe>" --path .
```

### Build the Windows app yourself

Install the export templates in Godot (**Editor → Manage Export Templates**), then:

```powershell
New-Item -ItemType Directory -Force exports
& "<path to Godot console exe>" --headless --path . --export-release "Windows Desktop" exports/MicroLab3D.exe
```

## Quick start

Choose **Open Project** → *ESP32-C3 Robot Eyes* → **Load**, then press `P`. Press `K` to read the code that draws the eyes, stop the simulation with `P`, change something, and run it again.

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
| `Ctrl+D` / `Delete` | Duplicate / delete |
| `Ctrl+Z` / `Ctrl+Y` | Undo / redo |
| `X` | Grid snap on / off |
| `P` | Start / stop the simulation |
| `M` | Multimeter |
| `K` | Code editor |
| `F1` | Controls reference |
| `Esc` | Cancel, close, or open the pause menu |

While the simulation runs, click a button to press it. A potentiometer turns with left / right click or `Shift` + wheel. Select a sensor to change its temperature or distance in the Inspector.

Projects are saved as `.microlab.json` files, on Windows in `%APPDATA%\Godot\app_userdata\MicroLab 3D\projects\`. The built-in examples are never overwritten: saving one creates your own copy.

## Come break it

Download it, load the examples, then do something I did not expect. Wire it wrong. Short the supply. Write a weird sketch. When something breaks, or just feels clumsy, [open an issue](https://github.com/peperotnik/MicroLab-3D/issues). Blunt feedback is welcome, and it helps me more than polite feedback does. If you want to add a part or fix something yourself, [CONTRIBUTING.md](CONTRIBUTING.md) explains how.

Thanks for reading this far.

Olexander (`peperotnik`)

## License

MicroLab 3D is **source-available, not open source**. You may use, change and share it for noncommercial purposes under the [PolyForm Noncommercial License 1.0.0](LICENSE). Commercial use needs permission from the maintainer. Models, music, fonts and the engine have their own licenses, listed in [CREDITS.md](CREDITS.md).
