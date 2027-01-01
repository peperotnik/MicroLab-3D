# MicroLab 3D — Architecture

> Living document. Update it whenever folder layout, conventions, or core systems change.

## 1. Tech Stack

| Item | Choice |
|---|---|
| Engine | Godot **4.8 stable** (standard build) |
| Language | GDScript (static typing preferred) |
| Renderer | Forward+ (target GPU: NVIDIA RTX 4060 Laptop) |
| Platform | Windows (desktop) |
| VCS | Git |

## 2. Scale Standard (Non-Negotiable)

| Domain | Unit |
|---|---|
| Data, JSON files, UI measurements, docs | **millimeters (mm)** |
| 3D world (Godot) | **1 Godot unit = 10 mm** |

- Conversion constant: `Units.MM_TO_UNITS = 0.1` (and `Units.UNITS_TO_MM = 10.0`).
- **Always** convert through `scripts/core/units.gd` — never write magic numbers like `* 0.1` inline.

```gdscript
# Good
mesh.size = Units.mm_v3(1400.0, 40.0, 700.0)   # mm in, Godot units out
var height_mm := Units.to_mm(node.position.y)   # Godot units in, mm out

# Bad
mesh.size = Vector3(140, 4, 70)                 # what unit is this?
```

**Derived consequences of the scale**

| Quantity | Real world | In Godot units |
|---|---|---|
| Workbench 1400 × 700 × 750 mm | 1.4 m × 0.7 m × 0.75 m | 140 × 70 × 75 |
| Gravity 9.81 m/s² = 9810 mm/s² | — | **981 units/s²** (`physics/3d/default_gravity`) |
| Camera near/far | — | near 0.5 (=5 mm), far 2000 (=20 m) — set per camera |

> Any velocity, acceleration, light range, or camera speed is expressed in Godot units in code, but must be *defined* in mm (or mm/s) and converted via `Units`.

## 3. Folder Structure

```
MicroLab 3D/
├── README.md / CHANGELOG.md / CONTRIBUTING.md / CREDITS.md / LICENSE
├── project.godot             # engine config, input map
├── export_presets.cfg        # "Windows Desktop" export (section 9)
├── .gitignore / .gitattributes
├── docs/
│   └── architecture.md       # this file
├── scenes/                   # MINIMAL .tscn files (root node + script only)
│   ├── main/                 # main_menu.tscn
│   └── workshop/             # workshop.tscn
├── scripts/
│   ├── core/                 # engine-agnostic helpers & autoloads
│   │   ├── units.gd              # scale constants + conversion (class_name Units)
│   │   ├── command_history.gd    # Undo/Redo Command pattern, 100-action cap, coalescing (class_name CommandHistory)
│   │   ├── settings.gd           # autoload: user settings, last opened project
│   │   ├── autosave_manager.gd   # when the open project is saved by itself (class_name AutosaveManager)
│   │   ├── project_thumbnail.gd  # 320 × 180 picture next to the project file (class_name ProjectThumbnail)
│   │   ├── sound_effects.gd      # synthesized click, plug and solder sounds + user volume for all audio (class_name SoundEffects)
│   │   ├── ui_audio.gd           # autoload: menu button sounds
│   │   ├── music_player.gd       # autoload: ambient music playlist
│   │   ├── loc.gd                # Loc.t(): translation in static functions (class_name Loc)
│   │   └── project_serializer.gd # JSON save/load (.microlab.json) & scene handoff (class_name ProjectSerializer)
│   ├── components/           # component schema, registry, factory & runtime instances
│   │   ├── component_data.gd      # validated mm-scale component spec (class_name ComponentData)
│   │   ├── component_registry.gd  # JSON loader, validator & search/filter (class_name ComponentRegistry)
│   │   ├── behaviors/             # one class per kind of part + their registry (class_name ComponentBehavior, ComponentBehaviors)
│   │   ├── visuals/               # detailed procedural models: mesh builder, materials, board details, header legs, smoke and burn marks (class_name HeatEffects, PartMesh, PartMaterials, BoardDetails, BenchLegs, AxialLeads)
│   │   ├── placement_ring.gd  # ring under a part that was just placed, frees itself (class_name PlacementRing)
│   │   ├── component_instance.gd  # 3D runtime instance + outline/pin helpers (class_name ComponentInstance)
│   │   ├── component_factory.gd   # .glb/.gltf loader + procedural blockout fallback (class_name ComponentFactory)
│   │   ├── pin_mounting.gd        # which holes a through-hole part fits into, and its pose there (class_name PinMounting)
│   │   ├── mount_leads.gd         # collider-free legs and header strips of mounted parts (class_name MountLeads)
│   │   ├── oled_screen.gd         # 128 x 64 SubViewport on a +Y quad (class_name OledScreen)
│   │   ├── psu_screen.gd          # display of the bench power supply, same idea (class_name PsuScreen)
│   │   └── piezo_tone_player.gd   # looped procedural buzzer tone, silent when headless (class_name PiezoTonePlayer)
│   ├── interaction/          # workbench placement, selection, move, rotate & delete
│   │   └── workbench_interaction.gd  # raycast & CAD interaction controller (class_name WorkbenchInteraction)
│   ├── wiring/               # 3D jumper wires, live preview & electrical netlist
│   │   ├── wire_data.gd      # mm-scale wire record & pin-type auto-coloring (class_name WireData)
│   │   ├── wire_instance.gd  # arched Bezier tube mesh, DuPont sleeves, Layer 4 collider & short highlight (class_name WireInstance)
│   │   ├── wire_manager.gd   # wire ownership, preview & component-synced rebuilds (class_name WireManager)
│   │   └── circuit_graph.gd  # Union-Find netlist builder & power <-> gnd short detector (class_name CircuitGraph)
│   ├── soldering/            # perfboard solder
│   │   ├── solder_data.gd    # soldered pads & bridges by pad ID, 4-way neighbor rule (class_name SolderData)
│   │   ├── solder_visuals.gd # collider-free fillet / bridge / wick MultiMeshes & tool preview (class_name SolderVisuals)
│   │   └── solder_smoke.gd   # one self-freeing smoke puff per soldered pad (class_name SolderSmoke)
│   ├── enclosure/            # printed box around a perfboard, layout, meshes and preview
│   │   ├── enclosure_params.gd # sizes of walls, lid and standoffs, with limits (class_name EnclosureParams)
│   │   ├── enclosure_layout.gd # parts, size, openings and standoffs of the box (class_name EnclosureLayout)
│   │   ├── panel_mount.gd    # parts on the lid and the walls: state, faces, turns (class_name PanelMount)
│   │   ├── enclosure_cutouts.gd # openings that the user adds, vent slots (class_name EnclosureCutouts)
│   │   ├── polygon_triangulator.gd # flat faces with holes -> triangles, whole numbers (class_name PolygonTriangulator)
│   │   ├── enclosure_mesh_builder.gd # closed solids of base and lid, triangles in mm (class_name EnclosureMeshBuilder)
│   │   ├── enclosure_mesh_validator.gd # checks that a solid is closed (class_name EnclosureMeshValidator)
│   │   ├── enclosure_preview.gd # collider-free 3D preview around the perfboard, filament colors (class_name EnclosurePreview)
│   │   ├── enclosure_ghost.gd # light stand-in for the box while it changes (class_name EnclosureGhost)
│   │   ├── enclosure_gizmo.gd # five collider-free handles that move walls and lid (class_name EnclosureGizmo)
│   │   ├── cutout_stamp.gd   # collider-free ghost of an opening in Stamp Mode (class_name CutoutStamp)
│   │   ├── panel_drag.gd     # moves a part along the lid or a wall (class_name PanelDrag)
│   │   ├── enclosure_settings.gd # what Undo and project files keep of the box (class_name EnclosureSettings)
│   │   ├── studio_shape.gd   # one body or hole of the Enclosure Studio, in mm (class_name StudioShape)
│   │   ├── studio_document.gd # all shapes, auto box, Hollow, duplicate, mirror (class_name StudioDocument)
│   │   ├── studio_editor.gd  # every change of the shapes, reported once for Undo (class_name StudioEditor)
│   │   ├── csg_enclosure_builder.gd # shapes, standoffs and openings -> closed solids with CSG nodes (class_name CsgEnclosureBuilder)
│   │   ├── csg_mesh_sanitizer.gd # closes T-junctions in baked CSG meshes (class_name CsgMeshSanitizer)
│   │   ├── enclosure_studio_stage.gd # print bed, lights, camera and input of the Studio (class_name EnclosureStudioStage)
│   │   ├── enclosure_studio_controller.gd # draws a document, selection, late solids (class_name EnclosureStudioController)
│   │   ├── studio_camera.gd  # orbit camera of the Studio, mouse only (class_name StudioCamera)
│   │   ├── studio_gizmo.gd   # collider-free handles: move, rotate, scale (class_name StudioGizmo)
│   │   ├── studio_proxy.gd   # one shape, uncut, while the solids are out of date (class_name StudioProxy)
│   │   ├── studio_ray.gd     # rays against shapes, segments, boxes and rings (class_name StudioRay)
│   │   ├── studio_circuit_reference.gd # see-through copy of the circuit in the Studio (class_name StudioCircuitReference)
│   │   └── stl_exporter.gd   # binary .stl of base, lid and print plate (class_name StlExporter)
│   ├── simulation/           # live circuit simulation & instruments, sketch runtime
│   │   ├── multimeter.gd     # V / Ω / continuity readings, probe state & beep (class_name Multimeter)
│   │   ├── multimeter_probe.gd # collider-free 3D test probe + lead (class_name MultimeterProbe)
│   │   ├── oscilloscope.gd   # channels, triggers, measurements, probe state (class_name Oscilloscope)
│   │   ├── oscilloscope_probe.gd # collider-free 3D clip with a colored sleeve (class_name OscilloscopeProbe)
│   │   ├── scope_buffer.gd   # ring of samples and of the SignalState of each, allocated once (class_name ScopeBuffer)
│   │   ├── signal_state.gd   # what all sources do from one moment on: duty, period, start (class_name SignalState)
│   │   ├── scope_network.gd  # second solver of the scope: one PWM period in short steps (class_name ScopeNetwork)
│   │   ├── scope_tracer.gd   # samples + SignalState -> lines with exact edges and ripple (class_name ScopeTracer)
│   │   ├── scope_meter.gd    # frequency, period, duty and voltages of a line (class_name ScopeMeter)
│   │   ├── scope_columns.gd  # slow lines reduced to columns of pixels, bit by bit (class_name ScopeColumns)
│   │   ├── scope_bus_decoder.gd # interface for protocol decoders (class_name ScopeBusDecoder)
│   │   ├── live_bus_decoder.gd # live I2C / SPI / UART decoder wired to BusManager (class_name LiveBusDecoder)
│   │   ├── bus_manager.gd    # multi-board I2C, SPI & UART electrical bus routing and event log (class_name BusManager)
│   │   ├── circuit_simulator.gd # gathers sources and nodes, starts boards, reports pin and part states (class_name CircuitSimulator)
│   │   ├── mna_solver.gd     # Modified Nodal Analysis on plain numbers: branches, sources, islands (class_name MnaSolver)
│   │   ├── diode_curve.gd    # current and voltage of a diode or LED (class_name DiodeCurve)
│   │   ├── bjt_model.gd      # NPN transistor as two junctions, Ebers-Moll (class_name BjtModel)
│   │   ├── mosfet_model.gd   # N-channel MOSFET: channel, gate leakage, body diode (class_name MosfetModel)
│   │   ├── newton_solver.gd  # finds where all diodes and transistors sit on their curves (class_name NewtonSolver)
│   │   ├── circuit_network.gd # a circuit as a matrix, its diodes, parts of the PWM period, capacitor steps (class_name CircuitNetwork)
│   │   ├── circuit_source.gd # a supply, rail or driven pin between two nodes (class_name CircuitSource)
│   │   ├── supply_loops.gd   # finds short circuits between sources (class_name SupplyLoops)
│   │   ├── circuit_topology.gd # nodes and edges of the wired circuit, Union-Find (class_name CircuitTopology)
│   │   ├── circuit_solution.gd # result of one solve, read by the behaviors (class_name CircuitSolution)
│   │   ├── mcu_preprocessor.gd # #define, #include and #ifdef, line by line (class_name McuPreprocessor)
│   │   ├── mcu_lexer.gd      # sketch text -> tokens and literals (class_name McuLexer)
│   │   ├── mcu_compiler.gd   # Arduino-subset tokens -> bytecode, line-numbered errors (class_name McuCompiler)
│   │   ├── mcu_memory.gd    # Flash and SRAM that a sketch takes of its board (class_name McuMemory)
│   │   ├── compatibility_checker.gd # voltages against the specs of the parts (class_name CompatibilityChecker)
│   │   ├── thermal_model.gd  # temperature of every part and board pin, burnout (class_name ThermalModel)
│   │   ├── overload_checker.gd # currents, powers and voltages against the limits in the specs (class_name OverloadChecker)
│   │   ├── ground_checker.gd # separate supplies that meet without a way back (class_name GroundChecker)
│   │   ├── mcu_pin_map.gd    # sketch pin names & numbers -> component pin IDs (class_name McuPinMap)
│   │   ├── mcu_runtime.gd    # non-blocking sketch execution on a virtual clock (class_name McuRuntime)
│   │   ├── oled_font.gd      # 5 x 7 pixel font of display.print() (class_name OledFont)
│   │   └── mcu_simulation.gd # runs all boards' sketches against CircuitSimulator, frame budget, serial stream (class_name McuSimulation)
│   ├── firmware/             # sketches for MCU boards
│   │   ├── sketch_tabs.gd    # rules for the names and the saved form of extra editor tabs (class_name SketchTabs)
│   │   └── firmware_presets.gd # starter sketches filled in with each board's header pins (class_name FirmwarePresets)
│   ├── ui/                   # menu (+ `MenuShowcase`, the live workshop behind it), new project dialog, gallery of projects (`OpenProjectPanel` with `ProjectCard`s and `ProjectPicture`s), `LoadingVignette` with `VignetteStage`, settings panel, HUD (+ save modal/toast; distances in `HudLayout`), `TactileDock` with `DockTile`s, `DockIcon`, `StateBadge`, `ResizeHandle`, `StudioTheme`, `Popover`, `UiSpring` (motions), component library, inspector panel, multimeter panel, `OscilloscopePanel` with `OscilloscopeScreen`, `ToolsFlyout`, code editor panel, enclosure panel (+ cutout section), panel mount section and specs card of the inspector, controls reference, Enclosure Studio (`EnclosureStudioUI` with `StudioBar`, `StudioShapePanel`, `StudioInspector`), music widgets, theme builder (palette + fonts), icon factory (SVG toolbar icons)
│   ├── workshop/             # room / workbench / lighting builders, procedural PBR materials (class_name SurfaceTextures), a loaded project on the bench (class_name BenchLoader) & workshop root
│   └── camera/               # hybrid camera rig (Orbit + First-Person)
├── tests/                    # headless test scripts (extends SceneTree)
├── data/
│   ├── components/           # electronic component JSON definitions (all values in mm)
│   └── examples/             # built-in example projects (.microlab.json, read only)
└── assets/
    ├── icon.svg              # app icon (placeholder)
    ├── fonts/                # Fira Sans static weights (UI), JetBrains Mono (code) and their licenses
    ├── translations/         # microlab.csv + compiled microlab.en.translation / microlab.uk.translation
    ├── audio/                # music: *.ogg + optional tracks.json
    └── models/
        ├── boards/           # optional realistic board .glb/.gltf models
        └── components/       # optional realistic component .glb/.gltf models
```

## 4. Conventions

### Scenes
- `.tscn` files contain **only** a root node with a script attached (plus trivial children if unavoidable).
- Geometry, materials, lights, and UI trees are **built in GDScript** in `_ready()` via small builder functions.
- One scene = one responsibility. Scenes are switched with `get_tree().change_scene_to_file()`.

### Scripts
- `snake_case.gd` file names, `PascalCase` `class_name` only when globally needed.
- Static typing everywhere (`var x: float`, `func f() -> void`).
- Dimensions declared as `const ..._MM` and converted at the point of use with `Units`.

### Component Behaviors (`scripts/components/behaviors/`)

What one kind of part does is in one `ComponentBehavior` subclass: its look, saved state, Inspector values and role in the circuit. Every `ComponentInstance` owns one object (`get_behavior()`), made by the registry `ComponentBehaviors.create()`. The factory, simulator, serializer, bench and Inspector call hooks and never ask which kind a part is.

| Class | Parts |
|---|---|
| `LedBehavior`, `RgbLedBehavior` (base `LightBehavior`) | `led`, `rgb_led` |
| `ResistorBehavior`, `PotentiometerBehavior`, `ButtonBehavior`, `BuzzerBehavior`, `OledBehavior`, `ServoBehavior` | the `simulation.type` of the same name |
| `ElectrolyticCapacitorBehavior`, `CeramicCapacitorBehavior` (base `CapacitorBehavior`), `DiodeBehavior` | `capacitor_electrolytic`, `capacitor_ceramic`, `diode` |
| `NpnTransistorBehavior`, `MosfetBehavior` (base `TransistorBehavior`), `RelayBehavior` | `transistor_npn`, `mosfet_n`, `relay_spdt` |
| `TemperatureSensorBehavior`, `DistanceSensorBehavior` (base `SensorBehavior`) | `ds18b20`, `hcsr04` |
| `JoystickBehavior`, `LdrBehavior`, `PirBehavior` | `joystick`, `ldr`, `pir`, see "Joystick, Photoresistor and Motion Sensor" in section 6 |
| `RotaryEncoderBehavior`, `Keypad4x4Behavior`, `Dht22Behavior`, `Mpu6050Behavior` | `rotary_encoder`, `keypad_4x4`, `dht22`, `mpu6050`, see "Pro Input and Sensors at a Glance" in section 6 |
| `DcMotorBehavior`, `L298nDriverBehavior`, `Uln2003DriverBehavior`, `Stepper28byj48Behavior`, `Ws2812bBehavior`, `SevenSegmentBehavior`, `LedMatrixBehavior`, `Tm1637Behavior`, `Lcd16x2Behavior`, `TftSpiBehavior` | `dc_motor`, `l298n_driver` (`driver_l298n`), `uln2003_driver` (`driver_uln2003`), `stepper_28byj48`, `ws2812b` (`ws2812b_strip_8` & `ws2812b_ring_12`), `seven_segment`, `led_matrix_max7219`, `tm1637_4digit`, `lcd_16x2_i2c`, `tft_spi_160x128` |
| `PowerSourceBehavior`, with `McuBoardBehavior`, `BatteryBehavior` and `BatteryHolderBehavior` on top of it | supplies; boards that can run a sketch; `battery`; `battery_cell` |
| `ArduinoNanoBehavior`, `ArduinoUnoBehavior`, `Esp32S3Behavior`, `BluePillBehavior` on top of `McuBoardBehavior` | `arduino_nano`, `arduino_uno`, `esp32_s3_devkitc`, `stm32_bluepill`, chosen by component ID in `create_mcu_board()`. They add their look and on-board LED, the Blue Pill also its boot jumpers |
| `BenchSupplyBehavior` on top of `PowerSourceBehavior` | `power_supply_5v`, chosen by component ID for the same reason |
| `LabSupplyBehavior` | `bench_supply`: the adjustable `power_supply_bench`, see "Bench Power Supply" in section 6 |
| `ToggleSwitchBehavior` | `toggle_switch` |
| `PerfboardBehavior`, `BreadboardBehavior` (base `PinGridBehavior`) | parts with `perfboard_grid` or `breadboard_grid` |
| `ComponentBehavior` | everything else, unknown types included: a box with pins |

| Hooks | Used by |
|---|---|
| `parse_simulation()`, `get_required_pins()` | `ComponentData.from_dict()` |
| `build_model()`, `build_accents()`, `build_pin_visuals()`, `has_top_label()`, `attach_nodes()` | `ComponentFactory`; `attach_nodes()` also runs for parts with a `.glb` |
| `get_visual_pose()`, `get_lift_mm()`, `pose_pin_mm()`, `reset_visuals()` | `ComponentInstance` |
| `get_value_spec()`, `get_value()`, `set_value()`, `format_value()`, `get_readouts()` | Inspector sections and `WorkbenchInteraction.set_component_value()`, which adds Undo |
| `get_snapshot()`, `apply_snapshot()`, `update_snapshot()` | Undo / Redo and Duplicate (values and pin IDs, never nodes) |
| `write_entry()`, `read_entry()`, static `validate_entry()` | project files (section 7) |
| `get_live_input()`, `set_live_inputs()` | what a hand does to the part while simulating (joystick, motion sensor). No Undo, not saved |
| `get_click_toggle()` | the on / off value that a click while simulating flips (toggle switch) |
| `get_onboard_controls()`, `set_control_held()` | buttons and jumpers on a board (section 6, Buttons, Jumpers and LEDs on Boards) |
| `get_wire_exit_radius_mm()` | `WireInstance`: how far a wire goes sideways before it rises, for parts with their body above the pins (LEDs) or tall beside them (joystick, motion sensor) |
| `get_burn_mark_mm()` | `HeatEffects`: where the board is black after a pin burned out |
| `needs_external_power()` | `CircuitSimulator`: the board starts each solve switched off |
| `get_joined_pin_groups()`, `has_pin_contact()` | `CircuitGraph` and `CircuitSimulator` |
| `get_live_pin_groups()`, `get_resistor_sections()`, `get_junctions()`, `get_capacitor()`, `get_transistor()`, `get_relay()`, `get_h_bridge()`, `get_uln2003_driver()`, `get_switch_pin_groups()`, `get_rails()`, `get_supply()`, `get_signal_output()`, `is_signal_high()`, `get_sec_to_change()`, `advance_time()`, `get_load_ohm()`, `update_load()`, `wants_frame()`, `has_motion()`, `advance_motion()`, `get_peak_pins()`, `get_i2c_device()`, `get_spi_device()`, `link()`, `sync_controls()`, `evaluate()`, `cut_power()` | `CircuitSimulator` / `BusManager` |

- **Adding a kind:** subclass `ComponentBehavior`, override the hooks it needs, and add its `simulation.type` to `ComponentBehaviors.create_for_type()`. State that is saved also needs its check in `ComponentBehaviors.validate_entry()`. A new slider is one `_add_value_section()` call in `InspectorPanel`, an on / off switch one `_add_toggle_section()` call, new read-only rows are one `_add_readout_section()` call. Other controls extend `InspectorEditSection`; a value with a unit and presets extends `InspectorQuantitySection`, as `InspectorResistanceSection` and `InspectorCapacitanceSection` do.
- **`ComponentInstance`** keeps methods such as `set_wiper_position()` that pass on to the behavior and do nothing on other parts. Ghosts have a behavior too, but every `is_...()` answers false for them.
- **Circuit data:** `CircuitTopology` holds the nodes, edges and `link()` results until the wiring changes. `CircuitSolution` holds one solve: pin states, and what each part reported with `report()`.

### Detailed Part Models (`scripts/components/visuals/`)

- All 28 parts without a `.glb` have a detailed model. Their `build_model()` calls `PartMesh.add_model(parent, data, draw)`. `draw(body, silk)` runs once per component ID; all copies share the two meshes `BodyMesh` and `Silkscreen` (one surface per material). Everything that moves or changes color is a node of its own: `PartMesh.add_piece()` gives it a shared mesh and, when wanted, its own material. LEDs and screens on boards use `BoardDetails.add_lens()` or `attach_nodes()`.
- `PartMesh` takes mm and converts with `Units`: `box()`, `cylinder()`, `lathe()`, `dome()`, `rounded()`, `prism()` for any outline (such as `ribbed()` for a knurled knob), `tube()` along a path for wire legs, `circuit_board()` with real holes, `drilled_board()` for any outline with holes (Arduino Uno), and flat text and marks `MARK_OFFSET_MM` above a surface. `BoardDetails` adds what boards have in common (header strips, female headers with open sockets, soldered pins, chips, passives, USB sockets, buttons, crystals, capacitors, threaded bushings with nuts).
- `PartMaterials` are shared, so never change one after it was made. None is emissive. Keep metals and white plastic rough: there is no sky to reflect, and a sharp highlight of the task lamp passes the glow threshold, most easily seen from straight above.
- A model stays inside `dimensions_mm` and leaves the space of the connector on each pin free (`ComponentInstance.get_pin_plug()`). `tests/test_board_models.gd` and `test_component_models.gd` check both; add new detailed parts to the `PARTS` of the second. The pins of the button, toggle switch and buzzer are under or against their bodies, so a plug there goes into the body; only their moving pieces are kept clear. The lens of an LED starts `LightBehavior.FLANGE_MM` (11.2 mm) up its leads, which leaves room for the plug and the turn of the wire.
- Text is `TextMesh` geometry in the fallback font. Do not embolden it with a `FontVariation`: its outlines then fail to triangulate.

### Localization

English source strings are the keys: `tr("Not powered")` returns the English text while the active locale has no translation. Every user-facing string goes through one of these:

| Where | Use |
|---|---|
| Instance methods | `tr("Text")` |
| `static func`: `ThemeBuilder`, factories, formatting and validation helpers | `Loc.t("Text")` (`scripts/core/loc.gd`), or `TranslationServer.translate("Text")` |

- **`tr()` in a `static func` is a parse error**, because it is a method of `Object` and needs an instance. The error also takes down every script that depends on the file.
- **Formats:** translate the format, then fill it in: `tr("Powered (%.1f V)") % volts`. Never translate a finished text with numbers in it.
- **Not translated:** Undo keys, node names, pin IDs, JSON values, physical keyboard keycaps (`ControlsPanel` sets `AUTO_TRANSLATE_MODE_DISABLED` on keycap badges so keys like `S` or `Delete` are never rewritten), and anything else that code compares.
- **Translation pipeline (`assets/translations/`):** `microlab.csv` holds the complete `en` / `uk` catalog (UI, tooltips, hints, diagnostics, all 48 components and their specs/compatibility notes, all 20 built-in example names/descriptions/badges, all 22 firmware preset titles, and the `F1` controls guide). Godot `--import` compiles it into `microlab.en.translation` and `microlab.uk.translation`, registered in `project.godot` (`internationalization/locale/translations`, `fallback="en"`) and exported via `*.translation` in `export_presets.cfg`.
- **Language persistence & OS locale override:** `Settings.language` (`["en", "uk"]`, default `"en"`, stored under `[locale]` in `user://settings.cfg`) explicitly calls `TranslationServer.set_locale(language)` on startup so fresh installs and headless tests always begin in English even on non-English OS locales. Switching languages in `SettingsPanel` triggers `NOTIFICATION_TRANSLATION_CHANGED` across all menus, dialogs, Workshop HUD, panels, and Enclosure Studio, which refresh dynamic strings via `retranslate()`.
- **Bilingual component search:** `ComponentRegistry.filter_components()` matches queries against both localized strings (`ComponentData.get_localized_name()`, category, description) and canonical English fields plus component `id`, so searching `"резистор"`, `"uno"`, or `"ws2812b"` works seamlessly in both locales.
- **Typography:** upright static `Fira Sans` weights (`Regular`, `Medium`, `SemiBold`, `Bold`) cover Latin, Ukrainian Cyrillic (`Ґ Є І Ї`), and technical symbols (`Ω µ ° × ·`), paired with `JetBrains Mono` for code, serial output, and instrument readouts.

### No Fake Features
- Every button must do something real. Future features are **disabled** and labelled “Coming Soon”.

### UI Theme, Icons & Fonts
- The interface looks like paper cards and keycaps that lie on the bench. `ThemeBuilder` holds the palette: cream paper (`PANEL_BG`, `SURFACE`, `INSET`), ink (`TEXT_PRIMARY`, `TEXT_MUTED`), and one color per kind of tool (`SOLDER_MASK_GREEN`, `COPPER` = `ACCENT`, `BAKELITE_RED` = `DANGER`, `TAPE_BLUE`, `TEAL_SLATE`). Use its constants instead of new colors. Colored **text** on paper needs `ACCENT_TEXT` or `DANGER_TEXT`; the tile colors are too light for it. Code, serial log and meter readout are dark insets (`SCREEN_*`).
- `IconFactory` icons are SVG strings in plain `#FFFFFF` (never `currentColor`, which renders black); the tint comes from the theme's `icon_*_color`.
- Fonts: Fira Sans static upright weights (`Regular`, `Medium`, `SemiBold`, `Bold`) for the UI and JetBrains Mono variable font for code, serial log and meter readout. `ThemeBuilder` loads explicit weight files (`build_ui_font()` → Regular 400, `build_medium_font()` → Medium 500, `build_title_font()` → SemiBold 600, `build_bold_font()` → Bold 700, `build_monospace_font()` → JetBrains Mono), falling back gracefully to variable fonts or `SystemFont` when static files are absent. Italic files are skipped, and subfolders are not searched.
- **Keycaps:** a button is a round box with a 4 px front at the bottom (`make_keycap_box()`). Pressed, the front is 1 px and the content 3 px lower, while the button keeps its size. Small buttons use `apply_compact_button()`, colored ones `apply_color_button()`. New boxes come from `ThemeBuilder` helpers, not from own `StyleBoxFlat` settings.
- **Floating layout (`WorkshopHUD`, distances in `HudLayout`):** nothing spans the window, so about nine tenths of it show the bench, and clicks between the pieces reach it.
  - `TopBar` holds three pills: project name, camera label and `MusicStrip`; **Undo**, **Redo**, **Snap** and the autosave badge in the middle (`CenterPill`); **Save**, **?**, the gear and the menu button (`WindowPill`). Both sides get the same width, so the middle one stays in the middle. Its buttons are flat (`apply_flat_button()`), with a copper bar while active.
  - `TactileDock` at the bottom: `DockTile`s for Parts, Select, Wire, Tools, Simulate, Code and Enclosure, each with its key and a flat bar at its lower edge while it is on. Everything else has to end above `HudLayout.DOCK_SPACE_PX`, or beside the dock.
  - `ToolsFlyout`, the menu above the **Tools** tile: Solder, Meter and Scope. See *Tools Menu* below. A new instrument is one more tile in it, plus its face in `TactileDock.get_tool_face()`.
  - The hint and the circuit status are at the bottom left.
- **States are flat icons, not lamps:** `StateBadge` shows one tinted `IconFactory` icon (saved: tick, unsaved: ring with a dot, saving and out of date: ring, error and warnings: triangle, watertight: shield). The shape always changes with the color, and there is no gradient, gloss or glow.
- **Icons of the dock (`DockIcon`):** each tile has its own `DockIcon.Motion`: the chip hops, the cursor nudges, the wire waves, the tools rattle, play goes forward, the brackets stretch, the box lifts its lid, and in the Tools menu the iron dabs (with a spark on a click), the dial of the meter ticks on and a beam sweeps across the scope. With a tool in use, the Tools tile takes over its motion (`set_motion()`). The steps are in `HOVER_STEPS` and `CLICK_STEPS`. The button keeps its own icon, but transparent, for the layout; `DockIcon` draws it. `set_running()` breathes while the simulation is on. A hidden icon stops and is at rest.
- **Popovers:** the `ComponentLibrary` (the parts drawer) opens from the Parts tile, the wire colors from the Wire tile, the tools from the Tools tile, and the quick settings from the gear. Only one is open at a time. A click beside it, `Esc`, a modal or picking a part closes it.
- **`InspectorPanel`** slides in with a selection and leaves with it; otherwise only a tab at the right edge is there. The tab opens it, and the pin keeps it open. It is only as high as its content. Specialized component sections (`I2cAddressSection`, `MotionControl`, `TransistorStatus`, `RelayStatus`, `MotorStatus`, `L298nDriverStatus`, `Uln2003DriverStatus`, `StepperStatus`, `RotaryEncoderControl`, `KeypadControl`, `Dht22Control`, `Mpu6050Control`) are **lazily mounted** via `_sync_lazy_sections()` / `_mount_lazy_section()` / `_unmount_lazy_section()` only while a matching part is selected and immediately removed & freed on deselect or collapse, keeping idle node count strictly `<= 500` (`450 / 500`) with zero orphan leaks.
- **Tools Menu (`ToolsFlyout`):**
  - Hovering the tile opens it, but never while another popover is open. It closes 200 ms (`CLOSE_DELAY_SEC`) after the mouse has left the tile, the menu and the strip between them (`is_on_the_way()`).
  - The first click on a tile whose menu came by hovering keeps it open; the next one closes it. Picking a tool, `Esc`, a click beside it and any window close it too.
  - The tile shows the tool in use, with its icon, name and key (`TactileDock.show_tool()`), and a small chevron always. While simulating only Solder is disabled.
  - `get_solder_tool_button()`, `get_multimeter_button()` and `get_oscilloscope_button()` of `WorkshopHUD` are the tiles in the menu, also while it is closed.
- **`UiSpring`** has all motions of the interface: `attach_tactile_tile()`, `pop_in_cascade()`, `slide_panel()`, `glide()`, `pulse_wink()`, `play_steps()` and `spring_value()`, mostly 0.12 to 0.28 s, and the endless `breathe()`, which its owner has to end with `finish()`. A wide button tilts and grows less than a tile, so that its ends stay in place (`MAX_TILT_PX`, `MAX_GROWTH_PX`). It only moves the picture of a control (`offset_transform_*`), so rectangles, clicks and layout are final at once. Calls never wait: ask `is_open()` or `is_shown()` for the state, not `visible`, which stays true while a panel leaves. Headless, a call jumps to its end, unless a test sets `UiSpring.animate_headless` (parts and wires: `ComponentInstance.animate_headless`).
- **Docked panels** (`Inspector`, `Enclosure`, `Code`, `Serial Monitor`, Studio): `ThemeBuilder.make_panel_frame()` without padding, and a 38 px header from `ThemeBuilder.add_panel_header()`. Below it, content is flat: parts are split by `make_hairline()` lines, not by nested boxes. Type sizes are the `PANEL_*_FONT_SIZE` constants (titles 14 px semibold, names 13, labels and values 12, metadata 11). Inspector blocks come from `InspectorPanel._add_section()`; numbers and pins use the monospace font.
- **Dark look of the Enclosure Studio (`StudioTheme`):** the same keycaps in warm dark colors. `build()` makes the theme, and `apply(root, is_dark)` changes colors and boxes that controls set themselves, both ways. On entering, `WorkshopHUD` applies it to the Studio and to what both share (`TopBar`, the notices, the hint), and takes it back on leaving. The dock, Inspector, popovers, settings and dialogs stay cream. A shared control that is styled again while the Studio is open has to go through `WorkshopHUD._keep_look()`.
- **List rows** (`make_row_box()`): no box while idle, a light tint on hover, and a copper left bar on a filled background while active. The bar on the left of a library row is its category color (`ComponentLibrary.CATEGORY_COLORS`).
- **Hints:** one line with two or three actions for the active tool (`WorkbenchInteraction._get_context_hint()`), written `Input Action · Input Action`. Everything else goes into tooltips or this file.

- Buttons of menus and dialogs get their sounds from `SoundEffects.connect_buttons(root)`; call it again after adding buttons.

### Projects and Interface at a Glance

| Part | Where | Notes |
|---|---|---|
| Projects that save themselves | `AutosaveManager`, `NewProjectDialog`, `ProjectThumbnail` | named before the workshop opens, saved 2 s after a change and on leaving; see *Autosave* |
| Built-in projects | `ProjectSerializer.is_example_path()` | everything below `res://` is only read; the first change makes a copy |
| Tactile interface | `ThemeBuilder`, `TactileDock`, `Popover`, `UiSpring`, `DockIcon`, `StateBadge` | cream keycaps, floating pills, dock with parts drawer, flat badges |
| Panels | `InspectorPanel`, `CodeEditorPanel`, `ResizeHandle`, `MultimeterPanel`, `OscilloscopePanel` | the Inspector comes with a selection; the code panel can be resized; the meter stays above it, and notices move beside the meter and the scope |
| Enclosure Studio | `StudioTheme`, `StudioGizmo` | warm dark colors; `Ctrl` + drag stretches one side or scales both |
| Main menu | `MenuShowcase`, `OpenProjectPanel`, `ProjectCard` | live workshop, **Continue**, gallery with pictures |
| Changes of scene | `LoadingVignette`, `VignetteStage` | three drawn scenes, skipped in headless runs |

The background video of the earlier main menu (`assets/video/menu_bg.ogv`) is no longer part of the project.

### Main Menu (`scripts/ui/main_menu.gd`)
- **Layout:** on the left a column with the brand card, **Continue** and the keycaps, below it the quick cards; `MusicMiniPlayer` has the bottom right corner. The rest of the window shows the workshop. Only the left side gets darker (`Shade`, to `SHADE_END`). `SIZES` has the heights for low and high windows.
- **Continue** is there while `Settings.get_last_opened_project()` returns a file. The quick cards are the latest other projects, filled up with `FEATURED_EXAMPLES`. `refresh_projects()` brings all of it in line with the files, also after deleting.
- **`MenuShowcase`** (`scripts/ui/menu_showcase.gd`) is the 3D half of the workshop: room, bench, evening lamps, the parts, wires and box of one project, and its running simulation. It is not a `Workshop`, because the HUD alone takes about 0.3 s to build. It has no input and no sound, never writes a file, and frees everything with the menu.
  - It shows the last project, or example 10 when there is none, when the file cannot be read, or when its bench is empty.
  - The camera sways by ± `SWAY_DEG` in `SWAY_SEC`. Its distance comes from the size of the circuit, and it looks past the menu, so that the circuit is in the middle of `set_free_area()`.
  - `KeyLight` is a second warm lamp from the front, because the bench lamp leaves the sides of tall parts dark. It must not make anything glow.
- **`BenchLoader`** (`scripts/workshop/bench_loader.gd`) puts a loaded project on a bench. `Workshop` and `MenuShowcase` share it, so both show the same.

### Gallery of Projects (`scripts/ui/open_project_panel.gd`)
- At the top the saved projects as `ProjectCard` tiles, newest first, after the **+** card, which emits `new_project_requested`. Below are the examples as strips. Both lists scroll on their own (`ProjectScroll`, `ExampleScroll`, made by `_make_card_scroll()`) and follow the focus. `SIZES` has their heights for each window size: the examples show nine whole strips and the top of the next one, so that the dialog keeps its size however many there are.
- The **+** card is as high as a project tile (`NEW_CARD_HEIGHT_PX`): without a saved project nothing else gives its row a height.
- A click on a card opens it, and so does Enter; the arrow keys choose. The name on a card (`<kind>ItemButton_<i>`) only shows the choice. The **+** card and the empty message are internal children, so the children of `ProjectList` are the saved projects.
- **Deleting:** **×** on a card asks first, with the focus on **Cancel**. Then the project and its picture are deleted for good, and `project_deleted` is emitted.
- **`ProjectPicture`** shows `<name>.thumb.png`, or a flat drawing of a board with the kinds of parts in the project (`component_ids` of `list_saved_projects()`).

### Loading Vignettes (`scripts/ui/loading_vignette.gd`)
- `LoadingVignette.play(tree, action, kind)` covers the window with a small flat scene, runs `action` behind its last picture, and fades away. The motion comes first because opening the workshop blocks for longer than a frame. It is a child of the root, so it outlives a scene change, and it takes all input. A second call while one plays does nothing.
- Kinds: `pin_header_solder`, `dupont_wire_dance`, `printer_nozzle_trace`. Without `kind`, `pick_kind()` takes them from a shuffled bag, never the same twice in a row. The way into the Enclosure Studio is always the printer.
- `VignetteStage` draws a scene from nothing but its progress (0 to 1), so tests can step through it. A slow frame counts as 1/30 s at most, so the motion is never skipped.
- **Headless,** `play()` runs `action` before it returns and adds no node, unless a test sets `LoadingVignette.animate_headless`.
- `Workshop.request_studio()` and `request_bench()` are what the buttons call. `enter_studio()` and `exit_studio()` switch at once.

### Surfaces & Glow
- Workshop surfaces get their material from `SurfaceTextures`. Draw textures on the calling thread (`FastNoiseLite.get_image()` → `ImageTexture`, fixed seed), never with `NoiseTexture2D`: its background thread can still run when a headless run quits.
- **Lighting modes:** `LightingBuilder.MODE_VALUES` has the bright `DAYLIGHT` and the evening `DESK_LAMP`; `Workshop.set_lighting_mode()` switches and stores it (`Settings.workshop_lighting`). The warm lamp is no brighter than the white one, so the glow rule below holds for both. The Studio has its own lights.
- Only emissive parts may glow. `LightingBuilder` sets the exposure so that a white part under the task lamp stays below `GLOW_HDR_THRESHOLD`; after changing a light, the exposure or the threshold, compare a windowed screenshot with glow on and off. A new glowing part needs an emission above `GLOW_HDR_THRESHOLD / TONEMAP_EXPOSURE` (about 2.9), and clearly more if it is only a few pixels wide.
- **Small motions on the bench** happen only for what the user does by hand, not for loading, Undo or placing from code. A placed part drops, squashes and springs back (`ComponentInstance.play_place_animation()`, 0.16 s), and a `PlacementRing` spreads under it: unshaded, no brighter than paper, no collider, frees itself. A new wire swings for 0.18 s (`WireInstance.play_settle_animation()`). Only visuals move; pins, colliders and the path are final from the start.
- DuPont connectors on wire ends are visual only: no collider, and two shared meshes, a socket and a plug. `WireInstance` asks `ComponentInstance.get_pin_plug()` for the place of the housing, its axis and its kind, and never looks at component IDs. A pin with `male_pin` gets a socket, pushed along the pin down to its plastic. Everything else gets a plug: housing flush on the surface, `PLUG_TIP_SIZE_MM.y` (1.2 mm) of metal in the hole or pad. The housing also takes in the solder joint of a pad.
- The wire leaves the back of its connector along the axis. From a horizontal pin it then turns up; on a part below a flipped board it hangs down first, but not into the mat. The path still starts at the pin itself, so saved wires are the same.
- A wire on an LED turns sideways above its sleeve, comes out from under the lens and only then rises. `WireInstance.find_exit_mm()` tries 32 directions and takes the shortest way that keeps clear of the other leads and the lens. Preview and wire use the same path (`make_ends()`, `compute_path_between_mm()`). On a flipped board the way out is mirrored.

### Input Map (defined in `project.godot`)

| Action | Key | Use |
|---|---|---|
| `move_forward` / `move_back` | W / S | First-person movement |
| `move_left` / `move_right` | A / D | First-person movement |
| `move_up` / `move_down` | E / Q | First-person vertical movement |
| `sprint` | Shift | Faster movement |
| `toggle_camera` | Tab | Switch Orbit ⇄ First-Person |
| `menu_back` | Esc | Release mouse / back (see below) |

Mouse buttons and wheel (orbit drag, zoom, pan) are handled directly in the camera script.

### Esc Behaviour (`Workshop.handle_escape()`)
One press does the first of these that applies:

1. **Save Project, Controls or Settings open** → closes that window. A pause overlay below it stays open.
2. **Parts drawer, wire colors, Tools menu or quick settings open** → closes it.
3. **A question of the code editor's tab strip open** (name of a tab, delete a tab) → closes the question.
4. **Typing in the code editor, a tab name or the serial input** → closes the code editor and releases the focus.
5. **Placement, move, wire preview, solder bridge, or a drag at the enclosure** → cancels it (a cancelled move or drag restores what was there before).
6. **First-Person with the mouse captured** → releases the mouse only.
7. **Pause overlay open** → closes it.
8. **Code editor open** → closes it.
9. **Oscilloscope in use** → puts it away. Its window and its probes stay.
10. **Multimeter active** → clears the probes; a second Esc leaves multimeter mode.
11. **Solder tool active** → returns to the Select tool.
12. **Otherwise** → opens the **pause overlay**: *Resume* / *Save Project* / *Save As…* / *Settings* / *Controls* / *Main Menu*.

In the **Enclosure Studio**, steps 1, 2 and 7 are the same. Instead of the others: typing → takes back what was typed and releases the focus; a drag → puts the shape back; a selected shape → selects nothing; otherwise → pause overlay.

### Pause Overlay, Settings and Controls Reference (`WorkshopHUD`)
- The menu button of the `TopBar` opens the pause overlay (`pause_requested` → `Workshop.open_pause()`). Only **Main Menu** inside the overlay leaves the workshop, after saving an open project (section 7, "Autosave").
- **Modal state:** `WorkshopHUD.is_modal_open()` is true for the pause overlay, the three windows above it and the `.stl` file dialog. While it is, the bench, the camera and all shortcuts except `F1` and `Esc` are off. Each window emits `modal_opened` and `modal_closed`; a new one also has to be added to `is_modal_open()` and `handle_escape()`.
- **Focus:** `_set_focus_scope()` limits keyboard focus to the topmost window. Without it, `Tab` reaches a text field behind the window, which then takes `Esc` and `F1` for itself.
- **`ControlsPanel`:** opened with `F1`, the **?** button at the top right, or **Controls** in the pause overlay. `F1` is ignored while typing and while Save Project, Settings or the `.stl` file dialog is open. Its rows are the constants `LEFT_COLUMN` and `RIGHT_COLUMN`: update them, and the table in `README.md`, whenever a control changes.

### Workbench Interaction Shortcuts & Collision Layers
- **Collision Layers (Strict):**
  - Layer `1` (`SURFACE_COLLISION_LAYER = 1`, mask `1`) = room/workbench/ESD mat surfaces (`Y = 753 mm` on ESD mat, `Y = 750 mm` on tabletop).
  - Layer `2` (`COMPONENT_COLLISION_LAYER = 2`, mask `2`) = placed `ComponentInstance` body colliders.
  - Layer `3` (`PIN_COLLISION_LAYER = 3`, mask `4`) = interactive pin `StaticBody3D` colliders (raycasted with higher priority than Layer `2` for pin hover & picking). Perfboard pads and breadboard holes have no colliders and are picked mathematically (section 5).
  - Layer `4` (`WIRE_COLLISION_LAYER = 4`, mask `8`, `WIRE_COLLISION_MASK`) = jumper wire trimesh bodies (`WireInstance`, `scripts/wiring/`).
- **Input Priority:** `WorkbenchInteraction` sits after `CameraRig` in the Workshop scene tree so its `_unhandled_input` executes first; component clicks, drags, placement, and simulation pushbutton clicks consume mouse input cleanly so Orbit drag never fights with component manipulation or UI clicks. All keyboard shortcuts in `CameraRig`, `WorkbenchInteraction`, and `Workshop` are guarded by `is_text_input_focused()` whenever a `LineEdit`, `TextEdit` (including the sketch editor's `CodeEdit`), or `SpinBox` holds focus.
- **Shortcuts:**
  - **Placement Mode:** Left-click (or release after drag from library) to place, `R` to rotate 90° around Y, Right-click or `Esc` to cancel.
  - **Selection & Manipulation:** Left-click component to select, `G` or LMB drag while selected to move across the workbench/ESD mat, `R` to rotate 90° around Y, `Ctrl+D` to duplicate selected component with a unique `instance_id` and snapped/clamped offset, `Delete` to remove selected component or wire.
  - **Tool Mode:** `1` Select tool, `2` Wire tool, `3` Solder tool, `C` toggle Select ⇄ Wire (`W` / `S` remain First-Person movement).
  - **Soldering:** `3` (or the HUD solder button). LMB click on a perfboard pad solders it, LMB drag along one row or column solders and joins every pad on the way (a bus), RMB removes the bridge or joint under the cursor, `Shift+RMB` removes the whole connected bus. Clicks on pads and bridges are consumed, so the camera never orbits. The Solder tool and the multimeter switch each other off, and starting the simulation returns to Select and locks the tool.
  - **Grid Snap:** `X` (or the HUD snap toggle + pitch selector) toggles grid snapping ON/OFF across `2.54 mm` (default), `1.0 mm`, and `5.0 mm` steps and shows/hides the procedural ESD mat grid overlay.
  - **Undo / Redo:** `Ctrl+Z` undo, `Ctrl+Y` / `Ctrl+Shift+Z` redo (also HUD `Undo` / `Redo` buttons). Ignored while typing in a text field / SpinBox, while simulating, or while Pause/Save modals are open; active placement/move/wire previews are cancelled first.
  - **Save:** `Ctrl+S` saves the open project, or asks for a name when there is none; `Ctrl+Shift+S` is **Save As…**. Both also work while typing and in the Enclosure Studio, but not while a modal is open. While `Ctrl` is held, `W` `A` `S` `D` do not move the First-Person camera.
  - **Live DC Simulation:** `P` (or the HUD play button) toggles Simulation ON/OFF (ignored while typing in `LineEdit`/`SpinBox` or while modals are open; `F5` and `Space` are not used). While simulating, editing/wiring is locked while Orbit/FP camera, pin voltage hover, clicking interactive tactile pushbuttons, and potentiometer controls (consuming the input so Orbit never jerks) remain active.
  - **Potentiometer (Simulation Mode):** LMB `+10%`, RMB `-10%`, `Shift+Scroll` `±5%` on the part; clicking also selects it. Plain Scroll always stays with Orbit zoom. The `InspectorPanel` **Wiper Position** slider works both while editing and while simulating (like the Temperature slider, an exception to the simulation lock).
  - **Temperature:** the `InspectorPanel` **Temperature (°C)** slider of a selected `sensor_ds18b20` works both while editing and while simulating.
  - **Distance:** the `InspectorPanel` **Distance (cm)** slider of a selected `sensor_hcsr04` works the same way.
  - **Select while simulating:** LMB on a `sensor_hcsr04`, `sensor_ds18b20` or `servo_sg90` selects it (`WorkbenchInteraction.is_live_selectable()`) and consumes the click, so its Inspector slider or status can be used without stopping. Every edit stays locked. A new part with live Inspector controls belongs in that function.
  - **Flip Board:** `F` (or the Inspector **Flip Board [F]** button) turns the selected perfboard solder side up and back. Works with the simulation or multimeter on; ignored while typing, while moving a part, or while modals are open.
  - **Multimeter:** `M` (or the HUD multimeter button) toggles it with the simulation on or off (ignored while typing or while modals are open). LMB on a pin places Red (+), then Black (-); RMB / `Esc` clears the probes, then exits. Clicks away from pins still orbit, press buttons or turn potentiometers.
  - **Oscilloscope:** `O` (or **Scope** in the Tools menu) opens its window and takes up the first free probe, with the simulation on or off. LMB on a pin clips CH1 to CH4 and REF in turn, or the one whose **Clip** button was pressed. RMB / `Esc` stops clipping. `O` again closes the window.

  - **Code Editor:** `K` (or the **Code** tile of the dock, or **Edit Code [K]** in the Inspector) opens and closes the code editor, with the simulation or multimeter on or off (ignored while typing or while modals are open).
  - **Stamp Mode:** started with **Circle**, **Rect** or **Vent** in the enclosure panel. LMB cuts an opening, `Esc` or RMB exits. See *Stamp Mode and Cutout List*.

### Grid Snapping, Visual Overlay & Precision Inspector (`WorkbenchInteraction`, `WorkbenchBuilder`, `InspectorPanel`)
- **Snapping Math & Scope:** `WorkbenchInteraction.snap_scalar_mm()` and `snap_xz_mm()` snap horizontal `(X, Z)` coordinates in mm to the active pitch (`2.54 mm` standard 0.1" DIP/breadboard pitch, `1.0 mm`, or `5.0 mm`) during interactive ghost placement, live move, and `Ctrl+D` duplication. Vertical resting elevation (`753.0 mm` on the ESD mat, `750.0 mm` on the wooden tabletop) and rotated footprint clamping inside workbench boundaries (`1400 × 700 mm`) are always enforced. Direct programmatic placement (`place_component_at_mm` / `place_component_with_id_mm`) and `InspectorPanel` `SpinBox` edits (`PosXSpinBox`, `PosZSpinBox`, `RotYSpinBox` arbitrary Y degrees) apply exact un-snapped mm/degree coordinates and immediately rebuild attached 3D wires.
- **Single-Mesh ESD Mat Grid (`ESDMatGrid`):** `WorkbenchBuilder` renders the visual grid as a single `MeshInstance3D` (`QuadMesh`, `900 × 500 mm` via `Units.mm_vec2()`, `SHADOW_CASTING_SETTING_OFF`, zero child meshes, zero collision bodies) at `Y = 753.2 mm` (`Units.mm(ESD_MAT_GRID_Y_MM)`) driven by a world-mm `ShaderMaterial` with `fwidth()` screen-space anti-aliasing and major/minor grid lines. Toggling Snap ON/OFF shows/hides `ESDMatGrid` and updates `grid_step_mm` in O(1) draw cost without touching Collision Layers 1–4.

### Undo / Redo System (`scripts/core/command_history.gd`, `class_name CommandHistory`)
- **Post-Apply Command Pattern:** `CommandHistory` (`RefCounted`) records `CommandHistory.Command` entries (`label`, `undo_fn`, `redo_fn`, optional `merge_key`, `state_before`, `state_after`) *after* a live edit has completed. The undo stack is capped at `DEFAULT_MAX_ENTRIES = 100` (dropping oldest entries); pushing a new command clears the redo stack, and no-op commands (`states_equal(state_before, state_after)`) or nested pushes while `_applying` is true are ignored.
- **ID-Only mm/deg Snapshots:** Because undo/redo frees and re-instantiates `ComponentInstance` and `WireInstance` nodes, closures never capture `Node` references—only stable `instance_id` / `wire_id` strings, `Vector3` positions in **mm**, `float` rotations in **degrees**, and wire `Color` values.
- **Edit Coalescing:** Rapid edits sharing a non-empty `merge_key` within `DEFAULT_COALESCE_WINDOW_MSEC = 800` ms (such as dragging/stepping Inspector `SpinBox`es or scrubbing the wire `ColorPickerButton`) merge into a single Undo entry (preserving the original `undo_fn`/`state_before` and adopting the latest `redo_fn`/`state_after`; returning to the start state drops the entry). Coalescing runs are explicitly closed via `seal()` on `SpinBox` focus exit / `Enter`, color picker popup close, or undo/redo.
- **Recorded Workbench Actions:** `Place Component`, `Duplicate Component`, `Move Component` (one entry on `confirm_move()`; live drag frames and `Esc`-cancelled moves record nothing), `Rotate Component`, `Edit Transform` (coalesced), `Delete Component` (restores exact `instance_id`, pose, and all attached wires with exact `wire_id`s and custom colors), `Add Wire`, `Delete Wire`, `Recolor Wire` (coalesced), `Adjust Potentiometer` (coalesced; also recorded while simulating, undoable after stopping), `Adjust Temperature` and `Adjust Distance` (the same for the DS18B20 and HC-SR04), `Change Resistance` (coalesced), `Toggle Switch`, `Toggle USB Power` and `Clear EEPROM` (never coalesced), `Bend Wire` (coalesced while the number of bends stays the same), the enclosure edits `Edit Enclosure` (coalesced per value), `Change Enclosure Preview`, `Change Enclosure Color`, `Seat Circuit in Box`, `Switch Enclosure Mode` and all edits of the Enclosure Studio (each stores all `EnclosureSettings` before and after), and the solder edits `Solder Pad`, `Desolder Pad`, `Add Solder Bridge`, `Solder Bus`, `Remove Solder Bridge`, `Desolder Bus` and `Clear Solder` (each stores the board's `instance_id` and the pad-ID snapshots before and after). Every `undo()` / `redo()` emits `history_applied`, triggering `Workshop` to recompute `CircuitGraph` short-circuit highlights and refresh `InspectorPanel`. Entries about the box have `Command.scope = SCOPE_ENCLOSURE`; inside the Enclosure Studio only these can be undone. Calling `Workshop.load_project()` or `WorkbenchInteraction.clear_workbench()` clears both Undo and Redo stacks.

## 5. Component Data JSON Schema (`data/components/*.json`)

Every electronic component is defined by a JSON file in `res://data/components/` validated by `ComponentData.from_dict()` and indexed by `ComponentRegistry`:

```json
{
  "id": "esp32_s3_devkitc",
  "name": "ESP32-S3 DevKitC",
  "category": "Boards",
  "description": "Short engineering summary.",
  "dimensions_mm": { "x": 62.7, "y": 12.0, "z": 25.4 },
  "model_path": "res://assets/models/boards/esp32_s3_devkitc.glb",
  "blockout_color": "#1A2639",
  "pins": [
    { "id": "3V3", "pos_mm": [-25.4, 12.0, -11.43], "type": "power" }
  ],
  "internal_nets": [
    ["RAIL_TOP_POS_L", "RAIL_TOP_POS_M", "RAIL_TOP_POS_R"]
  ],
  "simulation": {
    "type": "power_source",
    "voltage_v": 3.3,
    "logic_v": 3.3,
    "adc_max": 4095,
    "pin_voltages": {
      "3V3": 3.3,
      "5V": 5.0,
      "GND_1": 0.0
    }
  }
}
```

| Field | Required | Rules |
|---|---|---|
| `id` | Yes | Unique non-empty `snake_case` identifier |
| `name` | Yes | Human-readable display name |
| `category` | Yes | One of: `Boards`, `Breadboards`, `Displays`, `Sensors`, `Passives` |
| `description` | Yes | Non-empty description shown in tooltips |
| `dimensions_mm` | Yes | Object `{ "x", "y", "z" }` in mm, all values `> 0` (`y` = height standing on bench) |
| `model_path` | No | Optional `res://...` path ending in `.glb` or `.gltf` |
| `model_rotation_deg` | No | Optional `[x, y, z]` in degrees; turns the model before it is scaled to `dimensions_mm`, for files whose up axis is not Y (e.g. `[-90, 0, 0]` on `esp32_c3_supermini`). |
| `model_size_mm` | No | Optional `[x, y, z]` in mm, each at most `dimensions_mm`: the size the `.glb` is scaled to instead of `dimensions_mm`, so that its holes meet the pin grid (`breadboard_830`). |
| `blockout_color` | Yes | Valid hex color string (e.g. `#1A2639`) for procedural fallback & library swatch |
| `pins` | Yes, unless `perfboard_grid` or `breadboard_grid` is present | Array of `{ "id": String, "pos_mm": [x, y, z], "type": String }`; unique pin IDs; `type` in `power`, `gnd`, `gpio`, `i2c`, `spi`, `analog`. Optional `male_pin` `{ "length_mm": >= 0, "axis": [x, y, z] }` marks a pin that sticks out: `pos_mm` is its tip, `length_mm` the way from there down to the plastic of the header, and `axis` where it points (default up). `"male_pin": false` is the same as leaving it out and says that the pin is a socket: `pos_mm` is the mouth of the hole, where the housing of a DuPont plug stops. |
| `perfboard_grid` | No | Pad grid `{ "cols": 1–26, "rows": 1–99, "pitch_mm": > 0, "origin_offset_mm": [x, z] }` that generates every entry of `pins`, which must then be omitted. The grid is centered on the board; the optional `origin_offset_mm` moves its center. Pads must fit inside `dimensions_mm`. |
| `breadboard_grid` | No | Tie points of a solderless breadboard; generates all `pins` and `internal_nets`, which must then be omitted (see below). |
| `internal_nets` | No | Optional array of pin-ID arrays (`Array[Array[String]]`) declaring pins internally shorted inside the component (e.g., breadboard power rails, 5-hole terminal columns, tactile button pin pairs `["1A", "1B"]` & `["2A", "2B"]`). Every referenced pin ID must exist in `pins`, and each group must contain at least 2 unique pin IDs. Automatically unioned by `CircuitGraph` and `CircuitSimulator`. |
| `mount` | No | Makes the part pluggable into breadboards and perfboards (see Through-Hole Mounting). |
| `enclosure_cutouts` | No | Openings for an enclosure around the part, in mm (see below). |
| `panel_mountable` | No | `true` or `false`: whether the part can be fixed to the lid or a wall of an enclosure. Without it, `ComponentData.is_panel_mountable()` decides by the openings: yes when all of them have a kind of `PANEL_KINDS` (`display`, `button`, `led`, `shaft`, `switch`, `sound`). `true` needs `enclosure_cutouts`. `sensor_hcsr04`, `joystick_ky023`, `sensor_ldr`, `sensor_pir_hc_sr501`, `motor_dc_3_6v`, `ws2812b_strip_8` and `display_7seg_1digit` set it. |
| `mounting_holes` | No | Screw holes of a board, in mm (see below). |
| `specs` | No | What the data sheet says: limits, memory and texts about compatibility (see below). Without it a part has no limits and causes no hints. |
| `simulation` | No | Optional DC simulation metadata dictionary validated by `ComponentData.from_dict()` (see schema below). 100% backward-compatible: components omitting `simulation` remain valid passive/structural parts. |

**Optional `simulation` Object Sub-Fields:**

| Sub-Field | Used By `type` | Validation Rules |
|---|---|---|
| `type` | `led`, `rgb_led`, `button`, `resistor`, `potentiometer`, `joystick`, `ldr`, `pir`, `dc_motor`, `ws2812b`, `seven_segment`, `buzzer`, `oled_ssd1306`, `ds18b20`, `servo`, `hcsr04`, `power_source`, `battery`, `toggle_switch` | Non-empty lowercase string identifying electrical behavior in `CircuitSimulator` and interactive 3D visuals in `ComponentFactory`. |
| `color` | `led` | Valid hex color string (e.g. `"#ff2a2a"` on `led_5mm_red`) driving procedural LED dome albedo, emissive glow, and `OmniLight3D` color. |
| `forward_v` | `led`, `rgb_led` | Number `> 0` in Volts (e.g. `2.0`); per channel on `rgb_led`; minimum anode-to-cathode forward voltage `(V_A - V_K)` required to light the LED. |
| `resistance_ohm` | `resistor` | Number `> 0` in Ohms (e.g. `220` on `resistor_220`, `10000` on `resistor_10k`), the value until the user sets another one; series impedance edge between the resistor's two pins. |
| `capacitance_f` | `capacitor_electrolytic`, `capacitor_ceramic` | Number in farads inside the range of the part (1 µF to 10,000 µF, 10 pF to 10 µF), the value until the user sets another one. Pins `POS` / `NEG`, or `PIN1` / `PIN2`. |
| `max_resistance_ohm` | `potentiometer` | **Required.** Number `> 0` in Ohms (e.g. `10000`); total track resistance between `PIN_1` and `PIN_3`. The part must declare pins `PIN_1`, `WIPER`, `PIN_3`. |
| `max_resistance_ohm` | `joystick` | **Required.** Number `> 0` in Ohms: each of its two potentiometers. Pins `GND`, `VCC`, `VRX`, `VRY`, `SW`. |
| `resistance_dark_ohm`, `resistance_bright_ohm`, `default_light` | `ldr` | Optional numbers (defaults `1000000`, `500`, `0.5`): resistance at light level `0.0`, above 10 kΩ, and at `1.0`, below it, and the level until the user sets another one. Pins `PIN1`, `PIN2`. |
| `min_v`, `output_v`, `output_ohm`, `hold_time_sec` | `pir` | Optional numbers `> 0` (defaults `4.5`, `3.3`, `1000`, `3`): supply that it needs, voltage of a HIGH `OUT`, resistance behind `OUT`, and how long one motion keeps it HIGH. Pins `VCC`, `OUT`, `GND`. |
| `armature_ohm`, `min_v`, `nominal_v`, `nominal_rpm` | `dc_motor` | Optional numbers `> 0` (defaults `22`, `0.6`, `5`, `3000`): resistance of the winding, voltage below which it stands, and the speed at a voltage. Pins `POS`, `NEG`. |
| `led_count`, `min_v` | `ws2812b` | Optional whole number `1`–`8` (default `8`) and number `> 0` (default `3`): LEDs, and the supply that they need. Pins `VCC`, `GND`, `DIN`. |
| `common`, `forward_v`, `color` | `seven_segment` | `common` is only `"cathode"`; `forward_v` `> 0` and `color` as for `led`. Pins `A`–`G`, `DP`, `COM1`, and `COM2` joined to it in `internal_nets`. |
| `default_position` | `potentiometer` | Optional number `0.0`–`1.0` (default `0.5`); initial wiper position, `0.0` = at `PIN_1`, `1.0` = at `PIN_3`. |
| `common` | `rgb_led` | Optional, only `"cathode"` is supported. The part must declare pins `R`, `G`, `B`, `GND`. |
| `min_v` | `buzzer`, `oled_ssd1306`, `ds18b20`, `servo`, `hcsr04` | Number `> 0` in Volts; minimum `V_POS - V_NEG` (buzzer, default `2.0`) or VCC (OLED, DS18B20, servo and HC-SR04, default `3.0`) at which the part turns on. A `buzzer` must declare pins `POS`, `NEG`, typed `analog` or `gpio` so reversed wiring is not reported as a short; an `oled_ssd1306` must declare `GND`, `VCC`, `SCL`, `SDA`. |
| `default_temp_c`, `min_temp_c`, `max_temp_c` | `ds18b20` | Optional numbers in °C (defaults `25`, `-55`, `125`) within −55…125, `min < max`, default inside the range. The part must declare pins `GND`, `VCC`, `DQ`. |
| `default_distance_cm`, `min_distance_cm`, `max_distance_cm` | `hcsr04` | Optional numbers in cm (defaults `25`, `2`, `400`) within 2…400, `min < max`, default inside the range. The part must declare pins `VCC`, `TRIG`, `ECHO`, `GND`. |
| `default_angle_deg` | `servo` | Optional number `0`–`180` (default `90`); where the horn rests while no simulation runs. The part must declare pins `VCC`, `GND`, `PWM`. |
| `frequency_hz` | `buzzer` | Number `> 0` in Hz (default `2000`); tone pitch, limited to 20 Hz – 15 kHz. |
| `voltage_v` | `power_source`, `battery` | Number `> 0` in Volts (e.g. `5.0` on `power_supply_5v`, `3.3` on MCU boards); default positive rail voltage for `power`-typed pins not overridden in `pin_voltages`. |
| `logic_v` | MCU boards | Optional number `> 0` in Volts (default: `voltage_v`, then `3.3`). Level of a HIGH output and of `INPUT_PULLUP`; a pin reads HIGH from half of it, and `analogRead()` is full scale at it. |
| `pwm_hz` | MCU boards | Optional number `> 0` in Hz: frequency of `analogWrite()` as the oscilloscope shows it. 490 on AVR boards, 1000 on ESP32 and STM32. |
| `pwm_hz_by_pin` | MCU boards | Optional object `{ "<pin_id>": number > 0 }` for pins that differ, such as D5 and D6 of an Uno with 980 Hz. |
| `adc_max` | MCU boards | Optional whole number `1`–`65535` (default `4095`): what `analogRead()` returns at `logic_v`. Use `1023` for a 10-bit ADC. |
| `external_power` | MCU boards | Optional `{ "pin": "VIN", "min_v": 6.0, "max_v": 12.0 }`: a supply input that can run the board without USB. The pin must be a signal pin (`analog`), never `power`, and must not be in `pin_voltages`. See "Board Power" in section 6. |
| `pin_voltages` | `power_source`, `battery` | Object `{ "<pin_id>": float >= 0.0 }` mapping declared pin IDs in `pins` to explicit source voltages (`> 0.0` V positive rail, `0.0` V ground reference, e.g. `"3V3": 3.3`, `"5V": 5.0`, `"GND_1": 0.0`). |

**Optional `specs`:** facts from the data sheet, read through getters of `ComponentData`. All 36 parts have it. Every field is optional, and a wrong type or range rejects the file. Nothing in the code asks for a part ID: what a part can do follows from these fields.

| Sub-Field | For | Rules and use |
|---|---|---|
| `mcu`, `arch` | boards | Texts. `arch` also picks the sizes in `McuMemory.CORES`: `AVR`, `ARM`, anything else is an ESP32. |
| `clock_mhz`, `flash_kb`, `sram_kb`, `eeprom_bytes`, `max_pin_ma`, `max_total_ma` | boards | Whole numbers. Flash and SRAM are the budgets of a sketch, `eeprom_bytes` is `EEPROM.length()`. |
| `adc_bits` | boards | `10` or `12`. |
| `logic_v_tolerant_max` | boards | Highest voltage on a signal pin: 5.5 (AVR) or 3.6. Above it comes a `logic_mismatch` hint. |
| `pwm_pins` | boards | Arduino pin numbers with hardware PWM. Empty or omitted: every pin. |
| `vin_min_v`, `vin_max_v`, `notes`, `incompatible_notes` | boards | Shown in the Inspector and in tooltips. |
| `vcc_min_v`, `vcc_max_v` | modules | Supply range, min ≤ max. Outside of it come the hints about the supply. |
| `supply_pin`, `return_pin` | modules | Only where the pins are not called `VCC` and `GND`, as on the buzzer. |
| `signal_out_v`, `signal_out_pins` | modules | Pins that send at up to this voltage, or at the supply voltage if that is lower (`ECHO`, `DQ`). |
| `logic_v_max` | modules | Highest voltage on their signal pins. |
| `sram_overhead_bytes` | modules | SRAM that the library takes on the board. Shown only; the sketch is measured by `McuMemory`. |
| `voltage_v`, `r_int_ohm`, `max_current_ma` | supplies | Volts, internal resistance (`> 0`) and the current above which a loop is a short. With `r_int_ohm` the part is a supply between its two `pin_voltages` pins, see "Circuit Solver" in section 6. |
| `r_internal_ohm`, `v_range_v`, `i_limit_range_a`, `floating_output`, `cc_cv_protection` | bench power supply | A number `> 0` that the solver uses, two texts and two switches that the Inspector shows. The ranges that count are constants of `LabSupplyBehavior`. |
| `polarized`, `v_max_v`, `esr_ohm`, `capacitance_default_uf` | capacitors | `true` / `false`, then numbers `> 0`. The solver uses `esr_ohm`. The wrong way round, or above `v_max_v`, the part burns out. |
| `forward_v`, `v_reverse_max_v`, `max_current_ma` | diodes, LEDs | Numbers `> 0`. Above `max_current_ma` the part burns out. |
| `max_power_mw` | resistors, transistors | Whole number `> 0`. More heat than this burns the part out. |
| `type`, `hfe`, `v_be_v`, `v_ce_sat_v`, `max_collector_ma`, `v_ceo_max_v` | NPN transistors | The first three numbers make the `BjtModel`, the last two are limits. |
| `type`, `v_gs_th_v`, `r_ds_on_ohm`, `max_drain_a`, `v_ds_max_v` | MOSFETs | The first two numbers make the `MosfetModel`, the last two are limits. |
| `coil_v`, `coil_ohm`, `coil_max_v`, `pull_in_v`, `drop_out_v`, `contact_ohm`, `open_ohm`, `max_contact_a`, `switch_ms` | relays | Coil and contacts, see "Transistors and Relay" in section 6. `coil_max_v` and `max_contact_a` are limits. |
| `interface`, `badge`, `compatible_boards`, `incompatible_with` | modules | Texts. `badge` is the line in the parts drawer, which boards make from their numbers (`get_specs_summary()`). |

**Optional `enclosure_cutouts`:** openings that an enclosure needs around the part, for example at its USB connector. All values are mm. `EnclosureLayout` places them in the walls of a box. 28 parts have them; only `breadboard_830`, `perfboard_50x70`, `power_supply_bench`, `resistor_10k` and `resistor_220` do not.

```json
"enclosure_cutouts": [
  { "kind": "usb", "shape": "rect", "face": "front", "pos_mm": [0.0, 3.5, 12.7], "size_mm": [9.0, 4.0] },
  { "kind": "led", "shape": "circle", "face": "top", "pos_mm": [-5.0, 12.0, 2.0], "diameter_mm": 3.0 }
]
```

- `kind`: optional, what the opening is for: `usb`, `power_jack`, `display`, `button`, `led`, `shaft`, `switch`, `sensor`, `sound`, `servo`, `battery` or `mounting` (a screw hole). The key is missing in `ComponentData` when it is not in the file.
- `shape`: `rect` or `circle`. `face`: `front` (+Z), `back` (−Z), `right` (+X), `left` (−X), `top` (+Y) or `bottom` (−Y).
- `pos_mm`: center of the opening in the same coordinates as the pins. It must lie inside `dimensions_mm`.
- `size_mm` (`rect` only): two numbers `> 0`. The first runs along X, or Z on the left and right. The second runs along Y, or Z on the top and bottom.
- `diameter_mm` (`circle` only): number `> 0`.
- `through_mm`: optional number `> 0`, for a part that itself fits through its opening, such as the lens of an LED (5 mm). On the lid or a wall it goes that far into the hole, but never past the outer surface.
- One wrong entry makes the whole component invalid, with the index in the message. `ComponentData.enclosure_cutouts` is empty when the field is omitted, `null` or `[]`.
- **The first entry** decides which side of a part looks out when it is fixed to an enclosure (`get_panel_cutout()`), and its `pos_mm` how far out the part sits. Only openings on that side are cut then.
- **Sizes:** an opening fits the drawn part closely, and the printing clearance is added later. Openings for sockets are 0.5–1.6 mm larger than the metal. When the model of a part changes, change its openings too. `test_enclosure_generator` checks that each opening has a sensible size and lies at the part, but does not measure it on the meshes.

**Optional `mounting_holes`:** screw holes of a board, `{ "diameter_mm": > 0, "positions_mm": [[x, z], ...] }`, relative to the middle of the part. Each hole must be inside the outline and must not overlap another. `ComponentData.mounting_holes` holds `Vector2` positions, or is empty. `perfboard_50x70` has four, 3.2 mm wide at (±21.5, ±31.5). `PerfboardBehavior` draws them from its own constants, so change both together. `test_enclosure_generator` checks the values of the part file.

- **Starter Component Library (41 Components, 6 of them programmable boards):** `arduino_nano`, `arduino_uno`, `battery_9v`, `battery_aa_1v5`, `breadboard_830`, `button_tactile_6mm`, `buzzer_piezo_5v`, `capacitor_ceramic`, `capacitor_electrolytic`, `diode_1n4007`, `display_7seg_1digit`, `display_7seg_4digit_tm1637`, `esp32_c3_supermini` (`.glb` + 16 aligned header pins), `esp32_s3_devkitc`, `esp32_wroom_32` (`.glb` + 38 aligned header pins), `joystick_ky023`, `lcd_16x2_i2c`, `led_5mm_red`, `led_5mm_rgb`, `led_matrix_8x8`, `mosfet_n_irlz44n`, `motor_dc_3_6v`, `oled_ssd1306_096`, `perfboard_50x70`, `potentiometer_10k`, `power_supply_5v`, `power_supply_bench`, `relay_5v_spdt`, `resistor_10k`, `resistor_220`, `sensor_ds18b20`, `sensor_hcsr04`, `sensor_ldr`, `sensor_pir_hc_sr501`, `servo_sg90`, `stm32_bluepill`, `switch_toggle`, `tft_spi_160x128`, `transistor_npn_2n2222`, `ws2812b_ring_12`, and `ws2812b_strip_8`.
- **Local Origin Convention:** `(0, 0, 0)` is the **bottom-center** of the component (`y = 0` rests flush on the ESD mat at `753 mm` or tabletop at `750 mm`). All `pos_mm` pin coordinates are relative to this bottom-center origin.
- **`.glb` Loading & Procedural Fallback (`ComponentFactory`):** If `model_path` exists on disk (imported via `ResourceLoader` or dropped raw at runtime via `GLTFDocument`), it is loaded, scaled to match `dimensions_mm` via `Units.mm_vec()`, and aligned to bottom-center `(0, 0, 0)`. Otherwise the part's behavior builds its procedural model (see Detailed Part Models in section 4), under the node `ProceduralBlockout`.

### Breadboards (`breadboard_grid`)

- **Holes:** `breadboard_830` generates 830 pins: `A1`–`J63` (typed `gpio`) and four rails of 10 × 5 holes, `RAIL_TOP_POS`, `RAIL_TOP_NEG`, `RAIL_BOT_NEG`, `RAIL_BOT_POS` (`power` / `gnd`), named `<rail>_1` to `<rail>_50`. Holes 2, 25 and 49 keep their older names `_L`, `_M` and `_R` (`rail_hole_names`) and have no number, so saved projects still load.
- **Position:** every hole sits on a hole of the `.glb` and matches the letters and numbers printed on it: row A at the front, row J at the rear, minus rails inside, plus rails outside. Columns and rows are 2.54 mm apart; the two rails of a pair are 1.85 mm apart, as on the model.
- **Nets:** 126 columns of 5 (`A`–`E` and `F`–`J`) and 4 full-length rails, as ordinary `internal_nets`.
- **Picking:** same as for perfboards, without a single pin collider: `ComponentInstance.pick_grid_pin()` meets the ray with the top face and `ComponentData.find_breadboard_hole_at_mm()` rounds to the nearest hole. `has_pin_grid()` is true for both kinds of boards. Without the `.glb`, one `MultiMeshInstance3D` draws the holes.
- The Inspector shows a short summary instead of 830 pin rows.

### Perfboards (`perfboard_grid`)

- **Pads:** `ComponentData.from_dict()` generates pads named column letter + row number (`A1` at the rear left, `L16` at the front right on `perfboard_50x70`). They are always typed `analog`, so unused pads never report a short, and they are isolated from each other.
- **Rendering:** `PerfboardBehavior` draws the pads with one `MultiMeshInstance3D` per face (`PadRingsTop`, `PadRingsBottom`), all from one ring mesh. The printing of both faces is a single mesh that lies below the rings and stays clear of pads and solder. There are no per-pad nodes and no Layer `3` bodies.
- **Layers:** nothing on a face of the board may share a plane, or it flickers from shallow angles. Above each face: printing and rings of the mounting holes 0.04 mm (`PartMesh.MARK_OFFSET_MM`), holes 0.06 mm (`HOLE_OFFSET_MM`), pads 0.08 mm (`PAD_OFFSET_MM`). Both faces are the same, and the flip turns the whole stack.
- **Selection outline:** its lower side is `OUTLINE_SUNK_MM` (0.3 mm) below the part and never on the bench. `ComponentBehavior.get_outline_bottom_mm()` moves it down for a flipped board, whose solder side needs the space of the outline as well.
- **Picking:** `ComponentInstance.pick_perfboard_pad()` (`pick_grid_pin()` for both board kinds) intersects a ray with the face that points up and rounds to the nearest cell (within half a pitch). `WorkbenchInteraction.raycast_pin_ray()` returns the closest of pin colliders and pads; a part in front of the board hides the pads behind it. Use `ComponentInstance.has_pin()` to ask whether something can attach to a pin, not `get_pin_collider()`.
- **Flip Board:** `WorkbenchInteraction.set_board_flipped()` lifts the board `35 mm` and turns `VisualRoot`, `SelectionOutline`, `CollisionBody` and the pads 180° about local X, then rebuilds wires and emits `board_flip_changed`. The turn is about the board's local X axis, so rows mirror and columns stay. The instance node itself never moves, so `get_position_mm()` / `get_rotation_deg()` keep the resting pose. Move, Rotate and Inspector transform edits are refused while flipped. The state is a view: not saved, not undoable.
  - **Animation:** `is_board_flipped()` changes at once; the board turns in 0.24 s (`_flip_progress`), or immediately when headless or with `instant = true`. Visuals, outline, collider and pads share one pose, so picking always matches what is drawn. Each step emits `board_pose_changed`, on which wires and probes are updated. A new flip starts from the current pose. Halfway the board rises a little above the 35 mm so that its edge clears the bench.

### Through-Hole Mounting (`PinMounting`, `MountLeads`)

```json
"mount": { "leads": "wire", "standoff_mm": 0.0, "footprint_mm": { "1A": [-2.54, -3.81] }, "exclude_pins": ["SWDIO"] }
```

- **Schema:** `leads` is `wire` or `header`. `standoff_mm` is the gap between board and part. `footprint_mm` is optional and lists `[x, z]` of legs that are not straight below their pin. `exclude_pins` is optional and names pins that do not go into a hole, such as the upright `ICSP` header of the Nano and the horizontal `SWD` header of the Blue Pill (`get_mount_pins()` returns the others). All legs together must lie on the 2.54 mm pitch (± 0.05 mm), or the part is invalid. `pos_mm` stays the point where wires attach, so adding `mount` never moves a saved wire.
- **Boards on legs:** `legs_mm` (header only) is the length of the pins below the plastic strip. Such a board stands on them at the bench, so its PCB starts at `get_mount_underside_mm()` = `legs_mm` + `standoff_mm`. `BenchLegs` draws them, or splits them off a `.glb`. When the board is plugged in, the legs of `MountLeads` replace them, the PCB ends up `standoff_mm` above the board, and outline and collider start at the strip.
- **Optional pins:** `optional_pins` (header only) names pins that may end up where the board has no hole. Those legs are cut off below the strip and make no contact. The others all need a hole.
- **Mountable (25):** both resistors, both LEDs, both capacitors, diode, both transistors, relay, button, toggle switch, buzzer, potentiometer, OLED, DS18B20, HC-SR04, joystick, photoresistor, motion sensor, `esp32_c3_supermini` (the first two pins per side at its USB end, `5V` and `GND` among them, are optional, so the connector can reach over the pads towards a wall), `arduino_nano` (15 holes long, so on a perfboard only lengthwise), `stm32_bluepill`, `esp32_s3_devkitc`. The last two are longer than the pad field of `perfboard_50x70`, so they only fit the breadboard. `esp32_wroom_32` fits both: its model has 19 pins per side in rows 25.4 mm apart. All 38 go into the breadboard. The perfboard has 16 rows, so the last four pins per side at the USB end (`5V` among them) are optional there; wires can still go on their top pads. The supplies and the servo have no legs, and the Arduino Uno stands on the bench: its headers are sockets.
- **Footprints that differ from the wire anchors:** `button_tactile_6mm` (± 2.25 / ± 3.0 mm becomes ± 2.54 / ± 3.81 mm) and `led_5mm_rgb` (four legs in line, 2.54 mm apart).
- **Trench:** rows E and F are nominally 7.62 mm apart for DIP parts, but 6.47 mm in the model; the gaps to the rails differ too. `PinMounting` therefore takes the hole nearest to each leg, centers the part between them and bends the legs by at most `MAX_LEAD_BEND_MM` (0.65 mm). Holes are never moved.
- **Finding a seat:** `PinMounting.find_seat()` returns the holes and the pose, or a translated reason: a leg without a hole, an occupied hole, or a flipped board. A part never jumps to other holes than those it is held over. Only legs occupy holes; a wire may share a hole with one. Bodies are not checked against each other.
- **Binding:** a mounted part stays a sibling of its board. It holds the board's `instance_id` and a pin ID → hole ID map (`get_mount()`, `get_mount_host()`, `get_mounted_parts()`). Its pose is always computed from the board and the holes, which keeps moves, Undo and files exact.
- **Editing:** placing, `G`, drag, `R` and the Inspector all go through `find_seat()`. While held, the part snaps into the holes with its legs shown, or turns red. A click there shows the reason and keeps the part in hand; a drag that ends there goes back. One click on a SpinBox arrow moves a mounted part by one hole. Away from boards the part is free. Changes emit `mounts_changed`.
- **Contacts:** `CircuitGraph.get_mount_contacts()` pairs each leg with its hole where `has_pin_contact()` is true: always on a breadboard, only on soldered pads of a perfboard. Graph, simulator and multimeter all use it. While simulating, an unsoldered pad with a leg reads `Floating (Unsoldered)`, and so does the leg.
- **Moving a board:** `follow_host()` moves the mounted parts, and all wires of board and parts are rebuilt on every step.
- **Flip:** mounted parts turn with the board, also during the animation. Only their node transform changes; `get_position_mm()` and `get_rotation_deg()` keep the resting pose. They cannot be moved or rotated (`is_pose_locked()`), and `F` on a mounted part flips its board. Parts below a flipped board never hide its pads from the solder tool, wires or probes, and legs have no colliders.
- **Duplicate:** the copy of a mounted part is free and lies on the bench beside the board. The copy of a board has its solder but none of its parts.
- **Delete:** the parts of a deleted board drop onto the bench below and keep their own wires. Undo restores the board, all mounts and wires with their IDs. The flipped view is not restored, as for a board without parts.

### Soldering (`scripts/soldering/`)

- **State:** each perfboard `ComponentInstance` owns a `SolderData` (`get_solder()`, `null` on other parts) with `soldered_pads` and `solder_bridges`. A bridge joins two 4-way neighbors in either order; both of its pads are always soldered. Desoldering a pad removes its bridges, removing a bridge keeps its pads.
- **Tool (`Tool.SOLDER`):** `3` or **Sldr [3]**. LMB press starts a stroke (`begin_solder_stroke()`) and release ends it (`finish_solder_stroke()`): the same pad solders it, a pad in the same row or column solders the whole straight line and bridges each consecutive pair (`SolderData.get_line()`, `add_line()`), and a diagonal or another board is rejected with a message. A one-step line is recorded as `Add Solder Bridge`, a longer one as `Solder Bus`. RMB cancels a stroke, else removes the bridge under the cursor, else desolders the pad. `Shift+RMB` on a soldered pad or a bridge removes everything reachable from it through bridges (`get_bus()`, `Desolder Bus`); beside the board it still pans the camera. `Esc` cancels the stroke, then returns to Select, without opening Pause. Simulation (`P`) leaves the tool and locks every solder edit; the Solder tool and the multimeter switch each other off.
- **Editing:** always go through `WorkbenchInteraction` (`solder_pad()`, `desolder_pad()`, `add_solder_bridge()`, `add_solder_bus()`, `remove_solder_bridge()`, `desolder_bus()`, `clear_solder()`), which redraws the meshes, records Undo and emits `solder_changed`. A mouse stroke is applied on release, so one stroke is one Undo entry. Duplicate and delete + undo carry the solder through `get_solder_snapshot()` / `apply_solder_snapshot()`.
- **Rendering:** `SolderVisuals` is created on first use under the board's `VisualRoot`, so it follows moves, rotation and the flip. It has one `MultiMeshInstance3D` each for fillets and bridges (bottom side) and wick rings (top side), and no colliders. The translucent preview (two more MultiMeshes, one instance per pad and bridge on the line) and the iron tip are drawn on the side that faces up.
- **Picking:** `raycast_solder_ray()` returns the pad and the bridge under the ray. Bridges can only be picked with the solder side up. Pins of other parts are ignored.
- **Wire contact:** perfboard holes have no spring clips, so a wire end only touches its pad while the pad is soldered. `ComponentInstance.has_pin_contact()` decides this (always true on other parts) and `WireInstance.get_contact_keys()` returns the ends that touch; `CircuitGraph` and `CircuitSimulator` join a wire's two pins only when both do. Two wires in one unsoldered pad stay apart. A half-loose wire belongs to the net of the end that touches, a wire loose at both ends to none. While simulating, the HUD badge shows `Floating (Unsoldered)` for a wired but unsoldered pad.
- **Electrical:** each bridge is a 0 Ω connection, so a chain of bridged pads collapses into one Union-Find supernode. `ComponentInstance.get_joined_pin_groups()` returns `internal_nets` plus the bridges, and both `CircuitGraph` and `CircuitSimulator` union it; use it instead of reading `internal_nets` directly. `solder_changed` makes `Workshop` call `refresh_circuit_graph()`, so shorts and the multimeter update with every edit, undo and redo.
- **Saving:** solder is stored per perfboard in project files (section 7).

### Enclosures at a Glance

From the part files to the print bed. All steps work in mm; only the preview converts to Godot units.

| Step | Class | Notes |
|---|---|---|
| Openings | `enclosure_cutouts` in the part JSON | 31 of 36 parts: USB, power jack, display, LED, button, switch, shaft, sound, sensor, servo, battery, mounting |
| Holes for screws | `mounting_holes` of `perfboard_50x70` | (±21.5, ±31.5) mm, 3.2 mm wide |
| Sizes | `EnclosureParams` | walls, padding, clearance, standoffs, lip, vent slots; every value is limited |
| Layout | `EnclosureLayout` | which parts go in, outer size, openings with clearance, standoffs, warnings; no box with a breadboard |
| Solids | `EnclosureMeshBuilder`, `PolygonTriangulator` | base and lid, counter-clockwise from outside, corners on whole 0.001 mm |
| Drawing | `to_array_mesh()`, `EnclosurePreview` | clockwise for Godot, flat shading (smooth on round corners and round holes in the lid), matte filament colors, no colliders |
| Check | `EnclosureMeshValidator` | nothing is written that is not a closed solid of the right size |
| Files | `StlExporter` | binary `.stl`, right-handed with Z up, lowest point at Z = 0, lid turned onto its outer side |
| Circuit in the box | `ComponentInstance.set_seat_lift_mm()` | only drawn higher: saved poses stay at 753 mm, clicks go through the lid, walls and lid stop the light of the LEDs |
| Editing with the mouse | `EnclosureGizmo`, `PanelDrag`, `EnclosureGhost` | walls, lid and the parts on them; see *Dragging Walls, Lid and Parts* |
| Parts on the lid and walls | `PanelMount`, `ComponentInstance.set_panel_pose()` | also only drawn there; see *Parts on the Lid and Walls* |
| Own openings with the mouse | `CutoutStamp`, `EnclosureCutoutSection` | see *Stamp Mode and Cutout List* |
| Saving | `EnclosureSettings` | optional `enclosure` in project files, one entry in Undo per edit |

The next seven sections have the details.

### Enclosure Layout (`scripts/enclosure/`)

Works out a printed box around a perfboard. Only numbers in mm, no nodes or meshes. The meshes are in the next section. Parts with `ComponentData.is_bench_equipment()` (the bench power supply) are left out before anything is measured, wired or not.

- **`EnclosureParams`:** `wall_thickness_mm`, `floor_thickness_mm`, `lid_thickness_mm` (2.4, 1.6–5), `padding_mm` (4, 2–20), `clearance_mm` (0.4, 0.1–1.2), `standoff_height_mm` (6, 3–20), `standoff_outer_d_mm` (6, 4–10), `standoff_hole_d_mm` (2.4, 1.6–4, and always 1.6 less than the outside), `lid_lip_height_mm` (3, 1.5–6), `lid_style` (`snap_lip` or `flat_screw`) and `vent_slots` (off). Setters clamp. `from_dict()` keeps the default for values that are missing or of the wrong type.
- **Since v0.6.5** (`NEW_KEYS`; `to_dict()` has them only when they are not the default):
  - `corner_style` (`sharp`, `chamfer`, `fillet`) and `corner_radius_mm` (3, 1–8), see *Corners* below.
  - `expand_left_mm`, `expand_right_mm`, `expand_front_mm`, `expand_back_mm`, `expand_top_mm` (0, −18 to 150) move one wall or the lid outward. A negative value stops where 2 mm (the lowest `padding_mm`) are left between the wall and the parts.
  - `manual_cutouts`, see `EnclosureCutouts`: `{ "id", "face", "shape", "u_mm", "v_mm" }` with `diameter_mm` (`circle`), or `width_mm` and `height_mm` (`rect`, `vent_grid`), and for a vent `slot_count`, `slot_width_mm`, `slot_pitch_mm`. `u_mm` / `v_mm` are those of `PanelMount`. Set a new list to change it: the setter checks it.
  - `hidden_cutout_keys`: keys `<instance_id>:<index in enclosure_cutouts>` of openings that are not cut.
- **`EnclosureLayout.solve(project, registry, params)`** takes a dictionary of `ProjectSerializer.serialize_state()` or of a project file. The result has `eligible`, `warnings`, `cavity_size_mm`, `outer_size_mm`, `board_pos_mm`, `parts`, `panel_parts`, `cutouts`, `floor_cutouts`, `auto_cutouts` and `standoffs_mm`.
- **Coordinates:** the origin is the middle of the underside of the box. X and Z run along the axes of the perfboard, so the box is the same however the circuit lies on the bench.
- **Walls:** `inner_min_x_mm`, `inner_max_x_mm`, `inner_min_z_mm` and `inner_max_z_mm` are the insides of the walls, from the middle of the **perfboard**; `inner_max_y_mm` is the underside of the lid, from the underside of the box. Moving one wall changes only its own value. The box and its origin get a new middle, so `board_pos_mm` and `standoffs_mm` change together: seen from the perfboard, nothing but that wall moves.
- **Corners:** `corner_r_mm` is the real size of the four upright outer corners, 0 for sharp ones. The inside of the walls and the lip have the same middle and a radius smaller by the wall thickness and the clearance (`get_inner_corner_r_mm()`, `get_lip_corner_r_mm()`), and are sharp where nothing is left. Where the perfboard, a standoff or a part in the box would touch a corner, all four become smaller, with the warning `corner_reduced`.
- **Room for openings:** `get_safe_areas(face)` has the areas in which an opening may be. With corners, a wall loses the radius at both ends, and the lid has two areas across each other that leave out its four corners.
- **Limits of moved walls:** `applied_expand_mm` has how far each face is really moved, `least_expand_mm` the lowest value it can have before it runs into the perfboard, a standoff, a part in the box or a panel part. A value below the limit stays in `EnclosureParams`, and the layout uses the limit.
- **Eligible** is a project with a perfboard and without a breadboard. With several perfboards, the first one counts.
- **Which parts:** those mounted on the perfboard, those wired to it (directly or through other parts) with a gap of at most 60 mm, and any other within 25 mm. A wired part farther away stays out with the warning `part_too_far`.
- **Heights:** a mounted part is at floor + standoff + its seat on the perfboard, taken from its holes. A part beside the board stands on the inner floor. An opening is at the height of its part + its own `pos_mm.y`.
- **Height of the lid:** the highest part + `padding_mm` (at least `lid_lip_height_mm` when the lip reaches over the parts at the walls). It is higher when the lip of the lid (`lid_lip_height_mm + clearance_mm`) would otherwise reach into a side opening.
- **Openings** are `2 * clearance_mm` larger than in the JSON and ready to cut: inside of their face, at least 0.8 mm apart, and clear of the lip (`clearance_mm` + 1.6 mm from the inside of the wall). An opening that does not fit is made smaller, or left out when less than half of its width or height remains. Openings that overlap become one rectangle.
- **`setback_mm`** of an opening is the distance from the inside of the wall or lid to the part.
- **`keys`** of an opening are the keys of everything that is in it: `<instance_id>:<index>`, or `manual:<id>` for one of the user. `auto_cutouts` lists the openings of all parts with `key`, `kind`, `face`, `name` and `is_hidden`, also those that are hidden, and `shape` and `size_mm` when it can be cut.
- **Openings of the user** are exactly as large as asked for, without clearance, and go through the same checks as all others. The slots of a vent come last: those that would run into another opening are left out, with `cutout_overlap`.
- **Warnings** are `{ "code", "message", "instance_ids" }` with a translated message: `no_perfboard`, `has_breadboard`, `extra_perfboard`, `part_too_far`, `cutout_skewed` (a side opening of a part more than 5° off the walls), `cutout_edge`, `cutout_lid_lip`, `cutout_overlap`, `cutout_standoff`, `port_too_deep` (a `usb` or `power_jack` more than `MAX_PORT_RECESS_MM` = 6 mm behind the inside of its wall, one warning per part and kind, not for hidden openings), `panel_no_room` and `panel_too_deep`, see below, and `corner_reduced`.
- **Not checked:** whether parts in the box run into each other or stand in front of an opening, and the room for wires.

### Parts on the Lid and Walls (`PanelMount`)

A part can be fixed to the inside of the lid or a wall instead of standing on the bench: `oled_ssd1306_096`, `button_tactile_6mm`, `switch_toggle`, both LEDs, `potentiometer_10k`, `sensor_hcsr04`, `buzzer_piezo_5v`, and every later part that is `is_panel_mountable()`. **Mount to Enclosure Face** in the Inspector puts it there, and it can be dragged along its face with the mouse.

- **State** of each `ComponentInstance` (`get_panel_mount()`): `{ "enabled", "face", "u_mm", "v_mm", "rot_deg" }`. `face` is `top`, `front`, `back`, `left` or `right`. On the lid, u is X and v is Z from the middle of the perfboard. On a wall, u is X (Z on the left and right) from there and v the height above the inner floor. `rot_deg` has steps of 90° and turns counter-clockwise around the outward normal, seen from outside.
- **Editing:** `WorkbenchInteraction.attach_to_panel(part, face, u_mm, v_mm, rot_deg)` attaches, moves and turns, `detach_from_panel(part)` takes it off. A part that is plugged into a board, or that cannot go there, is refused with a notice. Both are locked while simulating. For the mouse, see *Dragging Walls, Lid and Parts*. `panel_mount_changed` makes the workshop solve and draw the box at once.
- **Inspector section** (`InspectorPanelMount`): place (**Bench (Off)**, lid, four walls), **Rotate 90°** and **Detach**. Shown for a mountable part that is not plugged in while there is a box, and for every part that is fixed to one.
- **Choosing a place:** `Workshop.mount_to_face(part, face)` asks `EnclosureLayout.find_free_panel_place()` for the place nearest to the middle of the face that is clear of other openings and panel parts, first with 0°, then with 90°. Without such a place nothing changes and a notice says so.
- **Only a view.** `set_panel_pose()` draws the part at the box, `get_position_mm()` and `get_rotation_deg()` stay those of the bench. Taking it off, or preview **Off**, gives back exactly the same transform. While it is drawn there, its pose is locked (`is_pose_locked()`).
- **Turn:** `PanelMount.get_basis()` brings the side with the first opening to the outward normal of the face, then adds `rot_deg`. All results are whole quarter turns. The plane of the opening lies on the inner surface, so a display is flush, and a shaft or lever goes through. An LED goes into its hole (`through_mm`), and its lens ends flush with the outside. A button cap ends at the inner surface, one wall thickness inside of the hole, because the body of the button does not fit through it.
- **No feedback:** the size of the box comes from the perfboard and the parts that stand in the box. Panel parts come after that and never change it. u / v are limited so that the body and its openings stay inside `get_safe_area(face)`; the state keeps what was asked for, `panel_parts` has the real place.
- **Room:** `panel_no_room` when the part is larger than the free part of its face, `panel_too_deep` when it reaches farther into the box than up to the next part, the perfboard or the other side. It is drawn and cut anyway.
- **Drawing:** `EnclosurePreview.get_panel_pose()` gives the pose in the world. In `EXPLODED` the parts on the lid go up with it. In `BASE_ONLY` they stay where the lid would be. They stay on the box when **Seat Circuit in Box** is off.
- **Wires** follow in the same frame. On a panel the connector sits on the back of the part and points into the box, and the arch is at most 6 mm high (`WireInstance.PANEL_ARCH_MM`), so that it stays below the lid.
- **Flip Board** is refused while parts are drawn on the enclosure of that board, and showing the box turns a flipped board back.
- **Light:** as in the box, an LED on a panel only shines through openings.
- **Saved and undoable:** see `panel_mount` in the project file. Attach, detach, drag and turn are one entry in Undo each, with the state before and after; the pose on the bench is not part of it. Deleting a part and Undo keep the state.

### Enclosure Mesh, Preview & Panel (`scripts/enclosure/`, `scripts/ui/enclosure_panel.gd`)

- **`EnclosureMeshBuilder.build(layout)`** makes two closed solids as triangle lists in mm: `base_triangles_mm` (floor, walls and four standoffs in one piece) and `lid_triangles_mm` (plate and lip in one piece). They use the coordinates of the layout. Both are empty when the layout is not eligible.
- **Winding:** the lists are counter-clockwise seen from outside, as `.stl` files need it. Godot draws clockwise faces, so only `to_array_mesh()` turns each triangle into (v0, v2, v1) and converts to units with `Units.mm_vec()`. Nothing else may flip or scale them.
- **How it stays closed:** all outlines are whole numbers of 0.001 mm. Each flat face is one polygon with holes, cut into triangles by `PolygonTriangulator` (holes joined to the outline, then ear clipping, in exact integers). The walls of an opening use the same corners as the hole in both faces, so every edge has exactly two triangles.
- **Corner styles:** `sharp`, `chamfer` (one flat strip) and `fillet` (8 strips) change only the four upright corners. The top of the lid and the underside of the base keep square edges and print without supports. The strips touch the arc with the radius from outside (`get_corner_offsets_um()`), because only then are two corners around the same middle exactly as far apart as their radii: the wall keeps its full thickness and the lip its even gap. So a chamfer takes **0.586 x `corner_radius_mm`** from each side, not the whole radius. With whole radii as legs, wall and gap would shrink to 0.71 of their size.
- **Sharp boxes** have exactly the same triangles as in v0.6.0 (checked with a hash over 42 boxes).
- **Drawn normals:** `to_array_mesh()` turns the normals of the strips of round corners, and of round holes in the lid, so that they look round. Straight walls stay flat, and the triangles for `.stl` files are not touched.
- **Circles** have 32 sides. Openings end 0.1 mm before the inner floor and the lip (`EDGE_GAP_MM`), because two faces that meet in one line would not be a closed solid. Between round corners of the lid, the area with room for the opening and this gap is taken.
- **The floor is solid.** `floor_cutouts` (battery hatch, screw holes of the Uno) are skipped on purpose in this version. The screw holes in the standoffs are blind and end 1.2 mm above the underside.
- **Vent slots** (`get_vent_slots_mm()`) are a grid of at most 4 x 8 slots of 14 x 2 mm in the lid. A slot too close to an opening or the lip is left out.
- **`EnclosureMeshValidator.validate(triangles_mm, expected_mm)`** pairs all half-edges and returns `watertight`, `open_edges`, `non_manifold_edges`, `degenerate_triangles`, `signed_volume_mm3`, `shells`, `bounds_mm`, `bounds_ok` (0.05 mm), `triangles` and `vertices`. A flipped triangle counts as non-manifold edges, a missing one as open edges. Anything that is exported must pass it.
- **`EnclosurePreview`** (child of the workshop) draws the box: `OFF`, `TRANSLUCENT` (with outlines), `BASE_ONLY`, `EXPLODED` (lid 45 mm higher) and `SOLID`. It has no colliders at all, so picking never notices it. Materials are matte (roughness 0.78) without emission.
- **Colors:** `COLOR_PRESETS` has `matte_charcoal`, `lab_white`, `signal_amber` and `deep_slate` (default), each with a slightly darker lid. `set_color_preset()` only changes materials. No color channel is above 0.8, so nothing reaches the glow threshold under the task lamp.
- **Pose:** the box turns with the perfboard and its underside stands at the height of the board on the bench. The circuit is drawn higher, inside of it (see *Circuit in the Box*).
- **Updates:** the workshop solves the layout again after any change to parts, wires or values, once per frame. Meshes are only built when the shape changes, not when the board moves. Nothing is computed while the panel is closed and the preview is off.
- **Two speeds:** building the solids takes 10 to 75 ms, too long for every frame of a drag. `show_layout(…, update)` takes an `EnclosurePreview.Update`: `NOW` builds at once (default, also at the end of every drag), `SOON` and `DRAG` build after `REBUILD_DELAY_SEC` (0.075 s) without a change. Until then `EnclosureGhost` stands in for the box, see-through and with an outline for each opening: with `DRAG` from the first change, with `SOON` from the second one in a row, so that a single edit does not flicker. Panel parts and the circuit follow in the same frame.
- **`flush_rebuild()`** builds what is waiting, for `.stl` export and tests. `is_rebuild_pending()` tells whether `get_solid()` is older than the layout.
- **The closed lid receives no shadows** (`disable_receive_shadows`), it only casts them. Nothing is above it, and the shadow map of the task lamp is too coarse there: at some heights the lid would lie in its own shadow, with a bright dotted rim.
- **`EnclosurePanel`** opens with the **Enclosure** tile of the dock, at the right edge or left of the open Inspector. It has the preview mode, filament color, **Seat Circuit in Box**, five sizes, vent slots, corner style and radius (the radius only when it is not **Classic**), the cutouts, the outer size (`W x H x D mm`), the three export buttons and the warnings of the layout. Everything between header and export buttons scrolls when the screen, or the space above the code editor, is too low. It holds the `EnclosureSettings` and reports every edit with the settings before and after (`settings_edited`); the workshop records and applies them.

### Dragging Walls, Lid and Parts (`EnclosureGizmo`, `PanelDrag`)

- **When:** with the Select tool, while neither simulating nor measuring (`WorkbenchInteraction.can_edit_enclosure()`). In every other case, and while something else is moved, the handles are hidden and cannot be hit. `setup_enclosure(preview, gizmo)` connects both with the bench.
- **No colliders:** the five handles are only meshes. `EnclosureGizmo.pick_ray()` finds them with a ray in mm, so Collision Layers 1–4 are as before. What is in front of a handle wins: a wall or lid that is not see-through, a part, a pin or a wire.
- **Handles** sit in the middle of the lid and the four walls, and move beside a panel part that is there. They grow with the distance of the camera, up to 2.6 times. Their material has no emission.
- **Moving a wall or the lid:** each drag changes one `expand_*_mm`, in steps of 0.5 mm and down to `least_expand_mm`. The perfboard and its standoffs stay where they are. `WorkshopHUD.set_enclosure_readout()` shows the outer size and how far the face has moved, for example `106.3 × 84.9 × 108.8 mm · Lid +11.5 mm`.
- **Moving a panel part:** LMB drag, or `G` with a selected part. The ray meets the plane of its face, u / v snap to 0.5 mm, and `EnclosureLayout.find_panel_place()` keeps the part and its openings on the face. Part, wires and the outline of the opening follow in every frame. A part does not change its face.
- **`R`** turns a panel part by 90° on its face: hovered, selected or during a drag. **Rotate 90°** in the Inspector does the same.
- **Picking:** a part on the lid or a wall covers the pins and wires of the circuit behind it (`_raycast_panel_part_before()`), else a click on it would hit those.
- **End:** letting go sets it, `Esc` or RMB puts everything back. The camera does not turn meanwhile; the wheel still zooms.
- **Undo:** each drag is one entry. The signals for it are `EnclosureGizmo.resize_drag_started(face)`, `resize_drag_committed(before_params, after_params)` with two `EnclosureParams.to_dict()`, and `WorkbenchInteraction.panel_mount_transform_committed(instance_id, before_state, after_state)`. Each comes once per drag, and not when it was cancelled or changed nothing.

### Stamp Mode and Cutout List (`CutoutStamp`, `EnclosureCutoutSection`)

- **Stamp Mode** is `WorkbenchInteraction.Mode.STAMPING`: `start_stamping(template)`, `confirm_stamp()`, `stop_stamping()`. The template comes from `EnclosureCutouts.make_template(shape, size_mm)`; a vent gets as many slots of 2 mm, 5 mm apart, as fit into its width.
- **Ghost:** `EnclosurePreview.pick_face()` meets the outer faces with a ray, without colliders. `CutoutStamp` shows the shape there in steps of 0.5 mm, green when `EnclosureLayout.check_manual_cutout()` has nothing against it, else red. It has no emission.
- **Refused** is an opening that would not be cut exactly as shown: over the edge, a corner or the lip of the lid, or too close to another one. A click there gives the reason as a notice.
- **LMB** adds the opening to `manual_cutouts` and builds the box at once. The mode stays on for the next one, also after Undo and Redo.
- **It ends** with `Esc` or RMB (which do not reach the pause menu), **Cancel**, the same button again, another tool, the multimeter, the simulation, placing a part, a modal window, closing the panel, preview **Off**, and loading or clearing a project. The handles are hidden meanwhile.
- **List:** first the openings of the user, each with a delete button, then those of the parts, each with a switch for its key in `hidden_cutout_keys`.
- **Undo:** stamping, deleting, hiding, and showing are one entry each. Corner style too; scrubbing the radius or a size is merged into one.

### Circuit in the Box (`set_seat_lifts_mm()`)

- **Only a view.** `ComponentInstance.set_seat_lift_mm()` draws a part higher, with the same mechanism as a flipped board. `get_position_mm()` and everything that is saved keep the resting pose on the bench (753 or 750 mm). The resting position is stored as it is, not converted, so switching any number of times changes nothing.
- **Heights:** `Workshop._seat_circuit()` lifts the perfboard and everything on it by floor + standoff (8.4 mm with the default sizes), and parts beside it onto the inner floor (2.4 mm; a part from the tabletop 3 mm more). Parts outside of the box stay on the bench. This holds in every preview mode except **Off**.
- `WorkbenchInteraction.set_seat_lifts_mm()` moves parts, pin colliders and wires in the same frame; the workshop then moves the probes. Wire bends are drawn higher by the smaller lift of the two ends and saved without it.
- **Flip Board:** seating turns a flipped board back at once. `set_board_flipped(true)` is refused with a notice while the board is in the box.
- **Picking:** the box has no colliders, so buttons, toggle switches and potentiometers can be clicked through the closed lid while simulating.
- **Light:** LEDs cast shadows only while they are in the box, and only of `EnclosurePreview.SHADOW_LAYER` (a render layer of base and lid, no collision layer). Without this, their light would shine through the walls onto the mat.

### `.stl` Export (`scripts/enclosure/stl_exporter.gd`)

- `StlExporter.new(layout, studio_solid = null)` has `export_base_stl(path)`, `export_lid_stl(path)` and `export_plate_stl(path)`. They return `{ ok, error, path, triangles, bytes }`. The files are `<project>_base.stl`, `<project>_lid.stl` and `<project>_plate.stl`.
- **Format:** 80 bytes ASCII header (never starting with `solid`), number of triangles as uint32, then 50 bytes per triangle: normal, three corners, two zero bytes. All little-endian, 1 unit = 1 mm.
- **Axes:** triangles come from `EnclosureMeshBuilder`, never from an `ArrayMesh`. Y up becomes Z up by the rotation (x, y, z) → (x, -z, y). Swapping two axes instead would mirror the solid. The normal is `(b - a) × (c - a)`.
- **On the print bed:** the lowest point is at Z = 0 and the model is centered on X / Y. The lid is turned by 180° around X, so that its outer side lies flat and the lip points up. The plate has base and lid side by side, 10 mm apart.
- **Always the current box:** `Workshop.export_enclosure()` solves the layout again and calls `flush_rebuild()` first, so an edit from a moment ago is in the file, with corners, moved walls, panel parts, own and hidden openings. In the Studio, and in Studio mode on the bench, it exports `EnclosureStudioController.get_solid()` instead, after its `flush_rebuild()`.
- **Solids of the Studio** may have several bodies, and base and lid may have different sizes. When a layer is empty, cut away or not closed, the export fails with the message of that layer. The plate leaves 10 mm between the boxes around both.
- **Check:** the solid that goes into the file must pass `EnclosureMeshValidator` with the expected size and number of shells, else nothing is written. `parse_binary_stl()` reads a file back.
- **Dialog:** `open_export_dialog()` uses the file dialog of Windows, and that of Godot when there is none or when headless. It counts as a modal window. The result is shown in the panel and as a toast.
- **Checked from outside:** the three files of example 09 were read by Blender 5.3.1 (`bmesh`): no open, non-manifold or non-contiguous edges, all normals outward, exact size, one body for base and lid each and two for the plate. To repeat it after a change of the builder or the exporter, export to `exports/` (ignored by Git) and import the files with a scale of 1, without **Scene Unit**, with Y forward and Z up. Repeated for v0.6.5 with fillets, chamfers and stamped openings. Repeated for v0.6.8 with the solids of the Studio, see below. `test_enclosure_generator`, `test_enclosure_panel_mount` and `test_enclosure_studio` have the same checks without Blender and do not use `EnclosureMeshValidator` for them.

### Enclosure Studio: Shapes and CSG Solids

The second way to a printed box: the user puts shapes together instead of setting sizes. This section has the data and the solids, the next two the 3D workspace, and the panels, saving, Undo and the bench. The classic box (`EnclosureMeshBuilder`) is unchanged and does not use any of this.

| Step | Class |
|---|---|
| One shape | `StudioShape` |
| All shapes, auto box, **Hollow**, duplicate, mirror | `StudioDocument` |
| Shapes, standoffs and openings → one mesh for each layer | `CsgEnclosureBuilder` |
| Closed triangles in whole 0.001 mm | `CsgMeshSanitizer` |
| Check | `EnclosureMeshValidator`, as for the classic box |
| Drawing | `EnclosureMeshBuilder.to_array_mesh()`, the only place that turns triangles for Godot |

**Shapes and documents**

- **Coordinates:** those of `EnclosureLayout`, in mm. The origin is the middle of the print bed at Y = 0. **`pos_mm` is the geometric center** of a shape (the middle of `size_mm`), so it turns around its own middle, and lies flat on the bed at `pos_mm.y = size_mm.y * 0.5` (`rest_on_bed()`).
- **`StudioShape`:** `id`, `name`, `primitive`, `operation` (`solid`, `hole`), `layer` (`base`, `lid`), `pos_mm` (±500), `rot_deg` (Y, then X, then Z; −180 to 180), `size_mm` (0.5–400), `corner_radius_mm` (0.2 to below 0.45 of the smallest side), `wall_thickness_mm` (of a tube, below 0.45 of its width), `segments` (24, 28, 32 or 36), `visible`, `locked`. Setters clamp and round to 0.001 mm. `segments` is a multiple of 4, because only then is something round exactly as wide as `size_mm`.
- **Primitives:** `box`; `rounded_box` (all twelve edges); `cylinder` (along Y); `wedge` (full height at the back, −Z, nothing at the front); `tube`; `dome` (upper half of a sphere on a flat underside, a true half sphere when the height is half of the width).
- **The order counts.** A hole cuts what comes before it in its layer. A post that is added after the cavity stands in the hollow box. Holes before the first solid cut nothing, and hidden shapes are left out.
- **`StudioDocument`:** `shapes`, `include_auto_standoffs`, `include_auto_cutouts`, `lid_split_y_mm`, `board_pos_mm` and `color_preset`. `to_dict()` / `from_dict()` survive JSON without a change. `from_dict()` takes anything and leaves out shapes of an unknown kind.
- **`create_from_auto_box(layout, params)`:** base and cavity, lid plate, lip and lip cavity as five boxes (three for a flat lid). The corners are always sharp: no primitive has only its upright edges rounded.
- **`create_hollow_hole(shape, wall_mm)`:** the matching hole with walls and a floor, open **upward in the base and downward in the lid**, 0.2 mm past that side. Of a turned box, the side that looks up (or down) the most is opened. A ramp opens at its slope or its underside. The hole has no ID and belongs right after its shape. Null when the shape is too small.
- **`duplicate_shape(id)`** puts the copy right after the shape, 5 mm aside, so the same holes cut both. **`mirror_shape(id, axis)`** moves the shape itself to the other side of the middle of the bed (`x` or `z`); for a symmetric pair, duplicate it first.

**How CSG nodes bake (checked in Godot 4.8, headless)**

1. Make a `CSGCombiner3D` with its children. It does **not** have to be in the scene tree.
2. Call `_update_shape()` on it. It calculates at once. Before that, `bake_static_mesh()` is `null` and `get_meshes()` is empty; in the tree it takes until the end of the next frame.
3. Read `bake_static_mesh()`: one surface without an index, clockwise like all meshes of Godot. The same input always gives the same triangles in the same order.
4. `free()` the combiner. The mesh stays, and no orphan nodes are left.

- A combiner without children logs an error (`Cannot get CSGBrush`), and one whose result is empty bakes a mesh without surfaces. `CsgEnclosureBuilder` does not start the nodes when a layer has no solid. The children count in their order: a hole cuts only what comes before it.
- `_update_shape()` is not documented. `test_enclosure_studio` measures the solids that are built with it, so a Godot version that changes them is noticed.

**`CsgEnclosureBuilder.build(document, layout)`**

- **Result:** `base_triangles_mm`, `lid_triangles_mm`, `reports` (of the validator), `repairs` and `warnings` (`{ "code", "message", "layer" }`): `layer_empty`, `layer_only_holes`, `layer_cut_away`, `layer_not_closed`. The first three give an empty list of triangles. `is_printable(layer)` tells whether a layer is a closed solid.
- **Input:** each shape is a closed mesh of rings (`_loft()`) with corners on whole 0.001 mm, in a `CSGMesh3D` with `use_collision` off. The nodes calculate in mm and are never drawn.
- **The circuit** comes after the shapes: standoffs (from 0.2 mm inside of the floor), their screw holes, then the openings of `EnclosureLayout.cutouts` and the vent slots, 0.2 mm past both sides of the wall or lid. They use the rings of `EnclosureMeshBuilder` (`get_opening_rings()`, `make_circle()`), so all are exactly where the classic box has them. They follow the walls of the layout: a wall that the user moved in the Studio is not cut. A layer without shapes gets no standoffs.
- **Common planes:** a side of a hole that lies in the plane of a solid's side (within 0.05 mm, looking the same way) is moved out by 0.2 mm, so that no thin skin is left. All other sides stay exactly where they are.
- **Shapes that only touch along an edge** do not make a solid. Then all shapes are made up to 0.04 mm larger, each by a different amount, and it is built again, at most five times.
- **Time:** 1 to 60 ms for a usual box with its openings.

**`CsgMeshSanitizer.sanitize(triangles_mm)`**

- **Why:** Godot's CSG results are closed, but with coordinates that are not on the grid. Rounding them presses thin triangles flat. Without those, a corner of one neighbor lies in the middle of an edge of the other: a **T-junction**. In random documents this happened in 57 of 1,500, and in 220 of 600 with shapes of only 0.5 to 3 mm. Joining equal corners alone never closes it.
- **How:** join corners at the same 0.001 mm, take out flat triangles (up to 0.000001 mm²) and pairs that cancel each other out, then split every triangle with an open edge at the corners that lie on it (within 2 µm, the nearest first). Repeat until no edge is open. Edges that already match are not split, so bodies that only come close are not joined.
- **Tiny shapes:** below about 2 mm, one flat triangle can flatten the next in a circle. After eight passes, the ends of such an edge (up to 5 µm) become one point.
- **Returns** `triangles_mm`, `report`, `t_junctions`, `flat_removed` and `doubles_removed`. A real hole in the input stays open and is reported.
- **Checked from outside:** 15 files (all primitives, a combination, base and lid of example 09, six documents with T-junctions) read by Blender 5.3.1 (`bmesh`): no boundary, non-manifold or non-contiguous edges, no faces without an area, the same volumes. For v0.6.8 the `.stl` files of example 10 and of two documents with ramps, domes, turned holes, standoffs and openings on top of each other were read too: exact size, lowest Z 0, normals outward (rays in nine directions from both sides of the faces), one body for base and lid each and two for the plate.

### Enclosure Studio: Workspace and Handles

**Switching (`Workshop.enter_studio()` / `exit_studio()`)**

- **Open Enclosure Studio** in the enclosure panel opens it, **Back to Workbench** in the `StudioBar` closes it. It does not open below a window. Loading another project, or a new one, closes it, empties its document and resets its view.
- **Nothing on the bench is changed, only hidden.** `Workshop` notes every visible `Node3D` child and every light of `Lighting`, sets `visible = false`, and shows exactly those again. `CameraRig` and `WorkbenchInteraction` get `PROCESS_MODE_DISABLED`, so neither input, nor polled keys (`S` is also `move_back`), nor the smoothing of the camera goes on. A wire or a placement in progress is handled as below the pause overlay.
- **Lights:** each `Light3D` of both sides is switched by itself, not only through its parent. A `WorldEnvironment` cannot be hidden, so the Studio camera has its own `Environment`. Exposure and glow come from the same place (`LightingBuilder.apply_glow()`).
- **Simulation:** paused, not stopped. `is_simulating()` stays true, `Workshop._process()` does not step the sketches, and buzzers are held (`PiezoTonePlayer.set_held()`).
- **After a window closes,** `Workshop._resume_input()` gives mouse and keys back to the side that is open. Use it instead of enabling the bench directly.
- **HUD:** `WorkshopHUD.set_studio_active()` hides everything that is for the bench, the dock too. Of the middle pill only the autosave badge stays.
- **First time:** the document starts as the auto box of the circuit. As long as nobody has changed it, it is made again each time the Studio opens, so it follows the circuit, and nothing of it is saved. After the first change, it is kept.

**Stage (`EnclosureStudioStage`)**

- The bed is 220 × 220 mm, drawn 0.05 mm below Y = 0 so that the underside of a shape covers it. A lit shader draws lines every 1 mm and 10 mm and the X (red) and Z (blue) axis. Where 1 mm lines would be only a few pixels apart, they fade away.
- **Camera (`StudioCamera`):** LMB or RMB drag turns, MMB or `Shift` + drag moves, wheel 20–400 mm. No key moves it.
- **`StudioCircuitReference`:** copies of the visible meshes of the parts, see-through, at the places of `EnclosureLayout` (perfboard on its standoffs, parts on lid and walls), and the outlines of all openings (`EnclosureGhost.make_opening_outline()`). Made each time the Studio opens. `show_circuit_reference` hides it. Wires are not shown.

**Picking and handles: no colliders**

- `StudioRay` calculates where a ray meets a shape, from its size and turn. `EnclosureStudioController.pick_shapes()` sorts the hits. Of a hole and a solid at the same place (0.5 mm), the hole is first. A second click at the same place selects the shape behind.
- **`StudioGizmo`** (`G`, `R`, `S`): X red, Y green, Z blue, the hovered or dragged one amber, with a line along its axis. **Move and rotate use the axes of the bed, scale those of the shape.** The handles keep their size on the screen.
- **Steps:** 1 mm and 15°, with `Shift` 0.25 mm and 1°. The way is snapped, not the place, so a shape that is off the grid stays off by the same amount.
- **Scale moves only the side with the handle;** the opposite one stays. `StudioShape` clamps the size and makes a radius or wall that no longer fits smaller. It grows back during the same drag.
- **`Ctrl` held:** in Move `G` the handles become cubes and drag only their side of the shape (quick stretch); the opposite one stays. The cubes then follow the axes of the shape, like those of Scale. In Scale `S` each axis gets a cube on both sides, and dragging one changes both sides around `pos_mm`, which stays. Steps are as above: 1 mm **for each side**, 0.25 mm with `Shift`. `Ctrl` may be pressed or let go during a drag; the shape is then worked out again from where it started. It is one Undo entry, "Resize Shape". Rotate is not changed by `Ctrl`, and `Ctrl+D` / `Ctrl+Z` / `Ctrl+Y` work as before.
- **Every step starts from the shape as it was when it was grabbed.** So there are no rounding errors that add up, and `Esc`, RMB, a window or leaving the Studio put back exactly what was there. When the program loses the focus, a drag is kept.
- The handles are drawn above everything through `DEPTH` in their shader and still cover each other. They are lit like all other parts.

**Solids during a drag (`EnclosureStudioController`)**

- While something changes, the layer that is concerned shows one `StudioProxy` for each shape, uncut. The solids are built when the handle is let go, or 0.15 s after the last `document_changed(false)`; never during a drag. `flush_rebuild()` builds at once. While the Studio is closed nothing is built, except by `flush_rebuild()`.
- A hole is always drawn as a proxy (orange, see-through, with lines), because nothing of it is in the solids.
- **Display modes:** `both`, `base_only`, `lid_only`, `exploded_lid` (lid, its shapes and its parts 45 mm up) and `translucent` (with outlines). The `StudioBar` has a button for each.
- **For Undo:** `transform_drag_started(id, mode, axis)`, `transform_drag_committed(id, before, after)` with two `StudioShape.to_dict()`, only when something changed, and `transform_drag_canceled(id)`.

### Enclosure Studio: Panels, Undo, Saving and the Bench

**Every change goes through `StudioEditor`.** Buttons, fields and keys call it, and it hears the handles. It changes the document, calls `document_changed()` and emits `edited(label, before, before_id, merge_key)` once, with the whole document as it was. Do not change a `StudioDocument` from the UI in another way: that would be missing in Undo and in the project file.

- **State:** `EnclosureSettings.studio` is `null` until the first edit. Then it is the same object as `EnclosureStudioController.get_document()`, and `enclosure_mode` becomes `studio` (and the preview is switched on when it was off). So one `EnclosureSettings.to_dict()` is the state for Undo, project files and the mode switch.
- **Undo:** one `CommandHistory` for the bench and the Studio. A drag is one entry, and because scaling changes `pos_mm` and `size_mm`, whole shapes are stored. Numbers are merged per shape and axis for 800 ms, until the field is left. Undoing the very first edit makes the project uncustomized again. In the Studio, Undo stops at a change of the bench, which is out of sight, and works while a simulation is paused. In the middle of a drag, `Ctrl+Z` only puts that drag back.
- **Locked shapes** can be hidden, sorted, copied and unlocked, but not changed or deleted.

| Part of `EnclosureStudioUI` | What it has |
|---|---|
| `StudioBar` (top, at least 1,444 px, always below 1,600) | back, handles, Undo / Redo, display modes, circuit, outer size, state of the solids (text and tooltip with all warnings), `.stl` |
| `StudioShapePanel` (left) | target layer, six shapes, **Start from Auto-Box**, **Hollow**, automatic standoffs and openings, list of shapes in the order in which they are put together |
| `StudioInspector` (right) | name, solid or hole, base or lid, place, turn, size, radius, wall, segments, duplicate, mirror, delete, filament |

- **Typed text belongs to the shape for which it was typed.** A `SpinBox` stores its text only some time after it lost the focus. So the fields call `apply()` on `focus_exited`, and the Inspector gives up the focus before another shape is shown (`selection_changed`) and before any other edit (`StudioEditor.about_to_edit`). Tests have to wait two frames between giving a field the focus and typing.
- **Buttons take no focus,** so `EnclosureStudioStage.is_text_input_focused()` is only true for the fields. While it is, no key of the Studio works.
- **List:** the rows are made again only when their data has changed. A hole cuts only what is above it in its layer.

**On the bench (`Workshop.update_enclosure()`)**

- **Parametric ⇄ Studio** in the enclosure panel is only there when there are shapes. Switching keeps both, and changes no `panel_mount` and no pose.
- `EnclosurePreview.set_studio(controller)` makes the preview draw the solids of the Studio in the same nodes, so modes, shadows and materials are the same and there are no colliders. The solids are built once and shared by Studio, bench and export.
- **The `EnclosureLayout` is still worked out:** it says where circuit, panel parts, standoffs and openings are. `EnclosureStudioController.set_layout()` compares what counts of it for the solids, so moving a board on the bench does not build them again.
- In Studio mode there are no handles at the walls, no Stamp Mode and no fields for the parametric box. While the Studio is open the bench is not updated; `exit_studio()` does that.

### Firmware & Code Editor (`scripts/firmware/`, `scripts/ui/code_editor_panel.gd`)

- **State:** each MCU board `ComponentInstance` holds its Arduino sketch (`get_firmware_code()`, `set_firmware_code()`, signal `firmware_code_changed`). `ComponentData.is_mcu_board()` decides which parts have one: category `Boards` with at least one signal pin, so `power_supply_5v` does not. `McuSimulation` (below) runs them while the simulation is on.
- **Undo:** sketch edits belong to the editor's own Undo (`Ctrl+Z` while it has focus), not to `CommandHistory`. Duplicate copies the sketch. Component snapshots carry it, and removing a board through undo / redo first refreshes the snapshot, so bringing the board back never reverts newer code.
- **`CodeEditorPanel`:** docked at the bottom between the Component Library and the Inspector. `Workshop` passes it the placed parts after every add, remove and load (`set_boards()`); selecting a board shows its sketch. Typing is written to the board at the end of the frame, and before another board is shown.
- **Tabs:** the main tab is always `sketch.ino` (`McuPreprocessor.MAIN_TAB`), and its text is `get_firmware_code()`. Extra tabs are `[{ "name", "code" }]` in `McuBoardBehavior.firmware_tabs`, read with `ComponentInstance.get_firmware_tabs()` and written with `set_firmware_tabs()` (signal `firmware_tabs_changed`). Both copy with `duplicate(true)`, and so do snapshots, so a duplicated board never shares a tab with its original. `get_firmware_files()` gives them to the runtime as `{ name: code }`.
  - `SketchTabs` holds the rules for names: letters, digits, `_`, `-`, ending `.h`, `.hpp` or `.ino`, up to 40 characters, unique without regard to case. A name without an ending gets `.h`.
  - The strip has `+`, **Rename** and an `×` on each extra tab. Names are typed in a row below it, and a tab with code asks before it is deleted. All of this is locked while simulating; switching tabs is not. A preset goes into the main tab and leaves the others alone.
  - Another tab or board loads another text into the one `CodeEdit`, which clears its `Ctrl+Z` history.
- **Marked error line:** `McuSimulation` sends `sketch_failed(instance_id, tab, line, message)`, and `show_error()` opens that tab, marks the line (`CodeEdit` counts from 0, so row = line − 1, limited to the text) and scrolls to it. The mark stays after Stop, because only then can the code be edited. It goes when any tab of the sketch is edited, when another board is shown, and when the sketch compiles without an error (`sketch_compiled`). An error on a board that is not shown is kept until that board is opened.
- **Focus guards:** while the sketch, the name of a tab or the serial input has focus, `CameraRig`, `WorkbenchInteraction` and `Workshop` ignore hotkeys and held movement keys (`is_text_input_focused()`). `Workshop._input()` takes `Esc` before `CodeEdit` does, so it closes the panel even with text selected.
- **Size:** the upper edge (`get_height_handle()`) sets the height, from 180 px to 72 % of the window, and the divider (`get_split_handle()`) the width of the serial monitor. Both are `ResizeHandle`s: a double-click brings the usual size back. The button in the header expands to the greatest height and restores the height before. Sizes stay while the panel is closed, until the workshop is left. Closing, hiding, a lost release or a window without focus ends a drag.
- **Multimeter:** `WorkshopHUD._layout_panels()` puts `MultimeterPanel` right above the editor on every `height_changed`. While the meter is open, `set_space_above_px()` lowers the greatest height, so that the meter and the simulation badge always fit above; without it the panel grows again.
- **Presets:** `FirmwarePresets.BOARD_PINS` names each role's pin by its component pin ID, and `get_arduino_pin()` turns it into sketch syntax (`GPIO21_SDA` → `21`, `PA0_ADC` → `PA0`). A new board needs an entry there; without one the preset list is disabled. The Blue Pill's `PC13` LED is lit while LOW and has no PWM, so its dimmer uses `PB9`. The ESP32-C3's `GPIO8` LED is lit while LOW too; `GPIO8` is also its default SDA pin. Presets only use what `McuRuntime` can run. There are 11. The four for the gadget parts (*Joystick + OLED Game*, *WS2812B Rainbow*, *LDR + PIR Alarm*, *7-Segment Counter*) have the roles `joy_x`, `joy_y`, `joy_sw`, `strip`, `light`, `motion`, `alarm` and `seg_a` to `seg_g`. Pins may repeat between presets, never within one. The game does without `Serial`, which saves SRAM on the ATmega328P next to the 1 KB of the display.
- **Edit lock:** `set_editing_locked()` makes the sketch read-only and disables presets while simulating. It first stores text typed in the same frame. A focused read-only editor does not count as text input, so `P` still stops the simulation.
- **Serial monitor:** `append_serial_text(text)` for output as it arrives (the last line stays open until a line end), `append_serial_line(text)` for whole lines, and `clear_serial()`. Text is shown literally (no BBCode) and the last 1000 lines are kept. It is not saved.
- **Serial input:** the bar below the log sends with Enter or **Send** and adds `NL` (default), `CR`, `CRLF` or nothing. `serial_submitted` goes through `Workshop` to `McuSimulation.send_serial()` for the selected board, and the log shows the text as `> text`. It is only usable while simulating and with a sketch on the board. A board without power gets nothing, and the log says so.

### Firmware Runtime (`scripts/simulation/mcu_runtime.gd`)

`McuRuntime` runs one sketch on one MCU board. `McuSimulation` connects it to the circuit.

- **Parts:** `McuPreprocessor` handles the lines that start with `#`; `McuLexer` splits the result into tokens; `McuCompiler` turns them into bytecode in one pass; `McuRuntime` executes it on a small stack machine; `McuPinMap` maps the pins a sketch names to component pin IDs. All are `RefCounted` with no scene access.
- **Dispatch:** `_execute()` and `_binary()` are `if` / `elif` chains on typed `int` opcodes, about 8 times faster than `match` here. New opcodes go behind the existing ones, so old sketches keep their speed.
- **Language:** `int`, `float`, `bool`, `String` (with `.length()`, `.charAt()`, `.substring()`, `.indexOf()`, in-place `.trim()`, `.toInt()`, `.toFloat()`, `.equals()`, and `String(num, decimals)`), `byte` / `uint8_t`, `char`, `const` (`long` and `unsigned` are read as `int`), `uint16_t`, `int16_t`, `uint32_t`, `int32_t` (these wrap around at 16 and 32 bits like the real ones; `int` and `long` keep 64), arrays (including `const`-sized 1D/2D arrays), global and local variables, functions, `if / else`, `switch`, `for`, `while`, `break`, `continue`, `return`, `=` and `++ --`, `+ - * / %`, `& | ^ ~ << >>`, comparisons, `&& || !`, right-associative short-circuiting ternary `?:`, compound assignment for all arithmetic and bit operators, `sizeof`, `isnan()`, and casts (`int(x)`, `(float)x`, `String(x)`). The precedence is that of C++, so `a & 1 == 0` means `a & (1 == 0)`. Not supported and reported by name: `static`, `struct`, `do`, pointers (except `&Wire`, `&func` in callbacks, and `&var` out-arguments strictly inside `MPU6050` getter methods).
- **Numbers:** `int` is 64-bit on every board. `byte` wraps to 0–255 and `char` to −128–127 whenever a value is stored; calculations use `int`. Literals: `0xFF`, `0b1010` (up to 32 digits after leading zeros), `'A'` with the escapes `\n \r \t \\ \' \" \0`. Shifts keep the sign and need 0–63 bits.
- **`B...` constants:** `B0` to `B11111111` (1 to 8 digits) are binary numbers, looked up only after variables and pins. On the Blue Pill, `B0`, `B1`, `B10` and `B11` are refused, because the board prints these names on `PB0`, `PB1`, `PB10` and `PB11`; the message asks for `PB10` or `0b10`. Eight digits and `0b` work on every board.
- **`char` as text:** the compiler knows the type of every expression, so values carry no type at run time. Where a `char` meets text (`Serial.print`, `oled.print`, a `String`), it emits `Op.TEXT`; everywhere else a `char` is its number. `'a' + 1` is therefore 98, and `char('a' + 1)` prints `b`.
- **Arrays:** one or two dimensions, up to 8192 elements, sizes known at compile time or counted from the values; missing values are 0. They live as shared `Array` objects, so a function changes the caller's array (`int v[]`, `int grid[][3]`, or one row of a grid). The kind must match, and a `const` array needs a `const` parameter. `char s[] = "Hi"` works and prints as text. An index outside of the array stops the sketch with its line, the name of the array and the valid range.
- **`sizeof`:** `byte`, `char`, `bool` 1, `uint16_t`, `int16_t` 2, `uint32_t`, `int32_t`, `int`, `long`, `float` 4 (also on the Nano, where a real `int` has 2), `String` 12. It is refused for an array parameter, where C++ would silently give the size of a pointer.
- **`switch`:** on whole numbers and characters. Cases are constants, also calculated ones and `const` variables; duplicates are errors. `Op.SWITCH` jumps through a table, so the number of cases costs nothing. A variable in a case needs its own `{ }`, as in C++.
- **API:** `pinMode`, `digitalWrite`, `digitalRead`, `analogRead` (0 to the board's `adc_max`: 4095 on the ESP32 and STM32 boards, 1023 on the Arduino Nano and Uno), `analogWrite` (0–255), `millis`, `delay`, `map`, `Serial.begin / print / println` and the serial input functions below, `oled.clear()`, `oled.print(line, text)` (lines 0–3) and `oled.println(text)` (below the last line written; scrolls when full), and `ds18b20.readTempC(pin)` (`float` °C, `-127.0` without a working sensor on that pin), and `servo.write(pin, angle)` (whole degrees, limited to 0–180; needs no `pinMode()`), and `hcsr04.readCm(trigPin, echoPin)` (`float` cm, `-1.0` without a working sensor on those two pins; needs no `pinMode()` and takes no time).
- **Math helpers:** `min(a, b)`, `max(a, b)`, `constrain(x, a, b)`, `abs(x)`, `random(max)` and `random(min, max)` (whole numbers, upper limit excluded). `min`, `max`, `constrain` and `abs` stay whole numbers unless an argument is a `float`. The random numbers repeat after every reset, as on a real board without `randomSeed()`.
- **`micros()`:** the same clock as `millis()`, in µs. The clock stands still between two waits, so a loop that waits with `micros()` needs a `delay(1)`, like one with `millis()`.
- **`tone(pin, hz)`, `tone(pin, hz, ms)`, `noTone(pin)`:** need no `pinMode()`. One pin per board plays at a time, and `tone()` on another pin does nothing meanwhile, as on an Arduino. Frequencies are limited to 20–20000 Hz; 0 or less stops the tone. The duration runs on the virtual clock, also during `delay()`. Any other change of the pin, a reset, a power loss and an error in the sketch end the tone. The pin is LOW afterwards.
- **Serial input:** `Serial.available()`, `read()`, `peek()`, `readString()`, `readStringUntil(c)`, `parseInt()` and `parseFloat()` work on a queue of UTF-8 bytes per board. `send_serial(text)` fills it, up to `MAX_SERIAL_INPUT` (4096) bytes and cut between two characters; a reset empties it. **No function waits:** they take what is there, so `parseInt()` on an empty queue is 0 at once, without the timeout of one second. As on an Arduino, `parseInt()` skips what is no number and leaves the line ending in the queue.
- **Interrupts:** `attachInterrupt(n, function, mode)`, `detachInterrupt(n)`, `digitalPinToInterrupt(pin)`, `noInterrupts()`, `interrupts()`; modes `RISING`, `FALLING`, `CHANGE`, `LOW`.
  - **Function name:** the second argument is a bare name, `onPress` or `&onPress`, also of a function further down. The compiler turns it into the index of the function and checks that it is `void` and takes no parameters. Everywhere else a bare name is still a variable.
  - **Numbers:** `McuPinMap.INTERRUPT_PINS` lists the boards where only some pins have one: `D2` (0) and `D3` (1) on the Nano and Uno. On all other boards every pin has one, and its number is that of the pin. Unknown pins are `NOT_AN_INTERRUPT` (−1), which `attachInterrupt()` refuses with an error.
  - **Edges:** `attachInterrupt()` stores the level of the pin, and only a later change counts. A level that changes because the circuit is solved for the first time with a new `pinMode()` is not an edge either: `McuSimulation` calls `settle_inputs()` after such a solve. So a pin with `INPUT_PULLUP` never fires at the start.
  - **Running:** a triggered function starts when the program waits (`delay()`, or the end of a `loop()` pass), on its own frame and stack height, and `Op.ISR_END` goes back to the wait. One runs at a time, the lowest number first, and the same one at most once per `INTERRUPT_INTERVAL_US` (1 ms). With `noInterrupts()` one per pin is kept until `interrupts()`. It has the same budget of steps as the program. `delay()` inside it is an error.
  - **Limits:** a loop that never waits is never interrupted, so `while (!pressed) {}` needs a `delay(1)`. PWM and `tone()` on a watched pin make no edges.
- **`volatile`, `IRAM_ATTR`, `ICACHE_RAM_ATTR`** are accepted and change nothing.
- **Own names:** a sketch may use `min`, `max`, `random`, `constrain`, `abs`, `micros`, `tone` and `noTone` for its own functions and variables.
- **OLED graphics:** `oled.drawPixel(x, y, color)`, `drawLine(x0, y0, x1, y1, color)`, `drawRect(x, y, w, h, color)`, `fillRect(x, y, w, h, color)`, `fillRoundRect(x, y, w, h, r, color)`, `drawCircle(x, y, r, color)`, `fillCircle(x, y, r, color)` and `oled.display()`. Colors: `0` / `BLACK` / `SSD1306_BLACK` is off, anything else (`1`, `WHITE`, `SSD1306_WHITE`) is on. Shapes are cut at the edges of the 128 × 64 display.
  - Drawing goes to a hidden buffer; only `display()` shows it, together with the text lines. Without any drawing, `print` and `println` appear at once as before.
  - Once a picture is shown, `clear()` empties the buffer but the picture stays until the next `display()`, so animations do not flicker. A `print` / `println` that is not followed by `display()` returns the panel to plain text.
  - One call costs one step of the budget however large the shape is, so use `fillRect()` rather than a loop of `drawPixel()` over the whole display.
- **Time:** only `step(delta_sec)` moves the virtual clock. `delay()` parks the bytecode position, so it also works inside loops and nested functions. A `loop()` pass that takes no time counts as 1 ms. The result depends only on the total virtual time, never on how it is split into steps.
- **Budget:** `MAX_STEPS_PER_TICK` (2000) statements and loop checks may run without the clock moving; then the sketch stops with an error. Waiting loops such as `while (digitalRead(4) == HIGH) {}` therefore need a `delay(1)`.
- **Frame cost (debug build):** about 1 µs per 60 fps frame for Blink and 0.6 ms for a `loop()` that polls pins without `delay()`, but up to 100 ms when every pass almost uses up the budget. `step(delta_sec, deadline_usec)` therefore stops between two statements at a wall-clock deadline (`is_suspended()`) and the next call goes on there. This only slows virtual time and does not change the result.
- **Measured speed:** see Speed of the Sketches below.
- **Pins:** `2`, `GPIO2`, `D2`, `IO2`, `"GPIO2"` and the full ID all find `GPIO2` / `GPIO2_ADC`. STM32 pins are written `PC13` or `"PC13"`. An exact ID wins, then the GPIO number, then a part only one pin has (`SDA`). In a sketch a pin is an `int`: the GPIO number, or a handle for pins without one.
- **`LED_BUILTIN`:** comes from `FirmwarePresets.BOARD_PINS`: `GPIO2` on the ESP32-WROOM-32, `GPIO48` on the ESP32-S3, `GPIO8` on the ESP32-C3, `PC13` on the Blue Pill and `D13` on the Arduino Nano and Uno. The LEDs of the ESP32-C3 and the Blue Pill sit between `3V3` and the pin, so they are lit while LOW. The on-board LEDs of the Nano and the Uno (`L`), the ESP32-S3 (RGB) and the Blue Pill (`PC13`) are live; on the two boards with a `.glb` it takes an LED on that pin to see it.
- **Circuit side:** `set_input_voltage(pin_id, v)` / `clear_input_voltage(pin_id)` feed pins; HIGH starts at half the logic voltage. `get_pin_states()` returns `{ mode, value, pwm }` per touched pin, plus `servo_deg` while the pin sends servo pulses or `tone_hz` while it plays a tone, and only `MODE_OUTPUT` drives the net. `state_dirty` is set when a pin or OLED line really changes; the reader clears it.
- **Output:** `take_serial_lines()` hands over complete lines once, `get_oled_lines()` returns 4 lines, `get_oled_frame()` the shown picture (8192 bytes, `0` or `255`; empty in text mode), `has_oled_output()` tells whether the sketch has used the display, `get_error()` returns `[ERROR] Line N: ...` for syntax and runtime errors in the main tab and `[ERROR] helper.h, Line N: ...` for those in another one. `error_tab`, `error_line` (from 1) and `error_message` have the parts. After an error the clock stops and pins keep their last state; `reset()` restarts the sketch.

### Memory, PWM Pins and EEPROM (`scripts/simulation/mcu_memory.gd`)

- **Budgets:** `McuMemory.measure(program, board)` returns `{ flash_bytes, flash_max, sram_bytes, sram_max }`, or `{}` for a board without `specs`. SRAM follows the declared types: `byte`, `char`, `bool` 1; `uint16_t`, `int16_t` 2; `int` 2 on an AVR and 4 elsewhere; `uint32_t`, `int32_t`, `long`, `float` 4; plus texts (not on 32-bit chips, and not as `F("text")`), libraries and, for a display, `OLED_FRAMEBUFFER_BYTES` (1,024), and 3 bytes for each LED of an `Adafruit_NeoPixel`. Flash is an estimate: an empty sketch of that core, the libraries in use and a fixed number of bytes per instruction. The same sketch always gives the same numbers. `sizeof(int)` in a sketch stays 4 on every board.
- **Overflow:** `McuRuntime.load_sketch()` refuses the sketch with an error that has no tab and no line, so the editor marks nothing. `McuSimulation.sketch_measured` comes first, so the UI can show the numbers anyway.
- **Where it shows:** the usage belongs to the board (`ComponentInstance.get_memory_usage()`, signal `memory_usage_changed`), is cleared by every edit of the sketch and is not saved. The badge in the header of the code editor and the bars in the Inspector read it: amber above `LOW_SRAM_RATIO` (75%), terracotta above 100%.
- **Notes strip of the Serial Monitor:** the summary and the live hints stand above the log (`add_build_summary()`, `show_live_warnings()`, `get_notes_text()`). The log itself holds only what the sketch sends, plus `[ERROR]` and `[WARNING]` lines of the runtime.
- **PWM pins:** on a board with `pwm_pins`, `analogWrite()` on another pin is LOW below 128 and HIGH from there. `McuRuntime.take_warnings()` hands out one warning per pin and start.
- **`EEPROM.h`:** `EEPROM.read(a)`, `write(a, v)`, `update(a, v)`, `length()`, and `begin(size)` / `commit()`, which do nothing. `EEPROM` needs its `#include`. An empty byte reads 255. An address outside of `eeprom_bytes` reads 255 and stores nothing, with one warning.
- **Where the bytes are:** `McuBoardBehavior.eeprom` holds only bytes that are not 255, as `{ address: value }`. The runtime changes this same dictionary, so a reset or a restart keeps it. Never replace the dictionary, use `set_eeprom()`. Undo of other edits does not bring old bytes back (`update_snapshot()`); **Clear EEPROM** is an edit of its own (`WorkbenchInteraction.clear_eeprom()`), not possible while simulating.

### Preprocessor (`scripts/simulation/mcu_preprocessor.gd`)

Text in, text out, before the lexer runs. Directives, comments and skipped lines leave their line breaks behind, and a macro never adds one, so a sketch of one tab keeps its line numbers. Lines from other tabs come in between; `source_map` (`McuPreprocessor.SourceMap`) knows the tab and the line of each line of the result. The compiler and the runtime count in lines of the result and use the map only to report an error (`Program.source_map`). A sketch without `#` passes through untouched.

- **`#define NAME value`, `#define NAME`, `#undef`:** works on the tokens of `McuLexer.TOKEN_PATTERN`, so names that only contain the macro, texts, characters, comments and number suffixes stay as they are. A replacement is surrounded by spaces, so `-OLED_RESET` with `-1` does not become `--1`. Macros with parameters are refused.
- **Limits:** a macro that leads back to itself is an error where it is used, with the way there (`A → B → A`). At most 64 macros inside each other and 200,000 added characters, so macros that double each other cannot fill the memory.
- **`#ifdef`, `#ifndef`, `#else`, `#endif`:** nested as deep as needed. `ARDUINO`, `HIGH`, `LOW`, `INPUT`, `OUTPUT`, `INPUT_PULLUP`, and `LED_BUILTIN` on boards that have one, count as defined (`McuCompiler.KNOWN_MACROS`), so the usual `#ifndef LED_BUILTIN` guard keeps the right LED. `#if` and `#elif` are refused, except in skipped lines. `#pragma` is ignored.
- **`#include`:** `McuPreprocessor.LIBRARIES` lists the built-in headers and what else they bring: `Arduino.h`, `Wire.h`, `SPI.h`, `SoftwareSerial.h`, `Servo.h`, `Stepper.h`, `EEPROM.h`, `Adafruit_GFX.h`, `Adafruit_SSD1306.h`, `Adafruit_NeoPixel.h`, `LedControl.h`, `TM1637Display.h`, `LiquidCrystal_I2C.h`, `Adafruit_ST7735.h`, `TFT.h`, `Keypad.h`, `DHT.h`, `MPU6050.h`. The included ones are in `headers`; `McuCompiler` refuses library classes without theirs. Any other name is an error that lists the libraries.
- **Local files:** `McuRuntime.load_sketch(code, board, local_files)` takes the other files of a sketch as `{ "helper.h": text }`. `#include "helper.h"` looks there first, then in `LIBRARIES`; `<helper.h>` only in `LIBRARIES`. The text of the file takes the place of its `#include`, and errors name the file and the line in it. `#pragma once` works. **Extra `.ino` tabs** need no `#include`: they follow the sketch, sorted by name, as in the Arduino IDE.

### Library Objects (`Servo`, `Adafruit_SSD1306`, `Adafruit_NeoPixel`)

`McuCompiler.CLASSES` holds the class names with their headers and `METHODS` their functions. At run time an object is only its number, stored like an `int` and passed to the `Native` as the first value. Objects may be global or local and cannot be copied, assigned or passed to functions. A variable of a library class comes before the old functions, so `Servo servo;` and `servo.write(90)` work, and `servo.write(9, 90)` keeps working without one.

- **`Servo`:** `attach(pin)`, `attach(pin, min_us, max_us)`, `write(0–180)`, `writeMicroseconds(us)`, `read()`, `attached()`, `detach()`; up to 48 per sketch, also as an array. Pulses go through the same pin state (`servo_deg`) as `servo.write(pin, angle)`. `attach()` turns the servo to the last angle written, or 90°, as the Arduino library does. The two limits are taken as those of the real servo, so 0–180° is always the full turn. `detach()` leaves the pin as an open input and the horn where it is.
- **`Adafruit_SSD1306`:** one per sketch, `(128, 64)`, `(128, 64, &Wire)` or `(128, 64, &Wire, reset)`. `&Wire` is parsed only there; everywhere else `&` stays the bit operator. `begin()` always returns `true`, and drawing before it is an error.
  - **Drawing:** `drawPixel`, `drawLine`, `drawRect`, `fillRect`, `fillRoundRect`, `drawCircle`, `fillCircle`, with the code of the `oled` functions, plus the color `SSD1306_INVERSE` (drawn on an empty picture first, so overlapping parts of a shape count once).
  - **Text:** `print`, `println`, `setCursor`, `setTextSize`, `setTextColor(color)` or `(color, background)`. Cells of 6 × 8 pixels times the size, with the line wrap of the Adafruit library. Other characters than ASCII 32–126 are boxes.
  - **Showing it:** everything goes to the hidden buffer that `oled.drawPixel()` uses. Only `display()` shows it, through `get_oled_frame()` like `oled.display()`. `invertDisplay()` is done by the panel itself, so it is visible at once and stays for later pictures.
- **`Adafruit_NeoPixel`:** `(LEDs, pin)` or `(LEDs, pin, type)`, also as `strip = Adafruit_NeoPixel(...)`. The number of LEDs must be known in advance, for the SRAM.
  - **Methods:** `begin`, `show`, `clear`, `setBrightness`, `setPixelColor(n, color)` and `(n, r, g, b)`, `fill`, `numPixels`, `Color`, `ColorHSV`. The last two also work without an object: `Adafruit_NeoPixel::Color(255, 0, 0)`. `::` is allowed nowhere else (`McuCompiler.STATIC_METHODS`).
  - **Showing it:** the colors stay in the sketch until `show()`, which scales them by the brightness and puts them into `take_pixel_frames()` (pin ID -> `0xRRGGBB` per LED). `show()` before `begin()` sends nothing and says so in the serial monitor.
  - **Order of colors:** they always appear as named. Another type than `NEO_GRB` gives a hint in the serial monitor, since a real WS2812B would swap them.
  - **Not there:** `getPixelColor()`, `gamma32()`, `setPin()`, `updateLength()`.
- **`Wire` (`#include <Wire.h>`):** real I2C bus routed through `BusManager` over electrical nets with shared common GND. Supports both default hardware pins (`Wire.begin()`) and custom pins (`Wire.begin(sda, scl)` / `Wire.begin(sda, scl, freq)`), Master mode (`beginTransmission`, `write`, `endTransmission` returning `0` on ACK or `2` on NACK, `requestFrom`, `available`, `read`, `peek`, `setClock`), and Slave mode (`Wire.begin(slaveAddr)`, `onReceive(cb)`, `onRequest(cb)` reusing the interrupt callback dispatch path). `OledBehavior` registers `oled_ssd1306_096` at `0x3C` on `SDA`/`SCL`/`GND`, so I2C scanners detect both OLED modules and slave boards.
- **`SPI` (`#include <SPI.h>`):** Master mode (`begin`, `beginTransaction`, `endTransaction`, `SPISettings`, `transfer`, `transfer16`, `setBitOrder`, `setDataMode`, `setClockDivider`, `end`) routed over wired `MOSI`/`MISO`/`SCK`/`CS` nets + shared GND. Supports electrical `MOSI ↔ MISO` loopback and registered SPI peripherals (`ComponentBehavior.get_spi_device()` / `BusManager.register_spi_device()`).
- **`Serial`, `Serial1`, and `SoftwareSerial` (`#include <SoftwareSerial.h>`):** board-to-board UART TX→RX crossover over wired nets + shared GND. `Serial` preserves 100% single-board Serial Monitor compatibility while also transmitting on the hardware TX pin; `Serial1` uses secondary hardware UART pins on multi-UART boards (`esp32_s3_devkitc`, `esp32_wroom_32`, `stm32_bluepill`, `esp32_c3_supermini`); `SoftwareSerial mySerial(rxPin, txPin)` provides `.begin()`, `.end()`, `.print()`, `.println()`, `.write()`, `.available()`, `.read()`, `.peek()`, `.readString()`, `.readStringUntil()`, `.parseInt()`, `.parseFloat()` on any board. Baud mismatch (>5%) delivers deterministic garbled bytes and logs a non-blocking warning.
- **`Keypad` (`#include <Keypad.h>`):** `Keypad keypad = Keypad(makeKeymap(keys), rowPins, colPins, ROWS, COLS);` and direct constructor `Keypad keypad(...)`, with `getKey()` (edge-triggered with debounce, returns `char` or `NO_KEY`), `getState()` (`IDLE`, `PRESSED`, `HOLD`, `RELEASED`), `setDebounceTime(ms)`, and `setHoldTime(ms)`. Traces the live `CircuitTopology` via `BusManager.scan_keypad_matrix()` across any pin order; missing row or column wires never register keys.
- **`DHT` (`#include <DHT.h>`):** `DHT11`, `DHT22`, `AM2302`, `DHT dht(pin, DHT22);`, `begin()`, `readTemperature()`, `readTemperature(true)` (°F), `readHumidity()`, and `computeHeatIndex(temp, hum, isFahrenheit)`. Reads live `sensor_dht22` via `BusManager.read_dht22()` / `CircuitSimulator.get_dht22_reading()`, requiring valid power, common GND, and wired `DATA` (otherwise returns `NAN`).
- **`MPU6050` (`#include <MPU6050.h>`):** `MPU6050 mpu;` (`0x68`) or `MPU6050 mpu(0x69);`, `initialize()`, `begin()`, `testConnection()`, scalar getters (`getAccelerationX/Y/Z`, `getRotationX/Y/Z`, `getTemperature`), `setFullScaleAccelRange`, `setFullScaleGyroRange`, and out-parameter burst readers (`getAcceleration(&ax, &ay, &az)`, `getRotation(&gx, &gy, &gz)`, `getMotion6(&ax, &ay, &az, &gx, &gy, &gz)` - `&var` permitted strictly here while preserving the general pointer ban). Every call routes through real `Wire` / `BusManager` I2C so live `AD0` (`0x68`/`0x69`), power, common GND, and oscilloscope `LiveBusDecoder` capture all work authentically.
- **`Stepper` (`#include <Stepper.h>`):** 4-pin (`Stepper s(stepsPerRev, p1, p2, p3, p4);`) and 2-pin (`Stepper s(stepsPerRev, p1, p2);`) constructors with automatic `OUTPUT` pin setup, `setSpeed(rpm)`, `version()`, and non-blocking yielding `step(n)` firing chronological sub-frame coil updates and oscilloscope pulses (`28 B` SRAM per instance).
- **`F("text")`** is the text itself.

### Multi-Board Buses (`scripts/simulation/bus_manager.gd`)

`CircuitSimulator` owns one `BusManager` (`get_bus_manager()`, exposed on `Workshop.get_bus_manager()`). `BusManager.sync_circuit()` caches topology-level ground planes (joining all `TYPE_GND` pins per non-grid component plus solver ties) and built-in peripheral hooks (`ComponentBehavior.get_i2c_device()` / `get_spi_device()`) once per `CircuitTopology` build so `evaluate_mcu_pins()` stays O(1).

- **Electrical routing & shared GND:** every I2C, SPI, and UART transfer verifies exact Union-Find supernode connectivity on the bus lines AND physical shared common GND (`shares_common_gnd()`). Missing GND causes clean I2C NACK (`2`), `0xFF` SPI reads, and dropped UART bytes while preserving `GroundChecker`'s `"No common GND"` warnings.
- **Same-millisecond SPI CS:** `is_net_low()` checks live `McuRuntime.get_pin_states()` before falling back to solved voltages so `digitalWrite(CS, LOW); SPI.transfer(...); digitalWrite(CS, HIGH);` works inside one 1 ms slice.
- **Event log & waveform pulses:** every transaction appends a `BusEvent` (`MAX_EVENTS = 512`, `KEPT_EVENTS_SEC = 17.0`) with a per-bus timeline cursor so back-to-back frames do not overlap. When an oscilloscope listener is active (`CircuitSimulator.has_step_listener()`), `BusManager` emits absolute-voltage `SignalState.Pulse` bit trains (`is_absolute = true`) aligned to each decoded frame.
- **Extension hooks for peripherals:** `BusManager.register_i2c_device()`, `unregister_i2c_device()`, `register_spi_device()`, `unregister_spi_device()`, `tm1637_update()`, plus `ComponentBehavior.get_i2c_device()` / `get_spi_device()`. `McuSimulation.stop()` calls `BusManager.reset_boards()` so circuit topology and built-in peripheral hooks remain live during `setup()` at `t = 0`.

### Serial & Addressable Displays

- **`led_matrix_8x8` (`LedMatrixBehavior`, `simulation.type = "led_matrix_max7219"`):** 32 × 34 × 14 mm MAX7219 module (`VCC`, `GND`, `DIN`, `CS`, `CLK`), square top enclosure cutout (`panel_mountable: true`), single shared UV-mapped 64-dot `ArrayMesh` (`MatrixDots`) driven by per-instance `8×8` albedo/emission `ImageTexture`s (`emission_enabled = false` when dark/unpowered/shutdown). Integrates with `#include <LedControl.h>` (`LedControl`, `shutdown`, `setIntensity`, `clearDisplay`, `setLed`, `setRow`, `setColumn`) over software SPI on any 3 GPIO pins via `ComponentBehavior.get_spi_device()` (`miso: ""`) and `BusManager.spi_transfer()`, so frames decode cleanly in `LiveBusDecoder`. Stamps dynamic MNA current (`5 mA` quiescent + `5 mA` per lit dot × `(intensity + 1) / 16`, up to `325 mA` at 5 V). Headless getter: `ComponentInstance.get_matrix_state()`.
- **`display_7seg_4digit_tm1637` (`Tm1637Behavior`, `simulation.type = "tm1637_4digit"`):** 42 × 24 × 11 mm 4-digit red 7-segment display with center colon (`CLK`, `DIO`, `VCC`, `GND`), rectangular top cutout (`panel_mountable: true`), 29 per-instance isolated segment + colon materials. Integrates with `#include <TM1637Display.h>` (`TM1637Display`, `setBrightness`, `showNumberDec`, `showNumberDecEx` with `0x40` colon mask, `setSegments`, `clear`, `encodeDigit`, `SEG_A..SEG_G`, `SEG_DP`) via `BusManager.tm1637_update()` (proprietary 2-wire `CLK`/`DIO` — intentionally NOT registered on I2C and invisible to I2C scanners). Stamps dynamic MNA current (`2 mA` quiescent + `2.6 mA` per lit segment/colon LED × `(brightness + 1) / 8`, up to `80 mA` at 5 V). Headless getter: `ComponentInstance.get_tm1637_state()`.
- **`ws2812b_ring_12` (`Ws2812bBehavior`, `simulation.type = "ws2812b"`, `layout = "ring"`, `led_count = 12`):** Circular 37 mm OD / 23 mm ID / 4.5 mm dark matte PCB ring (`VCC`, `GND`, `DIN`, `DOUT`), circular top cutout (`panel_mountable: true`), 12 evenly spaced 5050 SMD RGB LEDs with per-LED `duplicate()` materials. Raised `Ws2812bBehavior.MAX_LED_COUNT` from `8` to `64`. Reuses `#include <Adafruit_NeoPixel.h>`, unified headless getter `ComponentInstance.get_ws2812b_colors()`, and dynamic MNA current (`2 mA` quiescent + `60 mA` per full-white LED, `722 mA` max). Supports `DOUT` → `DIN` daisy-chaining in `CircuitSimulator` (`ring -> ring` and `ring -> ws2812b_strip_8`) with cycle protection, upstream power checks, and shared common GND enforcement while leaving `ws2812b_strip_8`'s 3-pin contract unchanged.
- **`lcd_16x2_i2c` (`Lcd16x2Behavior`, `simulation.type = "lcd_16x2_i2c"`):** 80 × 13 × 36 mm 16×2 HD44780 character LCD with PCF8574 I2C backpack (`GND`, `VCC`, `SDA`, `SCL`, right-angle `-X` male header), top viewing-window cutout (`panel_mountable: true`), green matte PCB, dark metallic bezel, and per-instance `ImageTexture` (`104 × 28` px) rendering 5×8 dot-matrix glyphs plus 8 custom characters (`0..7`), flushed via a `dirty` flag at most once per frame. Configurable I2C address (`0x27` default, `0x3F` alternate) lazily mounted in `InspectorPanel` (`InspectorOptionSection`, keeping `InspectorPanel` at `499 / 500` nodes for non-LCD parts) with Undo/Redo, Duplicate, and `.microlab.json` persistence. Integrates `#include <LiquidCrystal_I2C.h>` over `BusManager.i2c_write()` with `ComponentBehavior.get_i2c_device()` (`get_address` live lookup) so I2C scanners and `LiveBusDecoder` see its configured address. Stamps dynamic MNA current (`2 mA` backlight OFF vs `22 mA` backlight ON at 5 V). Headless getter: `ComponentInstance.get_lcd_state()` / `CircuitSimulator.get_lcd_state()`.
- **`tft_spi_160x128` (`TftSpiBehavior`, `simulation.type = "tft_spi_160x128"`):** 35 × 6.5 × 56 mm 1.8" 160×128 RGB565 color SPI TFT breakout (`VCC`, `GND`, `CS`, `RST`, `DC`, `MOSI`, `SCK`, `BL` where `BL` is `gpio` so tying `BL` to `GND` turns the backlight off without a short circuit; `vcc_min_v: 3.3`, `vcc_max_v: 5.5`, `logic_v_tolerant_max: 5.5` for zero warnings on 5 V and 3.3 V boards), top glass cutout (`panel_mountable: true`), matte red PCB, dark bezel, and per-instance `128 × 160` RGB `ImageTexture` flushed via a `dirty` flag at most once per frame. Integrates `#include <Adafruit_GFX.h>` + `#include <Adafruit_ST7735.h>` (3-arg hardware SPI and 5-arg software SPI) and basic `#include <TFT.h>` aliases over `BusManager.tft_dispatch()` / `BusManager.spi_transfer()` (decoding cleanly in `LiveBusDecoder`), with streamed SPI SRAM accounting (~96 B library + 64 B struct so ATmega328P Uno R3 / Nano V3 runs cleanly) while preserving `Adafruit_SSD1306`'s exact method surface. Stamps dynamic MNA current (`10 mA` backlight OFF vs `50 mA` backlight ON at 5 V). Headless getter: `ComponentInstance.get_tft_state()` / `CircuitSimulator.get_tft_state()`.

### Sketches in the Circuit (`scripts/simulation/mcu_simulation.gd`)

`Workshop` owns one `McuSimulation`. Starting the simulation compiles the sketch of every board that has one, clears the serial monitor if there is any, and runs `setup()` and the first pass of `loop()` at 0 ms. Stopping drops all runtimes and driven pins; the serial output stays readable.

- **Loop:** `Workshop._process()` calls `advance(delta, 4 ms)`. Virtual time moves in 1 ms slices, all boards in turn. After a slice, only if a runtime's `state_dirty` is set, pin states, OLED lines and the OLED picture go to `CircuitSimulator.set_mcu_state()`, the circuit is solved, and the solved voltages go back with `read_circuit()`. HUD, hovered pin and multimeter refresh once per frame, only after a solve.
- **Same-millisecond reads:** a sketch sees the effect of its own outputs from the next millisecond on, so put a `delay(1)` between writing a pin and reading another pin wired to it.
- **Frame budget:** 4 ms of wall-clock time for all boards together. Sketches are interrupted when it is used up; one solve can run over it. Up to 100 ms of unfinished time is caught up in later frames, the rest is skipped, so a too busy sketch runs slower than real time.
- **Tests:** `Workshop.step_mcu_simulation(delta_sec)` runs exactly that much virtual time without a limit. Call `set_process(false)` on the workshop first.
- **Short circuit:** the clock of all boards stands still while the supply is cut and goes on when the short is gone, for example after releasing a button.
- **Serial:** output is shown at most every 50 ms while frames run. With several programmed boards each line starts with `[instance_id]`. Compile and runtime errors appear as their own line.

### From Sketch to Bench at a Glance

From the text in the editor to the parts on the bench:

| Step | Class | Notes |
|---|---|---|
| Tabs | `SketchTabs`, `McuBoardBehavior.firmware_tabs` | `sketch.ino` plus `.h`, `.hpp` and `.ino` tabs, `firmware_tabs` in project files |
| `#` lines | `McuPreprocessor` | joins the tabs, `SourceMap` keeps the tab and line of each line |
| Tokens | `McuLexer` | also used by the macros |
| Bytecode | `McuCompiler` | types are resolved here; `CLASSES` and `METHODS` hold the libraries |
| Execution | `McuRuntime` | stack machine with a virtual clock, interrupts, serial input, tones, servos and the display buffer |
| Circuit | `McuSimulation`, `CircuitSimulator` | 1 ms slices, 4 ms of wall-clock time per frame |
| Errors | `sketch_failed` → `CodeEditorPanel.show_error()` | opens the tab and marks the line |

### Speed of the Sketches

`tests/test_mcu_cpp_and_libraries.gd` measures and prints these values (lines with `BENCHMARK`). Debug build, headless, Intel Core i5-13420H, two runs with nothing else under test. A frame at 60 fps has 16.7 ms.

| Workload per frame of 1/60 s | Instructions | Interpreter alone | With circuit and parts | Inside the 4 ms limit |
|---|---|---|---|---|
| Busy: 64 array cells with bit operators and `switch`, `micros()`, `Servo`, one OLED picture with 16 bars | 4,877 | 1.8 ms (95%: 3.5–3.8 ms) | 2.3–2.5 ms | 97–100% of real time |
| Stress: the same with 3 to 4 pictures | 15,614 | 5.7–6.3 ms | 7.0–7.6 ms | 42–50% of real time |
| `07_uno_radar_oled` | — | — | 0.06 ms, 3.0–3.3 ms in frames with a new picture (95%) | 100% of real time |
| `08_uno_serial_interrupt_synth` | — | — | 0.5 ms | 100% of real time |

- **Rate:** 2.3 to 2.5 million bytecode instructions per second, drawing included. The instructions are counted by a copy of the interpreter with a counter that the test builds, so the real one has none. Their number is the same in every run.
- **Compiling:** 6 to 9 ms (median) for sketches of about 60 and 105 lines with a tab, `Servo.h` and `Adafruit_SSD1306.h`.
- **Spread:** on a laptop that clocks its processor down, the same work took three to four times as long, and the busy sketch fell to 36–53% of real time inside the 4 ms limit. The limits of the test (half a frame for the busy sketch) therefore use the fastest third of the run.


## 6. Live Circuit Simulation (`scripts/simulation/circuit_simulator.gd`)

`CircuitSimulator` (`class_name CircuitSimulator`, `RefCounted`) evaluates live circuits when Simulation Mode is toggled ON (`P` hotkey or HUD **Sim [P]** button):

1. **Zero-Impedance Supernodes (Union-Find):** Unions all placed jumper wires (except ends in unsoldered perfboard pads, section 5), component `internal_nets` (breadboard rails/columns, tactile button sides `1A–1B` and `2A–2B`), perfboard solder bridges, any currently latched-ON `button` components (bridging all 4 button pins `1A/1B ↔ 2A/2B`), any `toggle_switch` that is ON, the legs of mounted parts with their holes (section 5), and any potentiometer section below `0.01 Ω` (wiper at an end stop), so nothing divides by zero.
2. **Short-Circuit Power Cutoff:** `CircuitGraph` checks the wiring, `CircuitSimulator` also what a pressed button or a driven pin adds. Both use `SupplyLoops` (below). If a short exists, power delivery halts immediately: all LEDs turn OFF, power source indicators turn red, offending wires glow emissive red, every pin reports `SHORT CIRCUIT`, and the HUD displays the red short-circuit warning banner. The warning carries the largest fault current as `current_a` (0 where power and GND pins simply met).
3. **MNA Solve:** `MnaSolver` gives true node voltages, including loaded dividers, parallel paths and supplies that float. See "Circuit Solver" below. Resistors (the value set on each part) and potentiometers (`R1 = max_R × pos` for `PIN_1 ↔ WIPER`, `R2 = max_R × (1 - pos)` for `WIPER ↔ PIN_3`) are its resistances. Each diode or LED junction sits on its curve (`DiodeCurve`). The curve of an LED is nearly a step, so a lit LED clamps its anode to `forward_v` above its cathode. The HUD pin badge shows rails as `5.0V`, computed voltages as `2.50V`, plus `GND (0V)` and `Floating`.
4. **LED / RGB LED Brightness & Overcurrent:** Each junction (`A→K`, or `R/G/B→GND`) reports `current_a`, `series_resistance_ohm` (lowest resistance to a rail and to GND, through conducting LEDs) and `brightness = sqrt(I / 13 mA)` capped at `1.0`, which scales emission and `OmniLight3D` energy (`120 mm` normal / `160 mm` overcurrent range via `Units.mm()`). RGB channels are summed into one emissive and light color. A lit junction with `0 Ω` total series resistance is flagged for overcurrent, per channel on RGB LEDs, and the HUD displays `⚠ LED Overcurrent: add a current-limiting resistor`.
5. **Interactive Pushbuttons & Clean Stop Reset:** While simulating, workbench editing/wiring/undo are locked; clicking a `button_tactile_6mm` in 3D toggles its latched state, depresses/releases `ButtonCapMesh` by `0.5 mm` (`Units.mm()`), consumes the mouse click before `CameraRig`, and re-evaluates `CircuitSimulator`. Stopping simulation clears all electrical state, turns off all LEDs/lights/banners, releases latched buttons, and unlocks normal editing. Potentiometer `wiper_position` is user data and is preserved.

6. **Buzzer & OLED:** both are ideal loads that draw no current and are evaluated from the solved pin voltages. A buzzer sounds when neither pin floats and `V_POS - V_NEG >= min_v`. An OLED turns on when VCC is at least `min_v` above its GND pin, in the same circuit. Its I2C line reads connected when SDA and SCL reach separate signal pins of one MCU board (a `Boards` part with `i2c` pins). A short circuit or stopping the simulation turns both off.
   - `OledScreen` is mounted on the top face for procedural and `.glb` models alike, and renders its `SubViewport` with `UPDATE_ONCE` only when the text changes.
   - `PiezoTonePlayer` never starts playback when `DisplayServer` is headless.

### Circuit Solver (`scripts/simulation/mna_solver.gd`)

| Class | What it does |
|---|---|
| `MnaSolver` | Modified Nodal Analysis for any linear DC circuit. Nodes are plain numbers; it knows nothing about parts |
| `DiodeCurve` | Current of one junction at a voltage, and the way back |
| `BjtModel`, `MosfetModel` | Currents of a transistor and their slopes |
| `NewtonSolver` | Finds the voltages of all junctions and transistors of an `MnaSolver` |
| `CircuitNetwork` | The nodes of a `CircuitTopology` as one `MnaSolver`, its junctions, the parts of a PWM period and the steps of the capacitors |
| `CircuitSource` | A voltage between two nodes: a supply, a rail of a board, or a driven pin |
| `SupplyLoops` | Short circuits: sources joined by nothing but wire |

- **Unknowns:** one row per node with an unknown voltage and one per source with an internal resistance, for its current. Ideal sources that can be followed from the 0 V of their circuit need no row, because both ends are known.
- **Only nodes that matter:** a node gets in when a source, a resistor, a capacitor or a diode is on it. The 830 holes of a breadboard and the 192 pads of a perfboard add nothing: 50 resistors make a matrix of 51 rows, wired pin to pin or over both boards.
- **Elimination:** Gaussian, on `PackedFloat64Array`, with partial pivoting (rows are swapped only when the diagonal is below 1% of its column, which keeps the matrix sparse) and zeros skipped. A pivot below `1e-13` means that there is no solution: `solve()` returns false and all unknown voltages are 0. Nodes that open branches cut off get `GMIN_S` = 1 nS to 0 V.
- **What is kept:** `CircuitTopology.networks` holds the networks until a wire, mounted part, solder joint, button or value changes. `MnaSolver` keeps the factors per combination of conducting diodes, so new voltages only cost a substitution. `CircuitNetwork` keeps solved phases, so a blinking or fading pin repeats nothing.

| Unknowns | New matrix | Kept matrix |
|---|---|---|
| 15 | 0.07 ms | 0.007 ms |
| 30 | 0.13 ms | 0.013 ms |
| 50 | 0.25 ms | 0.021 ms |

Best of 15 runs on a Core i5-13420H with the editor build. `test_mna_solver_and_thermals` prints the time of the solver on a full bench and fails when a median frame takes more than half of 16.7 ms. In the app, `evaluate_mcu_pins()` takes 0.2–0.5 ms with 15 to 50 resistors. `evaluate()` after a change of the wiring takes 5–8 ms with both boards, most of it because of their 1,000 pins (0.7–2.8 ms without them).

**Supplies.** `ComponentBehavior.get_supply()` returns `{ pos, neg, volts, ohm, max_a }` for parts with `specs.r_int_ohm`: `battery_aa_1v5` 0.15 Ω, `battery_9v` 1.0 Ω, `power_supply_5v` 0.05 Ω. They stand between any two nodes and add up in a row. Rails and pins of boards are ideal sources against a GND pin of the board. All GND pins of a board are one piece of copper (`add_tie()`), also without power.

**Islands.** Nodes that are connected with each other share an island number (`"island"` in the pin state) and one 0 V: the GND of a powered board, or else a negative end of a supply, first those of type `gnd`, then the lowest of a stack. The order of the parts decides between equals, so the choice is always the same. A diode that carries no current does not connect two islands. A node without any source floats. Voltages of different islands cannot be compared: `CircuitSolution.get_difference_v()` returns `NAN`.

**Common ground.** `CircuitSimulator.strict_common_ground` is `true`: two circuits share a ground only where a wire joins them. `false` joins the GND pins of all powered boards and of supplies with a `gnd` pin, as before the MNA solver. No suite and no example needs `false`; all pins of the ten examples read the same either way. When two circuits meet without a common ground, see "No Common GND".

**Short circuits (`SupplyLoops`).** Only sources and wires are looked at, so whatever current flows there is a fault, and no load can look like one.
- Power and GND pins on one node are a short, unless two supplies meet there with opposite ends: that is a series connection, and only current decides. Both ends of one supply on a node are always a short.
- In a loop, a supply is shorted above its `max_current_ma`, a driven pin above 0.1 A. A closed ring of cells, or 9 V across a 1.5 V cell (6.5 A), is found this way. Equal cells side by side are fine.
- The rail of a board without a sketch gives way to a higher voltage, as behind a diode. That is no short, but a compatibility hint.

### Circuits in Time

`CircuitSimulator.step_circuit(dt_sec, budget_usec = 0)` moves all capacitors on in steps of 1 ms. It never reads the wiring: `topology_build_count` stays the same, and only voltages in kept matrices change.

- **Who calls it:** `Workshop._process()`, directly or through `McuSimulation.advance()` when sketches run. Then every slice of the sketches is one step (`step_pins()`), so `analogRead()` sees the curve, the same at any frame rate. Tests call `step_circuit()` for the circuit alone or `Workshop.step_mcu_simulation()` for both, without a limit.
- **Before the first step** `evaluate()` gives the settled DC picture with all capacitors open. `step_circuit(0.0)`, the first thing after Start, lets time begin with empty capacitors. From then on `evaluate()` keeps the charges, also when a button changes the wiring. Stop forgets them.
- **Capacitor:** backward Euler with the ESR in series, as one branch of `dt / C + ESR` ohms with the stored voltage as its drop. That is `G_eff = G_eq / (1 + G_eq × ESR)` with `G_eq = C / dt`. Capacitors are no part of `SupplyLoops`, so an inrush is never a short circuit. A charged capacitor can feed an island on its own (from `MnaSolver.MIN_STORED_V`, 5 mV).
- **Budget:** 3 ms of wall-clock time per frame, or 4 ms for sketches and circuit together. Up to 100 ms wait for later frames, more is skipped, so a heavy circuit runs slower than real time while the frame rate holds. When nothing moves any more (`SETTLED_V`), steps cost nothing until a voltage changes.
- **PWM:** each step solves the HIGH and the LOW part from the same charge and adds them up by weight, as decided below.

| Accuracy, 10 kΩ + 100 µF at 5 V | Simulated | Ideal |
|---|---|---|
| Charging, 1 s | 3.1596 V | 3.1606 V |
| Charging, 5 s | 4.9662 V | 4.9663 V |
| Discharging from 4.966 V, 1 s | 1.8280 V | 1.8270 V |

At most 1.02 mV off while charging. The error grows with `dt / τ`, so an RC of a few ms is visibly rounder than a real one, and anything faster than 1 ms jumps to its end.

**Diodes (`NewtonSolver`).** `I = I_s × (e^(V / slope) − 1)` with a resistance in series, straight on above 10 A so that nothing overflows. The curve goes through `forward_v` at 10 mA. The 1N4007 has a slope of 35 mV and 0.05 Ω. LEDs have 0.1 mV and 0.1 Ω: they keep the sharp `forward_v` on which brightness and older projects rely.
- The junction voltage is the drop of a branch, so an iteration needs no new matrix. `MnaSolver.get_drop_response()` boils the circuit down to one row per conducting junction, and Newton runs on that.
- Steps up are limited as in SPICE (`pnjlim`), steps down go by current where the curve is steep. Every solve starts from the last one. It ends below 0.1 mV, or after 30 iterations per combination of conducting junctions; `get_solver_stats()` counts what did not converge.
- Measured: 150 random circuits with 8 diodes each and up to 400 V, all solved, at most 16 iterations.

| 1/60 s with a breadboard, a perfboard, 3 capacitors, a diode and an LED (1,042 pins) | |
|---|---|
| `step_circuit()`, 16–17 steps | 1.0 ms (worst frame 1.5–2.5 ms) |
| Newton iterations per solve | 1.1 on average, at most 12 |
| Everything settled | under 0.02 ms |

The heaviest case measured so far is in `test_mna_solver_and_thermals`: a Nano that draws on the OLED, fades an RC filter with PWM and clicks the relay, with a breadboard and a perfboard (1,090 pins), on an RTX 4060 laptop, headless. A capacitor that never stops moving on a PWM pin means two solves in every 1 ms step.

| Full bench, per frame | |
|---|---|
| Sketch and circuit without a limit | 6.7 ms on average and median |
| Circuit alone without a limit | 4.0 ms on average |
| With the budget, called 60 times a second | 4.9 ms median; about 70% of real time |
| In a window at 1920 × 1080, 144 Hz screen | 142 FPS, 100% of real time (the budget is per frame, so more frames give more of it) |
| In the same window, capped at 60 FPS | 59.9 FPS, about 60% of real time, 99th percentile frame 21 ms |

### Transistors and Relay

| Part | Pins | Model |
|---|---|---|
| `transistor_npn_2n2222` | `E`, `B`, `C` | `BjtModel`, Ebers-Moll: off below 0.55 V, `I_C` = 100 × `I_B`, about 0.2 V when saturated |
| `mosfet_n_irlz44n` | `G`, `D`, `S` | `MosfetModel`, square law: threshold 1.6 V, fully open from 3.0 V with 0.03 Ω, gate 10 MΩ, body diode |
| `relay_5v_spdt` | `COIL1`, `COIL2`, `COM`, `NO`, `NC` | Coil 70 Ω, contacts 0.05 Ω or 100 MΩ, pulls in at 3.75 V, lets go at 1.0 V, both after 8 ms |

- **All their pins are `analog`,** for the same reason as those of capacitors: with `power` or `gnd`, `CircuitGraph` would report a rail on a collector or a contact as a short circuit.
- **Transistors in the matrix:** their branches are always there and only the drops change, as with diodes, so the factors are kept. `NewtonSolver` limits the steps of each junction and gate on its own.
- **Relay:** both contacts are always in the matrix, and switching only calls `set_branch_on()`. `CircuitTopology` is not built again (`topology_build_count`), and the matrices for both positions are kept. `CircuitGraph` never joins `COM` with a contact.
- **Delay:** `CircuitSimulator._advance_relays()` counts the 8 ms in steps of 1 ms. `relay_switched` makes the click. An `evaluate()` before the first step shows the contacts at rest.
- **Flyback:** when a coil that was on drops below `drop_out_v` and no junction lies across its two nodes, a `flyback_missing` warning stays until the wiring changes or the simulation stops. The voltage spike itself is not simulated and harms nothing.
- **On a breadboard** the relay straddles the trench: `mount.footprint_mm` has its two rows 7.62 mm apart and each of the five pins in a column of its own, so no two share a strip. The lugs for wires are on its long sides.

### Heat and Burnout

`evaluate()` only fills in warnings. Time, and with it heat, passes in `step_circuit()`.

1. **`OverloadChecker`** compares the solved circuit with `ComponentData.specs` and hands a ratio (1.0 is the limit) and a reason per part or pin to `ThermalModel`.
2. **`ThermalModel`** has one temperature per part and per pin of a board, from 25 °C. At a ratio of 1.0 a part settles at 60 °C. Above it, it rises to 150 °C in `1.5 s / √ratio`, at least 0.25 s.
3. **From 85 °C** it smokes, **at 150 °C** it is burned out: `CircuitTopology.remove_part()` takes it out, or its pin loses its source, and the circuit is solved again on the same step. The wiring is not read again.
4. **Stop** forgets all of it. Nothing about heat is saved.

| Limit | What counts |
|---|---|
| `max_pin_ma`, `max_total_ma` | Current of one pin (only this pin burns out), and of all pins together (the board) |
| `vcc_max_v` × 1.1 | Supply of a module. Too little never heats: 3.3 V on an HC-SR04 stays a hint |
| `logic_v_tolerant_max` | A signal on a pin of a board, from `CompatibilityChecker.excesses`. Only this pin burns out |
| `max_current_ma`, `max_collector_ma`, `max_drain_a`, `max_contact_a`, `max_power_mw`, `coil_max_v` | Load of the part |
| `polarized`, `v_max_v`, `v_ceo_max_v`, `v_ds_max_v` | More than 1 V the wrong way round, or too much voltage |

- **Settled circuits** still cost nothing: `_get_steps_to_event()` finds how far away the next burnout or contact is, and time jumps there in one go. While capacitors move, loads are measured every 5 steps.
- **One at a time:** when several parts would burn out on the same step, only the one with the worst load does, because the open circuit may save the others.
- **Look:** `HeatEffects` is made with the first smoke and freed by Stop. Smoke and the dark puff are two `CPUParticles3D` with the picture of `SolderSmoke`. Soot is one shared `material_overlay`, so the materials of a part are never touched. A burned pin leaves a black spot on the board (`get_burn_mark_mm()`).
- **UI:** a terracotta banner for damage (at most 3 lines), **Temperature** in the Inspector, the red note on the specs card and the Serial Monitor. `get_thermal_state()` and `is_burned_out()` give the same to tests.

### No Common GND (`scripts/simulation/ground_checker.gd`)

`strict_common_ground` leaves separate supplies apart, so a transistor between two of them stays off. `GroundChecker` says why.

- **Domain:** all that one supply or board holds together. A wire between two GND pins makes one domain out of two.
- **Warning:** two domains touch each other through a part or a signal wire, and there is no second way back. Two circuits that only stand side by side never touch, and a row of batteries is no problem either.
- It names the part where they meet, and shows as an amber banner, on the specs card and in the Serial Monitor. A GPIO pin counts whether it is HIGH or LOW, so a blinking pin does not make the warning blink.
- `remove_part()` makes a new checker, because it counts junctions and transistors by their place in the lists.

### PWM and Time: the Way to Go

Capacitors, curved diodes (both above) and an oscilloscope need time in the solver. Measured with an LED behind 220 Ω and two RC filters on a 3.3 V pin at 490 Hz:

| Strategy | Result |
|---|---|
| Average voltage of the pin | LED dark up to level 154 of 255, because 1.99 V is below its 2.0 V |
| Following time in steps of 1 ms | Frames differ by 12% at level 128: the steps beat with the 2.04 ms period |
| Following time in steps of 0.1 ms | 167 steps per frame (1.0 ms for this small circuit, estimated 3.5 ms for 50 unknowns), and level 4 still flickers by more than 100%, because its pulse takes 0.03 ms |
| **Hybrid: parts of the period, weighted** | Exact current at all levels 1–255 in every slice, RC filters exact, 0.4 ms per frame, estimated 0.7 ms for 50 unknowns |

**Decision: hybrid.** All four points are in the game.

1. **Slices of 1 ms** as in `McuSimulation`. Each is solved once per part of the PWM period, with pins fully HIGH or LOW. All parts begin at the same capacitor voltages, and `v_next = Σ weight × v_part`. For resistors and capacitors that is exactly the backward Euler step of the averaged circuit. LEDs and buzzers see the peak, so nothing goes dark below 2 V and nothing beats with the frame rate.
2. **Capacitors as companion branches:** `add_storage(a, b, dt / C + ESR)` with the last voltage as the drop. Only the drop changes from step to step, so the factors are kept.
3. **Curved diodes** change only the drop of their branch per iteration, so they keep the factors as well.
4. **Oscilloscope waveforms** are not a by-product of the slices. They are worked out on demand by a second solver, see *Oscilloscope*.

### Lab Instruments at a Glance (`v0.8.0`)

| Piece | Where | Notes |
|---|---|---|
| Tools tile | `TactileDock`, `ToolsFlyout` | seven dock tiles; Solder `3`, Meter `M`, Scope `O` in one menu, only Solder locked while simulating, see *Tools Menu* in section 4 |
| Oscilloscope | `Oscilloscope`, `OscilloscopePanel`, `OscilloscopeScreen` | `CH1`–`CH4` and `REF`, cursors, `CH1 − CH2`, see *Oscilloscope* |
| Fast signals | `SignalState`, `ScopeNetwork`, `ScopeTracer` | hybrid capture: one sample per ms from the solver, PWM, tone, servo and HC-SR04 pulses worked out at full resolution |
| Protocol decoding | `ScopeBusDecoder` | interface and bus lanes only, no decoder yet |
| Saved scope | `ProjectSerializer` | optional `oscilloscope` block, `schema_version` stays `1`, see section 7 |
| Bench power supply | `LabSupplyBehavior`, `MnaSolver.add_limited_source()` | CV / CC, see below |
| Its display | `PsuScreen` | a `SubViewport` that renders only when a text changes |
| Enclosures | `ComponentData.is_bench_equipment()` | the supply is left out of `EnclosureLayout` |

`test_oscilloscope_and_psu` runs these together on one bench.

### Bench Power Supply (`LabSupplyBehavior`)

`power_supply_bench` has three values: `psu_voltage_v` (0–30 V), `psu_current_limit_a` (0.01–3 A) and `psu_output_enabled`. While the output is on, `get_supply()` returns the usual entry with a `limit_a`, which makes the source a limited one.

**Limited source (`MnaSolver.add_limited_source()`).** One row of the matrix, in one of three modes:

| Mode | Its row says | Right while |
|---|---|---|
| `SOURCE_REGULATES` (CV) | `V(pos) − V(neg) = volts − I × ohm` | `0 ≤ I ≤ limit_a` |
| `SOURCE_LIMITS` (CC) | `I = limit_a` | the output is not above what it would regulate to |
| `SOURCE_BLOCKS` | `I = 0` | something else holds the output above `volts` |

- `NewtonSolver` switches the modes together with the diodes: first all wrong ones at once, and if that goes round in circles, only the first wrong one. The current is exactly the limit in CC, not nearly, and nothing swings between the modes. The modes are part of the key of the kept matrices and of the start for the next solve.
- **Shorts:** the pins are typed `analog`, and `SupplyLoops` leaves limited sources out, so `POS ↔ NEG` is never a short circuit. In CC, `CircuitNetwork` counts the source as a resistance, so an LED at 20 mA is not reported as one without a resistor.
- **Rails:** a rail of a board gives way to a higher limited supply on the same nodes, with or without a sketch. Below the limit the supply holds the node; in CC the rail holds it and gives the rest.
- **No current flows back in.** More than 0.5 V above the set voltage gives the hint `supply_back_fed`, below −0.5 V `supply_reversed`. Both come from `CircuitSolution.add_hint()`, which any `evaluate()` may use.
- **Floating:** it has no `gnd` pin, so it needs a wire from `NEG` to the GND of a board. Through `VIN` it starts a Nano or Uno in the same `evaluate()`.

**Readings.** `evaluate()` takes the volts between the posts, and current and mode from `CircuitSolution.supplies`. `ComponentInstance.get_psu_telemetry()` returns `actual_voltage_v`, `actual_current_a`, `actual_power_w` and `regulation_mode` (`OFF`, `CV`, `CC`), and `get_psu_display_state()` the texts on the display. With the output off, the voltmeter still shows what the circuit puts on the posts. Behind a PWM pin the readings are averages, and `CC` means that it limits during some part of the period.

**Model.** Drawn in `_draw()`. Everything on the front plate is placed in `get_face_mm()`, whose Y axis points out of the plate, which leans back by 14°. `PsuScreen` renders once when a text changes; it is dark while the simulation is stopped, and its brightness stays below `GLOW_HDR_THRESHOLD`. The `OUT` button is an onboard control with a `facing`, so it cannot be clicked through the back. The knobs turn with the values and are not dragged.

**Inspector.** `InspectorSettingSection` is a slider, a number field and a button for each usual value. The slider of the current limit gives every decade the same room. All of it works while simulating; Undo waits until the simulation stops, as for every other value.

### Compatibility Hints (`scripts/simulation/compatibility_checker.gd`)

`CompatibilityChecker` compares the solved voltages with `ComponentData.specs`. Its hints never stop or change anything. `CircuitSimulator.get_compatibility_warnings(instance_id)` returns `{ type, severity, instance_id, pin_id, voltage_v, message }`; they are also part of `get_warnings()`.

| Type | When |
|---|---|
| `module_overvoltage` | Supply above `vcc_max_v` + 0.2 V |
| `module_undervoltage` | Supply above 0.5 V, but below `vcc_min_v` − 0.1 V |
| `board_overvoltage` | More than its own voltage on a supply pin of a board, such as 9 V on `5V` |
| `input_overvoltage` | More than `external_power.max_v` on the input of a board, such as 20 V on `VIN`. The board heats up and burns out, as with `board_overvoltage` |
| `logic_mismatch` | A signal above `logic_v_tolerant_max` on a pin of a board |
| `signal_overvoltage` | A signal above `logic_v_max` on a pin of a module |

- **Supply:** measured from the supply pin of the module to its return pin, and only when both are in one circuit.
- **Signals of modules:** the solver does not know the pulses on `ECHO` and `DQ`. The checker solves them on their own through the resistors around them (`_spread_signal()`), so a divider is recognized by its real voltage. The same result lets `get_distance_sensors()` read an HC-SR04 through a divider, as long as the pin still reads HIGH.
- **No flicker:** a hint stays until a wire, button or value changes the circuit (a new `CircuitTopology`), so a pin that blinks does not make it blink.
- **UI:** `WorkshopHUD.set_compatibility_warnings()` hands them to the amber banner (at most 3), the card of the selected part and the notes of the Serial Monitor. A short circuit hides them.
- **Specs card:** `InspectorSpecsCard` stands below the name of the part, in a scroll area of its own. Where the window is too low, `InspectorPanel._fit_height()` keeps `MIN_PIN_LIST_PX` for the pins first. `PartRowButton` draws the tooltip of the drawer.

### ESP32-C3, Sensors and Servo at a Glance

| Part | Pins | Sketch call | Without a working connection | State |
|---|---|---|---|---|
| `esp32_c3_supermini` | 16 (`3V3`, `5V`, `GND`, 13 signal pins) | `LED_BUILTIN` = `GPIO8`, lit while LOW | — | `firmware_code`, saved |
| `sensor_ds18b20` | `GND`, `VCC`, `DQ` | `ds18b20.readTempC(pin)` → `float` °C | `-127.0` | `temperature_c`, saved, undoable, live slider |
| `sensor_hcsr04` | `VCC`, `TRIG`, `ECHO`, `GND` | `hcsr04.readCm(trigPin, echoPin)` → `float` cm | `-1.0` | `distance_cm`, saved, undoable, live slider |
| `servo_sg90` | `GND`, `VCC`, `PWM` | `servo.write(pin, angle)`, 0–180 | the horn stays where it is | angle, runtime only, 90° after Stop |

- **No `pinMode()`:** none of the three calls needs it. `servo.write()` makes its pin an output, the two read calls leave the pins alone.
- **Supernode matching:** a board pin and a part's line are connected when they share a Union-Find supernode. Wires, breadboard columns and rails, soldered perfboard pads and bridges, and pressed buttons all count; a resistor in between does not. The ways in are `get_sensor_by_key()` for DQ, `get_distance_sensors()` for TRIG and ECHO together, and the angle per node in `_evaluate_servo()` for PWM.
- **Shared rules:** all three draw no current and run from 3.0 V with GND at 0 V. A short circuit switches them off and pauses the sketches.
- **ESP32-C3:** `GPIO8` is also the default SDA pin, as on the real board. A sketch that uses the LED and an OLED together needs other I2C pins, for example `GPIO6` and `GPIO7`. Its `.glb` is turned upright by `model_rotation_deg`.

### DS18B20 Temperature Sensor

- **State:** `ComponentInstance.get_temperature_c()` / `set_temperature_c()` (clamped to the part's range) and signal `temperature_changed`. Edit it through `WorkbenchInteraction.set_temperature_c()`, which records Undo.
- **Power:** an ideal load that draws no current. `CircuitSimulator.get_sensor_state(instance_id)` returns `{ powered, vcc_v, readable }`: powered means VCC is at least `min_v`, the GND pin is at 0 V and there is no short; readable also needs a DQ net that no rail, ground or driven pin holds.
- **Data line:** `get_sensor_by_key(pin_key)` finds the sensor whose DQ is in the same Union-Find supernode as the board's pin, so wires, breadboards and soldered perfboard buses all connect it. If several sensors share the line, the one placed first answers. No pull-up resistor is needed.
- **To the sketch:** `McuSimulation.read_circuit()` hands each runtime the temperatures of its pins after every solve. During a simulation, `temperature_changed` makes `Workshop` call it directly, without a new solve.

### HC-SR04 Ultrasonic Sensor

- **State:** `ComponentInstance.get_distance_cm()` / `set_distance_cm()` (clamped to the part's range) and signal `distance_changed`. Edit it through `WorkbenchInteraction.set_distance_cm()`, which records Undo.
- **Power:** an ideal load, powered by the same rule as the DS18B20. `CircuitSimulator.get_distance_sensor_state(instance_id)` returns `{ powered, vcc_v, readable }`.
- **Lines:** readable also needs TRIG and ECHO on two different supernodes, nothing driving ECHO, and TRIG driven by no rail and by no pin other than the trigger pin itself (sketches often set it LOW first).
- **Matching:** `get_distance_sensors(pin_keys)` returns `{ trigger pin: { echo pin: sensor } }` for one board. Both lines must belong to the same sensor, so swapped lines or halves of two sensors find nothing. Several sensors may share a trigger pin; on two fully shared lines the one placed first answers.
- **To the sketch:** `McuSimulation.read_circuit()` hands the distances over after every solve, and directly on `distance_changed`, like the temperatures.

### Motor Drivers and Steppers at a Glance (`v0.9.8`)

| Piece | Where | Notes |
|---|---|---|
| Clean launch (no boot splash) | `project.godot` | `boot_splash/show_image=false`, `boot_splash/bg_color` matching `ThemeBuilder.SCREEN_BG` so startup goes straight into `MainMenu` with no logo or flash |
| `driver_l298n` | `L298nDriverBehavior` (`scripts/components/behaviors/l298n_driver_behavior.gd`) | Dual H-bridge motor driver (`43 × 26 × 43 mm`, 13 `male_pin`s, `4.5–24 V` VMS, `2× 2 A` finite-impedance Thevenin channels, onboard 78M05 + external 5 V logic rail with zero backfeed, internal flyback clamp recognition, supply current reflection, >2 A / >28 V thermal burnout, lazy `L298nDriverStatus` Inspector telemetry) |
| `driver_uln2003` & `stepper_28byj48` | `Uln2003DriverBehavior`, `Stepper28byj48Behavior` | 4-ch open-collector Darlington sink (`R_on = 2.0 Ω`, `V_sat = 0.7 V`, `0.05 Ω` `COM–VCC` clamp, 4 per-instance red phase LEDs `A–D`) + 5 V unipolar geared stepper (`Ø 28 × 19 mm` aluminum can, `8.0 mm` eccentric shaft + pointer arm, `Ø 9.5 mm` panel-mount shaft cutout, 4× `50 Ω` MNA coils, 8-phase Wave/Full/Half-step physics with anti-double-count sub-frame MCU hook, lazy `Uln2003DriverStatus` & `StepperStatus`) |
| `#include <Stepper.h>` wrapper | `McuPreprocessor`, `McuCompiler`, `McuMemory`, `McuRuntime`, `CodeEditorPanel` | 4-pin & 2-pin `Stepper` constructors (auto-`OUTPUT` pins, multi-instance support, `~28 B` SRAM/instance), `setSpeed(rpm)` (`step_delay_us = 60,000,000 / (steps * rpm)`), `version() -> 5`, and **non-blocking yielding `step(n)`** firing chronological sub-frame pin-transition hooks & fast oscilloscope pulses while preserving `if`/`elif` chains in `_execute()` / `_binary()` |
| Two new presets (20 → 22) | `FirmwarePresets` | `l298n_motor_control` (PWM forward ramp → brake → reverse ramp → coast, strictly hardware PWM pins) and `stepper_sweep` (`#include <Stepper.h>`, `+512`/`-512` at 12 RPM) across all 6 MCU boards |
| Examples 19–20 (18 → 20) | `res://data/examples/` | `19_l298n_dc_motor_controller` (Nano V3 on perfboard inside watertight parametric enclosure, USB recess `3.23 mm`, 4× AA → ON toggle switch → L298N `VMS` + `5V -> Nano 5V`, panel-mounted DC motor, pot, button, RGB LED with 3× `220 Ω`) and `20_stepper_turntable_dial` (Nano V3 on perfboard inside watertight enclosure, USB recess `5.77 mm`, ULN2003 + 5 V PSU, lid-mounted 28BYJ-48 + `±45°` buttons + 16×2 I2C LCD, fast-polling `loop()` after `setup()` self-test); `ToggleSwitchBehavior` and `PotentiometerBehavior` set `keeps_examples: true` so live play during `Sim [P]` never triggers `res://` copy-on-edit |

`test_motor_drivers_and_steppers` runs these end-to-end: release `0.9.8` metadata & boot-splash config, 20-example `OpenProjectPanel` fit (`1600×900` & `1920×1080`, `en` + `uk`) and `TopBar <= 1600 px`, all 48 parts / 40 cutouts / 22 presets / 20 examples / 100% EN+UK translations with zero trademarks, `InspectorPanel` idle count (`< 500`, `450 / 500`) + 3 mount/collapse/reopen/deselect cycles with zero growth or orphan leaks, unpowered zero-emissive Bloom checks, interactive `19_` (including `>= 3.0 s` coast-down after switch OFF) and `20_` E2E simulation with zero `res://` writes, watertight binary `.stl` (`BASE`/`LID`/`PLATE`) export for both `19_` and `20_` (including `8.0 mm` stepper shaft cutout offset and `<= 6.0 mm` USB recess), all 20 examples with zero errors/warnings, `.microlab.json` round-trip, and legacy save fixtures.

### Pro Input and Sensors at a Glance (`v0.9.5`)

| Piece | Where | Notes |
|---|---|---|
| Lazy-mounted `InspectorPanel` | `scripts/ui/inspector_panel.gd` | `_sync_lazy_sections()` mounts/frees specialized controls (`I2C`, `Motion`, `Transistor`, `Relay`, `Motor`, `RotaryEncoder`, `Keypad`, `Dht22`, `Mpu6050`) on selection change, keeping idle count `450 / 500` with zero orphan leaks |
| `rotary_encoder_ky040` | `RotaryEncoderBehavior` (`scripts/components/behaviors/rotary_encoder_behavior.gd`) | EC11 20-detent quadrature encoder with permanent `10 kΩ` pull-ups (`VCC -> CLK/DT`) and switchable `10 Ω`/`100 MΩ` GND closures (`MnaSolver.add_switched_branch()`), emitting 2-bit Gray-code phases over `4 ms` ticks; supports polling and `attachInterrupt(FALLING)`; 3D LMB/RMB/`Shift+Scroll` + lazy Inspector controls, transient during `Sim [P]`, panel-mountable (`shaft` circular cutout) |
| `keypad_4x4` | `Keypad4x4Behavior` (`scripts/components/behaviors/keypad_4x4_behavior.gd`) | 16-key passive matrix modeled as genuine `10 Ω`/`100 MΩ` MNA branches between `(Ri, Cj)` pairs for authentic row/column scanning and multimeter continuity; 3D per-key clicking + lazy 4×4 Inspector grid (`60 ms` tap floor), transient during `Sim [P]`, panel-mountable (`button` rectangular cutout) |
| `sensor_dht22` | `Dht22Behavior` (`scripts/components/behaviors/dht22_behavior.gd`) | Single-wire temperature (`-40..+80 °C`) & humidity (`0–100 % RH`) sensor read via `CircuitSimulator.get_dht22_reading()` (verifying `3.3–5.5 V` supply, common GND, and wired `DATA`, returning `NAN` otherwise); saved & undoable outside `Sim [P]`, `keeps_examples: true` during `Sim [P]`, panel-mountable (`sensor` front grille cutout) |
| `sensor_mpu6050` | `Mpu6050Behavior` (`scripts/components/behaviors/mpu6050_behavior.gd`) | 5 V-tolerant GY-521 6-axis IMU on real `BusManager`/`Wire` I2C with dynamic post-MNA & per-lookup `AD0` address resolution (`V(AD0) - V(GND) >= 2.0 V -> 0x69`, else `0x68`), authentic register map (`0x75`, `0x6B`, `0x1B`, `0x1C`, `0x3B..0x48` 14-byte burst reads), live Pitch/Roll/Gyro/Level/Shake transient inputs, and `LiveBusDecoder` capture |
| `McuCompiler` / `McuRuntime` upgrades | `mcu_lexer.gd`, `mcu_compiler.gd`, `mcu_runtime.gd`, `mcu_memory.gd`, `bus_manager.gd` | right-associative short-circuiting ternary `?:`, `String` methods (`.length()`, `.charAt()`, `.substring()`, `.indexOf()`, in-place `.trim()`, `.toInt()`, `.toFloat()`, `.equals()`, `String(num, dec)`), `isnan()`/`NAN`, const-sized 2D arrays, and hardware-bound `#include <Keypad.h>`, `#include <DHT.h>`, `#include <MPU6050.h>` with realistic Flash/SRAM accounting (`&var` strictly confined to `MPU6050` out-args) |
| Four new presets (16 → 20) | `FirmwarePresets` | `rotary_encoder`, `keypad_pin`, `dht22_climate`, `mpu6050_tilt` across all 6 boards; preset dropdown capped at `300 px` height |
| Examples 17–18 (16 → 18) | `res://data/examples/` | `17_keypad_code_lock` (Uno R3 + 4×4 keypad + 16×2 LCD + SG90 bolt servo + buzzer + green/red status LEDs) and `18_dht22_weather_station` (Uno R3 + DHT22 + KY-040 interrupt encoder + MPU6050 + 16×2 LCD on shared I2C bus with saved `A4`/`A5` scope probes) |

`test_input_and_sensors_pro` runs these end-to-end: release metadata & gallery fit (`en` + `uk`), all 48 parts / 40 cutouts / 22 presets, `InspectorPanel` idle node count (`<= 500`) and lazy mount/unmount leak checks across the input & sensor parts, full simulation of `17_keypad_code_lock` and `18_dht22_weather_station`, transient `res://` safety during `Sim [P]`, watertight binary `.stl` validation for all 3 panel-mountable input & sensor parts, save/load round-trip + all built-in examples with zero errors/warnings, and 100% EN+UK translation coverage.

### Multi-Board Buses and Displays at a Glance (`v0.9.0`)

| Piece | Where | Notes |
|---|---|---|
| Multi-board buses (I2C / SPI / UART) | `BusManager` (`scripts/simulation/bus_manager.gd`) | electrical net routing, shared-GND check, `Wire.h` master/slave, `SPI.h` + software SPI, `Serial` / `Serial1` / `SoftwareSerial.h` |
| Oscilloscope Live Bus Decoder | `LiveBusDecoder` (`scripts/simulation/live_bus_decoder.gd`), `OscilloscopePanel` | collapsible `Bus` bar (`Off` / `I2C` / `SPI` / `UART`), aligned protocol pills & synthesized bit trains, zero dirty/autosave side effects |
| 5 new displays (36 → 41 parts) | `LedMatrixBehavior`, `Tm1637Behavior`, `Ws2812bBehavior`, `Lcd16x2Behavior`, `TftSpiBehavior` | `led_matrix_8x8` (`LedControl.h`), `display_7seg_4digit_tm1637` (`TM1637Display.h`), `ws2812b_ring_12` (`DOUT` → `DIN` cascade), `lcd_16x2_i2c` (`0x27`/`0x3F`, `LiquidCrystal_I2C.h`), `tft_spi_160x128` (`Adafruit_GFX.h` + `Adafruit_ST7735.h` / `TFT.h`, ~96 B SRAM) | all 5 panel-mountable with dynamic MNA current |
| Five new presets (11 → 16) | `FirmwarePresets` | `matrix_icon`, `tm1637_clock`, `ring_spinner`, `lcd_status`, `tft_dashboard` across all 6 boards |
| Examples 15–16 (14 → 16) | `res://data/examples/` | `15_dual_board_uart_lcd` (dual Nano V3 UART → LCD + TM1637) and `16_color_tft_matrix_dashboard` (Uno R3 + joystick → TFT + 8×8 matrix + 12-LED ring), both with saved scope probes |

`test_buses_and_displays` runs these end-to-end: release `0.9.0` & gallery fit (`en` + `uk`), all 41 parts & 36 cutouts, all 16 examples with zero warnings / zero copy-on-edit, live bus & display outputs on `15_` and `16_`, backward compatibility with legacy saves, watertight binary `.stl` export for all 5 new displays on one lid, and a 60-frame headless performance benchmark (`< 16.6 ms/frame`).

### Gadget Pack at a Glance (`v0.8.5`)

| Piece | Where | Notes |
|---|---|---|
| Joystick, photoresistor, motion sensor | `JoystickBehavior`, `LdrBehavior`, `PirBehavior` | live inputs while simulating, see below |
| DC motor, LED strip, 7-segment display | `DcMotorBehavior`, `Ws2812bBehavior`, `SevenSegmentBehavior` | see below; 36 parts in all, 6 of them programmable boards |
| Motor speed control | IRLZ44N on a PWM pin | the solver does the parts of the PWM period one by one, the motor takes the average |
| `Adafruit_NeoPixel.h` | `McuCompiler.CLASSES`, `McuRuntime`, `McuMemory` | see *Library Objects*; 3 bytes of SRAM per LED |
| `uint16_t`, `int16_t`, `uint32_t`, `int32_t` | `McuCompiler` | real widths and wrap-around, see *Firmware Runtime* |
| 7-segment display | 8 diodes on one common node | solved with the other diodes, needs one resistor per segment |
| Four presets | `FirmwarePresets` | 11 in all, on all six boards |
| Examples 11–14 | `res://data/examples/` | 14 in all, see *Built-in Example Projects* |
| Live play in examples | live inputs, `keeps_examples` | stick, lens, light and temperature make no copy |

`test_gadgets_and_examples` runs these together: the catalog, the console box and its `.stl` files read back, every new part in a circuit, all 14 examples, old saves, a combined bench with its frame cost, and the panels at 1920×1080 and 1600×900.

### Joystick, Photoresistor and Motion Sensor

| Part | In the circuit | What the user sets | State |
|---|---|---|---|
| `joystick_ky023` | two 10 kΩ potentiometers between `VCC` and `GND`, wipers at `VRX` and `VRY`; `SW` to `GND` while pressed, so it needs `INPUT_PULLUP` | `joy_x`, `joy_y` (`0.0`–`1.0`, `0.5` at rest), `joy_sw_pressed` | live input, back at rest after Stop |
| `sensor_ldr` | one resistor, 1 MΩ dark, 10 kΩ in a room, 500 Ω bright. A parabola through the logarithms of the three, so there is no kink | `light_level` (`0.0`–`1.0`) | saved, undoable, live slider, stays after Stop |
| `sensor_pir_hc_sr501` | 3.3 V behind 1 kΩ from `OUT` to `GND` while something moves, 0 V behind 1 kΩ otherwise and below 4.5 V | **Trigger Motion** (3 s), **Hold Motion**, or a click on the lens | live input, idle after Stop |

- **Live inputs:** Inspector controls and the click on the lens go through `Workshop._on_live_inputs_requested()`, which only works while simulating. It never touches `CommandHistory` or `AutosaveManager`, so a built-in example is not copied. Outside a simulation the controls are disabled and say why. Tests call `set_joystick_state()`, `trigger_motion()` and `set_motion_hold()` of `ComponentInstance` and solve the circuit afterwards.
- **Light and temperature in an example:** `light_level` and `temperature_c` (for example 12) are edits like `distance_cm`, but their value specs have `keeps_examples`. While an example is simulated, `set_component_value()` changes it without a step in the history, so no copy is made. The value stays on the bench and goes into the file with the next real edit. In a project of the user, and on a bench without a file, it is always an Undo step.
- **Outputs of modules:** `get_signal_output()` puts a source and a resistor of `ohm` between `OUT` and the return pin, with a node of its own (`@output`) between them. The matrix is the same for HIGH, LOW and no supply, only the voltage changes. `OUT` on `GND` is 3.3 mA and no short circuit. Whether the module has its supply is decided like for boards on `VIN`: `_solve_topology()` starts it and solves again. `GroundChecker` leaves these sources out, since a module is no supply of its own.
- **Pulse:** `advance_time()` runs in `_advance_parts()`, and `get_sec_to_change()` limits `_get_steps_to_event()`, so a pulse ends on its millisecond also where the circuit is settled and steps are skipped.
- **Heat:** the photoresistor takes 100 mW. In bright light it burns out on 9 V (162 mW); its `specs` have no `vcc_*`, since it has no supply of its own.
- **Joystick limits:** `VRX` and `VRY` reach `VCC`. Its `specs` have no `signal_out_pins`; an ADC pin that gets 5 V instead of 3.3 V is found by the solved voltage.

### DC Motor, LED Strip and 7-Segment Display

| Part | In the circuit | What it shows | Getter of `ComponentInstance` |
|---|---|---|---|
| `motor_dc_3_6v` | 22 Ω between `POS` and `NEG`, 227 mA at 5 V | the propeller turns; RPM, direction and mA in the Inspector | `get_motor_rpm()` (never negative), `get_motor_direction()` (1 is CW, seen from above), `get_motor_voltage_v()`, `get_motor_current_ma()` |
| `ws2812b_strip_8` | a load between `VCC` and `GND`: 2 mA, and 60 mA more for each white LED at 5 V | 8 lenses with a color each | `get_ws2812b_colors()` |
| `display_7seg_1digit` | 8 red diodes to `COM1`, which is also `COM2` | 7 bars and `DP`, as bright as their current | `get_segment_states()` |

- **Motor speed:** proportional to the average voltage over the PWM period, 0 below 0.6 V. The voltage is averaged after solving each part of the period, so 25 % on the gate of a MOSFET turns the motor at a quarter of its speed, on 3.3 V boards too. There is no back-EMF: the current is the same at rest and at full speed, and a turning motor needs no new solution.
- **Inertia:** `advance_motion()` follows the speed in simulated time, with an exact exponential, so the length of a frame makes no difference (`CircuitTopology.movers`). In a short circuit the motor runs down. The propeller on the bench turns at 1/16 of the real speed, otherwise it would flicker.
- **Motor damage:** `max_power_mw` 3,000 is reached at 8.1 V, and `armature_max_v` 7.5 in the `specs` burns it out above that already. It counts the RMS voltage, as heat does.
- **Loads that change:** a resistor section with `is_load` gets its value from `get_load_ohm()`. `CircuitNetwork.set_loads()` changes only its conductance, so the wiring is not read again; the values are part of the key of the kept phases, and `MnaSolver.MAX_KEPT_SETS` limits how many factors stay.
- **Frames:** `McuSimulation` hands the frames to `set_mcu_state()`. They go to every strip whose `DIN` is on the node of the pin, also through resistors (330 Ω in the line is usual), and need a common `GND`. A frame that changes nothing causes no solution (`takes_frames()`). With new colors `_solve_topology()` runs once more, with the new load.
- **Brown-out:** all white on a supply limited to 200 mA pulls `VCC` below 3 V, and the LEDs go dark but keep their colors. Without a supply they forget them.
- **Seat of the display:** the rows are 15.24 mm apart. On `breadboard_830` they fit the row pairs F/B, G/C, H/D and I/E, each with free holes next to every leg.
- **Glow:** dark lenses and bars have `emission_enabled = false`. Lit ones have an energy of 4.0 with a dark albedo: more bleaches the colors in the tone mapping.

### SG90 Servo

- **Model:** procedural, in `ServoBehavior.build_model()`. The horn hangs on the node `ServoHornPivot` at the output shaft and turns about local Y only, above the rest of the part (26.6 mm and up). Seen from above, 0° points right (+X), 90° to the rear (−Z) and 180° left (−X). The arm is 15 mm long and reaches over the 11.8 mm deep footprint. The pins are on a header on the left mounting tab, out of the arm's reach.
- **State:** `ComponentInstance.get_servo_angle_deg()` / `set_servo_angle_deg()` (limited to 0–180). It is runtime state: not saved, not duplicated, not undoable, and back at `default_angle_deg` after Stop.
- **Power:** an ideal load that draws no current, powered by the same rule as the DS18B20 (VCC at least `min_v`, GND at 0 V, no short).
- **Signal:** `servo.write()` puts the pin in output mode with `servo_deg` set. Any later `digitalWrite()`, `analogWrite()` or change of mode on that pin ends the pulses. In the circuit it is a PWM source like `analogWrite()`, with a pulse of 544–2400 µs every 20 ms, so shorts are found and the multimeter shows its small average voltage.
- **Moving the horn:** `CircuitSimulator` notes the angle per Union-Find node while it collects driven pins, and `_evaluate_servo()` turns every powered servo whose `PWM` pin is on such a node. `get_servo_state(instance_id)` returns `{ powered, vcc_v, driven, angle_deg }`. Without power or pulses the horn stays where it is. It jumps to a new angle at once; there is no turning speed.
- **Inspector:** a selected servo shows **Horn Angle** and **Servo Power**, refreshed by `Workshop` after every solve.

### Pins Driven by Sketches

- **Only programmed boards:** `set_mcu_state()` is called for boards with a loaded sketch. Every other board is a plain power source with floating signal pins, as before the sketch runtime.
- **Modes:** `OUTPUT` fixes its node at `logic_v` (HIGH) or 0 V (LOW). `INPUT` is open. `INPUT_PULLUP` is a 45 kΩ resistor to a supply node inside the board, so no wire to `3V3` is needed.
- **PWM:** the PWM period is split where pins switch (all go HIGH together, then LOW after their duty). Each part is solved with fully HIGH or LOW pins and weighted by its length. An LED therefore sees the peak voltage and its average current is `peak × duty`, lit from duty 1 to 255, while pins and the multimeter read the average voltage. At `analogWrite(pin, 128)` an LED gets half its full current although the multimeter shows 1.66 V, less than the LED's 2.0 V. An LED from `3V3` into the pin is lit in the LOW part. A buzzer sounds when the peak reaches `min_v`.
- **`tone()`:** solved like PWM with a duty of 50%, so a buzzer sees the full 3.3 V of an ESP32 or Blue Pill and not the average of 1.65 V, which is below its 2.0 V. `CircuitSolution.tones_hz` holds the frequency per node, and resistors pass it on. A buzzer plays the tone on either of its pins, and its own 2 kHz without one. `get_buzzer_state()` reports it as `frequency_hz`.
- **Shorts:** two different voltages on one node are a short if at least one comes from a programmed board (its driven pins or its supply pins). Two different rails of unprogrammed boards (`5V` to `3V3`) are not reported: the lower one gives way.
- **Speed:** `evaluate()` rebuilds the `CircuitTopology` (nodes, resistors, LEDs) and must be called after any wire, button or wiper change. `evaluate_mcu_pins()` reuses it, plus the networks and phases it has already solved, so a PWM fade does not solve anything again.

### Analog Voltage Divider

- A potentiometer is two resistor edges in the nodal solve, `PIN_1 ↔ WIPER` = `max_R × pos` and `WIPER ↔ PIN_3` = `max_R × (1 - pos)`. With `5V` on `PIN_1` and `GND` on `PIN_3`, an unloaded wiper reads `5.0 × (1 - pos)`: `5.0V` at 0%, `2.50V` at 50%, `GND (0V)` at 100%.
- Loads count. An LED on the wiper sees a Thevenin source of `5.0 × (1 - pos)` volts behind `max_R × pos × (1 - pos)` ohms, so its current and brightness follow the wiper.
- Every wiper change (3D click, `Shift+Scroll`, Inspector slider, undo) re-solves the circuit and refreshes LEDs, buzzers, OLEDs, the hovered pin readout and the multimeter.

### Sound Settings and Effects (`scripts/core/sound_effects.gd`)

- `Workshop` owns one `SoundEffects` node and passes it to `WorkbenchInteraction` and `Multimeter` (`setup_sounds()`). `RELAY`: contacts of a relay moved. `POP`: a part burned out. `CLICK`: tool switch, meter on / off and mode, pushbutton. `PLUG`: part placed or duplicated by hand, wire committed, probe placed. `SIZZLE`: solder added by hand. Loading, undo and redo are silent.
- The buffers are 16-bit `AudioStreamWAV`s built in memory with seeded noise. One sound plays at most once per frame.
- **Volume:** `sfx_enabled` and `sfx_volume` (`[audio]` in `settings.cfg`) apply to all workshop audio. Any new player must take its level from `SoundEffects.to_volume_db(base_db)` and check `SoundEffects.can_play()` before `play()`; that is also the headless guard. Muting never changes `is_buzzer_active()` or a meter reading.
- **Animations in tests:** they are skipped when headless. `ComponentInstance.animate_headless = true` runs them anyway.

### Menu Sounds (`scripts/core/ui_audio.gd`)

- `UiAudio` is an autoload, so a click is heard while the scene changes. It owns a second `SoundEffects` for the hover and click sounds of the main menu, pause overlay, Settings, Controls and Open Project. `SoundEffects.connect_buttons(root)` reaches it and does nothing when the autoload is missing.

### Music Playlist (`scripts/core/music_player.gd`)

- `MusicPlayer` is an autoload, so a track goes on while the menu and the workshop change places. It has no `class_name` (the autoload uses the name): preload the script for its type and get the node with its static `find()`.
- **Tracks:** every `.ogg` in `res://assets/audio/`, sorted by file name. The project ships with tracks by Scott Buckley (licenses in `CREDITS.md`); without tracks there is silence, and both widgets are hidden. Files are found in the editor and in an exported pack, where only their `.import` files exist.
- **Names:** `Artist - Title.ogg`, else the cleaned file name; a track number in front is left out. An optional `tracks.json` (`[{"file": "...", "title": "...", "artist": "..."}]`) sets names and order, and files it does not list follow. A file that cannot be played is dropped with a warning when its turn comes.
- **Playback:** `next_track()`, `prev_track()`, `toggle_pause()`; a finished track is followed by the next one, and the list goes round. Skipping ends a pause. Signals: `track_changed(title, artist)`, `playback_state_changed(is_playing)`, `playlist_changed`.
- **Settings:** `ambient_enabled` (on) and `ambient_volume` (0.35) are independent of the sound effects. Muting pauses the track, so it goes on at the same place. When headless no file is opened and nothing plays, but `is_playing()` and the playlist work as usual for tests.
- **`MusicStrip`** (`TopBar`, workshop): two small skip buttons with a pause button between them (`get_play_button()`, disabled while the music is off in the Settings). The whole pill is hidden without tracks. The name of a new track fades in for 5 s and comes back on hover. It fills the free space of the bar, so only the buttons add to its minimum width.
- **`MusicMiniPlayer`** (main menu, bottom right): `EqualizerBars`, name, previous / play / next. Play is disabled while the music is off in Settings. The bars are an indicator and do not analyze the sound.

### Procedural Buzzer Audio (`scripts/components/piezo_tone_player.gd`)

- `PiezoTonePlayer` builds an `AudioStreamWAV` in memory (no audio asset): a sine at `frequency_hz` (2 kHz), played at `-18 dB` times the user's volume, with a 20 ms attack before the loop region and guard samples so the loop seam is continuous.
- A looped buffer is used instead of `AudioStreamGenerator`, which crackles when a frame is late.
- `set_frequency_hz()` changes the pitch of `tone()` through `pitch_scale`, relative to the frequency of the buffer. The buffer is neither rebuilt nor restarted, so the wave stays continuous. Below the buffer's own frequency a new sound starts at the loop region, because the attack would be stretched as well; `AudioServer` still fades it in.
- `set_held()` keeps a buzzer silent while the Enclosure Studio is open, also when the sound settings change meanwhile.
- `ComponentInstance.is_buzzer_active()` reports the electrical state even when no audio plays (headless).

### OLED Display (`scripts/components/oled_screen.gd`)

- `OledScreen` is a `21.74 × 10.87 mm` `PlaneMesh` with `FACE_Y` orientation (normals `+Y`, text reads left to right along `+X` with its top toward `-Z`), fed by its own `128 × 64` `SubViewport` through an unshaded `ViewportTexture`.
- Four lines are drawn as equal 16 px rows (font size 11); up to three lines keep the telemetry layout with title and divider. Text wider than the panel is cut off on the right.
- **Firmware lines:** a powered OLED whose SDA and SCL reach a programmed board shows the 4 lines of its sketch, once the sketch has called any `oled` function. `oled.clear()` alone gives a blank, lit panel. Without that, or while a sketch drives SDA or SCL as an output, it shows telemetry.
- **Pixel graphics:** `set_content(lines, frame)` copies the picture to an `ImageTexture` with nearest-neighbor filtering and shows it in the `Pixels` rect with the text above it; `get_frame()` returns it. The panel is dimmer with a picture (`PANEL_GRAPHICS_BRIGHTNESS`), because large lit areas would otherwise glow over their dark details. The `SubViewport` renders (`UPDATE_ONCE`) only when the text or the picture changes.
- Telemetry lines: `MicroLab 3D`, `VCC: x.xV`, and `SDA/SCL: CONNECTED` or `I2C: IDLE`. Read them with `ComponentInstance.is_oled_powered()` and `get_oled_display_lines()`.
- Placement ghosts get neither a `SubViewport` nor an audio player.

### Multimeter (`scripts/simulation/multimeter.gd`)

- `Multimeter` (`Node3D`) holds the mode, both probe positions and the last reading, and emits `reading_changed` for the HUD. `Workshop` calls `refresh()` after every netlist, simulation or wiper change and `update_probe_positions()` while parts move.
- **Voltage** is `V(red) − V(black)`, on any two nodes of one circuit, whether it is grounded or not. It reads `---` when the simulation is off, a pin floats, a short circuit has cut the supply, or the probes are on two separate circuits.
- **Resistance / Continuity** call `CircuitSimulator.measure_resistance_ohm()`: the supernodes are built as in a simulation, 1 V is applied between the probes, and the resulting current gives the equivalent resistance. Supplies, diodes, LEDs and capacitors count as open; buttons conduct only while latched.
- On/off is separate from `WorkbenchInteraction.Tool`, and its input is handled before the simulation edit lock. Probes have no physics bodies, so they never block Layer `3` picking.

### Oscilloscope (`scripts/simulation/oscilloscope.gd`)

`Workshop` owns one `Oscilloscope` (`Node3D`): settings, samples, triggers and five `OscilloscopeProbe`s (`CH1`–`CH4` and `REF`). Like the multimeter it is an instrument, not a component. `OscilloscopePanel` and `OscilloscopeScreen` only show it.

- **Three separate states:** the window is open (`is_open()`), the scope is the tool in use (`WorkbenchInteraction.is_oscilloscope_active()`), and a probe waits for a pin (`get_target()`, `is_clipping_probe()`). A click goes to the scope only in the last case. Once all probes are clipped, the bench works as with Select. So the window can stay open next to every other tool, and next to the multimeter.
- **Clipping:** any pin that `Multimeter.is_probeable()` accepts, found by `raycast_pin_ray()`, so perfboard pads work on both sides. A probe that is clipped elsewhere forgets its samples; with REF all channels do.
- **Voltage** is `V(CHx) − V(REF)`. Without REF it counts from the 0 V of the circuit that the pin belongs to (`REF: Auto GND`). Between two separate circuits there is no voltage: the sample is `NAN` and leaves a gap in the line.
- **Samples:** `CircuitSimulator.set_step_listener()` calls the scope with `(first_step, steps)` after every solve, and also where the solve was skipped because the circuit has settled. The scope writes one sample per simulated millisecond. The listener is only set while the window is open and a channel is clipped; without it the simulator works as before.
- **`ScopeBuffer`** holds 16,384 samples of all four channels in `PackedFloat64Array`s that never grow. 1 s/div shows 10 s, that is 10,000 samples, and a trigger in the middle of the screen needs some more before it.
- **Simulation start and stop** empty the buffer. Probes and settings stay. During a short circuit simulated time stands still, so nothing is recorded.
- **Trigger:** a crossing of the level, with 2 mV of hysteresis, interpolated between two samples and drawn in the middle of the screen. A picture is complete when its second half has been recorded.
  - `auto` shows the last complete picture, and runs freely after 1.25 screens without a new one. `normal` keeps the last picture for as long as it takes, in a copy, so the ring can go on. `single` stops after its first picture; **Run** arms it again.
  - The level is always the voltage against REF, also with AC coupling.
- **`get_view()`** is the picture on the screen: start, trigger time, samples and measurements. It is computed once per change. **AC** subtracts the average of what is visible, in the line and in Vmin, Vmax and Vavg.
- **Auto** looks at the last screen, at least 2 s. It picks the V/div and offset so that each channel has its half of the screen, and puts the trigger level in the middle of the source.
- **Drawing:** a line with up to 1,500 points is drawn with all of them, so edges are vertical. Longer ones keep at most four points per column of pixels (first, lowest, highest, last), so a spike of one sample stays visible at 1 s/div. `ScopeColumns` keeps the finished columns while the screen scrolls and only looks at new samples. The screen is redrawn up to 40 times per second, the numbers up to 8 times, less often on slow spans.
- **Colors:** CH1 amber, CH2 teal, CH3 magenta, CH4 lime, REF black. They differ in lightness too. The sleeves of the probes, the traces and the window use a shade of the same hue each.

**Pulses faster than 1 ms.** The solver still works with averages in steps of 1 ms, and nothing here changes what parts or sketches see. What a pin does between two steps is worked out only when somebody looks:

- **`SignalState`** (`CircuitSimulator.get_signal_state()`) is what all sources do from one moment on: volts, duty, period, start of the period, contacts of relays. The buffer has a reference for each sample; the same object is used until something changes. The period comes from the sketch: `analogWrite()` with `pwm_hz` / `pwm_hz_by_pin` of the board, `tone()` with its frequency, a servo with 50 Hz.
- **`ScopeTracer.get_plan()`** decides per line and state. `HOLD` and `RAMP` join samples. `EDGES`: no capacitor near the pin, so the line jumps with the sources and only the levels are solved. `WAVE`: a capacitor is involved, so the period is traced.
- **`ScopeNetwork`** traces with a solver of its own: pins fully HIGH or LOW, steps that begin short and grow, second order (SDIRK). For the first 24 ms or so after each change it follows the real course from period to period (`Transient`), then it adds the ripple of the steady period to the recorded average. Several pulse trains with different periods are superposed. At most `MAX_NEW_PERIODS` are worked out per picture; the next one goes on.
- **Limits:** a pulse train is drawn as such while its period is at least 0.15 divisions wide, so 490 Hz up to 10 ms/div and 1 kHz up to 5 ms/div. Slower time/divs show the average, and then there is no frequency.
- **HC-SR04:** `hcsr04.readCm()` still returns at once, in 0 ms of simulated time. `McuRuntime` only notes the reading; `CircuitSimulator.add_distance_read()` turns it into two `SignalState.Pulse`s, 10 µs on TRIG and `distance × 58 µs` on ECHO, which the solver, the multimeter and sketches never see. While one ECHO lasts, another reading draws nothing.
- **Servo:** `servo.write(pin, angle)` draws 1.0–2.0 ms at 50 Hz, `writeMicroseconds()` and an explicit `attach(min, max)` their exact width. The average on the multimeter still follows the 544–2400 µs of the Arduino library, so at the ends of the range the two instruments differ by about 0.1 V.

**Measuring**

- **`ScopeMeter`:** Vmin, Vmax, Vpp, Vavg, frequency, period and duty of the selected channel, from the crossings of the middle between Vmin and Vmax, with hysteresis. `Vavg` covers whole periods if there are any, otherwise the whole screen. A line without a period shows `--`.
- **Cursors:** `T1` / `T2` and `V1` / `V2` can be dragged or set (`set_cursor_sec()`, `set_cursor_v()`, `set_cursor_div()`). `get_cursor_values()` has ΔT, 1/ΔT and ΔV. The voltage cursors use the scale of the selected channel. They stay where they are on the screen, in divisions.
- **Math:** `CH1 − CH2` as a fifth line (`Oscilloscope.MATH`) with its own Vmin, Vmax and Vavg, at the scale of CH1.
- **Readouts** of cursors and math have rows below the grid, and the window grows by them.

**Bus decoders (`LiveBusDecoder`).** `ScopeBusDecoder` defines the decoder interface (`get_protocol()`, `get_channel_bindings()`, `get_annotations(start_sec, end_sec)` returning `ScopeBusAnnotation`s). `Oscilloscope` owns one `LiveBusDecoder` wired to `BusManager` events (`set_bus_decoder_protocol()`, `set_bus_decoder_channel()`, `set_bus_decoder_baud()`, `get_bus_decoder_state()`). Probes match by electrical net root, so clipping anywhere on a bus wire decodes live `I2C` (`S`, `0x3C W ACK`, `0xAF`, `P`), `SPI` (`TX:0x55 / RX:0x00`), and `UART` (`'H' 0x48`) frames aligned with synthesized absolute `SignalState.Pulse` waveforms. In `OscilloscopePanel`, a compact `Bus` toggle in the header expands/collapses a slim `BusDecoderBar` (`Off` / `I2C` / `SPI` / `UART` + channel/baud selectors) that starts collapsed (`576 × 348 px`) and never overlaps neighboring HUD panels at `1600×900` or `1920×1080`, never marks the project dirty, and never triggers autosave or example copies.

**Saving.** Probes and settings go into the optional `oscilloscope` block, see section 7. Using the scope is not a change of the project: it never marks it as changed, never touches the timer of the autosave, and never copies an example. The block is written along with every real save. `Workshop.flush_autosave()` and loading another project save once more if only the scope differs from the file, for projects of the user only. A deleted part loses its probes at once, before the autosave can run, and `ProjectSerializer` leaves out every probe whose `instance_id` is not in the file.

**Cost.** With four channels, REF, math and cursors on a breadboard, a perfboard and an Uno with PWM and an RC filter, the scope adds 0.5–0.8 ms per frame at full clock. `test_oscilloscope_and_psu` keeps the whole frame of such a bench below 8 ms. A closed scope costs nothing.

### Board Power: USB and VIN

Every MCU board has **USB Power** in the Inspector (`McuBoardBehavior.is_usb_powered`, on by default, also usable while simulating). A board without power has no rails, drives no pin and runs no sketch.

- **Solve order (`_solve_topology()`):** boards without USB power start switched off. A round gathers the sources (`_gather_sources()`), solves the network (`CircuitNetwork.solve_period()`), and `_start_supplied_boards()` switches on every board whose `external_power` pin is between `min_v` and `max_v` above one of its GND pins in the same circuit. `INPUT_TOLERANCE_V` (0.02 V) allows for the sag of a loaded battery. If any board started, the next round solves again with its rails and pins. All rounds are in one `evaluate()`, so nothing lags a tick, and each round starts at least one board, so it ends.
- **VIN is an input:** it is typed `analog` and never a source. 9 V on it is no conflict; `9V ↔ GND` through it still is a short.
- **Sketches:** `McuSimulation` asks `is_board_powered()` after each solve. A board that lost power is halted and its runtime is reset; when power returns, `setup()` runs again. While a short circuit lasts, nothing is started or halted.
- **Boards with VIN:** `arduino_nano` and `arduino_uno`, 6–12 V. The USB-B port and the barrel jack of the Uno are only drawn; its supply is `USB Power` or `VIN`.
- **Batteries in a row:** 4 to 8 `battery_aa_1v5`, or `battery_9v` with one of them (10.5 V), start a Nano or Uno.
- **Limits:** a board draws no current, so VIN also works behind a large resistor. The supply needs a wire to a GND pin of the board. `USB Power` off on a board without `external_power` keeps it off, even with 5 V on its `5V` pin.

### Buttons, Jumpers and LEDs on Boards

- **Picking:** `get_onboard_controls()` returns boxes in mm in the part's own space. `ComponentInstance.pick_onboard_control()` tests the mouse ray against them; there are no colliders. `WorkbenchInteraction.raycast_onboard_control_ray()` lets nearer pins, parts and, while editing, wires win. The click is consumed, and the hint names the control. A control with `is_toggle` flips a value of the part, any other is a button that only works while simulating. With `is_trigger` a click also selects the part and sets that live input to `1.0` (the lens of the motion sensor).
- **Boxes of boards with a `.glb`:** `McuBoardBehavior.MODEL_BUTTONS_MM`, measured on the model. Their caps do not move. On drawn boards `add_button()` adds the cap and its box.
- **RESET (all 6 boards):** `McuSimulation.reset_board()` restarts the sketch of that board when the button goes down: variables, pins, interrupts, serial input and clock start over, and `[RST]` appears on the serial monitor. Without power or during a short circuit nothing happens.
- **BOOT (ESP32 boards):** joins `GPIO0` (`GPIO9` on the ESP32-C3) with GND through `get_live_pin_groups()` while the mouse button is down. Letting go anywhere, Stop, a menu, or a window that loses the focus releases it. A sketch that drives this pin HIGH then makes a short circuit.
- **BOOT0 / BOOT1 (Blue Pill):** `boot0` and `boot1` are values with Undo, an Inspector switch and a place in project files. The board reads them only when it gets power or is reset. With BOOT0 on 1 it stays in its bootloader: `get_boot_message()` goes to the serial monitor and the sketch does not run until BOOT0 is 0 and RESET is pressed.
- **LEDs:** `make_led()` and `get_led_level()`. `L` of the Nano and the Uno and the RGB LED of the ESP32-S3 follow the level or PWM duty of `D13` / `GPIO48`; the RGB LED only shows white, because the serial color protocol of a real one is not simulated. `PC13` of the Blue Pill lights while the pin is LOW and stays dark while nothing drives it.

### Capacitors and Diode

- **Capacitors:** `CapacitorBehavior` holds the value in farads (`capacitance_f`), with a range and presets per kind. The Inspector takes a number with pF, nF or µF. `CommandHistory.is_same_number()` compares relatively, because `is_equal_approx()` finds all values in farads equal. While simulating, **Voltage (V_c)** shows what is stored.
- **Diode:** `DiodeBehavior` has the legs of a resistor (`AxialLeads`, 10.16 mm) and its band on the side of `CATHODE`.
- **All their pins are `analog`,** also `POS` and `NEG`: with `power` or `gnd`, `CircuitGraph` would report a decoupling capacitor as a short circuit.
- `v_reverse_max_v` is only shown. The other limits are real, see "Heat and Burnout".

### Resistor Values and the Toggle Switch

- **Resistors:** `ResistorBehavior` takes 1 Ω to 10 MΩ for both parts; the JSON value is the default. `get_band_colors()` gives the 4-band EIA code (two digits, multiplier, 5 % gold), rounded to two digits as on a real part. The 220 Ω part has the beige body of a carbon film resistor, the 10 kΩ part the blue one of a metal film resistor; the bands follow the value, the body does not.
- **Toggle switch:** `ToggleSwitchBehavior` joins pins `1` and `2` through `get_joined_pin_groups()` while ON, so `CircuitGraph`, the solver and the multimeter agree, also without a simulation. `Workshop` rebuilds the graph after each flip. Stop does not reset it.

### Color of New Wires

`WireManager.set_default_color()` takes one of `WireData.SWATCH_COLORS` from the popover of the Wire tile, or `null` for the colors of the pins. It applies to wires drawn by hand, from the next one on, and is not saved.

### Wire Bends

`WireData.bends_mm` holds up to 16 points in mm, in the same coordinates as `pos_mm`: over the bench, from the ESD mat to 200 mm above it. `WireInstance.compute_path_mm()` leaves both pins upward and joins the points with straight runs and 3 mm corners; without bends it is the arch it always was. The Inspector adds, edits and removes bends, and a selected wire shows a dot on each. Bends stay in place when a part moves, and nothing checks whether the wire passes through a part. They are edited as numbers; dragging them in 3D is not possible.

## 7. Project Save JSON Schema (`user://projects/<name>.microlab.json`)

Workbench projects are saved and loaded by `ProjectSerializer` (`scripts/core/project_serializer.gd`) in `user://projects/<name>.microlab.json`. All spatial coordinates are strictly in **millimeters (mm)** and Y rotations in degrees (`rot_y_deg`):

```json
{
  "schema_version": 1,
  "project_name": "esp32_oled_demo",
  "saved_at": "2026-12-16T14:20:00",
  "components": [
    {
      "instance_id": "esp32_s3_devkitc_1",
      "component_id": "esp32_s3_devkitc",
      "pos_mm": [-110.0, 753.0, 40.0],
      "rot_y_deg": 90.0,
      "firmware_code": "void setup() {\n  pinMode(LED_BUILTIN, OUTPUT);\n}\n\nvoid loop() {}\n"
    },
    {
      "instance_id": "potentiometer_10k_3",
      "component_id": "potentiometer_10k",
      "pos_mm": [20.0, 753.0, 40.0],
      "rot_y_deg": 0.0,
      "wiper_position": 0.73
    },
    {
      "instance_id": "perfboard_50x70_4",
      "component_id": "perfboard_50x70",
      "pos_mm": [100.0, 753.0, 0.0],
      "rot_y_deg": 0.0,
      "solder_pads": ["A1", "A2", "C4"],
      "solder_bridges": [["A1", "A2"]]
    },
    {
      "instance_id": "sensor_ds18b20_5",
      "component_id": "sensor_ds18b20",
      "pos_mm": [-40.0, 753.0, -80.0],
      "rot_y_deg": 0.0,
      "temperature_c": 36.6
    },
    {
      "instance_id": "sensor_hcsr04_6",
      "component_id": "sensor_hcsr04",
      "pos_mm": [40.0, 753.0, -80.0],
      "rot_y_deg": 0.0,
      "distance_cm": 123.4
    },
    {
      "instance_id": "arduino_nano_7",
      "component_id": "arduino_nano",
      "pos_mm": [-160.0, 753.0, 120.0],
      "rot_y_deg": 0.0,
      "usb_powered": false
    },
    {
      "instance_id": "switch_toggle_8",
      "component_id": "switch_toggle",
      "pos_mm": [-160.0, 753.0, 160.0],
      "rot_y_deg": 0.0,
      "switch_on": true
    },
    {
      "instance_id": "resistor_220_9",
      "component_id": "resistor_220",
      "pos_mm": [96.19, 754.6, -8.89],
      "rot_y_deg": 0.0,
      "resistance_ohm": 330.0,
      "mount": { "host_id": "perfboard_50x70_4", "holes": { "LEAD_A": "C5", "LEAD_B": "G5" } }
    }
  ],
  "wires": [
    {
      "from_instance_id": "esp32_s3_devkitc_1",
      "from_pin_id": "3V3",
      "to_instance_id": "oled_ssd1306_096_2",
      "to_pin_id": "VCC",
      "color": "#f07824",
      "bends_mm": [[-60.0, 790.0, 20.0]]
    }
  ]
}
```

- **Optional `wiper_position`:** written only for potentiometers (`0.0`–`1.0`, saved to 4 decimals, clamped on load). It is document state: it is also kept by duplicate, delete + undo and stopping the simulation. Latched buttons and multimeter probes are not saved. Saves without it use the component's `default_position`; a non-numeric value is rejected. `schema_version` stays `1`.
- **Optional `temperature_c`:** written only for the DS18B20, in °C. Document state like `wiper_position`; saves without it use `default_temp_c`. A value that is not a number, lies outside the part's range, or belongs to another part rejects the file. The bench stays as it was then. `schema_version` stays `1`.
- **Optional `light_level`:** written only for the photoresistor, `0.0`–`1.0` with 4 decimals, and only when it differs from `default_light`. Same rules as `temperature_c`. The joystick and the motion sensor save nothing.
- **Optional `distance_cm`:** written only for the HC-SR04, in cm, with the same rules as `temperature_c`; saves without it use `default_distance_cm`.
- **Optional `solder_pads` / `solder_bridges`:** written only for perfboards, and each only when not empty. A bridge joins two neighboring pads and solders both, even if `solder_pads` omits them. Unknown pads, pads that are not neighbors and solder on another part are rejected. Saves without these fields load as bare boards. The flipped view is not saved: `pos_mm` and `rot_y_deg` are always the resting pose. `schema_version` stays `1`.
- **Optional `mount`:** written only for mounted parts: `{ "host_id": "perfboard_50x70_4", "holes": { "LEAD_A": "C5", "LEAD_B": "G5" } }`. `pos_mm` and `rot_y_deg` are the resting pose, also when the board was flipped. On load the holes decide the pose, and a part may come before its board. An unknown board or hole, a hole used twice, or holes that do not match the part reject the file. A header board saved when it had fewer pins gets the holes of its new pins when it loads (`PinMounting.complete_entries()`); where such a hole is taken, that pin has none. Parts without the field load as free parts. `schema_version` stays `1`.
- **Optional `panel_mount`:** written only for parts on the lid or a wall: `{ "face": "top", "u_mm": -6.0, "v_mm": 1.0, "rot_deg": 0 }`, see *Parts on the Lid and Walls*. It is a view of the part: `pos_mm` and `rot_y_deg` are always the pose on the bench, so there is no second pose in the file. A wrong value, or one on a part with `mount`, is ignored. `schema_version` stays `1`.
- **Optional `firmware_code`:** the sketch of an MCU board as one String, written only when not empty. A value that is not a String, or code on a part that is not an MCU board, rejects the file. Saves without it load with empty sketches. `schema_version` stays `1`.
- **Optional `firmware_tabs`:** the extra tabs of a sketch, `[{ "name": "helper.h", "code": "..." }]`, written only when there are any. A wrong type, a name that `SketchTabs` refuses or that is there twice, or tabs on a part that is not an MCU board reject the file. Saves without it have the main tab only. `schema_version` stays `1`.
- **Optional `usb_powered`:** written only as `false`, for MCU boards. Without it a board is on USB.
- **Optional `eeprom`:** what a sketch has stored, `{ "0": 42, "20": 254 }`: addresses as text, in their order, with values from 0 to 255. Written only when not empty, and without bytes that are 255. An address that the board does not have, a wrong value, or the field on another part rejects the file. `schema_version` stays `1`.
- **Optional `resistance_ohm`:** 1 to 10,000,000, for resistors whose value differs from their JSON default. Without it each part has its own default (220 Ω or 10 kΩ).
- **Optional `capacitance_f`:** in farads, for capacitors whose value differs from their JSON default. A value outside the range of the part, or the field on another part, rejects the file. The charge is not saved. `schema_version` stays `1`.
- **Optional `switch_on`:** written only as `true`, for the toggle switch.
- **Optional `psu_voltage_v`, `psu_current_limit_a`, `psu_output_enabled`:** always written for the bench power supply. Numbers outside their range are limited, a missing field gets its default (5 V, 0.5 A, `true`). A wrong type, or a field on another part, rejects the file. `schema_version` stays `1`.
- **Optional `boot0` / `boot1`:** written only as `1`, for the Blue Pill. Without them a jumper is on 0. Another value, or the field on another part, rejects the file.
- **Optional `bends_mm` (wires):** `[[x, y, z], …]`, at most 16, only when not empty. Points outside the allowed space are moved to its edge. For these four fields a wrong type, or a field on another kind of part, rejects the file. `schema_version` stays `1`.
- **Optional `enclosure` (project):** `{ "params": { …EnclosureParams, NEW_KEYS only when they are not the default… }, "preview_mode": "off" | "translucent" | "base_only" | "exploded" | "solid", "color_preset": "deep_slate", "board_seated": true, "enclosure_mode": "parametric" | "studio", "studio": { …StudioDocument… } }`, written only when something differs from the defaults. It is the one field that never rejects a file: anything missing or wrong gets its default. `enclosure_mode` and `studio` are only there once the user has built something in the Enclosure Studio; without shapes the mode is always `parametric`. Keys in `hidden_cutout_keys` of parts that no longer exist are not written. Loading a project and `clear_workbench()` reset the box first. `schema_version` stays `1`.
- **Optional `oscilloscope` (project):** written only while a probe is on a part: `{ "probes": { "CH1": { "instance_id": "arduino_uno_1", "pin_id": "D9" }, … "REF" }, "channels": { "CH1": { "enabled": true, "volts_per_div": 2.0, "offset_div": 0.0, "coupling": "DC" }, … }, "time_per_div_sec": 0.0005, "math": false, "trigger": { "source": "CH1", "edge": "rising", "level_v": 1.65, "mode": "auto" } }`. Like `enclosure` it never rejects a file: a probe on a missing part or pin and any wrong value are left out. Without it, loading takes all probes off. Cursors, and whether the window is open, are not saved. `schema_version` stays `1`.
- **Scene Handoff (`MainMenu` → `Workshop`):** `OpenProjectPanel` in `MainMenu` lists valid `.microlab.json` files from `user://projects/` and the examples, queues the chosen path via `ProjectSerializer.request_open_project(path)`, and switches to `scenes/workshop/workshop.tscn` behind a `LoadingVignette`. **Continue** and the quick cards of the menu go the same way (`MainMenu.open_project_path()`). `Workshop._ready()` consumes the pending path via `ProjectSerializer.consume_pending_project_path()`, restores all components (preserving exact `instance_id`, `pos_mm`, and `rot_y_deg`) and wires (preserving endpoints and custom `color`), recomputes `CircuitGraph`, and displays a confirmation toast.

### Autosave (`scripts/core/autosave_manager.gd`)

**New Workshop** asks for a name first (`NewProjectDialog`, prefilled with the first free `Project_<n>`), and `ProjectSerializer.create_project()` writes the empty file before the workshop opens. From then on the project saves itself.

- **Bound or not.** `Workshop.open_project(path)` loads a project and binds it to the `AutosaveManager`; the menu uses it. Starting `workshop.tscn` directly or calling `load_project()` leaves the workshop unbound: nothing is written by itself, and Save asks for a name. Tests that do not ask for autosave therefore never write a file.
- **When.** Each entry in `CommandHistory` and each change of a sketch calls `mark_dirty()`, which starts the 2 s timer again. A new kind of edit that has no Undo entry has to call it too. `is_busy_fn` holds saving back while a mouse button is down, a part is moved, or a handle is dragged; it is then saved shortly after.
- **`autosave_state_changed(state)`:** `idle`, `dirty`, `saving`, `saved`, `error`. The HUD shows it in the middle pill: a `StateBadge` with a shape of its own for each state, which bounces once after saving. After an error it is tried again every 10 s, with one toast.
- **Leaving:** **Main Menu** and `NOTIFICATION_WM_CLOSE_REQUEST` cancel an unfinished drag, store typed text, and save at once. When that fails, the first click on **Main Menu** stays in the workshop and says so; the second one leaves.
- **Safe writing:** `save_project_file()` writes `<file>.tmp` and then renames it, so a crash never leaves half a project.
- **Examples**, and every other project below `res://` such as the test fixtures, are bound to their file and only read (`ProjectSerializer.is_example_path()`). The first edit makes `user://projects/<project_name>_copy.microlab.json` (`_copy_2`, … when taken), binds that one and shows a toast. Looking around, simulating and the camera make no copy.
- **Save As…** writes under another name and goes on there. It refuses the name of another project that exists.
- **`Settings.last_opened_project`** (`settings.cfg`, section `project`) is the last own project, never an example. `get_last_opened_project()` returns `""` when the file is gone.
- **Pictures:** `<name>.thumb.png`, 320 × 180, made after a save by `ProjectThumbnail`. It is a second viewport in the same 3D world with the current camera, so there is no UI in it, and handles are left out by visual layer 20 (`StudioGizmo.VISUAL_LAYER`; a visual layer, not a collision layer). There are none in headless runs. `delete_project_file()` deletes the picture too; the gallery calls it after asking. A project may have none: `get_thumbnail_path()` only returns where it would be.

### Built-in Example Projects (`res://data/examples/`)

| File | Parts | Shows |
|---|---|---|
| `01_esp32_c3_robot_eyes` | ESP32-C3 SuperMini, OLED | animated eyes with the `oled` drawing calls |
| `02_pwm_dimmer` | ESP32-WROOM-32, potentiometer, 220 Ω, red LED | the Potentiometer Dimmer preset |
| `03_perfboard_soldered_led` | 5 V supply, perfboard, button, 220 Ω, red LED | soldered pads and buses; press the button to light the LED |
| `04_esp32_c3_sensor_station` | ESP32-C3 SuperMini, DS18B20, HC-SR04, SG90, 1 kΩ, 2 kΩ | both sensors on the serial monitor, the servo as a distance gauge |
| `05_arduino_nano_9v_breadboard` | Arduino Nano, breadboard, 9 V battery, toggle switch, 330 Ω, red LED | parts plugged in across the trench, power from the battery through the switch into `VIN` with USB Power off, bent wires; the LED on `D9` breathes |
| `06_arduino_nano_soldered_perfboard` | Arduino Nano, perfboard, 9 V battery, toggle switch, 470 Ω, red LED | the same supply with every leg soldered and buses on the back (`F` flips the board); the LED on `D13` beats like a heart |
| `07_uno_radar_oled` | Arduino Uno, breadboard, OLED, SG90, HC-SR04, buzzer | `Servo.h` and `Adafruit_SSD1306.h`: the servo sweeps, the display shows a radar, and the buzzer beeps under 20 cm. Move the Distance slider of the HC-SR04 |
| `08_uno_serial_interrupt_synth` | Arduino Uno, breadboard, button, buzzer | songs as arrays in the tab `notes.h`, a pause button on an interrupt (`D2`), and the serial commands `p`, `s`, `t`, `n` and `?` |
| `09_perfboard_oled_enclosure_gadget` | ESP32-C3 SuperMini, perfboard, OLED, button, 220 Ω, red LED, toggle switch | a focus timer in its closed, rounded box with the display and controls on the lid: the button (`GPIO0`) pauses it, the switch turns the LED (`GPIO3`) off, and the three `.stl` files can be exported at once |
| `10_studio_robo_head_hcsr04` | ESP32-C3 SuperMini, perfboard, HC-SR04, OLED, button, 220 Ω, red LED, 1 kΩ, 2 kΩ | a robot head from the Enclosure Studio: the mouth on the display smiles wider the closer something is, the LED blinks faster, and the button switches to the distance as a number. Move the Distance slider of the HC-SR04 |
| `11_mini_console_joystick_oled` | ESP32-C3 SuperMini, perfboard, OLED, KY-023 joystick, buzzer | a handheld console in its closed box with the display and the stick on the lid. *Star Collector*: fly to the stars, keep away from the meteors, press the stick to start over. Select the joystick and use its pad in the Inspector |
| `12_smart_fan_thermostat` | Uno R3, breadboard, DS18B20, DC motor, IRLZ44N, 1N4007, 5 V supply, 2 × 220 Ω, 10 kΩ, red LED | a fan with PWM on `D9`: off below 26 °C, then from 25 % to full speed at 45 °C. Move the Temperature slider of the DS18B20 |
| `13_night_motion_alarm` | Uno R3, breadboard, photoresistor, HC-SR501, relay, 2N2222, 1N4007, buzzer, red LED, 220 Ω, 1 kΩ, 10 kΩ | a siren and a lamp on a relay, only when it is dark and something moves. Move the Light Level slider and click the lens of the motion sensor |
| `14_ws2812b_7seg_indicator` | Uno R3, breadboard, WS2812B strip, 7-segment display, 7 × 220 Ω, button | six light effects, from a rainbow to ocean waves. The button goes to the next one, and the digit shows its number |

- They are ordinary schema version 1 projects, made by saving them from the workshop. To change one, open it, save it under a name, and copy the file from `user://projects/` over the old one.
- 04 and 10 power their HC-SR04 from the `5V` pin of the ESP32-C3. `ECHO` sends 5 V, so it reaches the pin through a divider of two resistors: 1 kΩ in line and 2 kΩ to `GND`, which leaves 3.33 V. In 10 both are soldered to the perfboard (`A4`–`E4` and `B12`–`B16`, with solder buses down column B) and stay inside of the head. All 14 examples run without any warning; `test_mna_solver_and_thermals` runs each of them for 2 s and more, with every button and switch both ways, and `test_gadgets_and_examples` looks at the warnings after every frame.
- In 07 and 08 the small parts are plugged into the breadboard, because a connector on the legs of a free buzzer or button goes into its body. `test_mcu_cpp_and_libraries` checks that no wire or connector of these two runs through a part or another wire.
- 09 has only the ESP32-C3 and the resistor on its perfboard. The display, button, switch and LED are fixed to the lid (`panel_mount`), and 10 wires go from them to soldered buses; one more joins the `GND` pin of the board. The USB end of the ESP32-C3 reaches over the pads (`optional_pins`), so its port is 5 mm behind the inside of the wall and there is no warning. The display is on `GPIO9` and `GPIO7`, because `GPIO8` is the LED on the board. The box is 58.8 × 42.28 × 78.8 mm with 6 mm fillets and a vent in the back. Only 09, 10 and 11 have an `enclosure`; the others open without a box.
- 10 is the only example with `enclosure_mode: "studio"`: 21 shapes in the base and 6 in the lid, all six kinds, solids and holes. The HC-SR04 and the OLED are fixed to the `left` face, which points to the front of the bench because the perfboard is turned by 90°. Base 76.8 × 94.5 × 104.6 mm with ears and antennas, lid 63.4 × 5.4 × 77.4 mm, flat on the outside so that it is printed without supports. The eye rings, the jaw and the brow leave the openings free, which `test_enclosure_studio` checks with rays from 40 mm outside. The display is on `GPIO7` and `GPIO9`, as in 09.
- 11 is built like 09, with the ESP32-C3 in the same holes and its port 5.01 mm behind the wall. The display and the stick are 33 mm apart on the lid, and `expand_top_mm` 24 leaves room for the plugs below the joystick. The box is 58.8 × 46.9 × 78.8 mm with 6 mm fillets and a vent in the back. The buzzer is on the perfboard.
- In 12 the motor has a supply of its own, and one GND wire joins it with the board. 220 Ω are in line with the gate and 10 kΩ pull it to GND, so the fan is off during a reset. In 13 the coil is switched by a 2N2222 with 1 kΩ at its base. Both coils have a 1N4007 across them.
- In 14 the display is in the rows D and H, which leaves holes on both sides for the resistors and plugs. The segments A to G are on `D6`, `D5`, `D7`, `D8`, `D10`, `D9` and `D11`, so that no wires cross.
- What a user can move while 11 to 14 run (stick, temperature, light, lens, button) makes no copy of the example.
- The older 09, with every part soldered flat and its port 10.1 mm deep, lives on as `tests/fixtures/flat_gadget.microlab.json`. The suites use it as a file from before v0.6.5.
- `tests/fixtures/saves/` holds projects as releases from v0.1 to v0.6.8 wrote them. They load and run as they are; the two with a 3.3 V HC-SR04 show the hint about it.
- `ProjectSerializer.list_example_projects()` returns them in the order of their file names. Read folders below `res://` with their `res://` path, not through `ProjectSettings.globalize_path()`: in an exported app they exist only inside the pack.
- `OpenProjectPanel` shows them in their own section (`ExampleList`) below the saved projects, each as a flat card with its badges (`EXAMPLE_BADGES`, by the number of the file). `get_project_count()`, `get_entries()` and `select_project_by_index()` are about saved projects only; examples have `get_example_count()`, `get_example_entries()` and `select_example_by_index()`. At most one entry of both lists is selected.
- Saving always goes to `user://projects/`, and `save_project()` refuses the examples folder.

## 8. Verification Workflow

Godot is not on `PATH`; use the full path. On a fresh clone, build the import/class cache first:

```powershell
$godot = "<path to Godot console exe>"
& $godot --headless --path . --import   # first run / after adding class_name
& $godot --headless --path . --quit     # mandatory zero-error check
& $godot --headless --path . --script res://tests/test_units.gd   # unit conversion and input actions
& $godot --headless --path . --script res://tests/test_components.gd   # component data and library, placing, selecting, moving, turning and deleting parts
& $godot --headless --path . --script res://tests/test_wiring_and_save.gd   # pins, 3D wires, netlist, shorts, saving and loading, open project dialog
& $godot --headless --path . --script res://tests/test_workbench_and_undo.gd   # grid snap, duplicate, Inspector transform, Undo / Redo, live DC simulation
& $godot --headless --path . --script res://tests/test_analog_and_multimeter.gd   # potentiometer, RGB LED, multimeter, buzzer, OLED, save round trip
& $godot --headless --path . --script res://tests/test_perfboard_soldering.gd   # perfboard pads, Flip Board, Solder tool, circuits through solder, save round trip
& $godot --headless --path . --script res://tests/test_mcu_runtime_and_ide.gd   # code editor, sketches in the circuit, serial monitor, error safety
& $godot --headless --path . --script res://tests/test_sensors_and_actuators.gd   # DS18B20, HC-SR04 and SG90, all boards and presets, breadboard and perfboard stations
& $godot --headless --path . --script res://tests/test_breadboard_and_oled.gd   # 830-point breadboard and its hole picker, OLED graphics, flat UI, menu sounds and music
& $godot --headless --path . --script res://tests/test_ui_and_release.gd   # main menu, built-in examples, files of the public release
& $godot --headless --path . --script res://tests/test_mounting_and_power.gd   # parts mounted on both boards, 9 V battery, Arduino Nano, toggle switch, wire bends, old projects
& $godot --headless --path . --script res://tests/test_hardware_controls.gd   # full headers, LED leads, on-board buttons, jumpers and LEDs
& $godot --headless --path . --script res://tests/test_dupont_and_headers.gd   # ESP32-WROOM-32 on both boards, headers that point down, seats of the wire connectors
& $godot --headless --path . --script res://tests/test_board_models.gd   # detailed part models: boards, power, OLED
& $godot --headless --path . --script res://tests/test_component_models.gd   # detailed part models: passives, sensors, actuators, perfboard
& $godot --headless --path . --script res://tests/test_glb_models.gd   # the seven .glb models: size, materials, silkscreen, burnout, credits
& $godot --headless --path . --script res://tests/test_mcu_cpp_and_libraries.gd   # C++ sketches, libraries, interrupts, tabs, Arduino Uno, and the speed of the sketches
& $godot --headless --path . --script res://tests/test_enclosure_generator.gd   # boxes, .stl files and example 09 in the app
& $godot --headless --path . --script res://tests/test_enclosure_panel_mount.gd   # seven parts on five faces, handles, face editor, Undo, files and .stl of example 09
& $godot --headless --path . --script res://tests/test_enclosure_studio.gd   # shapes, random solids, switching, handles, Undo, files, all examples, live example 10 and .stl files
& $godot --headless --path . --script res://tests/test_autosave_and_tactile_ui.gd   # menu, autosave and gallery end to end, built-in projects, Studio, HUD, vignettes, all examples
& $godot --headless --path . --script res://tests/test_board_specs_and_compat.gd   # specs of all parts, Flash and SRAM budgets, PWM pins, EEPROM.h, compatibility hints, their UI, all examples
& $godot --headless --path . --script res://tests/test_mna_solver_and_thermals.gd   # RC curves, batteries, semiconductors, relay, burnout, No common GND, speed, examples, old saves
& $godot --headless --path . --script res://tests/test_oscilloscope_and_psu.gd   # Tools menu, one lab bench with all instruments, CV and CC, examples, project files, frame cost
& $godot --headless --path . --script res://tests/test_gadgets_and_examples.gd   # 36 parts, console box and .stl files, new parts in circuits, 14 examples, old saves, frame cost, layout
& $godot --headless --path . --script res://tests/test_localization.gd   # English and Ukrainian texts of parts, examples and controls, catalog, fonts
& $godot --headless --path . --script res://tests/test_buses_and_displays.gd   # I2C, SPI and UART buses, live decoder, the five new displays, examples 15 and 16, frame cost
& $godot --headless --path . --script res://tests/test_input_and_sensors_pro.gd   # lazy InspectorPanel, rotary encoder, keypad, DHT22, MPU6050, Keypad/DHT/MPU6050 libraries, examples 17 and 18
& $godot --headless --path . --script res://tests/test_motor_drivers_and_steppers.gd   # clean launch, L298N, ULN2003, 28BYJ-48 stepper, Stepper.h, motorized enclosure examples 19 and 20
```

The list above is complete. A full verification runs every `tests/test_*.gd`. Each suite uses its own `user://` folder, so several can run at the same time; run `test_localization` serially and run `test_mcu_cpp_and_libraries`, `test_mna_solver_and_thermals`, `test_oscilloscope_and_psu`, `test_gadgets_and_examples`, `test_buses_and_displays`, `test_input_and_sensors_pro` and `test_motor_drivers_and_steppers` one at a time, because they measure time. Add `--verbose` to see leaked objects and resources too:

```powershell
Get-ChildItem tests\test_*.gd | ForEach-Object { & $godot --headless --path . --verbose --script "res://tests/$($_.Name)" }
```

A task is **done** only when: the zero-error check passes, tests pass, the code follows the conventions above, `CHANGELOG.md` is updated, and the work is committed.

## 9. Windows Export

- `export_presets.cfg` has one preset, **Windows Desktop** (`x86_64`, one file with the pack embedded, `exports/MicroLab3D.exe`). It needs the Windows export templates of the same Godot version (**Editor → Manage Export Templates**) and an existing `exports/` folder, which Git ignores.
- `include_filter` adds the files that are not Godot resources or are also read directly: `*.json` (parts and examples), `*.glb`, images, fonts, `*.ogg` and the font licenses (`*-OFL.txt`). `exclude_filter` keeps tests, documents and earlier exports out.
- `--export-pack "Windows Desktop" <file>.zip` works without templates. Use it to check what is exported, and start it with `--main-pack <file>.zip` from another folder.
- The export leaves out all `*.md` files. Put `CREDITS.md` and `LICENSE` next to the `.exe` when you give it to others: the license of the display font asks for its text to come with the program.

```powershell
& $godot --headless --path . --export-release "Windows Desktop" exports/MicroLab3D.exe
```
