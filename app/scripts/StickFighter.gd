class_name StickFighter
extends CharacterBody3D

signal fired_shot(shooter: StickFighter, from_pos: Vector3, to_pos: Vector3, color: Color, hit_target: Object, hit_head: bool)
signal died(victim: StickFighter, killer_id: int, killer_name: String)
signal damaged(victim: StickFighter, attacker_id: int, amount: float, hit_head: bool)

# Mechanics constants (matching MECHANICS.md and mechanics.json)
const WALK_SPEED: float = 6.5
const SPRINT_SPEED: float = 9.5
const CROUCH_SPEED: float = 3.6
const GROUND_ACCEL: float = 42.0
const GROUND_FRICTION: float = 36.0
const AIR_ACCEL: float = 14.0
const AIR_CONTROL: float = 0.35
const JUMP_VELOCITY: float = 6.4
const GRAVITY: float = 18.0
const STANDING_HEIGHT: float = 1.8
const CROUCH_HEIGHT: float = 1.1

const DEFAULT_FOV: float = 82.0
const RIFLE_ZOOM_FACTOR: float = 1.5
const ADS_FOV: float = DEFAULT_FOV / RIFLE_ZOOM_FACTOR
const MOUSE_SENSITIVITY: float = 0.0022
const HIT_FLASH_DURATION: float = 0.16

const RIFLE_DAMAGE: float = 25.0
const HEADSHOT_MULTIPLIER: float = 1.6
const RIFLE_FIRE_RATE: float = 8.0
const RIFLE_MAGAZINE: int = 30
const RIFLE_RESERVE_MAX: int = 120
const RIFLE_RELOAD_TIME: float = 1.6
const RIFLE_BASE_SPREAD_DEG: float = 0.45
const RIFLE_ADS_SPREAD_DEG: float = 0.12
const RIFLE_RECOIL_DEG: float = 0.65
const RIFLE_RANGE: float = 120.0

const MAX_HEALTH: float = 100.0
const STARTING_ARMOUR: float = 50.0
const MAX_ARMOUR: float = 100.0
const ARMOUR_ABSORPTION: float = 0.4
const RESPAWN_DELAY: float = 2.5
const SPAWN_INVULN_TIME: float = 1.2

const BOT_MOVE_SPEED: float = 5.8
const BOT_REACTION_TIME: float = 0.28
const BOT_AIM_SPREAD_DEG: float = 2.4
const BOT_ENGAGE_RANGE: float = 38.0
const BOT_STRAFE_INTERVAL: float = 1.4

# Identity & state
var fighter_id: int = 1
var display_name: String = "NEON-1"
var neon_color: Color = Color(0.0, 0.95, 1.0)
var is_local_player: bool = false
var is_bot: bool = false
var is_remote_peer: bool = false
var bot_combat_enabled: bool = true
var is_spectating: bool = false

# Vitals & weapon state
var health: float = MAX_HEALTH
var armour: float = STARTING_ARMOUR
var is_dead: bool = false
var respawn_timer: float = 0.0
var invuln_timer: float = SPAWN_INVULN_TIME

var ammo_in_mag: int = RIFLE_MAGAZINE
var reserve_ammo: int = RIFLE_RESERVE_MAX
var is_reloading: bool = false
var reload_timer: float = 0.0
var fire_cooldown: float = 0.0
var is_ads: bool = false
var is_crouching: bool = false
var is_sprinting: bool = false

# Score
var kills: int = 0
var deaths: int = 0
var shots_fired_count: int = 0
var shots_hit_count: int = 0

# Look angles
var yaw: float = 0.0
var pitch: float = 0.0
var recoil_pitch_offset: float = 0.0

# Scripted / Self-test input override
var scripted_input_active: bool = false
var scripted_move_vec: Vector2 = Vector2.ZERO
var scripted_fire: bool = false
var scripted_jump: bool = false
var scripted_crouch: bool = false

# Bot AI state
var bot_strafe_dir: float = 1.0
var bot_strafe_timer: float = 0.0
var bot_reaction_accum: float = 0.0

# Biomechanical human animation state
var anim_walk_phase: float = 0.0
var anim_breath_phase: float = 0.0
var crouch_blend: float = 0.0
var air_blend: float = 0.0
var landing_compression: float = 0.0
var was_on_floor: bool = true
var prev_global_pos: Vector3 = Vector3.ZERO
var smoothed_local_vel: Vector3 = Vector3.ZERO
var pose_locked: bool = false

# Scene nodes
var col_shape: CollisionShape3D
var head_pivot: Node3D
var camera: Camera3D
var fp_viewmodel_root: Node3D
var fp_rifle_pivot: Node3D
var fp_muzzle_marker: Marker3D
var fp_muzzle_flash: MeshInstance3D
var fp_muzzle_light: OmniLight3D
var fp_flash_timer: float = 0.0

# Articulated Human Stick-Figure Skeleton Nodes
var stick_root: Node3D
var pelvis_pivot: Node3D
var spine_lower_pivot: Node3D
var spine_upper_pivot: Node3D
var stick_head_pivot: Node3D

var left_hip_pivot: Node3D
var left_knee_pivot: Node3D
var left_ankle_pivot: Node3D

var right_hip_pivot: Node3D
var right_knee_pivot: Node3D
var right_ankle_pivot: Node3D

var left_shoulder_pivot: Node3D
var left_elbow_pivot: Node3D

var right_shoulder_pivot: Node3D
var right_elbow_pivot: Node3D

var stick_rifle_muzzle: Marker3D
var stick_aura_light: OmniLight3D
var stick_material: ShaderMaterial
var stick_core_material: ShaderMaterial
var hit_flash_timer: float = 0.0
var third_person_meshes: Array[MeshInstance3D] = []

static var _neon_health_shader: Shader = null

func setup_fighter(
	id: int,
	p_name: String,
	p_color: Color,
	p_local: bool,
	p_bot: bool,
	p_remote: bool = false
) -> void:
	fighter_id = id
	display_name = p_name
	neon_color = p_color
	is_local_player = p_local
	is_bot = p_bot
	is_remote_peer = p_remote
	name = "Fighter_%d" % id

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 2

	# Capsule collider
	col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = STANDING_HEIGHT
	col_shape.shape = cap
	col_shape.position = Vector3(0.0, STANDING_HEIGHT * 0.5, 0.0)
	add_child(col_shape)

	# Build articulated glowing neon 3D human stick-figure body
	_build_neon_stick_figure()

	# Head pivot & first-person camera/viewmodel
	head_pivot = Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0.0, 1.62, 0.0)
	add_child(head_pivot)

	if is_local_player:
		camera = Camera3D.new()
		camera.name = "PlayerCamera"
		camera.fov = DEFAULT_FOV
		camera.near = 0.05
		camera.far = 200.0
		camera.current = true
		head_pivot.add_child(camera)
		_build_first_person_rifle()
		_set_third_person_shadow_only(true)

	yaw = rotation.y
	prev_global_pos = global_position
	bot_strafe_dir = 1.0 if (fighter_id % 2 == 0) else -1.0

static func _get_neon_health_shader() -> Shader:
	if _neon_health_shader == null:
		_neon_health_shader = Shader.new()
		_neon_health_shader.code = """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 neon_color : source_color = vec3(0.0, 0.95, 1.0);
uniform vec3 unlit_color : source_color = vec3(0.07, 0.08, 0.10);
uniform float base_emission_energy = 1.45;
uniform float lit_roughness = 0.18;
uniform float lit_metallic = 0.10;
uniform float foot_y = 0.0;
uniform float head_top_y = 1.82;
uniform float health_ratio = 1.0;
uniform float hit_flash = 0.0;

varying float v_world_y;

void vertex() {
	v_world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float body_span = max(head_top_y - foot_y, 0.4);
	float norm_h = clamp((v_world_y - foot_y) / body_span, 0.0, 1.0);

	// 100% health -> full glow feet to head; 50% -> feet to stomach; 5% -> feet only
	float fill_edge = (health_ratio <= 0.001) ? -0.05 : (health_ratio * 1.02);
	float glow_mask = 1.0 - smoothstep(fill_edge - 0.022, fill_edge + 0.018, norm_h);

	// Crisp glowing meniscus band right at the health level line
	float band_strength = 0.0;
	if (health_ratio > 0.01 && health_ratio < 0.99) {
		float dist_to_edge = abs(norm_h - fill_edge);
		band_strength = smoothstep(0.032, 0.0, dist_to_edge) * 0.85;
	}

	vec3 lit_albedo = mix(neon_color, vec3(1.0), 0.15);
	vec3 base_albedo = mix(unlit_color, lit_albedo, glow_mask);
	vec3 base_emissive = neon_color * (base_emission_energy * glow_mask) + mix(neon_color, vec3(1.0), 0.5) * (base_emission_energy * band_strength);

	// Whole-body flash when hit
	vec3 flash_color = mix(neon_color, vec3(1.0), 0.78);
	ALBEDO = mix(base_albedo, vec3(1.0), hit_flash * 0.85);
	EMISSION = mix(base_emissive, flash_color * 4.2, hit_flash);
	ROUGHNESS = mix(0.55, lit_roughness, max(glow_mask, hit_flash));
	METALLIC = mix(0.25, lit_metallic, max(glow_mask, hit_flash));
}
"""
	return _neon_health_shader

func _create_stick_shader_material(col: Color, energy: float, rough: float, metal: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_neon_health_shader()
	mat.set_shader_parameter("neon_color", col)
	mat.set_shader_parameter("unlit_color", Color(0.07, 0.08, 0.10))
	mat.set_shader_parameter("base_emission_energy", energy)
	mat.set_shader_parameter("lit_roughness", rough)
	mat.set_shader_parameter("lit_metallic", metal)
	mat.set_shader_parameter("foot_y", global_position.y)
	mat.set_shader_parameter("head_top_y", global_position.y + 1.82)
	mat.set_shader_parameter("health_ratio", clampf(health / MAX_HEALTH, 0.0, 1.0))
	mat.set_shader_parameter("hit_flash", 0.0)
	return mat

func _build_neon_stick_figure() -> void:
	stick_root = Node3D.new()
	stick_root.name = "NeonStickBody"
	add_child(stick_root)

	# Outer glowing neon tube shader material (glow height tracks health; flashes on hit)
	stick_material = _create_stick_shader_material(neon_color, 1.45, 0.18, 0.10)

	# Subtle bright inner core shader material for joints, head visor & chest core
	stick_core_material = _create_stick_shader_material(neon_color.lightened(0.25), 1.85, 0.12, 0.10)

	var limb_radius: float = 0.035
	var joint_radius: float = 0.048

	# 1. Pelvis Root (at human hip height 0.90m)
	pelvis_pivot = Node3D.new()
	pelvis_pivot.name = "PelvisPivot"
	pelvis_pivot.position = Vector3(0.0, 0.90, 0.0)
	stick_root.add_child(pelvis_pivot)

	# Pelvis bar & hip sockets
	_add_stick_segment(pelvis_pivot, Vector3(-0.145, 0.0, 0.0), Vector3(0.145, 0.0, 0.0), limb_radius, stick_material)
	_add_stick_joint(pelvis_pivot, Vector3.ZERO, joint_radius * 0.95, stick_core_material)
	_add_stick_joint(pelvis_pivot, Vector3(-0.145, 0.0, 0.0), joint_radius, stick_material)
	_add_stick_joint(pelvis_pivot, Vector3(0.145, 0.0, 0.0), joint_radius, stick_material)

	# 2. Lower Spine (lumbar waist, 0.24m length) -> Upper Spine (thoracic chest, 0.28m length)
	spine_lower_pivot = Node3D.new()
	spine_lower_pivot.name = "SpineLowerPivot"
	spine_lower_pivot.position = Vector3.ZERO
	pelvis_pivot.add_child(spine_lower_pivot)

	_add_stick_segment(spine_lower_pivot, Vector3.ZERO, Vector3(0.0, 0.24, 0.0), limb_radius * 1.1, stick_material)
	_add_stick_joint(spine_lower_pivot, Vector3(0.0, 0.24, 0.0), joint_radius * 0.9, stick_core_material)

	spine_upper_pivot = Node3D.new()
	spine_upper_pivot.name = "SpineUpperPivot"
	spine_upper_pivot.position = Vector3(0.0, 0.24, 0.0)
	spine_lower_pivot.add_child(spine_upper_pivot)

	# Upper spine to collarbone (y = +0.28m inside spine_upper_pivot, total y = 1.42m)
	_add_stick_segment(spine_upper_pivot, Vector3.ZERO, Vector3(0.0, 0.28, 0.0), limb_radius * 1.15, stick_material)
	# Glowing Energy Core & Rib accents
	_add_stick_joint(spine_upper_pivot, Vector3(0.0, 0.14, -0.01), 0.072, stick_core_material)
	_add_stick_segment(spine_upper_pivot, Vector3(-0.14, 0.20, 0.0), Vector3(0.14, 0.20, 0.0), limb_radius * 0.85, stick_material)
	_add_stick_segment(spine_upper_pivot, Vector3(-0.11, 0.07, 0.0), Vector3(0.11, 0.07, 0.0), limb_radius * 0.80, stick_material)

	# Clavicle / Shoulder crossbar at top of upper spine (y = +0.28m)
	_add_stick_segment(spine_upper_pivot, Vector3(-0.21, 0.28, 0.0), Vector3(0.21, 0.28, 0.0), limb_radius, stick_material)
	_add_stick_joint(spine_upper_pivot, Vector3(-0.21, 0.28, 0.0), joint_radius, stick_material)
	_add_stick_joint(spine_upper_pivot, Vector3(0.21, 0.28, 0.0), joint_radius, stick_material)

	# 3. Neck & Head Pivot (mounted at top of upper spine y = +0.28m)
	stick_head_pivot = Node3D.new()
	stick_head_pivot.name = "StickHeadPivot"
	stick_head_pivot.position = Vector3(0.0, 0.28, 0.0)
	spine_upper_pivot.add_child(stick_head_pivot)

	_add_stick_segment(stick_head_pivot, Vector3.ZERO, Vector3(0.0, 0.13, 0.0), limb_radius * 0.9, stick_material)
	_add_stick_joint(stick_head_pivot, Vector3(0.0, 0.24, 0.0), 0.142, stick_material)
	_add_stick_segment(stick_head_pivot, Vector3(-0.088, 0.25, -0.12), Vector3(0.088, 0.25, -0.12), 0.025, stick_core_material)

	# 4. Articulated Left Leg: Hip (-0.145, 0, 0) -> Thigh (0.44m) -> Knee -> Shin (0.42m) -> Ankle -> Foot (0.15m)
	left_hip_pivot = Node3D.new()
	left_hip_pivot.name = "LeftHipPivot"
	left_hip_pivot.position = Vector3(-0.145, 0.0, 0.0)
	pelvis_pivot.add_child(left_hip_pivot)

	_add_stick_segment(left_hip_pivot, Vector3.ZERO, Vector3(0.0, -0.44, 0.0), limb_radius * 1.05, stick_material)
	_add_stick_joint(left_hip_pivot, Vector3(0.0, -0.44, 0.0), joint_radius * 0.92, stick_core_material)

	left_knee_pivot = Node3D.new()
	left_knee_pivot.name = "LeftKneePivot"
	left_knee_pivot.position = Vector3(0.0, -0.44, 0.0)
	left_hip_pivot.add_child(left_knee_pivot)

	_add_stick_segment(left_knee_pivot, Vector3.ZERO, Vector3(0.0, -0.42, 0.0), limb_radius * 0.95, stick_material)
	_add_stick_joint(left_knee_pivot, Vector3(0.0, -0.42, 0.0), joint_radius * 0.82, stick_core_material)

	left_ankle_pivot = Node3D.new()
	left_ankle_pivot.name = "LeftAnklePivot"
	left_ankle_pivot.position = Vector3(0.0, -0.42, 0.0)
	left_knee_pivot.add_child(left_ankle_pivot)

	_add_stick_segment(left_ankle_pivot, Vector3(0.0, -0.02, 0.04), Vector3(0.0, -0.03, -0.12), limb_radius * 0.85, stick_material)

	# 5. Articulated Right Leg: Hip (+0.145, 0, 0) -> Thigh (0.44m) -> Knee -> Shin (0.42m) -> Ankle -> Foot (0.15m)
	right_hip_pivot = Node3D.new()
	right_hip_pivot.name = "RightHipPivot"
	right_hip_pivot.position = Vector3(0.145, 0.0, 0.0)
	pelvis_pivot.add_child(right_hip_pivot)

	_add_stick_segment(right_hip_pivot, Vector3.ZERO, Vector3(0.0, -0.44, 0.0), limb_radius * 1.05, stick_material)
	_add_stick_joint(right_hip_pivot, Vector3(0.0, -0.44, 0.0), joint_radius * 0.92, stick_core_material)

	right_knee_pivot = Node3D.new()
	right_knee_pivot.name = "RightKneePivot"
	right_knee_pivot.position = Vector3(0.0, -0.44, 0.0)
	right_hip_pivot.add_child(right_knee_pivot)

	_add_stick_segment(right_knee_pivot, Vector3.ZERO, Vector3(0.0, -0.42, 0.0), limb_radius * 0.95, stick_material)
	_add_stick_joint(right_knee_pivot, Vector3(0.0, -0.42, 0.0), joint_radius * 0.82, stick_core_material)

	right_ankle_pivot = Node3D.new()
	right_ankle_pivot.name = "RightAnklePivot"
	right_ankle_pivot.position = Vector3(0.0, -0.42, 0.0)
	right_knee_pivot.add_child(right_ankle_pivot)

	_add_stick_segment(right_ankle_pivot, Vector3(0.0, -0.02, 0.04), Vector3(0.0, -0.03, -0.12), limb_radius * 0.85, stick_material)

	# 6. Articulated Right Arm: Shoulder (+0.21, 0.28, 0) -> Upper Arm -> Elbow -> Forearm + 3D Rifle
	right_shoulder_pivot = Node3D.new()
	right_shoulder_pivot.name = "RightShoulderPivot"
	right_shoulder_pivot.position = Vector3(0.21, 0.28, 0.0)
	spine_upper_pivot.add_child(right_shoulder_pivot)

	_add_stick_segment(right_shoulder_pivot, Vector3.ZERO, Vector3(0.02, -0.24, -0.16), limb_radius * 0.9, stick_material)
	_add_stick_joint(right_shoulder_pivot, Vector3(0.02, -0.24, -0.16), joint_radius * 0.82, stick_core_material)

	right_elbow_pivot = Node3D.new()
	right_elbow_pivot.name = "RightElbowPivot"
	right_elbow_pivot.position = Vector3(0.02, -0.24, -0.16)
	right_shoulder_pivot.add_child(right_elbow_pivot)

	_add_stick_segment(right_elbow_pivot, Vector3.ZERO, Vector3(-0.07, 0.08, -0.27), limb_radius * 0.85, stick_material)
	_add_stick_joint(right_elbow_pivot, Vector3(-0.07, 0.08, -0.27), joint_radius * 0.75, stick_core_material)

	# Attach 3D Rifle to right hand
	var tp_rifle := _create_rifle_mesh_hierarchy(neon_color, false)
	tp_rifle.position = Vector3(-0.07, 0.10, -0.29)
	right_elbow_pivot.add_child(tp_rifle)

	stick_rifle_muzzle = Marker3D.new()
	stick_rifle_muzzle.position = Vector3(-0.07, 0.13, -0.84)
	right_elbow_pivot.add_child(stick_rifle_muzzle)

	# 7. Articulated Left Arm: Shoulder (-0.21, 0.28, 0) -> Upper Arm -> Elbow -> Forearm gripping rifle handguard
	left_shoulder_pivot = Node3D.new()
	left_shoulder_pivot.name = "LeftShoulderPivot"
	left_shoulder_pivot.position = Vector3(-0.21, 0.28, 0.0)
	spine_upper_pivot.add_child(left_shoulder_pivot)

	_add_stick_segment(left_shoulder_pivot, Vector3.ZERO, Vector3(0.08, -0.23, -0.22), limb_radius * 0.9, stick_material)
	_add_stick_joint(left_shoulder_pivot, Vector3(0.08, -0.23, -0.22), joint_radius * 0.82, stick_core_material)

	left_elbow_pivot = Node3D.new()
	left_elbow_pivot.name = "LeftElbowPivot"
	left_elbow_pivot.position = Vector3(0.08, -0.23, -0.22)
	left_shoulder_pivot.add_child(left_elbow_pivot)

	_add_stick_segment(left_elbow_pivot, Vector3.ZERO, Vector3(0.24, 0.08, -0.32), limb_radius * 0.85, stick_material)
	_add_stick_joint(left_elbow_pivot, Vector3(0.24, 0.08, -0.32), joint_radius * 0.75, stick_core_material)

	# 8. Subtle Dynamic Neon Aura OmniLight3D
	stick_aura_light = OmniLight3D.new()
	stick_aura_light.name = "StickNeonAura"
	stick_aura_light.position = Vector3(0.0, 0.25, 0.0)
	stick_aura_light.light_color = neon_color
	stick_aura_light.light_energy = 0.65
	stick_aura_light.light_indirect_energy = 0.8
	stick_aura_light.omni_range = 4.2
	stick_aura_light.omni_attenuation = 1.45
	stick_aura_light.shadow_enabled = false
	pelvis_pivot.add_child(stick_aura_light)

func _build_first_person_rifle() -> void:
	fp_viewmodel_root = Node3D.new()
	fp_viewmodel_root.name = "FirstPersonViewmodel"
	camera.add_child(fp_viewmodel_root)

	fp_rifle_pivot = _create_rifle_mesh_hierarchy(neon_color, true)
	fp_rifle_pivot.position = Vector3(0.24, -0.21, -0.40)
	fp_viewmodel_root.add_child(fp_rifle_pivot)

	fp_muzzle_marker = Marker3D.new()
	fp_muzzle_marker.position = Vector3(0.0, 0.032, -0.62)
	fp_rifle_pivot.add_child(fp_muzzle_marker)

	# Muzzle flash mesh
	fp_muzzle_flash = MeshInstance3D.new()
	var flash_sphere := SphereMesh.new()
	flash_sphere.radius = 0.055
	flash_sphere.height = 0.18
	fp_muzzle_flash.mesh = flash_sphere
	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_color = Color.WHITE
	flash_mat.emission_enabled = true
	flash_mat.emission = neon_color.lightened(0.4)
	flash_mat.emission_energy_multiplier = 3.2
	fp_muzzle_flash.material_override = flash_mat
	fp_muzzle_flash.position = fp_muzzle_marker.position
	fp_muzzle_flash.visible = false
	fp_rifle_pivot.add_child(fp_muzzle_flash)

	fp_muzzle_light = OmniLight3D.new()
	fp_muzzle_light.light_color = neon_color.lightened(0.3)
	fp_muzzle_light.light_energy = 0.0
	fp_muzzle_light.omni_range = 7.0
	fp_muzzle_light.position = fp_muzzle_marker.position
	fp_rifle_pivot.add_child(fp_muzzle_light)

func _create_rifle_mesh_hierarchy(accent_color: Color, is_fp: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "NeonRifle"

	var gun_metal := StandardMaterial3D.new()
	gun_metal.albedo_color = Color(0.07, 0.08, 0.10)
	gun_metal.metallic = 0.85
	gun_metal.roughness = 0.20

	var neon_rail_mat := StandardMaterial3D.new()
	neon_rail_mat.albedo_color = accent_color.lightened(0.2)
	neon_rail_mat.emission_enabled = true
	neon_rail_mat.emission = accent_color
	neon_rail_mat.emission_energy_multiplier = 1.5

	var receiver := MeshInstance3D.new()
	var rec_box := BoxMesh.new()
	rec_box.size = Vector3(0.068, 0.088, 0.44)
	receiver.mesh = rec_box
	receiver.material_override = gun_metal
	receiver.position = Vector3(0.0, 0.0, -0.08)
	if is_fp:
		receiver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		third_person_meshes.append(receiver)
	root.add_child(receiver)

	var barrel := MeshInstance3D.new()
	var bar_box := BoxMesh.new()
	bar_box.size = Vector3(0.034, 0.036, 0.34)
	barrel.mesh = bar_box
	barrel.material_override = gun_metal
	barrel.position = Vector3(0.0, 0.022, -0.44)
	if is_fp:
		barrel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		third_person_meshes.append(barrel)
	root.add_child(barrel)

	var stock := MeshInstance3D.new()
	var stk_box := BoxMesh.new()
	stk_box.size = Vector3(0.054, 0.075, 0.20)
	stock.mesh = stk_box
	stock.material_override = gun_metal
	stock.position = Vector3(0.0, -0.015, 0.21)
	if is_fp:
		stock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		third_person_meshes.append(stock)
	root.add_child(stock)

	var mag := MeshInstance3D.new()
	var mag_box := BoxMesh.new()
	mag_box.size = Vector3(0.046, 0.14, 0.075)
	mag.mesh = mag_box
	mag.material_override = gun_metal
	mag.position = Vector3(0.0, -0.10, -0.11)
	mag.rotation_degrees = Vector3(14.0, 0.0, 0.0)
	if is_fp:
		mag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		third_person_meshes.append(mag)
	root.add_child(mag)

	for side in [-0.036, 0.036]:
		var rail := MeshInstance3D.new()
		var rail_box := BoxMesh.new()
		rail_box.size = Vector3(0.010, 0.012, 0.56)
		rail.mesh = rail_box
		rail.material_override = neon_rail_mat
		rail.position = Vector3(side, 0.030, -0.28)
		if is_fp:
			rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			third_person_meshes.append(rail)
		root.add_child(rail)

	# 1.5x Reflex / Holographic Optic Sight (open-window housing centered at y = +0.080)
	var optic_parts := [
		[Vector3(0.038, 0.016, 0.115), Vector3(0.0, 0.050, -0.11), gun_metal],     # Riser base
		[Vector3(0.008, 0.044, 0.115), Vector3(-0.025, 0.080, -0.11), gun_metal],  # Left hood wall
		[Vector3(0.008, 0.044, 0.115), Vector3(0.025, 0.080, -0.11), gun_metal],   # Right hood wall
		[Vector3(0.058, 0.008, 0.115), Vector3(0.0, 0.102, -0.11), gun_metal],     # Top hood bridge
		[Vector3(0.004, 0.006, 0.095), Vector3(-0.030, 0.080, -0.11), neon_rail_mat], # Left neon accent
		[Vector3(0.004, 0.006, 0.095), Vector3(0.030, 0.080, -0.11), neon_rail_mat]   # Right neon accent
	]
	for p in optic_parts:
		var part := MeshInstance3D.new()
		var part_box := BoxMesh.new()
		part_box.size = p[0]
		part.mesh = part_box
		part.material_override = p[2]
		part.position = p[1]
		if is_fp:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			third_person_meshes.append(part)
		root.add_child(part)

	# Tinted glass optic lens
	var lens_mat := StandardMaterial3D.new()
	lens_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lens_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.08)
	lens_mat.roughness = 0.05
	lens_mat.metallic = 0.15
	lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var lens := MeshInstance3D.new()
	var lens_box := BoxMesh.new()
	lens_box.size = Vector3(0.042, 0.036, 0.002)
	lens.mesh = lens_box
	lens.material_override = lens_mat
	lens.position = Vector3(0.0, 0.080, -0.11)
	if is_fp:
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		third_person_meshes.append(lens)
	root.add_child(lens)

	# Glowing holographic center reticle inside the 1.5x sight window
	if is_fp:
		var ret_mat := StandardMaterial3D.new()
		ret_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ret_mat.albedo_color = accent_color.lightened(0.5)
		ret_mat.emission_enabled = true
		ret_mat.emission = accent_color.lightened(0.35)
		ret_mat.emission_energy_multiplier = 3.2

		var ret_dot := MeshInstance3D.new()
		var dot_sphere := SphereMesh.new()
		dot_sphere.radius = 0.0014
		dot_sphere.height = 0.0028
		ret_dot.mesh = dot_sphere
		ret_dot.material_override = ret_mat
		ret_dot.position = Vector3(0.0, 0.080, -0.112)
		ret_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ret_dot)

		var ret_ticks := [
			[Vector3(0.007, 0.0009, 0.0009), Vector3(-0.0085, 0.080, -0.112)],
			[Vector3(0.007, 0.0009, 0.0009), Vector3(0.0085, 0.080, -0.112)],
			[Vector3(0.0009, 0.007, 0.0009), Vector3(0.0, 0.0885, -0.112)],
			[Vector3(0.0009, 0.007, 0.0009), Vector3(0.0, 0.0715, -0.112)]
		]
		for t in ret_ticks:
			var tick := MeshInstance3D.new()
			var tick_box := BoxMesh.new()
			tick_box.size = t[0]
			tick.mesh = tick_box
			tick.material_override = ret_mat
			tick.position = t[1]
			tick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(tick)

	return root

func _add_stick_segment(parent: Node3D, p_from: Vector3, p_to: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var seg := MeshInstance3D.new()
	var diff := p_to - p_from
	var len_val := diff.length()
	var cap := CapsuleMesh.new()
	cap.radius = radius
	cap.height = maxf(len_val + radius * 2.0, radius * 2.2)
	cap.radial_segments = 16
	cap.rings = 4
	seg.mesh = cap
	seg.material_override = mat
	seg.position = (p_from + p_to) * 0.5

	if len_val > 0.0001:
		var dir := diff / len_val
		var up_axis := dir
		var right_axis := Vector3.UP.cross(up_axis)
		if right_axis.length_squared() < 0.001:
			right_axis = Vector3.RIGHT.cross(up_axis)
		right_axis = right_axis.normalized()
		var fwd_axis := right_axis.cross(up_axis).normalized()
		seg.basis = Basis(right_axis, up_axis, fwd_axis)

	parent.add_child(seg)
	third_person_meshes.append(seg)
	return seg

func _add_stick_joint(parent: Node3D, pos: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var j := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 16
	sph.rings = 8
	j.mesh = sph
	j.material_override = mat
	j.position = pos
	parent.add_child(j)
	third_person_meshes.append(j)
	return j

func _set_third_person_shadow_only(shadow_only: bool) -> void:
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shadow_only else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for m in third_person_meshes:
		if is_instance_valid(m):
			m.cast_shadow = mode

func _physics_process(delta: float) -> void:
	if is_spectating:
		return

	if invuln_timer > 0.0:
		invuln_timer = maxf(0.0, invuln_timer - delta)

	if is_dead:
		respawn_timer -= delta
		return

	if fire_cooldown > 0.0:
		fire_cooldown = maxf(0.0, fire_cooldown - delta)

	if is_reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			_finish_reload()

	if fp_flash_timer > 0.0:
		fp_flash_timer -= delta
		if fp_flash_timer <= 0.0 and is_instance_valid(fp_muzzle_flash):
			fp_muzzle_flash.visible = false
			fp_muzzle_light.light_energy = 0.0

	if hit_flash_timer > 0.0:
		hit_flash_timer = maxf(0.0, hit_flash_timer - delta)

	recoil_pitch_offset = move_toward(recoil_pitch_offset, 0.0, delta * deg_to_rad(6.0))

	if is_local_player:
		_process_local_input(delta)
	elif is_bot:
		_process_bot_ai(delta)

	if not is_remote_peer:
		_apply_movement_physics(delta)
	else:
		# Estimate remote peer velocity from position delta for realistic limb animation
		if delta > 0.0001:
			velocity = (global_position - prev_global_pos) / delta
		prev_global_pos = global_position

	_update_visuals_and_animations(delta)

func _process_local_input(_delta: float) -> void:
	if scripted_input_active:
		is_crouching = scripted_crouch
		if scripted_jump and is_on_floor():
			velocity.y = JUMP_VELOCITY
		if scripted_fire:
			try_fire_rifle()
		return

	is_crouching = Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C)
	is_sprinting = Input.is_key_pressed(KEY_SHIFT) and not is_crouching and not is_ads
	is_ads = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)

	if Input.is_key_pressed(KEY_SPACE) and is_on_floor():
		velocity.y = JUMP_VELOCITY

	if Input.is_key_pressed(KEY_R):
		start_reload()

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_F):
		try_fire_rifle()

func _apply_movement_physics(delta: float) -> void:
	var input_dir := Vector2.ZERO
	if is_local_player:
		if scripted_input_active:
			input_dir = scripted_move_vec
		else:
			if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
				input_dir.x -= 1.0
			if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
				input_dir.x += 1.0
			if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
				input_dir.y -= 1.0
			if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
				input_dir.y += 1.0
			if input_dir.length_squared() > 1.0:
				input_dir = input_dir.normalized()
	elif is_bot:
		input_dir = scripted_move_vec

	rotation.y = yaw
	var wish_dir := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y))
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	var target_speed: float = WALK_SPEED
	if is_bot:
		target_speed = BOT_MOVE_SPEED
	elif is_crouching:
		target_speed = CROUCH_SPEED
	elif is_sprinting:
		target_speed = SPRINT_SPEED

	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	if is_on_floor():
		if wish_dir.length_squared() > 0.001:
			horiz_vel = horiz_vel.move_toward(wish_dir * target_speed, GROUND_ACCEL * delta)
		else:
			horiz_vel = horiz_vel.move_toward(Vector3.ZERO, GROUND_FRICTION * delta)
	else:
		velocity.y -= GRAVITY * delta
		if wish_dir.length_squared() > 0.001:
			horiz_vel = horiz_vel.move_toward(
				horiz_vel.lerp(wish_dir * target_speed, AIR_CONTROL),
				AIR_ACCEL * delta
			)

	velocity.x = horiz_vel.x
	velocity.z = horiz_vel.z
	move_and_slide()

func _process_bot_ai(delta: float) -> void:
	if not bot_combat_enabled:
		scripted_move_vec = Vector2.ZERO
		return

	bot_strafe_timer -= delta
	if bot_strafe_timer <= 0.0:
		bot_strafe_timer = BOT_STRAFE_INTERVAL
		bot_strafe_dir = -bot_strafe_dir

	var best_enemy: StickFighter = null
	var best_dist: float = BOT_ENGAGE_RANGE
	var space_state := get_world_3d().direct_space_state
	var eye_pos := global_position + Vector3(0.0, 1.55, 0.0)

	var parent_node := get_parent()
	if parent_node:
		for child in parent_node.get_children():
			if child is StickFighter and child != self and not child.is_dead and not child.is_spectating:
				var d := global_position.distance_to(child.global_position)
				if d < best_dist:
					var target_chest: Vector3 = child.global_position + Vector3(0.0, 1.25, 0.0)
					var rq := PhysicsRayQueryParameters3D.create(eye_pos, target_chest)
					rq.exclude = [get_rid()]
					var hit := space_state.intersect_ray(rq)
					if hit.is_empty() or hit.get("collider") == child:
						best_dist = d
						best_enemy = child

	if best_enemy != null:
		var to_enemy := (best_enemy.global_position + Vector3(0.0, 1.28, 0.0)) - eye_pos
		var flat := Vector3(to_enemy.x, 0.0, to_enemy.z)
		if flat.length_squared() > 0.001:
			var desired_yaw := atan2(-flat.x, -flat.z)
			yaw = lerp_angle(yaw, desired_yaw, clampf(delta * 9.5, 0.0, 1.0))
			var desired_pitch := atan2(to_enemy.y, flat.length())
			pitch = lerpf(pitch, clampf(desired_pitch, deg_to_rad(-45.0), deg_to_rad(45.0)), clampf(delta * 9.5, 0.0, 1.0))

		var fwd_move: float = 0.0
		if best_dist > 14.0:
			fwd_move = -0.75
		elif best_dist < 6.5:
			fwd_move = 0.55
		scripted_move_vec = Vector2(bot_strafe_dir * 0.78, fwd_move)

		# Occasional tactical crouch or jump during combat
		is_crouching = (int(Time.get_ticks_msec() / 900 + fighter_id * 3) % 7 == 0)
		is_sprinting = (best_dist > 16.0 and not is_crouching)

		bot_reaction_accum += delta
		if bot_reaction_accum >= BOT_REACTION_TIME:
			if ammo_in_mag <= 0 and not is_reloading:
				start_reload()
			else:
				try_fire_rifle()
	else:
		bot_reaction_accum = 0.0
		is_crouching = false
		is_sprinting = true
		var to_center := Vector3(0.0, 0.0, 0.0) - global_position
		to_center.y = 0.0
		if to_center.length() > 3.5:
			var desired_yaw := atan2(-to_center.x, -to_center.z)
			yaw = lerp_angle(yaw, desired_yaw, clampf(delta * 4.0, 0.0, 1.0))
			scripted_move_vec = Vector2(bot_strafe_dir * 0.35, -0.85)
		else:
			yaw += delta * 0.8 * bot_strafe_dir
			scripted_move_vec = Vector2(bot_strafe_dir * 0.65, 0.0)

# ============================================================================
# BIOMECHANICAL HUMAN LOCOMOTION, CROUCH & JUMP KINEMATICS
# ============================================================================
func _update_visuals_and_animations(delta: float) -> void:
	rotation.y = yaw
	var on_ground := is_on_floor()

	# Detect landing impact for realistic knee shock absorption
	if on_ground and not was_on_floor:
		landing_compression = clampf(absf(smoothed_local_vel.y) * 0.045 + 0.14, 0.10, 0.32)
	was_on_floor = on_ground
	landing_compression = move_toward(landing_compression, 0.0, delta * 0.85)

	# Smooth blend weights for crouch and airborne states
	crouch_blend = move_toward(crouch_blend, 1.0 if is_crouching else 0.0, delta * 7.5)
	air_blend = move_toward(air_blend, 0.0 if on_ground else 1.0, delta * 9.0)
	anim_breath_phase += delta * 2.2

	# Transform world velocity into character-local space (-Z is forward, +X is right)
	var local_vel := global_transform.basis.inverse() * velocity
	smoothed_local_vel = smoothed_local_vel.lerp(local_vel, clampf(delta * 16.0, 0.0, 1.0))

	var fwd_speed := -smoothed_local_vel.z
	var strafe_speed := smoothed_local_vel.x
	var horiz_speed := Vector2(fwd_speed, strafe_speed).length()

	# Advance gait cycle proportional to stride cadence
	var speed_ratio := clampf(horiz_speed / WALK_SPEED, 0.0, 1.65)
	var run_blend := clampf((horiz_speed - WALK_SPEED * 0.82) / (SPRINT_SPEED - WALK_SPEED * 0.82), 0.0, 1.0)
	if horiz_speed > 0.15 and on_ground:
		var cadence := lerpf(2.35, 1.95, run_blend)
		var dir_sign := -1.0 if fwd_speed < -0.35 else 1.0
		anim_walk_phase += delta * horiz_speed * cadence * dir_sign

	if not pose_locked:
		apply_human_pose(
			anim_walk_phase,
			speed_ratio,
			run_blend,
			crouch_blend,
			air_blend,
			smoothed_local_vel.y,
			strafe_speed / maxf(WALK_SPEED, 0.1),
			fwd_speed / maxf(WALK_SPEED, 0.1)
		)

	# First-person camera height, FOV & viewmodel bob
	var target_eye_y: float = 1.04 if is_crouching else 1.62
	head_pivot.position.y = lerpf(head_pivot.position.y, target_eye_y - landing_compression * 0.45, clampf(delta * 14.0, 0.0, 1.0))
	head_pivot.rotation.x = clampf(pitch + recoil_pitch_offset, deg_to_rad(-85.0), deg_to_rad(85.0))

	if is_local_player and is_instance_valid(camera):
		var target_fov: float = ADS_FOV if is_ads else DEFAULT_FOV
		camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 14.0, 0.0, 1.0))

		var bob_scale := 0.25 if is_ads else 1.0
		var bob_x := cos(anim_walk_phase) * 0.009 * clampf(speed_ratio, 0.0, 1.2) * bob_scale
		var bob_y := absf(sin(anim_walk_phase)) * -0.012 * clampf(speed_ratio, 0.0, 1.2) * bob_scale
		# In ADS, align the 1.5x optic window (local y = +0.080) dead-center with the camera
		var base_pos := Vector3(0.0, -0.080, -0.22) if is_ads else Vector3(0.24, -0.21, -0.40)
		var reload_dip := -0.14 * sin((1.0 - (reload_timer / RIFLE_RELOAD_TIME)) * PI) if is_reloading else 0.0
		var kick_back := recoil_pitch_offset * (0.20 if is_ads else 0.35)

		fp_rifle_pivot.position = fp_rifle_pivot.position.lerp(
			base_pos + Vector3(bob_x, bob_y + reload_dip, kick_back),
			clampf(delta * 18.0, 0.0, 1.0)
		)
		fp_rifle_pivot.rotation.x = lerpf(
			fp_rifle_pivot.rotation.x,
			(-0.45 if is_reloading else 0.0) + recoil_pitch_offset * (0.45 if is_ads else 0.8),
			clampf(delta * 18.0, 0.0, 1.0)
		)

	_update_neon_health_and_flash()

func _update_neon_health_and_flash() -> void:
	if stick_material == null or stick_core_material == null:
		return
	var foot_y := global_position.y
	if is_instance_valid(left_ankle_pivot) and is_instance_valid(right_ankle_pivot):
		foot_y = minf(left_ankle_pivot.global_position.y, right_ankle_pivot.global_position.y) - 0.035
	var head_top_y := foot_y + 1.82
	if is_instance_valid(stick_head_pivot):
		head_top_y = stick_head_pivot.global_position.y + 0.382

	var hp_ratio := clampf(health / MAX_HEALTH, 0.0, 1.0)
	var flash_w := clampf(hit_flash_timer / HIT_FLASH_DURATION, 0.0, 1.0)
	# Ease-out flash curve so the initial impact pops sharply
	var flash_intensity := flash_w * flash_w

	for mat in [stick_material, stick_core_material]:
		mat.set_shader_parameter("foot_y", foot_y)
		mat.set_shader_parameter("head_top_y", head_top_y)
		mat.set_shader_parameter("health_ratio", hp_ratio)
		mat.set_shader_parameter("hit_flash", flash_intensity)

	if is_instance_valid(stick_aura_light):
		stick_aura_light.light_energy = 0.65 * maxf(hp_ratio, 0.08) + flash_intensity * 1.8
		stick_aura_light.light_color = neon_color.lerp(Color.WHITE, flash_intensity * 0.75)

func trigger_hit_flash(duration: float = HIT_FLASH_DURATION) -> void:
	hit_flash_timer = maxf(hit_flash_timer, duration)

func apply_human_pose(
	phase: float,
	speed_norm: float,
	run_factor: float,
	crouch_w: float,
	air_w: float,
	vert_vel: float,
	strafe_norm: float,
	fwd_norm: float
) -> void:
	if not is_instance_valid(pelvis_pivot):
		return

	var gait_amp := clampf(speed_norm, 0.0, 1.45) * (1.0 - air_w * 0.85)
	var phase_l := phase
	var phase_r := phase + PI

	# 1. Pelvis Vertical Bounce, Lateral Weight Shift, Hip Roll & Axial Twist
	# Double-frequency vertical oscillation (lowest at double-support, highest at mid-stance)
	var gait_bob_y := -cos(phase * 2.0) * lerpf(0.032, 0.068, run_factor) * clampf(gait_amp, 0.0, 1.2)
	var crouch_drop_y := -0.36 * crouch_w
	var sway_x := sin(phase) * 0.034 * clampf(gait_amp, 0.0, 1.0) * (1.0 - run_factor * 0.35)

	pelvis_pivot.position = Vector3(
		sway_x,
		0.90 + gait_bob_y + crouch_drop_y - landing_compression * 0.55,
		0.0
	)

	var hip_roll := -sin(phase) * deg_to_rad(lerpf(4.5, 7.5, run_factor)) * clampf(gait_amp, 0.0, 1.1)
	var hip_yaw := sin(phase) * deg_to_rad(lerpf(7.0, 12.0, run_factor)) * clampf(gait_amp, 0.0, 1.1)
	var hip_pitch := -deg_to_rad(10.0) * crouch_w - deg_to_rad(6.0) * run_factor * clampf(fwd_norm, 0.0, 1.0)
	pelvis_pivot.rotation = Vector3(hip_pitch, hip_yaw, hip_roll - strafe_norm * deg_to_rad(4.5))

	# 2. Lumbar & Thoracic Spine Counter-Rotation, Forward Sprint/Crouch Lean, and Breathing
	var breath := sin(anim_breath_phase) * deg_to_rad(1.4)
	var forward_lean := -deg_to_rad(lerpf(5.5, 16.5, run_factor)) * clampf(fwd_norm, -0.5, 1.3) * (1.0 - air_w * 0.5)
	var crouch_spine_lean := -deg_to_rad(18.0) * crouch_w - deg_to_rad(12.0) * landing_compression
	var strafe_lean := -strafe_norm * deg_to_rad(7.5)

	spine_lower_pivot.rotation = Vector3(
		(forward_lean + crouch_spine_lean) * 0.55 + breath * 0.4,
		-hip_yaw * 0.75,
		-hip_roll * 0.6 + strafe_lean * 0.5
	)
	spine_upper_pivot.rotation = Vector3(
		(forward_lean + crouch_spine_lean) * 0.45 + breath * 0.6 + pitch * 0.25,
		-hip_yaw * 0.85 - deg_to_rad(10.0), # Slight tactical rifle-ready torso turn
		-hip_roll * 0.5 + strafe_lean * 0.5
	)

	# 3. Head Stabilization (compensates for spine lean so head looks cleanly along aim pitch)
	stick_head_pivot.rotation = Vector3(
		-(forward_lean + crouch_spine_lean) * 0.75 + pitch * 0.55,
		deg_to_rad(10.0) + hip_yaw * 0.35,
		-strafe_lean * 0.4
	)

	# 4. Biomechanical Leg Kinematics (Left and Right)
	_pose_human_leg(
		left_hip_pivot,
		left_knee_pivot,
		left_ankle_pivot,
		phase_l,
		gait_amp,
		run_factor,
		crouch_w,
		air_w,
		vert_vel,
		strafe_norm,
		true
	)
	_pose_human_leg(
		right_hip_pivot,
		right_knee_pivot,
		right_ankle_pivot,
		phase_r,
		gait_amp,
		run_factor,
		crouch_w,
		air_w,
		vert_vel,
		strafe_norm,
		false
	)

	# 5. Two-Handed Rifle Arm Kinematics with Gait Sway, Aim Pitch, Recoil, and Reload
	var arm_gait_bob := sin(phase) * deg_to_rad(3.5) * clampf(gait_amp, 0.0, 1.0)
	var aim_pitch := pitch + recoil_pitch_offset * 0.75 - (forward_lean + crouch_spine_lean) * 0.65
	var reload_arm_swing := sin((1.0 - (reload_timer / RIFLE_RELOAD_TIME)) * PI) if is_reloading else 0.0

	right_shoulder_pivot.rotation = Vector3(
		aim_pitch + arm_gait_bob * 0.4,
		deg_to_rad(10.0),
		deg_to_rad(-4.0)
	)
	right_elbow_pivot.rotation = Vector3(
		recoil_pitch_offset * 0.5 - deg_to_rad(12.0) * reload_arm_swing,
		0.0,
		0.0
	)

	left_shoulder_pivot.rotation = Vector3(
		aim_pitch - arm_gait_bob * 0.4 - deg_to_rad(24.0) * reload_arm_swing,
		deg_to_rad(8.0) - deg_to_rad(18.0) * reload_arm_swing,
		deg_to_rad(4.0)
	)
	left_elbow_pivot.rotation = Vector3(
		-deg_to_rad(20.0) * reload_arm_swing,
		0.0,
		0.0
	)

func _pose_human_leg(
	hip_node: Node3D,
	knee_node: Node3D,
	ankle_node: Node3D,
	leg_phase: float,
	gait_amp: float,
	run_factor: float,
	crouch_w: float,
	air_w: float,
	vert_vel: float,
	strafe_norm: float,
	is_left: bool
) -> void:
	# Note on Godot axis convention:
	# Leg segments point straight down (-Y). Rotating around +X swings the lower limb FORWARD (-Z).
	# Rotating around -X swings the lower limb BACKWARD (+Z).
	# Therefore:
	# - Hip flexion (thigh swinging forward) is POSITIVE rotation.x
	# - Knee flexion (shin bending backward toward hamstrings) is NEGATIVE rotation.x
	# - Ankle dorsiflexion (toes lifting up) is POSITIVE rotation.x

	# A. Ground Gait Cycle (Walk -> Sprint)
	var swing_sin := sin(leg_phase)
	var swing_cos := cos(leg_phase)

	# Thigh swings further forward on heel-strike and extends back on push-off
	var stride_hip_amp := deg_to_rad(lerpf(32.0, 54.0, run_factor)) * clampf(gait_amp, 0.0, 1.3)
	var gait_hip_x := swing_sin * stride_hip_amp + deg_to_rad(lerpf(4.0, 11.0, run_factor)) * clampf(gait_amp, 0.0, 1.0)

	# Asymmetric human knee bend:
	# 1. Primary swing-phase knee lift (peaks when thigh is passing under the body moving forward: cos > 0)
	var swing_lift := maxf(0.0, swing_cos)
	var swing_knee_bend := pow(swing_lift, 1.25) * deg_to_rad(lerpf(52.0, 88.0, run_factor)) * clampf(gait_amp, 0.0, 1.3)
	# 2. Secondary stance-phase weight-absorption knee flexion right after heel-strike (sin > 0, cos < 0)
	var stance_absorb := maxf(0.0, swing_sin * -swing_cos) * deg_to_rad(lerpf(14.0, 24.0, run_factor)) * clampf(gait_amp, 0.0, 1.1)
	var gait_knee_x := -(swing_knee_bend + stance_absorb + deg_to_rad(4.0))

	# Ankle cycle: dorsiflexed (+X) at heel strike (sin > 0), plantarflexed (-X) at toe-off (sin < 0)
	var gait_ankle_x := swing_sin * deg_to_rad(lerpf(16.0, 26.0, run_factor)) * clampf(gait_amp, 0.0, 1.2) - swing_knee_bend * 0.25

	# B. Deep Human Crouch Pose (Hips flex forward, knees bend back cleanly, ankles dorsiflex to keep feet flat)
	var crouch_offset := deg_to_rad(7.0 if is_left else -7.0) # Slightly staggered tactical crouch stance
	var crouch_hip_x := deg_to_rad(56.0) + crouch_offset
	var crouch_knee_x := -deg_to_rad(94.0)
	var crouch_ankle_x := deg_to_rad(38.0)

	# Blend ground gait with crouch and landing shock absorption
	var land_hip := deg_to_rad(28.0) * landing_compression
	var land_knee := -deg_to_rad(58.0) * landing_compression
	var land_ankle := deg_to_rad(26.0) * landing_compression

	var ground_hip_x := lerpf(gait_hip_x, crouch_hip_x + gait_hip_x * 0.55, crouch_w) + land_hip
	var ground_knee_x := lerpf(gait_knee_x, crouch_knee_x + gait_knee_x * 0.45, crouch_w) + land_knee
	var ground_ankle_x := lerpf(gait_ankle_x, crouch_ankle_x + gait_ankle_x * 0.4, crouch_w) + land_ankle

	# C. Airborne Jump & Fall Kinematics (asymmetric athletic lead-knee drive & trailing leg extension)
	var rise_ratio := clampf(vert_vel / JUMP_VELOCITY, -1.0, 1.0)
	var air_hip_x: float
	var air_knee_x: float
	var air_ankle_x: float

	if is_left:
		# Lead leg drives knee upward during jump ascent, extends slightly to catch landing on descent
		air_hip_x = lerpf(deg_to_rad(34.0), deg_to_rad(64.0), (rise_ratio + 1.0) * 0.5)
		air_knee_x = lerpf(-deg_to_rad(48.0), -deg_to_rad(86.0), (rise_ratio + 1.0) * 0.5)
		air_ankle_x = deg_to_rad(12.0) * -rise_ratio
	else:
		# Trailing push-off leg extends on liftoff and tucks at apex
		air_hip_x = lerpf(deg_to_rad(24.0), -deg_to_rad(14.0), (rise_ratio + 1.0) * 0.5)
		air_knee_x = lerpf(-deg_to_rad(38.0), -deg_to_rad(54.0), (rise_ratio + 1.0) * 0.5)
		air_ankle_x = -deg_to_rad(22.0) * maxf(0.0, rise_ratio)

	# Final blended joint angles
	var final_hip_x := lerpf(ground_hip_x, air_hip_x, air_w)
	var final_knee_x := lerpf(ground_knee_x, air_knee_x, air_w)
	var final_ankle_x := lerpf(ground_ankle_x, air_ankle_x, air_w)

	# Lateral hip abduction during strafing & crouch knee turnout
	var side_sign := -1.0 if is_left else 1.0
	var strafe_abduction := -strafe_norm * swing_sin * deg_to_rad(14.0) + side_sign * deg_to_rad(4.5) * crouch_w
	var hip_twist_y := side_sign * deg_to_rad(6.0) * crouch_w

	hip_node.rotation = Vector3(final_hip_x, hip_twist_y, strafe_abduction)
	knee_node.rotation = Vector3(final_knee_x, 0.0, 0.0)
	ankle_node.rotation = Vector3(final_ankle_x, 0.0, 0.0)

func apply_look_delta(rel: Vector2) -> void:
	if is_dead:
		return
	var sens := MOUSE_SENSITIVITY / RIFLE_ZOOM_FACTOR if is_ads else MOUSE_SENSITIVITY
	yaw -= rel.x * sens
	pitch = clampf(pitch - rel.y * sens, deg_to_rad(-85.0), deg_to_rad(85.0))

func start_reload() -> void:
	if is_dead or is_reloading:
		return
	if ammo_in_mag >= RIFLE_MAGAZINE or reserve_ammo <= 0:
		return
	is_reloading = true
	reload_timer = RIFLE_RELOAD_TIME

func _finish_reload() -> void:
	is_reloading = false
	var needed := RIFLE_MAGAZINE - ammo_in_mag
	var taken := mini(needed, reserve_ammo)
	ammo_in_mag += taken
	reserve_ammo -= taken

func try_fire_rifle() -> bool:
	if is_dead or is_reloading or fire_cooldown > 0.0:
		return false
	if ammo_in_mag <= 0:
		start_reload()
		return false

	ammo_in_mag -= 1
	fire_cooldown = 1.0 / RIFLE_FIRE_RATE
	shots_fired_count += 1

	if is_local_player and is_instance_valid(fp_muzzle_flash):
		fp_muzzle_flash.visible = true
		fp_muzzle_light.light_energy = 3.6
		fp_flash_timer = 0.055

	var eye_origin := head_pivot.global_position
	var aim_basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, clampf(pitch + recoil_pitch_offset, deg_to_rad(-85.0), deg_to_rad(85.0)))
	var forward_dir := -aim_basis.z.normalized()

	var spread_deg: float = RIFLE_ADS_SPREAD_DEG if is_ads else RIFLE_BASE_SPREAD_DEG
	if is_bot:
		spread_deg = BOT_AIM_SPREAD_DEG
	if scripted_input_active:
		spread_deg = 0.0

	if spread_deg > 0.001:
		var spread_rad := deg_to_rad(spread_deg)
		var rx := randf_range(-spread_rad, spread_rad)
		var ry := randf_range(-spread_rad, spread_rad)
		forward_dir = (aim_basis * Vector3(rx, ry, -1.0)).normalized()

	var ray_end := eye_origin + forward_dir * RIFLE_RANGE
	var space_state := get_world_3d().direct_space_state
	var rq := PhysicsRayQueryParameters3D.create(eye_origin, ray_end)
	rq.exclude = [get_rid()]
	rq.collision_mask = 1 | 2
	var result := space_state.intersect_ray(rq)

	var hit_pos := ray_end
	var hit_obj: Object = null
	var is_headshot: bool = false

	if not result.is_empty():
		hit_pos = result["position"]
		hit_obj = result["collider"]
		if hit_obj is StickFighter:
			var victim := hit_obj as StickFighter
			var local_hit_y := hit_pos.y - victim.global_position.y
			is_headshot = local_hit_y >= 1.42
			var dmg := RIFLE_DAMAGE * (HEADSHOT_MULTIPLIER if is_headshot else 1.0)
			shots_hit_count += 1
			victim.take_damage(dmg, fighter_id, display_name, is_headshot)

	var muzzle_origin := eye_origin + aim_basis * Vector3(0.18, -0.14, -0.55)
	if is_local_player and is_instance_valid(fp_muzzle_marker):
		muzzle_origin = fp_muzzle_marker.global_position
	elif is_instance_valid(stick_rifle_muzzle):
		muzzle_origin = stick_rifle_muzzle.global_position

	if not scripted_input_active:
		recoil_pitch_offset = minf(recoil_pitch_offset + deg_to_rad(RIFLE_RECOIL_DEG), deg_to_rad(6.0))

	fired_shot.emit(self, muzzle_origin, hit_pos, neon_color, hit_obj, is_headshot)
	return true

func take_damage(amount: float, attacker_id: int, attacker_name: String, hit_head: bool) -> void:
	if is_dead or is_spectating or invuln_timer > 0.0:
		return

	var final_health_dmg := amount
	if armour > 0.0:
		var absorbed := minf(armour, amount * ARMOUR_ABSORPTION)
		armour -= absorbed
		final_health_dmg = amount - absorbed

	health = maxf(0.0, health - final_health_dmg)
	trigger_hit_flash(HIT_FLASH_DURATION * (1.25 if hit_head else 1.0))
	_update_neon_health_and_flash()
	damaged.emit(self, attacker_id, final_health_dmg, hit_head)

	if health <= 0.0:
		_die(attacker_id, attacker_name)

func _die(killer_id: int, killer_name: String) -> void:
	if is_dead:
		return
	is_dead = true
	deaths += 1
	respawn_timer = RESPAWN_DELAY
	velocity = Vector3.ZERO
	col_shape.set_deferred("disabled", true)
	stick_root.visible = false
	if is_instance_valid(fp_viewmodel_root):
		fp_viewmodel_root.visible = false
	died.emit(self, killer_id, killer_name)

func respawn_at(spawn_transform: Transform3D) -> void:
	global_position = spawn_transform.origin
	prev_global_pos = global_position
	var fwd := -spawn_transform.basis.z
	yaw = atan2(-fwd.x, -fwd.z)
	pitch = 0.0
	recoil_pitch_offset = 0.0
	rotation.y = yaw
	velocity = Vector3.ZERO
	smoothed_local_vel = Vector3.ZERO

	health = MAX_HEALTH
	armour = STARTING_ARMOUR
	ammo_in_mag = RIFLE_MAGAZINE
	reserve_ammo = RIFLE_RESERVE_MAX
	is_reloading = false
	is_dead = false
	invuln_timer = SPAWN_INVULN_TIME
	hit_flash_timer = 0.0
	_update_neon_health_and_flash()

	if not is_spectating:
		col_shape.set_deferred("disabled", false)
		stick_root.visible = true
		if is_instance_valid(fp_viewmodel_root):
			fp_viewmodel_root.visible = true

func set_spectating_state(spectating: bool) -> void:
	is_spectating = spectating
	velocity = Vector3.ZERO
	col_shape.set_deferred("disabled", spectating or is_dead)
	stick_root.visible = not spectating and not is_dead
	if is_instance_valid(fp_viewmodel_root):
		fp_viewmodel_root.visible = not spectating and not is_dead
	if is_instance_valid(camera):
		camera.current = (is_local_player and not spectating)
