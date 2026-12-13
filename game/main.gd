extends "res://band.gd"
var repo=preload("res://repository.gd").new()
var job
var slot=0
var debt=0.
var timer=0.
var monitor=0
var notice=''
var last_tick=Time.get_ticks_msec()
var testing=OS.is_debug_build() and OS.get_cmdline_user_args().has("qa")
var files=[]
var settings=ConfigFile.new()
var file="user://window.cfg"

func _ready():
	Engine.max_fps=60
	get_tree().auto_accept_quit=false
	if testing:
		repo.root="user://qa-"+str(OS.get_process_id())+"/"
	else:
		settings.load(file)
		monitor=settings.get_value("window","screen",0)
		top=settings.get_value("window","top",false)
	if not testing and not repo.acquire():
		printerr("Startup ",repo.exit_code," ",repo.warning)
		if DisplayServer.get_name()!="headless": OS.alert(repo.warning,"Meme Ghetto AFK Adventures")
		get_tree().quit(repo.exit_code)
		return
	setup()
	profiles()
	print("AFK_READY ",ProjectSettings.get_setting("application/config/version")," profiles=",ProjectSettings.globalize_path(repo.root)," slots=",files.size())
	if testing: demo()

var desk:Window
var canvas:Control
var scroller:ScrollContainer
var panel_buttons=[]
var panel_tick=0.
var geom=Rect2i()
var pref=60
var framed=false
var factor=1.
var pinned=false
var passthrough=false
var search=""
var zone_pick=-1
var editing=false
var marked={}
var detail=false
var bulk=""
var skill_art=[preload("res://art0.png"),preload("res://art1.png"),preload("res://art2.png")]

func setup():
	make_bell()
	var keys=["geom","framed","pref","factor","zoom","pinned","effects","particles","numbers","compact","chime"]
	for k in keys: set(k,settings.get_value("v2",k,get(k)))
	Engine.max_fps=pref
	desk=Window.new()
	desk.title="Meme Ghetto  •  Отряд"
	desk.visible=false
	desk.initial_position=Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	desk.min_size=Vector2i(430,300)
	add_child(desk)
	scroller=ScrollContainer.new()
	desk.add_child(scroller)
	scroller.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas=Control.new()
	canvas.custom_minimum_size=Vector2(1220,650)
	canvas.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroller.add_child(canvas)
	canvas.draw.connect(paint)
	desk.window_input.connect(panel_input)
	desk.close_requested.connect(close_panel)
	get_window().size_changed.connect(resized)
	var space=area()
	var r=settings.get_value("v2","desk",Rect2i(space.position+Vector2i(max(0,(space.size.x-1220)/2),40),Vector2i(1220,741)))
	desk.size=r.size.min(space.size-Vector2i(20,65))
	desk.position=r.position.clamp(space.position+Vector2i(6,33),space.end-desk.size-Vector2i(6,8))
func area():
	monitor=clampi(monitor,0,DisplayServer.get_screen_count()-1)
	return DisplayServer.screen_get_usable_rect(monitor)
func remember():
	if testing or not desk: return
	if s and get_window().mode==Window.MODE_WINDOWED:
		geom=Rect2i(get_window().position,get_window().size)
	settings.set_value("v2","desk",Rect2i(desk.position,desk.size))
	for k in ["geom","framed","pref","factor","zoom","pinned","effects","particles","numbers","compact","chime"]: settings.set_value("v2",k,get(k))
	settings.set_value("window","top",top)
	settings.set_value("window","screen",monitor)
	settings.save(file)
func resized():
	var w=get_window().size
	if w.x<1 or w.y<1: return
	var k=min(1.,w.x/1220.,w.y/432.) if not s else min(1.6,max(1.,w.y/260.),w.x/480.)
	scale=Vector2.ONE*k
	width=roundi(w.x/k)
	height=roundi(w.y/k)
	band=height
	buttons.clear()
func pass_update():
	var win=get_window()
	var m=DisplayServer.mouse_get_position()-win.position
	var ignore=passthrough and not s.is_empty() and not (m.x>win.size.x-410*scale.x and m.y>win.size.y-59*scale.y)
	if win.mouse_passthrough!=ignore: win.mouse_passthrough=ignore
func layout():
	if DisplayServer.get_name()=="headless": return
	var space=area()
	var win=get_window()
	var margin=Vector2i(9,34) if framed and s else Vector2i.ZERO
	win.borderless=not framed or not s
	win.min_size=Vector2i(480,150)
	win.max_size=space.size-margin*2
	var dim=Vector2i(1220,432) if not s else geom.size if geom.has_area() else Vector2i(Vector2(space.size)*Vector2(.7,.22))
	win.size=dim.clamp(win.min_size,win.max_size)
	var pos=space.position+(space.size-win.size)/2
	if s:
		if geom.has_area(): pos=geom.position
		if pinned or not geom.has_area(): pos.y=space.end.y-win.size.y-margin.y
	win.position=pos.clamp(space.position+margin,space.end-win.size-margin)
	win.always_on_top=top and not testing
	resized()
func close_panel():
	if tab=="Отчёт": report_close("")
	else: show_tab("")
func present():
	panel_buttons=[]
	dragging=-1
	editing=false
	confirmation=""
	marked.clear()
	bulk=""
	if not s or tab=="":
		if desk.visible: remember()
		desk.hide()
		return
	if tab=="Карта" and zone_pick<0: zone_pick=s.zone
	if tab in ["Склад","Кузница"]:
		s.seen_count=s.counts.gear
		if s.filter in [2,6]: s.filter=0
	desk.content_scale_factor=factor
	desk.show()
	canvas.queue_redraw()
func paint():
	if not s or not tab: return
	surface=canvas
	var base=buttons
	buttons=[]
	box(0,0,canvas.size.x,canvas.size.y,INK)
	box(0,0,canvas.size.x,50,Color("201e23"))
	box(0,49,canvas.size.x,2,GOLD)
	label("AFK   /   "+tab,20,33,20,GOLD,264)
	for i in toolbar.size():
		var x=292+i*105
		btn(toolbar[i],x,6,101,38,show_tab.bind(toolbar[i]),tab==toolbar[i],PALE,14)
	btn("×",1161,6,44,38,close_panel,false,RED,22)
	if tab in ["Склад","Кузница"]: inventory(s.heroes[selected])
	elif tab=="Карта": world()
	elif tab in ["Таланты","Умения"]:
		portraits()
		if tab=="Умения": skill_ui(s.heroes[selected])
		else: talent_ui(s.heroes[selected])
	else:
		panel_content()
		if tab=="Группа": btn("Таверна   /   Нанять героя",540,448,300,42,show_tab.bind("Таверна"),true,GOLD)
		if tab=="Настройки": preferences()
	panel_buttons=buttons
	buttons=base
	surface=self
func click(list,p):
	for i in range(list.size()-1,-1,-1):
		if list[i][0].has_point(p):
			var fn=list[i][1]
			list.clear()
			fn.call()
			return true
	return false
func panel_input(e):
	if tab=="Умения" and e is InputEventMouseButton and e.button_index==1 and not e.pressed:
		var p=canvas.get_local_mouse_position()
		if dragging>=0 and Rect2(40,167,696,81).has_point(p):
			chosen=dragging
			var lvl=s.heroes[selected].lvl
			place_skill(int((p.x-40)/116),2+int(lvl>=5)+int(lvl>=10)+int(lvl>=20)+int(lvl>=30))
		dragging=-1
	if tab in ["Склад","Кузница"] and e is InputEventMouseButton and e.button_index==1:
		if e.pressed:
			dragging=hovered_uid
			if e.double_click and dragging in s.items:
				wear(dragging)
				dragging=-1
				return
		else:
			if dragging in s.items and slot_hover==s.items[dragging].slot: wear(dragging)
			dragging=-1
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE: close_panel()
		elif editing:
			if e.keycode==KEY_BACKSPACE: search=search.left(-1)
			elif e.keycode==KEY_ENTER: editing=false
			elif e.unicode>=32 and search.length()<25: search+=char(e.unicode)
			page=0
	if e is InputEventMouseButton and e.pressed:
		var p=canvas.get_local_mouse_position()
		if e.button_index==MOUSE_BUTTON_LEFT:
			editing=false
			click(panel_buttons,p)
			canvas.queue_redraw()
		elif tab in ["Склад","Кузница"] and p.y>=400:
			if e.button_index in [4,5]: page=max(0,page+(1 if e.button_index==5 else -1))
func _input(e):
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		if s: close_panel()
		elif tab=="Выбор героя": profiles()
	if e is InputEventMouseButton and e.pressed and e.button_index==1:
		var win=get_window()
		var p=e.position
		if s and win.borderless:
			var ix=int(p.x>win.size.x-6)-int(p.x<6)
			var iy=int(p.y>win.size.y-6)-int(p.y<6)
			if ix or iy:
				win.start_resize([0,1,2,3,0,4,5,6,7][4+iy*3+ix])
				return
		if not click(buttons,get_local_mouse_position()) and not pinned: win.start_drag()
func preferences():
	btn("Звон легендарной добычи   •   "+("да" if chime else "нет"),26,481,398,41,option.bind(12),chime)
	for i in 4:
		btn(["Компактный","Стандартный","Широкий","На всю ширину"][i],26+265*i,228,251,42,option.bind(i))
	for i in 8:
		var txt=["Рамка","У нижнего края","Клики сквозь мир","Масштаб UI  %d%%"%roundi(factor*100),"Камера  %d%%"%roundi(zoom*100),"Добыча  "+["вся","ценная","выкл."][effects],"Эффекты","Числа"][i]
		btn(txt,26+265*(i%4),285+55*int(i/4),251,43,option.bind(i+4),[framed,pinned,passthrough,false,false,false,particles,numbers][i])
func option(i):
	remember()
	var a=area()
	if i<4:
		geom.size=Vector2i(Vector2(a.size)*Vector2([.46,.7,.87,1.][i],[.18,.22,.24,.25][i]))
		geom.position=a.position+Vector2i((a.size.x-geom.size.x)/2,a.size.y-geom.size.y)
	match i:
		4: framed=not framed
		5: pinned=not pinned
		6: passthrough=not passthrough
		7: factor=1. if factor>=1.5 else factor+.25
		8: zoom=.75 if zoom>=1.25 else zoom+.25
		9: effects=(effects+1)%3
		10: particles=not particles
		11: numbers=not numbers
		12: chime=not chime
	desk.content_scale_factor=factor
	layout()
	remember()
func config(i):
	remember()
	match i:
		0: top=not top
		1: geom=Rect2i()
		2: pref=60 if pref==30 else 15 if pref==60 else 30
		3:
			monitor=(monitor+1)%DisplayServer.get_screen_count()
			geom=Rect2i()
	layout()
	remember()

func profiles():
	backlog=[]
	buckets={}
	pending=false
	desk.hide()
	zone_pick=-1
	search=""
	passthrough=false
	feed.clear()
	drops.clear()
	error=''
	notice=''
	debt=0.
	timer=0.
	s={}
	tab="Профили"
	filters=[-2,-1,-1,-1,0]
	files=[]
	for i in 5: files.append(repo.read_slot(i,false))
	layout()

func load_slot(i):
	slot=i
	error=''
	if not files[i]:
		if repo.generations(i):
			error=repo.warning
			return
		tab="Выбор героя"
		return
	job=preload("res://offline.gd").new()
	var state=repo.read_slot(i)
	if not state:
		job=null
		error=repo.warning
		return
	notice=repo.warning
	job.begin(state,int(Time.get_unix_time_from_system()))
	tab="Возвращение"

func start(i):
	model.create(i,randi_range(1,2147483000))
	s=model.s
	s.filter=0
	s.profile=slot
	s.title="Отряд "+str(slot+1)
	selected=i
	enter_world()
	save()
	show_tab("")

var measures={}
func measure(z,money,xp):
	if not measures.has(z): measures[z]=[0,0,0]
	measures[z][1]+=money
	measures[z][2]+=xp
func enter_world():
	measures={}
	if not model.measured.is_connected(measure): model.measured.connect(measure)
	if not "filter" in s: s.filter=0
	if not model.prize.is_connected(collect): model.prize.connect(collect)
	if not "seen" in s: s.seen=s.serial-1 if not s.report else maxi(0,s.serial-1-int(s.report.gear))
	layout()

func save():
	if not s or job: return
	if repo.write(slot,s,int(Time.get_unix_time_from_system())):
		frozen=false
		error=""
	else:
		frozen=true
		error="Сбой записи. Фарм остановлен. Нажмите здесь для повтора."

func show_tab(t):
	tab=t if tab!=t else ""
	chosen=-1
	cache_key=[]
	page=0
	present()

func toggle_pause():
	super()
	save()

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		remember()
		save()
		if not frozen: get_tree().quit()

func _process(delta):
	var now=Time.get_ticks_msec()
	var elapsed=(now-last_tick)*.001
	last_tick=now
	ui_time+=delta
	pass_update()
	if pinned and s and get_window().mode==Window.MODE_WINDOWED and not Input.is_mouse_button_pressed(1):
		var win=get_window()
		var y=area().end.y-win.size.y-(34 if framed else 0)
		if abs(win.position.y-y)>1: win.position=Vector2i(win.position.x,y)
	if not testing: Engine.max_fps=5 if get_window().mode==Window.MODE_MINIMIZED and not desk.visible else pref
	if desk.visible:
		if pending and tab in ["Склад","Кузница"] and cache_key:
			batch_grid()
			if not pending: canvas.queue_redraw()
		panel_tick+=delta
		if panel_tick>=.05:
			canvas.queue_redraw()
			panel_tick=0.
	if s and not s.paused:
		alpha_tick=fmod(debt+elapsed,.1)*10.
	if job:
		if job.batch():
			model=job.model
			s=model.s
			selected=s.party[0]
			job=null
			enter_world()
			save()
			show_tab("Отчёт" if s.report else "")
	elif s and not frozen:
		if not s.paused:
			debt+=min(elapsed,86400.)
			var n=mini(500,int(debt*10))
			measure(s.zone,0,0)
			measures[s.zone][0]+=n
			model.run(n)
			debt-=n*.1
		timer+=elapsed
		if timer>=30 and debt<.1:
			timer=0
			remember()
			save()
	queue_redraw()

func _draw():
	buttons=[]
	if s: band_view()
	else:
		draw_texture_rect(sky,Rect2(0,0,width,height),false)
		box(0,0,width,height,Color("101328bb"))
	if tab and not s:
		var y=height-band-438 if s else (height-438)/2
		draw_set_transform(Vector2.ZERO)
		box(0,0,1220,432,INK)
		box(0,0,1220,3,GOLD)
		label("MEME GHETTO  /  AFK   v"+ProjectSettings.get_setting("application/config/version"),24,36,16,GOLD,250)
		label(tab,288,36,20)
		if tab=='Отчёт': btn('Закрыть',1081,10,122,36,report_close.bind(''))
		elif s: btn('Закрыть',1081,10,122,36,show_tab.bind(''))
		elif tab=="Выбор героя": btn("Назад",1081,10,122,36,profiles)
		if tab=='Профили': btn('Выход',1081,10,122,36,exit_game)
		panel_content()
		draw_set_transform(Vector2.ZERO)
	if notice and not error: btn(notice+'   •   Закрыть',100,6,width-200,36,clear_notice)
	if error: btn(error,100,6,width-200,36,save,false,RED)

func clear_notice():
	notice=''

func exit_game():
	_notification(NOTIFICATION_WM_CLOSE_REQUEST)

func panel_content():
	match tab:
		"Профили":
			label("Выберите отряд или начните новое путешествие",25,84,20)
			for i in 5:
				var p=files[i]
				var x=22+236*i
				btn("",x,115,226,242,load_slot.bind(i))
				if p:
					sprite(0,p.party[0]*6,x+113,246,112)
					label(p.title,x+6,282,19,GOLD,214,1)
					label("Ур. %d  •  %s"%[p.peak,d.zones[p.zone]],x+6,321,14,DIM,214,1)
				else:
					label("+",x,230,45,MINT,226,1)
					label('Ошибка чтения' if repo.generations(i) else 'Новый отряд',x,286,17,DIM,226,1)
			label("Сохранения локальные   •   Бой и сбор добычи автоматические   •   Окно поверх других включается в настройках",24,403,15,DIM)
		"Выбор героя","Таверна":
			for id in 6:
				var x=21+197*id
				var a=d.heroes[id]
				panel(x,70,188,292)
				sprite(0,id*6+int(ui_time*5)%4,x+94,203,119)
				label(a.name,x+4,233,17,COLORS[id],180,1)
				label(a.job,x,260,15,PALE,188,1)
				label(a.weapon,x+4,284,13,DIM,180,1)
				if not s: btn("Начать",x+12,306,164,42,start.bind(id),true,MINT)
				elif id in s.heroes: label("В отряде",x,333,16,MINT,188,1)
				elif s.peak>=d.levels[s.heroes.size()]:
					btn("Нанять • "+str(int(d.hire[s.heroes.size()])),x+12,306,164,42,recruit.bind(id),false,GOLD)
				else: label("С уровня "+str(int(d.levels[s.heroes.size()])),x,333,15,DIM,188,1)
			label("Выбрать можно любого. Остальные герои присоединятся через таверну на уровнях 10, 25, 40, 60 и 80.",21,401,16,DIM)
		"Возвращение":
			label("Рассчитываем бои и добычу за время отсутствия…",50,176,24)
			bar(50,232,1110,12,job.done/float(max(1,job.total)),MINT)
		"Отчёт":
			var a=s.report
			label("%s   •   %.1f мин   •   предел 24 ч"%[d.zones[a.zone],a.duration/60],28,90,22,GOLD)
			label("Побед %d   /   поражений %d   /   боссов %d    •    Золото +%d    •    Руда +%d    •    Вещи +%d"%[a.wins,a.losses,a.boss,a.gold,a.ore[0]+a.ore[1],a.gear],28,132,17)
			for i in a.xp.size():
				var p=a.xp[i]
				label("%s   •   +%d опыта   •   Ур. %d → %d"%[d.heroes[p[0]].name,p[1],p[2],p[3]],28,173+i*26,16,MINT)
			for i in 5: label(d.rare[i]+"   "+str(a.rarity[i]),820,176+28*i,16,RARE[i])
			for i in 3: btn(["Продолжить фарм","Склад","Группа"][i],24+i*300,366,281,43,report_close.bind(["","Склад","Группа"][i]))
		"Статистика":
			var k=36000./max(1,s.tick)
			label("За всё время • %.1f мин   /   %d побед   /   %d поражений   /   %d боссов"%[s.tick/600.,s.counts.wins,s.counts.deaths,s.counts.boss],27,84,19)
			for i in s.party.size():
				var h=s.heroes[s.party[i]]
				label("%s  •  Ур. %d    /    %d опыта в час    /    %.1f урона в сек.    /    %.1f лечения в сек."%[d.heroes[h.id].name,h.lvl,h.earned*k,h.dmg*k/3600,h.heal*k/3600],30,130+34*i,17,COLORS[h.id])
			label("Убийств в минуту %.1f     •     Предметов в час %.1f"%[s.counts.kills*k/60,s.counts.gear*k],28,360,17)
			label(s.log,28,402,16,RED)
		"Настройки":
			btn("Поверх окон • "+("да" if top else "нет"),26,80,252,45,config.bind(0))
			btn("Сбросить размер",296,80,232,45,config.bind(1))
			btn("Кадры/с • "+str(Engine.max_fps),545,80,204,45,config.bind(2))
			btn("Монитор "+str(monitor+1),768,80,193,45,config.bind(3))
			btn("Сменить отряд",26,161,252,43,switch_out)
			btn('Сохранить и выйти',296,161,232,43,exit_game)
			label(ProjectSettings.globalize_path(repo.root),26,446,15,DIM)
		_: party_ui()

func recruit(id):
	if model.hire(id): save()

func report_close(t):
	if t=="Склад" and s.report:
		s.seen=max(0,s.serial-1-int(s.report.gear))
		s.filter=7
	s.report={}
	save()
	show_tab(t)

func switch_out():
	remember()
	passthrough=false
	save()
	if not frozen: profiles()

func change_zone(z,a):
	drops.clear()
	model.route(z,a)
	save()
	show_tab("")

func party_ui():
	var h=s.heroes[selected]
	for i in s.heroes.size():
		var id=s.heroes.keys()[i]
		btn(d.heroes[id].name,22,66+i*53,186,47,select.bind(id),selected==id,COLORS[id])
	sprite(0,selected*6,373,237,135)
	label(d.heroes[selected].job,224,274,20,GOLD,300,1)
	label("Ур. %d   •   %d / %d"%( [h.lvl,h.xp,d.xp[h.lvl] if h.lvl<100 else 0]),225,310,16,PALE,299,1)
	label("Сила %.1f   •   Броня %.1f"%[h.power,h.armor],224,350,16,MINT,300,1)
	label("Здоровье %d / %d"%[h.hp,h.maximum],224,383,15,PALE,300,1)
	if tab=="Группа":
		for i in 10:
			var x=554+i%2*315
			var y=75+int(i/2)*61
			panel(x,y,297,54)
			if i in h.eq:
				var v=s.items[h.eq[i]]
				icon(icon_id(v),x+29,y+27,43)
				label(v.name+" +"+str(v.plus),x+60,y+34,16,RARE[v.q])
			else: label(d.slots[i],x+24,y+34,15,DIM)
		var first=s.party.find(selected)
		btn(["Передняя","Средняя","Задняя"][h.row],540,378,139,40,party_change.bind("row"))
		btn("Приоритет",689,378,148,40,party_change.bind("focus"),selected==s.focus)
		btn("В резерв" if first>=0 else "Вернуть",850,378,144,40,party_change.bind("reserve"))
		btn("Первым",1007,378,144,40,party_change.bind("front"),first==0)


func select(id):
	confirmation=""
	marked.clear()
	selected=id
	chosen=-1
	page=0

func icon_id(v):
	return 20 if v.staff else v.slot*6+v.owner if v.slot<2 else v.slot+10

func choose(uid):
	if tab=="Умения": dragging=uid
	if tab in ["Склад","Кузница"] and Input.is_key_pressed(KEY_CTRL):
		if marked.has(uid): marked.erase(uid)
		elif not model.worn(uid) and not s.items[uid].locked: marked[uid]=true
		bulk=""
		return
	confirmation=''
	chosen=uid

func wear(uid):
	marked.erase(uid)
	if model.equip(selected,uid):
		cache_key=[]
		chosen=-1
		save()

func demo():
	pass

func party_change(which):
	var h=s.heroes[selected]
	match which:
		"row": h.row=(h.row+1)%3
		"focus":
			if selected in s.party: s.focus=selected if s.focus!=selected else -1
		"front":
			if selected in s.party:
				s.party.erase(selected)
				s.party.push_front(selected)
		"reserve":
			if selected in s.party:
				if s.party.size()==1: return
				s.party.erase(selected)
				if s.focus==selected: s.focus=-1
				if selected==5: s.totems.clear()
			else: s.party.append(selected)
	save()

func skill_ui(h):
	var cap=2+int(h.lvl>=5)+int(h.lvl>=10)+int(h.lvl>=20)+int(h.lvl>=30)
	panel(19,116,739,511)
	panel(771,116,429,511)
	label("Автоматическое применение   /   %d из %d"%[h.slots.size(),cap],40,149,18,GOLD)
	for i in 6:
		var x=40+i*116
		btn("",x,167,100,81,place_skill.bind(i,cap),i<h.slots.size())
		if i<h.slots.size():
			var key=h.id*12+h.slots[i]
			tile(art_for(key),key%24,x+50,207,69)
			label(str(i+1),x+6,186,14,GOLD)
		else: label("+" if i<cap else "Ур. "+str([1,1,5,10,20,30][i]),x,211,17,DIM,100,1)
	label("Книга класса",40,291,19,GOLD)
	for i in 12:
		var key=h.id*12+i
		var a=d.abilities[key]
		var x=38+i%6*117
		var y=308+int(i/6)*137
		btn("",x,y,104,101,choose.bind(i),i in h.slots or i==chosen)
		tile(art_for(key),key%24,x+52,y+50,86)
		if a.level>h.lvl:
			box(x+1,y+1,102,99,Color("090d1cac"))
			label("Ур. "+str(int(a.level)),x,y+57,17,PALE,104,1)
		if i in h.slots:
			box(x,y,22,22,GOLD)
			label(str(1+h.slots.find(i)),x,y+17,15,INK,22,1)
		if i==chosen: surface.draw_rect(Rect2(x-2,y-2,108,105),MINT,false,2)
		label(a.name,x-5,y+120,13,DIM if a.level>h.lvl else PALE,116,1)
	var j=chosen if chosen in range(12) else 0
	var a=d.abilities[h.id*12+j]
	var rank=h.rank.get(j,1)
	var k=a.k*(1+.04*(rank-1))
	label("Базовая атака   •   всегда",794,150,17,MINT)
	label(a.name,794,202,23,GOLD,383)
	surface.draw_multiline_string(font,Vector2(794,237),a.text,HORIZONTAL_ALIGNMENT_LEFT,375,16,5,PALE)
	label("%.1f с   •   расход %d    •   целей %d"%[a.cd,a.cost,a.targets] if a.cd else "Пассивное умение",794,359,16,MINT,386)
	label("Ранг %d   •   опыт %d / %d"%[rank,h.practice.get(j,0),roundi(6000*pow(1.19,rank-1))],794,393,16)
	label("Коэффициент  ×%.2f"%k+("   →   ×%.2f"%(k+a.k*.04) if rank<20 else ""),794,424,16)
	if h.id==5: label("Тотемы   %d / %d"%[s.totems.size(),3+int(h.unique)],793,609,14,DIM)
	if h.lvl>=a.level:
		if j in h.slots:
			btn("Снять",790,455,158,43,skill_change.bind(j,0))
			btn("В начало",957,455,223,43,skill_change.bind(j,1))
		elif h.slots.size()<cap: btn("Взять",790,455,158,43,skill_change.bind(j,2))
		else: label("Нажмите слот для замены",794,485,16,GOLD)
	else: label("Откроется на уровне "+str(int(a.level)),794,480,17,DIM)
	btn("Запомнить набор",789,540,191,41,save_rotation.bind(true))
	if h.has("preset"): btn("Применить",987,540,188,41,save_rotation.bind(false))
func save_rotation(write):
	var h=s.heroes[selected]
	if write: h.preset=h.slots.duplicate()
	else: h.slots=h.preset.duplicate()
	save()
func place_skill(i,cap):
	var h=s.heroes[selected]
	if chosen<0 or d.abilities[selected*12+chosen].level>h.lvl:
		if i<h.slots.size(): choose(h.slots[i])
		return
	if i>=cap: return
	if i<h.slots.size():
		var j=h.slots.find(chosen)
		if j>=0: h.slots[j]=h.slots[i]
		h.slots[i]=chosen
	elif chosen not in h.slots: h.slots.append(chosen)
	save()

func skill_change(j,op):
	var h=s.heroes[selected]
	h.slots.erase(j)
	if op==1: h.slots.push_front(j)
	if op==2: h.slots.append(j)
	if h.id==5 and op==0: s.totems.erase(j)
	save()

func talent_ui(h):
	var free=h.lvl-1-h.tal[0]-h.tal[1]-h.tal[2]
	var paths=[["Дуэлянт","Отравитель","Шесть и семь"],["Мастер арены","Дуалист","Военачальник"],["Комбо-мастер","Кровавый боец","Железный кулак"],["Святая дева","Хранительница","Светлая кара"],["Хранитель щита","Святой рыцарь","Защитник братства"],["Повелитель стихий","Наставник","Проклинатель"]]
	portray_paths(paths,h,free)
func portray_paths(paths,h,free):
	label("Свободно очков   %d"%free,23,145,20,GOLD)
	for i in 3:
		var x=20+397*i
		panel(x,166,382,306,chosen==i)
		label(paths[h.id][i],x,203,19,GOLD,382,1)
		tile(tools,[20,22,21][i],x+191,265,80)
		for j in 3:
			var xx=x+116+75*j
			surface.draw_line(Vector2(x+191,304),Vector2(xx,342),GOLD if h.tal[i]>j else EDGE,3)
			surface.draw_circle(Vector2(xx,342),15,GOLD if h.tal[i]>j else EDGE)
			label(str(j+1),xx-15,347,15,INK,30,1)
		var rate=[4,4,3][i]
		label(["Урон","Здоровье","Скорость атак"][i]+"   +%d%%"%(rate*h.tal[i])+("   →   +%d%%"%(rate*(h.tal[i]+1)) if h.tal[i]<3 else ""),x,388,16,PALE,382,1)
		btn("%d / 3    •    "%h.tal[i]+("Максимум" if h.tal[i]==3 else "Вложить очко" if free>0 else "Нет очков"),x+57,404,268,46,talent.bind(i),free>0 and h.tal[i]<3,MINT)
	for i in 3:
		btn("Записать "+str(i+1),21+i*254,500,130,38,template_tal.bind(i,true))
		if i in h.get("plans",{}): btn("Загрузить",155+i*254,500,113,38,template_tal.bind(i,false))
	btn("Действительно сбросить?" if confirmation=="reset" else "Вернуть очки",830,500,337,38,talent.bind(-1))
	label("Изменения вступят в силу между боями" if h.has("planned") else "Доступны три базовых таланта. Продвинутые и ключевые узлы в разработке.",24,587,16,DIM)
func template_tal(i,write):
	var h=s.heroes[selected]
	if write:
		if not h.has("plans"): h.plans={}
		h.plans[i]=h.tal.duplicate()
	else:
		var v=h.plans[i]
		if v.size()==3 and v.min()>=0 and v.max()<=3 and v[0]+v[1]+v[2]<h.lvl: h.planned=v.duplicate()
	save()
func talent(i):
	var h=s.heroes[selected]
	if i==-1:
		if confirmation!="reset":
			confirmation="reset"
			return
		confirmation=""
		h.planned=[0,0,0]
	elif not h.has("planned") and h.tal[i]<3 and h.lvl-1>h.tal[0]+h.tal[1]+h.tal[2]: h.tal[i]+=1
	model.refresh(h)
	save()
func pick_zone(i):
	zone_pick=i
func world():
	var pts=[Vector2(98,404),Vector2(189,338),Vector2(130,236),Vector2(273,223),Vector2(385,167),Vector2(505,226),Vector2(602,314),Vector2(686,243),Vector2(581,180),Vector2(664,126)]
	surface.draw_texture_rect(atlas,Rect2(18,65,766,508),false)
	for i in 9:
		surface.draw_dashed_line(pts[i],pts[i+1],INK,6,9)
		surface.draw_dashed_line(pts[i],pts[i+1],GOLD if i<s.open else DIM,3,9)
	for i in 10:
		var p=pts[i]
		surface.draw_circle(p,22,INK)
		surface.draw_arc(p,21,0,TAU,32,GOLD if i==zone_pick else MINT if i<=s.open else DIM,3)
		if i==s.zone: surface.draw_arc(p,27+sin(ui_time*4)*2,0,TAU,32,MINT,3)
		if i>s.open or i%5==4: tile(tools,11 if i>s.open else 10,p.x,p.y,31)
		else: label(("+" if i<s.open else "")+str(i+1),p.x-18,p.y+6,17,PALE,36,1)
		buttons.append([Rect2(p-Vector2(22,22),Vector2(44,44)),pick_zone.bind(i)])
		if p.distance_to(pointer())<24:
			box(p.x-92,p.y+25,184,26,INK)
			label(d.zones[i],p.x-92,p.y+43,14,GOLD,184,1)
		btn(str(i+1),18+i*68,585,63,38,pick_zone.bind(i),zone_pick==i)
	btn("Текущий",701,585,83,38,pick_zone.bind(s.zone))
	var z=max(0,zone_pick)
	var n=int(z/5)
	panel(799,65,402,558)
	label(["I    /    Зелёные земли","II    /    Забытый лес"][n],822,109,19,MINT)
	label(d.zones[z],822,159,24,GOLD,359)
	label("Уровень %d   •   "%(z*2+1)+("Вы здесь" if z==s.zone else "Пройдено" if z<s.open else "Открыто" if z==s.open else "Закрыто"),822,192,15)
	label("Враги",822,242,17,GOLD)
	label("  •  ".join(d.foes.slice(n*6,n*6+3)),822,271,15,DIM,355)
	label(("Босс   " if z%5==4 else "Страж   ")+d.foes[n*6+(5 if z%5==4 else 4)],822,307,16,PALE)
	label("Снаряжение   •   "+["Медная руда","Лесной кристалл"][n],822,361,16,MINT,357)
	if z in measures and measures[z][0]>=100:
		var r=measures[z]
		label("За час ≈ %d XP лидера  •  %d золота"%[r[2]*36000/r[0],r[1]*36000/r[0]],822,391,14,GOLD,355)
	else: label("Нет замеров за сеанс",822,391,14,DIM)
	if z<=s.open:
		btn("Фармить здесь",822,419,354,51,change_zone.bind(z,false),z==s.zone and not s.advance)
		btn("Испытание   /   Автопоход",822,480,354,51,change_zone.bind(z,true),z==s.zone and s.advance,GOLD)
	else: label("Сначала пройдите «"+d.zones[z-1]+"»",822,450,16,RED,359)
	label("Главы III – X в разработке",822,595,15,DIM)
var cache_key=[]
var listing=[]
var filter=0
var sorting=0
var confirmation=""

var filters=[-2,-1,-1,-1,0]
var old_serial=0
var dragging=-1
var hovered_uid=-1
var slot_hover=-1
func art_for(key):
	return skill_art[int(key/24)]
func portraits():
	var h=s.heroes[selected]
	for i in s.heroes.size():
		var id=s.heroes.keys()[i]
		btn("",18+i*54,59,50,46,select.bind(id),selected==id)
		sprite(0,id*6,43+i*54,102,40)
	label(d.heroes[selected].name+"   /   "+d.heroes[selected].job,367,87,20,GOLD,400)
	label("Ур. %d    •    Ресурс %d    •    %d золота"%[h.lvl,h.energy,s.gold],771,87,16,MINT,427,2)

func item_cell(v,x,y,z):
	btn("",x,y,z,z,choose.bind(v.uid),chosen==v.uid or v.uid in marked)
	surface.draw_rect(Rect2(x+2,y+2,z-4,z-4),RARE[v.q],false,2 if v.q>=2 else 1)
	icon(loot_icon(v),x+z/2,y+z/2-1,z-10)
	if Rect2(x,y,z,z).has_point(pointer()): hovered_uid=v.uid
	if v.locked: tile(tools,11,x+10,y+9,16)
	if v.uid in marked: box(x+3,y+3,10,10,MINT)
	elif v.uid>s.seen and v.uid not in s.heroes[selected].eq.values(): box(x+z-9,y+3,6,6,GOLD)
	if v.plus:
		box(x+z-24,y+z-16,22,14,INK)
		label("+"+str(v.plus),x+z-24,y+z-5,11,GOLD,22,1)

func include_item(v,used):
	if (v.uid in used)!=(filter==5): return false
	if filter==1 and not model.allowed(selected,v): return false
	if filter==3 and not v.locked: return false
	if filter==4 and not v.get("unique",false): return false
	if filter==7 and v.uid<=s.seen: return false
	if filters[0]!=-2 and filters[0]!=v.owner: return false
	if filters[1]>=0 and filters[1]!=v.slot: return false
	if filters[2]>=0 and filters[2]!=v.q: return false
	if v.lvl<filters[4] or (search and v.name.findn(search)<0): return false
	if filters[3]>=0:
		for a in v.aff:
			if a[0]==filters[3]: return true
		return false
	return true

var backlog=[]
var buckets={}
var indexed=0
var worn_set={}
var pending=false
func batch_grid():
	var start=Time.get_ticks_usec()
	while indexed<backlog.size():
		var v=backlog[indexed]
		indexed+=1
		if include_item(v,worn_set):
			if not sorting: listing.append(v.uid)
			else:
				var k=v.q if sorting==1 else v.lvl
				if k not in buckets: buckets[k]=[]
				buckets[k].append(v.uid)
		if indexed%256==0 and Time.get_ticks_usec()-start>=2100: return
	if sorting:
		var keys=buckets.keys()
		keys.sort()
		for k in keys: listing.append_array(buckets[k])
	listing.reverse()
	pending=false
	backlog=[]
	buckets={}
func rebuild(h):
	var key=[selected,filter,sorting,h.lvl,search,filters.duplicate(),s.seen]
	if key==cache_key and old_serial==s.serial: return
	var used={}
	for u in s.heroes.values():
		for uid in u.eq.values(): used[uid]=true
	if key!=cache_key:
		cache_key=key
		listing=[]
		worn_set=used
		backlog=s.items.values()
		buckets={}
		indexed=0
		pending=true
		batch_grid()
	elif pending: return
	else:
		for id in range(old_serial,s.serial):
			if id not in s.items or not include_item(s.items[id],used): continue
			var idx=0
			if sorting:
				var attr="q" if sorting==1 else "lvl"
				idx=listing.bsearch_custom(id,func(a,b):return s.items[a][attr]>s.items[b][attr],true)
			listing.insert(idx,id)
			if idx<page*columns(): page+=1.0/columns()
	old_serial=s.serial

func columns():
	return max(1,int((canvas.size.x-56)/52))
func inventory(h):
	portraits()
	hovered_uid=-1
	slot_hover=-1
	panel(18,115,349,266)
	panel(376,115,309,266)
	panel(694,115,507,266)
	draw_card(h)
	var names=["Экипировка","Подходит","Материалы","Избранное","Уникальные","Надето","Расходники","Новое"]
	filter=s.get("filter",0)
	for i in names.size():
		btn(names[i],18+i*120,390,116,32,change_filter.bind(i),filter==i,GOLD if filter==i else PALE,14)
	btn(["Новые сверху","Редкость","Уровень"][sorting],980,390,218,32,sort_items)
	if filter in [2,6]:
		if filter==6: label("Нет расходников",34,486,18,DIM)
		else:
			for i in 2:
				panel(20+i*336,452,316,99)
				icon(21+i,71+i*336,501,72)
				label(["Медная руда","Лесной кристалл"][i],122+i*336,493,17)
				label(str(s.ore[i]),122+i*336,524,20,GOLD)
		return
	btn(("Поиск…" if not search else search)+("|" if editing else ""),18,429,214,31,begin_search,editing)
	var labels=["Класс","Слот","Редкость","Свойство","Ур. от "+str(filters[4])]
	if filters[0]>=-1: labels[0]="Общий" if filters[0]==-1 else d.heroes[filters[0]].job
	if filters[1]>=0: labels[1]=d.slots[filters[1]]
	if filters[2]>=0: labels[2]=d.rare[filters[2]]
	if filters[3]>=0: labels[3]=model.AFFIX[filters[3]]
	for i in 5: btn(labels[i],239+i*145,429,141,31,cycle_filter.bind(i))
	btn("Сброс фильтров",970,429,228,31,reset_filters)
	rebuild(h)
	if pending:
		label("Сортировка   %d / %d"%[indexed,backlog.size()],20,510,17,GOLD)
		return
	var cols=columns()
	var rows=max(2,int((canvas.size.y-516)/52))
	var limit=max(0,ceili(float(listing.size())/cols)-rows)
	page=clamp(page,0,limit)
	var start_index=roundi(page*cols)
	for i in rows*cols:
		var x=19+i%cols*52
		var y=467+int(i/cols)*52
		if start_index+i<listing.size(): item_cell(s.items[listing[start_index+i]],x,y,49)
		else: panel(x,y,49,49)
	var bottom=470+rows*52
	var right=canvas.size.x-27
	bar_vertical(right,467,rows*52,limit)
	label("Предметов  "+str(listing.size()),20,bottom+23,16,GOLD,205)
	btn("Прочитано",236,bottom,144,33,mark_read)
	label("Ctrl + клик   •   Выбрано %d"%marked.size(),398,bottom+22,14,DIM)
	if marked:
		btn("Подтвердить" if bulk=="sell" else "Продать",660,bottom,174,33,mass.bind("sell"),false,RED)
		btn("Подтвердить" if bulk=="break" else "Разобрать",842,bottom,172,33,mass.bind("break"),false,RED)
	if tab=="Кузница": btn("Создать  •  50 + 5",1022,bottom,174,33,craft)
	var uid=hovered_uid if hovered_uid in s.items and hovered_uid!=dragging else chosen
	if uid in s.items: compare(h,s.items[uid])
	else:
		tile(tools,9,942,208,92)
		label("Выберите вещь для сравнения",700,299,18,DIM,494,1)
	if dragging in s.items: icon(loot_icon(s.items[dragging]),pointer().x,pointer().y,42)

func bar_vertical(x,y,l,limit):
	box(x,y,15,l,EDGE)
	box(x,y+(l-24)*page/max(1,limit),15,24,GOLD)
	if Rect2(x,y,15,l).has_point(pointer()) and Input.is_mouse_button_pressed(1):
		page=roundi(clamp((pointer().y-y)/l,0,1)*limit)

func draw_card(h):
	var staff=0 in h.eq and s.items[h.eq[0]].staff
	sprite(0,selected*6,190,309+2*sin(ui_time*3),176)
	for i in 10:
		var x=30+274*int(i/5)
		var y=122+i%5*51
		if Rect2(x,y,48,48).has_point(pointer()): slot_hover=i
		if i in h.eq: item_cell(s.items[h.eq[i]],x,y,48)
		else:
			panel(x,y,48,48)
			if i==1 and staff: tile(tools,11,x+24,y+24,33)
			else: sprite(3,i*6+selected if i<2 else i+10,x+24,y+41,34,Color("79849096"))
	label((d.slots[slot_hover]+(" "+str(slot_hover-6) if slot_hover in [7,8] else "")) if slot_hover>=0 else "Двуручное" if staff else "Снаряжение",85,356,15,GOLD,211,1)
	var interval=max(.2,d.heroes[h.id].stats[3]/(1+h.speed))
	var vals=["HP   %d / %d"%[h.hp,h.maximum],"Сила   %.1f     Броня   %.1f"%[h.power,h.armor],"Сопротивление   %.1f"%[(14 if h.id==4 else 8)*model.scale_at(h.lvl)],"Атаки/с   %.2f     Крит   %.1f%%"%[1/interval,h.crit*100],"База DPS   ≈ %.1f"%(h.power*(1+h.inc)/interval)]
	if detail: vals=["Весь профиль  •  факт","DPS   %.2f     HPS   %.2f"%[10*h.dmg/max(1,s.tick),10*h.heal/max(1,s.tick)],"Урон   %+.1f%%     Блок   %.0f%%"%[100*h.inc,100*h.block],"Золото   %+.1f%%    XP   %+.1f%%"%[100*h.gold,100*h.learning],"Всего XP   %d"%h.earned]
	for i in vals.size(): label(vals[i],392,144+i*29,16,MINT if i==0 else PALE,275)
	label("Опыт   %d / %d"%[h.xp,d.xp[h.lvl] if h.lvl<100 else 0],393,294,15,GOLD)
	bar(393,304,272,6,h.xp/d.xp[h.lvl] if h.lvl<100 else 1.,GOLD)
	btn("Назад" if detail else "Подробнее",391,325,275,39,flip_detail)
func flip_detail():
	detail=not detail
func compare(h,v):
	var worn=model.worn(v.uid)
	var own=v.uid in h.eq.values()
	var can=model.allowed(selected,v) and not worn
	var c=RARE[v.q]
	icon(loot_icon(v),737,155,54)
	label(v.name+"  +"+str(v.plus),777,146,18,c,406)
	label("%s  •  Ур. %d  •  %s  •  База %d"%[d.rare[v.q],v.lvl,d.heroes[v.owner].job if v.owner>=0 else "Общий",v.base],777,173,14,DIM,405)
	for i in v.aff.size():
		var a=v.aff[i]
		label(model.AFFIX[a[0]]+"  "+("%.1f%%"%(a[2]*100) if a[0]>=3 else str(a[2]))+"  Т"+str(a[1]),711+i%3*160,200+int(i/3)*21,14,PALE,154)
	if can:
		var copy=h.duplicate(true)
		s.heroes[selected]=copy
		model.equip(selected,v.uid)
		s.heroes[selected]=h
		var old=[]
		for i in h.eq:
			if copy.eq.get(i)!=h.eq[i]: old.append(s.items[h.eq[i]].name+" +"+str(s.items[h.eq[i]].plus))
		label("Смена   "+" / ".join(old) if old else "Свободный слот",710,248,14,DIM,470)
		for i in 4:
			var diff=[copy.power-h.power,copy.maximum-h.maximum,copy.armor-h.armor,(copy.crit-h.crit)*100][i]
			label(["Сила","HP","Броня","Крит"][i]+" %+.1f"%diff,710+119*i,274,14,RED if diff<0 else MINT,115)
	else: label("Надето" if own else "У другого героя" if worn else "Нужен уровень "+str(v.lvl) if v.lvl>h.lvl else "Другой класс",710,259,16,GOLD)
	if v.get("unique",false):
		label(["Каждый 7-й удар сокращает откат","Круговой удар поражает ещё две цели","Лечение на 3% нанесённого урона","Избыточное лечение даёт щит","Блок даёт щит союзнику","Лимит тотемов +1"][v.owner],711,235,12,GOLD,461)
	if v.uid!=chosen: return
	if own: btn("Снять",704,289,107,35,remove_gear.bind(v.slot))
	elif can: btn("Надеть",704,289,107,35,wear.bind(chosen))
	if not v.get("unique",false):
		btn("Открыть" if v.locked else "Защитить",817,289,122,35,lock_item)
		if not worn and not v.locked:
			for i in 2:
				var op=["sell","break"][i]
				btn("Точно?" if confirmation==op else ["Продать","Разобрать"][i],945+i*124,289,120,35,transaction.bind(op),false,RED)
	else: label("Уникальный предмет",820,310,15,GOLD)
	if tab=="Кузница" and v.plus<10: btn("Заточить • %d золота + %d руды"%[model.forge_price(v),2+v.plus],705,331,483,37,transaction.bind("up"),false,GOLD)
func remove_gear(i):
	var h=s.heroes[selected]
	h.eq.erase(i)
	model.refresh(h)
	cache_key=[]
	save()
func mark_read():
	s.seen=s.serial-1
	s.seen_count=s.counts.gear
	save()
func mass(op):
	if bulk!=op:
		bulk=op
		return
	for uid in marked: model.forge(uid,op)
	bulk=""
	marked.clear()
	chosen=-1
	cache_key=[]
	save()
func begin_search():
	editing=true
func cycle_filter(i):
	filters[i]+=5 if i==4 else 1
	if filters[i]>[5,9,4,7,100][i]: filters[i]=[-2,-1,-1,-1,0][i]
	page=0
func reset_filters():
	filters=[-2,-1,-1,-1,0]
	search=""
	change_filter(0)
func sort_items():
	sorting=(sorting+1)%3
	page=0

func change_filter(i):
	marked.clear()
	bulk=""
	s.filter=i
	page=0
	choose(-1)
	save()

func lock_item():
	model.dirty(chosen)
	s.items[chosen].locked=not s.items[chosen].locked
	cache_key=[]
	save()

func transaction(which):
	cache_key=[]
	if which!="up" and confirmation!=which:
		confirmation=which
		return
	confirmation=""
	if model.forge(chosen,which):
		if which!="up": chosen=-1
		save()

func craft():
	var l=s.heroes[selected].lvl
	var index=int((l-1)/10)
	if index<s.ore.size() and s.gold>=50 and s.ore[index]>=5:
		s.gold-=50
		s.ore[index]-=5
		s.filter=0
		chosen=model.item(selected,0,l,0).uid
		save()
