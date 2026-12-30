extends SceneTree


func _initialize() -> void:
	call_deferred("run_test")


func run_test() -> void:
	var scene := load("res://scenes/Main.tscn") as PackedScene
	var main := scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	if main.start_button == null or main.settings_button == null:
		push_error("Lobby action buttons are missing")
		quit(1)
		return
	if not main.start_button.disabled:
		push_error("Start button should remain disabled until a player is ready")
		quit(1)
		return
	var start_rect: Rect2 = main.start_button.get_global_rect()
	var settings_rect: Rect2 = main.settings_button.get_global_rect()
	if start_rect.end.x > settings_rect.position.x - 4.0:
		push_error("Lobby action buttons overlap")
		quit(1)
		return

	main._on_settings_button_pressed()
	if not main.settings_panel.visible:
		push_error("Settings button did not open the settings panel")
		quit(1)
		return
	main._on_settings_back_pressed()
	if main.settings_panel.visible:
		push_error("Settings panel did not close")
		quit(1)
		return

	if main.lobby_qr_code == null or main.lobby_qr_status == null:
		push_error("Embedded lobby QR nodes are missing")
		quit(1)
		return
	if main.game_backdrop.visible or main.traffic_light_2d.visible:
		push_error("Gameplay HUD decorations should stay hidden on the lobby page")
		quit(1)
		return
	main.phase_caption_visible = false
	main._apply_phase_caption_visibility()
	if main.phase_panel.visible:
		push_error("Phase caption toggle did not hide the caption panel")
		quit(1)
		return
	main.phase_caption_visible = true
	main._apply_phase_caption_visibility()
	if not main.phase_panel.visible:
		push_error("Phase caption toggle did not restore the caption panel")
		quit(1)
		return
	main.bottom_progress_visible = false
	main._apply_bottom_progress_visibility()
	if main.bottom_bar.visible:
		push_error("Bottom progress panel toggle did not hide the panel")
		quit(1)
		return
	main.bottom_progress_visible = true
	main._apply_bottom_progress_visibility()
	if not main.bottom_bar.visible:
		push_error("Bottom progress panel toggle did not restore the panel")
		quit(1)
		return

	main._on_feedback_button_mouse_entered(main.settings_button)
	await create_timer(0.06).timeout
	if main.settings_button.scale.x <= 1.02 or absf(main.settings_button.rotation) < 0.005:
		push_error(
			"Button gold selection motion did not scale and shake: scale=%.3f rotation=%.3f"
			% [main.settings_button.scale.x, main.settings_button.rotation]
		)
		quit(1)
		return
	await create_timer(0.30).timeout
	if main.settings_button.scale.x < 1.07:
		push_error("Button did not remain enlarged after selection")
		quit(1)
		return
	main._on_feedback_button_mouse_exited(main.settings_button)
	await create_timer(0.18).timeout
	if main.settings_button.scale.distance_to(Vector2.ONE) > 0.02:
		push_error("Button did not return to its resting scale")
		quit(1)
		return

	print("LOBBY_UI_OK")
	await preload("res://tests/scene_cleanup.gd").close(main)
	quit(0)
