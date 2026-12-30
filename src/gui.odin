package main

import im "shared:imgui"
import "shared:imgui/imgui_impl_sdl3"
import "shared:imgui/imgui_impl_sdlgpu3"
import utils "utils"
import "core:strings"

gui_setup :: proc(app: ^AppContext) {
	app_log(app, "GUI: CreateContext starting")
	im.CHECKVERSION()
	ensure(im.CreateContext() != nil, "Failed to create ImGui context")
	app.gui_context_initialized = true
	app_log(app, "GUI: ImGui context created")
	app.gui_io = im.GetIO()
	app.gui_io.ConfigFlags += {.NavEnableKeyboard, .NavEnableGamepad}
	app.gui_ini_filename = utils.get_pref_path_cstring("config.ini", allocator=context.allocator)
	app.gui_io.IniFilename = app.gui_ini_filename
	im.StyleColorsDark()
	ensure(imgui_impl_sdl3.InitForSDLGPU(app.window), "Failed to initialise ImGui SDL3 backend")
	app.gui_sdl_initialized = true
	app_log(app, "GUI: SDL3 platform backend initialized")
	ensure(imgui_impl_sdlgpu3.Init({
		Device = app.gpu,
		ColorTargetFormat = app.swapchain_format,
		MSAASamples = ._1,
		SwapchainComposition = .SDR,
		PresentMode = app.present_mode,
	}), "Failed to initialise ImGui SDL GPU backend")
	app.gui_gpu_initialized = true
	app_log(app, "GUI: SDL GPU renderer backend initialized")
}

gui_cleanup :: proc(app: ^AppContext) {
	if app.gui_gpu_initialized { imgui_impl_sdlgpu3.Shutdown(); app.gui_gpu_initialized = false }
	if app.gui_sdl_initialized { imgui_impl_sdl3.Shutdown(); app.gui_sdl_initialized = false }
	if app.gui_context_initialized { im.DestroyContext(); app.gui_context_initialized = false }
	app.gui_io = nil
	if app.gui_ini_filename != nil { delete(app.gui_ini_filename); app.gui_ini_filename = nil }
}

gui_render :: proc(app: ^AppContext) {
	if app.frame_count <= 4 do app_log(app, "GUI: new frame")
	imgui_impl_sdlgpu3.NewFrame()
	imgui_impl_sdl3.NewFrame()
	im.NewFrame()

	if im.BeginMainMenuBar() {
		if im.BeginMenu("File") {
			if im.MenuItem("Settings") do app.show_settings_gui = true
			if im.MenuItem("Exit", "Esc") do app_request_quit(app, .SUCCESS)
			im.EndMenu()
		}
		im.EndMainMenuBar()
	}

	if im.Begin("ProjectTemplate", flags={.AlwaysAutoResize}) {
		im.Text("%s", cstring(APP_NAME))
		im.Text("Version: %s", cstring(APP_VERSION))
		im.Text("Platform: %s", cstring(APP_IDENTIFIER))
		im.Separator()
		im.Text("FPS: %.1f", app.gui_io.Framerate)
		if im.Button("Exit") do app_request_quit(app, .SUCCESS)
	}
	im.End()

	gui_render_settings(app)
	im.Render()
}

gui_render_settings :: proc(app: ^AppContext) {
	if !app.show_settings_gui do return
	if !im.Begin("Settings", &app.show_settings_gui, flags={.AlwaysAutoResize}) {
		im.End()
		return
	}

	if im.CollapsingHeader("Video") {
		width := i32(app.settings.video.width)
		if im.DragInt("Width", &width, 1.0, 1, 9999) {
			app.settings.video.width = width
			app.settings.dirty = true
		}
		height := i32(app.settings.video.height)
		if im.DragInt("Height", &height, 1.0, 1, 9999) {
			app.settings.video.height = height
			app.settings.dirty = true
		}
		if im.Checkbox("Fullscreen", &app.settings.video.fullscreen) {
			app.settings.dirty = true
		}
		if im.Checkbox("Borderless", &app.settings.video.borderless) {
			app.settings.dirty = true
		}
		if im.Checkbox("VSync", &app.settings.video.vsync) {
			app.settings.dirty = true
		}
		fps := i32(app.settings.video.fps_cap)
		if im.DragInt("FPS Cap", &fps, 1.0, 0, 9999) {
			app.settings.video.fps_cap = u32(fps)
			app.settings.dirty = true
		}
	}

	if im.CollapsingHeader("Graphics") {
		preview := cstring("Auto")
		if app.settings.graphics.driver != "" do preview = strings.clone_to_cstring(app.settings.graphics.driver, allocator=context.temp_allocator)
		if im.BeginCombo("GPU driver", preview) {
			if im.Selectable("Auto", app.settings.graphics.driver == "") {
				app.settings.graphics.driver = ""
			app.settings.dirty = true
			}
			drivers, _ := get_driver_names()
			defer delete(drivers)
			for driver in drivers {
				if im.Selectable(driver, app.settings.graphics.driver == string(driver)) {
					app.settings.graphics.driver = string(driver)
					app.settings.dirty = true
				}
			}
			im.EndCombo()
		}
		im.TextDisabled("Driver changes take effect after restart")
	}

	if im.CollapsingHeader("Audio") {
		if im.DragFloat("Master Volume", &app.settings.audio.master_volume, 0.01, 0.0, 2.0, "%.2f") {
			app.settings.dirty = true
		}
		if im.DragFloat("Music Volume", &app.settings.audio.music_volume, 0.01, 0.0, 2.0, "%.2f") {
			app.settings.dirty = true
		}
		if im.DragFloat("SFX Volume", &app.settings.audio.sfx_volume, 0.01, 0.0, 2.0, "%.2f") {
			app.settings.dirty = true
		}
	}

	im.End()
	apply_live_settings(app)
}
