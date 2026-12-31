package main

import "core:os"
import "core:slice"
import "core:strings"
import "core:time"
import "core:mem"
import "core:fmt"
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

folder_view_arena: Arena
base_folder_entries: []Folder_Entry
base_folder_entries_err: os.Error
selected_entry: List_Nav_index
filtered_folder_entries: [dynamic]^Folder_Entry

init_file_picker :: proc() {
	make_arena(&folder_view_arena, 10 * mem.Megabyte)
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
			im.options().rect.y0 += -scroll_to_item + scroll_point
		}

		m := im.rect().y0
		im.begin_split_y(&m, m + im.line_height()); {
			is_selected := selected_entry.idx == -1
			is_project  := project_idx(s, s.current_folder) != -1
			ui_update_style(is_selected)

			im.rect_draw_textf("[<-]")
			im.options().cursor_x += 40

			render_folder_entry({
				fullpath   = s.current_folder,
				name       = s.current_folder,
				type       = .Folder,
				is_project = is_project,
			}, false)

			im.options().cursor_x += 40
		}; im.end()

		if len(filtered_folder_entries) > 0 {
			for entry, i in filtered_folder_entries {
				is_selected := i == selected_entry.idx
				im.begin_split_y(&m, m + im.line_height()); {
					ui_update_style(is_selected)
					render_folder_entry(entry^, is_selected)
					render_navigate_into_text_visual_indicator(is_selected=is_selected, is_navigable=entry.type == .Folder)
				}; im.end()
			}
		} else {
			im.begin_split_y(&m, m + im.line_height()); {
				if len(base_folder_entries) == 0 {
					im.rect_draw_textf("Empty folder")
				} else {
					im.rect_draw_textf("No other folders present")
				}
			}; im.end()
		}
	}; im.end()

	if !handled {
		folder_to_move_to := ""

		if !handled {
			handled = handle_list_navigation(&selected_entry, -1, len(filtered_folder_entries));
		}

		current_selected_entry, _ := slice.get(filtered_folder_entries[:], selected_entry.idx)
		if !handled && current_selected_entry != nil {
			switch {
			case is_toggle_project_pressed():
				toggle_project(s, current_selected_entry.fullpath)
				handled = true
			case is_navigate_to_list_item_pressed():
				if current_selected_entry.type == .Folder {
					folder_to_move_to = current_selected_entry.fullpath
				}
				handled = true
			}
		}

		if !handled {
			switch {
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
				move_to_folder(s, folder_to_move_to)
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
		if recompute_base_folder_entries(s) {
			files_dirty = .FilterDirty
		} else {
			// Failed - don't bother filtering
			files_dirty = .Clean
			clear(&filtered_folder_entries)
		}
	}
	if files_dirty == .FilterDirty {
		recompute_filtered_folder_entries(get_find_str())
	}
}

recompute_base_folder_entries :: proc(s: ^State) -> bool {
	entries, err := get_base_folder_entries_for_folder(s, s.current_folder, &folder_view_arena)
	if err != nil {
		update_errorf("Error viewing %v: %v", s.current_folder, err)
	}
	base_folder_entries = entries
	base_folder_entries_err = err
	return err == nil
}

get_base_folder_entries_for_folder :: proc(s: ^State, folder: string, arena: ^Arena) -> ([]Folder_Entry, os.Error) {
	free_all(arena.alloc)

	folder_entries: []Folder_Entry

	if is_volume_folder(folder) {
		drives, err := win_get_logical_drives(arena.alloc)
		if err != 0 {
			return {}, .Unknown
		}

		folder_entries = make([]Folder_Entry, len(drives), arena.alloc)
		for drive_name, i in drives {
			folder_entries[i] = Folder_Entry{
				name     = drive_name,
				fullpath = drive_name,
				type     = Folder_Entry_Type.Folder,
			}
		}
	} else {
		entries, err := os.read_all_directory_by_path(folder, arena.alloc);
		if err != nil {
			return {}, err
		}

		folder_entries = make([]Folder_Entry, len(entries), arena.alloc)
		for entry, i in entries {
			type := Folder_Entry_Type.File
			if entry.type == .Directory { type = .Folder }
			folder_entries[i] = Folder_Entry{
				name     = entry.name,
				fullpath = entry.fullpath,
				type     = type,
			}
		}
	}

	// Compute some things
	for &entry in folder_entries {
		entry.last_accessed_at = s.folders_last_accessed_at[entry.fullpath]
		// NOTE: It is OK to add the 'C:\' drive as a project, for example. Why not!
		entry.is_project = project_idx(s, entry.fullpath) != -1
	}

	return folder_entries, nil
}

recompute_filtered_folder_entries :: proc(filter_str: string) {
	files_dirty = .Clean

	clear(&filtered_folder_entries)

	filter_str_lower := strings.to_lower(filter_str, allocator=context.temp_allocator)
	for &entry in base_folder_entries {
		path_lower := strings.to_lower(entry.fullpath, allocator=context.temp_allocator)
		if len(filter_str) > 0 {
			if !matches_find_filter(path_lower, filter_str_lower) {
				continue
			}
		}
		if entry.type != .Folder {
			// When we're choosing a folder to make a project, ignore any non-folders.
			continue
		}
		append(&filtered_folder_entries, &entry)
	}

	// NOTE: Now that we can apply different filters, this recency list approach is decent - it automatically allows 
	// us to select the most recent thing for a specific filter - Rather than mapping every filter search -> the thing focused 
	// for that search, we simply maintain a map of file -> when we last had it selected and pick the most recent among the 
	// filtered results
	most_recent_idx := 0
	if len(filtered_folder_entries) > 0 {
		for entry, i in filtered_folder_entries {
			if entry.last_accessed_at._nsec > filtered_folder_entries[most_recent_idx].last_accessed_at._nsec {
				most_recent_idx = i
			}
		}
	}
	selected_entry.idx = most_recent_idx
}

move_to_folder :: proc(s: ^State, folder: string) {
	// This should also work if `folder` comes from s.current_folder
	folder := strings.clone(folder)
	delete(s.current_folder)
	s.current_folder = folder

	s.screen = .Files
	mark_folder_access_time(s, folder)

	files_dirty = .Dirty
	// The project view relies on the access dates too
	projects_dirty = .Dirty 
}


move_to_project :: proc(s: ^State, project_path: string) {
	mark_folder_access_time(s, project_path)
	parent := parent_dir(project_path)
	move_to_folder(s, parent)
}

mark_folder_access_time :: proc(s: ^State, folder: string) {
	if folder in s.folders_last_accessed_at {
		s.folders_last_accessed_at[folder] = time.now()
	} else {
		s.folders_last_accessed_at[strings.clone(folder)] = time.now()
		fmt.println("New folder access time being tracked: ", folder, s.folders_last_accessed_at[folder])
	}

	files_dirty    = .Dirty
	projects_dirty = .Dirty
}

render_folder_entry :: proc(entry: Folder_Entry, is_current_folder: bool) {
	start := im.options().cursor_x

	im.rect_draw_textf("%v", entry.name)
	if (entry.type == .Folder) {
		// This one gives us useful info that it's a folder, not a file, and takes up very minimal space.
		im.rect_draw_text(os.Path_Separator_String)
	}

	small_padding := im.line_height() * 1.3

	im.options().cursor_x += small_padding

	if IS_DEBUGGING {
		// It's not super useful at other times
		if entry.last_accessed_at != {} {
			y, month, d := time.date(entry.last_accessed_at)
			h, m, s := time.clock(entry.last_accessed_at)
			im.rect_draw_textf("%04d-%02d-%02d %02d:%02d", y, month, d, h, m);
		}

		im.options().cursor_x += small_padding
	}

	if is_current_folder {
		if entry.is_project {
			im.rect_draw_textf("[P]roject")
		} else {
			im.rect_draw_textf("[P]      ")
		}
	} else {
		if entry.is_project {
			im.rect_draw_textf("Project")
		} else {
			im.rect_draw_textf("       ")
		}
	}

	im.options().cursor_x += small_padding
}

