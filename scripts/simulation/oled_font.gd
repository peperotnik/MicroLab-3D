class_name OledFont
extends RefCounted
## The classic 5 x 7 pixel font that Adafruit's display libraries print with, for ASCII 32 to 126.
## Each character sits in a cell of 6 x 8 pixels, whose last column stays empty.

const CELL := Vector2i(6, 8)
const FIRST_CODE: int = 32
const COLUMNS: int = 5
## Five columns per character from left to right. The lowest bit is the top pixel.
const GLYPHS: String = (
	"0000000000" + "00005F0000" + "0007000700" + "147F147F14" + "242A7F2A12" + "2313086462"  #   ! " # $ %
	+ "3649562050" + "0008070300" + "001C224100" + "0041221C00" + "2A1C7F1C2A" + "08083E0808"  # & ' ( ) * +
	+ "0080703000" + "0808080808" + "0000606000" + "2010080402" + "3E5149453E" + "00427F4000"  # , - . / 0 1
	+ "7249494946" + "2141494D33" + "1814127F10" + "2745454539" + "3C4A494931" + "4121110907"  # 2 3 4 5 6 7
	+ "3649494936" + "464949291E" + "0000140000" + "0040340000" + "0008142241" + "1414141414"  # 8 9 : ; < =
	+ "0041221408" + "0201590906" + "3E415D594E" + "7C1211127C" + "7F49494936" + "3E41414122"  # > ? @ A B C
	+ "7F4141413E" + "7F49494941" + "7F09090901" + "3E41415173" + "7F0808087F" + "00417F4100"  # D E F G H I
	+ "2040413F01" + "7F08142241" + "7F40404040" + "7F021C027F" + "7F0408107F" + "3E4141413E"  # J K L M N O
	+ "7F09090906" + "3E4151215E" + "7F09192946" + "2649494932" + "03017F0103" + "3F4040403F"  # P Q R S T U
	+ "1F2040201F" + "3F4038403F" + "6314081463" + "0304780403" + "6159494D43" + "007F414141"  # V W X Y Z [
	+ "0204081020" + "004141417F" + "0402010204" + "4040404040" + "0003070800" + "2054547840"  # \ ] ^ _ ` a
	+ "7F28444438" + "3844444428" + "384444287F" + "3854545418" + "00087E0902" + "18A4A49C78"  # b c d e f g
	+ "7F08040478" + "00447D4000" + "2040403D00" + "7F10284400" + "00417F4000" + "7C04780478"  # h i j k l m
	+ "7C08040478" + "3844444438" + "FC18242418" + "18242418FC" + "7C08040408" + "4854545424"  # n o p q r s
	+ "04043F4424" + "3C4040207C" + "1C2040201C" + "3C4030403C" + "4428102844" + "4C9090907C"  # t u v w x y
	+ "4464544C44" + "0008364100" + "0000770000" + "0041360800" + "0201020402"  # z { | } ~
)
## An empty box, for every other character.
const UNKNOWN: String = "7F4141417F"

static var _columns: PackedByteArray = GLYPHS.hex_decode()
static var _unknown_columns: PackedByteArray = UNKNOWN.hex_decode()


## The COLUMNS bytes of a character.
static func get_columns(code: int) -> PackedByteArray:
	var from: int = (code - FIRST_CODE) * COLUMNS
	if from < 0 or from >= _columns.size():
		return _unknown_columns
	return _columns.slice(from, from + COLUMNS)
