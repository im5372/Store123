extends "res://scripts/ui_base.gd"

const SHOP := "res://scenes/main.tscn"

func _ready() -> void:
	# Preserve the explicit developer shortcut for reading completed journeys.
	if "--last-result" in OS.get_cmdline_user_args():
		get_tree().change_scene_to_file.call_deferred(SHOP)
		return
	var start := _action("새 여정 시작",true)
	start.pressed.connect(_start_journey)
	var resume := _action("이어하기")
	# Completed defense reports are not resumable saves.
	resume.disabled = true
	resume.mouse_default_cursor_shape = Control.CURSOR_ARROW
	resume.tooltip_text = "저장된 여정이 없습니다"
	_action("게임 종료").pressed.connect(_exit_game)

func _action(caption: String, primary := false) -> Button:
	var button := _button(caption,primary)
	button.custom_minimum_size = Vector2(260,56)
	button.add_theme_font_size_override("font_size",23)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	$Actions.add_child(button)
	return button

func _start_journey() -> void:
	get_tree().change_scene_to_file(SHOP)

func _exit_game() -> void:
	if OS.has_feature("pc"):
		get_tree().quit()
