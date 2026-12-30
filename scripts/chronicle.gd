extends RefCounted
## Compose only from public evidence. Sealed pages never consult the live cast.
static var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/chronicle.json"))
var rows := []
var seen := {}
var day: int

static func page(s,d: int) -> Array:
	if d<1 or d>s.day:
		return []
	if s.journal.chapters.has(d):
		return s.journal.chapters[d]
	var writer = new()
	writer.day = d
	writer.compose(s)
	return writer.rows

static func seal(s) -> void:
	if not s.journal.chapters.has(s.day):
		s.journal.chapters[s.day] = page(s,s.day)

static func unread(s,d: int) -> bool:
	var lines := page(s,d)
	return not lines.is_empty() and s.journal.read_pages.get(d)!=hash(lines)

static func particle(value: String,pair: String) -> String:
	var code := value.unicode_at(value.length()-1)-44032
	return value+pair[0 if code>=0 and code%28!=0 else 1]

func add(key: String,kind: String,text: String,actor := "",source := "직접",event_day := 0) -> void:
	if text.is_empty() or seen.has(key):
		return
	seen[key] = true
	rows.append({"id":key,"day":day,"occurred":event_day if event_day else day,
		"type":kind,"actor":actor,"source":source,"text":text})

func commerce(s,orders: Array,actor := "") -> void:
	var groups := {}
	for t in orders:
		if t.get("day",day)!=day:
			continue
		var item: String = t.get("given",t.get("item",""))
		var key: String = actor+"/"+t.action+"/"+item+"/"+t.get("taken","")
		var g: Dictionary = groups.get_or_add(key,{"item":item,"qty":0,"amount":0,"taken":t.get("taken",""),"action":t.action})
		g.qty+=t.get("quantity",1)
		g.amount+=t.get("total",t.get("price",0))
	for key in groups:
		var g: Dictionary = groups[key]
		var values := {"goods":"%s %d개를"%[s.catalog[g.item].name,g.qty],"amount":g.amount}
		if actor!="":
			values.name = s.profiles[actor].name
		if g.taken!="":
			values.taken = "%s %d개를"%[s.catalog[g.taken].name,g.qty]
		add(key,g.action,words[g.action].format(values),actor)
		rows.back().merge(g)

func report_text(subject: String,text: String) -> String:
	if " → " in text and "습니다." in text:
		return words.growth.format({"subject":subject,"rank":text.get_slice(" → ",1)})
	var head := text.get_slice(" · ",0)
	if words.news.has(text) and head!=text:
		return words.news[text]
	if head=="무공 지도 약속":
		return "무공을 가르치기로 약속했다는 소식이 들렸다."
	var body: String = words.news.get(head,head)
	if body.ends_with(" 성공"):
		body = particle(body.trim_suffix(" 성공"),"을를")+" 무사히 마쳤다."
	elif body.ends_with(" 실패"):
		body = body.trim_suffix(" 실패")+"에 어려움을 겪었다."
	if body!=head or text.begins_with("부상에서"):
		return subject+" "+body+(" ("+text.substr(head.length()+3)+")" if text!=head else "")
	if text.ends_with("다.") and not text.contains(" · "):
		return text
	return subject+" 전해 온 소식이다. “"+text.replace(" · ",", ")+"”"

# Services remain open after the last visitor. Preserve the sealed text and order.
static func postscript(s) -> void:
	if not s.journal.chapters.has(s.day):
		return
	var writer = new()
	writer.day = s.day
	writer.rows = s.journal.chapters[s.day]
	for row in writer.rows:
		writer.seen[row.id] = true
	writer.services(s)

func compose(s) -> void:
	for plan in s.notebook.on_day(day):
		add("plan/"+str(plan.id),"plan","수첩에 적어 둔 일 — "+s.notebook.describe(s,plan))
	for plan in s.notebook.plans:
		if plan.done and plan.completed_day==day:
			add("done/"+plan.id,"plan","오늘 마친 일 — "+s.notebook.describe(s,plan))
	for e in s.world.major.records.values():
		if e.actual==day and e.public and e.get("revealed",0)<=day and e.id!="invasion":
			add("event/"+e.id,"major",particle(e.title,"이가")+" 시작됐다. "+e.get("summary",""),"","현장")
	services(s)
	commerce(s,s.supplier_trades)
	var known := {}
	for id in s.journal.entries:
		if s.journal.entries[id].lines.any(func(l):return l.source=="방문" and l.day<=day):
			known[id] = true
	var lines := []
	for id in s.journal.entries:
		for line in s.journal.entries[id].lines:
			if line.day==day:
				var copy: Dictionary = line.duplicate()
				copy.owner = id
				lines.append(copy)
	lines.sort_custom(func(a,b):return a.sequence<b.sequence)
	# A special scene can be logged before the introduction shown in the shop.
	for i in lines.size():
		if lines[i].source=="방문" and lines[i].text=="첫 만남":
			for j in range(i+1,lines.size()):
				if lines[j].owner!=lines[i].owner:
					break
				if lines[j].source=="대화":
					lines.insert(i+1,lines.pop_at(j))
					break
	var visited := {}
	for line in lines:
		var id: String = line.owner
		var who: String = s.profiles[id].name
		var subject := particle(who,"이가")
		var text: String = line.text
		var key := "line/"+str(line.sequence)
		if line.source in ["소식","결과"]:
			for other in s.profiles:
				if not known.has(other):
					text = text.replace(s.profiles[other].name,"그 사람")
		if "무림대회" in text and not s.world.major.records.has("tournament"):
			continue
		match line.source:
			"방문":
				visited[id] = true
				add(key,"visit",words["first" if text=="첫 만남" else "return"].format({"name":who,"subject":subject}),id)
			"대화","이야기","풍문":
				if seen.has(id+"/said/"+text):
					continue
				seen[id+"/said/"+text] = true
				var answer := text.begins_with("점주 · ")
				var talk: String = words.answer.format({"text":text.trim_prefix("점주 · ")}) if answer else "“"+text+"”"
				if not visited.has(id) and not answer:
					talk = words.speech.format({"subject":subject,"text":text})
				var major: Dictionary = s.world.major.records.get(line.event,{})
				var happened: int = major.get("actual",0)
				add(key,"choice" if answer else "talk",talk,id,line.source,happened if not answer and happened<=day else day)
				rows.back().event = line.event
			"판매","선물","교환":
				if not seen.has("trade/"+id):
					seen["trade/"+id] = true
					for visit in s.people[id].visits:
						if visit.day==day:
							commerce(s,visit.trades,id)
			"소식","결과":
				var prose := report_text(subject,text)
				if text.begins_with("매화 아래"):
					prose = ("백운과 하연이 " if known.has("baek") and known.has("hayeon") else subject+" 다른 검객과 ")+text
				elif text.begins_with("무공 지도 약속") and known.has("jang") and known.has("baek"):
					prose = "장무진이 백운에게 검법을 가르쳐 주기로 했다."
				elif line.event in ["forge","alliance","bandits"] and text.ends_with("다."):
					prose = subject+" "+text
				var notice: String = "news/"+prose
				if not seen.has(notice):
					add(notice,"news",prose,id,"전언")
					rows.back().event = line.event
			"진행 중","종료","취소":
				add("notice/"+text,"notice",words.notices.get(text,text),"","공고")
	for line in s.journal.announcements:
		if line.day==day and line.source!="현장 소식":
			add("notice/"+line.text,"notice",words.notices.get(line.text,line.text),line.get("actor",""),line.source)
	for id in known:
		var uses := {}
		for e in s.people[id].get("item_effects",[]):
			if not e.has("public_use") or not e.public_use.has("sequence"):
				continue
			if e.finished<day:
				uses[e.public_use.id] = true
			if e.finished!=day or (e.activity=="daily" and uses.has(e.public_use.id)):
				continue
			var info: Dictionary = e.public_use
			var subject := particle(s.profiles[id].name,"이가")
			var origin: String = words.origin.get(e.method,"")
			var detail: String = info.text.get_slice("다. ",0)
			if detail!=info.text:
				detail+="다."
			var text: String = subject+" "+origin+particle(info.name,"을를")+" 썼다고 한다. "+detail
			if info.kind in ["equip","replace"]:
				text = subject+" "+origin+particle(info.name,"을를")+(" 새로 장착했다." if info.kind=="equip" else " 꺼내 쓰던 장비와 바꿨다.")
			elif e.activity=="daily":
				text = subject+" "+origin+particle(info.name,"을를")+" "+detail
			elif e.activity=="appraise" and e.item=="mountain_herb" and rows.any(func(row):return "산약초의 쓰임" in row.text):
				continue
			if e.activity=="tournament":
				if s.world.major.records.get("tournament",{}).get("actual")!=day:
					continue
				text = words.tournament.format({"subject":subject,"origin":origin,"item":particle(info.name,"을를")})
				for row in rows:
					if row.type=="news" and row.actor==id and row.get("event")=="tournament" and "무림대회" in row.text:
						row.text = text+" "+row.text.trim_prefix(subject+" ")
						row.merge({"item":e.item,"action":e.method,"receipt":e.receipt})
						text = ""
						break
				if text.is_empty():
					continue
			var evidence: String = info.id+"/"+str(e.key)
			if not seen.has(evidence):
				add(evidence,"discovery",text,id,"활용 확인",e.day)
				rows.back().merge({"item":e.item,"action":e.method,"event":e.key,"receipt":e.get("receipt","")})

func services(s) -> void:
	for r in s.guild.records:
		if r.day==day and not seen.has(r.id):
			var values := {"title":r.title,"text":r.get("text","")}
			if r.kind=="person":
				values.name = s.profiles[r.target].name
				values.text = r.report.text.replace("\n",", ").replace(" · "," ").replace("  "," ")
			add(r.id,"rumor",words.get(r.kind,words.world).format(values),r.target if r.kind=="person" else "","개방")
			rows.back().amount = r.cost
	for o in s.delivery.orders:
		for step in o.steps:
			if step.day!=day:
				continue
			var text: String = "%s에게 보낸 짐에 대해 표국에서 전갈이 왔다. “%s”"%[o.name,step.text]
			if step.title=="표행 출발":
				text = words.send.format({"name":o.name,"items":o.summary})
			elif step.title=="전달 완료":
				text = words.arrival.format(o)
			var ref: String = str(o.id)+step.title
			if not seen.has(ref):
				add(ref,"delivery",text,o.target,"천하표국")
				rows.back().order = o.id
				if step.title=="표행 출발":
					rows.back().amount = o.fee
	for e in s.specials.records:
		if e.cancelled==day:
			add("special/"+str(e.id),"cancel",e.title+" 일정이 취소됐다. "+e.reason)
		elif e.executed and e.day==day:
			add("special/"+str(e.id),"special",e.title+" 행사를 열었다. "+e.result)

static func finale(s,report: Dictionary) -> void:
	seal(s)
	var book: Dictionary = s.journal.chapters
	var last: Array = book[s.day]
	if not last.any(func(row):return row.type=="ending"):
		for id in [""]+report.roster.keys():
			if id!="" and not s.journal.entries.has(id):
				continue
			var key: String = report.ending if id=="" else report.roster[id].ending
			var ending: Dictionary = s.defense.endings[key]
			var title: String = "마교 침공" if id=="" else s.profiles[id].name
			last.append({"id":"ending/"+key,"day":s.day,"occurred":s.day,"type":"ending","actor":id,"source":"결말","text":title+" — "+ending.title+"\n"+ending.text})
	report.chapters = book.duplicate(true)
