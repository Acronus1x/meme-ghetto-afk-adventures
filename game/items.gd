extends RefCounted

var d = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
var s:Dictionary
const AFFIX = ["Сила","Здоровье","Броня","Скорость","Крит","Урон","Золото","Опыт"]
const VALUES = [2,8,3,0.04,0.04,0.05,0.04,0.04]

func scale_at(l):
	return pow(d.scale,l-1)

func roll(key="loot"):
	s[key] = (s[key]*48271)%2147483647
	return s[key]/2147483647.0

func pick(list):
	return list[int(roll()*list.size())]

func item(owner,slot,l,q,staff=false,starter=false):
	var base = [6,6,2,4,2,3,2,1,1,2][slot]
	if slot==1 and owner==4: base=8
	if staff: base=10
	var title=d.slots[slot]
	if slot<2: title="Посох" if staff else d.weapons[6*slot+owner]
	var v={"uid":s.serial,"owner":owner,"slot":slot,"lvl":l,"q":q,"name":title,"staff":staff,"plus":0,"locked":false,"aff":[],"time":s.tick,"base":round(base*scale_at(l)*(1+0.05*q))}
	s.serial+=1
	if not starter:
		var pool=range(8)
		for j in [int(roll()<0.45),2,3,4,5][q]:
			var id=pick(pool)
			pool.erase(id)
			var tier=1+int(roll()*(1+int(l>=15)+int(l>=35)+int(l>=60)+int(l>=80)))
			var val=VALUES[id]*(0.7+0.3*tier)*(0.65+roll()*0.7)
			if id<3: val=ceil(val*scale_at(l))
			v.aff.append([id,tier,val])
	s.items[v.uid]=v
	dirty(v.uid)
	return v

func dirty(uid):
	if not 'dirty' in s: s.dirty={}
	s.dirty[int(uid/1024)]=true

func class_roll():
	if roll()<0.25: return -1
	var candidates=s.party.duplicate()
	if s.focus in candidates and candidates.size()>1:
		if roll()<max(0.5,1.0/candidates.size()+0.2): return s.focus
		candidates.erase(s.focus)
	return pick(candidates)

func drop(l,guarantee=false):
	var owner=class_roll()
	var slot=int(roll()*7) if owner>=0 else 7+int(roll()*3)
	var z=roll()*(99.5 if s.open>=5 else 96.0)
	var q=0
	while z>=d.weights[q]:
		z-=d.weights[q]
		q+=1
	if guarantee or s.counts.gear==0: q=max(1,q)
	var v=item(owner,slot,l,q,owner in [3,5] and slot==0 and roll()<0.35)
	if q>=3 and owner>=0 and roll()<.3:
		s.items.erase(v.uid)
		v=item(owner,1 if owner in [4,5] else 0,l,q,owner==3)
		v.name=["Формула 67","Расколотая арена","Вечный ритм","Белая лапка","Солнечное братство","Великий прогрев"][owner]
		v.unique=true
		v.locked=true
	s.counts.gear+=1
	s.counts.rarity[q]+=1
	s.notice=d.rare[q]+" • "+v.name
	s.notice_end=s.tick+40

func allowed(id,v):
	return (v.owner==-1 or v.owner==id) and v.lvl<=s.heroes[id].lvl

func equip(id,uid):
	if not s.items.has(uid) or worn(uid): return false
	var h=s.heroes[id]
	var v=s.items[uid]
	if not allowed(id,v): return false
	if v.staff: h.eq.erase(1)
	if v.slot==1 and h.eq.has(0) and s.items[h.eq[0]].staff: h.eq.erase(0)
	h.eq[v.slot]=uid
	refresh(h)
	return true

func worn(uid):
	for h in s.heroes.values():
		if uid in h.eq.values(): return true
	return false

func forge_price(v):
	return roundi(30*scale_at(v.lvl)*pow(1.55,v.plus))

func forge(uid,action):
	if not s.items.has(uid): return false
	var v=s.items[uid]
	var ch=int((v.lvl-1)/10)
	if action=="up":
		var price=forge_price(v)
		if v.plus>=10 or s.gold<price or s.ore[ch]<2+v.plus: return false
		s.gold-=price
		s.ore[ch]-=2+v.plus
		v.plus+=1
		for h in s.heroes.values():
			if uid in h.eq.values(): refresh(h)
	else:
		if worn(uid) or v.locked or v.get('unique',false): return false
		if action=="sell": s.gold+=roundi(5*scale_at(v.lvl)*(1<<v.q))
		elif action=="break": s.ore[ch]+=[1,2,3,5,8][v.q]
		else: return false
		s.items.erase(uid)
	dirty(uid)
	return true

func refresh(h):
	var b=d.heroes[h.id].stats
	var k=scale_at(h.lvl)
	h.unique=false
	var a=[0.,0.,0.,0.,0.,0.,0.,0.]
	var shield=false
	var weap=[]
	for uid in h.eq.values():
		var v=s.items[uid]
		if v.get('unique',false): h.unique=true
		var n=v.base*(1+v.plus*(0.02 if v.slot>=7 else 0.03))
		if v.slot==1 and h.id==4: shield=true
		if v.slot<2 and not (v.slot==1 and h.id==4): weap.append(n)
		elif v.slot<7: a[2]+=n
		else: a[0]+=n
		for aff in v.aff: a[aff[0]]+=aff[2]
	var power=0.
	for value in weap: power+=value/weap.size()
	h.power=b[1]*k+power+a[0]
	h.maximum=(b[0]*k+a[1])*(1+h.tal[1]*0.04)
	h.hp=min(h.maximum,h.hp)
	h.armor=b[2]*k+a[2]
	h.speed=a[3]+h.tal[2]*0.03
	h.crit=b[4]+a[4]
	h.block=0.15 if shield else 0.
	h.inc=a[5]+h.tal[0]*0.04
	h.gold=a[6]
	h.learning=a[7]

func hire(id):
	var n=s.heroes.size()
	if id in s.heroes or n>=6 or s.peak<d.levels[n] or s.gold<d.hire[n]: return false
	s.gold-=int(d.hire[n])
	var h={"id":id,"lvl":1,"xp":0,"earned":0,"hp":1e9,"energy":100.,"combo":0,"next":0.,"busy":0,"eq":{},"slots":[0,1],"cd":{},"rank":{},"practice":{},"tal":[0,0,0],"dmg":0.,"heal":0.,"action":-100,"last":-1,"buff":{},"shield":0.,"row":[1,0,0,2,0,2][id]}
	for slot in [0,1,3]: h.eq[slot]=item(id,slot,1,0,false,true).uid
	s.heroes[id]=h
	s.party.append(id)
	refresh(h)
	return true

func xp(h,n,m):
	var gap=s.peak-h.lvl
	var bonus=2. if s.peak>=100 else 1.5 if s.peak>=90 else 1. if s.peak>=70 else .5 if s.peak>=50 else .25 if s.peak>=30 else 0.
	var gain=roundi(n*(1+h.learning)*(1+(max(1.,bonus) if gap>=10 else bonus*gap/10.)))
	h.earned+=gain
	h.xp+=gain
	while h.lvl<100 and h.xp>=d.xp[h.lvl]:
		h.xp-=int(d.xp[h.lvl])
		h.lvl+=1
		refresh(h)
	for j in h.slots:
		h.practice[j]=h.practice.get(j,0)+20*m
		var r=h.rank.get(j,1)
		while r<20 and h.practice[j]>=roundi(6000*pow(1.19,r-1)):
			h.practice[j]-=roundi(6000*pow(1.19,r-1))
			r+=1
		h.rank[j]=r
