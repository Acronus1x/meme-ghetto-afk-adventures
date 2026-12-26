extends "res://items.gd"

func active(h,key):
	return h.buff.get(key,0)>s.tick

func has(id,j):
	return id in s.party and s.heroes[id].hp>0 and j in s.heroes[id].slots

func aura(j):
	if j not in s.totems or s.totems[j][0]<=s.tick or not has(5,j): return 0.
	return (1.15 if active(s.heroes[5],"awake") else 1.)*(1.+option(s.heroes[5],j,"aura"))

func crit(c):
	c=maxf(0.,c)
	return floori(c)+int(roll("combat")<c-floor(c))

func strikes(h):
	var p=h.get("triple_hit",0.)
	var both=p+h.get("double_hit",0.)
	if both<=0.: return 1
	var r=roll("combat")
	return 3 if r<p else 2 if r<both else 1

func hit(h,e,k,magic=false,extra=0.,periodic=false,area=false,basic=false,direct=false):
	if e.hp<=0: return 0.
	var count=strikes(h) if (basic or direct) and not periodic and not area else 1
	var result=0.
	for i in count:
		if e.hp<=0: break
		var n=single_hit(h,e,k,magic,extra,periodic,area,basic,i==0)
		if i==0: result=n
	return result

func single_hit(h,e,k,magic,extra,periodic,area,basic,primary):
	if e.hp<=0: return 0.
	var armor=(4*scale_at(e.lvl) if magic else e.armor)*(1.-.18*int(active(e,"crack") and not magic)-.18*aura(6))
	var tier=0 if periodic else crit(h.crit+extra)
	var add=h.inc+.12*int(active(h,"bless"))+.12*int(has(5,8))+.12*int(not magic and active(h,"cry"))+.25*int(active(h,"fury"))
	if h.id==1 and has(1,10) and (basic or area): add+=.1
	if h.id==2 and has(2,9) and h.combo>=6: add+=.1
	if "mods" in h: add+=h.mods[5 if basic else 7]+(h.mods[8] if e.tier else 0.)
	var attack=h.get("magical" if magic else "physical",h.power) if not periodic else h.power
	var value=attack*k*(1+add)*(1+tier*(h.get("crit_mult",1.75)-1.))*(1-min(.75,armor/(armor+80*scale_at(h.lvl))))
	if magic and h.id==5 and active(e,"curse"):
		if support: support.bonus+=min(value*1.15,e.hp)-min(value,e.hp)
		value*=1.15
	var done=min(value,e.hp)
	e.hp-=done
	if e.hit==s.tick:
		e.damage+=done
		e.crit=max(e.crit,tier)
	else:
		e.hit=s.tick
		e.damage=done
		e.crit=tier
	h.dmg+=done
	if primary and h.id==2 and h.get("unique",false): heal(h,h,done*.03)
	if e.hp<=0: reward(e)
	return done

func reward(_e):
	pass

# Session counters stay out of profiles and offline simulations.
var support={}
func reset_support():
	support={"heroes":{},"uptime":{},"totals":{},"curse":0,"bonus":0.,"any":0}
	for id in s.party:
		support.heroes[id]={"armor":0.,"block":0.,"barrier":0.,"evade":0.,"excess":0.}

func sample_support():
	if 5 not in s.party: return
	var any_active=false
	for j in s.totems:
		if aura(j):
			support.uptime[j]=support.uptime.get(j,0)+1
			any_active=true
	if any_active: support.any+=1
	for e in s.en:
		if e.hp>0 and e.get("enter",0)<=s.tick and active(e,"curse"):
			support.curse+=1
			break

func grant(unit,tag,expiry,source):
	if expiry<unit.buff.get(tag,0): return
	unit.buff[tag]=expiry
	if not unit.has("sources"): unit.sources={}
	unit.sources[tag]=source

func apply_slow(e,key):
	var strength=.10 if e.tier==3 else .25 if key==7 else .15
	var expiry=s.tick+(40 if key==7 else 30)
	if active(e,"slow") and strength<e.slow: return
	grant(e,"slow",expiry,key)
	e.slow=strength

func shield(t,power,ticks,source=57):
	if not active(t,"barrier"): t.shield=0.
	if power>=t.shield:
		if not t.has("sources"): t.sources={}
		t.sources.barrier=source
	t.shield=min(.6*t.maximum,max(t.shield,power))
	t.buff.barrier=max(t.buff.get("barrier",0),s.tick+ticks)

func heal(h,t,n):
	n*=1.+h.get("wisdom",0.)
	if "mods" in t: n*=1.+t.mods[10]
	var v=clampf(n,0.,maxf(0.,t.maximum-t.hp))
	if support and h.id in support.heroes: support.heroes[h.id].excess+=n-v
	h.heal+=v
	t.hp+=v
	t.healed=s.tick
	if h.id==3 and h.get("unique",false) and n>v: shield(t,min(.1*t.maximum,(n-v)*.2),50,203)

func lowest(prefer_guard=false,debuff=false):
	var t=null
	for id in s.party:
		var h=s.heroes[id]
		if h.hp<=0 or (debuff and not active(h,"weak")): continue
		if t==null or h.hp/h.maximum<t.hp/t.maximum: t=h
	# Never pass over a critically wounded ally for a healthier tank.
	if prefer_guard and t!=null and 4 in s.party and (not debuff or active(s.heroes[4],"weak")):
		var tank=s.heroes[4]
		var ratio=tank.hp/tank.maximum
		var rule=balance.guard_priority
		if tank.hp>0 and active(tank,"aggro") and ratio<rule.threshold and ratio<=t.hp/t.maximum+rule.margin and t.hp/t.maximum>=rule.critical:
			return tank
	return t

func team_buff(key,duration):
	for id in s.party:
		var h=s.heroes[id]
		if h.hp>0: grant(h,key,s.tick+duration,{"cry":14,"bless":43,"ward":45,"bastion":59}.get(key,-1))

func totems(alive):
	if not s.totems: return
	var h=s.heroes[5]
	for j in s.totems.keys():
		var a=s.totems[j]
		if not aura(j):
			s.totems.erase(j)
			continue
		if a[1]>s.tick: continue
		var strength=a[2]*(1.25 if active(h,"awake") else 1.)
		if j==3:
			var t=lowest()
			if t and t.hp<t.maximum*.9:
				var previous=h.heal
				heal(h,t,h.power*strength)
				if support: support.totals[j]=support.totals.get(j,0.)+h.heal-previous
				pulses[j]=[s.tick,t.id,[],0]
		elif j in [0,4,10]:
			var recipients=[]
			for e in alive.slice(0,{0:1,4:4,10:2}[j]):
				if e.hp>0: recipients.append(e.id)
				var amount=hit(h,e,strength,true,0.,true)
				h.totem_damage=h.get("totem_damage",0.)+amount
				if support: support.totals[j]=support.totals.get(j,0.)+amount
			if recipients: pulses[j]=[s.tick,-1,recipients,s.en.size()]
		a[1]+={0:12,3:20,4:18,10:15}.get(j,120)

var aims={}
var pulses={} # Visual events only, outside profile data.
func use(h,j,alive):
	var a=d.abilities[h.id*12+j]
	if a.cd<=0 or h.cd.get(j,0)>s.tick: return false
	var cost=skill_cost(h,j)
	if h.energy<cost: return false
	var delay=skill_delay(h,j)
	var k=skill_power(h,j)
	var duration=1.+option(h,j,"time")
	var key=h.id*12+j
	var t=lowest(key in [37,38,39]) if key in [37,38,39,41,45,47,54] else null
	var v=t.hp/t.maximum if t else 0.
	var ally=t.id if key in [37,38,39,54] else h.id if key in [17,30,32,41,43,45,47,52,57,59] else -1
	var victims=[]
	var limit=int(a.targets)
	if key==13 and h.get("unique",false): limit+=2
	match key:
		1,8:
			for e in alive.slice(0,limit):
				victims.append(e.id)
				apply_periodic(e,h.id,key,k/5,5,3 if key==1 else 1)
		5: h.buff.evade=s.tick+roundi(40*duration)
		6: grant(h,"haste",s.tick+roundi(67*duration),6)
		9:
			if h.combo<1: return false
			hit(h,alive[0],k*(1+.08*h.combo))
			h.combo=0
		14: team_buff("cry",roundi(60*duration))
		17: h.buff.parry=s.tick+roundi(30*duration)
		20: h.buff.fury=s.tick+roundi(60*duration)
		27: heal(h,h,min(h.maximum*.08,hit(h,alive[0],k)*.15))
		30: h.buff.steel=s.tick+roundi(50*duration)
		32:
			if h.hp>=h.maximum*.60: return false
			h.second_wind=[s.tick+10,4,h.maximum*.045*(1.+option(h,j,"life")),h.id]
		37,54:
			if v>=(.75 if key==37 else .5): return false
			heal(h,t,h.power*k)
		38:
			if v>=.85: return false
			t.hot=[s.tick+10,6,h.power*k/6,h.id]
		39:
			if v>=.7: return false
			shield(t,.15*t.maximum*(1.+option(h,j,"barrier")),50,39)
		41,47:
			var injured=0
			for id in s.party:
				var u=s.heroes[id]
				if u.hp>0 and u.hp<u.maximum*.75: injured+=1
			if key==41 and (v>=.5 if s.party.size()==1 else injured<2): return false
			if key==47 and v>=.45: return false
			for id in s.party:
				var u=s.heroes[id]
				if u.hp>0:
					heal(h,u,k*h.power)
					if key==47: shield(u,u.maximum*.08,40,47)
		42:
			var afflicted=lowest(true,true)
			if not afflicted: return false
			ally=afflicted.id
			afflicted.buff.erase("weak")
			var extra=option(h,j,"life")
			if extra>0: heal(h,afflicted,h.power*extra)
		43: team_buff("bless",roundi(80*duration))
		45:
			if v>.84 and alive[0].tier<2: return false
			team_buff("ward",roundi(50*duration))
		46:
			if h.get("res_used",false): return false
			for id in s.party:
				var u=s.heroes[id]
				if u.hp<=0:
					ally=id
					u.hp=u.maximum*(.3+option(h,j,"restore"))
					u.energy=min(u.get("capacity",100.),u.energy+100.*option(h,j,"focus"))
					h.res_used=true
					break
			if not h.get("res_used",false): return false
		50: grant(h,"aggro",s.tick+roundi(40*duration),50)
		52: h.buff.block=s.tick+roundi(50*duration)
		57:
			for id in s.party:
				var u=s.heroes[id]
				if u.hp>0: shield(u,.12*u.maximum*(1.+option(h,j,"barrier")),50)
		59: team_buff("bastion",roundi(50*duration))
		60,62,63,64,65,66,67,70:
			var order=h.slots.filter(func(i):return i in [0,2,3,4,5,6,7,10]).slice(0,totem_cap(h))
			if j not in order: return false
			for old in s.totems.keys():
				if old not in order: s.totems.erase(old)
			s.totems[j]=[s.tick+roundi(120*duration),s.tick,k]
		71:
			if not s.totems: return false
			h.buff.awake=s.tick+roundi(60*duration)
		_:
			for e in alive.slice(0,limit):
				victims.append(e.id)
				for i in int(a.hits):
					var mult=1.
					if key==35: mult+=h.combo*.03
					if key==23 and e==alive[0] and e.hp<.3*e.maximum: mult+=.2
					hit(h,e,k*mult,h.id>=3 and key!=49,.15 if key in [3,11] else 0.,false,limit>1,false,limit==1 and a.hits==1)
				if key==15: grant(e,"crack",s.tick+60,15)
				if key==25 and not e.tier: e.next+=4
				if key in [7,19,29]:
					apply_slow(e,key)
				if key==69: grant(e,"curse",s.tick+60,69)
	if key in [0,24,28]: h.combo=min(h.combo+1,5 if h.id==0 else 10)
	if key==49: grant(h,"aggro",s.tick+20,49)
	h.cd[j]=s.tick+max(5,roundi(10*delay))
	h.energy-=cost
	h.busy=s.tick+4
	h.action=s.tick
	h.last=j
	if key in [5,6,14,20,50,71]: ally=h.id
	aims[h.id]=[h.action,ally,alive[0].id,s.en.size(),victims]
	return true

func totem_cap(h):
	return 3+int(h.get("unique",false))+int(h.get("spec",-1)==15)
# Refresh duration without postponing an already scheduled pulse.
func apply_periodic(e,owner,key,power,count,cap=1):
	var matches=[]
	for effect in e.burn:
		if effect[0]==owner and effect[4]==key: matches.append(effect)
	var due=s.tick+10
	if matches.size()>=cap:
		var oldest=matches[0]
		due=mini(due,oldest[2])
		e.burn.erase(oldest)
	e.burn.append([owner,power,due,count,key])

func trigger(h,e,damage):
	var key=h.get("spec",-1)
	if key==2 and h.swings%7==0: h.energy=min(h.get("capacity",100.),h.energy+20)
	if key<0 or h.swings%3: return
	var ally=lowest(true) if key in [9,10] else null
	match key:
		0: hit(h,e,.85)
		1,13:
			var count=4 if key==1 else 5
			if e.hp>0:
				apply_periodic(e,h.id,100+key,.22,count)
		3: grant(e,"crack",s.tick+50,103)
		4:
			for i in 3: hit(h,e,.3)
		5,11,14:
			var tag={5:"haste",11:"bless",14:"ward"}[key]
			for id in s.party:
				var u=s.heroes[id]
				if u.hp>0: grant(u,tag,s.tick+20,100+key)
		6: h.combo=min(10,h.combo+2)
		7: heal(h,h,damage*.4)
		8:
			if not e.tier: e.next+=10
		9: heal(h,ally,h.power*.65)
		10: shield(ally,ally.maximum*.12,40,110)
		12: shield(h,h.maximum*.15,50,112)
		16:
			for id in s.party:
				var u=s.heroes[id]
				if u.hp>0: u.energy=min(u.get("capacity",100.),u.energy+8)
		17: grant(e,"curse",s.tick+60,117)
func strike(h,e):
	h.swings=h.get("swings",0)+1
	var damage=hit(h,e,1.,h.id in [3,5],0.,false,false,true)
	trigger(h,e,damage)
	if h.id==0 and h.swings%7==0:
		if has(0,10):
			for i in 6: hit(h,e,.15)
		if h.get("unique",false):
			for j in h.slots:
				if h.cd.get(j,0)>s.tick and d.abilities[j].k>0:
					h.cd[j]-=6.7
					break
	var speed=h.speed+.18*aura(5)+.25*int(active(h,"haste"))-.2*int(active(h,"weak"))
	if h.id==2: speed+=.02*floor(h.combo/2)+.08*int(has(2,2))
	h.next=max(h.next,s.tick-.99)+max(2.,10*d.heroes[h.id].stats[3]/(1+speed))
	h.energy=min(h.get("capacity",100.),h.energy+(5 if h.id==1 else 4))
	if h.id in [0,2]: h.combo=min(h.combo+1,5 if h.id==0 else 10)
	if h.action<s.tick-2:
		h.action=s.tick
		h.last=-1
		aims[h.id]=[h.action,-1,e.id,s.en.size(),[e.id]]

func suffer(t,e,n,magic):
	var row=support.heroes.get(t.id) if support else null
	if active(t,"evade") and roll("combat")<.2:
		if row: row.evade+=n
		t.prevented=t.get("prevented",0.)+n
		return
	var armor=t.get("resist",(14 if t.id==4 else 8)*scale_at(t.lvl)) if magic else t.armor
	armor*=1+.15*int(has(4,7))+.15*aura(2)+(.3*int(active(t,"steel"))+.05*int(t.id==2 and has(2,2)) if not magic else 0.)
	var dr=min(.75,armor/(armor+80*scale_at(e.lvl)))
	var extra=.15*int(active(t,"ward"))+.15*int(active(t,"steel"))+.25*int(active(t,"parry") and not magic)+(.4 if t.id==4 else .12)*int(active(t,"bastion"))
	var v=n*max(.15,(1-dr)*(1-extra))*(1-.12*aura(7))
	if row: row.armor+=n-v
	if roll("combat")<min(.75,t.block+.2*int(active(t,"block"))):
		if row: row.block+=v*.35
		v*=.65
		if t.id==4 and has(4,8) and t.get("counter",0)<=s.tick:
			hit(t,e,.6)
			t.counter=s.tick+10
		if t.get("unique",false) and t.id==4 and t.get("gift",0)<=s.tick:
			var u=lowest()
			shield(u,u.maximum*.06,30,204)
			t.gift=s.tick+30
	if active(t,"barrier"):
		var take=min(v,t.shield)
		if row: row.barrier+=take
		v-=take
		t.shield-=take
	t.prevented=t.get("prevented",0.)+max(0.,n-v)
	t.hp=max(0.,t.hp-v)
	t.hurt=s.tick
	if t.hp==0:
		s.log=d.foes[e.kind]+" → "+d.heroes[t.id].name+" • "+str(roundi(v))
		if t.id==5: s.totems.clear()
