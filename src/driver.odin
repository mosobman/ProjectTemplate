package main

import sdl "vendor:sdl3"

// Available render drivers
@require_results
get_driver_names :: proc() -> (drivers: []cstring, count: i32) {
	all_count := sdl.GetNumGPUDrivers()
	drivers = make([]cstring, all_count)
	for d in 0 ..< all_count {
		name := sdl.GetGPUDriver(d)
		if name == "vulkan" || name == "direct3d12" || name == "metal" {
			drivers[count] = name
			count += 1
		}
	}
	drivers = drivers[:count]
	return
}

// Return first driver found in priority list or empty cstring
set_driver_by_priority :: proc(priority_list: []cstring) -> (driver: cstring) {
	driver_list, _ := get_driver_names()
	defer delete(driver_list)
	for priority in priority_list {
		for d in driver_list {
			if d == priority {
				return priority
			}
		}
	}
	return
}

// set driver based on priority per OS type
load_and_set_driver :: proc() -> (driver: cstring) {
	return load_and_set_driver_with_preference("")
}

// set driver based on priority per OS type, optionally preferring a named driver.
load_and_set_driver_with_preference :: proc(preferred: string) -> (driver: cstring) {
	when ODIN_OS == .Linux {
		driver = set_driver_by_priority({"vulkan"})
	} else when ODIN_OS == .Windows {
		driver = set_driver_by_priority({"direct3d12", "vulkan"})
	} else when ODIN_OS == .Darwin { // metal supported on macOS 10.14+ and iOS/tvOS 13.0+
		driver = set_driver_by_priority({"metal"})
	} else {
		driver = set_driver_by_priority({"vulkan", "metal", "direct3d12"})
	}

	// If a preferred driver was requested and is available, use it instead.
	if preferred != "" {
		driver_list, _ := get_driver_names()
		defer delete(driver_list)
		for d in driver_list {
			if string(d) == preferred {
				driver = d
				break
			}
		}
	}

	if driver == nil {
		return nil
	}
	sdl.Log("Loaded '%s' GPU driver.", driver)
	return
}
