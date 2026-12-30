package main

import "core:os"
import "core:slice"
import "core:strings"
import "core:time"
import "core:mem"
import "im"
import win "core:sys/windows"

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
base_folder_entries: []Folder_Entry
selected_entry: List_Nav_index

filtered_folder_entries: []^Folder_Entry
files_dirty: DirtyStatus

DirtyStatus :: enum {
	Clean,
	FilterDirty,
	Dirty,
}

ui_init_file_picker :: proc() {
	make_arena(&file_picker_arena, 10 * mem.Megabyte)
}

render_file_picker :: proc(s: ^State) {
	if files_dirty != .Clean {
		recompute_folder_entries(s)
		assert(files_dirty == .Clean)
	}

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

		if len(filtered_folder_entries) > 0 {
			for entry, i in filtered_folder_entries {
				is_selected := i == selected_entry.idx
				im.begin_split_y(&m, m + height); {
					ui_update_style(is_selected)
					ui_folder_entry(entry^)

					ui_draw_navigate_into_text(is_selected=is_selected, is_navigable=entry.type == .Folder)
				}; im.end()
			}
		} else {
			im.begin_split_y(&m, m + height); {
				im.rect_draw_textf("Empty folder")
			}; im.end()
		}
	}; im.end()

	if !handled {
		folder_to_move_to := ""

		if !handled {
			handled = handle_list_navigation(&selected_entry, -1, len(filtered_folder_entries));
		}
		if !handled {
			switch {
			case is_launch_terminal_pressed():
				open_terminal_here(s)
				handled = true
			case is_toggle_project_pressed():
				toggle_project_here(s)
				handled = true
			case is_navigate_to_list_item_pressed():
				entry, ok := slice.get(filtered_folder_entries, selected_entry.idx)
				if ok {
					if entry.type == .Folder {
						folder_to_move_to = entry.fullpath
					}
				}
				handled = true
			case is_left_pressed():
				folder_to_move_to = ".."
				handled = true
			}
		}

		if folder_to_move_to != "" {
			if folder_to_move_to == ".." {
				folder_to_move_to = parent_dir(s.current_folder)
			}

			if folder_to_move_to != s.current_folder {
				move_to_folder(s, strings.clone(folder_to_move_to))
				savefile_dirty = true
			}
		}

		if handled {
			list_navigation_fix_idx(&selected_entry, -1, len(filtered_folder_entries))
		}
	}
}

parent_dir :: proc(dir: string) -> string {
	new_dir := os.dir(dir)
	if len(new_dir) != len(dir) {
		return new_dir
	}

	return os.Path_Separator_String;
}

// A virtual '\' folder I've invented that holds all the volumes
is_volume_folder :: proc(folder_name: string) -> bool {
	if ODIN_OS == .Windows {
		return folder_name == os.Path_Separator_String
	}
	
	// NOTE: I am not 100% sure this is how it works but this is my understanding
	return false
}

recompute_folder_entries :: proc(s: ^State) {
	if files_dirty == .Dirty {
		recompute_base_folder_entries(s)
	}
	if files_dirty == .FilterDirty {
		recompute_filtered_folder_entries(get_find_str())
	}
}

recompute_base_folder_entries :: proc(s: ^State) -> bool {
	free_all(file_picker_arena.alloc)
	context.allocator = file_picker_arena.alloc

	if is_volume_folder(s.current_folder) {
		drives, err := win_get_logical_drives()
		if err != 0 {
			update_errorf("Failed to get drives. Error: %v", err);
			return false
		}

		base_folder_entries = make([]Folder_Entry, len(drives))
		for drive_name, i in drives {
			drive_name_cloned := strings.clone(drive_name)
			base_folder_entries[i] = Folder_Entry{
				name     = drive_name_cloned,
				fullpath = drive_name_cloned,
				type     = Folder_Entry_Type.Folder,
			}
		}
	} else {
		entries, err := os.read_all_directory_by_path(s.current_folder, context.allocator);
		if err != nil {
			update_errorf("Error enumerating %v: %v", s.current_folder, err);
			return false
		}

		base_folder_entries = make([]Folder_Entry, len(entries))
		for entry, i in entries {
			type := Folder_Entry_Type.File
			fullpath := strings.clone(entry.fullpath)
			if entry.type == .Directory { type = .Folder }
			base_folder_entries[i] = Folder_Entry{
				name     = strings.clone(entry.name),
				fullpath = fullpath,
				type     = type,
			}
		}
	}

	// Compute some things
	for &entry in base_folder_entries {
		entry.last_accessed_at = s.folders_last_accessed_at[entry.fullpath]
		// NOTE: It is OK to add the 'C:\' drive as a project, for example. Why not!
		entry.is_project = project_idx(s, entry.fullpath) != -1
	}

	files_dirty = .FilterDirty

	return true
}

recompute_filtered_folder_entries :: proc(filter_str: string) {
	files_dirty = .Clean

	delete(filtered_folder_entries)

	if len(filter_str) == 0 {
		filtered_folder_entries = make([]^Folder_Entry, len(base_folder_entries))
		for &entry, i in base_folder_entries {
			filtered_folder_entries[i] = &entry
		}
	} else {
		filtered: [dynamic]^Folder_Entry
		filter_str_lower := strings.to_lower(filter_str, allocator=context.temp_allocator)
		for &entry in base_folder_entries {
			path_lower := strings.to_lower(entry.fullpath, allocator=context.temp_allocator)
			if !matches_find_filter(path_lower, filter_str_lower) {continue}
			append(&filtered, &entry)
		}
		filtered_folder_entries = filtered[:]
	}

	// NOTE: Now that we can apply different filters, this recency list approach is decent - it automatically allows 
	// us to select the most recent thing for a specific filter! Rather than mapping every filter search -> the thing focused for that search,
	// we simply maintain a map of file -> when we last had it selected and pick the most recent
	most_recent_idx := 0
	if len(filtered_folder_entries) > 0 {
		for entry, i in filtered_folder_entries {
			if entry.last_accessed_at._nsec > filtered_folder_entries [most_recent_idx].last_accessed_at._nsec {
				most_recent_idx = i
			}
		}
	}
	selected_entry.idx = most_recent_idx
}

move_to_folder :: proc(s: ^State, folder: string) {
	s.screen = .Files
	s.current_folder = folder
	s.folders_last_accessed_at[folder] = time.now()
	files_dirty = .Dirty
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

