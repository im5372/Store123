extends SceneTree
const Shop = preload("res://scripts/shop_state.gd")
var checks := 0
var failures := 0

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func play(seed_value: int,strategy: String) -> void:
	var s := Shop.new()
	s.new_run(seed_value,null,15)
	var gifts := {}
	var document := "# "+strategy+" · "+str(seed_value)+"\n"
	for day in range(1,16):
		s.open_shop()
		while not s.current.is_empty():
			if s.story.special.waiting(s):
				s.story.special.answer(s,s.visit.options.back().id)
			if strategy=="균형" or (strategy=="집중" and s.current.id=="baek"):
				for item in s.needs():
					if s.inventory.get(item,0)==0 and s.supplier_quantity(item)>0:
						s.buy(item)
					if s.inventory.get(item,0)>0 and s.trade("gift",item)=="":
						gifts[s.current.id]=true
						break
			s.finish_visit()
		s.next_day()
	s.start_defense()
	check(s.journal.chapters.size()==15,"all chapters")
	for day in range(1,16):
		var chapter: String = "\n\n".join(s.journal.chapters[day].map(func(r):return r.text))
		document+="\n## 제%d일\n\n%s\n"%[day,chapter]
		for line in s.story.spoken:
			if line.day==day and line.text.length()>12:
				check(not line.text in chapter,"verbatim "+line.text)
		for token in ["공급상인에게서","새로 장착","창고 확장","점주 ·","채집 성공","치료 실패","약초 호미 활용","독자 수련 ·","무공 지도 취소","기본 검술 수련 ·","{subject}","{name}"]:
			check(token not in chapter,"raw "+token)
		if strategy=="최소" and not "입어 쉬고" in chapter:
			check("산약초 두 개" not in chapter and "이번 산행은 별 소득" not in chapter,"no routine harvest")
		if s.world.major.selected[1]!="tournament":
			check("무림대회" not in chapter,"no unselected tournament")
		if day<7:
			check(s.world.major.records[s.world.major.selected[2]].title not in chapter,"secret")
		if day<15:
			check(not s.journal.chapters[day].any(func(row):return row.type=="ending"),"future")
	if strategy=="집중":
		check(gifts.keys()==["baek"],"focused")
	elif strategy=="균형":
		check(gifts.size()>=3,"balanced")
	else:
		check(gifts.is_empty(),"minimal")
	if "--print" in OS.get_cmdline_user_args():
		print(document)

func selection() -> void:
	var s := Shop.new()
	s.new_run(8,null,15)
	for item in s.supplier_stock:
		if s.buy(item):
			check(s.sell_to_supplier(item),"supplier resale")
			break
	check(s.supplier_trades.size()==2 and Shop.Chronicle.page(s,1).is_empty(),"ledger only")
	var w := Shop.Chronicle.new()
	w.day = 1
	w.commerce(s,[{"given":"iron_sword","action":"gift"},{"given":"cotton_armor","action":"swap","taken":"hemostatic_powder"}],"baek")
	w.paragraphs(s)
	check(w.rows.size()==1 and "선물하고 면갑 한 벌을 내어 주는 대신 지혈산 한 개를 받았다" in w.rows[0].text,"one scene, two actions")
	check(not w.meaningful({"source":"소식","text":"도법 수련 · 성공"},{}),"routine")
	check(w.meaningful({"source":"소식","text":"도법 수련 · 실패 · 중상"},{}),"injury preserved")

func _initialize() -> void:
	selection()
	for seed_value in [8,3,2]:
		for strategy in ["집중","균형","최소"]:
			play(seed_value,strategy)
	print("Diary checks: %d, failures: %d"%[checks,failures])
	quit(int(failures>0))
