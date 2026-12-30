package main

List_Nav_index :: struct {
	idx: int,
}

// Common recomputation pattern in lists:
// dirty           -> compute base list -> filter is dirty
// filter is dirty -> fitler the list -> clean
// clean           -> do nothing
DirtyStatus :: enum {
	Clean,
	FilterDirty,
	Dirty,
}

handle_list_navigation :: proc (nav: ^List_Nav_index, lo, hi: int) -> (handled: bool) {
	handled = true
	switch {
	case is_down_pressed():      nav.idx += 1
	case is_up_pressed():        nav.idx -= 1
	case is_page_down_pressed(): nav.idx += 10
	case is_page_up_pressed():   nav.idx -= 10
	case is_home_pressed():      nav.idx = lo
	case is_end_pressed():       nav.idx = hi - 1
	case:
		handled = false;
	}

	if handled {
		list_navigation_fix_idx(nav, lo, hi)
	}

	return
}

list_navigation_fix_idx :: proc(nav: ^List_Nav_index, lo, hi: int) {
	if nav.idx < lo  {nav.idx = lo}
	if nav.idx >= hi {nav.idx = hi - 1}
}

