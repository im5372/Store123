extends SceneTree

const Notice = preload("res://scripts/event_popup.gd")
const Route = preload("res://scripts/route_view.gd")
const Journey = preload("res://scripts/journey.gd")
const Main = preload("res://scenes/main.tscn")
const FILES = {"tournament":"martial_tournament","forge":"weapon_festival","plum":"plum_festival",
	"alliance":"martial_alliance","bandits":"bandit_subjugation","scarcity":"herb_shortage",
	"invasion":"demonic_invasion","unknown":"unknown"}
var checks := 0
var failures := 0

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func verify_route(s,ids: Array) -> void:
	var route := Route.new()
	root.add_child(route)
	route.build(s)
	var images := route.find_children("*","TextureRect",true,false)
	check(images.size()==3,"three cards")
	for i in ids.size():
		var id: String = ids[i]
		var title: String = "미확인 사건" if id=="unknown" else s.world.major.records[id].title
		check(title in route.cards[i].text and images[i].texture.resource_path.ends_with("/"+FILES[id]+".png"),id)
	route.free()

func run() -> void:
	var folder := "user://badges-%d"%Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var j := Journey.new()
	j.directory = folder
	# Keep textures alive across fixtures, just as an open route does.
	var textures := FILES.values().map(func(file):return load(Notice.DIR+file+".png"))
	check(not textures.has(null),"all eight assets")
	var pairs := {}
	for seed_value in 100:
		check(j.start(seed_value),"start")
		var s := j.state
		var picks := s.world.major.selected
		var pair := str(picks)
		if pairs.has(pair):
			continue
		pairs[pair] = true
		verify_route(s,["unknown","unknown","invasion"])
		var ui = Main.instantiate()
		ui.journey = j
		root.add_child(ui)
		ui._operate()
		for day in range(1,16):
			if day in [5,10,15]:
				var id: String = picks[day/5]
				var e: Dictionary = s.world.major.records[id]
				var popup = ui.morning_notice
				check(not s.invasion_reached() and not s.opened and popup!=null,"before trading")
				check(popup.badge.texture.resource_path.ends_with("/"+FILES[id]+".png"),"popup "+id)
				var info := Notice.effects(s,e)
				var premium := false
				for item in s.catalog:
					if s.world.major.season.factor(s,item,day)>1.0:
						premium = true
						check(s.catalog[item].name in info or s.catalog[item].category in info,"premium "+item)
				check(("시세 상승" in info)==premium,"price guidance")
				check(s.Chronicle.page(s,day).any(func(r):return r.type=="major" and e.title in r.text),"morning diary")
				verify_route(s,[picks[1],picks[2] if day>=10 else "unknown","invasion"])
				var quotes: Dictionary = s.world.quotes.duplicate(true)
				popup.confirm.pressed.emit()
				var loaded := Journey.new()
				loaded.directory = folder
				check(loaded.resume() and loaded.state.world.major.records[id].badge_seen,"seen saved")
				check(loaded.state.world.quotes==quotes and loaded.state.world.major.selected==picks,"stable prices and picks")
				# Exercise a fresh shop on the first playthrough, then use the
				# restored calendar directly for the other replay checks.
				var before := var_to_bytes(loaded.snapshot())
				var view := Route.new()
				root.add_child(view)
				view.build(loaded.state)
				view.find_children("*","Button",true,false).back().pressed.emit()
				check(view.get_child(-1) is Notice and view.get_child(-1).badge.texture==popup.badge.texture,"review")
				view.get_child(-1).confirm.pressed.emit()
				check(var_to_bytes(loaded.snapshot())==before,"read only")
				view.free()
				if pairs.size()==1:
					var copy = Main.instantiate()
					copy.journey = loaded
					root.add_child(copy)
					copy._operate()
					check(copy.morning_notice==null,"no repeat")
					copy.free()
				await process_frame
			else:
				check(ui.morning_notice==null,"ordinary morning")
			s.open_shop()
			while not s.current.is_empty():
				if s.story.special.waiting(s):
					s.story.special.answer(s,s.visit.options.back().id)
				s.finish_visit()
			if pairs.size()==1:
				ui._on_next_day()
			else:
				check(s.next_day(),"advance")
				ui._morning_notice()
		check(s.invasion_reached() and s.start_defense().roster.size()==5,"last business then defense")
		ui.free()
		await process_frame
		if pairs.size()==9:
			break
	check(pairs.size()==9,"all pairs")
	var image := Notice.picture("missing",104)
	check(image.texture.resource_path.ends_with("/unknown.png"),"fallback")
	image.free()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Badges checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
