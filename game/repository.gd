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
	locked=true
	return true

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

func hash_data(bytes):
	var sha=HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(bytes)
	return sha.finish()

func read_slot(slot,full=true):
	warning=''
	var files=generations(slot)
	for f in files:
		var state=read_file(root+f)
		if not state: continue
		if full and "pages" in state:
			state.items={}
			var invalid=false
			for chunk in state.pages.values():
				var part=read_file(root+chunk)
				if not part or part.get("id","")!=chunk:
					invalid=true
					break
				state.items.merge(part.items)
			if invalid or state.items.size()!=state.item_count: continue
		if state.save_schema_version!=1:
			warning="Другая версия профиля. Запись запрещена."
			return {}
		if f!=files[0]: warning="Загружена резервная копия"
		return state
	if files: warning="Все копии повреждены. Запись запрещена."
	return {}

func write(slot,state,now):
	var dir=ProjectSettings.globalize_path(root)
	if DirAccess.make_dir_recursive_absolute(dir)!=OK: return false
	var files=generations(slot)
	var num=1 if not files else int(files[0].get_slice("-",1).get_slice(".",0))+1
	var dst=root+("%d-%016d.save"%[slot,num])
	var tmp=dst+".tmp"
	var record=state.duplicate()
	record.pages=state.get("pages",{}).duplicate()
	record.item_count=state.items.size()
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
