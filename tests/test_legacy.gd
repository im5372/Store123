extends SceneTree
const Journey = preload("res://scripts/journey.gd")
const Help = preload("res://scripts/help_button.gd")
var folder := "user://legacy-%d" % Time.get_ticks_usec()
var checks := 0
var failures := 0

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func _initialize() -> void:
	call_deferred("_run")

func complete(j: Journey,win: bool) -> void:
	var s := j.state
	s.day = 9
	s.opened = true
	s.silver = 500
	s.warehouse_level = 1
	for person in s.people.values():
		person.stock = {}
		person.activity = {}
		person.available = 11
	s.people.baek.stock.rations = 6
	s.people.baek.rank = "초절정" if win else "삼류"
	s.people.jang.rank = "일류"
	s.people.jang.favor = 80
	s.people.baek.favor = 80
	s.people.jang.history.append({"id":"mentor","student_advanced":true})
	s.people.hwa.rank = "명의"
	s.people.hwa.stock.hemostatic_powder = 12 if win else 6
	s.next_day()
	s.defense.rng.seed = 17
	var r := s.start_defense()
	check(r.won == win and r.medical_grade == (2 if win else 1),"final outcome")
	check(j.save(),"save result")

func migration(j: Journey) -> void:
	var old := j._profile()
	for key in ["first_unlock","background","title","legacy_version"]:
		old.erase(key)
	old.backgrounds = ["basic"]
	old.titles = []
	old.perks = []
	for row in old.history:
		row.erase("perk")
	var snapshot := old.duplicate(true)
	check(j._write("profile.dat",old),"legacy fixture")
	var profile := slot()._profile()
	check(profile.history == snapshot.history and profile.chronicles == snapshot.chronicles,"old archives unchanged")
	check(profile.first_unlock["titles/merchant"]==profile.history[0].run_id,"first qualifying generation")
	check(profile.first_unlock["perks/fighter"]==profile.history[1].run_id,"win required")
	check(profile.titles.size()==6 and profile.backgrounds.size()==4 and profile.perks.size()==5,"retroactive unlocks")
	check(slot()._read(folder.path_join("profile.dat"))==profile,"migration persisted")

func benefits(j: Journey) -> void:
	for id in ["none","fortune","warehouse","doctor","fighter"]:
		check(j.start(7,id),"select "+id)
		var s := j.state
		var expected: Dictionary = s.config.initial_inventory.duplicate()
		if id == "doctor":
			expected.hemostatic_powder += 2
			expected.wound_medicine = 2
		if id == "fighter":
			expected.steel_sword = 1
		check(s.inventory == expected and s.silver == (400 if id=="fortune" else 300),"one effect "+id)
		check(s.capacity()==(16 if id=="warehouse" else 12) and s.next_upgrade_cost()==(250 if id=="warehouse" else 150),"upgrade tier")
		var before := j.snapshot().duplicate(true)
		var other := slot()
		check(other.resume() and other.perk == id and before == other.snapshot(),"resume "+id)
		check(other.save() and other.resume() and other.snapshot()==before,"no duplicate benefit")
	var data := j._read(folder.path_join("active_run.dat"))
	data.erase("perk")
	check(j._write("active_run.dat",data) and j.resume() and j.perk=="none","old slot without perk")

func screens(j: Journey) -> void:
	var prep := preload("res://scripts/collection.gd").new()
	root.add_child(prep)
	prep.build(j,true)
	prep._choose("fortune")
	prep._choose("doctor")
	check(prep.choice=="doctor" and prep.page.find_children("*","Button",true,false).filter(func(b): return b.text=="선택됨").size()==1,"exclusive choice")
	prep.back()
	await process_frame
	var ui := preload("res://scenes/main.tscn").instantiate()
	ui.journey = j
	root.add_child(ui)
	await process_frame
	ui.lobby.collection.emit()
	var book = ui.get_child(-1)
	for frame in 5:
		await process_frame
	var help: Help
	for button in book.page.find_children("*","Button",true,false):
		if button is Help:
			help = button
			break
	check(help != null and help.tooltip_text==book.HELP.backgrounds and is_equal_approx(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec"),0.25),"PC hover help")
	var move := InputEventMouseMotion.new()
	move.position = help.get_global_rect().get_center()
	root.push_input(move,true)
	check(root.gui_get_hovered_control()==help,"pointer hits help card")
	var down := InputEventMouseButton.new()
	down.position = move.position
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	var up := down.duplicate()
	up.pressed = false
	root.push_input(down,true)
	await create_timer(0.65).timeout
	root.push_input(up,true)
	check(book.help_popup.visible and book.pages.size()==1,"long press suppresses navigation")
	book.help_popup.hide()
	await process_frame
	root.push_input(move.duplicate(),true)
	root.push_input(down.duplicate(),true)
	root.push_input(up.duplicate(),true)
	await process_frame
	check(book.pages.size()==2,"tap opens scenery")
	book.back()
	book.open(book.details.bind("titles"))
	book._select("titles","merchant")
	book.back()
	book.open(book.details.bind("perks"))
	book.back()
	book.back()
	await process_frame
	var shown := false
	for label in ui.lobby.find_children("*","Label",true,false):
		if "거상" in label.text:
			shown = true
	check(shown and slot()._profile().title=="merchant","honor visible and persisted")
	j.legacy.visuals.config.backgrounds.gold.path = ui.visuals.config.backgrounds.gold.path
	for id in ["gold","bamboo","grand"]:
		var path: String = ui.visuals.config.backgrounds[id].path
		check(j.select("backgrounds",id),"available unlocked scenery "+id)
		var restored := slot()
		check(restored.resume() and restored._profile().background==id,"persist "+id)
		ui._show_lobby(false)
		check(ui.lobby.find_child("Background",true,false).texture.resource_path==path,"lobby "+id)
		ui.lobby.enter.pressed.emit()
		if not j.state.opened:
			ui._advance()
		check(ui.guest.find_child("Background",true,false).texture.resource_path==path,"visitor "+id)
	ui.queue_free()
	await process_frame

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var j := slot()
	check(not j.start(1,"fortune") and not j.select("titles","merchant"),"locked")
	check(j.start(1),"fresh")
	j.state.silver = 900
	check(j.start(2,"none",false) and j._profile().titles==["novice"],"abandoned excluded")
	complete(j,false)
	var profile := j._profile()
	var row: Dictionary = profile.history[0].duplicate(true)
	row.silver = 499
	row.report.roster.jang.favor = 79
	row.report.roster.jang.history = [{"id":"mentor","student_advanced":false}]
	for title in ["benefactor","merchant","patron"]:
		check(not j.legacy.qualifies(row,j.legacy.rules.titles[title].requires),"below threshold "+title)
	check("patron" in profile.titles and "benefactor" in profile.titles and "merchant" in profile.titles,"loss qualifies")
	check("doctor" in profile.perks and "fighter" not in profile.perks and "lifesaver" not in profile.titles,"medical threshold")
	j.legacy.visuals.config.backgrounds.gold.path = "res://absent-gold.png"
	check("gold" in profile.backgrounds and not j.select("backgrounds","gold"),"unavailable texture")
	check(not j.unlocks.is_empty() and j.save() and j._profile()==profile,"one announcement")
	check(j.start(3,"fortune",false) and j.unlocks.is_empty(),"next journey")
	complete(j,true)
	check(j._profile().history[1].perk=="fortune","record perk")
	migration(j)
	benefits(j)
	await screens(j)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Legacy checks: %d, failures: %d" % [checks,failures])
	quit(0 if failures==0 else 1)
