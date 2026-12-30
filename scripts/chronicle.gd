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
	writer.paragraphs()
	return writer.rows

static func seal(s) -> void:
	if not s.journal.chapters.has(s.day):
		s.journal.chapters[s.day] = page(s,s.day)
		if s.journal.chapters[s.day].is_empty() and s.opened:
			s.journal.chapters[s.day].append({"id":"close","day":s.day,"occurred":s.day,"actor":"","type":"close","source":"직접","text":"오늘은 이만 가게 문을 닫고 붓을 놓는다."})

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
		var values := {"goods":goods(s,g.item,g.qty),"amount":g.amount}
		if actor!="":
			values.name = s.profiles[actor].name
			values.subject = particle(values.name,"이가")
		if g.taken!="":
			values.taken = goods(s,g.taken,g.qty)
		add(key,g.action,words[g.action].format(values),actor)
		rows.back().merge(g)
		if g.amount>=words.large:
			rows.back().text+=" "+str(g.amount)+"냥을 "+("치렀다." if g.action=="buy" else "받았다.")

func goods(s,id: String,count: int) -> String:
	var item: Dictionary = s.catalog[id]
	var number: String = ["","한","두","세","네"][count] if count<=4 else str(count)
	var unit: String = words.counters.get(item.category,"개")
	return item.name+" "+number+" "+particle(unit,"을를")

func speech(s,line: Dictionary) -> String:
	var id: String = line.owner
	if line.source=="이야기":
		var episode: Dictionary = s.story.episodes.get(line.event,{})
		if episode.get("day")!=day or episode.get("actor")!=id:
			return ""
		if line.text.begins_with("점주 · "):
			return words.advice.get(episode.get("choice",""),"나는 내 생각을 들려주었다.")
		if line.event=="direction" and episode.get("variant")=="불참":
			return "비무대에 오르지 못한 아쉬움을 뒤로하고 다음 기회를 준비하겠다고 했다."
		if line.event=="challenge" and episode.get("weapon","")!="":
			return "무림대회에서 제 실력을 시험해 보고 싶다고 했다."
		if episode.get("reply")==line.text:
			return ""
		if line.event=="lesson" and "지금은 어렵" in line.text:
			return "백운과의 수련은 "+line.text.get_slice("수련은 ",1).get_slice("지금은",0)+"당장은 어렵다고 했다."
		return words.scenes.get(line.event,"")
	for note in s.story.spoken:
		if note.day!=day or note.actor!=id or note.text!=line.text:
			continue
		var kind: String = note.id.get_slice(".",1)
		if seen.has("trade/"+id) and note.purpose in ["물품 요청","사건 준비"]:
			return ""
		if words.speech.has(kind):
			return words.speech[kind]
		if kind in ["request","powder","wound","manual","known_old","old_care","patient"]:
			var items: Array = []
			for item in note.get("items",{}):
				if s.catalog.has(item):
					items.append(s.catalog[item].name)
			if items.size()==1:
				var key: String = note.items.keys()[0]
				return words.requests.get(id,{}).get(key,particle(items.front(),"을를")+" 구할 수 있느냐고 물었다.")
			if not items.is_empty():
				if note.items.has("iron_sword"):
					return "손에 맞는 검을 찾고 있었다."
				if note.items.has("saber"):
					return "쓸 만한 도를 구하러 왔다고 했다."
				return ", ".join(items)+" 가운데 하나라도 구할 수 있을지 물었다."
		return ""
	if seen.has("trade/"+id):
		return ""
	if "바꿀 수" in line.text:
		return "직접 캔 약재를 산행에 쓸 물건과 바꾸고 싶다고 했다."
	for item in s.catalog.values():
		if item.name in line.text and ("필요" in line.text or "구할" in line.text or "찾" in line.text):
			return particle(item.name,"을를")+" 찾고 있었다."
	return ""

func report_text(subject: String,text: String) -> String:
	if " → " in text and "습니다." in text:
		return words.growth.format({"subject":subject,"rank":text.get_slice(" → ",1)})
	if "요청 해결" in text:
		return subject+" 필요한 물건을 스스로 마련했다고 한다." if "스스로" in text else ""
	if text in words.news and " · " in text:
		return words.news[text]
	var parts := text.split(" · ")
	var head: String = parts[0]
	if head=="깊은 산속으로 성공" and parts.size()>1 and " ×" in parts[1]:
		var n := int(parts[1].get_slice(" ×",1))
		var amount: String = ["","한","두","세","네"][n] if n>0 and n<5 else str(n)
		var loot: String = parts[1].get_slice(" ×",0)+" "+amount+" 개를"
		parts.remove_at(1)
		head = words.harvest[day%2].format({"subject":subject,"loot":loot})
	if head.begins_with("철검이 부러졌다"):
		var detail := " 지금은 "+particle(parts[1],"을를")+" 쓰고 있다고 한다." if parts.size()>1 else ""
		return subject+" 쓰던 철검이 부러졌다고 한다."+detail
	if head=="오래된 상처에서 회복했다.":
		return subject+" 오래 앓던 상처를 털고 일어섰다고 한다. 반가운 소식이다."
	if head=="무공 지도 약속":
		return "검법을 가르칠 채비가 끝났다고 한다." if "준비 완료" in text else "검법을 가르치기로 약속했다는 소식을 들었다."
	if parts.size()==2 and parts[1] in ["성공","실패"] and head.ends_with("."):
		return head if parts[1]=="성공" else head+" 다만 이번에는 뜻한 만큼 진전이 없었다고 한다."
	if head=="하연" and parts.size()>=3:
		head = parts[1]+" "+parts[2]
		parts = PackedStringArray([head])
	var body: String = words.news.get(head,head)
	if head=="깊은 산속으로 실패":
		body = subject.left(-1)+"의 이번 산행은 별 소득이 없었다고 한다."
		head = body
	if body.ends_with(" 성공"):
		body = particle(body.trim_suffix(" 성공"),"을를")+" 무사히 마쳤다고 한다."
	elif body.ends_with(" 실패"):
		body = body.trim_suffix(" 실패")+"에 어려움을 겪었다고 한다."
	if body!=head or text.begins_with("부상에서"):
		body = subject+" "+body
	elif not body.ends_with("."):
		body = subject+" "+body+" 소식을 전했다."
	for part in parts.slice(1):
		if part in ["경상","부상","중상"]:
			body+=" "+particle(part,"을를")+" 입어 쉬고 있다고 한다. "+words.firstPerson[day%2]
		elif "×" in part:
			body+=" 이번에 구한 것은 "+part.replace(" ×"," ")+"개라고 한다."
		elif part.ends_with(" 복용"):
			body+=" "+particle(part.trim_suffix(" 복용"),"을를")+" 복용했다고 한다."
		elif part.ends_with(" 활용"):
			continue
		elif part.ends_with("."):
			body+=" "+part
		elif head=="무림대회 불참":
			body+=" "+part+" 때문이라고 한다."
	return body.replace("치료에 성공했다.","치료를 무사히 마쳤다.").replace("회복에는 실패했다.","상처는 낫지 않았다.").replace("감별에 실패했다.","끝내 가려내지 못했다.")

# Raw lines stay in the journal. Only the composed paragraphs are sealed.
func paragraphs() -> void:
	var groups := {}
	var result := []
	for row in rows:
		if row.type in ["rumor","delivery","notice"]:
			groups.erase(row.actor)
		if row.type=="visit":
			groups.erase(row.actor)
		if row.actor=="" or row.type in ["rumor","delivery","notice"]:
			result.append(row)
			continue
		if not groups.has(row.actor):
			groups[row.actor] = row
			result.append(row)
			continue
		var first: Dictionary = groups[row.actor]
		var sentence: String = row.text
		if row.type=="gift" and first.text.ends_with("했다.") and "나는 " in first.text:
			sentence = "그리고 "+sentence.trim_prefix("나는 ")
		if row.type=="news" and "어느덧 " in sentence and "반열에 올랐다" in sentence:
			sentence = sentence.get_slice("어느덧 ",1)
			sentence = "어느덧 "+sentence
		if sentence in first.text:
			sentence = ""
		first.text+=" "+sentence
		var ref: Dictionary = row.duplicate()
		ref.erase("text")
		first.get_or_add("refs",[]).append(ref)
	rows = result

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
	var drills := {}
	var practice := {}
	var returns := 0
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
				var opening: String = words["return"][(day+returns)%words["return"].size()]
				returns+=1
				if text=="첫 만남":
					opening = words.intro.get(id,"오늘 처음 {name}의 얼굴을 익혔다.")
				add(key,"visit",opening.format({"name":who,"subject":subject}),id)
			"대화","이야기","풍문":
				var talk := speech(s,line)
				if talk.is_empty() or seen.has(id+"/said/"+talk):
					continue
				seen[id+"/said/"+talk] = true
				var answer := text.begins_with("점주 · ")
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
				if text.begins_with("만물상에서 마련한"):
					practice[id] = subject+" "+text.replace("만물상에서 마련한","내 가게에서 구한")
					continue
				var prose := report_text(subject,text)
				if prose.is_empty():
					continue
				if "제" in text and "항전 전까지 남은 기간이 부족해" in text:
					prose = "항전까지 남은 날이 짧아 두 사람이 수련을 끝마치지 못했다고 한다."
				elif text.begins_with("매화 아래"):
					prose = ("백운과 하연이 " if known.has("baek") and known.has("hayeon") else subject+" 다른 검객과 ")+text
				elif text.begins_with("무공 지도 약속") and known.has("jang") and known.has("baek") and "준비 완료" not in text:
					prose = "장무진이 백운에게 검법을 가르쳐 주기로 했다."
				elif line.event in ["forge","alliance","bandits"] and text.ends_with("."):
					prose = subject+" "+text
					if " 부상 정도는 " in text:
						var wound := text.get_slice(" 부상 정도는 ",1).trim_suffix(".")
						prose = subject+" "+text.get_slice(" 부상 정도는 ",0)+" 그 길에 "+particle(wound,"을를")+" 입었다고 한다."
				prose = prose.replace("장무진과 백운의 무공 지도가 취소됐다.","장무진과 백운은 함께 수련하려던 계획을 접었다고 한다.").replace("장무진과 백운의 무공 지도가 연기됐다.","장무진과 백운이 함께 수련할 날을 미뤘다고 한다.")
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
			var text := ""
			var same_day: bool = e.delivered==day and seen.has("trade/"+id) and e.method!="delivery"
			if info.kind in ["equip","replace"]:
				var gear := particle(info.name,"을를")
				text = subject+" "+("" if same_day else origin)+gear+(" 새로 장착했다." if info.kind=="equip" else " 새로 갖춰 쓰던 장비를 대신했다.")
			elif info.kind=="progress":
				if rows.any(func(row):return row.actor==id and "반열에 올랐" in row.text):
					continue
				text = subject+" "+particle(info.name,"을를")+" 구하면서 의술에도 진전이 있었다고 한다."
			elif e.activity=="appraise" and e.item=="mountain_herb" and rows.any(func(row):return "산약초의 쓰임" in row.text):
				continue
			elif e.activity=="stall" and rows.any(func(row):return row.actor==id and "장터에" in row.text):
				continue
			elif (e.activity=="daily" or words.use.has(e.activity)) and e.effect!="부상 방지":
				var group: Dictionary = drills.get_or_add(id,{}).get_or_add(e.activity,{})
				group[info.name] = origin if not same_day else ""
				continue
			else:
				text = subject+" "+origin+particle(info.name,"을를")+" 썼다고 한다. "+detail
			if e.activity=="tournament":
				if s.world.major.records.get("tournament",{}).get("actual")!=day:
					continue
				text = words.tournament.format({"subject":subject,"origin":origin,"item":particle(info.name,"을를")})
				for row in rows:
					if row.type=="news" and row.actor==id and row.get("event")=="tournament" and "무림대회" in row.text:
						var outcome: String = row.text.trim_prefix(subject+" ")
						row.text = text+" "+outcome
						if outcome in ["무림대회에서 입상했다.","무림대회에서 우승했다."]:
							row.text = text.trim_suffix("나섰다고 한다.")+outcome.replace("무림대회에서 ","나서 ").trim_suffix("했다.")+"했다고 한다."
						row.merge({"item":e.item,"action":e.method,"receipt":e.receipt})
						text = ""
						break
				if text.is_empty():
					continue
			var evidence: String = info.id+"/"+str(e.key)
			if not seen.has(evidence):
				add(evidence,"discovery",text,id,"활용 확인",e.day)
				rows.back().merge({"item":e.item,"action":e.method,"event":e.key,"receipt":e.get("receipt","")})

	if rows.is_empty() and drills.is_empty():
		for id in practice:
			add("practice/"+id,"news",practice[id],id,"전언")
	for id in drills:
		for activity in drills[id]:
			var group: Dictionary = drills[id][activity]
			var names := []
			var sources := {}
			for item in group:
				sources.get_or_add(group[item],[]).append(item)
			for origin in sources:
				names.append(origin+", ".join(sources[origin]))
			var used: String = names.back()
			if names.size()>1:
				used = particle(", ".join(names.slice(0,-1)),"과와")+" "+used
			var phrase: String = words.use.get(activity,words.training.get(s.people[id].path,"써서 솜씨를 익혔다고 한다."))
			var actor := particle(s.profiles[id].name,"은는")
			var fact: String = actor+" "+particle(used,"을를")+" "+phrase
			if activity=="heal":
				for row in rows:
					if row.actor!=id or row.type!="news":
						continue
					if "오래 앓던 상처" in row.text or "오래된 상처 치료" in row.text:
						var recovered: bool = "오래 앓던 상처" in row.text
						row.text = actor+" "+particle(used,"을를")+(" 쓰고 묵은 상처를 털고 일어섰다고 한다. 반가운 소식이다." if recovered else " 썼지만 묵은 상처가 좀처럼 낫지 않는다고 한다.")
						fact = ""
						break
			if activity=="harvest":
				for row in rows:
					if row.actor==id and row.type=="news" and "산행" in row.text and "소득" in row.text:
						row.text = actor+" "+particle(used,"을를")+" 썼지만 이번 산행에서는 별 소득이 없었다고 한다."+row.text.get_slice("소득이 없었다고 한다.",1)
						fact = ""
						break
			if activity=="daily" and group.size()==1:
				for row in rows:
					if row.actor==id and row.type=="discovery" and row.get("item","") in s.catalog and s.catalog[row.item].name in group and "장착했다" in row.text:
						row.text = row.text.trim_suffix("장착했다.")+"장착하고 수련에 나섰다고 한다."
						fact = ""
						break
			add(activity+"/"+id,"discovery",fact,id,"활용 확인")

func services(s) -> void:
	for r in s.guild.records:
		if r.day==day and not seen.has(r.id):
			var values := {"title":r.title,"text":r.get("text","").get_slice("\n",0)}
			if r.kind=="person":
				values.name = s.profiles[r.target].name
				values.text = "다친 곳은 없다고 한다." if r.report.status=="부상 없음" else "몸 상태에 관해 들은 바는 다음과 같다. "+r.report.status+"."
				if r.report.need!="":
					values.text+=" 찾는 물건은 "+r.report.need+"."
			add(r.id,"rumor",words.get(r.kind,words.world).format(values),r.target if r.kind=="person" else "","개방")
			rows.back().amount = r.cost
	for o in s.delivery.orders:
		for step in o.steps:
			if step.day!=day:
				continue
			var text: String = "%s에게 보낸 짐 소식을 표국에서 들었다. "%o.name
			if step.title=="창고 회수":
				text+="돌아온 물건을 창고에 다시 들였다."
			elif step.title=="미도착":
				text+="침공 전까지 짐이 닿지 못했다."
			else:
				text+=step.text.replace(" · ",", ")+" 소식이었다."
			if step.title=="표행 출발":
				text = words.send.format({"name":o.name,"items":particle(o.summary,"을를")})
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
			add("special/"+str(e.id),"cancel",e.title.get_slice("] ",1).replace(" · "," ")+" 일정은 취소됐다. "+e.reason)
		elif e.executed and e.day==day:
			add("special/"+str(e.id),"special",e.title.get_slice("] ",1).replace(" · "," ")+" 행사를 열었다. "+e.result.replace(" · ",", "))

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
			last.append({"id":"ending/"+key,"day":s.day,"occurred":s.day,"type":"ending","actor":id,"source":"결말","text":words.closing.format(ending) if id=="" else title+" — "+ending.title+"\n"+ending.text,"ending":key})
	report.chapters = book.duplicate(true)
