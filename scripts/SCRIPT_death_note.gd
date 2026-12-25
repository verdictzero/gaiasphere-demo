class_name DeathNote
extends RefCounted

# WHAT THE DEATH SCREEN SAYS: a title, and under it, smaller and in square
# brackets, a note: what would have saved you.
#
#     YOU DIED
#     [ DEFEND YOUR BASE BETTER ]
#
# Anything that can kill hands one of these to Vitals (`hurt`, `die`) in place
# of the plain words it used to take; plain words still do, and are a title with
# no note. Kept as a thing of its own so that every death there comes to be can
# say what it has to in the same two lines.

## The line in the middle of the screen.
var title := "YOU DIED"
## The note under it (without its brackets); "" for none.
var note := ""


func _init(the_title := "YOU DIED", the_note := "") -> void:
	title = the_title
	note = the_note


## The note as the screen shows it: in square brackets, or "" if there is none.
func shown_note() -> String:
	return "" if note.strip_edges() == "" else "[ %s ]" % note.strip_edges()


## A DeathNote from whatever was handed over: one already, or plain words (the title).
static func of(what: Variant) -> DeathNote:
	if what is DeathNote:
		return what
	return DeathNote.new(String(what) if what != null else "YOU DIED")


# ------------------------------------------------------------------ the deaths there are notes for

## Found asleep by the Watcher, the base not defended well enough (for when
## there was to be dying in one's sleep: not now, a sleeper is not seen).
static func undefended() -> DeathNote:
	return DeathNote.new("YOU DIED", "DEFEND YOUR BASE BETTER")


## Too long in the water (SCRIPT_angler_bass.gd).
static func eaten() -> DeathNote:
	return DeathNote.new("YOU WERE EATEN", "GET OUT OF THE WATER SOONER")
