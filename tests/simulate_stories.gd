extends SceneTree
## Observe the real pre-roll plan once per free evening. No extra draws.
class Probe extends "res://scripts/interactions.gd":
	var opportunities := {"care":0,"old_care":0}
	func care_plan(shop) -> Dictionary:
		var plan := super.care_plan(shop)
		if not plan.is_empty():
			opportunities[plan.id]+=1
		return plan

var counts := {}
var seen := {}
func add(key: String,n := 1) -> void:
	counts[key]=counts.get(key,0)+n

func run_seed(seed_value: int,policy: String) -> void:
	var s := preload("res://scripts/shop_state.gd").new()
	s.new_run(seed_value,false)
	var probe := Probe.new()
	probe.rng=s.activities.joint.rng
	s.activities.joint=probe
	var initial := s.people.jang.injured as bool
	add("old_at_start",int(initial))
	# Controlled stock, without changing the NPCs or their odds.
	s.inventory.steel_sword=1
	s.inventory.basic_sword_manual=1
	s.inventory.wound_medicine=4
	s.inventory.hemostatic_powder=3
	seen.clear()
	while not s.invasion_reached():
		s.open_shop()
		while not s.current.is_empty():
			var id: String = s.current.id
			if s.visit.has("scene"):
				add(id+"_stories")
				seen[id]=true
				if id=="hwa" and s.visit.scene!="infirmary":
					seen["hwa_beyond_prep"]=true
				add("scene_"+s.visit.scene.get_slice(":",0))
			if s.story.special.waiting(s):
				if policy=="medical" or not s.story.special.answer(s,"teacher"):
					s.story.special.answer(s,"basics")
			if id=="baek" and s.day<s.activities.contest_day:
				s.trade("gift","steel_sword")
			if id=="jang" and policy!="medical" and s.story.waiting():
				s.trade("gift","basic_sword_manual")
			if id=="hwa" and policy!="mentor":
				for item in ["wound_medicine","hemostatic_powder"]:
					var target := (3 if item=="wound_medicine" else 2) if policy=="medical" else 2
					var amount := mini(target-int(s.current.stock.get(item,0)),int(s.inventory.get(item,0)))
					if policy=="balanced":
						amount=mini(amount,1)
					if amount>0 and s.trade("gift",item,amount)=="":
						add("supplied",amount)
			s.finish_visit()
		s.next_day()
	for id in seen:
		add(id+"_runs")
	for id in probe.opportunities:
		add(id+"_available",probe.opportunities[id])
	for p in s.people.values():
		for e in p.history:
			if e.has("injury"):
				add("injury_"+p.id)
			if e.id=="heal":
				add("self")
				add("self_ok",int(e.ok))
			if e.id not in ["care","old_care"] or p.id!="hwa":
				continue
			add(e.id+"_finished")
			var ok: bool = e.result=="성공"
			add(e.id+"_ok",int(ok))
			var told: bool = s.story.delivered.has("hwa"+e.key) or s.story.episodes.values().any(func(row):return row.get("event")==e.key and row.get("status")=="완료")
			if e.get("letter",false):
				add(e.id+"_letter")
				assert(not told)
			if told:
				add(e.id+"_told")
				add(e.id+"_ok_told",int(ok))
			elif e.end>=s.config.invasion_day-1:
				add("no_day")
			elif p.visits.any(func(v):return v.day>e.end):
				add("missed_slot")
			else:
				add("no_visit")
			if e.get("letter",false):
				add("letters")
				add("letters_ok",int(ok))
	var pending: Dictionary = probe.pending
	if pending.get("id") in ["care","old_care"]:
		add(pending.id+"_pending")
	s.start_defense()

func _initialize() -> void:
	for policy in ["mentor","medical","balanced"]:
		counts.clear()
		for seed_value in 100:
			run_seed(seed_value,policy)
		print(policy," ",JSON.stringify(counts))
	quit()
