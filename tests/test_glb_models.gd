extends SceneTree
## GLB models: headless verification suite.
## Covers all 7 original procedural Blender .glb models end-to-end:
##   relay_5v_spdt, battery_aa_1v5, capacitor_electrolytic, capacitor_ceramic,
##   diode_1n4007, transistor_npn_2n2222, mosfet_n_irlz44n.
## Verifies:
##   1. Clean .glb loading, polycount budget, scale ~1.0, exact dimensions_mm & clearances
##   2. Automated Anti-Bloom PBR audit across every mesh surface (zero NoiseTexture2D,
##      no emission, metallic/silkscreen roughness & albedo bounds, opaque burnout compatibility)
##   3. Silkscreen Texture2D presence, non-zero resolution, and non-uniform pixel content (real ink)
##   4. Two-instance burnout material & texture isolation + clean reset across all 7 models
##   5. CREDITS.md completeness (all 7 new models + preserved third-party attributions, zero internal mentions)
##   6. Zero orphan nodes
## Run: godot --headless --path . --script res://tests/test_glb_models.gd
## Exit code 0 = all passed, 1 = failure.

const ALL_IDS: PackedStringArray = [
	"relay_5v_spdt",
	"battery_aa_1v5",
	"capacitor_electrolytic",
	"capacitor_ceramic",
	"diode_1n4007",
	"transistor_npn_2n2222",
	"mosfet_n_irlz44n",
]

const UPRIGHT_IDS: PackedStringArray = [
	"capacitor_electrolytic",
	"capacitor_ceramic",
	"transistor_npn_2n2222",
	"mosfet_n_irlz44n",
]

const MAX_TRIANGLES_BY_ID: Dictionary = {
	"relay_5v_spdt": 8000,
	"battery_aa_1v5": 8000,
	"capacitor_electrolytic": 6000,
	"capacitor_ceramic": 6000,
	"diode_1n4007": 6000,
	"transistor_npn_2n2222": 6000,
	"mosfet_n_irlz44n": 6000,
}

const EXPECTED_TEX_COUNT_BY_ID: Dictionary = {
	"relay_5v_spdt": 1,
	"battery_aa_1v5": 2,
	"capacitor_electrolytic": 2,
	"capacitor_ceramic": 1,
	"diode_1n4007": 1,
	"transistor_npn_2n2222": 1,
	"mosfet_n_irlz44n": 1,
}

const STRICT_DIM_TOL_MM: float = 0.02
const MAT_Y_MM: float = 753.0

var _failures: int = 0
var _checks: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all()
	return false


func _run_all() -> void:
	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	_check_eq("Registry loaded cleanly", registry.get_errors(), PackedStringArray())

	for id: String in ALL_IDS:
		var data: ComponentData = registry.get_component(id)
		_check(id + ": registered in ComponentRegistry", data != null)
		if data == null:
			continue
		_test_load_bounds_and_clearances(data)
		_test_pbr_and_silkscreen_textures(data)
		_test_two_instance_burnout_isolation(data)

	_test_credits_md()

	for i: int in 3:
		await process_frame
	_check_eq("No orphan nodes remain", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)

	if _failures == 0:
		print("=== GLB Model Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== GLB Model Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s (got %s, expected %s)" % [label, actual, expected], actual == expected)


func _check_f(label: String, actual: float, expected: float, tol: float = 0.01) -> void:
	_check("%s (got %.4f, expected %.4f, tol %.4f)" % [label, actual, expected, tol], absf(actual - expected) <= tol)


func _get_visual_meshes(part: ComponentInstance) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	var visual_root: Node = part.get_node_or_null("VisualRoot")
	if visual_root == null:
		return meshes
	for node: Node in visual_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.mesh != null and mi.is_visible_in_tree():
			meshes.append(mi)
	return meshes


func _count_triangles(meshes: Array[MeshInstance3D]) -> int:
	var total: int = 0
	for mi: MeshInstance3D in meshes:
		for s: int in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			if indices != null and (indices as PackedInt32Array).size() > 0:
				total += (indices as PackedInt32Array).size() / 3
			else:
				total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


func _compute_world_bounds_mm(meshes: Array[MeshInstance3D]) -> AABB:
	var low := Vector3.INF
	var high := -Vector3.INF
	for mi: MeshInstance3D in meshes:
		for point: Vector3 in mi.mesh.get_faces():
			var p_mm: Vector3 = Units.to_mm_v3(mi.global_transform * point)
			low = low.min(p_mm)
			high = high.max(p_mm)
	return AABB(low, high - low)


# ---------------------------------------------------------------------------
# 1. Clean .glb load, polycount budget, scale ~1.0, exact dimensions_mm & clearances
# ---------------------------------------------------------------------------
func _test_load_bounds_and_clearances(data: ComponentData) -> void:
	var id: String = data.id
	var expected_path: String = "res://assets/models/components/%s.glb" % id
	_check(id + ": model_path matches components/*.glb", data.model_path == expected_path)
	_check(id + ": .glb exists on disk", FileAccess.file_exists(data.model_path))

	var part: ComponentInstance = ComponentFactory.create_instance(data)
	get_root().add_child(part)
	_check(id + ": uses_glb_model == true", part.uses_glb_model)

	var glb_wrapper: Node3D = part.get_node_or_null("VisualRoot/GLBModel") as Node3D
	_check(id + ": GLBModel node present", glb_wrapper != null)
	if glb_wrapper != null and glb_wrapper.get_child_count() > 0:
		var model_root: Node3D = glb_wrapper.get_child(0) as Node3D
		_check_f(id + ": scale X ~ 1.0", model_root.scale.x, 1.0, 0.02)
		_check_f(id + ": scale Y ~ 1.0", model_root.scale.y, 1.0, 0.02)
		_check_f(id + ": scale Z ~ 1.0", model_root.scale.z, 1.0, 0.02)

	var meshes: Array[MeshInstance3D] = _get_visual_meshes(part)
	var tris: int = _count_triangles(meshes)
	var budget: int = int(MAX_TRIANGLES_BY_ID[id])
	print("  [%s] meshes=%d tris=%d (budget %d)" % [id, meshes.size(), tris, budget])
	_check("%s: polycount within budget (%d < %d)" % [id, tris, budget], tris > 0 and tris < budget)

	var world_box: AABB = _compute_world_bounds_mm(meshes)
	var dims: Vector3 = data.dimensions_mm
	_check_f(id + ": world size X matches dimensions_mm", world_box.size.x, dims.x, STRICT_DIM_TOL_MM)
	_check_f(id + ": world size Y matches dimensions_mm", world_box.size.y, dims.y, STRICT_DIM_TOL_MM)
	_check_f(id + ": world size Z matches dimensions_mm", world_box.size.z, dims.z, STRICT_DIM_TOL_MM)
	_check_f(id + ": rests flush on Y = 0.000 mm", world_box.position.y, 0.0, 0.01)
	_check_f(id + ": centered in X", world_box.position.x + world_box.size.x * 0.5, 0.0, 0.02)
	_check_f(id + ": centered in Z", world_box.position.z + world_box.size.z * 0.5, 0.0, 0.02)

	# Raw GLB mesh bounds (before normalization) within <= 0.02 mm of dimensions_mm
	var raw_box := AABB()
	for mi: MeshInstance3D in meshes:
		raw_box = raw_box.merge(mi.mesh.get_aabb()) if raw_box.has_volume() else mi.mesh.get_aabb()
	var raw_size_mm: Vector3 = Units.to_mm_v3(raw_box.size)
	_check_f(id + ": raw GLB size X exact", raw_size_mm.x, dims.x, STRICT_DIM_TOL_MM)
	_check_f(id + ": raw GLB size Y exact", raw_size_mm.y, dims.y, STRICT_DIM_TOL_MM)
	_check_f(id + ": raw GLB size Z exact", raw_size_mm.z, dims.z, STRICT_DIM_TOL_MM)

	# Part-specific geometric & clearance invariants
	if id == "relay_5v_spdt":
		var housing := part.find_child("RelayHousing", true, false) as MeshInstance3D
		var silk := part.find_child("Silkscreen", true, false) as MeshInstance3D
		_check("relay_5v_spdt: RelayHousing present", housing != null)
		_check("relay_5v_spdt: Silkscreen present", silk != null)
		if housing != null:
			var hbox: AABB = _compute_world_bounds_mm([housing])
			var max_abs_z: float = maxf(absf(hbox.position.z), absf(hbox.end.z))
			_check("relay_5v_spdt: housing |Z| <= 7.75 mm (got %.3f)" % max_abs_z, max_abs_z <= 7.755)
	elif id == "diode_1n4007":
		var body := part.find_child("BodyMesh", true, false) as MeshInstance3D
		var band := part.find_child("CathodeBand", true, false) as MeshInstance3D
		_check("diode_1n4007: BodyMesh & CathodeBand present", body != null and band != null)
		if body != null:
			var bbox: AABB = _compute_world_bounds_mm([body])
			var max_abs_x: float = maxf(absf(bbox.position.x), absf(bbox.end.x))
			_check("diode_1n4007: body |X| <= 2.78 mm (got %.3f)" % max_abs_x, max_abs_x <= 2.785)
		if band != null:
			_check("diode_1n4007: CathodeBand strictly x > 0", band.mesh.get_aabb().position.x > 0.0)
	elif id in UPRIGHT_IDS:
		var body := part.find_child("BodyMesh", true, false) as MeshInstance3D
		_check(id + ": BodyMesh present", body != null)
		if body != null:
			var bbox: AABB = _compute_world_bounds_mm([body])
			_check("%s: upright body min Y >= 11.2 mm (got %.3f)" % [id, bbox.position.y], bbox.position.y >= 11.19)
		if id == "capacitor_electrolytic":
			var silk := part.find_child("Silkscreen", true, false) as MeshInstance3D
			var cap := part.find_child("TopCap", true, false) as MeshInstance3D
			_check("capacitor_electrolytic: TopCap & Silkscreen present", cap != null and silk != null)
			if silk != null:
				var all_pos_x: bool = true
				for pt: Vector3 in silk.mesh.get_faces():
					if pt.x <= 0.0:
						all_pos_x = false
						break
				_check("capacitor_electrolytic: Silkscreen strictly x > 0 (NEG)", all_pos_x)
		elif id == "transistor_npn_2n2222":
			var silk := part.find_child("Silkscreen", true, false) as MeshInstance3D
			_check("transistor_npn_2n2222: Silkscreen present on +Z",
				silk != null and Units.to_mm(silk.mesh.get_aabb().position.z) > 2.0)
		elif id == "mosfet_n_irlz44n":
			var tab := part.find_child("HeatsinkTab", true, false) as MeshInstance3D
			var silk := part.find_child("Silkscreen", true, false) as MeshInstance3D
			_check("mosfet_n_irlz44n: HeatsinkTab & Silkscreen present", tab != null and silk != null)

	part.free()


# ---------------------------------------------------------------------------
# 2. Anti-Bloom PBR audit + Silkscreen Texture2D pixel content validation
# ---------------------------------------------------------------------------
func _check_texture_has_real_ink(tag: String, tex: Texture2D) -> void:
	_check(tag + ": Texture2D is valid", tex != null)
	if tex == null:
		return
	var sz: Vector2 = tex.get_size()
	_check("%s: texture dimensions >= 256x256 (got %dx%d)" % [tag, int(sz.x), int(sz.y)],
		int(sz.x) >= 256 and int(sz.y) >= 256)
	var img: Image = tex.get_image()
	_check(tag + ": texture returns valid Image", img != null and not img.is_empty())
	if img == null or img.is_empty():
		return
	if img.is_compressed():
		var err: Error = img.decompress()
		_check(tag + ": compressed texture decompressed cleanly", err == OK)
		if err != OK:
			return
	# Sample a dense grid across the image to verify non-uniform real silkscreen ink
	var iw: int = img.get_width()
	var ih: int = img.get_height()
	var step_x: int = maxi(1, iw / 64)
	var step_y: int = maxi(1, ih / 64)
	var min_lum: float = 1.0
	var max_lum: float = 0.0
	var distinct_pixels: int = 0
	var first_col: Color = img.get_pixel(0, 0)
	var total_samples: int = 0
	for y: int in range(0, ih, step_y):
		for x: int in range(0, iw, step_x):
			var c: Color = img.get_pixel(x, y)
			var lum: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			min_lum = minf(min_lum, lum)
			max_lum = maxf(max_lum, lum)
			if absf(c.r - first_col.r) + absf(c.g - first_col.g) + absf(c.b - first_col.b) > 0.15:
				distinct_pixels += 1
			total_samples += 1
	var contrast: float = max_lum - min_lum
	var ink_ratio: float = float(distinct_pixels) / maxf(1.0, float(total_samples))
	print("    [tex] %s %dx%d lum=[%.3f..%.3f] contrast=%.3f ink_ratio=%.3f" % [
		tag, iw, ih, min_lum, max_lum, contrast, ink_ratio
	])
	_check("%s: non-uniform pixel content (contrast=%.3f >= 0.25)" % [tag, contrast], contrast >= 0.25)
	_check("%s: meaningful silkscreen ink coverage (ratio=%.3f >= 0.015)" % [tag, ink_ratio], ink_ratio >= 0.015)


func _test_pbr_and_silkscreen_textures(data: ComponentData) -> void:
	var id: String = data.id
	var part: ComponentInstance = ComponentFactory.create_instance(data)
	get_root().add_child(part)

	var textured_surfaces: int = 0
	for mi: MeshInstance3D in _get_visual_meshes(part):
		for s: int in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as StandardMaterial3D
			var tag: String = "%s/%s[%d]" % [id, mi.name, s]
			_check(tag + ": StandardMaterial3D present", mat != null)
			if mat == null:
				continue
			_check(tag + ": emission disabled", not mat.emission_enabled)
			_check(tag + ": no NoiseTexture2D albedo", not (mat.albedo_texture is NoiseTexture2D))
			_check(tag + ": no NoiseTexture2D normal", not (mat.normal_texture is NoiseTexture2D))
			_check(tag + ": opaque (burnout overlay compatible, no alpha sticker)",
				mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)

			var max_ch: float = maxf(mat.albedo_color.r, maxf(mat.albedo_color.g, mat.albedo_color.b))
			_check("%s: albedo max channel < 0.90 (got %.3f)" % [tag, max_ch], max_ch < 0.90)
			_check("%s: metallic <= 0.65 (got %.3f)" % [tag, mat.metallic], mat.metallic <= 0.65)
			_check("%s: roughness >= 0.55 (got %.3f)" % [tag, mat.roughness], mat.roughness >= 0.55)

			if mat.metallic > 0.2:
				_check("%s: metallic surface roughness >= 0.55 (got %.3f)" % [tag, mat.roughness],
					mat.roughness >= 0.55)

			if mat.albedo_texture != null:
				textured_surfaces += 1
				_check("%s: silkscreen surface matte (roughness >= 0.65, got %.3f)" % [tag, mat.roughness],
					mat.roughness >= 0.65)
				_check("%s: silkscreen surface non-metallic (metallic == 0.0, got %.3f)" % [tag, mat.metallic],
					is_zero_approx(mat.metallic))
				_check_texture_has_real_ink(tag, mat.albedo_texture)

	var expected_tex: int = int(EXPECTED_TEX_COUNT_BY_ID[id])
	_check_eq(id + ": expected silkscreen texture surface count", textured_surfaces, expected_tex)
	part.free()


# ---------------------------------------------------------------------------
# 3. Two-instance burnout material & texture isolation across all 7 models
# ---------------------------------------------------------------------------
func _snapshot_materials(meshes: Array[MeshInstance3D]) -> Array[Dictionary]:
	var snap: Array[Dictionary] = []
	for mi: MeshInstance3D in meshes:
		for s: int in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as StandardMaterial3D
			snap.append({
				"albedo": mat.albedo_color,
				"roughness": mat.roughness,
				"metallic": mat.metallic,
				"emission_enabled": mat.emission_enabled,
				"tex_id": mat.albedo_texture.get_instance_id() if mat.albedo_texture != null else 0,
			})
	return snap


func _test_two_instance_burnout_isolation(data: ComponentData) -> void:
	var id: String = data.id
	var inst1: ComponentInstance = ComponentFactory.create_instance(data, false, id + "_burn_1")
	var inst2: ComponentInstance = ComponentFactory.create_instance(data, false, id + "_burn_2")
	get_root().add_child(inst1)
	get_root().add_child(inst2)
	inst1.set_position_mm(Vector3(-90.0, MAT_Y_MM, 0.0))
	inst2.set_position_mm(Vector3(90.0, MAT_Y_MM, 0.0))

	var meshes1: Array[MeshInstance3D] = _get_visual_meshes(inst1)
	var meshes2: Array[MeshInstance3D] = _get_visual_meshes(inst2)
	var before2: Array[Dictionary] = _snapshot_materials(meshes2)

	inst1.show_heat({
		"stage": ThermalModel.Stage.BURNED_OUT,
		"temperature_c": ThermalModel.BURNOUT_C,
		"overheat_ratio": 3.0,
		"is_burned_out": true,
		"burnout_reason": "GLB model isolation check",
		"hot_pins": PackedStringArray(),
		"burned_pins": PackedStringArray(),
	})

	_check(id + ": inst1 charred on burnout", inst1.get_heat_effects() != null and inst1.get_heat_effects().is_charred)
	_check(id + ": inst1 every mesh gets soot overlay",
		meshes1.all(func(m: MeshInstance3D) -> bool: return m.material_overlay != null))
	_check(id + ": inst2 unaffected (no HeatEffects)", inst2.get_heat_effects() == null)
	_check(id + ": inst2 every mesh stays clean",
		meshes2.all(func(m: MeshInstance3D) -> bool: return m.material_overlay == null and m.material_override == null))
	_check_eq(id + ": shared GLB materials & textures untouched on inst2", _snapshot_materials(meshes2), before2)

	inst1.reset_simulation_visuals()
	_check(id + ": inst1 HeatEffects cleared on reset", inst1.get_heat_effects() == null)
	_check(id + ": inst1 overlays cleared on reset",
		meshes1.all(func(m: MeshInstance3D) -> bool: return m.material_overlay == null))
	_check_eq(id + ": inst1 materials & textures intact after reset", _snapshot_materials(meshes1), before2)

	inst1.free()
	inst2.free()


# ---------------------------------------------------------------------------
# 4. CREDITS.md completeness & public-facing hygiene
# ---------------------------------------------------------------------------
func _test_credits_md() -> void:
	var path: String = "res://CREDITS.md"
	_check("CREDITS.md exists", FileAccess.file_exists(path))
	var text: String = FileAccess.get_file_as_string(path)
	_check("CREDITS.md non-empty", text.length() > 200)

	for id: String in ALL_IDS:
		var rel: String = "assets/models/components/%s.glb" % id
		_check("CREDITS.md documents " + rel, text.contains(rel))

	# Preserve existing third-party attributions
	for required: String in [
		"assets/models/boards/esp32_wroom_32.glb",
		"CC BY 4.0",
		"assets/models/boards/esp32_c3_supermini.glb",
		"assets/models/components/breadboard_830.glb",
		"CC0 1.0",
		"Scott Buckley",
		"Adafruit",
		"Godot Engine",
	]:
		_check("CREDITS.md preserves attribution: " + required, text.contains(required))

	# Strictly public-facing: zero internal AI/agent/prompt references
	var lower: String = text.to_lower()
	for forbidden: String in [
		"gemini", "claude", "openai", "chatgpt", "copilot", "anthropic",
		"llm", "ai-generated", "ai agent", "agentic", "prompt",
	]:
		_check("CREDITS.md has no internal reference '%s'" % forbidden, not lower.contains(forbidden))
	var re_ai := RegEx.new()
	re_ai.compile("\\b(ai|agent|agents)\\b")
	_check("CREDITS.md has no standalone AI/agent word", re_ai.search(lower) == null)
