extends RefCounted
const Model=preload("res://combat.gd")
var model=Model.new()
var before
var done=0
var total=0
var until=0

func begin(state,now,owned=false):
	# A freshly loaded profile has no other readers. Retain only the report inputs.
	before=state.duplicate() if owned else state
	if owned:
		before.erase("items")
		for key in ["counts","heroes","ore"]: before[key]=state[key].duplicate(true)
	until=now
	model.s=state if owned else state.duplicate(true)
	model.legacy=state.get("gear_revision",0)<4
	model.migrate_xp()
	total=0 if state.paused else 10*clampi(now-state.utc,0,86400)
	if total>0 and model.s.advance:
		model.route(min(model.s.zone,max(0,model.s.open-1)),false)
	done=0

func batch(steps=3000):
	var n=min(steps,total-done)
	model.run(n)
	done+=n
	if done<total: return false
	var s=model.s
	if model.legacy:
		model.legacy=false
		s.gear_revision=4
		for hero in s.heroes.values(): model.refresh(hero)
	if total>=100:
		var report={"duration":total/10.,"away":until-before.utc,"zone":s.zone,"gold":s.gold-before.gold,"ore":[],"xp":[],"gear":s.counts.gear-before.counts.gear,"kills":s.counts.kills-before.counts.kills,"wins":s.counts.wins-before.counts.wins,"losses":s.counts.deaths-before.counts.deaths,"boss":s.counts.boss-before.counts.boss,"rarity":[]}
		for id in s.party: report.xp.append([id,s.heroes[id].earned-before.heroes[id].earned,before.heroes[id].lvl,s.heroes[id].lvl])
		for i in 2: report.ore.append(s.ore[i]-before.ore[i])
		for i in 5: report.rarity.append(s.counts.rarity[i]-before.counts.rarity[i])
		var ids=[]
		for uid in range(before.serial,s.serial):
			if uid in s.items: ids.append(uid)
		ids.sort_custom(func(a,b):return s.items[a].q>s.items[b].q)
		report.best=ids.slice(0,6)
		s.last_report=report
		s.report=report
		s.job="%s-%s-%s"%[s.get("profile",0),before.utc,until]
	return true
