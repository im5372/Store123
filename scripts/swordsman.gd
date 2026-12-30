extends RefCounted

var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/hayeon.json"))

func endings() -> Dictionary:
	var rows: Dictionary = data.endings.duplicate(true)
	for row in rows.values():
		row.merge({"owner":"hayeon","image":""})
	return rows

func configure(s) -> void:
	s.profiles.hayeon = data.profile
	s.delivery.rules.thanks.hayeon = "표국에서 짐을 잘 받았소. 이 마음은 기억하리다."
	var rules: Dictionary = s.economy.rules
	rules.weapons.hayeon = rules.weapons.baek
	rules.manuals.hayeon = rules.manuals.baek
	rules.commission.jobs.hayeon = "검술 시범"
	var a = s.activities
	a.growth.daily.hayeon = a.growth.daily.baek
	a.rules.events.retreat.fallback_actors = ["hayeon"]
	a.joint.rules.aid.thanks.hayeon = "보내 준 약 덕에 일찍 검을 잡았소. 고맙소."
	s.story.words.hayeon = data.words
	s.story.words.rules.guidance = s.story.words.rules.growth.duplicate(true)
	for id in data.stories:
		var spec: Dictionary = data.stories[id]
		if s.story.special.valid(spec):
			s.story.special.specs[id] = spec
	s.defense.rules.roles.hayeon = s.defense.rules.roles.baek
	s.defense.endings.merge(endings())

func comparison(s) -> String:
	if not s.world.major.records.has("tournament"):
		var first: String = s.world.major.selected.get(1,"")
		if first in ["plum","forge"] and ["baek","hayeon"].all(func(id):return s.people[id].history.any(func(e):return e.id==first and e.ok)):
			return "equal"
		return ""
	var order := ["탈락","입상","우승"]
	var a: int = order.find(s.activities.tournament.get("result",""))
	var b: int = order.find(s.people.hayeon.get("contest",{}).get("result",""))
	if a<0 or b<0:
		return ""
	return "equal" if a==b else ("ahead" if b>a else "behind")

func can_train(s,p: Dictionary,reserved: Array) -> bool:
	return p.id not in reserved and not s.activities.busy(p,s.day) and s.activities.best_sword(p)!=""

# One evening, after existing joint commitments. Neither a choice nor a blocked day grants growth.
func evening(s,reserved: Array) -> void:
	var a = s.activities
	var h: Dictionary = s.people.hayeon
	if not can_train(s,h,reserved) or s.day==a.contest_day:
		return
	var row: Dictionary = s.story.episodes.get("rival",{})
	var branch: String = row.get("choice","")
	var teacher := branch==""
	var partner := ""
	var title := "독자 수련"
	var spec: Dictionary = data.practice
	if teacher:
		var j: Dictionary = s.people.jang
		var ranks: Array = a.rules.paths.martial.ranks
		if h.attempted.has("guidance") or "jang" in reserved or a.busy(j,s.day) or ranks.find(j.rank)<=ranks.find(h.rank):
			return
		if not s.story.chain.is_empty() and s.story.chain.get("result","")=="":
			return
		if j.injured and not a.plan(j,"heal",s.day).is_empty():
			return
		spec = data.lessons
		if not a._roll(spec.chance):
			return
		h.attempted.guidance = true
		partner = "jang"
		title = "장무진의 자세 지도"
	elif row.has("results"):
		return
	elif branch=="together":
		if not can_train(s,s.people.baek,reserved):
			return
		partner = "baek"
		title = "백운과의 공동 수련"
	var id := "guidance" if teacher else branch
	var key := "hayeon-%s-%d"%[id,s.day]
	var chance := int(spec.success)
	if teacher and s.people.jang.injured:
		chance -= int(a.rules.old_wound_penalty)
	var ok: bool = a._roll(chance)
	var result := "성공" if ok else "실패"
	var e := {"id":id,"title":title,"actor":"hayeon","partner":partner,"key":key,"start":s.day,"end":s.day,"ok":ok,"result":result}
	var members := ["hayeon"]
	if partner!="":
		members.append(partner)
	for person in members:
		reserved.append(person)
		s.people[person].history.append(e)
	var message := "하연 · "+title+" · "+result
	if partner!="" and not s.journal.entries.has(partner):
		message = "하연이 선배에게 자세를 배웠다." if teacher else "하연이 다른 검객과 함께 수련했다."
		message += " · "+result
	if not s.journal.entries.has("hayeon"):
		message = "한 검객의 수련 · "+result
	a.shared(s,key,result,message,members)
	if teacher:
		s.story.notify("hayeon",key,"guidance",{},key)
	else:
		row.results = [{"day":s.day,"activity":id,"success":ok,"key":key}]
		row.outcome = result
	a._growth(s,h,spec.growth,e,key,not ok)

func ending(p: Dictionary,report: Dictionary) -> String:
	if not p.alive:
		return "blade_open"
	var result := ""
	for e in p.history:
		if e.id=="tournament":
			result = e.result
		if e.id=="together" and e.ok and report.roster.baek.alive:
			return "sword_friend"
	if p.level>=report.ranks.find("일류") and (result in ["우승","입상"] or p.history.any(func(e):return e.id=="alone" and e.ok)):
		return "rising_blade"
	if p.level<=report.ranks.find("이류") and result=="탈락" and p.history.any(func(e):return e.id in ["together","alone"] and not e.ok):
		return "family_shadow"
	return "blade_open"
