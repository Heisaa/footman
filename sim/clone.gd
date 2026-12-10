class_name SimClone
extends RefCounted
## A match copied whole, so it can be played on from the same tick more than
## once: a switch off and on from one real moment, a harvested situation
## exactly as the match had it, a rewind that does not re-simulate from the
## kick-off.
##
## Generic rather than written per class: every script variable of every object
## the match reaches, copied deep, each object once so whatever was shared
## stays shared and the copy shares nothing with the original. A field added
## tomorrow is copied without anyone remembering to. What makes it possible is
## the rule that match state lives on the context and never in a static
## (`docs/INVARIANTS.md`): a static is outside the copy, and `test_clone`
## plays the copy and the original on and compares them event for event, so a
## state that has crept into one shows up there.
##
## Value types and packed arrays are copied as values. An object with no
## script, or a Callable, is an error: neither is match state.
##
## A dictionary held in two places is one dictionary in the copy too. The
## open shot (`SimContext.active_shot`) is its own event in the log, and what
## the referee writes on the one is read off the other: copied as two, a
## clone taken with a shot in the air logged that shot without its fate.


static func of_match(m: SimMatch) -> SimMatch:
	return _copy(m, {}, {})


## The record of a dictionary already met on a walk, or a new one: `[the
## dictionary, what the walk made of it]`, the second null until the walk
## sets it. A dictionary has no id to key on, so those met are kept by the
## hash of their content and told apart by `is_same`.
static func _met(d: Dictionary, dicts: Dictionary) -> Array:
	var bucket: Array = dicts.get_or_add(hash(d), [])
	for slot in bucket:
		if is_same(slot[0], d):
			return slot
	var made := [d, null]
	bucket.append(made)
	return made


## The match as bytes, for a file: the same walk as `of_match`, each object
## once in a table and every reference to it an index, so sharing survives
## the trip. `from_bytes` gives back a match whose `fingerprint` is the
## original's. Only for the build that wrote it: a field renamed or added
## since reads back wrong or not at all, which is the caller's to key on.
static func to_bytes(m: SimMatch) -> PackedByteArray:
	var table: Array = []
	var dict_table: Array = []
	_encode(m, {}, table, {}, dict_table)
	var raw := var_to_bytes([table, dict_table])
	var out := PackedByteArray()
	out.resize(8)
	out.encode_u64(0, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return out


static func from_bytes(bytes: PackedByteArray) -> SimMatch:
	var size := bytes.decode_u64(0)
	var both: Array = bytes_to_var(bytes.slice(8).decompress(size, FileAccess.COMPRESSION_ZSTD))
	var table: Array = both[0]
	var dict_table: Array = both[1]
	var made: Array[Object] = []
	for entry in table:
		made.append(_script_at(entry[0]).new())
	var made_dicts: Array = []
	made_dicts.resize(dict_table.size())
	for i in table.size():
		var fields: Array = table[i][1]
		for f in range(0, fields.size(), 2):
			var name: String = fields[f]
			made[i].set(name, _decode(fields[f + 1], made, dict_table, made_dicts, made[i].get(name)))
	return made[0]


const _OBJ := "\u0001o"
const _ARR := "\u0001a"
const _DICT := "\u0001d"


## Objects go to `table` and dictionaries to `dict_table`, each once, and
## every reference to either is its index.
static func _encode(v: Variant, seen: Dictionary, table: Array, dicts: Dictionary, dict_table: Array) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			var o: Object = v
			if o == null:
				return null
			var id := o.get_instance_id()
			if seen.has(id):
				return [_OBJ, seen[id]]
			var index := table.size()
			seen[id] = index
			var script: Script = o.get_script()
			if script == null or script.resource_path == "":
				push_error("SimClone: cannot write a %s" % o.get_class())
				return null
			var fields: Array = []
			table.append([script.resource_path, fields])
			for prop in o.get_property_list():
				if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
					fields.append(prop["name"])
					fields.append(_encode(o.get(prop["name"]), seen, table, dicts, dict_table))
			return [_OBJ, index]
		TYPE_ARRAY:
			var a: Array = v
			var out: Array = []
			for e in a:
				out.append(_encode(e, seen, table, dicts, dict_table))
			var typed_script: Script = a.get_typed_script()
			return [_ARR, a.get_typed_builtin(), a.get_typed_class_name(),
				typed_script.resource_path if typed_script != null else "", out]
		TYPE_DICTIONARY:
			var slot := _met(v, dicts)
			if slot[1] != null:
				return [_DICT, slot[1]]
			var index := dict_table.size()
			slot[1] = index
			dict_table.append(null)
			var pairs: Array = []
			for k in v:
				pairs.append(_encode(k, seen, table, dicts, dict_table))
				pairs.append(_encode(v[k], seen, table, dicts, dict_table))
			dict_table[index] = pairs
			return [_DICT, index]
	return v


## `like` is the field's value in a fresh object, which carries a typed
## array's element type when the encoding's own is the script's path.
static func _decode(v: Variant, made: Array[Object], dict_table: Array, made_dicts: Array, like: Variant = null) -> Variant:
	if typeof(v) != TYPE_ARRAY:
		return v
	var a: Array = v
	if a.size() == 2 and typeof(a[0]) == TYPE_STRING and a[0] == _OBJ:
		return made[int(a[1])]
	if a.size() == 2 and typeof(a[0]) == TYPE_STRING and a[0] == _DICT:
		var index := int(a[1])
		if made_dicts[index] != null:
			return made_dicts[index]
		var d: Dictionary = (like as Dictionary).duplicate(false) if like is Dictionary else {}
		d.clear()
		# Before its contents, so a second reference met while they are read
		# finds it, whichever of the two the table reaches first.
		made_dicts[index] = d
		var pairs: Array = dict_table[index]
		for i in range(0, pairs.size(), 2):
			d[_decode(pairs[i], made, dict_table, made_dicts)] = _decode(pairs[i + 1], made, dict_table, made_dicts)
		return d
	if a.size() == 5 and typeof(a[0]) == TYPE_STRING and a[0] == _ARR:
		var plain: Array = []
		for e in a[4]:
			plain.append(_decode(e, made, dict_table, made_dicts))
		var builtin: int = a[1]
		if builtin == TYPE_NIL:
			return plain
		var script: Variant = _script_at(a[3]) if a[3] != "" else null
		return Array(plain, builtin, a[2], script)
	return v


static var _scripts := {}


static func _script_at(path: String) -> Script:
	if not _scripts.has(path):
		_scripts[path] = load(path)
	return _scripts[path]


## The whole state as one hash: every script variable of every object the
## match reaches, in the order `of_match` walks them, and which of them are the
## same object. Two matches with equal fingerprints are the same match to the
## bit, whatever either does next; a field the copy missed differs here at
## once, where playing on would show it only when it came to matter.
static func fingerprint(m: Object) -> String:
	var out := PackedStringArray()
	_print(m, {}, out, {}, [0])
	return "".join(out).sha256_text()


## `count` is a one-element array: how many dictionaries the walk has met.
static func _print(v: Variant, seen: Dictionary, out: PackedStringArray, dicts: Dictionary, count: Array) -> void:
	match typeof(v):
		TYPE_OBJECT:
			var o: Object = v
			if o == null:
				out.append("null;")
				return
			var id := o.get_instance_id()
			if seen.has(id):
				out.append("@%d;" % seen[id])
				return
			seen[id] = seen.size()
			var script: Script = o.get_script()
			out.append("{%s " % (script.resource_path if script != null else o.get_class()))
			for prop in o.get_property_list():
				if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
					out.append("%s=" % prop["name"])
					_print(o.get(prop["name"]), seen, out, dicts, count)
			out.append("}")
		TYPE_ARRAY:
			out.append("[")
			for e in v:
				_print(e, seen, out, dicts, count)
			out.append("]")
		TYPE_DICTIONARY:
			# Which of them are the same dictionary is state, as it is for
			# objects: a second meeting prints the first one's number.
			var slot := _met(v, dicts)
			if slot[1] != null:
				out.append("@d%d;" % slot[1])
				return
			slot[1] = count[0]
			count[0] += 1
			out.append("(")
			for k in v:
				_print(k, seen, out, dicts, count)
				out.append(":")
				_print(v[k], seen, out, dicts, count)
			out.append(")")
		_:
			out.append(var_to_str(v) + ";")


static func _copy(v: Variant, seen: Dictionary, dicts: Dictionary) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			return _copy_object(v, seen, dicts)
		TYPE_ARRAY:
			# `duplicate` keeps a typed array's type; the elements are then copied in
			# place.
			var a: Array = (v as Array).duplicate(false)
			for i in a.size():
				a[i] = _copy(a[i], seen, dicts)
			return a
		TYPE_DICTIONARY:
			var src: Dictionary = v
			var slot := _met(src, dicts)
			if slot[1] != null:
				return slot[1]
			var d: Dictionary = src.duplicate(false)
			d.clear()
			slot[1] = d
			for k in src:
				d[_copy(k, seen, dicts)] = _copy(src[k], seen, dicts)
			return d
		TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, \
				TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY, \
				TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY, \
				TYPE_PACKED_VECTOR4_ARRAY:
			return v.duplicate()
		TYPE_CALLABLE, TYPE_SIGNAL:
			push_error("SimClone: a %s is not match state" % type_string(typeof(v)))
			return v
	return v


static func _copy_object(o: Object, seen: Dictionary, dicts: Dictionary) -> Object:
	if o == null:
		return null
	var id := o.get_instance_id()
	if seen.has(id):
		return seen[id]
	var script: Script = o.get_script()
	if script == null:
		push_error("SimClone: a %s has no script and is not match state" % o.get_class())
		return o
	var c: Object = script.new()
	seen[id] = c
	for prop in o.get_property_list():
		if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: String = prop["name"]
			c.set(name, _copy(o.get(name), seen, dicts))
	return c
