extends SceneTree
const Model=preload("res://combat.gd")
func _init():
	var c=Model.new()
	assert(c.d.abilities.size()==72)
	for id in 6:
		for j in 12:
			c.create(id,77)
			var h=c.s.heroes[id]
			h.slots=[j]
			c.s.wave=6
			c.s.walk=0
			c.encounter()
			h.hp=30
			h.combo=5
			h.buff.weak=100
			if id==3 and j==10:
				c.s.peak=10
				c.s.gold=500
				c.hire(4)
				c.s.heroes[4].hp=0
			if id==5 and j==11:
				h.slots=[11,0]
				c.s.totems[0]=[120,0,1.]
			c.run(1)
			if c.d.abilities[id*12+j].cd>0 and not j in h.cd: print("miss ",id," ",j)
			c.run(80)
	print("skills checked")
	for size in range(1,7):
		c.create(0)
		c.s.peak=100
		c.s.gold=1000000
		for i in range(1,size): c.hire(i)
		for h in c.s.heroes.values():
			h.lvl=10
			c.refresh(h)
			h.hp=h.maximum
		c.s.open=4
		c.route(4,true)
		c.run(1800)
		print(size," open ",c.s.open," loss ",c.s.counts.deaths," loot ",c.s.counts.gear)
	for chance in [1.,1.5,2.,2.5,3.]:
		var value=0.
		for i in 10000: value+=c.crit(chance)
		assert(abs(value/10000-chance)<.03)
	print("crit OK")
	quit()
