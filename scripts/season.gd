extends RefCounted
## Adapters for the fifteen-day calendar. The major record owns the facts;
## action details remain in the actor's existing history and receipts.
var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/season.json"))
var catalog: Dictionary = rules.catalog

func bind_story(s) -> void:
	var first: String = s.world.major.selected.get(1,"")
	if not s.swordsman or first not in ["forge","plum"]:
		return
	var specs: Dictionary = s.story.special.specs
	for id in ["rival","companions","own_blade"]:
		specs[id].major = first
	specs.rival.lines.equal = "매화 아래에서 백운과 검을 맞대니 내 허점이 보였소. 앞으로 어떻게 수련해야 할까?" if first=="plum" else "병기를 보는 눈은 길렀는데, 백운과 나는 같은 검을 들고도 길이 다르더군. 누구와 수련하면 좋겠소?"

func event(s,day: int) -> Dictionary:
	if s.config.invasion_day!=15:
		return {}
	var calendar = s.world.major
	var e: Dictionary = calendar.records.get(calendar.selected.get(ceili(day/5.0),""),{})
	return e if e.get("day")==day and e.status!="취소" and rules.effects.has(e.id) else {}

func factor(s,item: String,day: int) -> float:
	var e := event(s,day)
	if e.is_empty():
		return 1.0
	var spec: Dictionary = rules.effects[e.id]
	if item in spec.get("items",[]) or s.catalog[item].category in spec.get("categories",[]):
		return spec.factor
	return 1.0

func market_day(s) -> bool:
	return event(s,s.day).get("id") in ["plum","scarcity"]

func requested_items(spec: Dictionary,id: String,path: String) -> Array:
	var items := []
	for wanted in spec.get(path,[]):
		items.append({"steel_sword":"steel_saber","basic_sword_manual":"basic_saber_manual"}.get(wanted,wanted) if id=="jang" else wanted)
	return items

func requests(s) -> void:
	for e in s.world.major.records.values():
		if not rules.effects.has(e.id) or not e.has("people") or not s.world.major.can_prepare(s,e) or e.status not in ["예정","진행 중"] or e.day-s.day>=5:
			continue
		var spec: Dictionary = rules.effects.get(e.id,{})
		for id in e.people:
			var p: Dictionary = s.people[id]
			if s.activities.busy(p,s.day) or s.story.requests.any(func(r):return r.owner==id and r.get("occasion")==e.id):
				continue
			for item in requested_items(spec,id,p.path):
				if p.stock.get(item,0)>0 or p.requests.any(func(r):return r.options.has(item)):
					continue
				if item=="steel_sword" and p.stock.get("clear_sword",0)>0:
					continue
				if item=="cotton_armor" and p.stock.get("protective_armor",0)>0:
					continue
				var phrase: String = {"jang":"%s 준비로 %s 한 점을 구하고 있네.","hayeon":"%s 준비에 쓸 %s, 여기서 구할 수 있겠소?","hwa":"%s에 대비해 %s 한 첩을 구하고 있어요."}.get(id,"%s 준비에 쓸 %s, 구할 수 있을까요?")
				var r := {"options":{item:1},"work":item,"occasion":e.id,"through":e.day,"line":phrase%[e.title,s.catalog[item].name]}
				s.story.register(s,p,r)
				p.requests.append(r)
				break

func resolve(s,reserved: Array) -> void:
	var e := event(s,s.day)
	if e.is_empty() or e.status!="진행 중" or e.has("participants"):
		return
	e.participants = []
	e.facts = []
	if e.id=="scarcity":
		var h: Dictionary = s.people.hwa
		if "hwa" not in reserved and not s.activities.busy(h,s.day):
			var plan: Dictionary = s.activities.plan(h,"study",s.day)
			if not plan.is_empty() and s.activities._roll(s.activities.rules.events.study.chance+rules.effects.scarcity.extra_study):
				h.activity = plan
				plan.major = e.id
				s.activities.begin_plan(h,"study")
				for item in plan.cost:
					s.story.care.consume(item,plan.cost[item])
		return
	if e.id=="tournament":
		return
	var a = s.activities
	var eligible := []
	for id in e.people:
		var p: Dictionary = s.people[id]
		if p.path!="martial" or id in reserved or a.busy(p,s.day):
			continue
		if s.economy.equipment(p).weapon!="":
			eligible.append(id)
		elif id=="jang" and e.id in ["forge","alliance"]:
			var advice := "살 때는 칼끝만 보지 말게. 손에 쥐고 무게가 어디에 실리는지 봐야 하네." if e.id=="forge" else "무림맹에서 후배들에게 대열을 지키는 법을 일러 주었네. 내 칼도 준비해야겠군."
			var fact := "병장기 품평에서 칼의 균형을 가늠하는 법을 전했다." if e.id=="forge" else "무림맹의 후배들에게 진법을 일러 주었다."
			p.history.append({"id":e.id,"key":e.id,"title":e.title,"actor":id,"start":s.day,"end":s.day,"result":fact,"role":"조언"})
			a._report(s,p,fact,"",e.id)
			s.story.notify(id,e.id,"field_report",{"account":advice,"result":fact},e.id)
			reserved.append(id)
	if e.id=="plum" and eligible.size()!=2:
		return
	var spec: Dictionary = rules.effects[e.id]
	var paired: bool = e.id=="plum"
	var common: bool = paired and a._roll(spec.chance)
	for id in eligible:
		var p: Dictionary = s.people[id]
		var kit: Dictionary = s.economy.equipment(p)
		var rank: int = a.rules.paths.martial.ranks.find(p.rank)
		var quality: int = s.economy.rules.weapon_value.get(kit.weapon,0)
		var chance := int(spec.chance)+rank*5+int(quality/2.0)
		if p.injured:
			chance -= int(a.rules.old_wound_penalty)
		if e.id=="alliance":
			chance += int(p.favor/5.0)
		var ok: bool = common if paired else a._roll(clampi(chance,5,95))
		var action := {"id":e.id,"key":e.id,"actor":id,"title":e.title,"start":s.day,"end":s.day,"ok":ok,"cost":{}}
		var line := ""
		var reply := ""
		match e.id:
			"forge":
				var weapon: String = s.catalog[kit.weapon].name
				line = weapon+"의 무게에 맞는 초식을 찾아냈다." if ok else weapon+"의 균형을 살피며 초식을 다시 익혔다."
				if id=="jang":
					reply = "명검도 손에 맞아야 제힘을 내지. 이번엔 내 칼의 무게부터 다시 살폈네."
				else:
					reply = "장인들의 병기를 보고 돌아와 %s에 맞춰 초식을 다듬었%s"%[weapon,"소." if id=="hayeon" else "습니다!"]
			"plum":
				action.partner = "baek" if id=="hayeon" else "hayeon"
				line = "매화 아래에서 검을 맞대며 서로의 빈틈을 배웠다." if ok else "매화 아래에서 검을 맞댔으나 아직 호흡이 맞지 않았다."
				reply = "꽃잎 사이로 마주한 검끝이 아직도 눈에 선하오." if id=="hayeon" else "매화 아래에서 다른 검객과 합을 겨뤘습니다!"
			"alliance":
				line = "무림맹의 합동 진법을 익혀 방어 훈련을 마쳤다." if ok else "진법에 익숙해지지 못해 기초부터 다시 연습했다."
				reply = "혼자 휘두를 때와 달리 옆 사람의 보폭도 살펴야 하더군." if id!="baek" else "무림맹에서 동료의 보폭에 맞춰 검을 쓰는 법을 연습했습니다."
			"bandits":
				line = "산적을 물리치고 상단의 길을 열었다." if ok else "산적의 매복에 밀려 물러났다."
				reply = "토벌대에 합류해 산길에서 싸웠습니다." if id=="baek" else "산적들과 부딪혀 보니 좁은 길에선 보법이 중요하더군."
		a.use_items(p,action,{kit.weapon:1})
		if e.id=="bandits" and not ok and a.injury_roll(s,p,action,a.rng.randi_range(1,10000)):
			a.joint.injure(p,s.day)
			p.injury_source.activity = e.id
			action.injury = p.injury
			line += " 부상 정도는 "+p.injury+"."
		action.result = line
		p.history.append(action)
		reserved.append(id)
		a._report(s,p,line,action.get("injury",""),e.id)
		s.story.notify(id,e.id,"field_report",{"account":reply,"result":line},e.id)
		a._growth(s,p,spec.growth,action,e.id,not ok)
		a.effects.finish(p,action,s.day,line)

func record(s) -> void:
	if s.config.invasion_day!=15:
		return
	for e in s.world.major.records.values():
		if not e.has("facts"):
			continue
		for id in e.people:
			var p: Dictionary = s.people[id]
			for i in p.history.size():
				var row: Dictionary = p.history[i]
				if row.get("end")!=s.day:
					continue
				var related: bool = row.get("major")==e.id or row.id==e.id or row.get("cause",{}).get("activity")==e.id
				if s.day==e.day and e.id in ["scarcity","plum","bandits"] and row.id in ["harvest","stall","appraise","study","care","old_care","gather"]:
					related = true
				if not related:
					continue
				if row.get("result")!="불참" and id not in e.participants:
					e.participants.append(id)
				e.facts.append({"actor":id,"history_index":i,"day":s.day,"activity":row.id,"result":row.get("result",""),
					"known":s.journal.entries.has(id),"injury":row.get("injury",""),"support":row.get("supporters",[]),
					"cause":row.get("cause",{}),"partner":row.get("partner",row.get("target","")),
					"rank_before":row.get("training",{}).get("from",""),"rank_after":row.get("training",{}).get("to","")})
		if e.day!=s.day:
			continue
		e.requests = []
		for request in s.story.requests:
			if request.get("occasion")==e.id:
				e.requests.append(request.uid)
		for actor in e.people:
			var person: Dictionary = s.people[actor]
			for visit in person.visits:
				if visit.day<e.day-4 or visit.day>e.day:
					continue
				for index in visit.trades.size():
					var t: Dictionary = visit.trades[index]
					if not t.has("given"):
						continue
					var requested: bool = s.story.requests.any(func(r):return r.owner==actor and r.get("occasion")==e.id and r.options.has(t.given) and r.day<=visit.day)
					if requested:
						e.get_or_add("trades",[]).append({"actor":actor,"day":visit.day,"index":index})
		if e.id=="tournament":
			continue
		if e.id in ["scarcity","plum"]:
			var h: Dictionary = s.people.hwa
			if e.id=="scarcity" and not s.activities.busy(h,s.day):
				var stock: int = s.activities.joint.medicine_value(h)
				var line := "약재 수급난 때 약장에 남은 약이 있어 한숨 돌렸어요." if stock>0 else "약재가 귀해지니 약장이 텅 비더군요. 미리 챙길 걸 그랬어요."
				s.story.notify("hwa",e.id,"field_report",{"account":line,"result":"약장 확인"},e.id)
			for fact in e.facts:
				if fact.actor=="soyeon" and fact.activity in ["harvest","stall","appraise"]:
					var row: Dictionary = s.people.soyeon.history[fact.history_index]
					var account := "그날은 마음먹은 대로 풀리지 않았어요. 그래도 내일을 준비해야죠."
					if row.ok:
						account = {"harvest":"산을 뒤진 보람이 있었어요. %s도 찾았답니다!"%s.catalog.get(row.get("loot",""),{}).get("name","약초"),"stall":"그날 제가 캔 약초가 팔렸어요. 가게를 열 밑천에 보탰지요.","appraise":"의원님과 약초를 가려 보니 비슷해 보여도 쓰임은 다르더라고요."}[fact.activity]
					s.story.notify("soyeon",e.id,"field_report",{"account":account,"result":fact.result},e.id)
		e.summary = {"forge":"장인들이 새 병기를 선보이고 품평을 마쳤다.","plum":"꽃잎이 지는 저녁, 화산의 장이 파했다.",
			"alliance":"무림맹이 결성되었다. 실제 참전은 침공 당일에 정해진다.","bandits":"토벌대가 산길에서 돌아왔다.",
			"scarcity":"약재를 찾아 산과 장터를 오가던 하루가 저물었다."}[e.id]
		if e.id=="bandits":
			var victories: int = e.facts.filter(func(f):return f.activity=="bandits" and s.people[f.actor].history[f.history_index].ok).size()
			e.summary = "토벌대가 상단의 퇴로를 확보했다." if victories else "산길의 위협은 여전히 가시지 않았다."
		s.activities.reports.append(e.summary)
		s.journal.announce(s.day,e.id,"현장 소식",e.summary)
