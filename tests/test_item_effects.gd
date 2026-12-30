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
var folder := "user://effects-%d" % Time.get_ticks_usec()

func slot() -> Journey:
	var j := Journey.new()
	j.directory = folder
	return j

func _initialize() -> void:
	call_deferred("run")

func setup() -> void:
	s.new_run(3,null,10)
	s.world.events.clear()
	for p in s.people.values():
		p.stock.clear()
		p.item_effects.clear()
		p.weapon_peak = 0
		p.equipment = s.economy.equipment(p)

func give(p: Dictionary,item: String) -> void:
	s.receive_item(p,item,"gift",s.pending_request(p,item),s.economy.equipment(p),{"bonus":false})

func weapons() -> void:
	setup()
	var b: Dictionary = s.people.baek
	give(b,"saber")
	check(s.activities.plan(b,"escort",6).is_empty(),"unusable saber")
	give(b,"iron_sword")
	give(b,"steel_sword")
	check(b.equipment.weapon=="steel_sword" and b.stock.iron_sword==1 and b.item_effects.back().replaced,"upgrade")
	var progress: float = b.progress
	give(b,"steel_sword")
	check(b.progress==progress and b.item_effects.size()==2,"no duplicate reward")
	give(b,"basic_sword_manual")
	check(b.item_effects.size()==2,"manual not used on receipt")
	s.activities.daily(s,b)
	check(b.progress==progress+16 and b.stock.basic_sword_manual==1,"steel sword and manual practice")
	check(b.item_effects.back().activity=="daily" and b.item_effects.back().target=="baek","personal study")
	check(s.activities.plan(b,"escort",6).success==65,"equipped weapon")
	give(b,"clear_sword")
	check(s.activities.plan(b,"escort",6).success==75,"higher grade")
	var j: Dictionary = s.people.jang
	j.injured = false
	for id in s.activities.rules.events:
		s.activities.rules.events[id].chance = 100 if id=="escort" else 0
	give(j,"saber")
	give(j,"rations")
	s.activities._start(j,6)
	check(j.activity.id=="escort" and j.activity.success==65 and j.stock.rations==0,"saber escort supplies")
	check(j.stock.saber==1 and j.activity.used.saber==1,"retained blade")

func danger() -> void:
	setup()
	var j: Dictionary = s.people.jang
	give(j,"cotton_armor")
	give(j,"protective_talisman")
	var a := {"id":"escort","start":6}
	s.day = 7
	check(not s.activities.injury_roll(s,j,a,1501) and a.risk==15 and j.stock.protective_talisman==1,"safe roll")
	give(j,"protective_armor")
	a = {"id":"escort","start":6}
	check(s.activities.injury_roll(s,j,a,500) and a.risk==10 and j.stock.protective_talisman==1,"residual risk")
	a = {"id":"escort","start":6}
	check(not s.activities.injury_roll(s,j,a,501) and j.stock.protective_talisman==0,"guard fires")
	check(j.item_effects.back().day==7 and j.item_effects.back().delivered==1 and j.item_effects.back().consumed,"guard provenance")
	s.story.activity_news(s,j,a,false,"실패")
	check(s.story.inbox.jang.back().kind=="protected","actual rescue")
	var h: Dictionary = s.people.hwa
	h.stock.protective_armor = 1
	check(s.activities.injury_roll(s,h,{"id":"gather"},2400),"no unworn armor bonus")

func consumables() -> void:
	for item in ["small_elixir","great_elixir","millennium_ginseng"]:
		setup()
		var b: Dictionary = s.people.baek
		give(b,item)
		check(b.progress==0 and b.item_effects.is_empty(),"no passive growth")
		s.activities._start(b,6)
		check(b.stock[item]==0 and b.item_effects.back().result=="" and b.item_effects.back().consumed,"dose at start")
		s.day = b.activity.end
		s.activities._finish(s,b)
		check(b.item_effects.back().growth.actor=="baek" and s.activities.plan(b,"retreat",9).is_empty(),"single dose")
	setup()
	var h: Dictionary = s.people.hwa
	var b: Dictionary = s.people.baek
	var joint = s.activities.joint
	joint.injure(b,1,"중상")
	give(b,"wound_medicine")
	check(b.item_effects.back().recovery.before==b.hurt_until+1 and not b.stock.has("wound_medicine"),"aid consumed")
	give(h,"wound_medicine")
	joint.rules.care.chance=100
	joint._start(s)
	joint.pending.success=100
	joint._finish(s)
	check(h.item_effects.back().target=="baek" and h.item_effects.back().result=="성공" and b.injury=="","patient")
	check(h.stock.wound_medicine==0 and joint.contribution(s)==0 and s.activities.plan(h,"study",6).is_empty(),"no reused medicine")

func lesson() -> void:
	for interrupt in [false,true]:
		setup()
		var j: Dictionary = s.people.jang
		var joint = s.activities.joint
		s.day=6
		give(j,"basic_sword_manual")
		joint.rules.mentor.chance=100
		joint.process_day(s)
		var log_entry: Dictionary = j.item_effects.back()
		check(log_entry.target=="baek" and log_entry.user=="jang" and log_entry.result=="" and log_entry.method=="gift","mentor roles")
		s.day=7
		joint.pending.success=100
		if interrupt:
			joint.injure(s.people.baek,7,"중상")
		joint.process_day(s)
		check(j.stock.basic_sword_manual==1 and joint.pending.is_empty(),"book retained")
		if interrupt:
			check("중상" in log_entry.result and not log_entry.has("growth"),"no interrupted growth")
		else:
			check(log_entry.result=="성공" and log_entry.growth.actor=="baek","student growth only")

func shipment() -> void:
	var j := slot()
	check(j.start(3,"none",null,10),"start")
	s = j.state
	s.world.events.clear()
	s.guild.buy(s,"person","baek")
	s.inventory.steel_sword=1
	check(s.delivery.dispatch(s,"baek","urgent",{"steel_sword":1}),"dispatch")
	s.opened=true
	s.next_day()
	var p: Dictionary = s.people.baek
	var entry: Dictionary = p.item_effects.back()
	check(entry.method=="delivery" and entry.day==2 and entry.delivered==2 and p.equipment.weapon=="steel_sword","delivery equipment")
	var logs: Array = p.item_effects.duplicate(true)
	check(j.save() and j.resume() and j.state.people.baek.item_effects==logs,"save and restore")
	s = j.state
	s.day = int(s.config.invasion_day)-1
	s.opened=true
	s.next_day()
	check(s.start_defense().roster.baek.item_effects==logs,"final snapshot")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	weapons()
	danger()
	consumables()
	lesson()
	shipment()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Effects checks: %d, failures: %d" % [checks,failures])
	quit(int(failures>0))
