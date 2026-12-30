package main

import "core:strings"
import "core:slice"
import "im"
import rl "vendor:raylib"
import "im/rect"
import "core:os"
import "core:fmt"
import "core:log"

BACKGROUND :: im.Color{255, 255, 255, 255}
FOREGROUND :: im.Color{0, 0, 0, 255}
ERROR :: im.Color{255, 0, 0, 255}

IS_DEBUGGING :: false

current_error := ""
save_count := 0
handled := false

savefile_dirty: bool
files_dirty: bool
projects_dirty: bool

main :: proc() {
	s := program_init()
	program_run(&s)
}

program_init :: proc() -> State {
	ui_init_file_picker()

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
		if !render_frame(s) { break }
	}
}

render_frame :: proc(s: ^State) -> bool {
	if is_close_pressed() {
		return false
	}

	handled = false

	im.options().color = BACKGROUND
	im.clear_rect()

	im.options().color = FOREGROUND
	im.options().font_size = 30

	status_bar_height := im.line_height()

	im.begin_rect({0, 0, im.width(), status_bar_height}); {
		switch s.screen {
		case .Projects:
			im.rect_draw_text("Projects")
		case .Files:
			im.rect_draw_text("Files")
		}
	}; im.end();

	im.begin_rect({0, status_bar_height, im.width(), im.height() - status_bar_height}); {
		switch s.screen {
		case .Projects: render_project_picker(s)
		case .Files:    render_file_picker(s)
		}
	}; im.end()

	im.begin_rect({0, im.height() - status_bar_height, im.width(), im.height()}); {
		num_items: int
		switch s.screen {
		case .Projects:
			im.rect_draw_textf("%v projects", len(s.projects))
		case .Files:
			im.rect_draw_textf("%v folders", len(current_folder_entries))
		}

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
		switch {
		case is_back_pressed():
			if s.screen == .Projects {
				s.screen = .Files
				move_to_folder(s, s.current_folder)
			}
		case is_switch_views_pressed():
			switch_views(s)
		case:
			handled = true
		}
	}

	if savefile_dirty {
		savefile_dirty = false
		save_state(s)
	}

	return true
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

// It's important we prefix these with ctrl, so that it doesn't clash with finding, which is us just typing things
is_launch_terminal_pressed :: proc() -> bool { return rl.IsKeyDown(.LEFT_CONTROL) && rl.IsKeyPressed(.T); }
is_toggle_project_pressed :: proc() -> bool  { return rl.IsKeyDown(.LEFT_CONTROL) && rl.IsKeyPressed(.P); }

is_navigate_to_list_item_pressed :: proc() -> bool {
	return is_enter_pressed() || is_right_pressed()
}

is_close_pressed :: proc() -> bool {
	return rl.IsKeyDown(.LEFT_CONTROL) && rl.IsKeyPressed(.W) 
}

is_back_pressed :: proc() -> bool {
	return rl.IsKeyPressed(.ESCAPE)
}

move_to_idx_if_present :: proc(s: ^State, folder: string) -> bool {
	moved := false

	for entry, i in current_folder_entries {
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

	log.logf(.Error, format, ..args);
}

open_terminal_here :: proc(s: ^State) {
	if project_idx(s, s.current_folder) == -1 {
		add_project(s, s.current_folder)
	}

	desc := os.Process_Desc{
		command=[]string{"alacritty", "--working-directory", s.current_folder},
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

toggle_project_here :: proc(s: ^State) {
	idx := project_idx(s, s.current_folder)
	if idx != -1 { 
		remove_project_by_idx(s, idx)
	} else {
		add_project(s, s.current_folder)
	}
}

add_project :: proc(s: ^State, fullpath: string, allocator := context.allocator) {
	append(&s.projects, strings.clone(fullpath, allocator));
	savefile_dirty = true
}

remove_project :: proc(s: ^State, fullpath: string, allocator := context.allocator) {
	idx := project_idx(s, s.current_folder)
	remove_project_by_idx(s, idx, allocator)
}

remove_project_by_idx :: proc(s: ^State, idx: int, allocator := context.allocator) {
	project_path := s.projects[idx]
	delete(project_path, allocator)
	ordered_remove(&s.projects, idx)
	savefile_dirty = true
}

switch_views :: proc(s: ^State) {
	if s.screen == .Projects {
		s.screen = .Files
	} else {
		s.screen = .Projects
	}
}
