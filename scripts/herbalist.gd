extends RefCounted
const ID := "soyeon"
const HERB := "mountain_herb"
var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/soyeon.json"))

func endings() -> Dictionary:
	var rows: Dictionary = data.endings.duplicate(true)
	for id in rows:
		rows[id].merge({"owner":ID,"image":""})
	return rows

func configure(s) -> void:
	s.profiles[ID] = data.profile.duplicate(true)
	s.catalog[HERB] = data.herb
	s.items.append(data.herb)
	s.economy.rules.weapons[ID] = []
	s.economy.rules.medicine_value[HERB] = 0
	s.economy.rules.display_slots.weapon.optional = true
	s.delivery.rules.thanks[ID] = "산골까지 짐을 보내 주셔서 고맙습니다!"
	var a = s.activities
	a.rules.paths.gathering = data.path
	a.rules.events.study.materials.push_front(HERB)
	for id in ["harvest","stall"]:
		a.rules.events[id] = data[id].duplicate(true)
		a.rules.events[id].window = [1,int(s.config.invasion_day)-1]
	a.growth.miss.merge(data.miss)
	a.joint.rules.aid.thanks[ID] = "보내 주신 약 덕분에 산길을 다시 걸을 수 있게 됐어요!"
	s.story.words[ID] = data.words
	for kind in ["harvest_ok","harvest_fail","stall_ok","stall_fail"]:
		s.story.words.rules[kind] = s.story.words.rules.gather_ok.duplicate(true)
	s.story.special.specs.future = data.story.duplicate(true)
	s.story.special.specs.future.window[0] = 1-int(s.config.invasion_day)
	for id in data.follow:
		var spec: Dictionary = data.follow[id]
		s.story.special.specs[id] = {"title":spec.title,"major":"invasion","actor":ID,"reserve":true,
			"window":[1-int(s.config.invasion_day),-1],"scene":"line","lines":{"text":spec.text},
			"requires":{"previous":"future","choice":spec.choice,"successful_followup":true}}
	s.defense.endings.merge(endings())

func choice(s) -> String:
	return s.story.episodes.get("future",{}).get("choice","")

func request(s) -> void:
	var p: Dictionary = s.people[ID]
	if p.stock.get("rations",0)==0 and p.requests.is_empty():
		var r: Dictionary = data.profile.requests[0].duplicate(true)
		s.story.register(s,p,r)
		p.requests.append(r)

func offer(p: Dictionary,sent: Dictionary,rare: bool) -> Dictionary:
	var options: Array = data.harvest.loot.keys()
	if rare:
		options.append("century_herb")
	for item in options:
		if p.picked.get(item,0)>0 and p.stock.get(item,0)>sent.get(item,0):
			for wanted in ["rations","herb_hoe","herb_basket","protective_talisman","cotton_armor"]:
				if p.stock.get(wanted,0)==0:
					return {"give":wanted,"take":item}
	return {}

func fieldwork(s,p: Dictionary) -> void:
	var engine = s.activities
	var id := "harvest"
	if (choice(s)=="independent" or s.world.major.season.market_day(s)) and p.picked.get(HERB,0)>0 and p.stock.get(HERB,0)>0:
		id = "stall"
	var plan: Dictionary = engine.plan(p,id,s.day)
	if plan.is_empty() or not engine._roll(data[id].chance):
		return
	if id=="harvest":
		var level: int = data.path.ranks.find(p.rank)
		plan.success += int(data.harvest.level_bonus[level])
		for event in data.harvest.major_bonus:
			if s.world.major.records.get(event,{}).get("status")=="진행 중":
				plan.success += int(data.harvest.major_bonus[event])
	plan.title = data[id].title
	p.activity = plan
	if id=="harvest":
		var used: Dictionary = plan.cost.duplicate()
		if p.stock.get("herb_hoe",0)>0 and plan.success<data.harvest.hoe_cap:
			plan.success = mini(int(data.harvest.hoe_cap),plan.success+int(data.harvest.hoe_bonus))
			used.herb_hoe = 1
		engine.use_items(p,plan,used)

func loot(s,p: Dictionary,a: Dictionary) -> void:
	var weights: Dictionary = data.harvest.loot.duplicate()
	var level: int = data.path.ranks.find(p.rank)
	if level>=data.harvest.rare_level and s.world.active("herbs",s.day):
		weights.century_herb = data.harvest.rare_weight
	var item: String = s.activities._weighted(weights)
	var amount := int(data.harvest.amount) if item==HERB else 1
	var herb: Dictionary = s.catalog[item]
	if p.stock.get("herb_basket",0)>0 and herb.rarity=="일반":
		var extra := mini(int(data.harvest.basket_bonus),int(herb.stack_limit)-amount-int(p.stock.get(item,0)))
		if extra>0:
			amount += extra
			s.activities.effects.consume_or_use(p,a,"herb_basket",1,a.start,"채집량 증가",false)
	a.loot = item
	a.quantity = amount
	p.stock[item] = int(p.stock.get(item,0))+amount
	if not p.picked.has(item):
		s.activities._gain(p,data.harvest.diversity)
	p.picked[item] = int(p.picked.get(item,0))+amount

# Single evening shared by both participants, after urgent care and teaching.
func appraise(s,reserved: Array) -> void:
	var a = s.activities
	var p: Dictionary = s.people[ID]
	var h: Dictionary = s.people.hwa
	if ID in reserved or "hwa" in reserved or a.busy(p,s.day) or a.busy(h,s.day):
		return
	var spec: Dictionary = data.appraise
	var count: int = p.history.filter(func(e):return e.id=="appraise" and e.ok).size()
	if p.stock.get(HERB,0)<1 or count>=spec.limit or (count>0 and choice(s)!="learn"):
		return
	var bonus: int = s.world.major.season.rules.effects.plum.appraisal if s.world.major.season.event(s,s.day).get("id")=="plum" else 0
	if not a._roll((spec.guided if count>0 else spec.chance)+bonus):
		return
	var e := {"id":"appraise","actor":ID,"target":"hwa","title":"약재 감별","start":s.day,"end":s.day,
		"key":"appraise-%d"%s.day,"cost":{HERB:1}}
	a.use_items(p,e,e.cost)
	# Keep each owner's effect indices local to their own log.
	var reading := {"id":"appraise","key":e.key,"target":ID,"start":s.day,"title":e.title}
	var book: bool = h.stock.get("herbal_book",0)>0
	if book:
		a.use_items(h,reading,{"herbal_book":1})
		e.reference = "herbal_book"
	e.ok = a._roll(spec.success + (spec.book_bonus if book else 0))
	e.result = "성공" if e.ok else "실패"
	reserved.append_array([ID,"hwa"])
	p.history.append(e)
	h.history.append(e)
	var names := "소연과 화진이" if s.journal.entries.has(ID) and s.journal.entries.has("hwa") else "약초꾼과 의원이"
	if book:
		names += " 본초록을 펼쳐 놓고"
		s.story.notify("hwa",e.key,"exchange_book",{"result":"쓰임을 알아냈어요." if e.ok else "아직 풀리지 않는 대목이 있네요."},e.key)
	a.shared(s,e.key,e.result,names+" 산약초의 쓰임을 함께 알아냈다." if e.ok else names+" 산약초를 살폈으나 감별에 실패했다.",[ID,"hwa"])
	a._growth(s,p,spec.growth,e,e.key,not e.ok)
	a.effects.finish(p,e,s.day,e.result)
	if e.ok:
		# Only the collector's own spare medicines may pass to the doctor.
		if count>0:
			for item in data.appraise.share:
				if p.picked.get(item,0)>0 and p.stock.get(item,0)>0:
					p.stock[item]-=1
					p.picked[item]-=1
					h.stock[item] = int(h.stock.get(item,0))+1
					e.shared_item = item
					a.shared(s,e.key,"전달","감별을 마친 약초꾼이 의원에게 %s 한 개를 건넸다."%s.catalog[item].name,[ID,"hwa"])
					break
		a._growth(s,h,spec.doctor_growth,reading,e.key)
	if book:
		a.effects.finish(h,reading,s.day,e.result)
	observe(s,p,e)

func observe(s,p: Dictionary,e: Dictionary) -> void:
	var row: Dictionary = s.story.episodes.get("future",{})
	if row.has("choice") and e.id==("stall" if row.choice=="independent" else "appraise"):
		row.get_or_add("results",[]).append({"day":s.day,"activity":e.id,"success":e.ok})
	if s.journal.entries.has(ID):
		var entry: Dictionary = s.journal.entries[ID]
		entry.equipment = s.economy.equipment(p)
		entry.last_work = "제%d일 · %s · %s"%[s.day,e.title,"성공" if e.ok else "실패"]

func ending(p: Dictionary) -> String:
	var spec: Dictionary = data.thresholds
	var counts := {"harvest":0,"appraise":0,"stall":0}
	var injuries := 0
	var failures := 0
	for e in p.history:
		if counts.has(e.id):
			if e.ok:
				counts[e.id]+=1
			else:
				failures+=1
			if e.get("injury","")!="":
				injuries+=1
	var skilled: bool = data.path.ranks.find(p.rank)>0
	if skilled and counts.harvest>=spec.harvests and counts.stall>=spec.sales and p.silver>=spec.savings:
		return "herb_shop"
	if counts.appraise>=spec.cooperation and skilled:
		return "herb_bond"
	if (injuries>=spec.injuries or failures>=spec.failures) and p.silver<spec.savings and counts.appraise<spec.cooperation:
		return "herb_dream"
	return "herb_open"
