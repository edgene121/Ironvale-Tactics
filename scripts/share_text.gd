extends RefCounted
## Data shared as one line of text: a prefix saying what it is, then the JSON
## in base64, so it survives being pasted into a chat or a forum.

const BASE64 := "^[A-Za-z0-9+/]+={0,2}$"


static func encode(prefix: String, source: Variant) -> String:
	return prefix + Marshalls.utf8_to_base64(JSON.stringify(source))


## The data in `text`, or null with the reason in `errors`. `what` names the
## kind of thing in the messages, as in "map".
static func decode(text: String, prefix: String, what: String, errors: Array[String]) -> Variant:
	var clean := text.strip_edges()
	if not clean.begins_with(prefix):
		errors.append("This is not a shared Ironvale %s." % what)
		return null
	var body := clean.trim_prefix(prefix)
	var parser := JSON.new()
	if body.length() % 4 != 0 or RegEx.create_from_string(BASE64).search(body) == null \
			or parser.parse(Marshalls.base64_to_utf8(body)) != OK:
		errors.append("The shared %s is damaged." % what)
		return null
	return parser.data
