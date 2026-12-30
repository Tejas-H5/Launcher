package main

import "core:time"
import "core:slice"
import "core:strings"
import "im"

selected_project: List_Nav_index
filtered_projects: [dynamic]string
projects_dirty: DirtyStatus

render_project_picker :: proc(s: ^State) {
	line_height := im.line_height()

	if projects_dirty != .Clean {
		recompute_projects(s)
		assert(projects_dirty == .Clean)
	}

	im.clip_rect()

	im.begin(); {
		scroll_point := im.height() / 2
		scroll_to_item := f32(selected_project.idx) * im.line_height()
		if scroll_to_item > scroll_point {
			im.options().rect.y0 = im.options().rect.y0 - scroll_to_item + scroll_point
		}

		m := im.rect().y0
		height := im.line_height()

		if len(filtered_projects) > 0 {
			for project, i in filtered_projects {
				is_selected := i == selected_project.idx
				im.begin_split_y(&m, m + height); {
					ui_update_style(is_selected)
					im.rect_draw_textf("%v", project)

					im.options().cursor_x += 40

					ui_draw_navigate_into_text(is_selected=is_selected, is_navigable=true)
				}; im.end()
			}
		} else {
			im.begin_split_y(&m, m + height); {
				im.rect_draw_textf("No projects yet! Add some then come back")
			}; im.end()
		}
	}; im.end()

	if !handled {
		handled = handle_list_navigation(&selected_project, 0, len(filtered_projects));
	}
	if !handled {
		switch {
		case is_navigate_to_list_item_pressed():
			project_fullpath, ok := slice.get(filtered_projects[:], selected_project.idx)
			if ok {
				move_to_folder(s, project_fullpath)
			}
			handled = true
		}
	}
}

recompute_projects :: proc(s: ^State) {
	if projects_dirty == .Dirty {
		// Sort them alphabetically. This helps with a sense of place. 
		// Alongside the filter and the autonavigator that puts us on the last project we did,
		// we don't need to sort by recency
		slice.sort(s.projects[:])
		selected_project.idx = 0
		savefile_dirty = true // one frame of delay before fixing the savefile SMH
		projects_dirty = .FilterDirty
	}

	if projects_dirty == .FilterDirty {
		find_str := get_find_str()

		clear(&filtered_projects)

		if find_str == "" {
			for project in s.projects {
				append(&filtered_projects, project)
			}
		} else {
			filter_str_lower := strings.to_lower(find_str, allocator=context.temp_allocator)
			for project in s.projects {
				path_lower := strings.to_lower(project, allocator=context.temp_allocator)
				if !matches_find_filter(path_lower, filter_str_lower) {continue}
				append(&filtered_projects, project)
			}
		}

		// Retain consistency with the file picker by selecting the most recent
		most_recent_idx: int
		if len(filtered_projects) > 0 {
			most_recent_last_accessed: time.Time
			for project, i in filtered_projects {
				last_accessed := s.folders_last_accessed_at[project]
				if last_accessed._nsec > most_recent_last_accessed._nsec {
					most_recent_last_accessed = last_accessed
					most_recent_idx = i
				}
			}
		}
		selected_project.idx = most_recent_idx

		projects_dirty = .Clean
	}
}
