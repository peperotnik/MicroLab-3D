class_name McuCompiler
extends RefCounted
## Compiles an Arduino-style C subset to bytecode for McuRuntime in one pass over the tokens.
## Only the first problem is reported, with its 1-based line.

enum Type { VOID, INT, FLOAT, BOOL, STRING }

enum Op {
	CONST,  ## push constants[arg]
	POP,
	DUP,
	LOAD_GLOBAL,  ## push globals[arg]
	LOAD_LOCAL,
	STORE_GLOBAL,  ## globals[arg] = top as Type arg2; the converted value stays on the stack
	STORE_LOCAL,
	BINARY,  ## arg = Bin
	NEGATE,
	NOT,
	CAST,  ## arg = Type
	JUMP,  ## arg = target
	JUMP_IF_FALSE,
	JUMP_IF_TRUE,
	CALL,  ## arg = function index
	RETURN,
	NATIVE,  ## arg = Native, arg2 = argument count
	STEP,  ## spends one unit of the budget; arg = line of the enclosing loop, or 0
	PASS_BEGIN,  ## around every call of loop()
	PASS_END,
}

enum Bin { ADD, SUB, MUL, DIV, MOD, EQ, NE, LT, LE, GT, GE }

enum Native {
	PIN_MODE,
	DIGITAL_WRITE,
	DIGITAL_READ,
	ANALOG_READ,
	ANALOG_WRITE,
	MILLIS,
	DELAY,
	MAP,
	SERIAL_BEGIN,
	SERIAL_PRINT,
	SERIAL_PRINTLN,
	OLED_CLEAR,
	OLED_PRINT,
	OLED_PRINTLN,
	DS18B20_READ_TEMP_C,
	SERVO_WRITE,
	HCSR04_READ_CM,
	OLED_DRAW_PIXEL,
	OLED_DRAW_LINE,
	OLED_DRAW_RECT,
	OLED_FILL_RECT,
	OLED_FILL_ROUND_RECT,
	OLED_DRAW_CIRCLE,
	OLED_FILL_CIRCLE,
	OLED_DISPLAY,
	MIN,
	MAX,
	RANDOM,
}

## Name -> [Native, fewest arguments, most arguments].
const NATIVES: Dictionary = {
	"pinMode": [Native.PIN_MODE, 2, 2],
	"digitalWrite": [Native.DIGITAL_WRITE, 2, 2],
	"digitalRead": [Native.DIGITAL_READ, 1, 1],
	"analogRead": [Native.ANALOG_READ, 1, 1],
	"analogWrite": [Native.ANALOG_WRITE, 2, 2],
	"millis": [Native.MILLIS, 0, 0],
	"delay": [Native.DELAY, 1, 1],
	"map": [Native.MAP, 5, 5],
	"Serial.begin": [Native.SERIAL_BEGIN, 1, 1],
	"Serial.print": [Native.SERIAL_PRINT, 1, 1],
	"Serial.println": [Native.SERIAL_PRINTLN, 0, 1],
	"oled.clear": [Native.OLED_CLEAR, 0, 0],
	"oled.print": [Native.OLED_PRINT, 2, 2],
	"oled.println": [Native.OLED_PRINTLN, 1, 1],
	"ds18b20.readTempC": [Native.DS18B20_READ_TEMP_C, 1, 1],
	"servo.write": [Native.SERVO_WRITE, 2, 2],
	"hcsr04.readCm": [Native.HCSR04_READ_CM, 2, 2],
	"oled.drawPixel": [Native.OLED_DRAW_PIXEL, 3, 3],
	"oled.drawLine": [Native.OLED_DRAW_LINE, 5, 5],
	"oled.drawRect": [Native.OLED_DRAW_RECT, 5, 5],
	"oled.fillRect": [Native.OLED_FILL_RECT, 5, 5],
	"oled.fillRoundRect": [Native.OLED_FILL_ROUND_RECT, 6, 6],
	"oled.drawCircle": [Native.OLED_DRAW_CIRCLE, 4, 4],
	"oled.fillCircle": [Native.OLED_FILL_CIRCLE, 4, 4],
	"oled.display": [Native.OLED_DISPLAY, 0, 0],
	"min": [Native.MIN, 2, 2],
	"max": [Native.MAX, 2, 2],
	"random": [Native.RANDOM, 1, 2],
}
## Built-in functions with everyday names. A sketch may use these names for its own functions and
## variables, as sketches written before they were built in do.
const REPLACEABLE_NATIVES: PackedStringArray = ["min", "max", "random"]

const CONSTANTS: Dictionary = {
	"true": true,
	"false": false,
	"HIGH": 1,
	"LOW": 0,
	"INPUT": 0,
	"OUTPUT": 1,
	"INPUT_PULLUP": 2,
	# Pixel colors, with the names that Adafruit's SSD1306 library uses
	"BLACK": 0,
	"WHITE": 1,
	"SSD1306_BLACK": 0,
	"SSD1306_WHITE": 1,
}

## Integers are 64-bit, so the longer C types behave like int.
const TYPES: Dictionary = {
	"void": Type.VOID,
	"int": Type.INT,
	"long": Type.INT,
	"unsigned": Type.INT,
	"float": Type.FLOAT,
	"bool": Type.BOOL,
	"String": Type.STRING,
}
const DEFAULTS: Dictionary = {
	Type.INT: 0, Type.FLOAT: 0.0, Type.BOOL: false, Type.STRING: "",
}
const KEYWORDS: PackedStringArray = [
	"if", "else", "for", "while", "break", "continue", "return", "const", "true", "false",
]
const UNSUPPORTED: PackedStringArray = [
	"switch", "case", "default", "do", "goto", "static", "volatile", "struct", "class", "enum",
	"typedef", "sizeof", "new", "delete", "auto",
]
const PRECEDENCE: Dictionary = {
	"||": 1, "&&": 2, "==": 3, "!=": 3, "<": 4, "<=": 4, ">": 4, ">=": 4,
	"+": 5, "-": 5, "*": 6, "/": 6, "%": 6,
}
const BINARY: Dictionary = {
	"+": Bin.ADD, "-": Bin.SUB, "*": Bin.MUL, "/": Bin.DIV, "%": Bin.MOD,
	"==": Bin.EQ, "!=": Bin.NE, "<": Bin.LT, "<=": Bin.LE, ">": Bin.GT, ">=": Bin.GE,
}
const ASSIGNMENTS: PackedStringArray = ["=", "+=", "-=", "*=", "/=", "%="]
const ESCAPES: Dictionary = {
	"n": "\n", "r": "\r", "t": "\t", "\"": "\"", "'": "'", "\\": "\\",
}

## The last group catches every character no other group takes, so the matches have no gaps.
const TOKEN_PATTERN: String = (
	"(?<space>\\s+|//[^\\n]*|/\\*[\\s\\S]*?\\*/)"
	+ "|(?<number>0[xX][0-9a-fA-F]+[uUlL]*"
	+ "|(?:\\d+\\.\\d*|\\.\\d+|\\d+)(?:[eE][+-]?\\d+)?[uUlLfF]*)"
	+ "|(?<word>[A-Za-z_]\\w*)"
	+ "|(?<string>\"(?:[^\"\\\\\\n]++|\\\\.)*+\")"
	+ "|(?<bad>/\\*)"
	+ "|(?<op>\\+\\+|--|[-+*/%=!<>]=|&&|\\|\\||[-+*/%=!<>(){};,.])"
	+ "|(?<other>[\\s\\S])"
)
const MAX_INT_LITERAL: int = 0xFFFFFFFF
## Nested blocks and expressions; keeps the parser's own recursion within Godot's limit.
const MAX_NESTING: int = 64

enum Token { NUMBER, WORD, STRING, OP, BAD, END }


class Program:
	extends RefCounted
	var ops := PackedInt32Array()
	var args := PackedInt32Array()
	var args2 := PackedInt32Array()
	var lines := PackedInt32Array()
	var constants: Array = []
	var global_count: int = 0
	var functions: Array[Function] = []


class Function:
	extends RefCounted
	var name: String = ""
	var type: Type = Type.VOID
	var params := PackedInt32Array()
	var local_count: int = 0
	## Address of the first instruction, or -1 while only calls have been seen.
	var entry: int = -1


class Variable:
	extends RefCounted
	var type: Type = Type.INT
	var slot: int = 0
	var is_global: bool = false
	var is_const: bool = false


class Loop:
	extends RefCounted
	var line: int = 0
	var break_jumps: Array[int] = []
	var continue_target: int = 0


var error_line: int = 0
var error_message: String = ""

var _pins: McuPinMap
var _program := Program.new()

var _kinds: Array[Token] = []
## Text of words and operators, value of literals, problem of bad tokens.
var _values: Array = []
var _token_lines := PackedInt32Array()
var _pos: int = 0

var _scopes: Array[Dictionary] = [{}]
var _loops: Array[Loop] = []
var _function: Function
var _function_index: Dictionary = {}
var _next_slot: int = 0
var _nesting: int = 0
## Calls are checked at the end, because a function may be defined below its first call:
## [function index, argument count, line].
var _calls: Array[Array] = []
## Names from REPLACEABLE_NATIVES that this sketch defines as functions, as a set.
var _replaced_natives: Dictionary = {}


## Returns the program, or null with `error_line` and `error_message` set.
func compile(code: String, pins: McuPinMap) -> Program:
	_pins = pins
	_tokenize(code)
	_find_replaced_natives()
	while not _at_end():
		_top_level()
	if not has_error():
		_check_functions()
	if has_error():
		return null
	_emit(Op.CALL, _get_function_index("setup"))
	_emit(Op.POP)
	var again: int = _emit(Op.PASS_BEGIN)
	_emit(Op.CALL, _get_function_index("loop"))
	_emit(Op.POP)
	_emit(Op.PASS_END)
	_emit(Op.JUMP, again)
	return _program


func has_error() -> bool:
	return not error_message.is_empty()


# ---------------------------------------------------------------------------
# Tokens
# ---------------------------------------------------------------------------
func _tokenize(code: String) -> void:
	var line: int = 1
	for found: RegExMatch in RegEx.create_from_string(TOKEN_PATTERN).search_all(code):
		var text: String = found.get_string()
		if not found.get_string("space").is_empty():
			line += text.count("\n")
		elif not found.get_string("number").is_empty():
			_add_number(text, line)
		elif not found.get_string("word").is_empty():
			_add_token(Token.WORD, text, line)
		elif not found.get_string("string").is_empty():
			_add_string(text, line)
		elif not found.get_string("op").is_empty():
			_add_token(Token.OP, text, line)
		else:
			_add_token(Token.BAD, _describe_bad(text), line)
	_add_token(Token.END, "the end of the sketch", line)


func _add_token(kind: Token, value: Variant, line: int) -> void:
	_kinds.append(kind)
	_values.append(value)
	_token_lines.append(line)


func _add_number(text: String, line: int) -> void:
	var lower: String = text.to_lower()
	var is_hex: bool = lower.begins_with("0x")
	var digits: String = lower.rstrip("ul") if is_hex else lower.rstrip("ulf")
	if not is_hex and (lower.ends_with("f") or digits.contains(".") or digits.contains("e")):
		_add_token(Token.NUMBER, digits.to_float(), line)
		return
	if not is_hex and digits.length() > 1 and digits.begins_with("0"):
		_add_token(Token.BAD, "Octal numbers are not supported: remove the leading 0", line)
		return
	# Longer digit strings could overflow the conversion itself
	var value: int = MAX_INT_LITERAL + 1
	if digits.length() <= 10:
		value = digits.hex_to_int() if is_hex else digits.to_int()
	if value > MAX_INT_LITERAL:
		_add_token(Token.BAD, "Number %s is too large" % text, line)
	else:
		_add_token(Token.NUMBER, value, line)


func _add_string(text: String, line: int) -> void:
	var value: String = ""
	var i: int = 1
	while i < text.length() - 1:
		if text[i] == "\\":
			i += 1
			if not ESCAPES.has(text[i]):
				_add_token(Token.BAD, "Unknown escape sequence \\%s" % text[i], line)
				return
			value += ESCAPES[text[i]]
		else:
			value += text[i]
		i += 1
	_add_token(Token.STRING, value, line)


static func _describe_bad(text: String) -> String:
	match text:
		"/*":
			return "Comment is never closed: missing */"
		"\"":
			return "Text is missing its closing quote"
		"'":
			return "Use double quotes for text"
		"#":
			return "Lines starting with # (#include, #define) are not supported"
		"[", "]":
			return "Arrays are not supported"
		"&", "|", "^", "~", "?", ":":
			return "Operator %s is not supported" % text
	return "Unexpected character %s" % text


func _at_end() -> bool:
	return _kinds[_pos] == Token.END


## True when the current token is this word or operator (text literals never match).
func _is(text: String, offset: int = 0) -> bool:
	var i: int = mini(_pos + offset, _kinds.size() - 1)
	return (_kinds[i] == Token.WORD or _kinds[i] == Token.OP) and _values[i] == text


func _is_word(offset: int = 0) -> bool:
	return _kinds[mini(_pos + offset, _kinds.size() - 1)] == Token.WORD


func _is_type(offset: int = 0) -> bool:
	return _is_word(offset) and TYPES.has(_values[_pos + offset])


func _line() -> int:
	return _token_lines[_pos]


func _advance() -> void:
	_pos = mini(_pos + 1, _kinds.size() - 1)


func _accept(text: String) -> bool:
	if not _is(text):
		return false
	_advance()
	return true


## A missing token is reported on the line it should have ended, not where the next one starts.
func _expect(text: String) -> void:
	if not _accept(text):
		_unexpected("Expected '%s' before %%s" % text, _token_lines[maxi(_pos - 1, 0)])


## Keeps the first error and skips to the end, which stops every parsing loop.
func _fail(message: String, line: int) -> void:
	if not has_error():
		error_message = message
		error_line = line
	_pos = _kinds.size() - 1


## Reports the current token. A token that is wrong by itself explains the problem better.
func _unexpected(message: String, line: int = _line()) -> void:
	var value: Variant = _values[_pos]
	if _kinds[_pos] == Token.BAD:
		_fail(value, _line())
	elif _is_word() and UNSUPPORTED.has(value):
		_fail("'%s' is not supported" % value, _line())
	elif _at_end():
		_fail(message % value, line)
	else:
		_fail(message % ("'%s'" % value), line)


func _expect_name() -> String:
	if not _is_word():
		_unexpected("Expected a name before %s")
		return ""
	var text: String = _values[_pos]
	if KEYWORDS.has(text) or UNSUPPORTED.has(text) or TYPES.has(text):
		_unexpected("%s cannot be used as a name")
		return ""
	_advance()
	return text


# ---------------------------------------------------------------------------
# Code output
# ---------------------------------------------------------------------------
## Returns the address of the new instruction.
func _emit(op: Op, arg: int = 0, arg2: int = 0, line: int = _line()) -> int:
	_program.ops.append(op)
	_program.args.append(arg)
	_program.args2.append(arg2)
	_program.lines.append(line)
	return _program.ops.size() - 1


func _emit_const(value: Variant, line: int = _line()) -> void:
	_program.constants.append(value)
	_emit(Op.CONST, _program.constants.size() - 1, 0, line)


func _here() -> int:
	return _program.ops.size()


func _patch(jump: int) -> void:
	_program.args[jump] = _here()


func _emit_step(line: int = _line()) -> void:
	_emit(Op.STEP, _loops.back().line if not _loops.is_empty() else 0, 0, line)


func _emit_load(variable: Variable, line: int) -> void:
	_emit(Op.LOAD_GLOBAL if variable.is_global else Op.LOAD_LOCAL, variable.slot, 0, line)


func _emit_store(variable: Variable, line: int) -> void:
	_emit(
		Op.STORE_GLOBAL if variable.is_global else Op.STORE_LOCAL,
		variable.slot, variable.type, line
	)


# ---------------------------------------------------------------------------
# Declarations
# ---------------------------------------------------------------------------
func _top_level() -> void:
	if _accept(";"):
		return
	var is_const: bool = _accept("const")
	if not _is_type():
		_unexpected_type()
		return
	var type: Type = _parse_type()
	if _is_word() and _is("(", 1):
		_parse_function(type)
	else:
		_parse_variables(type, is_const)


func _unexpected_type() -> void:
	if _is_word() and _is_word(1) and not UNSUPPORTED.has(_values[_pos]):
		_unexpected("Unknown type %s")
	else:
		_unexpected("Expected a variable or function before %s")


func _parse_type() -> Type:
	var text: String = _values[_pos]
	_advance()
	if text in ["unsigned", "long"]:
		while _is("long") or _is("int"):
			_advance()
	return TYPES[text]


## Everything after the type, up to and including the semicolon.
func _parse_variables(type: Type, is_const: bool) -> void:
	while not has_error():
		var line: int = _line()
		var var_name: String = _expect_name()
		if _function != null and _is("("):
			_fail("A function cannot start inside another one: is a '}' missing above?", line)
		if type == Type.VOID:
			_fail("A variable cannot be void", line)
		if _accept("="):
			_expression()
		elif is_const:
			_fail("Constant '%s' needs a value" % var_name, line)
		else:
			_emit_const(DEFAULTS.get(type), line)
		_emit_store(_declare(var_name, type, is_const, line), line)
		_emit(Op.POP)
		if not _accept(","):
			break
	_expect(";")


func _declare(var_name: String, type: Type, is_const: bool, line: int) -> Variable:
	var variable := Variable.new()
	variable.type = type
	variable.is_const = is_const
	variable.is_global = _function == null
	if _scopes.back().has(var_name) or (variable.is_global and _is_function(var_name)):
		_fail("'%s' is already defined" % var_name, line)
	if variable.is_global:
		variable.slot = _program.global_count
		_program.global_count += 1
	else:
		variable.slot = _next_slot
		_next_slot += 1
		_function.local_count = maxi(_function.local_count, _next_slot)
	_scopes.back()[var_name] = variable
	return variable


## Looks for `type name(`, because a function may be defined below its first call.
func _find_replaced_natives() -> void:
	for i: int in range(1, _kinds.size() - 1):
		if (
			_kinds[i] == Token.WORD and REPLACEABLE_NATIVES.has(_values[i])
			and _kinds[i - 1] == Token.WORD and TYPES.has(_values[i - 1])
			and _kinds[i + 1] == Token.OP and _values[i + 1] == "("
		):
			_replaced_natives[_values[i]] = true


func _is_native(text: String) -> bool:
	return NATIVES.has(text) and not _replaced_natives.has(text)


func _is_function(text: String) -> bool:
	return (
		(NATIVES.has(text) and not REPLACEABLE_NATIVES.has(text))
		or (
			_function_index.has(text)
			and _program.functions[_function_index[text]].entry >= 0
		)
	)


func _get_function_index(text: String) -> int:
	if not _function_index.has(text):
		var function := Function.new()
		function.name = text
		_function_index[text] = _program.functions.size()
		_program.functions.append(function)
	return _function_index[text]


func _parse_function(type: Type) -> void:
	var line: int = _line()
	var function_name: String = _expect_name()
	_expect("(")
	var param_names: PackedStringArray = []
	var param_types := PackedInt32Array()
	var has_params: bool = not _is(")")
	while has_params:
		_accept("const")
		if not _is_type():
			_unexpected("Expected a parameter type before %s")
			return
		param_types.append(_parse_type())
		param_names.append(_expect_name())
		if param_types[-1] == Type.VOID:
			_fail("A parameter cannot be void", line)
		has_params = _accept(",")
	_expect(")")
	if _accept(";"):
		return  # Prototype: functions may be called before they are defined anyway
	if _is_function(function_name) or _scopes[0].has(function_name):
		_fail("'%s' is already defined" % function_name, line)
	if function_name in ["setup", "loop"] and (type != Type.VOID or not param_types.is_empty()):
		_fail("%s() must be written as void %s()" % [function_name, function_name], line)
	if has_error():
		return

	var skip: int = _emit(Op.JUMP)
	_function = _program.functions[_get_function_index(function_name)]
	_function.type = type
	_function.params = param_types
	_function.entry = _here()
	_next_slot = 0
	_scopes.append({})
	for i: int in range(param_names.size()):
		_declare(param_names[i], param_types[i] as Type, false, line)
	_parse_block()
	var end_line: int = _token_lines[maxi(_pos - 1, 0)]
	_emit_const(null, end_line)
	_emit(Op.RETURN, 0, 0, end_line)
	_scopes.pop_back()
	_function = null
	_patch(skip)


func _check_functions() -> void:
	for required: String in ["setup", "loop"]:
		if _program.functions[_get_function_index(required)].entry < 0:
			_fail("The sketch needs a void %s() function" % required, 1)
			return
	for call: Array in _calls:
		var function: Function = _program.functions[call[0]]
		if function.entry < 0:
			_fail("Unknown function %s()" % function.name, call[2])
		elif function.params.size() != call[1]:
			_fail(_describe_count(function.name, function.params.size(), call[1]), call[2])


static func _describe_count(function_name: String, wanted: int, given: int) -> String:
	return "%s() takes %d argument%s, not %d" % [
		function_name, wanted, "" if wanted == 1 else "s", given,
	]


# ---------------------------------------------------------------------------
# Statements
# ---------------------------------------------------------------------------
## Statements between braces. The caller opens the scope.
func _parse_block() -> void:
	var open_line: int = _line()
	_expect("{")
	while not _is("}") and not _at_end():
		_statement()
	if _at_end():
		_fail("'{' is never closed: missing '}'", open_line)
	_advance()


## The body of an if, else or loop always has its own scope.
func _parse_body() -> void:
	_open_scope()
	_statement()
	_close_scope()


func _open_scope() -> void:
	_scopes.append({})


func _close_scope() -> void:
	_next_slot -= _scopes.pop_back().size()


func _enter_nesting() -> bool:
	_nesting += 1
	if _nesting > MAX_NESTING:
		_fail("Code is nested too deeply", _line())
	return not has_error()


func _statement() -> void:
	if _enter_nesting():
		_parse_statement()
	_nesting -= 1


func _parse_statement() -> void:
	var line: int = _line()
	if _is("{"):
		_open_scope()
		_parse_block()
		_close_scope()
		return
	if _is("while"):
		_parse_while()
		return
	if _is("for"):
		_parse_for()
		return

	_emit_step()
	if _is("if"):
		_parse_if()
	elif _is("const") or _is_type():
		var is_const: bool = _accept("const")
		if _is_type():
			_parse_variables(_parse_type(), is_const)
		else:
			_unexpected_type()
	elif _is("break") or _is("continue"):
		var is_break: bool = _is("break")
		if _loops.is_empty():
			_fail("'%s' is only allowed inside a loop" % _values[_pos], line)
			return
		_advance()
		if is_break:
			_loops.back().break_jumps.append(_emit(Op.JUMP, 0, 0, line))
		else:
			_emit(Op.JUMP, _loops.back().continue_target, 0, line)
		_expect(";")
	elif _accept("return"):
		_parse_return(line)
	elif _is("else"):
		_fail("'else' without a matching 'if'", line)
	elif _is_word() and _is_word(1) and not UNSUPPORTED.has(_values[_pos]):
		_unexpected_type()
	elif not _accept(";"):
		_expression()
		_emit(Op.POP)
		_expect(";")


func _parse_return(line: int) -> void:
	if _is(";"):
		if _function.type != Type.VOID:
			_fail("%s() must return a value" % _function.name, line)
		_emit_const(null, line)
	else:
		if _function.type == Type.VOID:
			_fail("%s() is void and cannot return a value" % _function.name, line)
		_expression()
	_emit(Op.RETURN, 0, 0, line)
	_expect(";")


func _parse_condition() -> int:
	var line: int = _line()
	_expect("(")
	_expression()
	_expect(")")
	return _emit(Op.JUMP_IF_FALSE, 0, 0, line)


func _parse_if() -> void:
	_advance()
	var skip: int = _parse_condition()
	_parse_body()
	if _accept("else"):
		var end: int = _emit(Op.JUMP)
		_patch(skip)
		_parse_body()
		_patch(end)
	else:
		_patch(skip)


func _begin_loop(line: int) -> Loop:
	var loop := Loop.new()
	loop.line = line
	loop.continue_target = _here()
	_loops.append(loop)
	return loop


func _end_loop() -> void:
	for jump: int in _loops.pop_back().break_jumps:
		_patch(jump)


func _parse_while() -> void:
	var line: int = _line()
	_advance()
	var loop: Loop = _begin_loop(line)
	_emit_step(line)
	loop.break_jumps.append(_parse_condition())
	_parse_body()
	_emit(Op.JUMP, loop.continue_target, 0, line)
	_end_loop()


func _parse_for() -> void:
	var line: int = _line()
	_advance()
	_open_scope()
	_expect("(")
	if not _accept(";"):
		if _is("const") or _is_type():
			var is_const: bool = _accept("const")
			if _is_type():
				_parse_variables(_parse_type(), is_const)
			else:
				_unexpected_type()
		else:
			_expression()
			_emit(Op.POP)
			_expect(";")

	var loop: Loop = _begin_loop(line)
	var check: int = _here()
	_emit_step(line)
	if not _is(";"):
		_expression()
		loop.break_jumps.append(_emit(Op.JUMP_IF_FALSE, 0, 0, line))
	_expect(";")
	# The increment comes before the body in the source but runs after it
	var to_body: int = _emit(Op.JUMP, 0, 0, line)
	loop.continue_target = _here()
	if not _is(")"):
		_expression()
		_emit(Op.POP)
	_expect(")")
	_emit(Op.JUMP, check, 0, line)
	_patch(to_body)
	_parse_body()
	_emit(Op.JUMP, loop.continue_target, 0, line)
	_end_loop()
	_close_scope()


# ---------------------------------------------------------------------------
# Expressions: each leaves exactly one value on the stack
# ---------------------------------------------------------------------------
func _expression() -> void:
	if _is_word() and _kinds[_pos + 1] == Token.OP and ASSIGNMENTS.has(_values[_pos + 1]):
		_parse_assignment()
		return
	_parse_binary(1)
	if _kinds[_pos] == Token.OP and ASSIGNMENTS.has(_values[_pos]):
		_fail("Only a variable can be assigned a value", _line())


func _parse_assignment() -> void:
	var line: int = _line()
	var variable: Variable = _find_writable()
	_advance()
	var op: String = _values[_pos]
	_advance()
	if variable == null:
		return
	if op == "=":
		_expression()
	else:
		_emit_load(variable, line)
		_expression()
		_emit(Op.BINARY, BINARY[op[0]], 0, line)
	_emit_store(variable, line)


func _find_variable(text: String) -> Variable:
	for i: int in range(_scopes.size() - 1, -1, -1):
		if _scopes[i].has(text):
			return _scopes[i][text]
	return null


## The variable named by the current token, or null with an error when it cannot be changed.
func _find_writable() -> Variable:
	if not _is_word():
		_unexpected("Expected a variable before %s")
		return null
	var text: String = _values[_pos]
	var variable: Variable = _find_variable(text)
	if variable == null:
		if CONSTANTS.has(text) or _resolve_pin(text) >= 0:
			_fail("'%s' is a constant and cannot be changed" % text, _line())
		else:
			_unexpected("Unknown variable %s")
	elif variable.is_const:
		_fail("'%s' is a constant and cannot be changed" % text, _line())
	return variable if not has_error() else null


func _parse_binary(min_precedence: int) -> void:
	_parse_unary()
	while _kinds[_pos] == Token.OP:
		var op: String = _values[_pos]
		var line: int = _line()
		var precedence: int = PRECEDENCE.get(op, 0)
		if precedence < min_precedence:
			return
		_advance()
		if op == "&&" or op == "||":
			var jump_op: Op = Op.JUMP_IF_FALSE if op == "&&" else Op.JUMP_IF_TRUE
			var first: int = _emit(jump_op, 0, 0, line)
			_parse_binary(precedence + 1)
			var second: int = _emit(jump_op, 0, 0, line)
			_emit_const(op == "&&", line)
			var end: int = _emit(Op.JUMP, 0, 0, line)
			_patch(first)
			_patch(second)
			_emit_const(op == "||", line)
			_patch(end)
		else:
			_parse_binary(precedence + 1)
			_emit(Op.BINARY, BINARY[op], 0, line)


func _parse_unary() -> void:
	if _enter_nesting():
		_parse_unary_operand()
	_nesting -= 1


func _parse_unary_operand() -> void:
	var line: int = _line()
	if _accept("!"):
		_parse_unary()
		_emit(Op.NOT, 0, 0, line)
	elif _accept("-"):
		_parse_unary()
		_emit(Op.NEGATE, 0, 0, line)
	elif _accept("+"):
		_parse_unary()
	elif _is("++") or _is("--"):
		var step_op: String = _values[_pos]
		_advance()
		_parse_increment(step_op, false)
	elif _is("(") and _is_type(1):
		_advance()
		var type: Type = _parse_type()
		_expect(")")
		_parse_unary()
		_emit_cast(type, line)
	else:
		_parse_primary()


## `++x` leaves the new value, `x++` the old one. The current token is the variable.
func _parse_increment(op: String, is_postfix: bool) -> void:
	var line: int = _line()
	var variable: Variable = _find_writable()
	if variable == null:
		return
	if variable.type == Type.STRING:
		_fail("'%s' needs a number, not a String" % op, line)
	_advance()
	_emit_load(variable, line)
	if is_postfix:
		_emit(Op.DUP, 0, 0, line)
	_emit_const(1, line)
	_emit(Op.BINARY, BINARY[op[0]], 0, line)
	_emit_store(variable, line)
	if is_postfix:
		_emit(Op.POP, 0, 0, line)
		_advance()


func _emit_cast(type: Type, line: int) -> void:
	if type == Type.VOID:
		_fail("A value cannot be converted to void", line)
	_emit(Op.CAST, type, 0, line)


func _parse_primary() -> void:
	var line: int = _line()
	var value: Variant = _values[_pos]
	if _kinds[_pos] == Token.NUMBER or _kinds[_pos] == Token.STRING:
		_advance()
		_emit_const(value, line)
	elif _accept("("):
		_expression()
		_expect(")")
	elif _is_type():
		var type: Type = _parse_type()
		_expect("(")
		_expression()
		_expect(")")
		_emit_cast(type, line)
	elif not _is_word() or UNSUPPORTED.has(value) or (KEYWORDS.has(value) and not CONSTANTS.has(value)):
		_unexpected("Expected a value before %s")
	elif _is(".", 1):
		_advance()
		_advance()
		_parse_call("%s.%s" % [value, _expect_name()], line)
	elif _is("(", 1):
		_advance()
		_parse_call(value, line)
	elif _is("++", 1) or _is("--", 1):
		_parse_increment(_values[_pos + 1], true)
	else:
		_parse_name(value, line)


func _parse_name(text: String, line: int) -> void:
	var variable: Variable = _find_variable(text)
	if variable != null:
		_emit_load(variable, line)
	elif CONSTANTS.has(text):
		_emit_const(CONSTANTS[text], line)
	elif _resolve_pin(text) >= 0:
		_emit_const(_resolve_pin(text), line)
	elif text == "LED_BUILTIN":
		_fail("%s has no LED_BUILTIN" % _pins.get_board_name(), line)
	elif RegEx.create_from_string("^(GPIO|IO|D|P[A-K])\\d+(_\\w+)?$").search(text) != null:
		_fail(_pins.describe_unknown(text), line)
	else:
		_fail("Unknown name '%s'" % text, line)
	_advance()


## The int a sketch uses for a named pin, or -1.
func _resolve_pin(text: String) -> int:
	if text == "LED_BUILTIN":
		return _pins.get_value(_pins.get_led_builtin())
	return _pins.get_value(_pins.find_by_name(text))


## The current token is the opening parenthesis.
func _parse_call(function_name: String, line: int) -> void:
	_expect("(")
	var count: int = 0
	var has_more: bool = not _is(")")
	while has_more:
		_expression()
		count += 1
		has_more = _accept(",")
	_expect(")")
	if has_error():
		return
	if _is_native(function_name):
		var native: Array = NATIVES[function_name]
		if count < native[1] or count > native[2]:
			_fail(
				"random() takes 1 or 2 arguments, not %d" % count if native[0] == Native.RANDOM
				else _describe_count(function_name, native[2], count),
				line
			)
		_emit(Op.NATIVE, native[0], count, line)
	elif function_name.contains("."):
		_fail("Unknown function %s()" % function_name, line)
	else:
		var index: int = _get_function_index(function_name)
		_calls.append([index, count, line])
		_emit(Op.CALL, index, 0, line)
