package main

filter_dynamic_in_place :: proc(items: ^[dynamic]$T, keep: proc(item: T) -> bool) {
    write := 0
    for item in items^ {
        if keep(item) {
            items^[write] = item
            write += 1
        }
    }
    resize(items, write)
}
