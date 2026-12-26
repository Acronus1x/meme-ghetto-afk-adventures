extends RefCounted

var root="user://profiles/"
var warning=""
var locked=false
var exit_code=3

func acquire():
	if locked: return true
	var folder=ProjectSettings.globalize_path(root)
	var key="MGA_GUARD_"+str(OS.get_process_id())
	var status=OS.get_environment(key)
	OS.unset_environment(key)
	if status=="32":
		exit_code=2
		warning="Профиль занят. Закройте другую копию игры. Если её нет, проверьте, не удерживает ли другая программа файл "+OS.get_user_data_dir()+"/instance.lock"
		return false
	if status!="0":
		warning=("Не загрузился модуль защиты. Распакуйте весь архив, включая mga_guard.dll." if status=="" else "Не удалось открыть instance.lock. Код Windows %s. Проверьте права на папку %s"%[status,OS.get_user_data_dir()])
		return false
	var err=DirAccess.make_dir_recursive_absolute(folder)
	if err!=OK:
		warning="Не удалось создать каталог профилей %s (%s)"%[folder,error_string(err)]
		return false
	# Probe the actual save directory without opening any existing save for writing.
	var path=folder.path_join(".probe-"+Crypto.new().generate_random_bytes(16).hex_encode())
	var f=FileAccess.open(path,FileAccess.WRITE)
	if not f:
		warning="Нет доступа к записи в %s (%s)"%[folder,error_string(FileAccess.get_open_error())]
		return false
	f.store_8(42)
	f.flush()
	f.close()
	var check=FileAccess.open(path,FileAccess.READ)
	var valid=check!=null and check.get_length()==1 and check.get_8()==42
	if check: check.close()
	if DirAccess.remove_absolute(path)!=OK or not valid:
		warning="Не удалось проверить чтение, запись и удаление в "+folder
		return false
	for i in 5:
		if not recover_delete(i) or not backup_legacy(i):
			warning="Профиль %d: не удалось завершить очистку или проверить копию. Проверьте права на папку сохранений."%(i+1)
			return false
	locked=true
	return true

func identity(state,slot):
	return state.get("profile_id","legacy-"+str(slot))

func marker(slot):
	return root+"erase-"+str(slot)+".pending"

func backup_legacy(slot):
	var old=read_slot(slot,false)
	if not old or old.get("save_schema_version",1)!=1: return true
	var names=generations(slot)
	for f in names.duplicate():
		for page in read_file(root+f).get("pages",{}).values():
			if not page.is_valid_filename() or not page.begins_with("items-%d-"%slot): return false
			if page not in names: names.append(page)
	for name in names:
		var src=root+name
		var dst=root+"pre04-"+name
		var sha=FileAccess.get_sha256(src)
		if not sha: return false
		if FileAccess.file_exists(dst) and FileAccess.get_sha256(dst)==sha: continue
		if DirAccess.copy_absolute(src,dst)!=OK or FileAccess.get_sha256(dst)!=sha: return false
	return true

func request_delete(slot,id):
	if slot<0 or slot>=5 or not id: return false
	var state=read_slot(slot,false)
	if not state or identity(state,slot)!=id: return false
	var path=marker(slot)
	var f=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not f: return false
	f.store_string(id)
	f.flush()
	f.close()
	if FileAccess.get_file_as_string(path+".tmp")!=id: return false
	if DirAccess.rename_absolute(path+".tmp",path)!=OK: return false
	return recover_delete(slot)

func recover_delete(slot):
	if slot<0 or slot>=5: return false
	var path=marker(slot)
	if not FileAccess.file_exists(path): return true
	var id=FileAccess.get_file_as_string(path)
	var dir=DirAccess.open(root)
	if not dir or not id or (id!="legacy-"+str(slot) and (id.length()!=32 or not id.is_valid_hex_number())): return false
	var pattern=RegEx.new()
	pattern.compile("^(pre04-)?(%d-[0-9]{16}[.]save|items-%d-[0-9a-f]{64}[.]bin)([.]tmp)?$"%[slot,slot])
	for name in generations(slot):
		var data=read_file(root+name)
		if data and data.has("profile_id") and data.profile_id!=id: return false
	for name in dir.get_files():
		if pattern.search(name):
			if dir.is_link(name) or dir.remove(name)!=OK: return false
	for name in dir.get_files():
		if pattern.search(name): return false
	return DirAccess.rename_absolute(path,root+"deleted-"+id.sha256_text()+".done")==OK

func generations(slot):
	var names=[]
	var dir=DirAccess.open(root)
	if dir:
		for f in dir.get_files():
			if f.begins_with(str(slot)+"-") and f.ends_with(".save"): names.append(f)
	names.sort()
	names.reverse()
	return names

func read_file(path):
	var f=FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()<36: return {}
	var digest=f.get_buffer(32)
	var body=f.get_buffer(f.get_length()-32)
	if digest!=hash_data(body): return {}
	var data=bytes_to_var(body)
	if typeof(data)!=TYPE_DICTIONARY or not data.has("save_schema_version"): return {}
	return data

# External transfers have no page references. The destination allocates its own
# generation numbers, profile identity and item pages after confirmation.
func export_profile(slot,path):
	if slot not in range(5) or path.get_extension().to_lower()!="afk" or FileAccess.file_exists(path): return false
	var data=read_slot(slot)
	if not data: return false
	for field in ["pages","dirty","profile_id","profile","item_count"]: data.erase(field)
	data.transfer="MGA-04"
	var blob=var_to_bytes(data)
	var file=FileAccess.open(path,FileAccess.WRITE)
	if not file: return false
	file.store_buffer(hash_data(blob))
	file.store_buffer(blob)
	file.flush()
	file.close()
	return read_file(path).get("transfer","")=="MGA-04"

func transfer_data(path):
	if path.get_extension().to_lower()!="afk": return {}
	var data=read_file(path)
	if data.get("transfer")!="MGA-04" or data.save_schema_version not in [1,2]: return {}
	for field in ["pages","dirty","profile_id","profile","item_count"]:
		if field in data: return {}
	for field in ["items","heroes","counts","totems","report"]:
		if not data.get(field) is Dictionary: return {}
	for field in ["party","ore","en","lost"]:
		if not data.get(field) is Array: return {}
	if not data.get("title") is String or not data.get("utc") is int: return {}
	if data.get("zone") not in range(10) or data.get("open") not in range(11): return {}
	if data.party.is_empty() or data.party.size()>6 or data.ore.size()!=2: return {}
	var used={}
	for id in data.party:
		if id not in data.heroes or id in used: return {}
		used[id]=true
	used.clear()
	for id in data.heroes:
		var hero=data.heroes[id]
		if id not in range(6) or not hero is Dictionary or hero.get("id")!=id: return {}
		if not hero.get("eq") is Dictionary or hero.get("lvl") not in range(1,101): return {}
		for pos in hero.eq:
			var uid=hero.eq[pos]
			if pos not in range(10) or uid not in data.items or uid in used: return {}
			used[uid]=true
	if not data.get("serial") is int: return {}
	for uid in data.items:
		var v=data.items[uid]
		if not uid is int or uid<1 or uid>=data.serial or not v is Dictionary or v.get("uid")!=uid: return {}
		if v.get("slot") not in range(10) or v.get("q") not in range(5) or not v.get("aff") is Array: return {}
		for a in v.aff:
			if not a is Array or a.size()!=3 or a[0] not in range(22): return {}
	return data

func import_profile(slot,data):
	if slot not in range(5) or generations(slot) or FileAccess.file_exists(marker(slot)): return false
	if data.get("transfer")!="MGA-04": return false
	data.erase("transfer")
	data.profile=slot
	data.dirty={}
	for uid in data.items: data.dirty[int(uid/1024)]=true
	return write(slot,data,data.utc)

func hash_data(bytes):
	var sha=HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(bytes)
	return sha.finish()

func read_slot(slot,full=true):
	warning=''
	if FileAccess.file_exists(marker(slot)):
		warning="Очистка ещё не завершена"
		return {}
	var files=generations(slot)
	for f in files:
		var state=read_file(root+f)
		if not state: continue
		if full and "pages" in state:
			state.items={}
			var invalid=false
			for chunk in state.pages.values():
				if not chunk is String or not chunk.is_valid_filename() or not chunk.begins_with("items-%d-"%slot):
					invalid=true
					break
				var part=read_file(root+chunk)
				if not part or part.get("id","")!=chunk:
					invalid=true
					break
				state.items.merge(part.items)
			if invalid or state.items.size()!=state.item_count: continue
		if FileAccess.file_exists(root+"deleted-"+identity(state,slot).sha256_text()+".done"):
			warning="Профиль был удалён"
			return {}
		if state.save_schema_version not in [1,2]:
			warning="Другая версия профиля. Запись запрещена."
			return {}
		if f!=files[0]: warning="Загружена резервная копия"
		return state
	if files: warning="Все копии повреждены. Запись запрещена."
	return {}

func write_snapshot(slot,copy,now,total):
	var ok=write(slot,copy,now,total)
	# Release the detached item dictionaries on the worker too.
	copy.items.clear()
	return ok

func write(slot,state,now,total=-1):
	for chunk in state.get("pages",{}).values():
		if not chunk.begins_with("items-%d-"%slot):
			if total>=0: return false
			state.pages={}
			state.dirty={}
			state.erase("profile_id")
			for uid in state.items: state.dirty[int(uid/1024)]=true
			break
	if FileAccess.file_exists(marker(slot)): return false
	if not state.has("profile_id"): state.profile_id=Crypto.new().generate_random_bytes(16).hex_encode()
	if FileAccess.file_exists(root+"deleted-"+state.profile_id.sha256_text()+".done"): return false
	var dir=ProjectSettings.globalize_path(root)
	if DirAccess.make_dir_recursive_absolute(dir)!=OK: return false
	var files=generations(slot)
	var num=1 if not files else int(files[0].get_slice("-",1).get_slice(".",0))+1
	var dst=root+("%d-%016d.save"%[slot,num])
	var tmp=dst+".tmp"
	var record=state.duplicate()
	record.pages=state.get("pages",{}).duplicate()
	record.item_count=state.items.size() if total<0 else total
	record.erase("items")
	record.erase("dirty")
	for page in state.get("dirty",{}):
		var block={}
		for i in range(page*1024,(page+1)*1024):
			if i in state.items: block[i]=state.items[i]
		var name="items-%d-%s.bin"%[slot,hash_data(var_to_bytes(block)).hex_encode()]
		if not FileAccess.file_exists(root+name) or not read_file(root+name):
			var part=FileAccess.open(root+name+".tmp",FileAccess.WRITE)
			if not part: return false
			var data=var_to_bytes({"id":name,"items":block,"save_schema_version":1})
			part.store_buffer(hash_data(data))
			part.store_buffer(data)
			part.close()
			if not read_file(root+name+".tmp"): return false
			if DirAccess.rename_absolute(root+name+".tmp",root+name)!=OK: return false
		record.pages[page]=name
	var stream=FileAccess.open(tmp,FileAccess.WRITE)
	if not stream: return false
	record.save_schema_version=2 if record.get("gear_revision",0)>=4 else 1
	record.utc=now
	var bytes=var_to_bytes(record)
	stream.store_buffer(hash_data(bytes))
	stream.store_buffer(bytes)
	stream.flush()
	stream.close()
	if not read_file(tmp): return false
	if DirAccess.rename_absolute(tmp,dst)!=OK: return false
	state.utc=now
	state.pages=record.pages
	state.dirty={}
	var keep=record.pages.values()
	if files.size()>=4:
		for old in files.slice(0,3): keep.append_array(read_file(root+old).get("pages",{}).values())
		for old in files.slice(3):
			var unused=read_file(root+old).get("pages",{}).values()
			if DirAccess.remove_absolute(root+old)==OK:
				for name in unused:
					if name not in keep and name.begins_with("items-%d-"%slot) and name.is_valid_filename(): DirAccess.remove_absolute(root+name)
	return true
