extends Node3D

const FRAG_LIMIT: int = 15
const MATCH_TIME_LIMIT: float = 300.0
const DEFAULT_PORT: int = 7777
const MAX_PEERS: int = 8

var is_headless: bool = false
var screenshot_path: String = ""
var self_test_path: String = ""
var frame_counter: int = 0

var arena_data: Dictionary = {}
var spawns: Array[Transform3D] = []
var ceiling_lights: Array = []
var ceiling_light_time: float = 0.0
var fighters_root: Node3D
var effects_root: Node3D

var local_player: StickFighter = null
var fighters: Dictionary = {} # fighter_id -> StickFighter
var active_tracers: Array[Dictionary] = []

# Spectate Mode state
var is_spectate_mode: bool = false
var spectate_free_fly: bool = false
var spectate_target_id: int = -1
var spectator_camera: Camera3D = null
var spectator_yaw: float = 0.0
var spectator_pitch: float = -0.22
var spectator_orbit_yaw_offset: float = 0.0
var spectator_panel: PanelContainer = null
var spectator_info_label: Label = null

# Ceiling neon color cycle palette (slowly shifts across the 15 ceiling fixtures)
const CEILING_CYCLE_COLORS: Array[Color] = [
	Color(0.45, 0.92, 1.0),   # Cool Ice Cyan
	Color(0.86, 0.94, 1.0),   # Studio Daylight Blue-White
	Color(0.76, 0.56, 1.0),   # Electric Violet
	Color(1.0, 0.48, 0.86),   # Neon Rose Magenta
	Color(0.42, 0.98, 0.80)   # Aqua Mint
]

# Match state
var match_time_remaining: float = MATCH_TIME_LIMIT
var match_over: bool = false
var match_winner_name: String = ""
var net_status_text: String = "SOLO + LAN READY (4 NEON BOTS)"
var is_multiplayer_active: bool = false

# HUD nodes
var hud_layer: CanvasLayer
var hud_root: Control
var health_label: Label
var health_bar: ProgressBar
var armour_label: Label
var armour_bar: ProgressBar
var ammo_label: Label
var weapon_state_label: Label
var score_header_label: Label
var timer_label: Label
var net_status_label: Label
var kill_feed_vbox: VBoxContainer
var crosshair_root: Control
var ads_zoom_label: Label
var banner_label: Label

# Scoreboard & Multiplayer Overlay
var overlay_panel: PanelContainer
var scoreboard_vbox: VBoxContainer
var ip_input: LineEdit
var port_input: LineEdit
var arena_env: Environment
var graphics_quality: String = "BALANCED"
var graphics_btn: Button
var gpu_info_label: Label

# Self-test state
var self_test_start_pos: Vector3 = Vector3.ZERO
var self_test_move_distance: float = 0.0
var self_test_target_bot: StickFighter = null

const NEON_PALETTE: Array[Color] = [
	Color(0.05, 0.95, 1.0),   # Electric Cyan (Local Player)
	Color(1.0, 0.12, 0.68),   # Neon Magenta
	Color(0.25, 1.0, 0.18),   # Laser Lime
	Color(1.0, 0.52, 0.05),   # Solar Orange
	Color(0.68, 0.22, 1.0),   # Ultraviolet
	Color(1.0, 0.92, 0.10),   # Cyber Yellow
	Color(0.0, 1.0, 0.62),    # Mint Plasma
	Color(1.0, 0.20, 0.25)    # Crimson Neon
]

const BOT_NAMES: Array[String] = [
	"VORTEX-X",
	"PRISM-7",
	"SPECTRA-9",
	"NOVA-K",
	"LUX-ZERO",
	"ION-PULSE"
]

func _init() -> void:
	_parse_cli_args()

func _parse_cli_args() -> void:
	var all_args: PackedStringArray = OS.get_cmdline_args()
	for uarg in OS.get_cmdline_user_args():
		all_args.append(uarg)

	for i in range(all_args.size()):
		var arg := all_args[i]
		if arg == "--screenshot" and i + 1 < all_args.size():
			screenshot_path = all_args[i + 1]
		elif arg.begins_with("--screenshot="):
			screenshot_path = arg.substr("--screenshot=".length())
		elif arg == "--self-test" and i + 1 < all_args.size():
			self_test_path = all_args[i + 1]
		elif arg.begins_with("--self-test="):
			self_test_path = arg.substr("--self-test=".length())

func _ready() -> void:
	is_headless = DisplayServer.get_name() == "headless"
	OS.low_processor_usage_mode = false

	if screenshot_path != "" and not is_headless:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		if OS.get_name() == "Windows":
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, false)

	# 1. Build 3D Arena with simple geometry obstacles, roof neon strip lights, and photorealistic lighting
	arena_data = ArenaBuilder.build_arena(self, is_headless)
	arena_env = arena_data.get("environment", null)
	spawns = arena_data["spawns"]
	ceiling_lights = arena_data.get("ceiling_lights", [])

	fighters_root = Node3D.new()
	fighters_root.name = "Fighters"
	add_child(fighters_root)

	effects_root = Node3D.new()
	effects_root.name = "Effects"
	add_child(effects_root)

	# Dedicated spectator camera (supports fighter-follow orbit and free-fly arena view)
	spectator_camera = Camera3D.new()
	spectator_camera.name = "SpectatorCamera"
	spectator_camera.fov = 82.0
	spectator_camera.near = 0.05
	spectator_camera.far = 250.0
	spectator_camera.current = false
	spectator_camera.position = Vector3(0.0, 4.2, 12.0)
	add_child(spectator_camera)

	# 2. Build HUD & Multiplayer Lobby UI
	_build_hud()

	# 3. Spawn Local Player + 4 Glowing Neon Stick Figure Bots
	_start_local_match()

	# 4. Configure special startup modes
	if screenshot_path != "":
		_setup_screenshot_scene()
	elif self_test_path != "":
		_setup_self_test_scene()
	elif not is_headless:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Connect multiplayer signals
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)

func _start_local_match() -> void:
	for child in fighters_root.get_children():
		child.queue_free()
	fighters.clear()

	match_time_remaining = MATCH_TIME_LIMIT
	match_over = false
	match_winner_name = ""

	# Spawn local player at spawn 0
	local_player = _spawn_fighter(1, "PLAYER-1", NEON_PALETTE[0], true, false, spawns[0])

	# Spawn 4 computer stick-figure fighters
	for b_idx in range(4):
		var bot_id := 100 + b_idx
		var b_name := BOT_NAMES[b_idx % BOT_NAMES.size()]
		var b_color := NEON_PALETTE[(b_idx + 1) % NEON_PALETTE.size()]
		var sp := spawns[(b_idx + 1) % spawns.size()]
		_spawn_fighter(bot_id, b_name, b_color, false, true, sp)

func _spawn_fighter(
	id: int,
	p_name: String,
	p_color: Color,
	is_local: bool,
	is_bot: bool,
	spawn_xform: Transform3D,
	is_remote: bool = false
) -> StickFighter:
	var f := StickFighter.new()
	f.setup_fighter(id, p_name, p_color, is_local, is_bot, is_remote)
	fighters_root.add_child(f)
	f.respawn_at(spawn_xform)
	f.fired_shot.connect(_on_fighter_fired_shot)
	f.died.connect(_on_fighter_died)
	f.damaged.connect(_on_fighter_damaged)
	fighters[id] = f
	return f

func _setup_screenshot_scene() -> void:
	# Stage a clear, dramatic combat view showing:
	# - The large room with simple geometry obstacles and specular reflective floor
	# - The roof neon strip lights glowing overhead
	# - Multiple glowing neon stick figures holding rifles and exchanging glowing laser fire
	for f_id in fighters.keys():
		var f: StickFighter = fighters[f_id]
		f.bot_combat_enabled = false
		f.invuln_timer = 999.0

	if is_instance_valid(local_player):
		local_player.scripted_input_active = true
		local_player.global_position = Vector3(0.0, 0.05, 11.2)
		local_player.yaw = 0.0
		local_player.pitch = deg_to_rad(2.5)
		local_player.rotation.y = 0.0

	# Position Bot 1 (Electric Magenta) right-center in an athletic running stride with human knee lift and forward lean
	if fighters.has(100):
		var b1: StickFighter = fighters[100]
		b1.global_position = Vector3(2.15, 0.05, 4.2)
		b1.yaw = deg_to_rad(28.0)
		b1.pitch = deg_to_rad(-2.0)
		b1.rotation.y = b1.yaw
		b1.scripted_input_active = true
		b1.pose_locked = true
		b1.apply_human_pose(0.65, 1.35, 0.85, 0.0, 0.0, 0.0, 0.15, 1.15)

	# Position Bot 2 (Laser Lime) left-center in a deep tactical human crouch aiming back at Bot 1
	if fighters.has(101):
		var b2: StickFighter = fighters[101]
		b2.global_position = Vector3(-2.35, 0.05, 3.0)
		b2.yaw = deg_to_rad(-36.0)
		b2.pitch = deg_to_rad(3.0)
		b2.rotation.y = b2.yaw
		b2.is_crouching = true
		b2.crouch_blend = 1.0
		b2.scripted_input_active = true
		b2.pose_locked = true
		b2.apply_human_pose(-0.45, 0.45, 0.0, 1.0, 0.0, 0.0, -0.25, 0.35)

	# Position Bot 3 (Solar Orange) further back mid-jump between the central pillars
	if fighters.has(102):
		var b3: StickFighter = fighters[102]
		b3.global_position = Vector3(0.15, 0.62, -2.2)
		b3.yaw = deg_to_rad(8.0)
		b3.pitch = deg_to_rad(-4.0)
		b3.rotation.y = b3.yaw
		b3.air_blend = 1.0
		b3.scripted_input_active = true
		b3.is_remote_peer = true
		b3.pose_locked = true
		b3.apply_human_pose(0.35, 1.0, 0.5, 0.0, 1.0, 4.2, 0.0, 0.85)

	# Spawn persistent showcase neon laser tracers so the action is visible in the screenshot
	_spawn_laser_tracer(
		Vector3(1.9, 1.35, 3.8),
		Vector3(-2.2, 1.32, 3.0),
		NEON_PALETTE[1],
		15.0
	)
	_spawn_laser_tracer(
		Vector3(-2.1, 1.38, 2.7),
		Vector3(0.15, 1.35, -2.1),
		NEON_PALETTE[2],
		15.0
	)
	_spawn_laser_tracer(
		Vector3(0.24, 1.42, 10.6),
		Vector3(2.15, 1.36, 4.2),
		NEON_PALETTE[0],
		15.0
	)

func _setup_self_test_scene() -> void:
	for f_id in fighters.keys():
		var f: StickFighter = fighters[f_id]
		f.bot_combat_enabled = false
		f.invuln_timer = 0.0

	if is_instance_valid(local_player):
		local_player.scripted_input_active = true
		local_player.invuln_timer = 999.0
		local_player.global_position = Vector3(0.0, 0.05, 11.0)
		local_player.yaw = 0.0
		local_player.pitch = 0.0
		local_player.rotation.y = 0.0
		self_test_start_pos = local_player.global_position

	if fighters.has(100):
		self_test_target_bot = fighters[100]
		self_test_target_bot.invuln_timer = 0.0
		self_test_target_bot.global_position = Vector3(0.0, 0.05, 3.0)
		self_test_target_bot.yaw = PI
		self_test_target_bot.pitch = 0.0

func _input(event: InputEvent) -> void:
	if screenshot_path != "" or self_test_path != "":
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if is_spectate_mode:
			var sens: float = 0.0022
			spectator_yaw -= event.relative.x * sens
			spectator_orbit_yaw_offset -= event.relative.x * sens
			spectator_pitch = clampf(spectator_pitch - event.relative.y * sens, deg_to_rad(-80.0), deg_to_rad(80.0))
		elif is_instance_valid(local_player):
			local_player.apply_look_delta(event.relative)

	if is_spectate_mode and not overlay_panel.visible and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_cycle_spectate_target(1)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_cycle_spectate_target(-1)

	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_TAB, KEY_M, KEY_ESCAPE:
				_toggle_overlay()
			KEY_V:
				toggle_spectate_mode()
			KEY_BRACKETLEFT, KEY_Q:
				if is_spectate_mode:
					_cycle_spectate_target(-1)
			KEY_BRACKETRIGHT, KEY_E:
				if is_spectate_mode:
					_cycle_spectate_target(1)
			KEY_F:
				if is_spectate_mode:
					spectate_free_fly = not spectate_free_fly
					if spectate_free_fly and is_instance_valid(spectator_camera):
						var fwd := -spectator_camera.global_transform.basis.z
						spectator_yaw = atan2(-fwd.x, -fwd.z)
						spectator_pitch = asin(clampf(fwd.y, -0.98, 0.98))
			KEY_F5:
				host_multiplayer_game(DEFAULT_PORT)
			KEY_F6:
				join_multiplayer_game("127.0.0.1", DEFAULT_PORT)
			KEY_F7:
				_add_extra_bot()
			KEY_F8:
				if is_spectate_mode:
					toggle_spectate_mode()
				_start_local_match()

func toggle_spectate_mode() -> void:
	is_spectate_mode = not is_spectate_mode
	if is_spectate_mode:
		spectate_free_fly = false
		spectator_orbit_yaw_offset = 0.0
		spectator_pitch = -0.22
		if is_instance_valid(local_player):
			local_player.set_spectating_state(true)
			spectator_camera.global_position = local_player.head_pivot.global_position + Vector3(0.0, 1.5, 2.5)
			spectator_yaw = local_player.yaw
		_ensure_valid_spectate_target()
		if is_instance_valid(spectator_camera):
			spectator_camera.current = true
		if is_instance_valid(spectator_panel):
			spectator_panel.visible = true
		if overlay_panel.visible:
			_toggle_overlay()
		_push_kill_feed("SPECTATE MODE ENABLED (V TO PLAY)", Color(0.4, 0.95, 1.0))
	else:
		if is_instance_valid(spectator_camera):
			spectator_camera.current = false
		if is_instance_valid(spectator_panel):
			spectator_panel.visible = false
		if is_instance_valid(local_player):
			local_player.set_spectating_state(false)
			if local_player.is_dead:
				var best_sp := _choose_best_spawn(local_player)
				local_player.respawn_at(best_sp)
		if overlay_panel.visible:
			_toggle_overlay()
		_push_kill_feed("RETURNED TO MATCH AS PLAYER", Color(0.25, 1.0, 0.75))

func _get_spectatable_fighters() -> Array[StickFighter]:
	var list: Array[StickFighter] = []
	var ids := fighters.keys()
	ids.sort()
	for f_id in ids:
		var f: StickFighter = fighters[f_id]
		if is_instance_valid(f) and f != local_player and not f.is_spectating:
			list.append(f)
	return list

func _ensure_valid_spectate_target() -> StickFighter:
	var candidates := _get_spectatable_fighters()
	if candidates.is_empty():
		spectate_target_id = -1
		return null
	for c in candidates:
		if c.fighter_id == spectate_target_id and not c.is_dead:
			return c
	for c in candidates:
		if not c.is_dead:
			spectate_target_id = c.fighter_id
			return c
	spectate_target_id = candidates[0].fighter_id
	return candidates[0]

func _cycle_spectate_target(step: int) -> void:
	spectate_free_fly = false
	spectator_orbit_yaw_offset = 0.0
	var candidates := _get_spectatable_fighters()
	if candidates.is_empty():
		return
	var cur_idx: int = 0
	for i in range(candidates.size()):
		if candidates[i].fighter_id == spectate_target_id:
			cur_idx = i
			break
	var next_idx := posmod(cur_idx + step, candidates.size())
	spectate_target_id = candidates[next_idx].fighter_id

func _update_spectator_camera(delta: float) -> void:
	if not is_spectate_mode or not is_instance_valid(spectator_camera):
		return

	if spectate_free_fly:
		var move_in := Vector2.ZERO
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			move_in.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			move_in.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			move_in.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			move_in.x += 1.0
		var vert_in: float = 0.0
		if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E):
			vert_in += 1.0
		if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_Q):
			vert_in -= 1.0

		var rot_basis := Basis.from_euler(Vector3(spectator_pitch, spectator_yaw, 0.0))
		spectator_camera.global_basis = rot_basis

		var fly_speed: float = 15.0 if Input.is_key_pressed(KEY_SHIFT) else 9.0
		var move_dir := (rot_basis * Vector3(move_in.x, 0.0, move_in.y)) + Vector3(0.0, vert_in, 0.0)
		if move_dir.length_squared() > 1.0:
			move_dir = move_dir.normalized()
		var next_pos := spectator_camera.global_position + move_dir * fly_speed * delta
		next_pos.x = clampf(next_pos.x, -16.8, 16.8)
		next_pos.y = clampf(next_pos.y, 0.6, 7.2)
		next_pos.z = clampf(next_pos.z, -12.8, 12.8)
		spectator_camera.global_position = next_pos
	else:
		var target := _ensure_valid_spectate_target()
		if target == null:
			return
		var follow_yaw := target.yaw + spectator_orbit_yaw_offset
		var follow_pitch := clampf(spectator_pitch, deg_to_rad(-55.0), deg_to_rad(25.0))
		var orbit_dir := Basis.from_euler(Vector3(follow_pitch, follow_yaw, 0.0)).z
		var focus_pos := target.global_position + Vector3(0.0, 1.38, 0.0)
		var desired_cam_pos := focus_pos + orbit_dir * 3.15 + Vector3(0.0, 0.35, 0.0)
		desired_cam_pos.x = clampf(desired_cam_pos.x, -16.8, 16.8)
		desired_cam_pos.y = clampf(desired_cam_pos.y, 0.55, 7.1)
		desired_cam_pos.z = clampf(desired_cam_pos.z, -12.8, 12.8)
		spectator_camera.global_position = spectator_camera.global_position.lerp(desired_cam_pos, clampf(delta * 12.0, 0.0, 1.0))
		var look_target := focus_pos + (-Basis.from_euler(Vector3(0.0, target.yaw, 0.0)).z) * 1.4
		if spectator_camera.global_position.distance_squared_to(look_target) > 0.01:
			spectator_camera.look_at(look_target, Vector3.UP)

func _update_ceiling_lights(delta: float) -> void:
	ceiling_light_time += delta
	var palette_count := CEILING_CYCLE_COLORS.size()
	if palette_count == 0 or ceiling_lights.is_empty():
		return

	# Slow, atmospheric colour drift and gentle breathing intensity across the 15 ceiling strips
	for entry in ceiling_lights:
		var phase: float = entry["phase"]
		# Slow breathing pulse (~0.22 Hz, ~4.5s period) with secondary harmonic
		var pulse_wave: float = 0.5 + 0.5 * sin(ceiling_light_time * 1.35 + phase)
		var slow_swell: float = 0.5 + 0.5 * cos(ceiling_light_time * 0.55 - phase * 0.7)
		var intensity_factor: float = lerpf(0.68, 1.28, pulse_wave * 0.65 + slow_swell * 0.35)

		# Smoothly cycle through CEILING_CYCLE_COLORS over ~18 seconds per full cycle
		var color_pos: float = fposmod(ceiling_light_time * 0.28 + phase * 0.42, float(palette_count))
		var idx_a: int = int(floor(color_pos)) % palette_count
		var idx_b: int = (idx_a + 1) % palette_count
		var blend_t: float = color_pos - floor(color_pos)
		# Smoothstep for creamy colour transitions
		blend_t = blend_t * blend_t * (3.0 - 2.0 * blend_t)
		var col_a: Color = CEILING_CYCLE_COLORS[idx_a]
		var col_b: Color = CEILING_CYCLE_COLORS[idx_b]
		var current_color: Color = col_a.lerp(col_b, blend_t)

		var mat: StandardMaterial3D = entry["material"]
		if is_instance_valid(mat):
			mat.albedo_color = current_color.lightened(0.42)
			mat.emission = current_color
			mat.emission_energy_multiplier = 4.2 * intensity_factor

		var spot: SpotLight3D = entry["spot"]
		if is_instance_valid(spot):
			spot.light_color = current_color
			spot.light_energy = 3.1 * intensity_factor

		var bounce: OmniLight3D = entry["bounce"]
		if is_instance_valid(bounce):
			bounce.light_color = current_color
			bounce.light_energy = 0.92 * intensity_factor

func _toggle_overlay() -> void:
	overlay_panel.visible = not overlay_panel.visible
	if overlay_panel.visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh_scoreboard()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	frame_counter += 1

	# Slowly pulse and shift the colour and intensity of the 15 ceiling neon strip lights
	_update_ceiling_lights(delta)

	# Update Spectator camera if Spectate Mode is active
	if is_spectate_mode:
		_update_spectator_camera(delta)

	# Update laser tracers
	for i in range(active_tracers.size() - 1, -1, -1):
		var tr: Dictionary = active_tracers[i]
		tr["time"] -= delta
		var mesh_node: Node3D = tr["node"]
		if tr["time"] <= 0.0:
			if is_instance_valid(mesh_node):
				mesh_node.queue_free()
			active_tracers.remove_at(i)
		else:
			var alpha_ratio: float = clampf(tr["time"] / tr["max_time"], 0.0, 1.0)
			if is_instance_valid(mesh_node):
				mesh_node.scale = Vector3(alpha_ratio, 1.0, alpha_ratio)

	# Respawn dead fighters & update match timer
	if not match_over and screenshot_path == "" and self_test_path == "":
		match_time_remaining = maxf(0.0, match_time_remaining - delta)
		if match_time_remaining <= 0.0:
			_end_match_by_time()

	for f_id in fighters.keys():
		var f: StickFighter = fighters[f_id]
		if f.is_dead and f.respawn_timer <= 0.0 and not match_over:
			var best_sp := _choose_best_spawn(f)
			f.respawn_at(best_sp)

	# Multiplayer state broadcast
	if is_multiplayer_active and is_instance_valid(local_player):
		_rpc_sync_fighter_state.rpc(
			local_player.fighter_id,
			local_player.global_position,
			local_player.yaw,
			local_player.pitch,
			local_player.health,
			local_player.armour,
			local_player.kills,
			local_player.deaths
		)

	_update_hud()

	# Handle automated modes
	if self_test_path != "":
		_step_self_test()
	elif screenshot_path != "" and frame_counter == 120:
		_capture_and_save_screenshot()

func _step_self_test() -> void:
	if not is_instance_valid(local_player):
		return

	# Frames 1..40: Walk straight forward toward the target bot
	if frame_counter <= 40:
		local_player.scripted_move_vec = Vector2(0.0, -1.0)
		local_player.scripted_fire = false
		self_test_move_distance = local_player.global_position.distance_to(self_test_start_pos)
	# Frames 41..85: Stop and fire rifle bursts directly at the target bot's chest
	elif frame_counter <= 85:
		local_player.scripted_move_vec = Vector2.ZERO
		if is_instance_valid(self_test_target_bot):
			var eye_pos := local_player.head_pivot.global_position
			var target_chest := self_test_target_bot.global_position + Vector3(0.0, 1.25, 0.0)
			var diff := target_chest - eye_pos
			var flat := Vector2(diff.x, diff.z).length()
			local_player.yaw = atan2(-diff.x, -diff.z)
			local_player.pitch = atan2(diff.y, maxf(flat, 0.001))
		local_player.fire_cooldown = 0.0
		if frame_counter in [45, 52, 59, 66, 73]:
			local_player.try_fire_rifle()
	elif frame_counter == 90:
		_finish_self_test()

func _finish_self_test() -> void:
	var moved_dist := local_player.global_position.distance_to(self_test_start_pos)
	var move_passed := moved_dist >= 1.5

	var shots_fired := local_player.shots_fired_count
	var shots_hit := local_player.shots_hit_count
	var act_passed := (shots_fired >= 4 and shots_hit >= 2)

	var hud_passed := (
		is_instance_valid(health_label)
		and health_label.visible
		and health_label.text.length() > 0
		and is_instance_valid(ammo_label)
		and ammo_label.visible
		and ammo_label.text.length() > 0
		and is_instance_valid(score_header_label)
		and score_header_label.visible
		and score_header_label.text.length() > 0
	)

	var report := {
		"version": 1,
		"steps": [
			{
				"step": "move",
				"passed": move_passed,
				"detail": "walked %.2f m forward across the arena" % moved_dist
			},
			{
				"step": "act",
				"passed": act_passed,
				"detail": "fired %d rifle shots, %d hit glowing neon stick target" % [shots_fired, shots_hit]
			},
			{
				"step": "hud",
				"passed": hud_passed,
				"detail": "health (%s), ammo (%s) and deathmatch objective (%s) are drawn" % [
					health_label.text,
					ammo_label.text,
					score_header_label.text
				]
			}
		]
	}

	var abs_path := _resolve_cli_path(self_test_path)
	var dir_path := abs_path.get_base_dir()
	if dir_path != "":
		DirAccess.make_dir_recursive_absolute(dir_path)

	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "  "))
		f.close()

	get_tree().quit(0)

func _capture_and_save_screenshot() -> void:
	var abs_path := _resolve_cli_path(screenshot_path)
	var dir_path := abs_path.get_base_dir()
	if dir_path != "":
		DirAccess.make_dir_recursive_absolute(dir_path)

	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(abs_path)

	get_tree().quit(0)

func _resolve_cli_path(raw_path: String) -> String:
	if raw_path.is_absolute_path():
		return raw_path
	# If path starts with "app/", resolve relative to workspace parent or project dir
	var proj_dir := ProjectSettings.globalize_path("res://")
	if raw_path.begins_with("app/"):
		return proj_dir.path_join(raw_path.substr(4))
	return proj_dir.path_join(raw_path)

func _choose_best_spawn(respawning_fighter: StickFighter) -> Transform3D:
	var best_sp: Transform3D = spawns[0]
	var best_min_dist: float = -1.0
	for sp in spawns:
		var min_d: float = 999.0
		for f_id in fighters.keys():
			var other: StickFighter = fighters[f_id]
			if other != respawning_fighter and not other.is_dead:
				var d := sp.origin.distance_to(other.global_position)
				if d < min_d:
					min_d = d
		if min_d > best_min_dist:
			best_min_dist = min_d
			best_sp = sp
	return best_sp

func _on_fighter_fired_shot(
	shooter: StickFighter,
	from_pos: Vector3,
	to_pos: Vector3,
	color: Color,
	_hit_target: Object,
	_hit_head: bool
) -> void:
	_spawn_laser_tracer(from_pos, to_pos, color, 0.14)

	if is_multiplayer_active and shooter == local_player:
		_rpc_spawn_tracer.rpc(from_pos, to_pos, color)

func _spawn_laser_tracer(from_pos: Vector3, to_pos: Vector3, color: Color, duration: float) -> void:
	var diff := to_pos - from_pos
	var dist := diff.length()
	if dist < 0.05:
		return

	var tracer_holder := Node3D.new()
	effects_root.add_child(tracer_holder)
	tracer_holder.global_position = (from_pos + to_pos) * 0.5

	var dir := diff / dist
	var up_axis := dir
	var right_axis := Vector3.UP.cross(up_axis)
	if right_axis.length_squared() < 0.001:
		right_axis = Vector3.RIGHT.cross(up_axis)
	right_axis = right_axis.normalized()
	var fwd_axis := right_axis.cross(up_axis).normalized()
	tracer_holder.global_basis = Basis(right_axis, up_axis, fwd_axis)

	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.015
	cyl.bottom_radius = 0.015
	cyl.height = dist
	cyl.radial_segments = 8
	beam.mesh = cyl

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.lightened(0.35)
	mat.emission_enabled = true
	mat.emission = color.lightened(0.15)
	mat.emission_energy_multiplier = 2.4
	beam.material_override = mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tracer_holder.add_child(beam)

	# Impact glow sphere at endpoint
	var impact := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.05
	sph.height = 0.10
	impact.mesh = sph
	impact.material_override = mat
	impact.position = Vector3(0.0, dist * 0.5, 0.0)
	impact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tracer_holder.add_child(impact)

	active_tracers.append({
		"node": tracer_holder,
		"time": duration,
		"max_time": duration
	})

func _on_fighter_damaged(_victim: StickFighter, _attacker_id: int, _amount: float, _hit_head: bool) -> void:
	pass

func _on_fighter_died(victim: StickFighter, killer_id: int, killer_name: String) -> void:
	if fighters.has(killer_id):
		var killer: StickFighter = fighters[killer_id]
		if killer != victim:
			killer.kills += 1
			_push_kill_feed("%s  [RIFLE]  %s" % [killer_name, victim.display_name], killer.neon_color)
			if killer.kills >= FRAG_LIMIT and not match_over:
				match_over = true
				match_winner_name = killer.display_name
				banner_label.text = "%s WINS DEATHMATCH (%d FRAGS)! PRESS F8 TO REMATCH" % [match_winner_name, killer.kills]
				banner_label.visible = true
		else:
			killer.kills = maxi(0, killer.kills - 1)

	if overlay_panel.visible:
		_refresh_scoreboard()

func _push_kill_feed(msg: String, col: Color) -> void:
	var lbl := Label.new()
	lbl.text = msg
	lbl.add_theme_color_override("font_color", col.lightened(0.35))
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	kill_feed_vbox.add_child(lbl)
	while kill_feed_vbox.get_child_count() > 5:
		var oldest := kill_feed_vbox.get_child(0)
		kill_feed_vbox.remove_child(oldest)
		oldest.queue_free()

func _end_match_by_time() -> void:
	match_over = true
	var top_fighter: StickFighter = local_player
	for f_id in fighters.keys():
		var f: StickFighter = fighters[f_id]
		if top_fighter == null or f.kills > top_fighter.kills:
			top_fighter = f
	if top_fighter != null:
		match_winner_name = top_fighter.display_name
		banner_label.text = "TIME UP — %s WINS (%d FRAGS)! PRESS F8 FOR NEW MATCH" % [match_winner_name, top_fighter.kills]
		banner_label.visible = true

func _add_extra_bot() -> void:
	var next_id := 100 + fighters.size()
	var b_name := BOT_NAMES[fighters.size() % BOT_NAMES.size()]
	var b_color := NEON_PALETTE[fighters.size() % NEON_PALETTE.size()]
	var sp := spawns[fighters.size() % spawns.size()]
	_spawn_fighter(next_id, b_name, b_color, false, true, sp)
	_push_kill_feed("+ BOT %s JOINED ARENA" % b_name, b_color)

# ============================================================================
# MULTIPLAYER NETWORKING (ENet Host / Join + RPC Synchronization)
# ============================================================================
func host_multiplayer_game(port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PEERS)
	if err != OK:
		net_status_text = "HOST FAILED ON PORT %d (ERR %d)" % [port, err]
		return
	multiplayer.multiplayer_peer = peer
	is_multiplayer_active = true
	net_status_text = "HOSTING LAN DEATHMATCH ON PORT %d" % port
	_push_kill_feed("HOSTING MULTIPLAYER SERVER (PORT %d)" % port, Color(0.2, 1.0, 0.7))

func join_multiplayer_game(address: String, port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		net_status_text = "JOIN FAILED %s:%d" % [address, port]
		return
	multiplayer.multiplayer_peer = peer
	is_multiplayer_active = true
	net_status_text = "CONNECTING TO %s:%d..." % [address, port]

func _on_peer_connected(peer_id: int) -> void:
	var col := NEON_PALETTE[absi(peer_id) % NEON_PALETTE.size()]
	var sp := spawns[absi(peer_id) % spawns.size()]
	if not fighters.has(peer_id):
		_spawn_fighter(peer_id, "PEER-%d" % peer_id, col, false, false, sp, true)
	_push_kill_feed("PEER %d CONNECTED" % peer_id, col)
	net_status_text = "MULTIPLAYER ACTIVE (%d PEERS)" % (multiplayer.get_peers().size() + 1)

func _on_peer_disconnected(peer_id: int) -> void:
	if fighters.has(peer_id):
		var f: StickFighter = fighters[peer_id]
		f.queue_free()
		fighters.erase(peer_id)
	_push_kill_feed("PEER %d DISCONNECTED" % peer_id, Color(1.0, 0.4, 0.4))

func _on_connected_to_server() -> void:
	var my_id := multiplayer.get_unique_id()
	net_status_text = "CONNECTED TO SERVER AS PEER %d" % my_id
	if is_instance_valid(local_player):
		fighters.erase(local_player.fighter_id)
		local_player.fighter_id = my_id
		local_player.display_name = "PEER-%d" % my_id
		fighters[my_id] = local_player

func _on_connection_failed() -> void:
	is_multiplayer_active = false
	net_status_text = "CONNECTION FAILED — RUNNING LOCAL + BOTS"

@rpc("any_peer", "unreliable")
func _rpc_sync_fighter_state(
	f_id: int,
	pos: Vector3,
	p_yaw: float,
	p_pitch: float,
	p_hp: float,
	p_ap: float,
	p_kills: int,
	p_deaths: int
) -> void:
	if is_instance_valid(local_player) and f_id == local_player.fighter_id:
		return
	if not fighters.has(f_id):
		var col := NEON_PALETTE[absi(f_id) % NEON_PALETTE.size()]
		_spawn_fighter(f_id, "PEER-%d" % f_id, col, false, false, Transform3D(Basis.IDENTITY, pos), true)
	var f: StickFighter = fighters[f_id]
	var prev_hp := f.health
	f.global_position = f.global_position.lerp(pos, 0.5)
	f.yaw = p_yaw
	f.pitch = p_pitch
	f.health = p_hp
	f.armour = p_ap
	f.kills = p_kills
	f.deaths = p_deaths
	if p_hp < prev_hp - 0.1:
		f.trigger_hit_flash()

@rpc("any_peer", "reliable")
func _rpc_spawn_tracer(from_pos: Vector3, to_pos: Vector3, col: Color) -> void:
	_spawn_laser_tracer(from_pos, to_pos, col, 0.14)

# ============================================================================
# HUD & MULTIPLAYER LOBBY UI
# ============================================================================
func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.name = "HUDLayer"
	add_child(hud_layer)

	hud_root = Control.new()
	hud_root.name = "HUDRoot"
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud_root)

	# 1. Top Header Bar (Mode, Score, Match Timer, Multiplayer Status)
	var top_panel := PanelContainer.new()
	top_panel.position = Vector2(20, 14)
	top_panel.custom_minimum_size = Vector2(640, 56)
	top_panel.add_theme_stylebox_override("panel", _make_hud_box(Color(0.03, 0.04, 0.06, 0.82), Color(0.1, 0.9, 1.0, 0.75)))
	hud_root.add_child(top_panel)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 24)
	top_panel.add_child(top_hbox)

	score_header_label = Label.new()
	score_header_label.text = "DEATHMATCH  |  YOU: 0 / 15 FRAGS"
	score_header_label.add_theme_color_override("font_color", Color(0.3, 0.96, 1.0))
	score_header_label.add_theme_font_size_override("font_size", 18)
	top_hbox.add_child(score_header_label)

	timer_label = Label.new()
	timer_label.text = "05:00"
	timer_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	timer_label.add_theme_font_size_override("font_size", 20)
	top_hbox.add_child(timer_label)

	net_status_label = Label.new()
	net_status_label.text = net_status_text
	net_status_label.add_theme_color_override("font_color", Color(0.55, 0.98, 0.68))
	net_status_label.add_theme_font_size_override("font_size", 13)
	top_hbox.add_child(net_status_label)

	# 2. Top-Right Kill Feed
	kill_feed_vbox = VBoxContainer.new()
	kill_feed_vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	kill_feed_vbox.offset_left = -360
	kill_feed_vbox.offset_right = -22
	kill_feed_vbox.offset_top = 18
	kill_feed_vbox.offset_bottom = 170
	hud_root.add_child(kill_feed_vbox)
	_push_kill_feed("NEON DEATHMATCH ARENA LIVE", Color(0.2, 0.95, 1.0))

	# 3. Center Crosshair & 1.5x Sight Indicator
	var center_box := Control.new()
	center_box.set_anchors_preset(Control.PRESET_CENTER)
	hud_root.add_child(center_box)

	crosshair_root = Control.new()
	center_box.add_child(crosshair_root)

	var ch_top := ColorRect.new()
	ch_top.color = Color(0.2, 1.0, 0.95, 0.9)
	ch_top.size = Vector2(2, 9)
	ch_top.position = Vector2(-1, -14)
	crosshair_root.add_child(ch_top)

	var ch_bot := ColorRect.new()
	ch_bot.color = Color(0.2, 1.0, 0.95, 0.9)
	ch_bot.size = Vector2(2, 9)
	ch_bot.position = Vector2(-1, 5)
	crosshair_root.add_child(ch_bot)

	var ch_left := ColorRect.new()
	ch_left.color = Color(0.2, 1.0, 0.95, 0.9)
	ch_left.size = Vector2(9, 2)
	ch_left.position = Vector2(-14, -1)
	crosshair_root.add_child(ch_left)

	var ch_right := ColorRect.new()
	ch_right.color = Color(0.2, 1.0, 0.95, 0.9)
	ch_right.size = Vector2(9, 2)
	ch_right.position = Vector2(5, -1)
	crosshair_root.add_child(ch_right)

	ads_zoom_label = Label.new()
	ads_zoom_label.text = "1.5×"
	ads_zoom_label.add_theme_font_size_override("font_size", 13)
	ads_zoom_label.add_theme_color_override("font_color", Color(0.35, 1.0, 0.95, 0.78))
	ads_zoom_label.position = Vector2(-30, 56)
	ads_zoom_label.custom_minimum_size = Vector2(60, 20)
	ads_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ads_zoom_label.visible = false
	center_box.add_child(ads_zoom_label)

	# 4. Bottom-Left Health & Armour Panel
	var vitals_panel := PanelContainer.new()
	vitals_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	vitals_panel.offset_left = 22
	vitals_panel.offset_right = 340
	vitals_panel.offset_top = -118
	vitals_panel.offset_bottom = -20
	vitals_panel.add_theme_stylebox_override("panel", _make_hud_box(Color(0.03, 0.04, 0.06, 0.84), Color(0.05, 0.95, 1.0, 0.8)))
	hud_root.add_child(vitals_panel)

	var vitals_vbox := VBoxContainer.new()
	vitals_vbox.add_theme_constant_override("separation", 6)
	vitals_panel.add_child(vitals_vbox)

	health_label = Label.new()
	health_label.text = "HEALTH  100 HP"
	health_label.add_theme_color_override("font_color", Color(0.25, 1.0, 0.95))
	health_label.add_theme_font_size_override("font_size", 17)
	vitals_vbox.add_child(health_label)

	health_bar = ProgressBar.new()
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	health_bar.show_percentage = false
	health_bar.custom_minimum_size = Vector2(280, 12)
	vitals_vbox.add_child(health_bar)

	armour_label = Label.new()
	armour_label.text = "ARMOUR  50 AP"
	armour_label.add_theme_color_override("font_color", Color(0.85, 0.45, 1.0))
	armour_label.add_theme_font_size_override("font_size", 14)
	vitals_vbox.add_child(armour_label)

	armour_bar = ProgressBar.new()
	armour_bar.max_value = 100.0
	armour_bar.value = 50.0
	armour_bar.show_percentage = false
	armour_bar.custom_minimum_size = Vector2(280, 9)
	vitals_vbox.add_child(armour_bar)

	# 5. Bottom-Right Rifle & Ammo Panel
	var ammo_panel := PanelContainer.new()
	ammo_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_panel.offset_left = -330
	ammo_panel.offset_right = -22
	ammo_panel.offset_top = -118
	ammo_panel.offset_bottom = -20
	ammo_panel.add_theme_stylebox_override("panel", _make_hud_box(Color(0.03, 0.04, 0.06, 0.84), Color(1.0, 0.2, 0.72, 0.8)))
	hud_root.add_child(ammo_panel)

	var ammo_vbox := VBoxContainer.new()
	ammo_vbox.add_theme_constant_override("separation", 4)
	ammo_panel.add_child(ammo_vbox)

	weapon_state_label = Label.new()
	weapon_state_label.text = "NEON PULSE RIFLE  //  AUTO"
	weapon_state_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.85))
	weapon_state_label.add_theme_font_size_override("font_size", 14)
	weapon_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_vbox.add_child(weapon_state_label)

	ammo_label = Label.new()
	ammo_label.text = "30 / 120"
	ammo_label.add_theme_color_override("font_color", Color(1.0, 0.96, 1.0))
	ammo_label.add_theme_font_size_override("font_size", 28)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_vbox.add_child(ammo_label)

	var controls_hint := Label.new()
	controls_hint.text = "WASD MOVE • LMB FIRE • RMB ADS • R RELOAD • V SPECTATE • TAB LOBBY"
	controls_hint.add_theme_color_override("font_color", Color(0.62, 0.72, 0.84))
	controls_hint.add_theme_font_size_override("font_size", 10)
	controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_vbox.add_child(controls_hint)

	# 6. Spectate Mode Banner Panel (shown at bottom-center when Spectate Mode is active)
	spectator_panel = PanelContainer.new()
	spectator_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	spectator_panel.offset_left = -350
	spectator_panel.offset_right = 350
	spectator_panel.offset_top = -84
	spectator_panel.offset_bottom = -22
	spectator_panel.add_theme_stylebox_override("panel", _make_hud_box(Color(0.02, 0.04, 0.07, 0.90), Color(0.25, 0.95, 1.0, 0.90)))
	spectator_panel.visible = false
	hud_root.add_child(spectator_panel)

	spectator_info_label = Label.new()
	spectator_info_label.text = "SPECTATE MODE  //  FOLLOWING FIGHTER  |  [LMB / Q / E] CYCLE  •  [F] FREE-FLY  •  [V] PLAY"
	spectator_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spectator_info_label.add_theme_color_override("font_color", Color(0.45, 0.98, 1.0))
	spectator_info_label.add_theme_font_size_override("font_size", 14)
	spectator_panel.add_child(spectator_info_label)

	# 7. Victory / Match Banner
	banner_label = Label.new()
	banner_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_label.offset_left = -360
	banner_label.offset_right = 360
	banner_label.offset_top = 86
	banner_label.offset_bottom = 132
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.25))
	banner_label.add_theme_font_size_override("font_size", 22)
	banner_label.visible = false
	hud_root.add_child(banner_label)

	# 8. Tab Scoreboard & Multiplayer Lobby Overlay
	overlay_panel = PanelContainer.new()
	overlay_panel.set_anchors_preset(Control.PRESET_CENTER)
	overlay_panel.offset_left = -330
	overlay_panel.offset_right = 330
	overlay_panel.offset_top = -230
	overlay_panel.offset_bottom = 230
	overlay_panel.add_theme_stylebox_override("panel", _make_hud_box(Color(0.02, 0.03, 0.05, 0.94), Color(0.1, 0.95, 1.0, 0.9)))
	overlay_panel.visible = false
	hud_layer.add_child(overlay_panel)

	var ov_vbox := VBoxContainer.new()
	ov_vbox.add_theme_constant_override("separation", 12)
	overlay_panel.add_child(ov_vbox)

	var ov_title := Label.new()
	ov_title.text = "NEON STICK DEATHMATCH — SCOREBOARD & MULTIPLAYER"
	ov_title.add_theme_color_override("font_color", Color(0.2, 0.96, 1.0))
	ov_title.add_theme_font_size_override("font_size", 18)
	ov_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov_vbox.add_child(ov_title)

	scoreboard_vbox = VBoxContainer.new()
	scoreboard_vbox.add_theme_constant_override("separation", 6)
	ov_vbox.add_child(scoreboard_vbox)

	var net_controls := HBoxContainer.new()
	net_controls.add_theme_constant_override("separation", 8)
	ov_vbox.add_child(net_controls)

	ip_input = LineEdit.new()
	ip_input.text = "127.0.0.1"
	ip_input.custom_minimum_size = Vector2(130, 32)
	net_controls.add_child(ip_input)

	port_input = LineEdit.new()
	port_input.text = str(DEFAULT_PORT)
	port_input.custom_minimum_size = Vector2(70, 32)
	net_controls.add_child(port_input)

	var host_btn := Button.new()
	host_btn.text = "Host LAN (F5)"
	host_btn.pressed.connect(func(): host_multiplayer_game(int(port_input.text)))
	net_controls.add_child(host_btn)

	var join_btn := Button.new()
	join_btn.text = "Join LAN (F6)"
	join_btn.pressed.connect(func(): join_multiplayer_game(ip_input.text, int(port_input.text)))
	net_controls.add_child(join_btn)

	var bot_btn := Button.new()
	bot_btn.text = "+ Neon Bot (F7)"
	bot_btn.pressed.connect(_add_extra_bot)
	net_controls.add_child(bot_btn)

	var spectate_btn := Button.new()
	spectate_btn.text = "Spectate (V)"
	spectate_btn.pressed.connect(toggle_spectate_mode)
	net_controls.add_child(spectate_btn)

	var gfx_row := HBoxContainer.new()
	gfx_row.add_theme_constant_override("separation", 12)
	ov_vbox.add_child(gfx_row)

	graphics_btn = Button.new()
	graphics_btn.text = "Graphics: %s" % graphics_quality
	graphics_btn.pressed.connect(_cycle_graphics_quality)
	gfx_row.add_child(graphics_btn)

	gpu_info_label = Label.new()
	var gpu_name := RenderingServer.get_video_adapter_name()
	if gpu_name == "":
		gpu_name = "Headless"
	gpu_info_label.text = "GPU: %s" % gpu_name
	gpu_info_label.add_theme_color_override("font_color", Color(0.62, 0.82, 0.92))
	gpu_info_label.add_theme_font_size_override("font_size", 13)
	gfx_row.add_child(gpu_info_label)

	var resume_btn := Button.new()
	resume_btn.text = "Resume Match (TAB)"
	resume_btn.pressed.connect(_toggle_overlay)
	ov_vbox.add_child(resume_btn)

func _cycle_graphics_quality() -> void:
	var order := ["BALANCED", "PERFORMANCE", "ULTRA"]
	var next_idx := (order.find(graphics_quality) + 1) % order.size()
	graphics_quality = order[next_idx]
	if not is_headless:
		ArenaBuilder.apply_graphics_quality(arena_env, get_viewport(), graphics_quality)
	if is_instance_valid(graphics_btn):
		graphics_btn.text = "Graphics: %s" % graphics_quality
	_push_kill_feed("GRAPHICS QUALITY: %s" % graphics_quality, Color(0.45, 0.92, 1.0))

func _make_hud_box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _update_hud() -> void:
	if not is_instance_valid(local_player):
		return

	var hud_subject: StickFighter = local_player
	if is_spectate_mode:
		var watched := _ensure_valid_spectate_target()
		if watched != null and not spectate_free_fly:
			hud_subject = watched
		if is_instance_valid(spectator_info_label):
			if spectate_free_fly:
				spectator_info_label.text = "SPECTATE MODE [FREE-FLY CAM]  |  WASD+MOUSE FLY • SPACE/CTRL UP/DOWN • [F] FOLLOW FIGHTER • [V] PLAY"
			elif watched != null:
				spectator_info_label.text = "SPECTATING: %s (%d KILLS)  |  [LMB / Q / E] NEXT FIGHTER  •  [F] FREE-FLY CAM  •  [V] RETURN TO PLAY" % [
					watched.display_name,
					watched.kills
				]
			else:
				spectator_info_label.text = "SPECTATE MODE  |  [F] FREE-FLY CAM  •  [V] RETURN TO PLAY"

	var hp_int := ceili(hud_subject.health)
	var ap_int := ceili(hud_subject.armour)
	health_label.text = "HEALTH  %d HP" % hp_int
	health_bar.value = hud_subject.health
	armour_label.text = "ARMOUR  %d AP" % ap_int
	armour_bar.value = hud_subject.armour

	if is_spectate_mode and spectate_free_fly:
		weapon_state_label.text = "SPECTATOR FREE-FLY CAMERA"
	elif hud_subject.is_dead:
		weapon_state_label.text = "RESPAWNING IN %.1fS..." % maxf(0.0, hud_subject.respawn_timer)
	elif hud_subject.is_reloading:
		weapon_state_label.text = "RELOADING RIFLE (%.1fS)..." % maxf(0.0, hud_subject.reload_timer)
	elif hud_subject.is_ads:
		weapon_state_label.text = "NEON PULSE RIFLE  //  1.5× SIGHT"
	else:
		weapon_state_label.text = "NEON PULSE RIFLE  //  AUTO"

	var showing_ads_sight := (not is_spectate_mode and not local_player.is_dead and local_player.is_ads)
	if is_instance_valid(crosshair_root):
		crosshair_root.visible = (not is_spectate_mode and not local_player.is_dead and not showing_ads_sight)
	if is_instance_valid(ads_zoom_label):
		ads_zoom_label.visible = showing_ads_sight

	ammo_label.text = "%d / %d" % [hud_subject.ammo_in_mag, hud_subject.reserve_ammo]

	# Find leader score
	var leader_kills: int = local_player.kills
	var leader_name: String = local_player.display_name
	for f_id in fighters.keys():
		var f: StickFighter = fighters[f_id]
		if f.kills > leader_kills:
			leader_kills = f.kills
			leader_name = f.display_name

	score_header_label.text = "DEATHMATCH  |  YOU: %d/%d  |  LEAD: %s (%d)" % [
		local_player.kills,
		FRAG_LIMIT,
		leader_name,
		leader_kills
	]

	var mins := int(match_time_remaining) / 60
	var secs := int(match_time_remaining) % 60
	timer_label.text = "%02d:%02d" % [mins, secs]
	net_status_label.text = net_status_text

func _refresh_scoreboard() -> void:
	for child in scoreboard_vbox.get_children():
		child.queue_free()

	var list: Array[StickFighter] = []
	for f_id in fighters.keys():
		list.append(fighters[f_id])
	list.sort_custom(func(a: StickFighter, b: StickFighter): return a.kills > b.kills)

	for i in range(list.size()):
		var f := list[i]
		var row := Label.new()
		var role_tag := "YOU" if f.is_local_player else ("BOT" if f.is_bot else "PEER")
		row.text = "#%d   %-12s [%s]     KILLS: %-3d   DEATHS: %-3d" % [
			i + 1,
			f.display_name,
			role_tag,
			f.kills,
			f.deaths
		]
		row.add_theme_color_override("font_color", f.neon_color.lightened(0.3))
		row.add_theme_font_size_override("font_size", 15)
		scoreboard_vbox.add_child(row)
