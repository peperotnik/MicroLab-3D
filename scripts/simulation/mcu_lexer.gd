class_name McuLexer
extends RefCounted
## Splits a sketch into tokens for McuCompiler. A piece of text that is no token becomes a BAD token whose
## value explains the problem, so it is only reported when the compiler gets there.

enum Token { NUMBER, CHAR, WORD, STRING, OP, BAD, END }

const ESCAPES: Dictionary = {
	"n": "\n", "r": "\r", "t": "\t", "\"": "\"", "'": "'", "\\": "\\",
}
const MAX_ASCII: int = 127

## The last group catches every character no other group takes, so the matches have no gaps.
const TOKEN_PATTERN: String = (
	"(?<space>\\s+|//[^\\n]*|/\\*[\\s\\S]*?\\*/)"
	+ "|(?<number>0[xX][0-9a-fA-F]+[uUlL]*|0[bB][01]+[uUlL]*"
	+ "|(?:\\d+\\.\\d*|\\.\\d+|\\d+)(?:[eE][+-]?\\d+)?[uUlLfF]*)"
	+ "|(?<word>[A-Za-z_]\\w*)"
	+ "|(?<string>\"(?:[^\"\\\\\\n]++|\\\\.)*+\")"
	+ "|(?<char>'(?:[^'\\\\\\n]++|\\\\.)*+')"
	+ "|(?<bad>/\\*)"
	+ "|(?<op><<=|>>=|\\+\\+|--|<<|>>|[-+*/%=!<>&|^]=|&&|\\|\\||::|[-+*/%=!<>&|^~(){}\\[\\];:,.])"
	+ "|(?<other>[\\s\\S])"
)
## Words that only tell a real compiler where to put a function, as in `void IRAM_ATTR onPress()`.
const IGNORED_WORDS: PackedStringArray = ["IRAM_ATTR", "ICACHE_RAM_ATTR"]
const MAX_INT_LITERAL: int = 0xFFFFFFFF
const MAX_BINARY_DIGITS: int = 32

var kinds: Array[Token] = []
## Text of words and operators, value of literals, problem of bad tokens.
var values: Array = []
## 1-based line of each token.
var lines := PackedInt32Array()


func _init(code: String) -> void:
	var line: int = 1
	for found: RegExMatch in RegEx.create_from_string(TOKEN_PATTERN).search_all(code):
		var text: String = found.get_string()
		if not found.get_string("space").is_empty():
			line += text.count("\n")
		elif not found.get_string("number").is_empty():
			_add_number(text, line)
		elif not found.get_string("word").is_empty():
			if not IGNORED_WORDS.has(text):
				_add(Token.WORD, text, line)
		elif not found.get_string("string").is_empty():
			_add_string(text, line)
		elif not found.get_string("char").is_empty():
			_add_char(text, line)
		elif not found.get_string("op").is_empty():
			_add(Token.OP, text, line)
		else:
			_add(Token.BAD, _describe_bad(text), line)
	_add(Token.END, tr("the end of the sketch"), line)


func _add(kind: Token, value: Variant, line: int) -> void:
	kinds.append(kind)
	values.append(value)
	lines.append(line)


func _add_number(text: String, line: int) -> void:
	var lower: String = text.to_lower()
	if lower.begins_with("0b"):
		_add_binary(text, lower.rstrip("ul").substr(2), line)
		return
	var is_hex: bool = lower.begins_with("0x")
	var digits: String = lower.rstrip("ul") if is_hex else lower.rstrip("ulf")
	if not is_hex and (lower.ends_with("f") or digits.contains(".") or digits.contains("e")):
		_add(Token.NUMBER, digits.to_float(), line)
		return
	if not is_hex and digits.length() > 1 and digits.begins_with("0"):
		_add(Token.BAD, tr("Octal numbers are not supported: remove the leading 0"), line)
		return
	# Longer digit strings could overflow the conversion itself
	var value: int = MAX_INT_LITERAL + 1
	if digits.length() <= 10:
		value = digits.hex_to_int() if is_hex else digits.to_int()
	if value > MAX_INT_LITERAL:
		_add_too_large(text, line)
	else:
		_add(Token.NUMBER, value, line)


func _add_binary(text: String, digits: String, line: int) -> void:
	if digits.lstrip("0").length() > MAX_BINARY_DIGITS:
		_add_too_large(text, line)
	else:
		_add(Token.NUMBER, digits.bin_to_int(), line)


func _add_too_large(text: String, line: int) -> void:
	_add(Token.BAD, tr("Number %s is too large") % text, line)


func _add_string(text: String, line: int) -> void:
	var value: String = ""
	var i: int = 1
	while i < text.length() - 1:
		if text[i] == "\\":
			i += 1
			if not ESCAPES.has(text[i]):
				_add_unknown_escape(text[i], line)
				return
			value += ESCAPES[text[i]]
		else:
			value += text[i]
		i += 1
	_add(Token.STRING, value, line)


## A character is a number: its ASCII code.
func _add_char(text: String, line: int) -> void:
	var inner: String = text.substr(1, text.length() - 2)
	var is_escape: bool = inner.length() == 2 and inner[0] == "\\"
	if inner.is_empty():
		_add(Token.BAD, tr("There is no character between the quotes"), line)
	elif is_escape and inner[1] == "0":
		_add(Token.CHAR, 0, line)
	elif is_escape and not ESCAPES.has(inner[1]):
		_add_unknown_escape(inner[1], line)
	elif is_escape:
		_add(Token.CHAR, (ESCAPES[inner[1]] as String).unicode_at(0), line)
	elif inner.length() > 1:
		_add(Token.BAD, tr("Single quotes hold one character: use double quotes for text"), line)
	elif inner.unicode_at(0) > MAX_ASCII:
		_add(Token.BAD, tr("'%s' is not an ASCII character: use a String") % inner, line)
	else:
		_add(Token.CHAR, inner.unicode_at(0), line)


func _add_unknown_escape(escaped: String, line: int) -> void:
	_add(Token.BAD, tr("Unknown escape sequence \\%s") % escaped, line)


func _describe_bad(text: String) -> String:
	match text:
		"/*":
			return tr("Comment is never closed: missing */")
		"\"":
			return tr("Text is missing its closing quote")
		"'":
			return tr("Character is missing its closing quote")
		"#":
			return tr("# is only allowed at the start of a line")
		"?":
			return tr("Operator %s is not supported") % text
	return tr("Unexpected character %s") % text
