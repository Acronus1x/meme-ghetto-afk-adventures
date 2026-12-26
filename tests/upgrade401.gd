extends SceneTree

# Executed by the actual previous and candidate Windows games, against an empty QA folder.
func _initialize():
	var data=OS.get_environment("APPDATA").replace("\\","/").simplify_path()
	if not data.contains("/qa/upgrade401/") or not data.ends_with("/data"):
		quit(2)
		return
	var repo=preload("res://repository.gd").new()
	if not repo.acquire(): return fail(repo.warning)
	var version=ProjectSettings.get_setting("application/config/version")
	var creating=OS.get_cmdline_user_args()[0]=="create"
	if creating and version!="0.3.17": return fail("Expected previous build")
	for slot in 5:
		var file=data+"/reference%d.bin"%slot
		if creating:
			if repo.generations(slot): return fail("Non-empty slot")
			var c=preload("res://combat.gd").new()
			c.create(slot,501+slot)
			var s=c.s
			s.profile=slot
			s.title="Тест "+str(slot+1)
			s.peak=100
			s.gold=999999
			for i in 6:
				if i!=slot and not c.hire(i): return fail("Hire")
			s.peak=20
			s.open=9
			for h in s.heroes.values():
				h.lvl=20
				s.items[h.eq[0]].plus=5
				c.refresh(h)
				h.hp=h.maximum
			c.route(7,false)
			for i in (100000 if slot==4 else 20): c.item(i%6,i%7,10,i%5)
			if not repo.write(slot,s,1700000000): return fail("Legacy write")
			c.run(36000)
			var stream=FileAccess.open(file,FileAccess.WRITE)
			stream.store_var(summary(s))
			stream.close()
		else:
			var old=repo.read_slot(slot)
			if old.get("save_schema_version")!=1: return fail("Unexpected schema")
			var job=preload("res://offline.gd").new()
			job.begin(old,1700003600)
			while not job.batch(): pass
			var state=job.model.s
			var expected=FileAccess.open(file,FileAccess.READ).get_var()
			var actual=summary(state)
			for k in expected:
				if expected[k]!=actual[k]: return fail("Mismatch slot %d field %s"%[slot,k])
			if not repo.write(slot,state,1700003600): return fail("Commit")
			var saved=repo.read_slot(slot)
			if saved.items!=state.items or saved.save_schema_version!=2: return fail("Reload")
			job.begin(saved,1700003600)
			if job.total!=0: return fail("Duplicate reward")
		print("SLOT_OK ",slot)
	print("UPGRADE_OK ",version)
	quit()

func summary(s):
	var heroes=[]
	for h in s.heroes.values(): heroes.append([h.id,h.eq,h.lvl,h.earned,h.xp,h.tal,h.energy,h.cd,h.rank,h.practice])
	return {"heroes":heroes,"items":s.items,"counts":s.counts,"gold":s.gold,"ore":s.ore,"tick":s.tick,"loot":s.loot,"combat":s.combat}

func fail(reason):
	push_error(reason)
	quit(1)
