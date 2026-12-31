extends SceneTree

const Shop = preload("res://scripts/shop_state.gd")
const Journey = preload("res://scripts/journey.gd")
var j := Journey.new()
var s: Shop
var p: Dictionary
var checks := 0
var failures := 0

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func visit(id: String) -> void:
	s.queue=[id]
	s._receive()

func setup() -> void:
	check(j.start(3,"none",true),"start")
	s=j.state
	p=s.people.soyeon
	s.world.events.clear()
	visit("hwa")
	visit("soyeon")
	check("소연" in s.visit.lines.front() and "건량" in s.visit.ask and not s.story.special.waiting(s),"first visit")
	check(p.rank=="초보 약초꾼" and p.favor==20 and p.silver==45,"initial")
	s.herbalist.data.harvest.chance=100
	s.herbalist.data.harvest.loot={"mountain_herb":100}
	s.activities.rules.events.harvest.success=100
	s.activities.rules.growth_limit=100
	s.activities.rules.events.harvest.growth=200
	s.herbalist.data.appraise.chance=100
	s.herbalist.data.appraise.guided=100
	s.herbalist.data.appraise.success=100

func harvest() -> void:
	s.herbalist.fieldwork(s,p)
	s.activities._finish(s,p)

func trade() -> void:
	setup()
	s.inventory.rations=2
	s.inventory.cotton_armor=2
	check(s.trade("sale","rations")=="" and p.silver==45-s.visitor_price("rations"),"sale")
	check(s.trade("gift","cotton_armor")=="" and s.trade("gift","cotton_armor")=="" and p.progress==0,"no gift grinding")
	harvest()
	check(p.stock.mountain_herb==2 and p.picked.mountain_herb==2 and p.stock.rations==0,"real loot")
	check(p.rank=="숙련 약초꾼" and p.history.back().used.rations==1,"growth and consumption")
	s.day=2
	s.world.morning(s)
	s.herbalist.request(s)
	visit("soyeon")
	check("지난번 건량" in s.visit.ask and s.visit.offer.take=="mountain_herb","real preparation")
	check(s.trade("swap","rations")=="" and p.stock.mountain_herb==1 and p.picked.mountain_herb==1 and s.inventory.mountain_herb==1,"barter")
	check(j.save() and j.resume(),"restore")
	s=j.state
	p=s.people.soyeon
	check(p.stock.mountain_herb==1 and s.catalog.mountain_herb.stack_limit==5,"inventory persisted")
	check(not s.activities.injury_roll(s,p,{"id":"harvest","start":2},1600),"armor")
	p.stock.protective_talisman=1
	check(not s.activities.injury_roll(s,p,{"id":"harvest","start":2},1300) and p.stock.protective_talisman==0,"talisman")
	s.activities.joint.injure(p,2,"부상")
	p.hurt_until=5
	s.inventory.wound_medicine=1
	check(s.trade("gift","wound_medicine")=="" and p.hurt_until==3,"aid")
	s.herbalist.fieldwork(s,p)
	check(p.activity.is_empty(),"no gathering injured")
	s.people.hwa.stock={"wound_medicine":1}
	s.activities.joint.rules.care.chance=100
	s.people.jang.injured=false
	s.activities.joint._start(s)
	check(s.activities.joint.pending.target=="soyeon","care target")
	s.activities.joint.pending.success=100
	s.activities.joint._finish(s)
	check(p.injury=="" and s.people.hwa.stock.wound_medicine==0,"doctor cure")
	s.people.hwa.stock={"mountain_herb":1}
	check(s.activities.joint.contribution(s)==0 and s.activities.plan(s.people.hwa,"study",6).cost.mountain_herb==1,"research only")

func fork(choice: String) -> void:
	setup()
	harvest()
	s.day=2
	s.world.morning(s)
	var h: Dictionary=s.people.hwa
	h.activity={"id":"study","end":3}
	s.herbalist.appraise(s,[])
	check(p.stock.mountain_herb==2 and not s.story.special.eligible(s,"future"),"busy doctor")
	h.activity={}
	var reserved := []
	s.herbalist.appraise(s,reserved)
	check(p.history.back().id=="appraise" and reserved.size()==2 and p.stock.mountain_herb==1,"joint study")
	s.day=3
	s.world.morning(s)
	visit("soyeon")
	check(s.visit.options.size()==2 and j.save() and j.resume(),"pending choice")
	s=j.state
	p=s.people.soyeon
	var before := [p.silver,p.progress,p.rank]
	check(s.story.special.answer(s,choice) and not s.story.special.answer(s,choice),"one answer")
	check(before==[p.silver,p.progress,p.rank],"no immediate reward")
	if choice=="learn":
		s.herbalist.data.appraise.guided=100
		s.herbalist.data.appraise.success=100
		s.people.hwa.stock={}
		p.stock.hemostatic_powder=2
		p.picked.hemostatic_powder=1
		s.herbalist.appraise(s,[])
		check(p.stock.hemostatic_powder==1 and s.activities.joint.contribution(s)==1,"one real transfer")
		check(s.herbalist.ending(p)=="herb_bond","bond ending")
	else:
		s.herbalist.data.stall.chance=100
		s.activities.rules.events.stall.success=100
		s.herbalist.fieldwork(s,p)
		check(p.activity.id=="stall" and p.stock.mountain_herb==1,"sale costs stock")
		s.activities._finish(s,p)
		check(p.stock.mountain_herb==0 and p.silver>before[0] and p.history.back().payment.amount==p.silver-before[0],"actual payment")
	check(j.save() and j.resume() and j.state.story.episodes.future.choice==choice,"saved route")
	s=j.state
	s.day=4
	visit("soyeon")
	check(s.visit.get("scene")==("apprentice" if choice=="learn" else "merchant"),"follow-up after success")

func character_art() -> void:
	check(j.start(0,"none",true),"development cast")
	s=j.state
	s.open_shop()
	while not s.current.is_empty() and s.current.id!="soyeon":
		s.finish_visit()
	check(s.current.get("id")=="soyeon" and j.save() and j.resume(),"resume natural visit")
	s=j.state
	check(s.current.get("id")=="soyeon","same visitor")
	var visuals := preload("res://scripts/visuals.gd").new()
	for id in ["soyeon","hayeon"]:
		var stage := visuals.stage(id,Label.new())
		var actor: TextureRect = stage.get_node("Visitor")
		var face := visuals.character(id,"portrait")
		check(actor.visible and face!=null and face.atlas==actor.texture.atlas,"shared image "+id)
		if face!=null:
			var bounds := Rect2(Vector2.ZERO,face.atlas.get_size())
			check(bounds.encloses(face.region) and face.region.size.x==face.region.size.y,"portrait bounds "+id)
			check(bounds.encloses(actor.texture.region) and is_equal_approx(actor.anchor_bottom,0.95),"body bounds "+id)
			check(face.atlas.resource_path=="res://assets/characters/"+id+".png","path "+id)
		stage.free()

func check_ui() -> void:
	setup()
	p.stock={"hemostatic_powder":1,"wound_medicine":1,"mountain_herb":2,"century_herb":1,"cotton_armor":1}
	var ui = preload("res://scenes/main.tscn").instantiate()
	ui.journey=j
	root.add_child(ui)
	ui._operate()
	await process_frame
	await process_frame
	check(ui.guest_panel.get_global_rect().end.y<=720 and ui.shop_margin.get_global_rect().end.x<=1280,"trade bounds")
	var actor = ui.guest.get_node("ShopArt/Visitor")
	check(actor.visible and actor.texture.atlas.resource_path.ends_with("/soyeon.png"),"visitor art")
	ui._lobby_book("soyeon")
	await process_frame
	check(has_soyeon(ui.biographies.page),"journal art")
	check(ui.biographies.page.get_global_rect().end.x<=1280,"journal layout")
	ui.free()

func has_soyeon(panel: Control) -> bool:
	return panel.find_children("*","TextureRect",true,false).any(func(node):
		return node.texture is AtlasTexture and node.texture.atlas.resource_path.ends_with("/soyeon.png"))

func risk() -> void:
	setup()
	s.activities.rules.events.harvest.success=0
	s.activities.rules.injury_chance=100
	s.herbalist.fieldwork(s,p)
	s.activities._finish(s,p)
	check(p.injury!="" and p.picked.is_empty(),"failed climb and injury")
	p.stock.hemostatic_powder=1
	check(s.herbalist.offer(p,{},true).is_empty(),"gifts cannot become harvested stock")

func finale() -> void:
	setup()
	check(s.herbalist.ending(p)=="herb_open","no unfounded tragedy")
	p.history=[{"id":"harvest","ok":false,"injury":"부상"},{"id":"harvest","ok":false,"injury":"경상"}]
	check(s.herbalist.ending(p)=="herb_dream","repeated injury")
	p.history=[{"id":"harvest","ok":true},{"id":"harvest","ok":true},{"id":"stall","ok":true},{"id":"stall","ok":true}]
	p.rank="숙련 약초꾼"
	p.silver=70
	p.stock={"century_herb":5,"rations":10}
	s.people.hwa.stock={}
	s.current={}
	s.opened=true
	s.day=9
	s.next_day()
	var report:=s.start_defense()
	check(report.medicine==0 and report.provisions<10 and not report.roster.soyeon.participates,"no private stock")
	check(report.roster.soyeon.ending=="herb_shop" and j.save(),"independence ending")
	check(j.start(4,"none",false) and j.state.people.size()==3 and not j.state.catalog.has("mountain_herb"),"original mode")
	check(j._profile().history.back().report.roster.soyeon.ending=="herb_shop","history")
	var ui=preload("res://scenes/main.tscn").instantiate()
	ui.journey=j
	root.add_child(ui)
	var viewer=preload("res://scripts/archive_screen.gd").new()
	ui.add_child(viewer)
	viewer.setup(ui)
	viewer.open(viewer.gallery.bind("soyeon",2))
	await process_frame
	check(viewer.page.get_global_rect().end.y<=720,"archive layout")
	check(viewer.page.find_children("*","TextureRect",true,false).any(func(pic):return pic.texture.resource_path=="res://assets/endings/characters/soyeon_herbal_shop.png"),"chronicle shop illustration")
	viewer.open(viewer.record.bind(j._profile().history.back()))
	await process_frame
	check(has_soyeon(viewer.page),"past journey portrait")
	ui.free()

func run() -> void:
	j.directory="user://herbalist-%d"%Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(j.directory)
	character_art()
	trade()
	fork("learn")
	fork("independent")
	risk()
	await check_ui()
	await finale()
	for file in DirAccess.get_files_at(j.directory):
		DirAccess.remove_absolute(j.directory.path_join(file))
	DirAccess.remove_absolute(j.directory)
	print("Herbalist checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
