# Changelog

All notable changes to MicroLab 3D. Versions follow [Semantic Versioning](https://semver.org).

## [0.3.0] - 2026-12-23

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
