extends RefCounted
## Runtime state lives in story.episodes. Candidate checks never roll or spend.
var specs := {}
const LINES := {"rival":["ahead","equal","behind"],"challenge":["own","none","supported"],"direction":["우승","입상","탈락","불참","taught","started"],
	"lesson":["ready","book","blocked","active","성공","실패"],"supplies":["text"],"line":["text"],"follow":["text"],"care":["ready","short","성공","실패"]}

func _init() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/visit_stories.json"))
	if data is Dictionary:
		for id in data:
			if valid(data[id]):
				specs[id] = data[id]

func valid(d) -> bool:
	if not d is Dictionary or not LINES.has(d.get("scene")) or not d.get("lines") is Dictionary:
		return false
	for field in ["actor","major","title"]:
		if not d.get(field) is String:
			return false
	for line in LINES[d.scene]:
		if not d.lines.get(line) is String:
			return false
	if not d.get("window") is Array or d.window.size()!=2 or not d.window.all(func(n):return typeof(n) in [TYPE_INT,TYPE_FLOAT] and int(n)==n):
		return false
	if d.scene=="rival" and d.actor!="hayeon":
		return false
	if d.scene=="lesson" and d.actor!="jang" or d.scene in ["care","supplies"] and d.actor!="hwa":
		return false
	if d.scene in ["challenge","direction"] and d.actor!="baek":
		return false
	var req = d.get("requires",{})
	if not req is Dictionary or d.window[0]>d.window[1]:
		return false
	if d.scene=="lesson" and (not req.has("previous") or req.get("choice")!="teacher"):
		return false
	if d.scene=="follow" and (not req.has("previous") or not req.has("activity")):
		return false
	if req.has("choice") and not req.has("previous"):
		return false
	if req.has("method") and (not req.has("received") or req.method not in ["gift","sale","swap","delivery"]):
		return false
	if req.has("activity") and req.activity not in ["daily","independent"]:
		return false
	for k in req:
		if k=="successful_followup" and req[k] is bool:
			continue
		if k=="favor" and typeof(req[k]) in [TYPE_INT,TYPE_FLOAT]:
			continue
		if k not in ["previous","choice","activity","rank","collaboration","weapon","item","used","consumed","chain","received","method"] or not req[k] is String:
			return false
	for k in d:
		if k not in ["actor","major","title","scene","window","lines","reserve","defer","requires","choices"]:
			return false
	for flag in ["reserve","defer"]:
		if d.has(flag) and not d[flag] is bool:
			return false
	var options = d.get("choices",[])
	if not options is Array or options.size() not in [0,2,3]:
		return false
	var ids := []
	for option in options:
		if not option is Dictionary or option.has("effect") or option.get("id") in ids:
			return false
		for field in ["id","text","reply","next"]:
			if not option.get(field) is String:
				return false
		if option.size()!=4 or option.id=="":
			return false
		ids.append(option.id)
	return true

func eligible(s,id: String) -> bool:
	var d: Dictionary = specs[id]
	var major: Dictionary = s.world.major.records.get(d.major,{})
	if not s.world.major.can_prepare(s,major) or major.status=="취소" or not s.people.has(d.actor):
		return false
	var delta: int = s.day-major.day
	if delta<d.window[0] or delta>d.window[1] or s.invasion_reached():
		return false
	if delta>0 and (major.status!="완료" or major.actual<=0):
		return false
	var p: Dictionary = s.people[d.actor]
	var record: Dictionary = s.story.episodes.get(id,{})
	if d.scene=="challenge" and record.get("status")=="완료" and record.day<s.day:
		var now: String = s.activities.best_sword(p)
		if record.get("weapon","")!=now and now!="":
			record = {}
	if s.activities.busy(p,s.day) or record.get("status","보류")!="보류" or record.get("day",0)>=s.day:
		return false
	var req: Dictionary = d.get("requires",{})
	var prior: Dictionary = s.story.episodes.get(req.get("previous",""),{})
	if req.has("previous") and (prior.get("status")!="완료" or prior.get("next")!=id):
		return false
	if req.has("choice") and prior.get("choice")!=req.choice:
		return false
	if req.get("successful_followup",false) and not prior.get("results",[]).any(func(e):return e.day<s.day and e.success):
		return false
	if p.favor<req.get("favor",0) or req.get("rank",p.rank)!=p.rank:
		return false
	if req.has("collaboration"):
		if not p.visits.any(func(v):return v.day<s.day) or not s.journal.entries.has("hwa") or not p.history.any(func(e):return e.id==req.collaboration and e.get("ok",false) and e.end<s.day):
			return false
	if req.has("weapon") and s.economy.equipment(p).get("weapon")!=req.weapon:
		return false
	if req.has("item") and p.stock.get(req.item,0)<1:
		return false
	if req.has("received"):
		var received: bool = p.visits.any(func(v):return v.trades.any(func(t):return t.given==req.received and req.get("method",t.action)==t.action))
		if not received and req.get("method","delivery")=="delivery":
			received = s.delivery.orders.any(func(o):return o.target==p.id and o.get("received",false) and o.items.has(req.received))
		if not received:
			return false
	for mode in ["used","consumed"]:
		if req.has(mode) and not p.item_effects.any(func(e):return e.item==req[mode] and e.has("public_use") and (mode=="used" or e.consumed)):
			return false
	if req.has("chain") and s.story.chain.get("result")!=req.chain:
		return false
	if req.has("activity") and prior.get("activity")!=req.activity:
		return false
	match d.scene:
		"rival":
			return s.swordsman!=null and s.swordsman.comparison(s)!="" and s.journal.entries.has("baek")
		"supplies":
			return medicine(s)!=""
		"direction":
			return major.result in ["우승","입상","탈락","불참"] and major.result==s.activities.tournament.get("result")
		"care":
			return not patient(s,major.actual).is_empty()
		"lesson":
			return not s.story.chain.get("state","") in ["취소","기한 초과","항전 시점 미완료"]
	return true

func related(cause: Dictionary,day: int) -> bool:
	return cause.get("day",0)>=day and cause.get("activity") in ["escort","tournament"]

func patient(s,day: int) -> Dictionary:
	for i in range(s.people.hwa.history.size()-1,-1,-1):
		var e: Dictionary = s.people.hwa.history[i]
		if e.id=="care" and not s.story.delivered.has("hwa"+e.get("key","")) and related(e.get("cause",{}),day) and e.get("result") in ["성공","실패"] and not e.get("used",{}).is_empty():
			return {"line":e.result,"event":e.key}
	for id in ["baek","jang"]:
		var p: Dictionary = s.people[id]
		if p.injury!="" and p.alive and p.activity.is_empty() and related(p.get("injury_source",{}),day):
			return {"line":"ready" if not s.activities.joint._patient_plan(s,p).is_empty() else "short","event":id}
	return {}

# Prioritize one ordinary practice in a free slot, after joint activities.
func practice_first(s,p: Dictionary) -> bool:
	for row in s.story.episodes.values():
		if row.actor==p.id and row.get("choice")=="basics" and row.day==s.day and not row.has("activity"):
			return true
	return false

func medicine(s) -> String:
	for item in s.activities.joint.rules.points:
		if s.people.hwa.stock.get(item,0)>0 and not s.story.care.supplied.get(item,[]).is_empty():
			return s.catalog[item].name
	return ""

# Promote an existing result message, keeping its original voice, gratitude and chain link.
func pending(s,include_today := false) -> Dictionary:
	var study := {}
	for e in s.people.hwa.history:
		if e.id not in ["care","old_care","study"] or e.get("used",{}).is_empty():
			continue
		if e.get("end",s.day)>s.day or (e.get("end",s.day)==s.day and not include_today):
			continue
		var research: bool = e.id=="study"
		var key: String = "%d-study"%e.start if research else e.get("key","")
		if key=="" or e.get("letter",false) or s.story.delivered.has("hwa"+key):
			continue
		if research:
			if e.has("ok") and not s.story.episodes.has("research"):
				study = {"key":key,"event":e}
		elif e.get("result") in ["성공","실패"] and s.story.episodes.get("healer",{}).get("event")!=key:
			return {"key":key,"event":e}
	return study

func feature(s,result: Dictionary,text: String) -> void:
	var e: Dictionary = result.event
	var id: String = "treatment:"+result.key
	var title := "오래된 상처" if e.id=="old_care" else "진료를 마치고"
	var major := ""
	var variant: String = e.result
	if e.id=="study":
		id = "research"
		title = "의서와 약탕기"
		variant = "성공" if e.ok else "실패"
	elif e.id=="care" and eligible(s,"healer") and related(e.get("cause",{}),s.activities.contest_day):
		id = "healer"
		title = specs.healer.title
		major = "tournament"
	s.story.episodes[id] = {"id":id,"actor":"hwa","day":s.day,"status":"완료","title":title,
		"text":text,"inline":true,"major":major,"event":result.key,"variant":variant}
	s.visit.scene = id
	s.visit.options = []

func reserve(s,target: int) -> void:
	for id in specs:
		var d: Dictionary = specs[id]
		if s.queue.size()>=target or not d.get("reserve",false) or not eligible(s,id):
			continue
		var p: Dictionary = s.people[d.actor]
		if d.actor not in s.queue and p.available<=s.day and not p.visits.is_empty() and p.visits.back().day<s.day:
			s.queue.append(d.actor)

func fill_vacancy(s,target: int) -> void:
	# Only confirmed treatment results may shorten a revisit interval.
	var h: Dictionary = s.people.hwa
	if s.queue.size()>=target or "hwa" in s.queue or h.visits.is_empty() or h.visits.back().day>=s.day or s.activities.busy(h,s.day):
		return
	var result := pending(s)
	if not result.is_empty() and result.event.id!="study" and h.available>=s.config.invasion_day:
		s.queue.append("hwa")

func log_line(s,actor: String,id: String,text: String) -> void:
	if s.journal.entries.has(actor):
		s.journal._log(s.journal.entries[actor],s.day,"이야기",text,id)

func begin(s) -> void:
	if s.current.id=="hwa":
		var result := pending(s)
		if result.get("event",{}).get("id")=="study" and eligible(s,"healer"):
			result = {}
		if not result.is_empty() and s.story.inbox.hwa.any(func(n):return n.key==result.key):
			s.visit.feature = result
			return
	for id in specs:
		var d: Dictionary = specs[id]
		if d.actor!=s.current.id or not eligible(s,id):
			continue
		var p: Dictionary = s.current
		var key := "text"
		var values := {"rank":p.rank}
		var options: Array = d.get("choices",[]).duplicate(true)
		var major: Dictionary = s.world.major.records[d.major]
		var chain: Dictionary = s.story.chain
		var link := ""
		match d.scene:
			"rival":
				key = s.swordsman.comparison(s)
				link = major.id
			"supplies":
				values.item = medicine(s)
			"challenge":
				var weapon: String = s.activities.best_sword(p)
				key = "none" if weapon=="" else "own"
				if weapon!="":
					values.weapon = s.catalog[weapon].name
					if p.item_effects.any(func(e):return e.item==weapon and e.activity=="acquisition" and e.effect=="무기 장착" and e.method!="" and e.has("finished")):
						key = "supported"
			"direction":
				key = major.result
				if not chain.is_empty() and key!="불참":
					key = "taught" if chain.result=="성공" else "started"
				if key not in ["우승","입상","탈락"]:
					options.clear()
				elif not s.journal.entries.has("jang") or not s.people.jang.alive or s.day+s.activities.joint.rules.mentor.duration>s.config.invasion_day:
					options = options.filter(func(o):return o.id!="teacher")
				if options.size()==1:
					options.clear()
			"lesson":
				var joint = s.activities.joint
				var block: Dictionary = joint.mentor_block(s)
				if not chain.is_empty():
					key = chain.result if chain.result in ["성공","실패"] else "active"
					if chain.get("needs_book",false):
						key = "book"
					elif key=="active" and not block.is_empty():
						key = "blocked"
						values.reason = block.reason
				elif not block.is_empty() or joint._mentor_plan(s).is_empty() or s.day+joint.rules.mentor.duration>s.config.invasion_day:
					key = "blocked"
					values.reason = block.get("reason","수련할 시간이 부족해")
				else:
					s.story.promise(s)
					chain = s.story.chain
					chain.advice = d.requires.previous
					key = "book" if chain.needs_book else "ready"
				link = chain.get("id","")
			"care":
				var care := patient(s,major.actual)
				key = care.line
				link = care.event
			"follow":
				values.activity = s.story.episodes[d.requires.previous].activity_name
		var text: String = d.lines[key].format(values)
		if d.scene=="direction":
			var contest: Dictionary = s.activities.tournament
			if key in ["taught","started"]:
				text = "무림대회에서 %s했습니다. "%major.result+text
			if key=="불참":
				text += " ("+contest.reason+")"
			elif key in ["우승","입상","탈락"]:
				var sword: String = contest.weapon
				if s.catalog.has(sword) and p.item_effects.any(func(e):return e.activity=="tournament" and e.item==sword and e.method!="" and e.has("finished")):
					text = "만물상에서 마련한 %s으로 겨뤘습니다. "%s.catalog[sword].name+text
		var row := {"id":id,"title":d.title,"major":d.major,"actor":p.id,"day":s.day,"text":text,
			"status":"완료" if options.is_empty() else "응답 대기","event":link,"variant":key}
		if d.scene=="challenge":
			row.weapon = s.activities.best_sword(p)
		s.story.episodes[id] = row
		s.visit.scene = id
		s.visit.options = options
		s.visit.defer = d.get("defer",false)
		s.visit.deadline = mini(major.day+int(d.window[1]),s.config.invasion_day-1)
		log_line(s,p.id,id,text)
		return

func waiting(s) -> bool:
	return not s.visit.get("options",[]).is_empty()

func answer(s,choice: String) -> bool:
	if not waiting(s) or s.current.is_empty():
		return false
	var row: Dictionary = s.story.episodes[s.visit.scene]
	if row.status!="응답 대기":
		return false
	if choice=="" and s.visit.defer:
		var deadline: int = s.visit.deadline
		row.status = "보류" if s.day<deadline else "미응답"
		row.reply = "다음 기회에 다시 여쭙겠습니다." if row.status=="보류" else "오늘은 이만 돌아가겠습니다."
	else:
		var found: Array = s.visit.options.filter(func(o):return o.id==choice)
		if found.is_empty():
			return false
		var o: Dictionary = found.front()
		row.merge({"choice":choice,"next":o.next,"reply":o.reply,"answer":o.text})
		row.status = "완료"
		log_line(s,row.actor,row.id,"점주 · "+o.text)
	log_line(s,row.actor,row.id,row.reply)
	s.visit.options = []
	s.world.major.hear_visit(s)
	return true

func close(s) -> void:
	# No more business days. A signed report is not a visit or a second treatment.
	if s.day==int(s.config.invasion_day)-(0 if s.config.invasion_day==15 else 1) and s.journal.entries.has("hwa") and s.people.hwa.alive:
		var result := pending(s,true)
		while not result.is_empty() and result.event.id!="study":
			var e: Dictionary = result.event
			var wound := "오래된 상처" if e.id=="old_care" else "부상"
			var message := "화진의 서신 · 제%d일 %s 치료를 마쳤어요. "%[e.end,wound]
			message += "환자가 기운을 되찾았답니다." if e.result=="성공" else "아쉽게도 그때는 차도가 없었어요."
			s.activities.reports.append(message)
			log_line(s,"hwa",result.key,message)
			e.letter = true
			result = pending(s,true)
	for id in specs:
		var d: Dictionary = specs[id]
		var major: Dictionary = s.world.major.records.get(d.major,{})
		if major.is_empty():
			continue
		var row: Dictionary = s.story.episodes.get(id,{})
		if row.get("status")=="미응답":
			continue
		if row.get("status")=="완료":
			var next: Dictionary = specs.get(row.get("next",""),{})
			if next.get("scene")=="lesson" and s.story.chain.get("advice")==id:
				row.event = s.story.chain.id
				row.outcome = s.story.chain.result
			if d.scene=="lesson" and row.event!="" and row.event==s.story.chain.get("id"):
				row.outcome = s.story.chain.result
			var mode: String = next.get("requires",{}).get("activity","")
			if mode!="" and not row.has("activity"):
				for t in s.people[row.actor].training:
					if t.day>=row.day and (t.event=="daily" if mode=="daily" else t.event in ["daily","escort","retreat"]):
						row.activity = mode
						row.activity_name = t.activity if t.event=="daily" else s.activities.rules.events[t.event].title
						row.activity_day = t.day
						break
			continue
		if s.day>=mini(major.day+int(d.window[1]),s.config.invasion_day-1):
			var expired: Dictionary = s.story.episodes.get_or_add(id,{"actor":d.actor,"day":s.day})
			expired.status = "미응답" if expired.has("text") else "미발생"
