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
	var menu = load(path).instantiate()
	var folder := "user://test-menu-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	menu.journey.directory = folder
	if change_scene_to_node(menu) != OK:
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
	check(current_scene.journey.generation == 0 and current_scene.preparation.choice == "none","no run before commit")
	current_scene.preparation.confirm.pressed.emit()
	await scene_changed
	var shop = current_scene.state
	check(current_scene.scene_file_path == "res://scenes/main.tscn","shop scene")
	check(shop.day == 1 and shop.silver == 300 and not shop.opened,"first morning")
	check(shop.capacity() == 12 and shop.inventory == shop.config.initial_inventory,"initial warehouse")
	check(shop.people.size() == 5 and shop.people.has_all(["baek","jang","hwa","soyeon","hayeon"]) and shop.journal.entries.is_empty(),"new cast")
	check(shop.defense.result.is_empty() and not current_scene.finale.visible,"not reviewing old result")
	check(before == report_bytes(),"completed report preserved")
	check(current_scene.lobby.visible and not current_scene.shop_margin.visible,"lobby first")
	check("300" in current_scene.lobby.stats.text and "5 / 12" in current_scene.lobby.stats.text,"real summary")
	check(shop.world.major.records[shop.world.major.selected[1]].title not in current_scene.lobby.upcoming and current_scene.lobby.requests.is_empty(),"public schedule")
	var run_id = shop.run_id
	current_scene.lobby.enter.pressed.emit()
	current_scene._advance()
	var person: String = shop.current.id
	current_scene._show_item("rations")
	current_scene._trade("gift")
	current_scene._toggle()
	var visit = shop.visit.duplicate(true)
	current_scene._show_lobby()
	check(current_scene.lobby.visible and current_scene.journey.generation == 1,"return during trade")
	current_scene._lobby_book(person)
	check(current_scene.reading and current_scene.page == person,"open journal")
	current_scene._toggle_book()
	check(current_scene.lobby.visible,"journal back to lobby")
	current_scene.lobby.home.pressed.emit()
	await scene_changed
	check(not current_scene.resume_button.disabled,"can continue")
	current_scene._start_journey()
	check(current_scene.confirmation.visible,"confirmation")
	current_scene.confirmation.hide()
	current_scene.resume_button.pressed.emit()
	await scene_changed
	check(current_scene.state.run_id == run_id and current_scene.journey.generation == 1,"resume same generation")
	current_scene.lobby.enter.pressed.emit()
	check(current_scene.state.current.id == person and current_scene.state.visit == visit,"visit and dialogue preserved")
	check(current_scene.shopping and current_scene.supplier.visible and current_scene.selected == "rations","restore supplier and selection")
	current_scene._main()
	await scene_changed
	current_scene._start_journey()
	current_scene.confirmation.hide()
	current_scene.confirmation.confirmed.emit()
	current_scene.preparation.back()
	await process_frame
	check(current_scene.journey.resume() and current_scene.journey.state.run_id==run_id,"cancel preserves slot")
	current_scene._new_journey()
	current_scene.preparation.confirm.pressed.emit()
	await scene_changed
	check(current_scene.state.run_id != run_id and current_scene.journey.generation == 2,"confirmed replacement")
	check(current_scene.state.day == 1 and current_scene.state.journal.entries.is_empty() and report_bytes() == before,"clean restart")
	current_scene.lobby.enter.pressed.emit()
	while not current_scene.state.invasion_reached():
		if current_scene.morning_notice:
			current_scene.morning_notice.confirm.pressed.emit()
		current_scene._advance()
		while not current_scene.state.current.is_empty():
			current_scene._advance()
		current_scene._advance()
	check(current_scene.finale.visible and current_scene.finale.screen=="prepare","reach defense")
	var snapshot = current_scene.state.defense.preparation.duplicate(true)
	current_scene._show_lobby()
	current_scene._main()
	await scene_changed
	current_scene.resume_button.pressed.emit()
	await scene_changed
	current_scene.lobby.enter.pressed.emit()
	check(current_scene.finale.visible and current_scene.state.defense.preparation == snapshot,"resume preparation")
	current_scene.finale.action.pressed.emit()
	var finished = current_scene.state.defense.result.duplicate(true)
	check(not current_scene.finale.save_failed and not finished.is_empty(),"commit result")
	var viewer = current_scene.finale.viewer
	var image = viewer.page.find_children("*","TextureRect",true,false)[0]
	image.get_child(0).pressed.emit()
	var overlay = viewer.get_child(-1)
	await process_frame
	check(overlay.size == viewer.size and overlay.get_child(0).texture == image.texture,"full screen illustration")
	overlay.get_child(-1).pressed.emit()
	await process_frame
	check(viewer.get_child_count()==1,"dismiss enlarged art")
	for step in finished.roster.size()+3:
		viewer.action.pressed.emit()
	check(viewer.home.visible and viewer.profile.history.size()==1,"journey end")
	viewer._current(viewer.profile.history[0])
	viewer.back()
	check(viewer.pages.is_empty() and viewer.home.visible,"current record returns to end")
	viewer._leave()
	await process_frame
	check(current_scene.lobby.enter.disabled and current_scene.lobby.visible,"completed lobby locked")
	current_scene._operate()
	check(current_scene.lobby.visible,"no reopening")
	for history in [false,true]:
		current_scene.lobby.archive.emit(history)
		var archive = current_scene.get_child(-1)
		check(archive.profile.history.size()==1 and not current_scene.lobby.visible,"archive from lobby")
		archive.back()
		await process_frame
		check(current_scene.lobby.visible and current_scene.state.defense.result==finished,"return without reroll")
	current_scene.lobby.home.pressed.emit()
	await scene_changed
	check(current_scene.resume_button.disabled and current_scene.journey.state == null,"completed not active")
	current_scene._start_journey()
	current_scene.preparation.confirm.pressed.emit()
	await scene_changed
	var review = preload("res://scripts/defense.gd").new()
	check(review.load_result(folder.path_join("last_defense.dat")) and review.result == finished,"report still available")
	check(current_scene.journey.generation == 3 and current_scene.state.day == 1,"next generation after completion")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("MainMenu checks: %d, failures: %d" % [checks,failures])
	quit(0 if failures == 0 else 1)
