package main

import "core:container/avl"
import "core:os"
import "core:fmt"
import win32 "core:sys/windows"

foreign import kernel32 "system:Kernel32.lib"

@(default_calling_convention="system")
foreign kernel32 {
    GetLogicalDrives :: proc() -> win32.DWORD ---
}

win_get_logical_drives :: proc(allocator := context.allocator) -> ([]string, win32.DWORD) {
    mask := GetLogicalDrives()
    if mask == 0 {
        return {}, win32.GetLastError()
    }

    drives := make([dynamic]string, allocator)
    for i in u32(0)..<26 {
        if (mask & (1 << i)) != 0 {
            drive_name := fmt.aprintf("%c:\\", rune('A' + i), allocator = allocator)
            append(&drives, drive_name)
        }
    }

    return drives[:], 0
}

delete_logical_drives_slice :: proc(drives: []string, allocator := context.allocator) {
    for drive in drives {
        delete(drive, allocator)
    }
    delete(drives, allocator)
}
