extends SceneTree

const REPORT := preload("res://scripts/defense.gd").SAVE_PATH
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("_run")

func report_bytes() -> PackedByteArray:
	return FileAccess.get_file_as_bytes(REPORT) if FileAccess.file_exists(REPORT) else PackedByteArray()

func _run() -> void:
	var before := report_bytes()
	var path: String = ProjectSettings.get_setting("application/run/main_scene")
	check(path == "res://scenes/main_menu.tscn", "default scene")
	if change_scene_to_file(path) != OK:
		quit(1)
		return
	await scene_changed
	await process_frame
	var buttons := current_scene.get_node("Actions").get_children()
	check(buttons.size() == 3,"three actions")
	check(buttons[0].text == "새 여정 시작" and not buttons[0].disabled,"new journey")
	check(buttons[1].text == "이어하기" and buttons[1].disabled,"no active save")
	check(buttons[2].text == "게임 종료" and not buttons[2].disabled,"exit")
	var bg: TextureRect = current_scene.get_node("Background")
	var logo: TextureRect = current_scene.get_node("Title")
	check(bg.texture != null and bg.size == current_scene.size and bg.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED,"cover")
	check(logo.texture != null and logo.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED,"undistorted title")
	for i in buttons.size():
		var rect: Rect2 = buttons[i].get_global_rect()
		check(rect.size == Vector2(260,56) and rect.get_center().x == 640 and rect.position.y == 300+68*i,"action layout")
	buttons[0].pressed.emit()
	await scene_changed
	var shop = current_scene.state
	check(current_scene.scene_file_path == "res://scenes/main.tscn","shop scene")
	check(shop.day == 1 and shop.silver == 300 and not shop.opened,"first morning")
	check(shop.capacity() == 12 and shop.inventory == shop.config.initial_inventory,"initial warehouse")
	check(shop.people.size() == 3 and shop.journal.entries.is_empty(),"new cast")
	check(shop.defense.result.is_empty() and not current_scene.finale.visible,"not reviewing old result")
	check(before == report_bytes(),"completed report preserved")
	print("MainMenu checks: %d, failures: %d" % [checks,failures])
	quit(0 if failures == 0 else 1)
