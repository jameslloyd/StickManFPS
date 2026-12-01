class_name ArenaBuilder
extends RefCounted

const ARENA_LENGTH: float = 36.0
const ARENA_WIDTH: float = 28.0
const ARENA_HEIGHT: float = 8.0
const WALL_THICKNESS: float = 1.0

static func build_arena(parent: Node3D, is_headless: bool) -> Dictionary:
	var arena_root := Node3D.new()
	arena_root.name = "Arena"
	parent.add_child(arena_root)

	# 1. WorldEnvironment with photorealistic lighting (SDFGI, SSR, SSIL, SSAO, Volumetric Fog, ACES Glow)
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.018, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_BG
	env.ambient_light_color = Color(0.06, 0.08, 0.12)
	env.ambient_light_energy = 0.6

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.tonemap_white = 6.0

	if not is_headless:
		env.ssr_enabled = true
		env.ssr_max_steps = 32
		env.ssr_fade_in = 0.15
		env.ssr_fade_out = 2.0
		env.ssr_depth_tolerance = 0.2

		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 2.2
		env.ssao_power = 1.5

		env.ssil_enabled = true
		env.ssil_radius = 5.0
		env.ssil_intensity = 1.35

		env.sdfgi_enabled = true
		env.sdfgi_use_occlusion = true
		env.sdfgi_bounce_feedback = 0.85
		env.sdfgi_cascades = 2
		env.sdfgi_min_cell_size = 0.35
		env.sdfgi_energy = 1.25

		env.glow_enabled = true
		env.set_glow_level(0, 0.35)
		env.set_glow_level(1, 0.55)
		env.set_glow_level(2, 0.45)
		env.set_glow_level(3, 0.25)
		env.set_glow_level(4, 0.12)
		env.glow_intensity = 0.42
		env.glow_strength = 0.82
		env.glow_bloom = 0.03
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
		env.glow_hdr_threshold = 1.35

		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.012
		env.volumetric_fog_albedo = Color(0.55, 0.7, 0.9)
		env.volumetric_fog_emission = Color(0.01, 0.015, 0.025)
		env.volumetric_fog_anisotropy = 0.65

	world_env.environment = env
	arena_root.add_child(world_env)

	# 2. High-detail procedural PBR materials
	var floor_mat := _make_pbr_material(
		Color(0.08, 0.09, 0.11),
		0.38,
		0.14,
		0.035,
		42,
		Vector3(24.0, 24.0, 24.0)
	)
	var wall_mat := _make_pbr_material(
		Color(0.11, 0.12, 0.145),
		0.22,
		0.32,
		0.025,
		107,
		Vector3(16.0, 8.0, 16.0)
	)
	var ceiling_mat := _make_pbr_material(
		Color(0.05, 0.055, 0.07),
		0.45,
		0.28,
		0.02,
		211,
		Vector3(18.0, 18.0, 18.0)
	)
	var obstacle_dark_mat := _make_pbr_material(
		Color(0.13, 0.145, 0.175),
		0.35,
		0.20,
		0.03,
		309,
		Vector3(6.0, 6.0, 6.0)
	)
	var obstacle_slate_mat := _make_pbr_material(
		Color(0.17, 0.185, 0.215),
		0.28,
		0.24,
		0.025,
		419,
		Vector3(5.0, 5.0, 5.0)
	)

	# 3. Room shell: Floor, Ceiling, 4 Outer Walls
	_add_static_box(
		arena_root,
		"Floor",
		Vector3(ARENA_LENGTH + 2.0, 1.0, ARENA_WIDTH + 2.0),
		Vector3(0.0, -0.5, 0.0),
		floor_mat
	)
	_add_static_box(
		arena_root,
		"Ceiling",
		Vector3(ARENA_LENGTH + 2.0, 1.0, ARENA_WIDTH + 2.0),
		Vector3(0.0, ARENA_HEIGHT + 0.5, 0.0),
		ceiling_mat
	)
	# North & South walls (along X)
	_add_static_box(
		arena_root,
		"WallNorth",
		Vector3(ARENA_LENGTH + 2.0, ARENA_HEIGHT, WALL_THICKNESS),
		Vector3(0.0, ARENA_HEIGHT * 0.5, -ARENA_WIDTH * 0.5 - WALL_THICKNESS * 0.5),
		wall_mat
	)
	_add_static_box(
		arena_root,
		"WallSouth",
		Vector3(ARENA_LENGTH + 2.0, ARENA_HEIGHT, WALL_THICKNESS),
		Vector3(0.0, ARENA_HEIGHT * 0.5, ARENA_WIDTH * 0.5 + WALL_THICKNESS * 0.5),
		wall_mat
	)
	# East & West walls (along Z)
	_add_static_box(
		arena_root,
		"WallEast",
		Vector3(WALL_THICKNESS, ARENA_HEIGHT, ARENA_WIDTH),
		Vector3(ARENA_LENGTH * 0.5 + WALL_THICKNESS * 0.5, ARENA_HEIGHT * 0.5, 0.0),
		wall_mat
	)
	_add_static_box(
		arena_root,
		"WallWest",
		Vector3(WALL_THICKNESS, ARENA_HEIGHT, ARENA_WIDTH),
		Vector3(-ARENA_LENGTH * 0.5 - WALL_THICKNESS * 0.5, ARENA_HEIGHT * 0.5, 0.0),
		wall_mat
	)

	# Structural wall columns and skirting beams for architectural realism
	for ix in range(-2, 3):
		var col_x: float = float(ix) * 7.5
		_add_static_box(
			arena_root,
			"NorthPilaster_%d" % ix,
			Vector3(0.7, ARENA_HEIGHT, 0.6),
			Vector3(col_x, ARENA_HEIGHT * 0.5, -ARENA_WIDTH * 0.5 + 0.3),
			obstacle_dark_mat
		)
		_add_static_box(
			arena_root,
			"SouthPilaster_%d" % ix,
			Vector3(0.7, ARENA_HEIGHT, 0.6),
			Vector3(col_x, ARENA_HEIGHT * 0.5, ARENA_WIDTH * 0.5 - 0.3),
			obstacle_dark_mat
		)

	# 4. Roof Neon Strip Lights (15 high-output linear neon strip fixtures across the ceiling)
	var ceiling_lights: Array = _build_ceiling_neon_strips(arena_root)

	# 5. Simple Geometric Arena Obstacles (clean brutalist cover blocks, monoliths, low barriers, ramps)
	_build_obstacles(arena_root, obstacle_dark_mat, obstacle_slate_mat)

	# 6. Reflection Probes for photorealistic bounce & mirror-like floor sheen
	if not is_headless:
		var probe_positions := [
			Vector3(0.0, 2.5, 0.0),
			Vector3(-10.0, 2.5, 0.0),
			Vector3(10.0, 2.5, 0.0)
		]
		for i in range(probe_positions.size()):
			var probe := ReflectionProbe.new()
			probe.name = "ReflectionProbe_%d" % i
			probe.position = probe_positions[i]
			probe.size = Vector3(22.0, ARENA_HEIGHT + 2.0, ARENA_WIDTH + 2.0)
			probe.box_projection = true
			probe.interior = true
			probe.intensity = 0.95
			probe.update_mode = ReflectionProbe.UPDATE_ONCE
			arena_root.add_child(probe)

	# 7. Spawn points around the arena
	var spawns: Array[Transform3D] = [
		_make_spawn(Vector3(0.0, 0.1, 10.5), Vector3(0.0, 0.0, 0.0)),
		_make_spawn(Vector3(-4.2, 0.1, 1.5), Vector3(0.0, 0.1, 10.0)),
		_make_spawn(Vector3(3.8, 0.1, -1.5), Vector3(0.0, 0.1, 10.0)),
		_make_spawn(Vector3(-11.5, 0.1, -8.5), Vector3(0.0, 0.1, 0.0)),
		_make_spawn(Vector3(11.5, 0.1, -8.5), Vector3(0.0, 0.1, 0.0)),
		_make_spawn(Vector3(-12.0, 0.1, 8.0), Vector3(0.0, 0.1, 0.0)),
		_make_spawn(Vector3(12.0, 0.1, 8.0), Vector3(0.0, 0.1, 0.0)),
		_make_spawn(Vector3(0.0, 0.1, -10.5), Vector3(0.0, 0.1, 0.0))
	]

	return {
		"root": arena_root,
		"environment": env,
		"spawns": spawns,
		"ceiling_lights": ceiling_lights
	}

static func apply_graphics_quality(env: Environment, viewport: Viewport, level: String) -> void:
	if env == null or viewport == null:
		return
	match level:
		"PERFORMANCE":
			env.sdfgi_enabled = false
			env.ssr_enabled = false
			env.ssil_enabled = false
			env.ssao_enabled = true
			env.volumetric_fog_enabled = false
			env.glow_enabled = true
			viewport.msaa_3d = Viewport.MSAA_DISABLED
		"ULTRA":
			env.sdfgi_enabled = true
			env.sdfgi_cascades = 4
			env.sdfgi_min_cell_size = 0.25
			env.ssr_enabled = true
			env.ssr_max_steps = 64
			env.ssil_enabled = true
			env.ssao_enabled = true
			env.volumetric_fog_enabled = true
			env.glow_enabled = true
			viewport.msaa_3d = Viewport.MSAA_4X
		_: # BALANCED
			env.sdfgi_enabled = true
			env.sdfgi_cascades = 2
			env.sdfgi_min_cell_size = 0.35
			env.ssr_enabled = true
			env.ssr_max_steps = 32
			env.ssil_enabled = true
			env.ssao_enabled = true
			env.volumetric_fog_enabled = true
			env.glow_enabled = true
			viewport.msaa_3d = Viewport.MSAA_2X

static func _build_ceiling_neon_strips(arena_root: Node3D) -> Array:
	var lights_root := Node3D.new()
	lights_root.name = "CeilingNeonStrips"
	arena_root.add_child(lights_root)

	var housing_mat := StandardMaterial3D.new()
	housing_mat.albedo_color = Color(0.04, 0.045, 0.055)
	housing_mat.metallic = 0.75
	housing_mat.roughness = 0.22

	# 3 rows (Z = -8.5, 0.0, +8.5) x 5 columns (X = -12.8, -6.4, 0.0, +6.4, +12.8) = 15 ceiling neon strips
	var row_z := [-8.5, 0.0, 8.5]
	var col_x := [-12.8, -6.4, 0.0, 6.4, 12.8]
	var row_colors := [
		Color(0.50, 0.90, 1.0),   # Cool Ice Cyan
		Color(0.88, 0.94, 1.0),   # Studio Daylight Blue-White
		Color(0.80, 0.60, 1.0)    # Electric Violet
	]

	var shared_tube_mesh := BoxMesh.new()
	shared_tube_mesh.size = Vector3(4.8, 0.10, 0.28)
	var shared_rod_mesh := BoxMesh.new()
	shared_rod_mesh.size = Vector3(4.75, 0.045, 0.045)

	var ceiling_lights: Array = []
	var strip_idx: int = 0
	for rz_i in range(row_z.size()):
		var z_pos: float = row_z[rz_i]
		var strip_color: Color = row_colors[rz_i]

		# Continuous ceiling baffle channel along X
		var channel := MeshInstance3D.new()
		channel.name = "CeilingChannel_%d" % rz_i
		var channel_box := BoxMesh.new()
		channel_box.size = Vector3(ARENA_LENGTH - 1.5, 0.22, 0.58)
		channel.mesh = channel_box
		channel.material_override = housing_mat
		channel.position = Vector3(0.0, ARENA_HEIGHT - 0.11, z_pos)
		lights_root.add_child(channel)

		for cx_i in range(col_x.size()):
			var x_pos: float = col_x[cx_i]
			strip_idx += 1

			var neon_mat := StandardMaterial3D.new()
			neon_mat.albedo_color = strip_color.lightened(0.45)
			neon_mat.emission_enabled = true
			neon_mat.emission = strip_color
			neon_mat.emission_energy_multiplier = 4.5
			neon_mat.roughness = 0.08

			# Glowing Neon Strip Tube (shared BoxMesh for GPU batching)
			var tube := MeshInstance3D.new()
			tube.name = "NeonStrip_%d" % strip_idx
			tube.mesh = shared_tube_mesh
			tube.material_override = neon_mat
			tube.position = Vector3(x_pos, ARENA_HEIGHT - 0.22, z_pos)
			tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lights_root.add_child(tube)

			# Twin parallel neon rods inside each fixture for crisp specular reflections on the floor
			for side in [-0.11, 0.11]:
				var rod := MeshInstance3D.new()
				rod.mesh = shared_rod_mesh
				rod.material_override = neon_mat
				rod.position = Vector3(x_pos, ARENA_HEIGHT - 0.27, z_pos + side)
				rod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				lights_root.add_child(rod)

			# Downward Photorealistic Area-like SpotLight3D from the strip
			var spot := SpotLight3D.new()
			spot.name = "NeonSpot_%d" % strip_idx
			spot.position = Vector3(x_pos, ARENA_HEIGHT - 0.32, z_pos)
			spot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			spot.light_color = strip_color
			spot.light_energy = 3.2
			spot.light_indirect_energy = 1.6
			spot.light_volumetric_fog_energy = 1.4
			spot.light_size = 0.65
			spot.spot_range = 16.0
			spot.spot_angle = 68.0
			spot.spot_attenuation = 1.15
			spot.shadow_enabled = (cx_i % 2 == 0) or (rz_i == 1 and cx_i == 2)
			spot.shadow_blur = 1.6
			spot.shadow_bias = 0.03
			lights_root.add_child(spot)

			# Soft upper bounce OmniLight3D so the ceiling itself and upper walls receive realistic spill
			var fill: OmniLight3D = null
			if cx_i % 2 == 0:
				fill = OmniLight3D.new()
				fill.name = "CeilingBounce_%d" % strip_idx
				fill.position = Vector3(x_pos, ARENA_HEIGHT - 0.65, z_pos)
				fill.light_color = strip_color
				fill.light_energy = 0.95
				fill.omni_range = 11.0
				fill.omni_attenuation = 1.2
				fill.shadow_enabled = false
				lights_root.add_child(fill)

			ceiling_lights.append({
				"material": neon_mat,
				"spot": spot,
				"bounce": fill,
				"row": rz_i,
				"col": cx_i,
				"phase": float(rz_i) * 1.25 + float(cx_i) * 0.58
			})

	return ceiling_lights

static func _build_obstacles(
	arena_root: Node3D,
	dark_mat: StandardMaterial3D,
	slate_mat: StandardMaterial3D
) -> void:
	var obs_root := Node3D.new()
	obs_root.name = "Obstacles"
	arena_root.add_child(obs_root)

	# Subtle metallic trim material for obstacle bases
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.05, 0.055, 0.065)
	trim_mat.metallic = 0.65
	trim_mat.roughness = 0.18

	# Central twin monolith pillars (creating a clear sightline down the center with flanking cover)
	_add_cover_block(obs_root, "CenterPillarWest", Vector3(2.4, 4.2, 2.4), Vector3(-5.2, 2.1, 0.0), dark_mat, trim_mat)
	_add_cover_block(obs_root, "CenterPillarEast", Vector3(2.4, 4.2, 2.4), Vector3(5.2, 2.1, 0.0), dark_mat, trim_mat)

	# Low waist-high central cover divider blocks
	_add_cover_block(obs_root, "CenterLowBarrierNorth", Vector3(4.2, 1.25, 0.9), Vector3(0.0, 0.625, -4.5), slate_mat, trim_mat)
	_add_cover_block(obs_root, "CenterLowBarrierSouth", Vector3(4.2, 1.25, 0.9), Vector3(0.0, 0.625, 4.8), slate_mat, trim_mat)

	# 4 Quadrant L-shaped tactical cover walls
	var quad_signs := [
		Vector2(-1.0, -1.0),
		Vector2(1.0, -1.0),
		Vector2(-1.0, 1.0),
		Vector2(1.0, 1.0)
	]
	for i in range(quad_signs.size()):
		var qs: Vector2 = quad_signs[i]
		var bx: float = qs.x * 10.2
		var bz: float = qs.y * 6.2
		_add_cover_block(
			obs_root,
			"QuadWallA_%d" % i,
			Vector3(3.6, 2.4, 1.1),
			Vector3(bx, 1.2, bz),
			slate_mat,
			trim_mat
		)
		_add_cover_block(
			obs_root,
			"QuadWallB_%d" % i,
			Vector3(1.1, 2.4, 3.2),
			Vector3(bx - qs.x * 1.25, 1.2, bz - qs.y * 1.5),
			dark_mat,
			trim_mat
		)

	# Flanking elevated platforms along West and East sides
	_add_cover_block(obs_root, "WestPlatform", Vector3(3.5, 1.4, 8.0), Vector3(-14.2, 0.7, 0.0), dark_mat, trim_mat)
	_add_cover_block(obs_root, "EastPlatform", Vector3(3.5, 1.4, 8.0), Vector3(14.2, 0.7, 0.0), dark_mat, trim_mat)

	# Stepping blocks onto the platforms
	_add_cover_block(obs_root, "WestStepNorth", Vector3(2.2, 0.7, 2.0), Vector3(-14.2, 0.35, -5.0), slate_mat, trim_mat)
	_add_cover_block(obs_root, "WestStepSouth", Vector3(2.2, 0.7, 2.0), Vector3(-14.2, 0.35, 5.0), slate_mat, trim_mat)
	_add_cover_block(obs_root, "EastStepNorth", Vector3(2.2, 0.7, 2.0), Vector3(14.2, 0.35, -5.0), slate_mat, trim_mat)
	_add_cover_block(obs_root, "EastStepSouth", Vector3(2.2, 0.7, 2.0), Vector3(14.2, 0.35, 5.0), slate_mat, trim_mat)

	# North & South end-zone monoliths
	_add_cover_block(obs_root, "NorthBunker", Vector3(5.6, 2.2, 1.5), Vector3(0.0, 1.1, -9.2), dark_mat, trim_mat)
	_add_cover_block(obs_root, "SouthBunker", Vector3(3.2, 1.1, 1.2), Vector3(-5.8, 0.55, 8.2), slate_mat, trim_mat)
	_add_cover_block(obs_root, "SouthBunkerEast", Vector3(3.2, 1.1, 1.2), Vector3(5.8, 0.55, 8.2), slate_mat, trim_mat)

static func _add_cover_block(
	parent: Node3D,
	block_name: String,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	trim_mat: Material
) -> void:
	_add_static_box(parent, block_name, size, pos, mat)
	# Base plinth trim for architectural realism and contact shadow definition
	var plinth := MeshInstance3D.new()
	plinth.name = block_name + "_Plinth"
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(size.x + 0.08, 0.12, size.z + 0.08)
	plinth.mesh = pmesh
	plinth.material_override = trim_mat
	plinth.position = Vector3(pos.x, 0.06, pos.z)
	parent.add_child(plinth)

static func _add_static_box(
	parent: Node3D,
	box_name: String,
	size: Vector3,
	pos: Vector3,
	mat: Material
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = pos

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_inst.mesh = box_mesh
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)

	parent.add_child(body)
	return body

static func _make_pbr_material(
	albedo: Color,
	metallic: float,
	roughness: float,
	normal_strength: float,
	seed_val: int,
	uv_scale: Vector3
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	mat.metallic_specular = 0.65
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.25
	mat.clearcoat_roughness = 0.18

	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.045
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3

	var normal_tex := NoiseTexture2D.new()
	normal_tex.width = 256
	normal_tex.height = 256
	normal_tex.seamless = true
	normal_tex.as_normal_map = true
	normal_tex.bump_strength = 3.5
	normal_tex.noise = noise

	mat.normal_enabled = true
	mat.normal_scale = normal_strength * 8.0
	mat.normal_texture = normal_tex
	mat.uv1_scale = uv_scale
	mat.uv1_triplanar = true
	return mat

static func _make_spawn(pos: Vector3, look_target: Vector3) -> Transform3D:
	var t := Transform3D()
	t.origin = pos
	var dir := (look_target - pos)
	dir.y = 0.0
	if dir.length_squared() > 0.001:
		t = t.looking_at(pos + dir.normalized(), Vector3.UP)
	return t
