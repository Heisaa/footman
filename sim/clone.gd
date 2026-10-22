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


static func of_match(m: SimMatch) -> SimMatch:
	return _copy(m, {})


## The whole state as one hash: every script variable of every object the
## match reaches, in the order `of_match` walks them, and which of them are the
## same object. Two matches with equal fingerprints are the same match to the
## bit, whatever either does next; a field the copy missed differs here at
## once, where playing on would show it only when it came to matter.
static func fingerprint(m: SimMatch) -> String:
	var out := PackedStringArray()
	_print(m, {}, out)
	return "".join(out).sha256_text()


static func _print(v: Variant, seen: Dictionary, out: PackedStringArray) -> void:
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
					_print(o.get(prop["name"]), seen, out)
			out.append("}")
		TYPE_ARRAY:
			out.append("[")
			for e in v:
				_print(e, seen, out)
			out.append("]")
		TYPE_DICTIONARY:
			out.append("(")
			for k in v:
				_print(k, seen, out)
				out.append(":")
				_print(v[k], seen, out)
			out.append(")")
		_:
			out.append(var_to_str(v) + ";")


static func _copy(v: Variant, seen: Dictionary) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			return _copy_object(v, seen)
		TYPE_ARRAY:
			# `duplicate` keeps a typed array's type; the elements are then copied in
			# place.
			var a: Array = (v as Array).duplicate(false)
			for i in a.size():
				a[i] = _copy(a[i], seen)
			return a
		TYPE_DICTIONARY:
			var src: Dictionary = v
			var d: Dictionary = src.duplicate(false)
			d.clear()
			for k in src:
				d[_copy(k, seen)] = _copy(src[k], seen)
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


static func _copy_object(o: Object, seen: Dictionary) -> Object:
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
			c.set(name, _copy(o.get(name), seen))
	return c
