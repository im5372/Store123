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
	writer.paragraphs(s)
	return writer.rows

static func seal(s) -> void:
	if not s.journal.chapters.has(s.day):
		s.journal.chapters[s.day] = page(s,s.day)
		if s.journal.chapters[s.day].is_empty() and s.opened:
			s.journal.chapters[s.day].append({"id":"close","day":s.day,"occurred":s.day,"actor":"","type":"close","source":"직접","text":words.quiet[s.day%words.quiet.size()]})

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
		if g.item in ["iron_sword","steel_sword","clear_sword"]:
			rows.back().topic = "sword"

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
		if kind in ["old_request","request","upgrade","powder","wound","manual","patient","known_manual"]:
			var acted: bool = s.people[id].visits.any(func(v): return v.day==day and not v.trades.is_empty())
			if not acted and s.story.spoken.any(func(p): return p.actor==id and p.day<day and p.id.get_slice(".",1)==kind and p.get("items",{})==note.get("items",{})):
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
		if head=="무림대회 불참":
			for reason in part.split(", "):
				if words.absence.has(reason):
					body+=" "+words.absence[reason]
		elif part in ["경상","부상","중상"]:
			body+=" "+particle(part,"을를")+" 입어 쉬고 있다고 한다. "+words.firstPerson[day%2]
		elif "×" in part:
			body+=" 이번에 구한 것은 "+part.replace(" ×"," ")+"개라고 한다."
		elif part.ends_with(" 복용"):
			body+=" "+particle(part.trim_suffix(" 복용"),"을를")+" 복용했다고 한다."
		elif part.ends_with(" 활용"):
			continue
		elif part.ends_with("."):
			body+=" "+part
	return body.replace("치료에 성공했다.","치료를 무사히 마쳤다.").replace("회복에는 실패했다.","상처는 낫지 않았다.").replace("감별에 실패했다.","끝내 가려내지 못했다.")

# Raw lines stay in the journal. Only the composed paragraphs are sealed.
# A visit starts a new scene. Reports received before it stay before it.
func paragraphs(s) -> void:
	var scenes := []
	var active := {}
	for row in rows:
		if row.actor=="" or row.type in ["rumor","delivery","notice"]:
			active.erase(row.actor)
			scenes.append([row])
			continue
		if row.type=="visit" or not active.has(row.actor):
			active[row.actor] = []
			scenes.append(active[row.actor])
		active[row.actor].append(row)
	rows = []
	var themes := {}
	for scene in scenes:
		var start: Dictionary = scene.front()
		if scene.size()==1 and start.type=="visit" and not start.first:
			continue
		var paragraph := narrate(s,scene)
		rows.append(paragraph)
		for row in scene:
			if row.get("topic","")!="":
				themes.get_or_add(row.topic,{})[row.actor] = paragraph
	reflect(s,themes)

func narrate(s,scene: Array) -> Dictionary:
	var first: Dictionary = scene.front().duplicate()
	var actor: String = first.actor
	var sentences: Array[String] = []
	var previous := ""
	var previous_item := ""
	var refs := []
	for row in scene:
		var sentence: String = row.text
		if row.type=="visit" and not row.first and scene.size()>1:
			if scene[1].type=="talk":
				sentence = particle(s.profiles[actor].name,"은는")
			elif scene[1].type in ["gift","sale","swap","news"]:
				sentence = ""
		if row.type=="talk" and previous=="visit" and not first.get("first",true):
			sentence = sentences.pop_back()+" "+sentence
		if row.type in ["sale","gift","swap"]:
			if previous=="gift" and sentences.back().ends_with("선물했다.") and row.type=="swap":
				var prior: String = sentences.pop_back().trim_suffix("선물했다.")
				sentence = prior+"선물하고 "+goods(s,row.item,row.qty)+" 내어 주는 대신 "+goods(s,row.taken,row.qty)+" 받았다."
			elif previous=="gift" and sentences.back().ends_with("선물했다.") and row.type=="gift":
				sentence = sentences.pop_back().trim_suffix("선물했다.")+"선물하고 "+goods(s,row.item,row.qty)+" 더 건넸다."
			elif previous=="choice" and row.type=="gift":
				sentence = "그러고는 "+goods(s,row.item,row.qty)+" 선물했다."
		if previous=="gift" and row.get("same_gift","")==previous_item and not previous_item.is_empty():
			sentence = "그걸 챙겨 산에 다녀왔다는 기별도 받았다."
		if previous=="news" and row.type=="news" and "어느덧" in sentence and sentences.back().begins_with(particle(s.profiles[actor].name,"이가")+" "):
			sentence = sentence.trim_prefix(particle(s.profiles[actor].name,"이가")+" ")
		if not sentence.is_empty() and sentence not in sentences:
			sentences.append(sentence)
		if row!=scene.front():
			var ref: Dictionary = row.duplicate()
			ref.erase("text")
			refs.append(ref)
		previous = row.type
		previous_item = row.get("item","")
	if not refs.is_empty():
		first.refs = refs
	first.text = " ".join(sentences)
	return first

func reflect(s,themes: Dictionary) -> void:
	var contest: Dictionary = s.world.major.records.get("tournament",{})
	if not contest.get("public",false) or day>=contest.day:
		return
	var entrants: Dictionary = themes.get("entrant",{})
	if entrants.is_empty():
		return
	if themes.has("doctor"):
		add("outlook","reflection",words.outlook.shared)
	else:
		for id in entrants:
			if themes.get("sword",{}).has(id):
				entrants[id].text+=" "+words.outlook.sword
				break

# A public use needs a traceable source. Possession alone is insufficient.
func evidence(s,known: Dictionary) -> Dictionary:
	var links := {}
	for id in known:
		for e in s.people[id].get("item_effects",[]):
			if e.get("finished")!=day or not e.get("public_use",{}).has("sequence"):
				continue
			if e.activity not in words.linked or not words.origin.has(e.method):
				continue
			var group: Dictionary = links.get_or_add(id,{}).get_or_add(e.activity,{})
			group[e.item] = e
	return links

func meaningful(line: Dictionary,links: Dictionary) -> bool:
	if line.source not in ["소식","결과"]:
		return true
	var text: String = line.text
	if text.begins_with("만물상에서 마련한") or "요청 해결" in text:
		return false
	for mark in words.turns:
		if mark in text:
			return true
	for prefix in words.routine:
		if text.begins_with(prefix):
			return links.has(words.routine[prefix])
	return true

func link_support(s,links: Dictionary) -> void:
	for id in links:
		var subject := particle(s.profiles[id].name,"이가")
		for activity in links[id]:
			var uses: Dictionary = links[id][activity]
			var sources := {}
			var names := []
			var receipts := []
			for e in uses.values():
				sources.get_or_add(e.method,[]).append(e.public_use.name)
				receipts.append(e.get("receipt",""))
			for method in sources:
				var items: Array = sources[method]
				var list: String = items.back()
				if items.size()>1:
					list = particle(", ".join(items.slice(0,-1)),"과와")+" "+list
				names.append(words.origin[method]+list)
			var tools: String = names.back()
			if names.size()>1:
				tools = particle(", ".join(names.slice(0,-1)),"과와")+" "+tools
			var obj := particle(tools,"을를")
			for row in rows:
				if row.actor!=id or row.type!="news":
					continue
				var text: String = row.text
				if activity=="tournament" and row.get("event")=="tournament" and ("무림대회에서" in row.text or "비무대에서" in row.text) and s.world.major.records.get("tournament",{}).get("actual")==day:
					text = subject+" "+obj+" 들고 "+text.trim_prefix(subject+" ")
				elif activity=="harvest" and ("산행" in text or "산에서" in text):
					if "산약초" in text and not "입어" in text and not "백년영초" in text:
						text = subject+" "+obj+" 챙겨 산에 다녀왔다고 한다."
						var use: Dictionary = uses.values().front()
						if uses.size()==1 and use.method=="gift" and use.delivered==day:
							row.same_gift = use.item
					else:
						text = subject+" "+obj+" 챙겨 산에 올랐다고 한다. "+text.trim_prefix(subject+" ").trim_prefix(s.profiles[id].name+"의 ")
				elif activity=="heal" and ("오래 앓던 상처" in text or "오래된 상처 치료" in text):
					text = subject+" "+obj+(" 쓰고 묵은 상처를 털고 일어섰다고 한다." if "오래 앓던" in text else " 썼지만 묵은 상처는 좀처럼 낫지 않았다고 한다.")
				elif activity=="escort" and "첫 호위" in text:
					text = subject+" "+obj+" 챙겨 나선 "+text.trim_prefix(subject+" ")
				elif activity=="study" and "치료법" in text:
					text = subject+" "+obj+" 살피며 "+text.trim_prefix(subject+" ")
				else:
					continue
				row.text = text
				row.receipts = receipts
				break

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
	for e in s.world.major.records.values():
		var last_morning: bool = e.id=="invasion" and s.config.invasion_day==15 and e.day==day
		if (last_morning or (e.actual==day and e.id!="invasion")) and e.public and e.get("revealed",0)<=day:
			var intro: String = words.mornings.get(e.id,particle(e.title,"이가")+" 시작됐다.")
			add("event/"+e.id,"major",(intro+" "+e.get("summary","")).strip_edges(),"","현장")
	services(s)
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
	var links := evidence(s,known)
	for line in lines:
		var id: String = line.owner
		if not meaningful(line,links.get(id,{})):
			continue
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
				var opening: String = "{subject} 다시 가게를 찾았다."

				if text=="첫 만남":
					opening = words.intro.get(id,"오늘 처음 {name}의 얼굴을 익혔다.")
				add(key,"visit",opening.format({"name":who,"subject":subject}),id)
				rows.back().first = text=="첫 만남"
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
				if line.event=="infirmary":
					rows.back().topic = "doctor"
				elif "무림대회" in talk and ("검" in talk or line.event in ["heir","challenge"]):
					rows.back().topic = "entrant"
			"판매","선물","교환":
				if not seen.has("trade/"+id):
					seen["trade/"+id] = true
					for visit in s.people[id].visits:
						if visit.day==day:
							commerce(s,visit.trades,id)
			"소식","결과":
				var prose := report_text(subject,text)
				if prose.is_empty():
					continue
				if "제" in text and "항전 전까지 남은 기간이 부족해" in text:
					prose = "항전까지 남은 날이 짧아 두 사람이 수련을 끝마치지 못했다고 한다."
				elif text.begins_with("매화 아래"):
					prose = ("백운과 하연이 " if known.has("baek") and known.has("hayeon") else subject+" 다른 검객과 ")+text
				elif text.begins_with("무공 지도 약속") and known.has("jang") and known.has("baek"):
					prose = "장무진이 백운에게 검법을 가르칠 채비를 마쳤다고 한다." if "준비 완료" in text else "장무진이 백운에게 검법을 가르쳐 주기로 했다."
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
	link_support(s,links)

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
		if e.target!="" and e.cancelled==day:
			add("special/"+str(e.id),"cancel","초청한 손님이 오지 못하게 됐다. "+e.reason)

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
