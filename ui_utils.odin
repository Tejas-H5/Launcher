package main

import "im"

ui_draw_navigate_into_text :: proc(is_selected, is_navigable: bool) {
	if is_selected && is_navigable {
		im.rect_draw_textf("[Enter] or [->]")
	}
}

ui_update_style :: proc(selected: bool) {
	if selected {
		im.options().color = FOREGROUND
		im.clear_rect()
		im.options().color = BACKGROUND
	} else {
		im.options().color = FOREGROUND
	}
}
