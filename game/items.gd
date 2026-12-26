extends RefCounted

var d = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
var balance=JSON.parse_string(FileAccess.get_file_as_string("res://polish.json"))
func _init():
	d.xp=balance.xp
	d.weights=balance.weights
var s:Dictionary
const AFFIX = ["Атака","Здоровье","Броня","Скорость","Крит","Урон","Золото","Опыт","Множ. крита","Снижение CD","Двойной удар","Тройной удар","Сила","Ловкость","Выносливость","Интеллект","Мудрость","Физ. атака","Маг. атака","Ресурс","Маг. защита","Блок"]
var rules=JSON.parse_string(FileAccess.get_file_as_string("res://gear_rules.json"))
var legacy=false
const VALUES = [2,8,3,0.04,0.04,0.05,0.04,0.04]

var paths=JSON.parse_string(FileAccess.get_file_as_string("res://rank_options.json"))
func option(h,j,kind):
	if not h.has("options") or j not in h.options: return 0.
	var choices=paths.choices[h.id*12+j]
	var total=0.
	for i in 4:
		if h.rank.get(j,1)<paths.thresholds[i]: break
		var col=h.options[j][i]
		if col>=0 and col<3 and choices[col]==kind: total+=paths.effects[kind][i+1]
	return total*.01

func skill_power(h,j,rank_override=0):
	var rank=rank_override if rank_override else h.rank.get(j,1)
	return d.abilities[h.id*12+j].k*(1.+.04*(clampi(rank,1,20)-1))*(1.+option(h,j,"power"))

func skill_cost(h,j):
	return roundi(d.abilities[h.id*12+j].cost*(1.-option(h,j,"cost")))

func skill_delay(h,j):
	var key=h.id*12+j
	var base=d.abilities[key].cd
	if base<=0: return 0.
	var recovery=.18*call("aura",5) if has_method("aura") and s.has("totems") else 0.
	if legacy: return base*(1.-option(h,j,"cool"))/(1.+recovery)
	var reduction=h.get("raw_cd",0.)+option(h,j,"cool")+recovery/(1.+recovery)
	if not is_finite(reduction): reduction=0.
	return maxf(rules.minimum.get(str(key),.5),base*(1.-clampf(reduction,0.,rules.caps[2])))

func aff_text(a):
	var id=a[0]
	var raw="+%.2f"%a[2] if id==8 else "+%.1f%%"%(a[2]*100) if id in [3,4,5,6,7,9,10,11,21] else "+%d"%a[2]
	return AFFIX[id]+" "+raw.replace(".",",")

func random_affixes(v):
	var pool=[1,2,3,4,8,12,13,14,15,16,17,18,19,20,21,9]
	var q=v.q
	var weapon=v.slot<2 or v.slot>=7
	var magic=v.owner in [3,5]
	if v.owner>=0:
		for id in ([12,17] if magic else [15,18]): pool.erase(id)
	if q>=1 and (weapon or v.slot==4):
		pool.append(10)
		if q>=2 and v.lvl>=35: pool.append(11)
	var high=1+int(v.lvl>=15)+int(v.lvl>=35)+int(v.lvl>=60)+int(v.lvl>=80)
	var count=[int(roll()<.45),2,3,4,5][q]
	for j in count:
		var valid=[]
		var total=0.
		for id in pool:
			if j<mini(q,2) and id not in ([3,4,8,9,10,11,13,15 if magic else 12,18 if magic else 17] if weapon else [1,2,14,20,21,4,13,3,12,15,17,18,10,11]): continue
			if v.owner==-1 and j<mini(q,2) and id in [12,15,17,18]: continue
			if j==0 and q>=1 and (weapon or v.slot==4) and id not in [3,4,10,11,12,13,15,17,18]: continue
			total+=rules.weights.get(str(id),.35 if id==9 and not weapon else 1.)
			valid.append([id,total])
		var draw=roll()*total
		var chosen=valid.back()[0]
		for row in valid:
			if draw<row[1]:
				chosen=row[0]
				break
		pool.erase(chosen)
		if chosen in [12,15,17,18]:
			for id in [12,15,17,18]: pool.erase(id)
		var low=3 if chosen==11 else 1
		var tier=low+int(pow(roll(),1.-.1*q)*(high-low+1))
		var r=pow(roll(),1.-.08*q)
		var bounds=rules.ranges.get(str(chosen))
		var value=0.
		if bounds: value=snappedf(lerpf(bounds[tier-1],bounds[tier],r),.1)*.01
		else:
			value=rules.flat[str(chosen)]*(.7+.3*tier)*(.7+.6*r)
			if chosen in [3,21]:
				# Discard platform-dependent low bits of pow() on new speed/block rolls.
				value=roundf(value*1e10)/1e10
			else: value=ceil(value*(1. if chosen in [13,16,19] else scale_at(v.lvl)))
		v.aff.append([chosen,tier,value])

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
	if not legacy:
		v.sprite_id=(v.uid*37+v.lvl)
		if not starter:
			v.base=snappedf(base*scale_at(l)*(1+.05*q)*(.95+roll()*.10),.01)
			random_affixes(v)
	elif not starter:
		var pool=range(8)
		for j in [int(roll()<0.45),2,3,4,5][q]:
			var useful=pool.filter(func(a):return a in ([0,3,4,5] if slot<2 or slot>=7 else [0,1,2,4]))
			var id=pick(useful if j<min(q,2) else pool)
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
	var z=roll()*(99.8 if s.open>=5 else 98.0)
	# Increase the non-common share proportionally, retaining the chapter ceiling.
	var bonus=master_bonus(2)
	if bonus>0:
		var ceiling=99.8 if s.open>=5 else 98.
		z=ceiling-(ceiling-z)/(1.+bonus)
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
	if q>=3: v.locked=true
	if q>=2:
		if not s.has("finds"): s.finds=[]
		s.finds.push_front([v.uid,v.name,q])
		if s.finds.size()>40: s.finds.pop_back()
	s.counts.gear+=1
	s.counts.rarity[q]+=1
	s.notice=d.rare[q]+" • "+v.name
	s.notice_end=s.tick+40

func allowed(id,v):
	return (v.owner==-1 or v.owner==id) and v.lvl<=s.heroes[id].lvl

func destinations(v):
	if v.slot in [7,8]: return [7,8]
	if v.slot<2 and v.owner in [0,1,2] and not v.staff: return [0,1]
	return [v.slot]

func assign_item(h,v,where=-1):
	var options=destinations(v)
	if where==-1:
		where=v.slot
		for i in options:
			if not h.eq.has(i):
				where=i
				break
	if where not in options: return false
	if v.staff: h.eq.erase(1)
	if where==1 and h.eq.has(0) and s.items[h.eq[0]].staff: h.eq.erase(0)
	h.eq[where]=v.uid
	refresh(h)
	return true

func equip(id,uid,where=-1):
	if not id in s.heroes or not s.items.has(uid) or worn(uid): return false
	var h=s.heroes[id]
	var v=s.items[uid]
	if not allowed(id,v): return false
	return assign_item(h,v,where)

func worn(uid):
	for h in s.heroes.values():
		if uid in h.eq.values(): return true
	return false

func forge_price(v):
	return roundi(30*scale_at(v.lvl)*pow(1.55,v.plus))

func forge(uid,action):
	if not s.items.has(uid): return false
	var v=s.items[uid]
	var ch=clampi(int((v.lvl-1)/10),0,s.ore.size()-1)
	if action=="up":
		var price=forge_price(v)
		if v.plus>=10 or s.gold<price or s.ore[ch]<2+v.plus: return false
		s.gold-=price
		s.ore[ch]-=2+v.plus
		v.plus+=1
		for h in s.heroes.values():
			if uid in h.eq.values(): refresh(h)
	else:
		if worn(uid) or protected(v): return false
		if action=="sell": s.gold+=roundi(5*scale_at(v.lvl)*(1<<v.q))
		elif action=="break":
			if valuable(v): return false
			s.gold+=salvage_gold(v)
			s.ore[ch]+=int(balance.materials[v.q])
		else: return false
		s.items.erase(uid)
	dirty(uid)
	return true

var tree=JSON.parse_string(FileAccess.get_file_as_string("res://talents.json"))
func ranks(v):
	var r=v.duplicate()
	r.resize(36)
	for i in 36:
		if r[i]==null: r[i]=0
	return r
func spent(r,b=-1):
	var total=0
	for i in r.size():
		if b<0 or i%3==b: total+=r[i]*(2 if i>=33 else 1)
	return total
func can_build(v,lvl):
	if v.size() not in [3,36]: return false
	var points=[0,0,0]
	var keys=0
	for i in v.size():
		var n=v[i]
		var tier=int(i/12) if i<33 else 3
		if typeof(n)!=TYPE_INT or n<0 or n>(1 if i>=33 else 3): return false
		if not n: continue
		if points[i%3]<tree.points[tier] or lvl<tree.levels[tier]: return false
		points[i%3]+=n
		if i>=33: keys+=1
	return keys<=1 and spent(v)<lvl
func bonuses(h):
	var a=[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.]
	h.spec=-1
	for i in h.tal.size():
		if not h.tal[i]: continue
		var b=h.id*3+i%3
		if i>=33: h.spec=b
		else:
			var k=int(tree.branches[b].nodes[int(i/3)])
			a[k]+=h.tal[i]*tree.rate[k]*.01
	if h.has("options"):
		for j in h.slots:
			if d.abilities[h.id*12+j].cd>0: continue
			for kind in paths.choices[h.id*12+j]:
				var value=option(h,j,kind)
				if kind!="income": a[{"strength":6,"armor":4,"speed":2,"crit":3,"vital":1}[kind]]+=value
	h.mods=a
	return a
func item_base(v):
	return v.base*(1+v.plus*(.02 if v.slot>=7 else .03))

func refresh(h):
	var mods=bonuses(h)
	var b=d.heroes[h.id].stats
	var k=scale_at(h.lvl)
	h.unique=false
	var a=[]
	a.resize(AFFIX.size())
	a.fill(0.)
	var shield=false
	var weap=[]
	for uid in h.eq.values():
		var v=s.items[uid]
		if v.get('unique',false): h.unique=true
		var n=item_base(v)
		if v.slot==1 and h.id==4: shield=true
		if v.slot<2 and not (v.slot==1 and h.id==4): weap.append(n)
		elif v.slot<7: a[2]+=n
		else: a[0]+=n
		for aff in v.aff: a[aff[0]]+=aff[2]
	var power=0.
	for value in weap: power+=value/weap.size()
	h.attributes=a.slice(12,17)
	h.physical=(b[1]*k+power+a[0]+a[12]+a[17])*(1+mods[6])
	h.magical=(b[1]*k+power+a[0]+a[15]+a[18])*(1+mods[6])
	h.power=h.magical if h.id in [3,5] else h.physical
	h.crit_mult=rules.critBase+a[8]
	h.raw_cd=a[9]
	h.cdr=minf(rules.caps[2],a[9])
	h.double_hit=minf(rules.caps[0],a[10])
	h.triple_hit=minf(rules.caps[1],a[11])
	h.capacity=100.+a[19]+2*a[16]
	h.energy=minf(h.energy,h.capacity)
	h.wisdom=.003*a[16]
	h.resist=(14 if h.id==4 else 8)*k+a[20]
	h.maximum=(b[0]*k+a[1]+5*a[14])*(1+mods[1])
	h.hp=min(h.maximum,h.hp)
	h.armor=(b[2]*k+a[2]+.5*a[14])*(1+mods[4])
	h.speed=a[3]+mods[2]+.003*a[13]
	h.crit=b[4]+a[4]+mods[3]+.002*a[13]
	h.block=minf(.75,a[21]+(.15 if shield else 0.))
	h.inc=a[5]+mods[0]
	h.gold=a[6]+(option(h,10,'income') if h.id==2 and 10 in h.slots else 0.)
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

func master_bonus(kind):
	return s.master_bonuses[kind] if "master_bonuses" in s else 0.

func mastery_cost(rank):
	var cfg=balance.mastery
	return roundi(d.xp[99]*cfg.fraction*pow(cfg.growth,rank))

func advance_mastery(h):
	var rank=h.get("mastery",0)
	while rank<balance.mastery.limit:
		var cost=mastery_cost(rank)
		if h.xp<cost: break
		h.xp-=cost
		rank+=1
	h.mastery=rank

func choose_mastery(h,kind):
	if kind<0 or kind>=3 or h.lvl<100: return false
	var picks=h.get("master_picks",[])
	if (picks.size()+1)*balance.mastery.interval>h.get("mastery",0): return false
	picks.append(kind)
	h.master_picks=picks
	if not s.has("master_bonuses"): s.master_bonuses=[0.,0.,0.]
	s.master_bonuses[kind]=maxf(master_bonus(kind),picks.count(kind)*balance.mastery.bonuses[kind])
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
	if h.lvl==100: advance_mastery(h)
	var median=0.
	if h.lvl>=30 and h.slots.size()>1:
		var list=h.slots.map(func(i):return h.rank.get(i,1))
		list.sort()
		median=(list[int((list.size()-1)/2)]+list[int(list.size()/2)])*.5
	for j in h.slots:
		if h.rank.get(j,1)>=20: continue
		h.practice[j]=h.practice.get(j,0)+20*m*(1.+master_bonus(1))*(2 if median-h.rank.get(j,1)>=5 else 1)
		var r=h.rank.get(j,1)
		while r<20 and h.practice[j]>=roundi(6000*pow(1.19,r-1)):
			h.practice[j]-=roundi(6000*pow(1.19,r-1))
			r+=1
		h.rank[j]=r

func salvage_gold(v):
	return maxi(1,floori(.2*roundi(5*scale_at(v.lvl)*(1<<v.q))))
func valuable(v):
	return v.q>=3 or v.get("unique",false) or v.has("set_id")
func protected(v):
	return v.locked or (valuable(v) and not v.get("allow_salvage",false))
func preview(ids):
	var out={"ids":[],"gold":0,"ore":[0,0],"rarity":[0,0,0,0,0],"skip":0}
	var seen={}
	var equipped={}
	for h in s.heroes.values():
		for uid in h.eq.values(): equipped[uid]=true
	for uid in ids:
		if seen.has(uid): continue
		seen[uid]=true
		var v=s.items.get(uid)
		if not v or protected(v) or uid in equipped:
			out.skip+=1
			continue
		out.ids.append(uid)
		out.gold+=salvage_gold(v)
		out.ore[clampi(int((v.lvl-1)/10),0,out.ore.size()-1)]+=int(balance.materials[v.q])
		out.rarity[v.q]+=1
	return out
func dismantle(plan):
	if not plan.ids: return false
	var actual=preview(plan.ids)
	if actual.skip or actual.gold!=plan.gold or actual.ore!=plan.ore or actual.rarity!=plan.rarity: return false
	for uid in actual.ids:
		s.items.erase(uid)
		dirty(uid)
	s.gold+=actual.gold
	for i in 2: s.ore[i]+=actual.ore[i]
	s.transaction=s.get("transaction",0)+1
	return true
