extends SceneTree

var s := preload("res://scripts/shop_state.gd").new()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


const Journey = preload("res://scripts/journey.gd")
var folder := "user://notebook-%d" % Time.get_ticks_usec()

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func _initialize() -> void:
	call_deferred("run")

func press(parent: Node, caption: String) -> void:
	for b in parent.find_children("*","Button",true,false):
		if b.text==caption:
			b.pressed.emit()
			return
	check(false,"missing "+caption)

const Route = preload("res://scripts/route_data.gd")

func read_route() -> Route:
	var route := Route.new()
	route.build(s)
	return route

func play_to(target: int) -> void:
	while s.day<target:
		s.open_shop()
		while not s.current.is_empty():
			s.finish_visit()
		s.next_day()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var j := slot()
	check(j.start(3),"new run")
	s = j.state
	var legacy := j.snapshot().duplicate(true)
	legacy.systems.erase("notebook")
	var prev := slot()
	check(prev._restore(legacy) and prev.state.notebook.plans.is_empty(),"legacy")
	var n = s.notebook
	s.supplier_stock.iron_sword = 4
	check(s.buy("iron_sword"),"prior action")
	check(n.put(s,"",{"day":1,"kind":"acquire","item":"iron_sword","goal":2}),"new plan")
	var a = n.plans[0]
	check(not s.buy("iron_sword",8) and a.progress==0,"prior or failed")
	check(s.buy("iron_sword") and a.progress==1,"partial")
	check(j.save(),"save")
	j = slot()
	check(j.resume(),"resume")
	s = j.state
	n = s.notebook
	a = n.plans[0]
	check(a.progress==1 and s.buy("iron_sword") and a.done and a.completed_day==1,"weighted count")
	check(n.put(s,a.id,{"day":1,"kind":"acquire","item":"iron_sword","goal":2,"text":"수정"}) and a.done,"memo preserves")
	check(n.put(s,a.id,{"day":2,"kind":"acquire","item":"iron_sword"}) and not a.done,"move resets")
	n.remove(a.id)
	check(n.plans.is_empty(),"delete")
	s.world.events.clear()
	n.put(s,"",{"day":1,"kind":"intel"})
	check(not s.guild.buy(s,"person","jang").is_empty() and n.plans[0].done,"purchase")
	for phase in ["dispatch","arrival"]:
		n.put(s,"",{"day":1 if phase=="dispatch" else 2,"kind":"delivery","phase":phase,"person":"jang","item":"iron_sword"})
	n.put(s,"",{"day":2,"kind":"support","person":"jang","item":"iron_sword"})
	n.put(s,"",{"day":1,"kind":"free","text":"정리"})
	check(s.delivery.dispatch(s,"jang","urgent",{"iron_sword":1}),"dispatch")
	check(n.plans[1].done and not n.plans[2].done and not n.plans[3].done,"not yet received")
	s.opened = true
	check(s.next_day() and n.plans[2].done and n.plans[3].done,"real receipt")
	n.complete(s,n.plans[4].id)
	check(n.plans[4].completed_day==2,"actual day")
	s.open_shop()
	n.put(s,"",{"day":2,"kind":"support","person":s.current.id,"item":"iron_sword"})
	s.trade("gift","iron_sword")
	check(n.plans[5].done,"direct gift")
	check(j.start(3) and j.state.notebook.plans.is_empty(),"new empty")
	s = j.state
	var ui := preload("res://scenes/main.tscn").instantiate()
	ui.journey = j
	root.add_child(ui)
	await process_frame
	var before := var_to_bytes(j.snapshot())
	press(ui.lobby,"강호록 열기")
	press(ui.get_child(-1),"돌아가기")
	await process_frame
	press(ui.lobby,"강호여정도")
	var view = ui.route_view
	view.jump(6)
	check(view.notes.disabled,"future closed")
	view.jump(1)
	press(view,"강호록")
	var reader = ui.get_child(-1)
	check(reader.day==1 and before==var_to_bytes(j.snapshot()),"read only")
	check(reader.dates[5].disabled and reader.following.disabled,"future chapter locked")
	press(reader,"돌아가기")
	await process_frame
	check(view.visible and view.selected==1,"return to route")
	press(view,"돌아가기")
	await process_frame
	check(ui.lobby.enter.text=="영업 준비","ready")
	ui.lobby.enter.pressed.emit()
	ui._advance()
	var guest = s.current.id
	var held := var_to_bytes(s.visit)
	press(ui.menu,"강호록")
	reader = ui.get_child(-1)
	await process_frame
	await process_frame
	check(reader.body.get_global_rect().end.x<=1280 and reader.number.get_global_rect().end.y<=720,"reader bounds")
	check(reader.day==s.day and reader.body.text.contains(s.profiles[guest].name),"shop chapter")
	press(reader,"돌아가기")
	await process_frame
	check(ui.shop_margin.visible and held==var_to_bytes(s.visit),"no visit mutation")
	var loaded := slot()
	check(loaded.resume() and not s.Chronicle.unread(loaded.state,1),"saved reading position")
	ui._show_lobby()
	check(ui.lobby.enter.text=="영업 재개","resume")
	press(ui.lobby,"강호록 열기")
	press(ui.get_child(-1),"돌아가기")
	ui.lobby.enter.pressed.emit()
	check(s.current.id==guest and s.day==1,"guest retained")
	while not s.current.is_empty():
		ui._advance()
	ui._show_lobby()
	check(ui.lobby.enter.text=="마감 확인" and s.day==1,"closed")
	ui.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Notebook checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
