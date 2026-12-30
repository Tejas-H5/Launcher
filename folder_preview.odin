package main

import "core:os"
import "core:strings"
import "core:slice"
import "core:mem"
import "im"

folder_preview_arena: Arena
last_folder: string
preview_entries: []Folder_Entry
preview_entries_err: os.Error

init_folder_preview :: proc() {
	make_arena(&folder_preview_arena, 10 * mem.Megabyte)
}

render_folder_preview :: proc(s: ^State, folder: string) {
	if folder != last_folder {
		delete(last_folder)
		last_folder = strings.clone(folder)
		recompute_folder_preview(s)
	}

	if preview_entries_err == nil {
		im.begin_rect({
			im.rect().x0, im.rect().y0,
			im.rect().x1, im.rect().y0 + im.line_height(),
		}); {
			im.rect_draw_textf("Previewing %v contents:", folder);
		} im.end()
		im.begin_rect({
			im.rect().x0, im.rect().y0 + im.line_height(),
			im.rect().x1, im.rect().y1,
		}); {
			im.clip_rect()
			m := im.rect().y0
			for entry in preview_entries {
				im.begin_split_y(&m, m + im.line_height()); {
					render_folder_entry(entry, false)
				}; im.end()
			}
		}; im.end();
	} else {
		im.begin_rect({
			im.rect().x0, im.rect().y0,
			im.rect().x1, im.rect().y0 + im.line_height(),
		}); {
			im.options().color = { 255, 0, 0, 255 }
			im.rect_draw_textf("%v", preview_entries_err);
		} im.end()
	}
}

recompute_folder_preview :: proc(s: ^State) {
	entries, err := get_base_folder_entries_for_folder(s, last_folder, &folder_preview_arena)
	preview_entries_err = err
	if err != nil {
		return
	}
	preview_entries = entries

	slice.sort_by(preview_entries, proc(a, b: Folder_Entry) -> bool {
		if a.type != b.type {
			return b.type < a.type
		}
		return strings.compare(a.name, b.name) < 0
	})
}
