extends SceneTree
const Journey = preload("res://scripts/journey.gd")
const Viewer = preload("res://scripts/archive_screen.gd")
var folder := "user://archive-%d" % Time.get_ticks_usec()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func prepare(j: Journey, win: bool) -> void:
	check(j.start(3,"none",false),"new journey")
	var s := j.state
	s.open_shop()
	var guest: String = s.current.id
	s.inventory.rations = 2
	check(s.trade("gift","rations") == "","real trade")
	while not s.current.is_empty():
		s.finish_visit()
	s.day = 9
	for actor in s.people.values():
		actor.activity = {}
		actor.stock = {}
		actor.available = 11
	s.people.baek.rank = "초절정" if win else "삼류"
	s.people.jang.rank = "일류"
	s.next_day()
	s.defense.rng.seed = 17
	check(j.save(),"preparation saved")
	var report := s.start_defense()
	check(report.won == win and not report.journal[guest].lines.is_empty(),"battle and journal")

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var j := slot()
	check(j.start(2,"none",false),"abandon")
	prepare(j,false)
	check(j._profile().history.is_empty(),"no abandoned record")
	var first := j.state.run_id
	var original := j.state.defense.result.duplicate(true)
	check(j.state.defense.save_result(folder.path_join("last_defense.dat")),"last result only")
	j = slot()
	check(not j.resume() and j._profile().history.size()==1,"recover interrupted active write")
	var before: Dictionary = j._profile().history[0]
	check(before.report == original and before.run_id == first,"exact snapshot")
	prepare(j,false)
	var tmp := folder.path_join("profile.dat.tmp")
	DirAccess.make_dir_absolute(tmp)
	check(not j.save() and j.pending_record and not j.start(2,"none",false),"failed profile write blocks replacement")
	DirAccess.remove_absolute(tmp)
	j = slot()
	check(not j.resume() and not j.resume(),"recover completed slot twice")
	var profile := j._profile()
	check(profile.history.size()==2 and profile.history[0]==before,"snapshot independent")
	for entry in profile.chronicles.values():
		check(entry.first_run == first and entry.generation == 2 and entry.count == 2,"first discovery, repeat count")
	prepare(j,true)
	check(j.save() and j.save() and j.discoveries.has(j.state.defense.result.ending),"new victory")
	check(j._profile().history.size()==3 and j._profile().history[2].report.won,"victory and defeat")
	check(j.start(44,"none",false) and j._profile().history[0]==before,"new run preserves history")
	var ui := preload("res://scenes/main.tscn").instantiate()
	ui.journey = j
	ui.state = j.state
	var viewer := Viewer.new()
	ui.add_child(viewer)
	viewer.setup(ui)
	var snapshot := j.snapshot().duplicate(true)
	for id in viewer.endings:
		var spec: Dictionary = viewer.endings[id]
		var prefix: String = "overall/" if spec.owner == "" else "characters/"+spec.owner+"_"
		check(spec.image == "res://assets/endings/"+prefix+id+".webp" and load(spec.image) is Texture2D,id)
	check(viewer.endings.size()==18 and viewer.groups[""].size()==6,"catalog")
	var lines := viewer.timeline(before.report)
	check(lines.any(func(line): return "선물" in line and "건량" in line),"trade in review")
	check(lines.any(func(line): return "첫 만남" in line) and "제10일" in lines.back(),"dated events")
	viewer.open(viewer.gallery)
	viewer.open(viewer.overall_grid)
	for id in viewer.groups[""]:
		if not viewer.profile.chronicles.has(id):
			for node in viewer.page.find_children("*","Button",true,false):
				check(node.text != viewer.endings[id].title,"hidden title")
			for image in viewer.page.find_children("*","TextureRect",true,false):
				check(image.texture.resource_path != viewer.endings[id].image,"hidden art")
	viewer.open(viewer.actors)
	viewer.open(viewer.person.bind("jang"))
	viewer.open(viewer.history)
	viewer.open(viewer.record.bind(before))
	viewer.open(viewer.review.bind(before.report))
	viewer.back()
	check(snapshot == j.snapshot(),"viewing leaves journey untouched")
	viewer.endings.star.image = "res://absent.webp"
	check(viewer._art(viewer.page,"star").texture is AtlasTexture,"missing illustration")
	ui.finale.free()
	ui.free()
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	print("Archive checks: %d, failures: %d" % [checks,failures])
	quit(0 if failures==0 else 1)
