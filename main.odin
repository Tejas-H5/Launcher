package main

import "core:strings"
import "core:time"
import "core:slice"
import "im"
import rl "vendor:raylib"
import "im/rect"
import "core:os"
import "core:fmt"

BACKGROUND :: im.Color{255, 255, 255, 255}
FOREGROUND :: im.Color{0, 0, 0, 255}
ERROR :: im.Color{255, 0, 0, 255}

IS_DEBUGGING :: false

current_error := ""
current_error_timer: f32 = 0
ERROR_TIME :: 5
save_count := 0
handled := false

// Lets try not to add any more of these dirty flags.
files_dirty: DirtyStatus
projects_dirty: DirtyStatus
savefile_dirty: bool

get_find_str :: proc() -> string {
	if !is_finding {
		return ""
	}

	return string(finding_letters[:])
}

matches_find_filter :: proc(text_lower: string, find_string_lower: string) -> bool {
	return strings.contains(text_lower, find_string_lower)
}

finding_letters: [dynamic]byte
is_finding: bool

main :: proc() {
	s := program_init()
	program_run(&s)
}

program_init :: proc() -> State {
	init_file_picker()
	init_folder_preview()

	state := load_state()

	folder := state.current_folder
	if folder == "" {
		working_dir, err := os.get_executable_directory(context.allocator)
		if err != nil {
			panic("The program cannot access it's own directory. Bruh")
		}
		folder = working_dir
	}

	move_to_folder(&state, folder)

	free_all(context.temp_allocator)

	return state
}

program_run :: proc(s: ^State) {
	font := #load(`./font/IBMPlexMono-Regular.ttf`)
	im.init_renderer_memory_font("launcher", font);
	defer im.destroy_renderer();

	for im.next_frame() {
		if !render_frame(s) {
			break
		}
		free_all(context.temp_allocator)
	}
}

render_frame :: proc(s: ^State) -> bool {
	handled = false

	im.options().color = BACKGROUND
	im.clear_rect()

	im.options().color = FOREGROUND
	im.options().font_size = 30

	if !handled && is_finding {
		switch {
		case is_key_pressed_or_repeated(.BACKSPACE):
			if rl.IsKeyDown(.LEFT_CONTROL) {
				clear(&finding_letters)
			} else {
				if len(finding_letters) > 0 {
					pop(&finding_letters)
				}
			}
			handled = true
		case rl.IsKeyDown(.LEFT_CONTROL) && is_key_pressed_or_repeated(.W):
			for len(finding_letters) > 0 {
				rune := pop(&finding_letters)
				if rune == ' ' {break}
			}
			handled = true
		case is_close_pressed():
			// NOTE: ctrl+W is also used to close the program, so we're checking it 
			// after the literal check for Ctrl+W backspace
			is_finding = false
			handled = true
		case is_enter_pressed():
			folder, ok := get_current_folder(s^)
			if ok {
				mark_folder_access_time(s, folder)
				clear(&finding_letters)
				is_finding = false
			}
			handled = true
		case:
			for {
				char := rl.GetCharPressed()
				if char == 0 {break}

				fmt.printfln("Just typed %v", char)
				append(&finding_letters, byte(char))

				handled = true
			}
		}

		if handled {
			if files_dirty == .Clean { files_dirty    = .FilterDirty }
			if projects_dirty == .Clean { projects_dirty = .FilterDirty }
		}
	}

	current_folder, has_current_folder := get_current_folder(s^)
	status_bar_height := im.line_height()
	h_split : f32 = has_current_folder ? 0.5 : 1
	im.begin_rect_relative({0, 0, h_split, 1}); {
		im.options().rect.y1 -= status_bar_height

		m := im.options().rect.y0
		im.begin_rect({
			im.rect().x0, im.rect().y0,
			im.rect().x1, im.rect().y1 + im.line_height(),
		}); {
			if is_finding {
				find_str := get_find_str()
				im.rect_draw_text("Finding: ")
				if len(find_str) == 0 {
					im.rect_draw_textf("Start typing...")
				} else {
					im.rect_draw_textf("%v", find_str)
				}
			} else {
				switch s.screen {
				case .Projects:
					im.rect_draw_text("Projects")
				case .Files:
					im.rect_draw_text("Files")
				}
			}
		}; im.end();

		top_bar_height := im.line_height() + im.options().cursor_y
		im.begin_rect({
			im.rect().x0, im.rect().y0 + top_bar_height,
			im.rect().x1, im.rect().y1,
		}); {
			switch s.screen {
			case .Projects: render_project_picker(s)
			case .Files:    render_file_picker(s)
			}
		}; im.end()
	}; im.end();
	if has_current_folder {
		im.begin_rect_relative({0.5, 0, 1, 1}); {
			im.options().rect.y1 -= status_bar_height
			render_folder_preview(s, current_folder);
		}; im.end();
	}
	im.begin_rect_relative({0, 0, 1, 1}); {
		im.options().rect.y0 = im.height() - status_bar_height

		// Status bar text
		{
			num_items: int
			switch s.screen {
			case .Projects:
				if is_finding {
					im.rect_draw_textf("%v/%v projects", len(filtered_projects), len(s.projects))
				} else {
					im.rect_draw_textf("%v projects", len(s.projects))
				}
			case .Files:
				if is_finding {
					im.rect_draw_textf("%v/%v folders", len(filtered_folder_entries), len(base_folder_entries))
				} else {
					im.rect_draw_textf("%v folders", len(base_folder_entries))
				}
			}

			im.rect_draw_textf(" | %v saves", save_count)

			if current_error != "" {
				current_error_timer -= rl.GetFrameTime()

				im.rect_draw_textf(" | ")

				im.begin(); {
					color := ERROR
					color.a = u8(255 * f32(current_error_timer / ERROR_TIME))
					im.options().color = color
					im.rect_draw_textf("%v", current_error)
				}; im.end();
			}
		}
	}; im.end();

	if !handled {
		switch {
		case is_launch_terminal_pressed():
			current_folder, ok := get_current_folder(s^)
			if ok {
				open_terminal_in_folder(s, current_folder)
			}
			handled = true
		case is_switch_views_pressed():
			switch_views(s)
			handled = true
		}
	}

	if !handled {
		if !is_finding && is_start_finding_pressed() {
			is_finding = true
			handled	= true
		} 
	}

	if savefile_dirty {
		savefile_dirty = false
		save_state(s)
	}

	if !handled && is_close_pressed() {
		return false
	}

	return true
}

get_current_folder :: proc(s: State) -> (current_folder: string, has_current_folder: bool) {
	switch s.screen {
	case .Projects: current_folder, has_current_folder = slice.get(filtered_projects[:], selected_project.idx)
	case .Files:    
		current_entry, ok := slice.get(filtered_folder_entries[:], selected_entry.idx)
		has_current_folder = ok
		if ok {
			current_folder = current_entry.fullpath
		}
	}
	return
}

is_key_pressed_or_repeated :: proc(key: rl.KeyboardKey) -> bool {
	return rl.IsKeyPressed(key) || rl.IsKeyPressedRepeat(key)
}

is_up_pressed :: proc() -> bool {
	return is_key_pressed_or_repeated(.K) || is_key_pressed_or_repeated(.UP)
}

is_left_pressed :: proc() -> bool {
	return is_key_pressed_or_repeated(.H) || is_key_pressed_or_repeated(.LEFT)
}

is_right_pressed :: proc() -> bool {
	return is_key_pressed_or_repeated(.L) || is_key_pressed_or_repeated(.RIGHT)
}

is_down_pressed :: proc() -> bool {
	return is_key_pressed_or_repeated(.J) || is_key_pressed_or_repeated(.DOWN)
}

is_home_pressed :: proc() -> bool {
	return is_key_pressed_or_repeated(.HOME)
}

is_end_pressed :: proc() -> bool {
	return is_key_pressed_or_repeated(.END)
}

is_page_down_pressed :: proc() -> bool {
	return is_key_pressed_or_repeated(.PAGE_DOWN)
}

is_page_up_pressed :: proc() -> bool {
	return is_key_pressed_or_repeated(.PAGE_UP)
}

is_enter_pressed :: proc() -> bool {
	return rl.IsKeyPressed(.ENTER)
}

is_switch_views_pressed :: proc() -> bool {
	return rl.IsKeyPressed(.TAB);
}

is_launch_terminal_pressed :: proc() -> bool {
	return rl.IsKeyPressed(.T);
}

is_toggle_project_pressed :: proc() -> bool  {
	return rl.IsKeyPressed(.P);
}

is_start_finding_pressed :: proc() -> bool  {
	return rl.IsKeyPressed(.F);
}

is_navigate_to_list_item_pressed :: proc() -> bool {
	return is_enter_pressed() || is_right_pressed()
}

is_close_pressed :: proc() -> bool {
	if rl.IsKeyDown(.LEFT_CONTROL) && rl.IsKeyPressed(.W) {return true}
	if rl.IsKeyPressed(.ESCAPE) {return true}
	return false
}

move_to_idx_if_present :: proc(s: ^State, folder: string) -> bool {
	moved := false

	for entry, i in filtered_folder_entries {
		if entry.fullpath == folder {
			selected_entry.idx = i
			moved = true
			break
		}
	}

	return moved
}

update_errorf :: proc(format: string, args: ..any) {
	delete(current_error)

	if format == "" {
		current_error = ""
	} else {
		current_error = fmt.aprintf(format, ..args);
	}
	current_error_timer = ERROR_TIME

	fmt.printfln(format, ..args)
}

open_terminal_in_folder :: proc(s: ^State, folder: string) {
	// Also add folder as a project if we haven't already
	if project_idx(s, folder) == -1 {
		add_project(s, folder)
	}
	mark_folder_access_time(s, folder)

	desc := os.Process_Desc{
		command=[]string{"alacritty", "--working-directory", folder},
	}
	process, err := os.process_start(desc)
	if err != nil {
		update_errorf("Error opening terminal here: %v", os.error_string(err));
		return
	}
}

project_idx :: proc(s: ^State, path: string) -> int {
	for project_path, i in s.projects {
		if project_path == path {
			return i
		}
	}
	return -1
}

toggle_project :: proc(s: ^State, project_folder: string) {
	idx := project_idx(s, project_folder)
	if idx != -1 { 
		remove_project_by_idx(s, idx)
	} else {
		add_project(s, project_folder)
	}
}

add_project :: proc(s: ^State, fullpath: string, allocator := context.allocator) {
	append(&s.projects, strings.clone(fullpath, allocator));
	mark_folder_access_time(s, fullpath)
	savefile_dirty = true
	files_dirty = .Dirty
	projects_dirty = .Dirty
}

remove_project :: proc(s: ^State, fullpath: string, allocator := context.allocator) {
	idx := project_idx(s, s.current_folder)
	remove_project_by_idx(s, idx, allocator)
}

remove_project_by_idx :: proc(s: ^State, idx: int, allocator := context.allocator) {
	project_path := s.projects[idx]
	mark_folder_access_time(s, project_path)
	delete(project_path, allocator)
	ordered_remove(&s.projects, idx)
	files_dirty = .Dirty
	projects_dirty = .Dirty
	savefile_dirty = true
}

switch_views :: proc(s: ^State) {
	if s.screen == .Projects {
		s.screen = .Files
	} else {
		s.screen = .Projects
	}
}
