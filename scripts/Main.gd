extends Node3D

const LobbyPreview = preload("res://scripts/LobbyPreview.gd")
const District = preload("res://scripts/FuzhouScenery.gd")
const RunnerScript = preload("res://scripts/Runner.gd")
const LightSchedule = preload("res://scripts/LightSchedule.gd")
const MatchRanking = preload("res://scripts/MatchRanking.gd")
const UI_GOLD_PANEL = preload("res://assets/vendor/kenney/ui/panels/yellow_panel.png")
const BGM_STREAM := preload("res://assets/audio/lantern_sprint.mp3")
const PHASE_WARNING_STREAM := preload("res://assets/audio/phase_warning_single_beep.wav")
const WEBSOCKET_URL := "wss://127.0.0.1:3444/ws"
const CA_CERTIFICATE_PATH := "res://certificates/red-light-runner-ca.pem"
const PORTABLE_CERT_DIR := "user://mobile-certs"
const SETUP_HTTP_PORT := 3081
const QR_REFRESH_INTERVAL_SECONDS := 4.0
const PHASE_BEEP_ADVANCE_SECONDS := 0.2
const MIN_OBSTACLES_PER_LANE := 2
const MAX_OBSTACLES_PER_LANE := 2
const OBSTACLE_SPAWN_MAX_Z := 2.0
const OBSTACLE_SPAWN_MIN_Z := -18.2
const OBSTACLE_MIN_SPACING := 4.2
const BARREL_TRACK_RIGHT_X := 9.4
const BARREL_TRACK_LEFT_X := -9.4
const BARREL_WARNING_SECONDS := 3.0
const BARREL_ROLL_SECONDS := 5.0
const BARREL_CYCLE_SECONDS := 10.0
const BARREL_COLLISION_X := 0.56
const BARREL_COLLISION_Z := 0.72
const LANE_COLORS := [
	Color("4ce58a"),
	Color("f5c453"),
	Color("65bfff"),
	Color("ff8c68"),
]
const TELEMETRY_TIMEOUT_MS := 2500
const RUN_CONFIRM_MS := 120

@onready var course: Node3D = $Course
@onready var runners_root: Node3D = $Runners
@onready var camera: Camera3D = $Camera3D
@onready var game_backdrop = $HUD/Root/GameBackdrop
@onready var traffic_light_2d: Control = game_backdrop.signal_lamp
@onready var phase_panel: Control = game_backdrop.phase
@onready var bottom_bar: Control = game_backdrop.bottom
@onready var result_toast = $HUD/Root/ResultToast
@onready var pause_panel: Control = $HUD/Root/PausePanel
@onready var resume_button: Button = $HUD/Root/PausePanel/PauseMargin/PauseLayout/ButtonRow/ResumeButton
@onready var pause_settings_button: Button = $HUD/Root/PausePanel/PauseMargin/PauseLayout/ButtonRow/PauseSettingsButton
@onready var return_menu_button: Button = $HUD/Root/PausePanel/PauseMargin/PauseLayout/ButtonRow/ReturnMenuButton
@onready var lobby_panel: Control = $HUD/LobbyPanel
@onready var home = $HUD/LobbyPanel/Home
@onready var start_button: Button = home.start
@onready var settings_button: Button = home.settings
@onready var settings_panel: Control = $HUD/LobbyPanel/SettingsPanel
@onready var fullscreen_button: Button = $HUD/LobbyPanel/SettingsPanel/SettingsMargin/SettingsLayout/FullscreenButton
@onready var phase_caption_button: Button = $HUD/LobbyPanel/SettingsPanel/SettingsMargin/SettingsLayout/PhaseCaptionButton
@onready var bottom_progress_button: Button = $HUD/LobbyPanel/SettingsPanel/SettingsMargin/SettingsLayout/BottomProgressButton
@onready var effects_volume_slider: HSlider = $HUD/LobbyPanel/SettingsPanel/SettingsMargin/SettingsLayout/EffectsVolumeRow/EffectsVolumeSlider
@onready var effects_volume_value: Label = $HUD/LobbyPanel/SettingsPanel/SettingsMargin/SettingsLayout/EffectsVolumeRow/EffectsVolumeValue
@onready var music_volume_slider: HSlider = $HUD/LobbyPanel/SettingsPanel/SettingsMargin/SettingsLayout/MusicVolumeRow/MusicVolumeSlider
@onready var music_volume_value: Label = $HUD/LobbyPanel/SettingsPanel/SettingsMargin/SettingsLayout/MusicVolumeRow/MusicVolumeValue
@onready var item_mode_button: Button = $HUD/LobbyPanel/SettingsPanel/SettingsMargin/SettingsLayout/ItemModeButton
@onready var settings_back_button: Button = $HUD/LobbyPanel/SettingsPanel/SettingsMargin/SettingsLayout/SettingsBackButton
@onready var lobby_qr_code: TextureRect = $HUD/LobbyPanel/Home/Join/Code
@onready var lobby_qr_placeholder: Label = $HUD/LobbyPanel/Home/Join/Placeholder
@onready var lobby_qr_status: Label = $HUD/LobbyPanel/Home/Join/Status
@onready var refresh_qr_button: Button = home.refresh

var sfx := preload("res://scripts/RaceAudio.gd").new()
var preview := LobbyPreview.new()
var items := preload("res://scripts/RaceItems.gd").new()
var socket: WebSocketPeer
var hello_sent := false
var connected := false
var next_connect_at := 0
var runners: Array[Node3D] = []
var phone_to_lane: Dictionary = {}
var lane_assigned: Array[bool] = [false, false, false, false]
var lane_phone_ids: Array[String] = ["", "", "", ""]
var lane_ready: Array[bool] = [false, false, false, false]
var red_movement_seconds: Array[float] = [0.0, 0.0, 0.0, 0.0]
var lane_last_telemetry_ms: Array[int] = [0, 0, 0, 0]
var lane_run_candidate_ms: Array[int] = [0, 0, 0, 0]
var lane_effective_running: Array[bool] = [false, false, false, false]
var lane_names: Array[String] = ["等待玩家", "等待玩家", "等待玩家", "等待玩家"]
var next_lane := 0
var focus_lane := 0
var participants: Array[int] = []
var rejected_phone_ids: Dictionary = {}

var light_phase := "ready"
var phase_elapsed := 0.0
var phase_duration := 0.0
var returning_to_green := false
var round_elapsed := 0.0
var round_active := false
var match_started := false
var match_finished := false
var paused := false
var pause_settings_open := false
var demo_mode := false
var rng := RandomNumberGenerator.new()
var qr_request_running := false
var qr_code_available := false
var gold_button_style: StyleBoxTexture
var button_visual_state: Dictionary = {}
var button_motion_states: Dictionary = {}
var hovered_buttons: Dictionary = {}
var managed_web_server_pid := -1
var phase_caption_visible := true
var bottom_progress_visible := true
var music_player: AudioStreamPlayer
var void_audio := preload("res://scripts/VoidAudio.gd").new()
var phase_warning_player: AudioStreamPlayer
var music_volume := 0.55
var effects_volume := 0.8
var phase_warning_played := false
var item_mode_enabled := false
var settings_path := "user://settings.cfg"
var selected_map := 0
var obstacle_data: Array[Dictionary] = []
var obstacle_cycle_elapsed := 0.0
var barrel_cycle_elapsed := 0.0
var barrel_cycle_index := -1
var barrel_spawn_z := -8.0
var barrel_world_x := BARREL_TRACK_RIGHT_X
var barrel_origin := BARREL_TRACK_RIGHT_X
var barrel_warning_left := 0.0
var barrel_rolling := false


func _ready() -> void:
	get_tree().root.min_size = Vector2i(960, 540)
	rng.randomize()
	game_backdrop.game = self
	_build_runners()
	get_viewport().size_changed.connect(_fit_track)
	_fit_track()
	camera.look_at_from_position(Vector3(0.0, 33.0, 29.0), Vector3(0.0, 0.0, -6.35))
	course.set_light("red")
	_set_phase("ready")
	demo_mode = OS.has_environment("RLR_DEMO")
	_setup_audio_players()
	add_child(items)
	items.setup(self)
	_load_settings()
	if OS.has_environment("RLR_ITEM_MODE"):
		item_mode_enabled = true
	_connect_lobby_controls()
	_apply_phase_caption_visibility()
	_apply_bottom_progress_visibility()
	_apply_item_mode_button()
	_apply_audio_volumes()
	home.colors = LANE_COLORS
	settings_panel.visibility_changed.connect(_sync_settings_overlay)
	preview.name = "LobbyPreview"
	add_child(preview)
	preview.setup(course, LANE_COLORS)
	_apply_map(selected_map)
	home.map_chosen.connect(_on_map_chosen)
	preview.cue_changed.connect(home.show_cue)
	_show_preview(true)
	if demo_mode:
		start_round()
	_update_hud()
	if not OS.has_feature("editor"):
		_start_bundled_web_controller()
	connect_socket()
	call_deferred("_refresh_lobby_qr")
	if OS.has_environment("RLR_CAPTURE") or OS.get_cmdline_user_args().has("--capture"):
		_capture_preview()


func _on_map_chosen(index: int) -> void:
	if match_started or settings_panel.visible or index == selected_map:
		return
	_apply_map(index)
	sfx.play("click", -7.0)
	_save_settings()


func _apply_map(index: int) -> void:
	selected_map = clampi(index, 0, District.TITLES.size() - 1)
	course.select_map(selected_map)
	var material: ShaderMaterial = $WorldEnvironment.environment.sky.sky_material
	material.set_shader_parameter("district", selected_map)
	var backdrop: ShaderMaterial = preview.camera.environment.sky.sky_material
	backdrop.set_shader_parameter("district", selected_map)
	var tab: Button = home.maps.get_child(selected_map)
	tab.button_pressed = true
	home.queue_redraw()
	$Sun.light_color = [Color("ffe1c8"), Color("fff4d9"), Color("ffdfa7"), Color("fff5de")][selected_map]
	$Sun.light_energy = [0.58, 0.83, 0.78, 0.64][selected_map]


func _fit_track() -> void:
	# Keep the four lanes between the side panels even in a tall window.
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var half_height := tan(deg_to_rad(48.5 * 0.5)) * maxf(1.0, 16.0 / 9.0 / aspect)
	camera.fov = rad_to_deg(2.0 * atan(half_height))
	var sky: ShaderMaterial = $WorldEnvironment.environment.sky.sky_material
	sky.set_shader_parameter("view_span", 2.0 * half_height * Vector2(aspect, 1.0))


func _exit_tree() -> void:
	if managed_web_server_pid > 0:
		OS.kill(managed_web_server_pid)
		managed_web_server_pid = -1


func _start_bundled_web_controller() -> void:
	var application_dir := OS.get_executable_path().get_base_dir()
	var node_path := application_dir.path_join("runtime").path_join("node.exe")
	var server_path := application_dir.path_join("web-controller").path_join("server.mjs")
	if not FileAccess.file_exists(node_path) or not FileAccess.file_exists(server_path):
		push_warning("Bundled web-controller runtime is missing")
		return
	var args := PackedStringArray([server_path, "--portable", ProjectSettings.globalize_path(PORTABLE_CERT_DIR)])
	var process_id := OS.create_process(node_path, args, false)
	if process_id > 0:
		managed_web_server_pid = process_id
		print("[WEB] Bundled web-controller started: pid=", process_id)


func _setup_audio_players() -> void:
	add_child(sfx)
	music_player = AudioStreamPlayer.new()
	music_player.name = "MusicPlayer"
	add_child(music_player)
	var music_stream := BGM_STREAM.duplicate() as AudioStream
	if music_stream is AudioStreamMP3:
		(music_stream as AudioStreamMP3).loop = true
	music_player.stream = music_stream
	add_child(void_audio)
	void_audio.setup(music_player)

	phase_warning_player = AudioStreamPlayer.new()
	phase_warning_player.name = "PhaseWarningPlayer"
	add_child(phase_warning_player)
	phase_warning_player.stream = PHASE_WARNING_STREAM
	music_player.play()


func _connect_lobby_controls() -> void:
	game_backdrop.pause_button.pressed.connect(_set_game_paused.bind(true))
	result_toast.again.pressed.connect(start_round)
	result_toast.leave.pressed.connect(_return_to_menu)
	for button in [game_backdrop.pause_button, result_toast.again, result_toast.leave]:
		button.button_down.connect(sfx.play.bind("click", -10.0))
	for button in [resume_button, pause_settings_button, return_menu_button]:
		game_backdrop.action(button, Color("ffda46") if button == resume_button else Color("deecff"))
	start_button.pressed.connect(_on_start_button_pressed)
	settings_button.pressed.connect(_on_settings_button_pressed)
	settings_back_button.pressed.connect(_on_settings_back_pressed)
	fullscreen_button.pressed.connect(_on_fullscreen_button_pressed)
	phase_caption_button.pressed.connect(_on_phase_caption_button_pressed)
	bottom_progress_button.pressed.connect(_on_bottom_progress_button_pressed)
	item_mode_button.pressed.connect(_on_item_mode_button_pressed)
	refresh_qr_button.pressed.connect(_on_refresh_qr_button_pressed)
	resume_button.pressed.connect(_on_resume_button_pressed)
	pause_settings_button.pressed.connect(_on_pause_settings_button_pressed)
	return_menu_button.pressed.connect(_on_return_menu_button_pressed)
	effects_volume_slider.set_value_no_signal(roundf(effects_volume * 100.0))
	music_volume_slider.set_value_no_signal(roundf(music_volume * 100.0))
	effects_volume_slider.value_changed.connect(_on_effects_volume_changed)
	music_volume_slider.value_changed.connect(_on_music_volume_changed)
	_update_fullscreen_button()
	_build_gold_button_style()
	for button in [
		start_button,
		settings_button,
		refresh_qr_button,
		fullscreen_button,
		phase_caption_button,
		bottom_progress_button,
		item_mode_button,
		settings_back_button,
		resume_button,
		pause_settings_button,
		return_menu_button,
	]:
		_wire_button_feedback(button)


func _build_gold_button_style() -> void:
	gold_button_style = StyleBoxTexture.new()
	gold_button_style.texture = UI_GOLD_PANEL
	gold_button_style.texture_margin_left = 28.0
	gold_button_style.texture_margin_top = 22.0
	gold_button_style.texture_margin_right = 28.0
	gold_button_style.texture_margin_bottom = 34.0
	gold_button_style.modulate_color = Color(1.0, 0.78, 0.22, 1.0)


func _wire_button_feedback(button: Button) -> void:
	_wrap_button_for_motion(button)
	var button_id := button.get_instance_id()
	button_visual_state[button_id] = {
		"normal": button.get_theme_stylebox("normal"),
		"hover": button.get_theme_stylebox("hover"),
		"pressed": button.get_theme_stylebox("pressed"),
	}
	button.mouse_entered.connect(_on_feedback_button_mouse_entered.bind(button))
	button.mouse_exited.connect(_on_feedback_button_mouse_exited.bind(button))
	button.button_down.connect(_on_feedback_button_down.bind(button))
	button.button_down.connect(sfx.play.bind("click", -10.0))
	button.button_up.connect(_on_feedback_button_up.bind(button))


func _wrap_button_for_motion(button: Button) -> void:
	var parent := button.get_parent()
	if parent == null or parent.name.ends_with("MotionSlot"):
		return
	var child_index := button.get_index()
	var slot := Control.new()
	slot.name = button.name + "MotionSlot"
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var combined_minimum := button.get_combined_minimum_size()
	slot.custom_minimum_size = Vector2(
		maxf(button.custom_minimum_size.x, combined_minimum.x),
		maxf(button.custom_minimum_size.y, combined_minimum.y)
	)
	slot.size_flags_horizontal = button.size_flags_horizontal
	slot.size_flags_vertical = button.size_flags_vertical
	parent.remove_child(button)
	parent.add_child(slot)
	parent.move_child(slot, child_index)
	button.custom_minimum_size = Vector2.ZERO
	button.size_flags_horizontal = Control.SIZE_FILL
	button.size_flags_vertical = Control.SIZE_FILL
	slot.add_child(button)
	button.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.offset_left = 0.0
	button.offset_top = 0.0
	button.offset_right = 0.0
	button.offset_bottom = 0.0


func _on_feedback_button_mouse_entered(button: Button) -> void:
	if button.disabled:
		return
	hovered_buttons[button.get_instance_id()] = true
	_set_button_gold(button, true)
	_start_button_motion(button, "select")


func _on_feedback_button_mouse_exited(button: Button) -> void:
	hovered_buttons.erase(button.get_instance_id())
	_set_button_gold(button, false)
	_start_button_motion(button, "rest")


func _on_feedback_button_down(button: Button) -> void:
	if button.disabled:
		return
	_set_button_gold(button, true)
	_start_button_motion(button, "press")


func _on_feedback_button_up(button: Button) -> void:
	if button.disabled:
		return
	if hovered_buttons.has(button.get_instance_id()):
		_set_button_gold(button, true)
		_start_button_motion(button, "select", 0.18)


func _set_button_gold(button: Button, gold: bool) -> void:
	var button_id := button.get_instance_id()
	if not button_visual_state.has(button_id):
		return
	var saved: Dictionary = button_visual_state[button_id]
	var selected: StyleBox = saved.hover if home.is_ancestor_of(button) else gold_button_style
	for state in ["normal", "hover", "pressed"]:
		var style: StyleBox = selected if gold else saved.get(state)
		if style != null:
			button.add_theme_stylebox_override(state, style)


func _start_button_motion(button: Button, mode: String, elapsed_offset := 0.0) -> void:
	button.pivot_offset = button.size * 0.5
	var button_id := button.get_instance_id()
	button_motion_states[button_id] = {
		"button": button,
		"mode": mode,
		"elapsed": elapsed_offset,
		"start_scale": button.scale.x,
		"start_rotation": button.rotation,
	}


func _update_button_motions(delta: float) -> void:
	for button_id in button_motion_states.keys():
		var state: Dictionary = button_motion_states[button_id]
		var button := state.button as Button
		if not is_instance_valid(button):
			button_motion_states.erase(button_id)
			continue
		state.elapsed += delta
		var elapsed: float = state.elapsed
		var mode: String = state.mode
		if mode == "select":
			var morph_t := clampf(elapsed / 0.16, 0.0, 1.0)
			var eased_morph := 1.0 - pow(1.0 - morph_t, 3.0)
			var scale_value := lerpf(state.start_scale, 1.09, eased_morph)
			scale_value += sin(morph_t * PI) * 0.055
			button.scale = Vector2.ONE * scale_value
			var shake_t := clampf(elapsed / 0.30, 0.0, 1.0)
			var shake_strength := (1.0 - shake_t) * 0.040
			button.rotation = sin(elapsed * 82.0) * shake_strength
			if elapsed >= 0.30:
				button.scale = Vector2(1.09, 1.09)
				button.rotation = 0.0
				button_motion_states.erase(button_id)
		elif mode == "press":
			var press_t := clampf(elapsed / 0.24, 0.0, 1.0)
			var pulse := sin(press_t * PI)
			var decay := 1.0 - press_t
			button.scale = Vector2.ONE * (1.09 + pulse * 0.07)
			button.rotation = sin(elapsed * 94.0) * 0.052 * decay
			if elapsed >= 0.24:
				if hovered_buttons.has(button_id):
					_start_button_motion(button, "select", 0.18)
				else:
					_start_button_motion(button, "rest")
		else:
			var rest_t := clampf(elapsed / 0.14, 0.0, 1.0)
			var eased_rest := 1.0 - pow(1.0 - rest_t, 3.0)
			var resting_scale := lerpf(state.start_scale, 1.0, eased_rest)
			button.scale = Vector2.ONE * resting_scale
			button.rotation = lerpf(state.start_rotation, 0.0, eased_rest)
			if elapsed >= 0.14:
				button.scale = Vector2.ONE
				button.rotation = 0.0
				button_motion_states.erase(button_id)


func _on_start_button_pressed() -> void:
	if demo_mode or _can_start_match():
		start_round()


func _show_preview(active: bool) -> void:
	runners_root.visible = not active
	$Sun.visible = not active
	$HUD/Root.visible = not active
	if active:
		preview.begin()
	else:
		preview.end()
		camera.make_current()


func _sync_settings_overlay() -> void:
	$HUD/LobbyPanel/SettingsShade.visible = settings_panel.visible
	home.visible = not settings_panel.visible and not match_started


func _on_settings_button_pressed() -> void:
	settings_panel.visible = true


func _on_settings_back_pressed() -> void:
	settings_panel.visible = false
	if pause_settings_open:
		pause_settings_open = false
		pause_panel.visible = paused and match_started
		lobby_panel.visible = false


func _on_fullscreen_button_pressed() -> void:
	var fullscreen := DisplayServer.window_get_mode() in [
		DisplayServer.WINDOW_MODE_FULLSCREEN,
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
	]
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_WINDOWED if fullscreen else DisplayServer.WINDOW_MODE_FULLSCREEN
	)
	_update_fullscreen_button(not fullscreen)


func _on_phase_caption_button_pressed() -> void:
	phase_caption_visible = not phase_caption_visible
	_apply_phase_caption_visibility()
	_save_settings()


func _on_bottom_progress_button_pressed() -> void:
	bottom_progress_visible = not bottom_progress_visible
	_apply_bottom_progress_visibility()
	_save_settings()


func _on_item_mode_button_pressed() -> void:
	item_mode_enabled = not item_mode_enabled
	_apply_item_mode_button()
	_save_settings()


func _apply_item_mode_button() -> void:
	item_mode_button.text = "道具模式：开启" if item_mode_enabled else "道具模式：关闭"
	preview.item_mode = item_mode_enabled


func _on_effects_volume_changed(value: float) -> void:
	effects_volume = clampf(value / 100.0, 0.0, 1.0)
	_apply_audio_volumes()
	_save_settings()


func _on_music_volume_changed(value: float) -> void:
	music_volume = clampf(value / 100.0, 0.0, 1.0)
	_apply_audio_volumes()
	_save_settings()


func _apply_audio_volumes() -> void:
	sfx.set_level(effects_volume)
	if music_player != null:
		music_player.volume_db = linear_to_db(maxf(music_volume, 0.0001)) if music_volume > 0.0 else -80.0
		void_audio.mix_channels()
	if phase_warning_player != null:
		phase_warning_player.volume_db = (
			linear_to_db(maxf(effects_volume, 0.0001)) if effects_volume > 0.0 else -80.0
		)
	if effects_volume_value != null:
		effects_volume_value.text = "%d%%" % roundi(effects_volume * 100.0)
	if music_volume_value != null:
		music_volume_value.text = "%d%%" % roundi(music_volume * 100.0)


func _apply_phase_caption_visibility() -> void:
	phase_panel.visible = phase_caption_visible
	phase_caption_button.text = (
		"红绿灯字幕框：显示" if phase_caption_visible else "红绿灯字幕框：隐藏"
	)


func _apply_bottom_progress_visibility() -> void:
	bottom_bar.visible = bottom_progress_visible
	bottom_progress_button.text = (
		"底部进度面板：显示" if bottom_progress_visible else "底部进度面板：隐藏"
	)


func _load_settings() -> void:
	var settings := ConfigFile.new()
	if settings.load(settings_path) == OK:
		phase_caption_visible = bool(settings.get_value("display", "phase_caption", true))
		bottom_progress_visible = bool(settings.get_value("display", "bottom_progress", true))
		item_mode_enabled = bool(settings.get_value("gameplay", "item_mode", false))
		selected_map = int(settings.get_value("gameplay", "map", 0))
		music_volume = clampf(float(settings.get_value("audio", "music_volume", 0.55)), 0.0, 1.0)
		effects_volume = clampf(float(settings.get_value("audio", "effects_volume", 0.8)), 0.0, 1.0)


func _save_settings() -> void:
	var settings := ConfigFile.new()
	settings.load(settings_path)
	settings.set_value("display", "phase_caption", phase_caption_visible)
	settings.set_value("display", "bottom_progress", bottom_progress_visible)
	settings.set_value("gameplay", "item_mode", item_mode_enabled)
	settings.set_value("gameplay", "map", selected_map)
	settings.set_value("audio", "music_volume", music_volume)
	settings.set_value("audio", "effects_volume", effects_volume)
	settings.save(settings_path)


func _update_fullscreen_button(force_state = null) -> void:
	var fullscreen: bool
	if force_state is bool:
		fullscreen = force_state
	else:
		fullscreen = DisplayServer.window_get_mode() in [
			DisplayServer.WINDOW_MODE_FULLSCREEN,
			DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
		]
	fullscreen_button.text = "全屏显示：已开启" if fullscreen else "全屏显示：关闭"


func _on_refresh_qr_button_pressed() -> void:
	_refresh_lobby_qr(true)


func _refresh_lobby_qr(force_refresh := false) -> void:
	if qr_request_running:
		return
	if qr_code_available and not force_refresh:
		return
	qr_request_running = true
	if force_refresh:
		qr_code_available = false
	lobby_qr_code.visible = false
	lobby_qr_placeholder.visible = true
	lobby_qr_placeholder.text = "正在获取二维码…"
	lobby_qr_status.text = "正在连接手机服务…"

	var svg_text := await _fetch_lobby_qr_svg()
	if not is_inside_tree():
		return
	var image := Image.new()
	var image_error := OK
	if not svg_text.is_empty():
		image_error = image.load_svg_from_string(svg_text, 1.0)
	if not svg_text.is_empty() and image_error == OK:
		lobby_qr_code.texture = ImageTexture.create_from_image(image)
		lobby_qr_code.visible = true
		lobby_qr_placeholder.visible = false
		lobby_qr_status.text = "手机和电脑连接同一 Wi-Fi\n首次扫码请按提示安装证书"
		qr_code_available = true
	else:
		lobby_qr_placeholder.text = "手机服务未连接\n正在尝试重连…"
		lobby_qr_status.text = "首次启动需要几秒钟\n请确认电脑已连接 Wi-Fi" if not OS.has_feature("editor") else "请先启动手机服务\nweb-controller/start.ps1"
	qr_request_running = false

	if not qr_code_available and not match_started:
		await get_tree().create_timer(QR_REFRESH_INTERVAL_SECONDS).timeout
		if is_inside_tree() and not match_started and not qr_code_available:
			_refresh_lobby_qr()


func _fetch_lobby_qr_svg() -> String:
	var client := HTTPClient.new()
	var error := client.connect_to_host("127.0.0.1", SETUP_HTTP_PORT)
	if error != OK:
		return ""

	var deadline := Time.get_ticks_msec() + 2500
	while client.get_status() in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
		client.poll()
		if Time.get_ticks_msec() >= deadline:
			client.close()
			return ""
		await get_tree().process_frame
	if client.get_status() != HTTPClient.STATUS_CONNECTED:
		client.close()
		return ""

	error = client.request(HTTPClient.METHOD_GET, "/api/qr.svg?target=setup", PackedStringArray())
	if error != OK:
		client.close()
		return ""
	deadline = Time.get_ticks_msec() + 2500
	while client.get_status() == HTTPClient.STATUS_REQUESTING:
		client.poll()
		if Time.get_ticks_msec() >= deadline:
			client.close()
			return ""
		await get_tree().process_frame

	var body := PackedByteArray()
	while client.get_status() == HTTPClient.STATUS_BODY:
		client.poll()
		body.append_array(client.read_response_body_chunk())
		if Time.get_ticks_msec() >= deadline:
			client.close()
			return ""
		await get_tree().process_frame

	var response_code := client.get_response_code()
	client.close()
	if response_code != 200 or body.is_empty():
		return ""
	return body.get_string_from_utf8()


func _build_runners() -> void:
	for index in 4:
		var runner: Node3D = RunnerScript.new()
		runner.name = "Runner%d" % (index + 1)
		runners_root.add_child(runner)
		runner.setup(index, LANE_COLORS[index], course.LANE_X[index], course.START_Z)
		runner.name_label.visible = false
		runners.append(runner)


func _set_game_paused(value: bool) -> void:
	if not match_started or match_finished:
		return
	paused = value
	sfx.set_paused(paused)
	void_audio.paused = paused
	void_audio.mix_channels()
	if not paused and items.power == "stop":
		items._sync_freeze()
	items.send_states(true)
	runners_root.process_mode = Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT
	pause_settings_open = false
	settings_panel.visible = false
	pause_panel.visible = paused
	lobby_panel.visible = false


func _on_resume_button_pressed() -> void:
	_set_game_paused(false)


func _on_pause_settings_button_pressed() -> void:
	if not paused or not match_started:
		return
	pause_settings_open = true
	pause_panel.visible = false
	lobby_panel.visible = true
	settings_panel.visible = true


func _on_return_menu_button_pressed() -> void:
	_return_to_menu()


func _return_to_menu() -> void:
	items.reset()
	item_mode_button.disabled = false
	runners_root.process_mode = Node.PROCESS_MODE_INHERIT
	sfx.stop_all()
	paused = false
	pause_settings_open = false
	match_started = false
	match_finished = false
	round_active = false
	round_elapsed = 0.0
	phase_elapsed = 0.0
	phase_duration = 0.0
	participants.clear()
	for index in runners.size():
		var runner: Node3D = runners[index]
		runner.reset_runner()
		lane_run_candidate_ms[index] = 0
		lane_effective_running[index] = false
		red_movement_seconds[index] = 0.0
	course.clear_spike_traps()
	course.hide_rolling_barrel()
	obstacle_data.clear()
	result_toast.visible = false
	pause_panel.visible = false
	settings_panel.visible = false
	lobby_panel.visible = true
	_set_phase("ready")
	_show_preview(true)
	_sync_settings_overlay()
	if not qr_code_available:
		_refresh_lobby_qr()
	_broadcast_lobby_state()
	_update_hud()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if key_event.echo or not key_event.pressed:
		return
	match key_event.keycode:
		KEY_SPACE:
			if not settings_panel.visible and (not match_started or match_finished) and _can_start_match():
				start_round()
		KEY_ESCAPE:
			if settings_panel.visible:
				_on_settings_back_pressed()
			elif match_finished:
				_return_to_menu()
			elif match_started:
				_set_game_paused(not paused)
		KEY_P:
			if match_started and not match_finished:
				_set_game_paused(not paused)


func _process(delta: float) -> void:
	poll_socket()
	if not match_started:
		preview.advance(delta)
		home.loop_fade.modulate.a = preview.loop_fade
	elif not paused:
		_update_game(delta)
	_update_telemetry_timeouts()
	_update_hud()
	_update_button_motions(delta)


func start_round() -> void:
	if match_started and not match_finished:
		return
	if not demo_mode and not _can_start_match():
		return
	sfx.stop_all()
	sfx.play("click", -5.0, 1.35)
	_show_preview(false)
	match_started = true
	match_finished = false
	round_active = true
	paused = false
	pause_settings_open = false
	round_elapsed = 0.0
	result_toast.visible = false
	pause_panel.visible = false
	settings_panel.visible = false
	lobby_panel.visible = false
	participants.clear()

	for index in runners.size():
		var runner: Node3D = runners[index]
		runner.reset_runner()
		lane_run_candidate_ms[index] = 0
		lane_effective_running[index] = false
		red_movement_seconds[index] = 0.0
		if lane_assigned[index] and runner.connected and lane_ready[index]:
			participants.append(index)
			runner.participating = true

	if participants.is_empty() and demo_mode:
		participants.append(0)
		runners[0].participating = true

	_prepare_round_obstacles()
	items.reset()
	item_mode_button.disabled = true
	_set_phase("green")
	_broadcast_lobby_state()
	_send_game_message({ "type": "match-start" })
	items.send_states(true)


func _has_course_traps() -> bool:
	return item_mode_enabled and selected_map != District.Map.ZHICHENG


func _prepare_round_obstacles() -> void:
	course.clear_spike_traps()
	obstacle_data.clear()
	barrel_cycle_elapsed = 0.0
	barrel_cycle_index = -1
	barrel_world_x = BARREL_TRACK_RIGHT_X
	barrel_warning_left = 0.0
	barrel_rolling = false
	sfx.players.barrel.stop()
	if not _has_course_traps():
		return

	var obstacle_count := rng.randi_range(MIN_OBSTACLES_PER_LANE, MAX_OBSTACLES_PER_LANE)
	obstacle_cycle_elapsed = rng.randf_range(1.0, 4.5)
	if OS.has_environment("RLR_ITEM_MODE"):
		obstacle_cycle_elapsed = 0.45
	course.ensure_rolling_barrel()
	course.hide_rolling_barrel()
	for obstacle_index in obstacle_count:
		for lane in runners.size():
			var z_value := _pick_obstacle_z(lane, obstacle_index, obstacle_count)
			obstacle_data.append({
				"kind": "spike",
				"lane": lane,
				"z": z_value,
				"hit": false,
			})
			course.add_spike_trap(lane, z_value, rng.randf_range(-14.0, 14.0))
	_update_rolling_barrel(0.0)


func _pick_obstacle_z(lane: int, obstacle_index: int, obstacle_count: int) -> float:
	for _attempt in 32:
		var candidate := rng.randf_range(OBSTACLE_SPAWN_MIN_Z, OBSTACLE_SPAWN_MAX_Z)
		var valid := true
		for obstacle in obstacle_data:
			if int(obstacle.lane) == lane and absf(float(obstacle.z) - candidate) < OBSTACLE_MIN_SPACING:
				valid = false
				break
		if valid:
			return candidate
	var span := OBSTACLE_SPAWN_MAX_Z - OBSTACLE_SPAWN_MIN_Z
	return OBSTACLE_SPAWN_MAX_Z - span * (float(obstacle_index) + 0.5) / float(obstacle_count)


func _update_random_obstacles(delta: float) -> void:
	if not _has_course_traps():
		return
	obstacle_cycle_elapsed = fmod(
		obstacle_cycle_elapsed + delta,
		course.SPIKE_CYCLE_SECONDS
	)
	var spikes_active: bool = course.update_spike_cycle(obstacle_cycle_elapsed)
	if not spikes_active:
		for obstacle in obstacle_data:
			obstacle["hit"] = false
			if obstacle.has("hit_by"):
				obstacle.hit_by.clear()
			obstacle["active_now"] = false
	else:
		for obstacle in obstacle_data:
			obstacle["active_now"] = true
			if not obstacle.has("hit_by"):
				obstacle["hit_by"] = {}
			for lane in participants:
				var runner: Node3D = runners[lane]
				if (runner.track_index != int(obstacle.lane) or obstacle.hit_by.has(lane)
						or not items.live(lane) or items.shielded(lane)
						or absf(runner.position.z - float(obstacle.z)) > 0.52):
					continue
				runner.apply_obstacle_hit()
				sfx.play("spring", -6.0)
				sfx.play("stomp", -12.0, 1.16)
				obstacle["hit"] = true
				obstacle.hit_by[lane] = true
	_update_rolling_barrel(delta)


func _runner_on_active_spike(lane: int) -> bool:
	if not _has_course_traps():
		return false
	var runner: Node3D = runners[lane]
	for obstacle in obstacle_data:
		if (
			int(obstacle.lane) == runner.track_index
			and obstacle.get("active_now", false) == true
			and absf(runner.position.z - float(obstacle.z)) <= 0.52
		):
			return true
	return false


func _pick_barrel_z() -> float:
	# Choose a visible section of the verge. The tree canopy overhangs the
	# left on Nanhou Street. Keep the same clear zones for every district.
	var best_z := OBSTACLE_SPAWN_MIN_Z
	var best_clearance := -1.0
	for attempt in 80:
		var z := rng.randf_range(OBSTACLE_SPAWN_MIN_Z, OBSTACLE_SPAWN_MAX_Z)
		if barrel_origin < 0.0:
			if z > -13.8 and z < -1.0:
				continue
		elif (z > -14.0 and z < -7.0) or (z > -3.8 and z < 0.0):
			continue
		var clearance := INF
		for obstacle in obstacle_data:
			clearance = minf(clearance, absf(float(obstacle.z) - z))
		if clearance >= 1.3:
			return z
		if clearance > best_clearance:
			best_clearance = clearance
			best_z = z
	return best_z


func _update_rolling_barrel(delta: float) -> void:
	barrel_cycle_elapsed += delta
	var cycle_index := floori(barrel_cycle_elapsed / BARREL_CYCLE_SECONDS)
	var cycle_time := fmod(barrel_cycle_elapsed, BARREL_CYCLE_SECONDS)
	if cycle_index != barrel_cycle_index:
		if barrel_cycle_index < 0:
			barrel_origin = BARREL_TRACK_LEFT_X if rng.randf() < 0.5 else BARREL_TRACK_RIGHT_X
		else:
			barrel_origin = -barrel_origin
		barrel_cycle_index = cycle_index
		barrel_spawn_z = _pick_barrel_z()
		sfx.play("wood", -10.0, 1.4)
	barrel_warning_left = maxf(BARREL_WARNING_SECONDS - cycle_time, 0.0)
	var moving_time := cycle_time - BARREL_WARNING_SECONDS
	var rolling := moving_time >= 0.0 and moving_time < BARREL_ROLL_SECONDS
	if rolling != barrel_rolling:
		if rolling:
			sfx.play("barrel", -13.0)
		else:
			sfx.players.barrel.stop()
	barrel_rolling = rolling
	if moving_time >= BARREL_ROLL_SECONDS:
		course.hide_rolling_barrel()
		return
	var progress := maxf(0.0, moving_time / BARREL_ROLL_SECONDS)
	barrel_world_x = lerpf(barrel_origin, -barrel_origin, progress)
	var roll_degrees := rad_to_deg((barrel_origin - barrel_world_x) / 0.63)
	course.update_rolling_barrel_visual(barrel_world_x, barrel_spawn_z, roll_degrees, true)
	if rolling:
		_check_rolling_barrel_collisions()


func _check_rolling_barrel_collisions() -> void:
	for lane in runners.size():
		var runner: Node3D = runners[lane]
		if (
			not runner.participating
			or runner.eliminated
			or runner.finished
			or runner.stunned
		):
			continue
		if (
			not items.shielded(lane)
			and absf(course.LANE_X[runner.track_index] - barrel_world_x) <= BARREL_COLLISION_X
			and absf(runner.position.z - barrel_spawn_z) <= BARREL_COLLISION_Z
		):
			runner.eliminate("barrel")
			sfx.play("break", -3.0, 0.76)


func _can_start_match() -> bool:
	if demo_mode:
		return true
	var ready_count := 0
	for lane in runners.size():
		if not lane_assigned[lane] or not runners[lane].connected:
			continue
		if not lane_ready[lane]:
			return false
		ready_count += 1
	return ready_count > 0


func _update_game(delta: float) -> void:
	if paused:
		return
	# Split the last frame of a special so only the exact active time is protected.
	if items.power_left > 0.0 and delta > items.power_left:
		var active_time := items.power_left
		_step_race(active_time)
		delta -= active_time
	_step_race(delta)


func _step_race(delta: float) -> void:
	var stopped := items.power == "stop"
	if round_active and not match_finished and not stopped:
		phase_elapsed += delta
		round_elapsed += delta
		items.tick_world(delta)
		_update_random_obstacles(delta)
		if _phase_beep_due(phase_elapsed, phase_duration, phase_warning_played):
			phase_warning_played = true
			_play_phase_warning_beep()
		match light_phase:
			"green":
				if phase_elapsed >= phase_duration:
					_set_phase("warning")
			"warning":
				if phase_elapsed >= phase_duration:
					_set_phase("red")
			"red":
				if phase_elapsed >= phase_duration:
					_set_phase("green")
		if light_phase == "warning" or returning_to_green:
			course.pose_doll(light_phase, phase_elapsed, phase_duration, returning_to_green)

	var can_move := round_active and light_phase in ["green", "warning"]
	var falls := [0.0, 0.0, 0.0, 0.0]
	for index in runners.size():
		var runner: Node3D = runners[index]
		falls[index] = -runner.fall_left if runner.water_slide else runner.fall_left
		runner.debug_running = (
			index == 0
			and runner.participating
			and not runner.stunned
			and (not runner.connected or demo_mode)
			and not paused
			and (
				(demo_mode and can_move)
				or Input.is_key_pressed(KEY_W)
				or Input.is_key_pressed(KEY_UP)
			)
		)
		items.move(index, delta, can_move)

	if not round_active or match_finished:
		return

	if not stopped:
		items.check_spawns()
	if light_phase == "red" and not stopped:
		# A frame that just ended yellow must not count against a new red.
		var red_delta := minf(delta, phase_elapsed)
		for lane in participants:
			var runner: Node3D = runners[lane]
			if runner.eliminated or runner.finished or runner.stunned:
				continue
			var slot = items.slots[lane]
			if items.privileged(lane) or slot.fatal or slot.dazed > 0 or falls[lane] < 0 or runner.water_slide:
				continue
			var moving: bool = not items.locked(lane) and runner.input_active()
			if moving or falls[lane] > 0 or slot.shock > 0:
				var forced := maxf(falls[lane], slot.shock)
				red_movement_seconds[lane] += red_delta if moving else minf(forced, red_delta)
				if MatchRanking.exceeds_red_movement_allowance(red_movement_seconds[lane]):
					runner.eliminate()
					sfx.play("break", -4.0)
			elif _runner_on_active_spike(lane) or runner.obstacle_stun_timer > 0.0:
				# Involuntary steps consume the grace period but cannot cross
				# the foul threshold. Only actual input can exceed the limit.
				red_movement_seconds[lane] = minf(
					red_movement_seconds[lane] + red_delta, MatchRanking.RED_MOVEMENT_ALLOWANCE_SECONDS
				)
		if _all_participants_resolved():
			_finish_match(-1)
			return

	items.end_frame(delta)
	for lane in participants:
		var runner: Node3D = runners[lane]
		if runner.stunned or runner.eliminated or runner.finished or items.slots[lane].fatal:
			continue
		if runner.round_trip and not runner.returning and runner.position.z <= course.FINISH_Z + 0.03:
			runner.position.z = course.FINISH_Z
			runner.set_returning(true)
			items._flash(lane, "折返！", Color("ffda49"))
			continue
		var arrived: bool = runner.position.z >= course.START_Z - 0.03 if runner.returning else runner.position.z <= course.FINISH_Z + 0.03
		if arrived:
			runner.mark_finished(round_elapsed)
			_finish_match(lane)
			return

	if _all_participants_resolved():
		_finish_match(-1)


func _set_phase(next_phase: String) -> void:
	returning_to_green = next_phase == "green" and light_phase == "red" and round_elapsed > 0.0
	light_phase = next_phase
	phase_elapsed = 0.0
	phase_warning_played = false
	match light_phase:
		"green":
			phase_duration = float(LightSchedule.green_duration(rng))
			course.set_light("green")
		"warning":
			phase_duration = float(LightSchedule.warning_duration(rng))
			course.set_light("warning")
		"red":
			phase_duration = float(LightSchedule.red_duration(rng))
			for lane in runners.size():
				red_movement_seconds[lane] = 0.0
			course.set_light("red")
		_:
			phase_duration = 0.0
			course.set_light("red")
	if phase_duration > 0.0:
		course.pose_doll(next_phase, 0.0, phase_duration, returning_to_green)
	game_backdrop.refresh(true)


func _phase_beep_due(elapsed: float, duration: float, already_played: bool) -> bool:
	if already_played or duration <= PHASE_BEEP_ADVANCE_SECONDS:
		return false
	return elapsed >= duration - PHASE_BEEP_ADVANCE_SECONDS


func _play_phase_warning_beep(manual_horn := false) -> void:
	if phase_warning_player == null or (void_audio.broadcasting and not manual_horn):
		return
	phase_warning_player.stop()
	phase_warning_player.play()


func _finish_match(winner_lane: int) -> void:
	if match_finished:
		return
	match_finished = true
	items.reset()
	item_mode_button.disabled = false
	runners_root.process_mode = Node.PROCESS_MODE_INHERIT
	sfx.players.barrel.stop()
	barrel_rolling = false
	barrel_warning_left = 0.0
	if winner_lane >= 0:
		sfx.play("cheer", -4.0)
	round_active = false
	paused = false
	pause_settings_open = false
	pause_panel.visible = false
	course.hide_spike_traps()
	course.hide_rolling_barrel()

	var ranked := _ranked_participants()
	for position in ranked.size():
		runners[ranked[position]].show_final_rank(position + 1)

	course.set_light("finished")
	var end_rankings: Array = []
	for position in ranked.size():
		var lane: int = ranked[position]
		var runner: Node3D = runners[lane]
		var status := "未完成"
		if runner.finished:
			status = "冲线"
		elif runner.eliminated:
			status = "撞桶出局" if runner.elimination_reason == "barrel" else "红灯犯规"
			if runner.elimination_reason == "item":
				status = "红灯用道具"
		elif runner.stunned:
			status = "倒地眩晕"
		var progress: float = float(runner.get_progress(course.START_Z, course.FINISH_Z))
		end_rankings.append({
			"rank": position + 1,
			"lane": lane + 1,
			"phoneId": lane_phone_ids[lane],
			"name": lane_names[lane] if lane_assigned[lane] else "体验选手",
			"status": status,
			"progress": progress,
		})
	result_toast.present(end_rankings, LANE_COLORS, winner_lane, round_elapsed)
	_broadcast_lobby_state()
	_send_game_message({
		"type": "match-end",
		"winnerLane": winner_lane + 1,
		"rankings": end_rankings,
	})


func _ranked_participants() -> Array[int]:
	var finished_by_lane: Dictionary = {}
	var progress_by_lane: Dictionary = {}
	for lane in participants:
		var runner: Node3D = runners[lane]
		finished_by_lane[lane] = runner.finished
		progress_by_lane[lane] = float(runner.get_progress(course.START_Z, course.FINISH_Z))
	return MatchRanking.rank_lanes(participants, finished_by_lane, progress_by_lane)


func _all_participants_resolved() -> bool:
	if participants.is_empty():
		return false
	for lane in participants:
		var runner: Node3D = runners[lane]
		if not runner.finished and not runner.eliminated and not runner.stunned:
			return false
	return true


func connect_socket() -> void:
	var ca_path := CA_CERTIFICATE_PATH if OS.has_feature("editor") else PORTABLE_CERT_DIR.path_join("red-light-runner-ca.pem")
	if not FileAccess.file_exists(ca_path):
		next_connect_at = Time.get_ticks_msec() + 350
		return
	var ca_certificate := X509Certificate.new()
	if ca_certificate.load(ca_path) != OK:
		next_connect_at = Time.get_ticks_msec() + 2500
		return

	socket = WebSocketPeer.new()
	var tls_options := TLSOptions.client(ca_certificate)
	var error := socket.connect_to_url(WEBSOCKET_URL, tls_options)
	if error != OK:
		next_connect_at = Time.get_ticks_msec() + 1500
		return
	hello_sent = false
	connected = false


func poll_socket() -> void:
	if socket == null:
		if Time.get_ticks_msec() >= next_connect_at:
			connect_socket()
		return

	socket.poll()
	match socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not hello_sent:
				hello_sent = true
				connected = true
				socket.send_text(JSON.stringify({
					"type": "hello",
					"role": "godot",
					"name": "一二三木头人 · 四赛道场景",
				}))
				_broadcast_lobby_state()
			while socket.get_available_packet_count() > 0:
				_handle_packet(socket.get_packet().get_string_from_utf8())
		WebSocketPeer.STATE_CLOSED:
			if connected:
				connected = false
				hello_sent = false
				for lane in runners.size():
					if lane_assigned[lane]:
						_put_lane_to_stun(lane)
			socket = null
			next_connect_at = Time.get_ticks_msec() + 900


func _handle_packet(packet_text: String) -> void:
	var data = JSON.parse_string(packet_text)
	if not data is Dictionary:
		return
	match str(data.get("type", "")):
		"run-telemetry":
			_handle_telemetry(data)
		"item-use":
			items.request(data)
		"controller-offline", "phone-offline":
			var phone_id := str(data.get("phoneId", ""))
			if phone_to_lane.has(phone_id):
				_put_lane_to_stun(int(phone_to_lane[phone_id]))
		"player-ready":
			_handle_player_ready(data)


func _handle_telemetry(data: Dictionary) -> void:
	var phone_id := str(data.get("phoneId", ""))
	if phone_id.is_empty():
		return
	var lane := _lane_for_phone(phone_id, str(data.get("phoneName", "手机玩家")))
	if lane < 0:
		if not rejected_phone_ids.has(phone_id):
			rejected_phone_ids[phone_id] = true
			_send_game_message({
				"type": "lobby-full",
				"phoneId": phone_id,
			})
		return
	var was_connected: bool = runners[lane].connected
	lane_last_telemetry_ms[lane] = Time.get_ticks_msec()
	var filtered: Dictionary = data.duplicate()
	var raw_running: bool = data.get("running", false) == true
	if raw_running:
		if lane_run_candidate_ms[lane] == 0:
			lane_run_candidate_ms[lane] = Time.get_ticks_msec()
		if Time.get_ticks_msec() - lane_run_candidate_ms[lane] >= RUN_CONFIRM_MS:
			lane_effective_running[lane] = true
	else:
		lane_run_candidate_ms[lane] = 0
		lane_effective_running[lane] = false
	filtered["running"] = lane_effective_running[lane]
	if raw_running and not lane_effective_running[lane]:
		filtered["state"] = "stopped"
	runners[lane].apply_telemetry(filtered)
	if not was_connected:
		sfx.play("click", -7.0, 1.23)
		_broadcast_lobby_state()
	if focus_lane != lane:
		focus_lane = lane
	set_meta("last_telemetry", data)


func _lane_for_phone(phone_id: String, player_name: String) -> int:
	if phone_to_lane.has(phone_id):
		return int(phone_to_lane[phone_id])
	if next_lane >= runners.size():
		return -1
	var lane := next_lane
	next_lane += 1
	phone_to_lane[phone_id] = lane
	lane_assigned[lane] = true
	lane_phone_ids[lane] = phone_id
	lane_ready[lane] = false
	lane_names[lane] = player_name
	focus_lane = lane
	return lane


func _handle_player_ready(data: Dictionary) -> void:
	var phone_id := str(data.get("phoneId", ""))
	if phone_id.is_empty() or not phone_to_lane.has(phone_id):
		return
	if match_started and not match_finished:
		return
	var lane := int(phone_to_lane[phone_id])
	lane_ready[lane] = (
		data.get("ready", false) == true
		and runners[lane].connected
		and not runners[lane].stunned
	)
	_broadcast_lobby_state()


func _send_game_message(message: Dictionary) -> void:
	if (
		connected
		and socket != null
		and socket.get_ready_state() == WebSocketPeer.STATE_OPEN
	):
		socket.send_text(JSON.stringify(message))


func _broadcast_lobby_state() -> void:
	var players: Array = []
	for lane in runners.size():
		if not lane_assigned[lane]:
			continue
		var runner: Node3D = runners[lane]
		players.append({
			"phoneId": lane_phone_ids[lane],
			"lane": lane + 1,
			"name": lane_names[lane],
			"color": "#%s" % LANE_COLORS[lane].to_html(false),
			"ready": lane_ready[lane],
			"connected": runner.connected,
			"stunned": runner.stunned,
			"status": _lobby_status_for_lane(lane),
		})
	_send_game_message({
		"type": "lobby-state",
		"matchStarted": match_started,
		"matchFinished": match_finished,
		"players": players,
	})


func _lobby_status_for_lane(lane: int) -> String:
	var runner: Node3D = runners[lane]
	if runner.stunned:
		return "倒地眩晕"
	if not runner.connected:
		return "等待连接"
	if lane_ready[lane]:
		return "已就绪"
	return "校准中"


func _update_telemetry_timeouts() -> void:
	var now := Time.get_ticks_msec()
	for lane in runners.size():
		if (
			lane_assigned[lane]
			and runners[lane].connected
			and lane_last_telemetry_ms[lane] > 0
			and now - lane_last_telemetry_ms[lane] > TELEMETRY_TIMEOUT_MS
		):
			_put_lane_to_stun(lane)


func _put_lane_to_stun(lane: int) -> void:
	var runner: Node3D = runners[lane]
	lane_ready[lane] = false
	runner.set_phone_online(false)
	runner.stun("disconnected")
	lane_run_candidate_ms[lane] = 0
	lane_effective_running[lane] = false
	if (
		match_started
		and not match_finished
		and participants.has(lane)
		and _all_participants_resolved()
	):
		_finish_match(-1)
	else:
		_broadcast_lobby_state()


func _update_hud() -> void:
	_update_lobby_panel()
	if not match_started:
		return
	game_backdrop.pause_button.disabled = paused or match_finished
	if match_finished:
		result_toast.again.disabled = not _can_start_match()
		result_toast.again.text = "等待选手就绪" if result_toast.again.disabled else "再来一局  SPACE"
	else:
		game_backdrop.refresh()


func _update_lobby_panel() -> void:
	var home_visible := not match_started or pause_settings_open
	var gameplay_hud_visible := match_started and not pause_settings_open and not match_finished
	lobby_panel.visible = home_visible
	game_backdrop.visible = gameplay_hud_visible
	traffic_light_2d.visible = gameplay_hud_visible
	if match_started:
		return

	var connected_count := 0
	var ready_count := 0
	for lane in runners.size():
		var online: bool = lane_assigned[lane] and runners[lane].connected
		var ready := online and lane_ready[lane]
		if online:
			connected_count += 1
		if ready:
			ready_count += 1
		var player := lane_names[lane] if lane_assigned[lane] else ""
		home.set_slot(lane, player, _lobby_status_for_lane(lane), online, ready)
	home.set_roster(connected_count, ready_count, _can_start_match(), item_mode_enabled)


func _phase_remaining() -> float:
	return maxf(phase_duration - phase_elapsed, 0.0)


func _capture_preview() -> void:
	if OS.has_environment("RLR_CAPTURE_GOLD"):
		_on_feedback_button_mouse_entered(settings_button)
	if OS.has_environment("RLR_CAPTURE_SETTINGS"):
		_on_settings_button_pressed()
	if OS.has_environment("RLR_CAPTURE_PAUSE") and match_started:
		_set_game_paused(true)
	if OS.has_environment("RLR_CAPTURE_SHATTER") and not runners.is_empty():
		runners[0].participating = true
		if runners.size() > 1:
			runners[1].participating = true
			if not participants.has(1):
				participants.append(1)
		runners[0].eliminate()
	var delay := float(OS.get_environment("RLR_CAPTURE_DELAY")) if OS.has_environment("RLR_CAPTURE_DELAY") else 0.8
	await get_tree().create_timer(maxf(delay, 0.1)).timeout
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var target := "user://red-light-runner-scene.png"
	image.save_png(target)
	print("SCENE_PREVIEW=", ProjectSettings.globalize_path(target))
	get_tree().quit()
