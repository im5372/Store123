extends SceneTree
## Default store only. No injected inventory, money, appointments, or activity rolls.
var counts := {}
var initial := {}
var paired := {}
var s := preload("res://scripts/shop_state.gd").new()
func add(key: String,n := 1) -> void:
	counts[key]=counts.get(key,0)+n

func support(item: String) -> void:
	if s.inventory.get(item,0)==0 and s.supplier_stock.get(item,0)>0:
		s.buy(item)
	if s.inventory.get(item,0)>0:
		s.trade("gift",item)

func run_seed(n: int,mode: String) -> void:
	s.new_run(n,null,15)
	var m = s.world.major
	assert(s.people.size()==5 and m.records.invasion.day==15)
	var fingerprint := [m.selected.duplicate(),s.rng.state,s.activities.rng.state,s.activities.contest_rng.state,s.world.rng.state,s.story.rng.state,s.activities.joint.rng.state,s.supplier_stock.duplicate(),s.world.rates.duplicate()]
	assert(initial.get_or_add(n,fingerprint)==fingerprint)
	add("pair."+m.selected[1]+"."+m.selected[2])
	add(m.selected[1])
	add(m.selected[2])

	while not s.invasion_reached():
		s.open_shop()
		add("days")
		while not s.current.is_empty():
			if s.story.special.waiting(s):
				var options: Array = s.visit.options
				var choice: String = options[0].id
				if s.current.id=="soyeon" and n%4>=2:
					choice = "independent"
				if s.current.id=="hayeon" and n%2==1:
					choice = "alone"
				var answered: bool = s.story.special.answer(s,choice)
				assert(answered)
				add("choice."+choice)
			var p: Dictionary = s.current
			if mode=="minimal":
				s.finish_visit()
				continue
			if mode=="doctor":
				if p.id=="hwa":
					for item in ["wound_medicine","hemostatic_powder","herbal_book"]:
						if p.stock.get(item,0)<(1 if item=="herbal_book" else 3):
							support(item)
				s.finish_visit()
				continue
			match p.id:
				"baek":
					if s.day<5 and s.activities.best_sword(p)=="":
						support("iron_sword")
				"jang":
					if s.story.waiting():
						support("basic_sword_manual")
				"hwa":
					if p.stock.get("wound_medicine",0)<2:
						support("wound_medicine")
				"soyeon":
					if p.stock.get("rations",0)==0:
						support("rations")
				"hayeon":
					if p.stock.get("basic_sword_manual",0)==0:
						support("basic_sword_manual")
					if s.day<5 and p.equipment.weapon=="iron_sword":
						support("steel_sword")
			s.finish_visit()
		var advanced := s.next_day()
		assert(advanced)
	var report := s.start_defense()

	assert(s.day==15 and report.roster.size()==5)
	paired.get_or_add(n,{})[mode]=[report.ending,report.roster.hwa.ending,report.roster.hayeon.ending,report.medicine]
	add("medicine",report.medicine)
	add(report.outcome)
	add("overall."+report.ending)
	for id in s.people:
		var p: Dictionary = s.people[id]
		var scenes: Array = p.visits.filter(func(v):return v.has("scene"))
		add(id+".visits",p.visits.size())
		add(id+".met",int(not p.visits.is_empty()))
		add(id+".stories",scenes.size())
		add(id+".reach",int(not scenes.is_empty()))
		add(id+".ending."+report.roster[id].ending)
		add(id+".rank",p.training.filter(func(t):return t.from!=t.to).size())
		add(id+".favor",p.favor)
		add(id+".follow",scenes.filter(func(v):return v.scene in ["companions","own_blade","merchant","apprentice","lesson","practice","journey","healer","research"] or "-" in v.scene or v.scene.begins_with("treatment:")).size())
		for v in scenes:
			add("scene."+v.scene)
		for e in p.history:
			if e.get("injury","")!="":
				add("hurt")
				add("hurt."+e.id)
			if e.id in ["care","mentor","old_care"] and e.actor==id:
				add("action."+e.id+"."+e.result)
				if e.id=="care":
					add("treated."+e.get("cause",{}).get("activity","unknown")+"."+e.result)
			if e.id in ["appraise","stall"] and id=="soyeon" or e.id in ["guidance","together","alone","plum"] and id=="hayeon":
				add("action."+e.id+(".ok" if e.ok else ".miss"))
	for key in [m.selected[1],m.selected[2],"invasion"]:
		assert(m.records[key].status=="완료" and m.records[key].actual==m.records[key].day)

func _initialize() -> void:
	var all := {}
	for mode in ["minimal","doctor","balanced"]:
		counts = {}
		for n in 100:
			run_seed(n,mode)
		all[mode] = counts
		print(mode," ",counts.days)
	for mode in ["doctor","balanced"]:
		var changes := []
		for i in 4:
			changes.append(paired.values().filter(func(row):return row.minimal[i]!=row[mode][i]).size())
		all[mode].differences = changes
	print(JSON.stringify(all))
	quit()
