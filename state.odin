package main

import "core:slice"
import "core:encoding/cbor"
import "core:encoding/json"
import "core:time"
import "core:os"
import "core:fmt"

SAVE_FILE :: "./save.bin"
SAVE_FILE_JSON :: "./save.json"

State :: struct {
	screen: AppScreen,
	current_folder:           string,
	folders_last_accessed_at: map[string]time.Time,
	projects: [dynamic]string,
}

AppScreen :: enum {
	Projects,
	Files,
}

// Frees the temp allocator btw
load_state :: proc(temp_allocator := context.temp_allocator) -> (state: State) {
	file, err := os.open(SAVE_FILE, {.Read})
	defer os.close(file)

	if err == .Not_Exist {
		return
	}

	if err != nil {
		update_errorf("Error loading save: %v", os.error_string(err))
		return
	}

	r := os.to_reader(file)
	cbor.unmarshal_from_reader(r, &state, temp_allocator=temp_allocator)
	free_all(temp_allocator)

	// Validate projects (folders and such may have been deleted)
	// TODO: use slice.filter if possible
	filter_dynamic_in_place(&state.projects, proc(project_path: string) -> bool {
		if !os.is_dir(project_path) {
			return false
		}

		return true;
	})

	return
}

// Frees the temp allocator btw
save_state :: proc(s: ^State, temp_allocator := context.temp_allocator) {
	file, err := os.open(SAVE_FILE, {.Write, .Create, .Trunc});
	defer os.close(file)
	if err != nil {
		update_errorf("Error opening savefile for writing: %v", err)
		return
	}

	w := os.to_writer(file)
	marshall_err := cbor.marshal_into_writer(w, s^, temp_allocator=temp_allocator)
	if marshall_err != nil {
		update_errorf("Error saving state: %v", marshall_err)
		return
	}
	defer free_all(temp_allocator)

	if IS_DEBUGGING {
		fmt.println("but reflect says:")
		file, err := os.open(SAVE_FILE_JSON, {.Write, .Create, .Trunc});
		defer os.close(file)
		assert(err == nil)

		w := os.to_writer(file)
		opts := json.Marshal_Options {
			pretty = true
		}
		json.marshal_to_writer(w, s, opts)
	}

	save_count += 1
}
