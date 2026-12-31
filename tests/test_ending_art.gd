extends SceneTree

const Journey = preload("res://scripts/journey.gd")
const Viewer = preload("res://scripts/archive_screen.gd")
const CASES := {
	"herb_shop":["산골의 약재상","soyeon_herbal_shop"],
	"herb_bond":["약초로 맺은 인연","soyeon_herbal_bond"],
	"herb_dream":["접어 버린 꿈","soyeon_folded_dream"],
	"rising_blade":["천하의 신성","hayeon_rising_blade"],
	"sword_friend":["검우","hayeon_sword_friend"],
	"family_shadow":["가문의 그늘","hayeon_family_shadow"]
}
var checks := 0
var failures := 0

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func verify(v: Viewer,id: String) -> void:
	var labels := v.page.find_children("*","Label",true,false)
	check(labels.any(func(n):return n.text==CASES[id][0]),id+" title")
	check(labels.any(func(n):return n.text==v.endings[id].text and n.text!=""),id+" text")
	var path := "res://assets/endings/characters/%s.png"%CASES[id][1]
	var pictures := v.page.find_children("*","TextureRect",true,false)
	check(pictures.any(func(n):return n.texture.resource_path==path and n.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_CENTERED),id+" art")

func _initialize() -> void:
	var folder := "user://art-%d"%Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var ui := preload("res://scenes/main.tscn").instantiate()
	for i in 4:
		var j := Journey.new()
		j.directory = folder
		check(j.start(i,"none",null,10),"new journey")
		var s := j.state
		s.day = 9
		s.open_shop()
		while not s.current.is_empty():
			s.finish_visit()
		s.next_day()
		var r := s.start_defense()
		# Only replace the completed fixture's two IDs, never the ending rules.
		r.roster.soyeon.ending = CASES.keys()[i] if i<3 else "herb_open"
		r.roster.hayeon.ending = CASES.keys()[i+3] if i<3 else "blade_open"
		check(j.save(),"save result")
		ui.journey = Journey.new()
		ui.journey.directory = folder
		ui.state = s
		var v := Viewer.new()
		ui.add_child(v)
		v.setup(ui)
		var row: Dictionary = v.profile.history.back()
		for owner in ["soyeon","hayeon"]:
			var id: String = r.roster[owner].ending
			check(row.report.roster[owner].ending==id,id+" persisted")
			v.finale(r.roster.keys().find(owner))
			if i==3:
				check(not v.profile.chronicles.has(id) and v._art(v.page,id).texture is AtlasTexture,id+" open")
				continue
			verify(v,id)
			check(v.profile.chronicles[id].count==1,id+" unlocked")
			v.open(v.gallery.bind(owner,2,id))
			verify(v,id)
			for other in v.groups[owner]:
				if not v.profile.chronicles.has(other):
					check(v.page.find_children("*","TextureRect",true,false).all(func(n):return n.texture.resource_path!=v.endings[other].image),other+" locked")
			v.open(v.record.bind(row))
			v.open(v.revisit.bind(row.report.roster[owner]))
			verify(v,id)
			v.endings[id] = v.endings[id].duplicate()
			v.endings[id].image = "res://missing.png"
			check(v._art(v.page,id).texture is AtlasTexture,id+" fallback")
		v.free()
	ui.finale.free()
	ui.free()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("EndingArt checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
