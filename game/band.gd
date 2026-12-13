extends Node2D
var model=preload("res://combat.gd").new()
var s:Dictionary
var d=model.d
var font=preload("res://RussoOne.ttf")
var sprites=[preload("res://trail.png"),preload("res://grove.png"),preload("res://forest.png"),preload("res://sigils.png"),preload("res://cat.png"),preload("res://wild.png"),preload("res://shaman.png"),preload("res://motion0.png"),preload("res://motion1.png"),preload("res://motion2.png"),preload("res://rest0.png"),preload("res://rest1.png"),preload("res://pose0.png"),preload("res://pose1.png")]
var sky=preload("res://valley.png")
var cuts=JSON.parse_string(FileAccess.get_file_as_string('res://regions.json'))
var buttons=[]
var surface:CanvasItem=self
var alpha_tick=0.
var zoom=1.
var compact=false
var effects=0
var numbers=true
var chime=false
var bell:AudioStreamPlayer
func make_bell():
	bell=AudioStreamPlayer.new()
	add_child(bell)
	var note=AudioStreamWAV.new()
	var bytes=PackedByteArray()
	bytes.resize(30870)
	for i in 15435:
		var t=i/22050.
		var amp=0.
		for j in 3:
			var u=t-j*.072
			if u>0: amp+=sin(TAU*[659.25,987.77,1318.51][j]*u)*exp(-9*u)*min(1.,u*350.)
		bytes.encode_s16(i*2,int(3900*amp))
	note.format=AudioStreamWAV.FORMAT_16_BITS
	note.mix_rate=22050
	note.data=bytes
	bell.stream=note
var particles=true
var hints=""
var feed=[]
var drops=[]
var toolbar=["Склад","Умения","Таланты","Группа","Карта","Кузница","Настройки","Статистика"]
var tools=preload("res://tools.png")
var atlas=preload("res://atlas.png")
func tile(im,i,x,y,z):
	var sz=im.get_size()/Vector2(6,4)
	surface.draw_texture_rect_region(im,Rect2(x-z/2,y-z/2,z,z),Rect2(Vector2(i%6,int(i/6))*sz+Vector2.ONE*3,sz-Vector2.ONE*6))
func pointer():
	return surface.get_local_mouse_position()

var ui_time=0.
var band=245
var width=1280
var height=245
var tab=""
var selected=0
var page=0
var hovered=""
var chosen=-1
var muted=true
var top=false
var frozen=false
var error=""
var menu=["Группа","Склад","Умения","Таланты","Карта","Таверна","Кузница","Статистика","Настройки"]
const INK=Color("101721")
const CARD=Color("222a35")
const EDGE=Color("73624e")
const PALE=Color("fff2ce")
const GOLD=Color("ffcc67")
const MINT=Color("63edc0")
const DIM=Color("a9b8d5")
const RED=Color("ff7c74")
const RARE=[DIM,Color("65d9ff"),Color("dd94ff"),GOLD,RED]
const COLORS=[Color("90ee76"),Color("ff985f"),Color("ffd960"),Color("ffeccd"),Color("a3d8ff"),Color("ce90ff")]

func box(x,y,w,h,t):
	surface.draw_rect(Rect2(round(x),round(y),round(w),round(h)),t)

func label(text,x,y,size=15,t=PALE,limit=900,align=0):
	var st=str(text)
	while font.get_string_size(st,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>limit and size>10: size-=1
	surface.draw_string(font,Vector2(round(x),round(y)),st,align,limit,size,t)

func panel(x,y,w,h,on=false):
	box(x,y,w,h,GOLD if on else EDGE)
	box(x+1,y+1,w-2,h-2,Color("47372c") if on else CARD)
	box(x+3,y+3,w-6,1,Color("ffffff0b"))

func btn(text,x,y,w,h,fn,on=false,col=PALE,sz=15):
	var r=Rect2(x,y,w,h)
	panel(x,y,w,h,on)
	if r.has_point(pointer()): box(x+2,y+2,w-4,h-4,Color("96ccff1c"))
	label(text,x+5,y+h/2+sz*.34,sz,col,w-10,1)
	buttons.append([r,fn])

func bar(x,y,w,h,v,t):
	box(x-1,y-1,w+2,h+2,INK)
	box(x,y,w,h,Color("29334c"))
	if v>0: box(x,y,w*clampf(v,0,1),h,t)

func sprite(sheet,idx,x,y,z,shade=Color.WHITE):
	if sheet==0 and idx>=30:
		sheet=6
		idx=int(ui_time*7)%6
	var im=sprites[sheet]
	var cut=cuts[sheet][idx]
	var r=Rect2(cut[0],cut[1],cut[2],cut[3])
	var k=z/max(cut[2],cut[3])
	if sheet in [7,8,10,12,13]:
		k=z/(im.get_width()/6.*.94)
	if sheet==6: k=z/(im.get_width()/6.*.92)
	var wh=(r.size*k).round()
	surface.draw_texture_rect_region(im,Rect2(round(x-wh.x/2),round(y-wh.y),wh.x,wh.y),r,shade,false,true)

func icon(idx,x,y,z=34):
	sprite(3,idx,x,y+z/2,z)

func scenery(y,floor_y):
	var offset=(s.road+(alpha_tick if s.walk>0 else 0.))*4.
	var tint=Color("b1bcf2") if s.zone>=5 else Color.WHITE
	var span=max(640,int(band*4))
	var left=-fmod(offset*.12,span)
	for j in range(0,2+int(width/span)):
		var pos=left+span*j
		draw_texture_rect(sky,Rect2(pos,y,span,floor_y-y+6),false,tint,false)
	for depth in 2:
		var step=185 if depth==0 else 96
		for i in range(-1,int(width/step)+3):
			var dist=offset*(.37+depth*.45)
			var x=step*i-fmod(dist,step)
			var index=i+floori(dist/step)
			var n=abs(int(sin(index*177.43+depth*121)*9999))
			var tall=52+n%42 if depth==0 else 15+n%24
			if depth==0 and n%4<2 and s.zone<5: continue
			var types=([0,1,2,3,1,0,8,2,1] if s.zone<5 else [9,12,13,14,15,12,13,8,11]) if depth==0 else ([4,5,6,7] if s.zone<5 else [5,6,10,11])
			sprite(5,types[n%types.size()],x,floor_y,tall,Color("d4e4cb") if depth==0 else tint)
	box(0,floor_y,width,30,Color("93563c"))
	box(0,floor_y-5,width,7,Color("31563b"))
	box(0,floor_y-6,width,4,Color("acca53"))
	for i in range(0,int(width/12)+3):
		var x=i*12-fmod(offset,12)
		var m=(i+int(offset/12))*617
		box(x,floor_y+4+m%8,5+m%9,3,Color("c78651"))
		box(x,floor_y-7-m%5,3,5+m%5,Color("6d9f37"))
		if m%7==0: box(x-1,floor_y-12,5,4,GOLD)

func band_view():
	var y=height-band
	var ground=height-(42 if width<1150 else 24)
	var size=min(width/12.,clamp(band*.42*zoom,44,band*.56))
	scenery(y,ground)
	var tick=s.tick+alpha_tick
	var walking=s.walk>0
	var center=width*.56
	var ordered=s.party.duplicate()
	ordered.sort_custom(func(a,b): return s.heroes[a].row<s.heroes[b].row)
	for id in ordered:
		var h=s.heroes[id]
		var i=ordered.find(id)
		var x=center-size*.6-i*size*.91-h.row*4
		var elapsed=tick-h.action
		var frame=int((tick+i)*1.4)%6
		var feet=ground+6-i%2*4
		var attack=not walking and elapsed<4.2
		var step=clampi(int(elapsed*1.45),0,5)
		var sheet=8 if attack else 7 if walking else 10
		var pose=id*6+(step if attack else frame if walking else int((tick+i)*.75)%6)
		if id==5:
			sheet=6
			pose=(24 if h.last>=0 else 18)+step if attack else 6+int(tick*1.45)%12 if walking else int(tick*.8)%6
			if h.hp<=0: pose=30+clampi(int((tick-h.get("hurt",tick))*1.6),0,5)
			elif model.active(h,"awake") and not walking and not attack: pose=24+int(tick*1.35)%6
		var hurt=tick-h.get("hurt",-20)
		if id!=5 and attack and h.last>=0: sheet=13
		if id!=5 and (h.hp<=0 or (hurt<2.5 and not attack)):
			sheet=12
			pose=id*6+clampi(int(hurt*1.35),0,5 if h.hp<=0 else 2)
		if h.hp>0 and hurt<2: x-=4
		var thrust=sin(PI*elapsed/4.2)*size*.16 if attack else 0.
		x+=thrust
		draw_ellipse41(x,feet,size)
		sprite(sheet,pose,x,feet+round(sin(tick*.55+i)),size,Color.WHITE if h.hp>0 else Color("aa98ae88"))
		if id==3: sprite(4,(4+int(tick*1.2)%4 if walking else int(tick*.75)%4),x-size*.42,feet+9,size*.43)
		if id==5: spirits(x,feet,size,tick)
		if particles and h.hp>0:
			var buff_count=0
			for j in h.slots:
				var ability=id*12+j
				if d.abilities[ability].cd==0:
					tile(art_for(ability),ability%24,x-12+buff_count*15,feet+4,14)
					buff_count+=1
		if h.shield>0 and model.active(h,'barrier'): draw_arc(Vector2(x,feet-size*.48),size*.52,0,TAU,32,MINT,2)
		if tick-h.get("healed",-20)<6: label("+",x-10,feet-size,22,MINT)
		if particles and attack and h.hp>0:
			var key=id*12+h.last
			var to=Vector2(center+size*.63,ground-size*.5)
			var origin=Vector2(x+size*.22,feet-size*.6)
			var t=elapsed/4.2
			var color=COLORS[id]
			if h.last>=0:
				tile(art_for(key),key%24,x,feet-size-9,23)
			if key in [5,14,17,20,26,30,32,37,38,39,41,42,43,45,46,47,50,52,54,55,57,59,60,62,63,64,65,66,67,68,70,71] and h.last>=0:
				color=MINT if key in [32,37,41,46,54,63] else color
				draw_arc(origin,8+t*size*.6,0,TAU,28,Color(color,1-t),2)
				for k in 6:
					var v=origin+Vector2.from_angle(k*TAU/6+t*3)*size*.45
					box(v.x,v.y,4,4,color)
			elif id in [3,5]:
				var p=origin.lerp(to,t)
				draw_line(origin.lerp(to,max(0,t-.16)),p,color,3)
				draw_circle(p,5,PALE)
			else:
				for k in 2: draw_arc(to,size*(.32+t*.23)+k*5,1.6+t,3.8+t,15,Color(color,1-t*.85),3-k)
	for e in s.get("en",[]):
		var x=center+size*.63+e.id*size*.82
		var z=size*(1.13 if e.tier==3 else 1.0 if e.tier else .79)
		var frame=3 if tick-e.hit<3 else 2 if tick-e.action<5 else int(tick/5)%2
		if e.hp<=0: continue
		draw_ellipse41(x,ground+5,z)
		if e.kind in [0,1,2,5,6,7] and tick-e.action<5:
			sprite(9,[0,1,2,5,6,7].find(e.kind)*6+min(5,int((tick-e.action)*1.3)),x,ground+6,z)
		elif tick-e.action<5:
			sprite(11,[3,4,8,9,10,11].find(e.kind)*6+min(5,int((tick-e.action)*1.3)),x,ground+6,z)
		else: sprite(1+int(e.kind/6),[0,1,2,2,1,3][e.kind%6]*4+frame,x,ground+6,z)
		var name_y=ground-14 if width<1150 else ground-36
		if e.tier: box(x+z*.55-3,name_y-17,min(205,width-x-z*.55),23,Color("141323bf"))
		bar(x-26,ground-z-3,52,4,e.hp/e.maximum,RED)
		if e.tier: label(d.foes[e.kind],x+z*.55,name_y,15,PALE,min(205,width-x-z*.55))
		if e.tier==3 and e.turn%3==2 and e.next-tick<10: label("!",x+34,ground-30,30,RED)
		if numbers and tick-e.hit<7: label(str(roundi(e.damage)),x+20,ground-z+10-(tick-e.hit)*3,17,[PALE,GOLD,Color.ORANGE,RED][min(3,e.crit)])
	box(0,y,width,35,Color("111529f7"))
	box(0,y+35,width,2,GOLD)
	var gap=min(144,int(width*.32/s.party.size()))
	for id in s.party:
		var h=s.heroes[id]
		var x=12+gap*s.party.find(id)
		if gap>57: sprite(0,id*6,x+16,y+33,31)
		else: x-=26
		label(str(h.lvl),x+32,y+16,13,PALE)
		bar(x+34,y+19,gap-42 if gap>57 else gap-6,5,h.hp/h.maximum,MINT)
		bar(x+34,y+27,gap-42 if gap>57 else gap-6,3,h.xp/d.xp[h.lvl] if h.lvl<100 else 1.,GOLD)
	label(d.zones[s.zone]+"   /   "+("Пауза" if s.paused else ("Поход" if s.advance else "Фарм"))+"   "+str(s.wave+1)+" / 7",width*.32,y+23,16,PALE,width*.36,1)
	if tick<s.notice_end and width>900 and effects==0 and not feed: label(s.notice,width*.69,y+22,13,MINT,width*.18,2)
	icon(23,width-111,y+17,25)
	label(str(s.gold),width-95,y+23,16,GOLD,84,2)
	draw_loot(center,ground,size)
	var count=0 if compact else (8 if width>720 else 4)
	var side=34 if height>=180 else 29
	var bx=width-9-side
	var by=height-side-6
	btn("+" if compact else "–",bx,by,side,side,fold,false,GOLD,21)
	for i in count:
		var j=i if count==8 else [0,3,4,6][i]
		var x=bx-(count-i)*side
		btn("",x,by,side-1,side,show_tab.bind(toolbar[j]),tab==toolbar[j])
		tile(tools,j,x+side/2,by+side/2,side-5)
		if Rect2(x,by,side,side).has_point(pointer()): hints=toolbar[j]
		var n=s.counts.gear-s.get("seen_count",0) if j==0 else 0
		if j==2:
			for h in s.heroes.values(): n+=max(0,min(h.lvl-1,9)-h.tal[0]-h.tal[1]-h.tal[2])
		if n>0:
			box(x+15,by-7,18,14,RED)
			label(str(min(n,99)),x+15,by+4,11,INK,18,1)
	btn(">" if s.paused else "II",bx-(count+1)*side,by,side-1,side,toggle_pause,false,MINT)
	if hints:
		box(width-185,by-31,175,25,INK)
		label(hints,width-185,by-13,14,GOLD,175,1)
		hints=""
func fold():
	compact=not compact

func draw_ellipse41(x,y,z):
	box(x-z*.32,y-5,z*.64,6,Color("180e2799"))
	box(x-z*.24,y-7,z*.48,2,Color("180e2777"))

func show_tab(_t):
	pass

func toggle_pause():
	s.paused=not s.paused

func art_for(_key):
	return tools
func spirits(x,y,z,t):
	for j in s.totems:
		if not model.aura(j): continue
		var k=[0,2,3,4,5,6,7,10].find(j)
		if k<0: continue
		var a=s.totems.keys().find(j)
		var xx=x+(a-1)*z*.4
		var yy=max(53,y-z*1.12+sin(t*.6+a)*3)
		var c=[RED,GOLD,MINT,Color.SKY_BLUE,Color.ORANGE,Color.VIOLET,Color.ORCHID,Color.CYAN][k]
		if particles:
			draw_circle(Vector2(xx,yy),z*.21,Color(c,.18))
			draw_arc(Vector2(xx,yy),z*.18,t*.5,t*.5+4,18,c,1.5)
			var r=fmod(t*.1+a*.25,1.)
			draw_arc(Vector2(x,y-4),z*(.28+r*.5),0,TAU,40,Color(c,.6*(1-r)),2)
		var sz=z*.32
		box(xx-sz*.5,yy+sz*.45,sz,2,c)
		tile(tools,12+k,xx,yy,sz)
		if particles and k in [0,3,7]:
			var progress=fmod(t*.085+a*.19,1.)
			var target_x=width*.56+z*.63
			if s.en:
				var p=Vector2(lerp(xx,target_x,progress),lerp(yy,y-z*.4,progress)-sin(progress*PI)*18)
				draw_circle(p,5,Color(c,.45))
				draw_circle(p,2,PALE)

func collect(origin,first,last,ore):
	if effects==2: return
	if effects==0:
		emit_drop(origin,23,0,0)
		if ore: emit_drop(origin,21+int(s.zone/5),0,-1)
	for uid in range(first,last):
		if uid not in s.items: continue
		var v=s.items[uid]
		if v.q==0 and effects: continue
		emit_drop(origin,loot_icon(v),v.q,1)
		if chime and v.q>=3: bell.play()
		if v.q>0:
			feed.push_front([ui_time,v.name,v.q,loot_icon(v),d.heroes[v.owner].name if v.owner>=0 else "Общий",v.get("unique",false)])
			if feed.size()>3: feed.pop_back()
func loot_icon(v):
	return 20 if v.staff else v.slot*6+v.owner if v.slot<2 else v.slot+10
func emit_drop(origin,i,q,lane):
	if drops.size()>=32:
		var low=0
		for k in drops.size():
			if drops[k][3]<drops[low][3]: low=k
		if drops[low][3]>q: return
		drops.remove_at(low)
	drops.append([ui_time,origin,i,q,lane,s.road])
func draw_loot(center,ground,z):
	for k in range(drops.size()-1,-1,-1):
		var a=drops[k]
		var t=ui_time-a[0]
		if t>.91 or effects==2:
			drops.remove_at(k)
			continue
		var p=min(1.,t/.5)
		var f=max(0.,(t-.5)/.41)
		var x=center+z*(.63+a[1]*.82)+a[4]*30*p-(s.road-a[5])*4
		var y=ground-16-z*.58*sin(p*PI)-z*.22*(1-p)
		x=lerp(x,center-z,f*f)
		y=lerp(y,ground-z*.56,f)-sin(f*PI)*20
		var c=RARE[a[3]]
		if a[3]>0:
			draw_circle(Vector2(x,y),18,Color(c,.34))
			if a[3]>=3:
				for j in 9: box(x-j,y-z,j*2+1,z,Color(c,.092))
				for j in 5:
					var v=Vector2(x+sin(t*12+j)*24,y-fmod(t*84+j*15,z))
					box(v.x-4,v.y,9,1,PALE)
					box(v.x,v.y-4,1,9,PALE)
			for j in 6:
				var pos=Vector2(x,y)+Vector2.from_angle(t*5+j*TAU/6)*21
				box(pos.x,pos.y,3,3,c)
		icon(a[2],x,y,(34 if a[4]==1 else 22)*(1-.55*f))
	for i in feed.size():
		var a=feed[i]
		if ui_time-a[0]>3.4 or width<800 or effects==2: continue
		var y=41+i*34
		if y>height-76: break
		box(width-240,y,233,32,Color("111322e4"))
		icon(a[3],width-222,y+16,29)
		label(("◆ " if a[5] else "")+a[1],width-201,y+14,13,RARE[a[2]],190)
		label(d.rare[a[2]]+"  •  "+a[4],width-201,y+27,11,PALE,185)
