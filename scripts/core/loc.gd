class_name Loc
extends RefCounted
## Translation for code without an instance. `tr()` is a method of Object, so it does not even parse in
## a `static func`: call Loc.t() there and `tr()` everywhere else. Both look the English text up in the
## active locale and return it unchanged when there is no translation.


## Translate the whole format string first and fill it in afterwards: Loc.t("Saved %s") % name.
static func t(message: StringName, context: StringName = &"") -> String:
	return String(TranslationServer.translate(message, context))
