extends "res://scripts/ui_base.gd"

const SHOP := "res://scenes/main.tscn"
var journey := preload("res://scripts/journey.gd").new()
var confirmation: ConfirmationDialog
var notice: Label
var resume_button: Button
var preparation: Control
var review_shortcut := true

func _ready() -> void:
	if review_shortcut and "--last-result" in OS.get_cmdline_user_args():
		get_tree().change_scene_to_file.call_deferred(SHOP)
		return
	_action("새 여정 시작",true).pressed.connect(_start_journey)
	resume_button = _action("이어하기")
	resume_button.pressed.connect(_continue)
	_action("게임 종료").pressed.connect(_exit_game)
	confirmation = ConfirmationDialog.new()
	confirmation.title = "새 여정 시작"
	confirmation.dialog_text = "현재 진행 중인 여정이 있습니다. 새로운 여정을 시작하시겠습니까? 기존 여정의 진행 상황은 사라집니다."
	confirmation.dialog_autowrap = true
	confirmation.ok_button_text = "새 여정 시작"
	confirmation.cancel_button_text = "취소"
	confirmation.confirmed.connect(_new_journey)
	add_child(confirmation)
	notice = _label("",18,PAPER)
	notice.add_theme_stylebox_override("normal",_style(WOOD,INK))
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(notice)
	notice.set_anchors_preset(PRESET_CENTER_BOTTOM)
	notice.grow_horizontal = GROW_DIRECTION_BOTH
	notice.position.y = 640
	_sync()

func _sync() -> void:
	resume_button.disabled = not journey.resume()
	resume_button.tooltip_text = "저장된 여정이 없습니다" if resume_button.disabled else ""
	resume_button.mouse_default_cursor_shape = CURSOR_ARROW if resume_button.disabled else CURSOR_POINTING_HAND
	_message("백업에서 여정을 복구했습니다." if journey.recovered else journey.error)

func _message(text: String) -> void:
	notice.text = text
	notice.visible = not text.is_empty()
	notice.reset_size()
	notice.position.x = (size.x-notice.size.x)/2

func _action(caption: String,primary := false) -> Button:
	var button := _button(caption,primary)
	button.custom_minimum_size = Vector2(260,56)
	button.add_theme_font_size_override("font_size",23)
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	$Actions.add_child(button)
	return button

func _start_journey() -> void:
	if journey.state != null:
		confirmation.popup_centered(Vector2i(540,210))
	else:
		_new_journey()

func _new_journey() -> void:
	if journey._profile().is_empty():
		_message(journey.error)
		return
	preparation = preload("res://scripts/collection.gd").new()
	add_child(preparation)
	$Actions.hide()
	preparation.closed.connect($Actions.show)
	preparation.start_requested.connect(_commit)
	preparation.build(journey,true)

func _commit(choice: String) -> void:
	var seed_value := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed=") and arg.substr(7).is_valid_int():
			seed_value = int(arg.substr(7))
	if journey.start(seed_value,choice):
		_enter()
	else:
		preparation._help(journey.error)

func _continue() -> void:
	_sync()
	if journey.state != null:
		_enter()

func _enter() -> void:
	var shop = load(SHOP).instantiate()
	shop.journey = journey
	get_tree().change_scene_to_node(shop)

func _exit_game() -> void:
	if OS.has_feature("pc"):
		get_tree().quit()
