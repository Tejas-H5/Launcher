package main

import "core:slice"
import "im"

selected_project: List_Nav_index

render_project_picker :: proc(s: ^State, m: ^f32) {
	line_height := im.line_height()

	if projects_dirty {
		projects_dirty = false
		// NOTE: if we didn't do this through the recency map, it could be simpler - 
		// we could just move the one we enter to the start.
		// And the file picker could just remember which folder each child was currently focusing.
		// I'd like to try using the recency map though. It has been surprisingly flexible and useful so far.
		slice.sort_by_with_data(s.projects[:], proc(a, b: string, data: rawptr) -> bool {
			s := cast(^State)data
			a_recency, a_opened_before := s.folders_last_accessed_at[a]
			b_recency, b_opened_before := s.folders_last_accessed_at[b]
			if a_opened_before && !b_opened_before { return true }
			if !a_opened_before && b_opened_before { return false }
			return a_recency._nsec > b_recency._nsec
		}, s)
		selected_project.idx = 0
		savefile_dirty = true // one frame of delay before fixing the savefile SMH
	}

	im.begin_split_y(m, im.height() - line_height); {
		im.clip_rect()

		im.begin(); {
			scroll_point := im.height() / 2
			scroll_to_item := f32(selected_project.idx) * im.line_height()
			if scroll_to_item > scroll_point {
				im.options().rect.y0 = im.options().rect.y0 - scroll_to_item + scroll_point
			}

			m := im.rect().y0
			height := im.line_height()

			if len(s.projects) > 0 {
				for project, i in s.projects {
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
					im.rect_draw_textf("Empty folder")
				}; im.end()
			}
		}; im.end()
	}; im.end()

	if !handled {
		handled = handle_list_navigation(&selected_project, 0, len(s.projects));
	}
	if !handled {
		handled = true
		switch {
		case is_navigate_to_list_item_pressed():
			project_fullpath, ok := slice.get(s.projects[:], selected_project.idx)
			if ok {
				move_to_folder(s, project_fullpath)
			}
		case:
			handled = false
		}
	}
}

