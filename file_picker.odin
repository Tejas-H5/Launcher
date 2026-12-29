package main

import "core:os"
import "core:slice"
import "core:strings"
import "core:time"
import "core:mem"
import "im"

Folder_Entry_Type :: enum {
	File,
	Folder,
}

Folder_Entry :: struct {
	last_accessed_at : time.Time,
	fullpath         : string,
	name             : string,
	type             : Folder_Entry_Type,
	is_project       : bool,
}

file_picker_arena: Arena
current_folder_entries: []Folder_Entry
selected_entry: List_Nav_index

ui_init_file_picker :: proc() {
	make_arena(&file_picker_arena, 10 * mem.Megabyte)
}

render_file_picker :: proc(s: ^State, m: ^f32) {
	if files_dirty {
		files_dirty = false
		recompute_current_folder_entries(s)
	}

	line_height := im.line_height()

	im.begin_split_y(m, im.height() - line_height); {
		im.clip_rect()

		im.begin(); {
			scroll_point := im.height() / 2
			scroll_to_item := f32(selected_entry.idx) * im.line_height()
			if scroll_to_item > scroll_point {
				im.options().rect.y0 = im.options().rect.y0 - scroll_to_item + scroll_point
			}

			m := im.rect().y0
			height := im.line_height()

			im.begin_split_y(&m, m + height); {
				is_selected := selected_entry.idx == -1
				is_project  := project_idx(s, s.current_folder) != -1
				ui_update_style(is_selected)

				im.rect_draw_textf("[<-]")
				im.options().cursor_x += 40

				ui_folder_entry({
					fullpath   = s.current_folder,
					name       = s.current_folder,
					type       = .Folder,
					is_project = is_project,
				})

				im.options().cursor_x += 40
				if is_project {
					im.rect_draw_textf("[P] To remove from projects")
				} else {
					im.rect_draw_textf("[P] To add to projects")
				}
			}; im.end()

			if len(current_folder_entries) > 0 {
				for entry, i in current_folder_entries {
					is_selected := i == selected_entry.idx
					im.begin_split_y(&m, m + height); {
						ui_update_style(is_selected)
						ui_folder_entry(entry)

						ui_draw_navigate_into_text(is_selected=is_selected, is_navigable=entry.type == .Folder)
					}; im.end()
				}
			} else {
				im.begin_split_y(&m, m + height); {
					im.rect_draw_textf("Empty folder")
				}; im.end()
			}
		}; im.end()
	}; im.end()

	im.begin_split_y(m, im.height()); {
		im.rect_draw_textf("%v items", len(current_folder_entries))

		im.rect_draw_textf(" | %v saves", save_count)

		if current_error != "" {
			im.rect_draw_textf(" | ")

			im.begin(); {
				im.options().color = ERROR
				im.rect_draw_textf("%v", current_error)
			}; im.end();
		}
	}; im.end()

	if !handled {
		folder_to_move_to := ""

		if !handled {
			handled = handle_list_navigation(&selected_entry, -1, len(current_folder_entries));
		}
		if !handled {
			handled = true

			switch {
			case is_launch_terminal_pressed():
				open_terminal_here(s)
			case is_toggle_project_pressed():
				toggle_project_here(s)
			case is_navigate_to_list_item_pressed():
				entry, ok := slice.get(current_folder_entries, selected_entry.idx)
				if ok {
					if entry.type == .Folder {
						folder_to_move_to = entry.fullpath
					}
				}
			case is_left_pressed():
				folder_to_move_to = ".."
			case:
				handled = false;
			}
		}

		if folder_to_move_to != "" {
			if folder_to_move_to == ".." {
				folder_to_move_to = os.dir(s.current_folder)
			}

			if folder_to_move_to != s.current_folder {
				move_to_folder(s, strings.clone(folder_to_move_to))
				savefile_dirty = true
			}
		}

		if handled {
			if selected_entry.idx < -1 {
				selected_entry.idx = -1
			} else if selected_entry.idx > len(current_folder_entries) -1 {
				selected_entry.idx = len(current_folder_entries) -1
			}
		}
	}
}

recompute_current_folder_entries :: proc(s: ^State) -> bool {
	entries, err := os.read_all_directory_by_path(s.current_folder, context.allocator);
	defer os.file_info_slice_delete(entries, context.allocator)
	if err != nil {
		update_errorf("Error enumerating %v: %v", s.current_folder, err);
		return false
	}

	arena := file_picker_arena.alloc
	free_all(arena)
	current_folder_entries = make([]Folder_Entry, len(entries), arena)
	for entry, i in entries {
		type := Folder_Entry_Type.File
		if entry.type == .Directory {
			type = .Folder
		}

		fullpath := strings.clone(entry.fullpath, allocator=arena)
		is_project := project_idx(s, fullpath) != -1
		current_folder_entries[i] = Folder_Entry{
			name     = strings.clone(entry.name, allocator=arena),
			fullpath = fullpath,
			type     = type,
			last_accessed_at = s.folders_last_accessed_at[entry.fullpath],
			is_project = is_project,
		}
	}

	// The access recency mainly helped us sort by how recently we accessed a folder.
	// That's no longer so useful now that we bookmark projects - in fact it actively messes with navigation by 
	// eroding the 'sense of place'.
	// TODO: get rid of the recency map if it remains useless
	// slice.sort_by(current_folder_entries[:], proc(a, b: Folder_Entry) -> bool {
	// 	return b.last_accessed_at._nsec < a.last_accessed_at._nsec
	// });
	// It's still useful for keeping our place in the list, funnily enough
	most_recent_idx := 0
	if len(current_folder_entries) > 0 {
		for entry, i in current_folder_entries {
			if entry.last_accessed_at._nsec > current_folder_entries[most_recent_idx].last_accessed_at._nsec {
				most_recent_idx = i
			}
		}
	}
	selected_entry.idx = most_recent_idx

	return true
}

move_to_folder :: proc(s: ^State, folder: string) {
	s.screen = .Files
	s.current_folder = folder
	s.folders_last_accessed_at[folder] = time.now()
	files_dirty = true
	projects_dirty = true // Projects are sorted on when we last accessed the folder via this launcher
}

ui_folder_entry :: proc(entry: Folder_Entry) {
	start := im.options().cursor_x
	im.rect_draw_textf("%v", entry.name)

	im.options().cursor_x += 100

	if entry.is_project {
		im.rect_draw_textf("*Project*")
	} else {
		im.rect_draw_textf(" ")
	}

	im.options().cursor_x = max(im.options().cursor_x + 40, start + 500)

	switch entry.type {
	case .File:
		im.rect_draw_textf("File")
	case .Folder:
		im.rect_draw_textf("Folder")
	}
	im.options().cursor_x += 40
}

