package main

import "core:encoding/ini"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"
import sdl "vendor:sdl3"
import utils "utils"

Settings :: struct {
	video:   VideoSettings,
	graphics: GraphicsSettings,
	audio:   AudioSettings,
	dirty:   bool,
}

VideoSettings :: struct {
	width:     i32,
	height:    i32,
	fullscreen: bool,
	borderless: bool,
	vsync:     bool,
	fps_cap:   u32,
}

GraphicsSettings :: struct {
	driver: string,
}

AudioSettings :: struct {
	master_volume: f32,
	music_volume:  f32,
	sfx_volume:    f32,
}

video_settings_default :: proc() -> VideoSettings {
	return {
		width = 1280,
		height = 720,
		fullscreen = false,
		borderless = false,
		vsync = false,
		fps_cap = 0,
	}
}

graphics_settings_default :: proc() -> GraphicsSettings {
	return {
		driver = "",
	}
}

audio_settings_default :: proc() -> AudioSettings {
	return {
		master_volume = 1.0,
		music_volume = 1.0,
		sfx_volume = 1.0,
	}
}

default_settings :: proc() -> Settings {
	return {
		video = video_settings_default(),
		graphics = graphics_settings_default(),
		audio = audio_settings_default(),
		dirty = false,
	}
}

settings_path :: proc() -> string {
	return utils.get_pref_path_string("settings.ini")
}

load_settings :: proc() -> Settings {
	path := settings_path()
	contents, size := utils.load_file(path)
	if contents == nil {
		sdl.Log("Settings file not found at %s, using defaults", path)
		return default_settings()
	}
	defer sdl.free(contents)

	content := string(slice.from_ptr(cast(^byte)contents, int(size)))

	it := ini.iterator_from_string(content)
	settings := default_settings()

	for {
		key, value, ok := ini.iterate(&it)
		if !ok do break
		switch it.section {
		case "video":
			switch key {
			case "width":
				if v, ok1 := strconv.parse_int(value, 10); ok1 {
					settings.video.width = i32(clamp(v, 1, 9999))
				}
			case "height":
				if v, ok2 := strconv.parse_int(value, 10); ok2 {
					settings.video.height = i32(clamp(v, 1, 9999))
				}
			case "fullscreen":
				settings.video.fullscreen = parse_bool(value)
			case "borderless":
				settings.video.borderless = parse_bool(value)
			case "vsync":
				settings.video.vsync = parse_bool(value)
			case "fps_cap":
				if v, ok3 := strconv.parse_uint(value, 10); ok3 {
					settings.video.fps_cap = u32(min(v, 9999))
				}
			}
		case "graphics":
			switch key {
			case "driver":
				switch value {
				case "vulkan": settings.graphics.driver = "vulkan"
				case "direct3d12": settings.graphics.driver = "direct3d12"
				case "metal": settings.graphics.driver = "metal"
				case: settings.graphics.driver = ""
				}
			}
		case "audio":
			switch key {
			case "master_volume":
				if v, ok4 := strconv.parse_f32(value); ok4 {
					settings.audio.master_volume = clamp(v, 0, 2)
				}
			case "music_volume":
				if v, ok5 := strconv.parse_f32(value); ok5 {
					settings.audio.music_volume = clamp(v, 0, 2)
				}
			case "sfx_volume":
				if v, ok6 := strconv.parse_f32(value); ok6 {
					settings.audio.sfx_volume = clamp(v, 0, 2)
				}
			}
		}
	}

	sdl.Log("Loaded settings from %s", path)
	return settings
}

save_settings :: proc(settings: ^Settings) -> bool {
	if !settings.dirty {
		return true // nothing changed, nothing to write
	}

	path := settings_path()

	b: strings.Builder
	_, init_err := strings.builder_init(&b, context.allocator)
	if init_err != nil {
		sdl.Log("Failed to allocate settings buffer")
		return false
	}
	defer strings.builder_destroy(&b)

	fmt.sbprintf(&b, "[video]\n")
	fmt.sbprintf(&b, "width = %d\n", settings.video.width)
	fmt.sbprintf(&b, "height = %d\n", settings.video.height)
	fmt.sbprintf(&b, "fullscreen = %t\n", settings.video.fullscreen)
	fmt.sbprintf(&b, "borderless = %t\n", settings.video.borderless)
	fmt.sbprintf(&b, "vsync = %t\n", settings.video.vsync)
	fmt.sbprintf(&b, "fps_cap = %d\n", settings.video.fps_cap)
	fmt.sbprintf(&b, "\n")
	fmt.sbprintf(&b, "[graphics]\n")
	fmt.sbprintf(&b, "driver = %s\n", settings.graphics.driver)
	fmt.sbprintf(&b, "\n")
	fmt.sbprintf(&b, "[audio]\n")
	fmt.sbprintf(&b, "master_volume = %.2f\n", settings.audio.master_volume)
	fmt.sbprintf(&b, "music_volume = %.2f\n", settings.audio.music_volume)
	fmt.sbprintf(&b, "sfx_volume = %.2f\n", settings.audio.sfx_volume)

	file_content := strings.to_string(b)
	// Keep the previous settings file intact if writing the replacement fails.
	temp_path := fmt.tprintf("%s.tmp", path)
	write_err := os.write_entire_file_from_string(temp_path, file_content)
	if write_err != nil {
		_ = os.remove(temp_path)
		sdl.Log("Failed to write temporary settings file %s: %s", temp_path, write_err)
		return false
	}
	if rename_err := os.rename(temp_path, path); rename_err != nil {
		_ = os.remove(temp_path)
		sdl.Log("Failed to replace settings file %s: %s", path, rename_err)
		return false
	}

	sdl.Log("Saved settings to %s", path)
	settings.dirty = false
	return true
}

parse_bool :: proc(s: string) -> bool {
	if strings.equal_fold(s, "true") || s == "1" || strings.equal_fold(s, "yes") || strings.equal_fold(s, "on") {
		return true
	}
	return false
}
