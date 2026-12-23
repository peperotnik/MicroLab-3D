# MicroLab 3D — Architecture

> Living document. Update it whenever folder layout, conventions, or core systems change.

## 1. Tech Stack

| Item | Choice |
|---|---|
| Engine | Godot **4.8 stable** (`C:\Godot\Godot_v4.8-stable_win64_console.exe`) |
| Language | GDScript (static typing preferred) |
| Renderer | Forward+ (target GPU: NVIDIA RTX 4060 Laptop) |
| Platform | Windows (desktop) |
| VCS | Git (`C:\Program Files\Git\cmd\git.exe`) |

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
│   ├── architecture.md       # this file
│   ├── banner.svg            # README header image
│   └── .gdignore             # keeps Godot from importing docs/
├── scenes/                   # MINIMAL .tscn files (root node + script only)
│   ├── main/                 # main_menu.tscn
│   └── workshop/             # workshop.tscn
├── scripts/
│   ├── core/                 # engine-agnostic helpers & autoloads
│   │   ├── units.gd              # scale constants + conversion (class_name Units)
│   │   ├── command_history.gd    # Undo/Redo Command pattern, 100-action cap, coalescing (class_name CommandHistory)
│   │   ├── settings.gd           # autoload: user settings
│   │   ├── sound_effects.gd      # synthesized click, plug and solder sounds + user volume for all audio (class_name SoundEffects)
│   │   ├── ui_audio.gd           # autoload: menu button sounds
│   │   ├── music_player.gd       # autoload: ambient music playlist
│   │   └── project_serializer.gd # JSON save/load (.microlab.json) & scene handoff (class_name ProjectSerializer)
│   ├── components/           # component schema, registry, factory & runtime instances
│   │   ├── component_data.gd      # validated mm-scale component spec (class_name ComponentData)
│   │   ├── component_registry.gd  # JSON loader, validator & search/filter (class_name ComponentRegistry)
│   │   ├── component_instance.gd  # 3D runtime instance + outline/pin helpers (class_name ComponentInstance)
│   │   ├── component_factory.gd   # .glb/.gltf loader + procedural blockout fallback (class_name ComponentFactory)
│   │   ├── oled_screen.gd         # 128 x 64 SubViewport on a +Y quad (class_name OledScreen)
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
│   ├── simulation/           # live DC circuit simulation & multimeter, sketch runtime
│   │   ├── multimeter.gd     # V / Ω / continuity readings, probe state & beep (class_name Multimeter)
│   │   ├── multimeter_probe.gd # collider-free 3D test probe + lead (class_name MultimeterProbe)
│   │   ├── circuit_simulator.gd # power/GND/resistor/button DC solver & LED/pin state feedback + nodal DC solve (class_name CircuitSimulator)
│   │   ├── mcu_compiler.gd   # Arduino-subset sketch -> bytecode, line-numbered errors (class_name McuCompiler)
│   │   ├── mcu_pin_map.gd    # sketch pin names & numbers -> component pin IDs (class_name McuPinMap)
│   │   ├── mcu_runtime.gd    # non-blocking sketch execution on a virtual clock (class_name McuRuntime)
│   │   └── mcu_simulation.gd # runs all boards' sketches against CircuitSimulator, frame budget, serial stream (class_name McuSimulation)
│   ├── firmware/             # sketches for MCU boards
│   │   └── firmware_presets.gd # starter sketches filled in with each board's header pins (class_name FirmwarePresets)
│   ├── ui/                   # menu (+ backdrop), open project modal, settings panel, HUD (+ save modal/toast), component library, inspector panel, multimeter panel, code editor panel, controls reference, music widgets, theme builder (palette + fonts), icon factory (SVG toolbar icons)
│   ├── workshop/             # room / workbench / lighting builders, procedural PBR materials (class_name SurfaceTextures) & workshop root
│   └── camera/               # hybrid camera rig (Orbit + First-Person)
├── tests/                    # headless test scripts (extends SceneTree)
├── data/
│   ├── components/           # electronic component JSON definitions (all values in mm)
│   └── examples/             # built-in example projects (.microlab.json, read only)
└── assets/
    ├── icon.svg              # app icon (placeholder)
    ├── fonts/                # Inter (UI), JetBrains Mono (code) and their licenses
    ├── audio/                # music: *.ogg + optional tracks.json
    ├── video/                # menu background: menu_bg.ogv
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

### No Fake Features
- Every button must do something real. Future features are **disabled** and labelled “Coming Soon”.

### UI Theme, Icons & Fonts
- `ThemeBuilder` holds the palette (graphite, amber `ACCENT`, `DANGER` red for shorts and warnings); use its constants instead of new colors.
- `IconFactory` icons are SVG strings in plain `#FFFFFF` (never `currentColor`, which renders black); the tint comes from the theme's `icon_*_color`.
- Fonts: Inter for the UI and JetBrains Mono for code, serial log and meter readout, both variable fonts. `ThemeBuilder` takes the first `.ttf` / `.otf` in `assets/fonts/` per role (a name with `Mono`, `Code` or `Consol` is the monospace one), else system fonts. Italic files are skipped, and subfolders are not searched.
- **Shape:** corners use `ThemeBuilder.CORNER_RADIUS_PX` (1 px: square to the eye, but Godot then smooths the box, so 1 px borders survive window scaling), borders are 1 px. New boxes come from `ThemeBuilder` helpers, not from own `StyleBoxFlat` settings.
- **`TopBar`:** a full-width strip (`TopBarStrip`) with flat icon buttons: no box while idle, a flat hover, and an amber bar below the icon while active (`ThemeBuilder.apply_flat_button()`). Buttons have no text; the hotkey belongs in the tooltip. `VSeparator`s split the groups. Icons are solid silhouettes.
- **Docked panels** (`Components`, `Inspector`, `Code`, `Serial Monitor`): `ThemeBuilder.make_panel_frame()` without padding, and a 38 px header from `ThemeBuilder.add_panel_header()`. Below it, content is flat: parts are split by `make_hairline()` lines, not by nested boxes. Type sizes are the `PANEL_*_FONT_SIZE` constants (titles 14 px semibold, names 13, labels and values 12, metadata 11). Inspector blocks come from `InspectorPanel._add_section()`; numbers and pins use the monospace font.
- **List rows** (`make_row_box()`): no box while idle, a light tint on hover, and an amber left bar on a filled background while active. The bar on the left of a library row is its category color (`ComponentLibrary.CATEGORY_COLORS`).
- **Hints:** one line with two or three actions for the active tool (`WorkbenchInteraction._get_context_hint()`), written `Input Action · Input Action`. Everything else goes into tooltips or this file.
- The bottom 48 px strip under the side panels holds the circuit status bar and, next to it, the control hint and the **?** button.
- Buttons of menus and dialogs get their sounds from `SoundEffects.connect_buttons(root)`; call it again after adding buttons.

### Main Menu Backdrop (`scripts/ui/menu_backdrop.gd`)
- `MenuBackdrop` fills the window behind the menu text. It always draws a graphite board pattern (`Board`, one shader, no animation).
- **Video slot:** when `res://assets/video/menu_bg.ogv` (Ogg Theora) exists, it loops muted above the pattern. The picture covers the window without being stretched. The project ships with a clip; without the file there is no message.
- `Veil` lies above the video: a 9-sample blur of the screen texture's mipmaps, a dark tint that is stronger on the left under the text, and a vignette. It exists only together with a video.
- Like every sound, the video never starts when headless. `_exit_tree()` stops the player and releases the file.

### Surfaces & Glow
- Workshop surfaces get their material from `SurfaceTextures`. Draw textures on the calling thread (`FastNoiseLite.get_image()` → `ImageTexture`, fixed seed), never with `NoiseTexture2D`: its background thread can still run when a headless run quits.
- Only emissive parts may glow. `LightingBuilder` sets the exposure so that a white part under the task lamp stays below `GLOW_HDR_THRESHOLD`; after changing a light, the exposure or the threshold, compare a windowed screenshot with glow on and off. A new glowing part needs an emission above `GLOW_HDR_THRESHOLD / TONEMAP_EXPOSURE` (about 2.9), and clearly more if it is only a few pixels wide.
- DuPont sleeves on wire ends are visual only: no collider, and one mesh shared by all wires.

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
2. **Typing in the code editor** → closes the code editor and releases the focus.
3. **Placement, move, wire preview or solder bridge** → cancels it (a cancelled move restores position and rotation).
4. **First-Person with the mouse captured** → releases the mouse only.
5. **Pause overlay open** → closes it.
6. **Code editor open** → closes it.
7. **Multimeter active** → clears the probes; a second Esc leaves multimeter mode.
8. **Solder tool active** → returns to the Select tool.
9. **Otherwise** → opens the **pause overlay**: *Resume* / *Save Project* / *Settings* / *Controls* / *Main Menu*.

### Pause Overlay, Settings and Controls Reference (`WorkshopHUD`)
- The menu button of the `TopBar` opens the pause overlay (`pause_requested` → `Workshop.open_pause()`). Only **Main Menu** inside the overlay leaves the workshop.
- **Modal state:** `WorkshopHUD.is_modal_open()` is true for the pause overlay and the three windows above it. While it is, the bench, the camera and all shortcuts except `F1` and `Esc` are off. Each window emits `modal_opened` and `modal_closed`; a new one also has to be added to `is_modal_open()` and `handle_escape()`.
- **Focus:** `_set_focus_scope()` limits keyboard focus to the topmost window. Without it, `Tab` reaches a text field behind the window, which then takes `Esc` and `F1` for itself.
- **`ControlsPanel`:** opened with `F1`, the **?** button next to the control hint, or **Controls** in the pause overlay. `F1` is ignored while typing and while Save Project or Settings is open. Its rows are the constants `LEFT_COLUMN` and `RIGHT_COLUMN`: update them, and the table in `README.md`, whenever a control changes.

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
  - **Live DC Simulation:** `P` (or the HUD play button) toggles Simulation ON/OFF (ignored while typing in `LineEdit`/`SpinBox` or while modals are open; `F5` and `Space` are not used). While simulating, editing/wiring is locked while Orbit/FP camera, pin voltage hover, clicking interactive tactile pushbuttons, and potentiometer controls (consuming the input so Orbit never jerks) remain active.
  - **Potentiometer (Simulation Mode):** LMB `+10%`, RMB `-10%`, `Shift+Scroll` `±5%` on the part; clicking also selects it. Plain Scroll always stays with Orbit zoom. The `InspectorPanel` **Wiper Position** slider works both while editing and while simulating (like the Temperature slider, an exception to the simulation lock).
  - **Temperature:** the `InspectorPanel` **Temperature (°C)** slider of a selected `sensor_ds18b20` works both while editing and while simulating.
  - **Distance:** the `InspectorPanel` **Distance (cm)** slider of a selected `sensor_hcsr04` works the same way.
  - **Select while simulating:** LMB on a `sensor_hcsr04`, `sensor_ds18b20` or `servo_sg90` selects it (`WorkbenchInteraction.is_live_selectable()`) and consumes the click, so its Inspector slider or status can be used without stopping. Every edit stays locked. A new part with live Inspector controls belongs in that function.
  - **Flip Board:** `F` (or the Inspector **Flip Board [F]** button) turns the selected perfboard solder side up and back. Works with the simulation or multimeter on; ignored while typing, while moving a part, or while modals are open.
  - **Multimeter:** `M` (or the HUD multimeter button) toggles it with the simulation on or off (ignored while typing or while modals are open). LMB on a pin places Red (+), then Black (-); RMB / `Esc` clears the probes, then exits. Clicks away from pins still orbit, press buttons or turn potentiometers.

  - **Code Editor:** `K` (or the bottom-right **▲ Code [K]** handle, or **Edit Code [K]** in the Inspector) opens and closes the code editor, with the simulation or multimeter on or off (ignored while typing or while modals are open).

### Grid Snapping, Visual Overlay & Precision Inspector (`WorkbenchInteraction`, `WorkbenchBuilder`, `InspectorPanel`)
- **Snapping Math & Scope:** `WorkbenchInteraction.snap_scalar_mm()` and `snap_xz_mm()` snap horizontal `(X, Z)` coordinates in mm to the active pitch (`2.54 mm` standard 0.1" DIP/breadboard pitch, `1.0 mm`, or `5.0 mm`) during interactive ghost placement, live move, and `Ctrl+D` duplication. Vertical resting elevation (`753.0 mm` on the ESD mat, `750.0 mm` on the wooden tabletop) and rotated footprint clamping inside workbench boundaries (`1400 × 700 mm`) are always enforced. Direct programmatic placement (`place_component_at_mm` / `place_component_with_id_mm`) and `InspectorPanel` `SpinBox` edits (`PosXSpinBox`, `PosZSpinBox`, `RotYSpinBox` arbitrary Y degrees) apply exact un-snapped mm/degree coordinates and immediately rebuild attached 3D wires.
- **Single-Mesh ESD Mat Grid (`ESDMatGrid`):** `WorkbenchBuilder` renders the visual grid as a single `MeshInstance3D` (`QuadMesh`, `900 × 500 mm` via `Units.mm_vec2()`, `SHADOW_CASTING_SETTING_OFF`, zero child meshes, zero collision bodies) at `Y = 753.2 mm` (`Units.mm(ESD_MAT_GRID_Y_MM)`) driven by a world-mm `ShaderMaterial` with `fwidth()` screen-space anti-aliasing and major/minor grid lines. Toggling Snap ON/OFF shows/hides `ESDMatGrid` and updates `grid_step_mm` in O(1) draw cost without touching Collision Layers 1–4.

### Undo / Redo System (`scripts/core/command_history.gd`, `class_name CommandHistory`)
- **Post-Apply Command Pattern:** `CommandHistory` (`RefCounted`) records `CommandHistory.Command` entries (`label`, `undo_fn`, `redo_fn`, optional `merge_key`, `state_before`, `state_after`) *after* a live edit has completed. The undo stack is capped at `DEFAULT_MAX_ENTRIES = 100` (dropping oldest entries); pushing a new command clears the redo stack, and no-op commands (`states_equal(state_before, state_after)`) or nested pushes while `_applying` is true are ignored.
- **ID-Only mm/deg Snapshots:** Because undo/redo frees and re-instantiates `ComponentInstance` and `WireInstance` nodes, closures never capture `Node` references—only stable `instance_id` / `wire_id` strings, `Vector3` positions in **mm**, `float` rotations in **degrees**, and wire `Color` values.
- **Edit Coalescing:** Rapid edits sharing a non-empty `merge_key` within `DEFAULT_COALESCE_WINDOW_MSEC = 800` ms (such as dragging/stepping Inspector `SpinBox`es or scrubbing the wire `ColorPickerButton`) merge into a single Undo entry (preserving the original `undo_fn`/`state_before` and adopting the latest `redo_fn`/`state_after`; returning to the start state drops the entry). Coalescing runs are explicitly closed via `seal()` on `SpinBox` focus exit / `Enter`, color picker popup close, or undo/redo.
- **Recorded Workbench Actions:** `Place Component`, `Duplicate Component`, `Move Component` (one entry on `confirm_move()`; live drag frames and `Esc`-cancelled moves record nothing), `Rotate Component`, `Edit Transform` (coalesced), `Delete Component` (restores exact `instance_id`, pose, and all attached wires with exact `wire_id`s and custom colors), `Add Wire`, `Delete Wire`, `Recolor Wire` (coalesced), `Adjust Potentiometer` (coalesced; also recorded while simulating, undoable after stopping), `Adjust Temperature` and `Adjust Distance` (the same for the DS18B20 and HC-SR04), and the solder edits `Solder Pad`, `Desolder Pad`, `Add Solder Bridge`, `Solder Bus`, `Remove Solder Bridge`, `Desolder Bus` and `Clear Solder` (each stores the board's `instance_id` and the pad-ID snapshots before and after). Every `undo()` / `redo()` emits `history_applied`, triggering `Workshop` to recompute `CircuitGraph` short-circuit highlights and refresh `InspectorPanel`. Calling `Workshop.load_project()` or `WorkbenchInteraction.clear_workbench()` clears both Undo and Redo stacks.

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
| `pins` | Yes, unless `perfboard_grid` or `breadboard_grid` is present | Array of `{ "id": String, "pos_mm": [x, y, z], "type": String }`; unique pin IDs; `type` in `power`, `gnd`, `gpio`, `i2c`, `spi`, `analog` |
| `perfboard_grid` | No | Pad grid `{ "cols": 1–26, "rows": 1–99, "pitch_mm": > 0, "origin_offset_mm": [x, z] }` that generates every entry of `pins`, which must then be omitted. The grid is centered on the board; the optional `origin_offset_mm` moves its center. Pads must fit inside `dimensions_mm`. |
| `breadboard_grid` | No | Tie points of a solderless breadboard; generates all `pins` and `internal_nets`, which must then be omitted (see below). |
| `internal_nets` | No | Optional array of pin-ID arrays (`Array[Array[String]]`) declaring pins internally shorted inside the component (e.g., breadboard power rails, 5-hole terminal columns, tactile button pin pairs `["1A", "1B"]` & `["2A", "2B"]`). Every referenced pin ID must exist in `pins`, and each group must contain at least 2 unique pin IDs. Automatically unioned by `CircuitGraph` and `CircuitSimulator`. |
| `simulation` | No | Optional DC simulation metadata dictionary validated by `ComponentData.from_dict()` (see schema below). 100% backward-compatible: components omitting `simulation` remain valid passive/structural parts. |

**Optional `simulation` Object Sub-Fields:**

| Sub-Field | Used By `type` | Validation Rules |
|---|---|---|
| `type` | `led`, `rgb_led`, `button`, `resistor`, `potentiometer`, `buzzer`, `oled_ssd1306`, `ds18b20`, `servo`, `hcsr04`, `power_source` | Non-empty lowercase string identifying electrical behavior in `CircuitSimulator` and interactive 3D visuals in `ComponentFactory`. |
| `color` | `led` | Valid hex color string (e.g. `"#ff2a2a"` on `led_5mm_red`) driving procedural LED dome albedo, emissive glow, and `OmniLight3D` color. |
| `forward_v` | `led`, `rgb_led` | Number `> 0` in Volts (e.g. `2.0`); per channel on `rgb_led`; minimum anode-to-cathode forward voltage `(V_A - V_K)` required to light the LED. |
| `resistance_ohm` | `resistor` | Number `> 0` in Ohms (e.g. `220` on `resistor_220`, `10000` on `resistor_10k`); series impedance edge between the resistor's two pins. |
| `max_resistance_ohm` | `potentiometer` | **Required.** Number `> 0` in Ohms (e.g. `10000`); total track resistance between `PIN_1` and `PIN_3`. The part must declare pins `PIN_1`, `WIPER`, `PIN_3`. |
| `default_position` | `potentiometer` | Optional number `0.0`–`1.0` (default `0.5`); initial wiper position, `0.0` = at `PIN_1`, `1.0` = at `PIN_3`. |
| `common` | `rgb_led` | Optional, only `"cathode"` is supported. The part must declare pins `R`, `G`, `B`, `GND`. |
| `min_v` | `buzzer`, `oled_ssd1306`, `ds18b20`, `servo`, `hcsr04` | Number `> 0` in Volts; minimum `V_POS - V_NEG` (buzzer, default `2.0`) or VCC (OLED, DS18B20, servo and HC-SR04, default `3.0`) at which the part turns on. A `buzzer` must declare pins `POS`, `NEG`, typed `analog` or `gpio` so reversed wiring is not reported as a short; an `oled_ssd1306` must declare `GND`, `VCC`, `SCL`, `SDA`. |
| `default_temp_c`, `min_temp_c`, `max_temp_c` | `ds18b20` | Optional numbers in °C (defaults `25`, `-55`, `125`) within −55…125, `min < max`, default inside the range. The part must declare pins `GND`, `VCC`, `DQ`. |
| `default_distance_cm`, `min_distance_cm`, `max_distance_cm` | `hcsr04` | Optional numbers in cm (defaults `25`, `2`, `400`) within 2…400, `min < max`, default inside the range. The part must declare pins `VCC`, `TRIG`, `ECHO`, `GND`. |
| `default_angle_deg` | `servo` | Optional number `0`–`180` (default `90`); where the horn rests while no simulation runs. The part must declare pins `VCC`, `GND`, `PWM`. |
| `frequency_hz` | `buzzer` | Number `> 0` in Hz (default `2000`); tone pitch, limited to 20 Hz – 15 kHz. |
| `voltage_v` | `power_source` | Number `> 0` in Volts (e.g. `5.0` on `power_supply_5v`, `3.3` on MCU boards); default positive rail voltage for `power`-typed pins not overridden in `pin_voltages`. |
| `pin_voltages` | `power_source` | Object `{ "<pin_id>": float >= 0.0 }` mapping declared pin IDs in `pins` to explicit source voltages (`> 0.0` V positive rail, `0.0` V ground reference, e.g. `"3V3": 3.3`, `"5V": 5.0`, `"GND_1": 0.0`). |

- **Starter Component Library (18 Components):** `breadboard_830`, `button_tactile_6mm`, `buzzer_piezo_5v`, `esp32_c3_supermini` (`.glb` + 16 aligned header pins), `esp32_s3_devkitc`, `esp32_wroom_32` (`.glb` + 38 aligned header pins), `led_5mm_red`, `led_5mm_rgb`, `oled_ssd1306_096`, `perfboard_50x70`, `potentiometer_10k`, `power_supply_5v`, `resistor_10k`, `resistor_220`, `sensor_ds18b20`, `sensor_hcsr04`, `servo_sg90`, and `stm32_bluepill`.
- **Local Origin Convention:** `(0, 0, 0)` is the **bottom-center** of the component (`y = 0` rests flush on the ESD mat at `753 mm` or tabletop at `750 mm`). All `pos_mm` pin coordinates are relative to this bottom-center origin.
- **`.glb` Loading & Procedural Fallback (`ComponentFactory`):** If `model_path` exists on disk (imported via `ResourceLoader` or dropped raw at runtime via `GLTFDocument`), it is loaded, scaled to match `dimensions_mm` via `Units.mm_vec()`, and aligned to bottom-center `(0, 0, 0)`. Otherwise `ComponentFactory` builds a real-scale procedural blockout (including translucent LED domes with `OmniLight3D`, tactile pushbutton caps with `0.5 mm` press travel, axial resistor color bands, a rotary potentiometer knob, a translucent RGB LED dome, and 5V supply status LEDs).

### Breadboards (`breadboard_grid`)

- **Holes:** `breadboard_830` generates 830 pins: `A1`–`J63` (typed `gpio`) and four rails of 10 × 5 holes, `RAIL_TOP_POS`, `RAIL_TOP_NEG`, `RAIL_BOT_NEG`, `RAIL_BOT_POS` (`power` / `gnd`), named `<rail>_1` to `<rail>_50`. Holes 2, 25 and 49 keep their older names `_L`, `_M` and `_R` (`rail_hole_names`) and have no number, so saved projects still load.
- **Position:** every hole sits on a hole of the `.glb` and matches the letters and numbers printed on it: row A at the front, row J at the rear, minus rails inside, plus rails outside. Columns and rows are 2.54 mm apart; the two rails of a pair are 1.85 mm apart, as on the model.
- **Nets:** 126 columns of 5 (`A`–`E` and `F`–`J`) and 4 full-length rails, as ordinary `internal_nets`.
- **Picking:** same as for perfboards, without a single pin collider: `ComponentInstance.pick_grid_pin()` meets the ray with the top face and `ComponentData.find_breadboard_hole_at_mm()` rounds to the nearest hole. `has_pin_grid()` is true for both kinds of boards. Without the `.glb`, one `MultiMeshInstance3D` draws the holes.
- The Inspector shows a short summary instead of 830 pin rows.

### Perfboards (`perfboard_grid`)

- **Pads:** `ComponentData.from_dict()` generates pads named column letter + row number (`A1` at the rear left, `L16` at the front right on `perfboard_50x70`). They are always typed `analog`, so unused pads never report a short, and they are isolated from each other.
- **Rendering:** `ComponentFactory` draws the pads with one `MultiMeshInstance3D` per face (`PadRingsTop`, `PadRingsBottom`). There are no per-pad nodes and no Layer `3` bodies.
- **Picking:** `ComponentInstance.pick_perfboard_pad()` (`pick_grid_pin()` for both board kinds) intersects a ray with the face that points up and rounds to the nearest cell (within half a pitch). `WorkbenchInteraction.raycast_pin_ray()` returns the closest of pin colliders and pads; a part in front of the board hides the pads behind it. Use `ComponentInstance.has_pin()` to ask whether something can attach to a pin, not `get_pin_collider()`.
- **Flip Board:** `WorkbenchInteraction.set_board_flipped()` lifts the board `35 mm` and turns `VisualRoot`, `SelectionOutline`, `CollisionBody` and the pads 180° about local X, then rebuilds wires and emits `board_flip_changed`. The turn is about the board's local X axis, so rows mirror and columns stay. The instance node itself never moves, so `get_position_mm()` / `get_rotation_deg()` keep the resting pose. Move, Rotate and Inspector transform edits are refused while flipped. The state is a view: not saved, not undoable.
  - **Animation:** `is_board_flipped()` changes at once; the board turns in 0.24 s (`_flip_progress`), or immediately when headless or with `instant = true`. Visuals, outline, collider and pads share one pose, so picking always matches what is drawn. Each step emits `board_pose_changed`, on which wires and probes are updated. A new flip starts from the current pose. Halfway the board rises a little above the 35 mm so that its edge clears the bench.

### Soldering (`scripts/soldering/`)

- **State:** each perfboard `ComponentInstance` owns a `SolderData` (`get_solder()`, `null` on other parts) with `soldered_pads` and `solder_bridges`. A bridge joins two 4-way neighbors in either order; both of its pads are always soldered. Desoldering a pad removes its bridges, removing a bridge keeps its pads.
- **Tool (`Tool.SOLDER`):** `3` or **Sldr [3]**. LMB press starts a stroke (`begin_solder_stroke()`) and release ends it (`finish_solder_stroke()`): the same pad solders it, a pad in the same row or column solders the whole straight line and bridges each consecutive pair (`SolderData.get_line()`, `add_line()`), and a diagonal or another board is rejected with a message. A one-step line is recorded as `Add Solder Bridge`, a longer one as `Solder Bus`. RMB cancels a stroke, else removes the bridge under the cursor, else desolders the pad. `Shift+RMB` on a soldered pad or a bridge removes everything reachable from it through bridges (`get_bus()`, `Desolder Bus`); beside the board it still pans the camera. `Esc` cancels the stroke, then returns to Select, without opening Pause. Simulation (`P`) leaves the tool and locks every solder edit; the Solder tool and the multimeter switch each other off.
- **Editing:** always go through `WorkbenchInteraction` (`solder_pad()`, `desolder_pad()`, `add_solder_bridge()`, `add_solder_bus()`, `remove_solder_bridge()`, `desolder_bus()`, `clear_solder()`), which redraws the meshes, records Undo and emits `solder_changed`. A mouse stroke is applied on release, so one stroke is one Undo entry. Duplicate and delete + undo carry the solder through `get_solder_snapshot()` / `apply_solder_snapshot()`.
- **Rendering:** `SolderVisuals` is created on first use under the board's `VisualRoot`, so it follows moves, rotation and the flip. It has one `MultiMeshInstance3D` each for fillets and bridges (bottom side) and wick rings (top side), and no colliders. The translucent preview (two more MultiMeshes, one instance per pad and bridge on the line) and the iron tip are drawn on the side that faces up.
- **Picking:** `raycast_solder_ray()` returns the pad and the bridge under the ray. Bridges can only be picked with the solder side up. Pins of other parts are ignored.
- **Wire contact:** perfboard holes have no spring clips, so a wire end only touches its pad while the pad is soldered. `ComponentInstance.has_pin_contact()` decides this (always true on other parts) and `WireInstance.get_contact_keys()` returns the ends that touch; `CircuitGraph` and `CircuitSimulator` join a wire's two pins only when both do. Two wires in one unsoldered pad stay apart. A half-loose wire belongs to the net of the end that touches, a wire loose at both ends to none. While simulating, the HUD badge shows `Floating (Unsoldered)` for a wired but unsoldered pad.
- **Electrical:** each bridge is a 0 Ω connection, so a chain of bridged pads collapses into one Union-Find supernode. `ComponentInstance.get_joined_pin_groups()` returns `internal_nets` plus the bridges, and both `CircuitGraph` and `CircuitSimulator` union it; use it instead of reading `internal_nets` directly. `solder_changed` makes `Workshop` call `refresh_circuit_graph()`, so shorts and the multimeter update with every edit, undo and redo.
- **Saving:** solder is stored per perfboard in project files (section 7).

### Firmware & Code Editor (`scripts/firmware/`, `scripts/ui/code_editor_panel.gd`)

- **State:** each MCU board `ComponentInstance` holds its Arduino sketch (`get_firmware_code()`, `set_firmware_code()`, signal `firmware_code_changed`). `ComponentData.is_mcu_board()` decides which parts have one: category `Boards` with at least one signal pin, so `power_supply_5v` does not. `McuSimulation` (below) runs them while the simulation is on.
- **Undo:** sketch edits belong to the editor's own Undo (`Ctrl+Z` while it has focus), not to `CommandHistory`. Duplicate copies the sketch. Component snapshots carry it, and removing a board through undo / redo first refreshes the snapshot, so bringing the board back never reverts newer code.
- **`CodeEditorPanel`:** docked at the bottom between the Component Library and the Inspector. `Workshop` passes it the placed parts after every add, remove and load (`set_boards()`); selecting a board shows its sketch. Typing is written to the board at the end of the frame, and before another board is shown.
- **Focus guards:** while the sketch has focus, `CameraRig`, `WorkbenchInteraction` and `Workshop` ignore hotkeys and held movement keys (`is_text_input_focused()`). `Workshop._input()` takes `Esc` before `CodeEdit` does, so it closes the panel even with text selected.
- **Multimeter:** `WorkshopHUD` moves `MultimeterPanel` above the editor while it is open (`CodeEditorPanel.get_occupied_height_px()`).
- **Presets:** `FirmwarePresets.BOARD_PINS` names each role's pin by its component pin ID, and `get_arduino_pin()` turns it into sketch syntax (`GPIO21_SDA` → `21`, `PA0_ADC` → `PA0`). A new board needs an entry there; without one the preset list is disabled. The Blue Pill's `PC13` LED is lit while LOW and has no PWM, so its dimmer uses `PB9`. The ESP32-C3's `GPIO8` LED is lit while LOW too; `GPIO8` is also its default SDA pin. Presets only use what `McuRuntime` can run.
- **Edit lock:** `set_editing_locked()` makes the sketch read-only and disables presets while simulating. It first stores text typed in the same frame. A focused read-only editor does not count as text input, so `P` still stops the simulation.
- **Serial monitor:** `append_serial_text(text)` for output as it arrives (the last line stays open until a line end), `append_serial_line(text)` for whole lines, and `clear_serial()`. Text is shown literally (no BBCode) and the last 1000 lines are kept. It is not saved.

### Firmware Runtime (`scripts/simulation/mcu_runtime.gd`)

`McuRuntime` runs one sketch on one MCU board. `McuSimulation` connects it to the circuit.

- **Parts:** `McuCompiler` turns the sketch into bytecode in one pass over its tokens; `McuRuntime` executes it on a small stack machine; `McuPinMap` maps the pins a sketch names to component pin IDs. All are `RefCounted` with no scene access.
- **Language:** `int`, `float`, `bool`, `String`, `const` (`long` and `unsigned` are read as `int`), global and local variables, functions, `if / else`, `for`, `while`, `break`, `continue`, `return`, `= += -= *= /= %= ++ --`, `+ - * / %`, comparisons, `&& || !`, and casts (`int(x)`, `(float)x`, `String(x)`). Not supported and reported by name: `#include` / `#define`, arrays, `switch`, `static`, bit operators, `?:`, `char` text. Integers are 64-bit.
- **API:** `pinMode`, `digitalWrite`, `digitalRead`, `analogRead` (0–4095 on every board), `analogWrite` (0–255), `millis`, `delay`, `map`, `Serial.begin / print / println`, `oled.clear()`, `oled.print(line, text)` (lines 0–3) and `oled.println(text)` (below the last line written; scrolls when full), and `ds18b20.readTempC(pin)` (`float` °C, `-127.0` without a working sensor on that pin), and `servo.write(pin, angle)` (whole degrees, limited to 0–180; needs no `pinMode()`), and `hcsr04.readCm(trigPin, echoPin)` (`float` cm, `-1.0` without a working sensor on those two pins; needs no `pinMode()` and takes no time).
- **Math helpers:** `min(a, b)`, `max(a, b)`, `random(max)` and `random(min, max)` (whole numbers, upper limit excluded). The random numbers repeat after every reset, as on a real board without `randomSeed()`. A sketch may use these three names for its own functions and variables.
- **OLED graphics:** `oled.drawPixel(x, y, color)`, `drawLine(x0, y0, x1, y1, color)`, `drawRect(x, y, w, h, color)`, `fillRect(x, y, w, h, color)`, `fillRoundRect(x, y, w, h, r, color)`, `drawCircle(x, y, r, color)`, `fillCircle(x, y, r, color)` and `oled.display()`. Colors: `0` / `BLACK` / `SSD1306_BLACK` is off, anything else (`1`, `WHITE`, `SSD1306_WHITE`) is on. Shapes are cut at the edges of the 128 × 64 display.
  - Drawing goes to a hidden buffer; only `display()` shows it, together with the text lines. Without any drawing, `print` and `println` appear at once as before.
  - Once a picture is shown, `clear()` empties the buffer but the picture stays until the next `display()`, so animations do not flicker. A `print` / `println` that is not followed by `display()` returns the panel to plain text.
  - One call costs one step of the budget however large the shape is, so use `fillRect()` rather than a loop of `drawPixel()` over the whole display.
- **Time:** only `step(delta_sec)` moves the virtual clock. `delay()` parks the bytecode position, so it also works inside loops and nested functions. A `loop()` pass that takes no time counts as 1 ms. The result depends only on the total virtual time, never on how it is split into steps.
- **Budget:** `MAX_STEPS_PER_TICK` (2000) statements and loop checks may run without the clock moving; then the sketch stops with an error. Waiting loops such as `while (digitalRead(4) == HIGH) {}` therefore need a `delay(1)`.
- **Frame cost (debug build):** about 1 µs per 60 fps frame for Blink and 0.6 ms for a `loop()` that polls pins without `delay()`, but up to 100 ms when every pass almost uses up the budget. `step(delta_sec, deadline_usec)` therefore stops between two statements at a wall-clock deadline (`is_suspended()`) and the next call goes on there. This only slows virtual time and does not change the result.
- **Pins:** `2`, `GPIO2`, `D2`, `IO2`, `"GPIO2"` and the full ID all find `GPIO2` / `GPIO2_ADC`. STM32 pins are written `PC13` or `"PC13"`. An exact ID wins, then the GPIO number, then a part only one pin has (`SDA`). In a sketch a pin is an `int`: the GPIO number, or a handle for pins without one.
- **`LED_BUILTIN`:** comes from `FirmwarePresets.BOARD_PINS`: `GPIO2` on the ESP32-WROOM-32, `GPIO48` on the ESP32-S3, `GPIO8` on the ESP32-C3 and `PC13` on the Blue Pill. The last two have their LED between `3V3` and the pin, so it is lit while LOW. The on-board LED is not drawn, so it takes an LED on that pin to see it.
- **Circuit side:** `set_input_voltage(pin_id, v)` / `clear_input_voltage(pin_id)` feed pins; HIGH starts at half the logic voltage. `get_pin_states()` returns `{ mode, value, pwm }` per touched pin, plus `servo_deg` while the pin sends servo pulses, and only `MODE_OUTPUT` drives the net. `state_dirty` is set when a pin or OLED line really changes; the reader clears it.
- **Output:** `take_serial_lines()` hands over complete lines once, `get_oled_lines()` returns 4 lines, `get_oled_frame()` the shown picture (8192 bytes, `0` or `255`; empty in text mode), `has_oled_output()` tells whether the sketch has used the display, `get_error()` returns `[ERROR] Line N: ...` for syntax and runtime errors. After an error the clock stops and pins keep their last state; `reset()` restarts the sketch.

### Sketches in the Circuit (`scripts/simulation/mcu_simulation.gd`)

`Workshop` owns one `McuSimulation`. Starting the simulation compiles the sketch of every board that has one, clears the serial monitor if there is any, and runs `setup()` and the first pass of `loop()` at 0 ms. Stopping drops all runtimes and driven pins; the serial output stays readable.

- **Loop:** `Workshop._process()` calls `advance(delta, 4 ms)`. Virtual time moves in 1 ms slices, all boards in turn. After a slice, only if a runtime's `state_dirty` is set, pin states, OLED lines and the OLED picture go to `CircuitSimulator.set_mcu_state()`, the circuit is solved, and the solved voltages go back with `read_circuit()`. HUD, hovered pin and multimeter refresh once per frame, only after a solve.
- **Same-millisecond reads:** a sketch sees the effect of its own outputs from the next millisecond on, so put a `delay(1)` between writing a pin and reading another pin wired to it.
- **Frame budget:** 4 ms of wall-clock time for all boards together. Sketches are interrupted when it is used up; one solve can run over it. Up to 100 ms of unfinished time is caught up in later frames, the rest is skipped, so a too busy sketch runs slower than real time.
- **Tests:** `Workshop.step_mcu_simulation(delta_sec)` runs exactly that much virtual time without a limit. Call `set_process(false)` on the workshop first.
- **Short circuit:** the clock of all boards stands still while the supply is cut and goes on when the short is gone, for example after releasing a button.
- **Serial:** output is shown at most every 50 ms while frames run. With several programmed boards each line starts with `[instance_id]`. Compile and runtime errors appear as their own line.

## 6. Live DC Circuit Simulation (`scripts/simulation/circuit_simulator.gd`)

`CircuitSimulator` (`class_name CircuitSimulator`, `RefCounted`) evaluates live DC circuits when Simulation Mode is toggled ON (`P` hotkey or HUD **Sim [P]** button):

1. **Zero-Impedance Supernodes (Union-Find):** Unions all placed jumper wires (except ends in unsoldered perfboard pads, section 5), component `internal_nets` (breadboard rails/columns, tactile button sides `1A–1B` and `2A–2B`), perfboard solder bridges, any currently latched-ON `button` components (bridging all 4 button pins `1A/1B ↔ 2A/2B`), and any potentiometer section below `0.01 Ω` (wiper at an end stop), so nothing divides by zero.
2. **Short-Circuit Power Cutoff:** Checks both static `CircuitGraph` shorts and dynamic supernode `power ↔ gnd` shorts (such as pressing a button wired across `5V` and `GND`). If a short exists, power delivery halts immediately: all LEDs turn OFF, power source indicators turn red, offending wires glow emissive red, every pin reports `SHORT CIRCUIT`, and the HUD displays the red short-circuit warning banner.
3. **Nodal DC Solve:** Resistors (`resistance_ohm`) and potentiometers (`R1 = max_R × pos` for `PIN_1 ↔ WIPER`, `R2 = max_R × (1 - pos)` for `WIPER ↔ PIN_3`) form a conductance network between supernodes, with rails and GND as fixed voltages. Sparse elimination gives true node voltages, including loaded dividers and parallel paths (`5V → R1 → WIPER → R2 → GND` gives `5.0 × R2 / (R1 + R2)`). Each LED junction is open or a fixed `forward_v` drop, and states are switched until consistent, so a lit LED clamps its anode to `forward_v` above its cathode. The HUD pin badge shows rails as `5.0V`, computed voltages as `2.50V`, plus `GND (0V)` and `Floating`.
4. **LED / RGB LED Brightness & Overcurrent:** Each junction (`A→K`, or `R/G/B→GND`) reports `current_a`, `series_resistance_ohm` (minimum-resistance Dijkstra to a rail and to GND, through conducting LEDs) and `brightness = sqrt(I / 13 mA)` capped at `1.0`, which scales emission and `OmniLight3D` energy (`120 mm` normal / `160 mm` overcurrent range via `Units.mm()`). RGB channels are summed into one emissive and light color. A lit junction with `0 Ω` total series resistance is flagged for overcurrent, per channel on RGB LEDs, and the HUD displays `⚠ LED Overcurrent: add a current-limiting resistor`.
5. **Interactive Pushbuttons & Clean Stop Reset:** While simulating, workbench editing/wiring/undo are locked; clicking a `button_tactile_6mm` in 3D toggles its latched state, depresses/releases `ButtonCapMesh` by `0.5 mm` (`Units.mm()`), consumes the mouse click before `CameraRig`, and re-evaluates `CircuitSimulator`. Stopping simulation clears all electrical state, turns off all LEDs/lights/banners, releases latched buttons, and unlocks normal editing. Potentiometer `wiper_position` is user data and is preserved.

6. **Buzzer & OLED:** both are ideal loads that draw no current and are evaluated from the solved pin voltages. A buzzer sounds when neither pin floats and `V_POS - V_NEG >= min_v`. An OLED turns on when VCC is at least `min_v` and its GND pin is at 0 V. Its I2C line reads connected when SDA and SCL reach separate signal pins of one MCU board (a `Boards` part with `i2c` pins). A short circuit or stopping the simulation turns both off.
   - `OledScreen` is mounted on the top face for procedural and `.glb` models alike, and renders its `SubViewport` with `UPDATE_ONCE` only when the text changes.
   - `PiezoTonePlayer` never starts playback when `DisplayServer` is headless.

### Sensor, Servo and Small-Board Parts at a Glance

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

### SG90 Servo

- **Model:** procedural, in `ComponentFactory._build_servo_geometry()`. The horn hangs on the node `ServoHornPivot` at the output shaft and turns about local Y only, above the rest of the part (26.6 mm and up). Seen from above, 0° points right (+X), 90° to the rear (−Z) and 180° left (−X). The arm is 15 mm long and reaches over the 11.8 mm deep footprint. The pins are on a header on the left mounting tab, out of the arm's reach.
- **State:** `ComponentInstance.get_servo_angle_deg()` / `set_servo_angle_deg()` (limited to 0–180). It is runtime state: not saved, not duplicated, not undoable, and back at `default_angle_deg` after Stop.
- **Power:** an ideal load that draws no current, powered by the same rule as the DS18B20 (VCC at least `min_v`, GND at 0 V, no short).
- **Signal:** `servo.write()` puts the pin in output mode with `servo_deg` set. Any later `digitalWrite()`, `analogWrite()` or change of mode on that pin ends the pulses. In the circuit it is a PWM source like `analogWrite()`, with a pulse of 544–2400 µs every 20 ms, so shorts are found and the multimeter shows its small average voltage.
- **Moving the horn:** `CircuitSimulator` notes the angle per Union-Find node while it collects driven pins, and `_evaluate_servo()` turns every powered servo whose `PWM` pin is on such a node. `get_servo_state(instance_id)` returns `{ powered, vcc_v, driven, angle_deg }`. Without power or pulses the horn stays where it is. It jumps to a new angle at once; there is no turning speed.
- **Inspector:** a selected servo shows **Horn Angle** and **Servo Power**, refreshed by `Workshop` after every solve.

### Pins Driven by Sketches

- **Only programmed boards:** `set_mcu_state()` is called for boards with a loaded sketch. Every other board is a plain power source with floating signal pins.
- **Modes:** `OUTPUT` fixes its node at `voltage_v` (HIGH) or 0 V (LOW). `INPUT` is open. `INPUT_PULLUP` is a 45 kΩ resistor to a supply node inside the board, so no wire to `3V3` is needed.
- **PWM:** the PWM period is split where pins switch (all go HIGH together, then LOW after their duty). Each part is solved with fully HIGH or LOW pins and weighted by its length. An LED therefore sees the peak voltage and its average current is `peak × duty`, lit from duty 1 to 255, while pins and the multimeter read the average voltage. At `analogWrite(pin, 128)` an LED gets half its full current although the multimeter shows 1.66 V, less than the LED's 2.0 V. An LED from `3V3` into the pin is lit in the LOW part. A buzzer sounds when the peak reaches `min_v`.
- **Shorts:** two different voltages on one node are a short if at least one comes from a programmed board (its driven pins or its supply pins). Two different rails of unprogrammed boards (`5V` to `3V3`) are still not reported, as before.
- **Speed:** `evaluate()` rebuilds the `Topology` (nodes, resistors, LEDs) and must be called after any wire, button or wiper change. `evaluate_mcu_pins()` reuses it, plus the solutions of source levels it has already seen, so a PWM fade does not solve anything again.

### Analog Voltage Divider

- A potentiometer is two resistor edges in the nodal solve, `PIN_1 ↔ WIPER` = `max_R × pos` and `WIPER ↔ PIN_3` = `max_R × (1 - pos)`. With `5V` on `PIN_1` and `GND` on `PIN_3`, an unloaded wiper reads `5.0 × (1 - pos)`: `5.0V` at 0%, `2.50V` at 50%, `GND (0V)` at 100%.
- Loads count. An LED on the wiper sees a Thevenin source of `5.0 × (1 - pos)` volts behind `max_R × pos × (1 - pos)` ohms, so its current and brightness follow the wiper.
- Every wiper change (3D click, `Shift+Scroll`, Inspector slider, undo) re-solves the circuit and refreshes LEDs, buzzers, OLEDs, the hovered pin readout and the multimeter.

### Sound Settings and Effects (`scripts/core/sound_effects.gd`)

- `Workshop` owns one `SoundEffects` node and passes it to `WorkbenchInteraction` and `Multimeter` (`setup_sounds()`). `CLICK`: tool switch, meter on / off and mode, pushbutton. `PLUG`: part placed or duplicated by hand, wire committed, probe placed. `SIZZLE`: solder added by hand. Loading, undo and redo are silent.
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
- **`MusicStrip`** (`TopBar`, workshop): two small skip buttons; the name of a new track fades in for 5 s and comes back on hover. It fills the free space of the bar, so only the buttons add to its minimum width.
- **`MusicMiniPlayer`** (main menu, bottom right): `EqualizerBars`, name, previous / play / next. Play is disabled while the music is off in Settings. The bars are an indicator and do not analyze the sound.

### Procedural Buzzer Audio (`scripts/components/piezo_tone_player.gd`)

- `PiezoTonePlayer` builds an `AudioStreamWAV` in memory (no audio asset): a sine at `frequency_hz` (2 kHz), played at `-18 dB` times the user's volume, with a 20 ms attack before the loop region and guard samples so the loop seam is continuous.
- A looped buffer is used instead of `AudioStreamGenerator`, which crackles when a frame is late.
- `ComponentInstance.is_buzzer_active()` reports the electrical state even when no audio plays (headless).

### OLED Display (`scripts/components/oled_screen.gd`)

- `OledScreen` is a `21.74 × 10.87 mm` `PlaneMesh` with `FACE_Y` orientation (normals `+Y`, text reads left to right along `+X` with its top toward `-Z`), fed by its own `128 × 64` `SubViewport` through an unshaded `ViewportTexture`.
- Four lines are drawn as equal 16 px rows (font size 11); up to three lines keep the telemetry layout with title and divider. Text wider than the panel is cut off on the right.
- **Firmware lines:** a powered OLED whose SDA and SCL reach a programmed board shows the 4 lines of its sketch, once the sketch has called any `oled` function. `oled.clear()` alone gives a blank, lit panel. Without that, or while a sketch drives SDA or SCL as an output, it shows telemetry.
- **Pixel graphics:** `set_content(lines, frame)` shows the picture in the `Pixels` rect with the text above it; `get_frame()` returns it. The panel is dimmer with a picture (`PANEL_GRAPHICS_BRIGHTNESS`), because large lit areas would otherwise glow over their dark details. The `SubViewport` renders (`UPDATE_ONCE`) only when the text or the picture changes.
- Telemetry lines: `MicroLab 3D`, `VCC: x.xV`, and `SDA/SCL: CONNECTED` or `I2C: IDLE`. Read them with `ComponentInstance.is_oled_powered()` and `get_oled_display_lines()`.
- Placement ghosts get neither a `SubViewport` nor an audio player.

### Multimeter (`scripts/simulation/multimeter.gd`)

- `Multimeter` (`Node3D`) holds the mode, both probe positions and the last reading, and emits `reading_changed` for the HUD. `Workshop` calls `refresh()` after every netlist, simulation or wiper change and `update_probe_positions()` while parts move.
- **Voltage** subtracts the two `CircuitSimulator.get_pin_state()` voltages. It reads `---` when the simulation is off, a pin floats, or a short circuit has cut the supply.
- **Resistance / Continuity** call `CircuitSimulator.measure_resistance_ohm()`: the supernodes are built as in a simulation, 1 V is applied between the probes, and the resulting current gives the equivalent resistance. Supplies and LEDs count as open; buttons conduct only while latched.
- On/off is separate from `WorkbenchInteraction.Tool`, and its input is handled before the simulation edit lock. Probes have no physics bodies, so they never block Layer `3` picking.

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
    }

  ],
  "wires": [
    {
      "from_instance_id": "esp32_s3_devkitc_1",
      "from_pin_id": "3V3",
      "to_instance_id": "oled_ssd1306_096_2",
      "to_pin_id": "VCC",
      "color": "#f07824"
    }
  ]
}
```

- **Optional `wiper_position`:** written only for potentiometers (`0.0`–`1.0`, saved to 4 decimals, clamped on load). It is document state: it is also kept by duplicate, delete + undo and stopping the simulation. Latched buttons and multimeter probes are not saved. Saves without it use the component's `default_position`; a non-numeric value is rejected. `schema_version` stays `1`.
- **Optional `temperature_c`:** written only for the DS18B20, in °C. Document state like `wiper_position`; saves without it use `default_temp_c`. A value that is not a number, lies outside the part's range, or belongs to another part rejects the file. The bench stays as it was then. `schema_version` stays `1`.
- **Optional `distance_cm`:** written only for the HC-SR04, in cm, with the same rules as `temperature_c`; saves without it use `default_distance_cm`.
- **Optional `solder_pads` / `solder_bridges`:** written only for perfboards, and each only when not empty. A bridge joins two neighboring pads and solders both, even if `solder_pads` omits them. Unknown pads, pads that are not neighbors and solder on another part are rejected. Saves without these fields load as bare boards. The flipped view is not saved: `pos_mm` and `rot_y_deg` are always the resting pose. `schema_version` stays `1`.
- **Optional `firmware_code`:** the sketch of an MCU board as one String, written only when not empty. A value that is not a String, or code on a part that is not an MCU board, rejects the file. Saves without it load with empty sketches. `schema_version` stays `1`.
- **Scene Handoff (`MainMenu` → `Workshop`):** `OpenProjectPanel` in `MainMenu` lists valid `.microlab.json` files from `user://projects/` and the examples, queues the chosen path via `ProjectSerializer.request_open_project(path)`, and switches to `scenes/workshop/workshop.tscn`. `Workshop._ready()` consumes the pending path via `ProjectSerializer.consume_pending_project_path()`, restores all components (preserving exact `instance_id`, `pos_mm`, and `rot_y_deg`) and wires (preserving endpoints and custom `color`), recomputes `CircuitGraph`, and displays a confirmation toast.

### Built-in Example Projects (`res://data/examples/`)

| File | Parts | Shows |
|---|---|---|
| `01_esp32_c3_robot_eyes` | ESP32-C3 SuperMini, OLED | animated eyes with the `oled` drawing calls |
| `02_pwm_dimmer` | ESP32-WROOM-32, potentiometer, 220 Ω, red LED | the Potentiometer Dimmer preset |
| `03_perfboard_soldered_led` | 5 V supply, perfboard, button, 220 Ω, red LED | soldered pads and buses; press the button to light the LED |
| `04_esp32_c3_sensor_station` | ESP32-C3 SuperMini, DS18B20, HC-SR04, SG90 | both sensors on the serial monitor, the servo as a distance gauge |

- They are ordinary schema version 1 projects, made by saving them from the workshop. To change one, open it, save it under a name, and copy the file from `user://projects/` over the old one.
- `ProjectSerializer.list_example_projects()` returns them in the order of their file names. Read folders below `res://` with their `res://` path, not through `ProjectSettings.globalize_path()`: in an exported app they exist only inside the pack.
- `OpenProjectPanel` shows them in their own section (`ExampleList`) below the saved projects. `get_project_count()`, `get_entries()` and `select_project_by_index()` are about saved projects only; examples have `get_example_count()`, `get_example_entries()` and `select_example_by_index()`. At most one entry of both lists is selected.
- Saving always goes to `user://projects/`, and `save_project()` refuses the examples folder.

## 8. Verification Workflow

Godot is not on `PATH`; use the full path. On a fresh clone, build the import/class cache first:

```powershell
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --import   # first run / after adding class_name
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --quit     # mandatory zero-error check
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://tests/test_units.gd   # unit conversion and input map
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://tests/test_components.gd   # component data, factory, library and placement
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://tests/test_wiring_and_save.gd   # pins, wires, netlist and project files
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://tests/test_workbench_and_undo.gd   # grid snap, duplicate, Inspector, Undo / Redo, DC basics
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://tests/test_analog_and_multimeter.gd   # potentiometer, RGB LED, multimeter, buzzer, OLED
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://tests/test_perfboard_soldering.gd   # perfboard, Flip Board and the Solder tool
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://tests/test_mcu_runtime_and_ide.gd   # code editor, sketch runtime and serial monitor
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://tests/test_sensors_and_actuators.gd   # DS18B20, HC-SR04, SG90 and all MCU boards
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://tests/test_breadboard_and_oled.gd   # 830-point breadboard, OLED graphics, UI and music
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://tests/test_ui_and_release.gd   # main menu, example projects, export preset and public files
```

A full verification runs every `tests/test_*.gd`. Add `--verbose` to see leaked objects and resources too:

```powershell
Get-ChildItem tests\test_*.gd | ForEach-Object { & "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --verbose --script "res://tests/$($_.Name)" }
```

A change is **done** only when: the zero-error check passes, tests pass, the code follows the conventions above, `CHANGELOG.md` is updated, and the work is committed.

## 9. Windows Export

- `export_presets.cfg` has one preset, **Windows Desktop** (`x86_64`, one file with the pack embedded, `exports/MicroLab3D.exe`). It needs the Windows export templates of the same Godot version (**Editor → Manage Export Templates**) and an existing `exports/` folder, which Git ignores.
- `include_filter` adds the files that are not Godot resources or are also read directly: `*.json` (parts and examples), `*.glb`, images, fonts, `*.ogg`, `*.ogv` and the font licenses (`*-OFL.txt`). `exclude_filter` keeps tests, documents and earlier exports out.
- `--export-pack "Windows Desktop" <file>.zip` works without templates. Use it to check what is exported, and start it with `--main-pack <file>.zip` from another folder.

```powershell
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --export-release "Windows Desktop" exports/MicroLab3D.exe
```
