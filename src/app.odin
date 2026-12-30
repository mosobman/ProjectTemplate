package main

import "core:c"
import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"
import img "vendor:sdl3/image"
import im "shared:imgui"
import "shared:imgui/imgui_impl_sdl3"
import "shared:imgui/imgui_impl_sdlgpu3"
import utils "utils"

AppContext :: struct {
	window:       ^sdl.Window,
	gpu:          ^sdl.GPUDevice,
	swapchain_format: sdl.GPUTextureFormat,
	shader_format:    sdl.GPUShaderFormatFlag,
	present_mode:     sdl.GPUPresentMode,
	app_quit:         sdl.AppResult,
	settings:         Settings,
	audio:            AudioSystem,
	last_applied_video: VideoSettings,
	graphics:         GraphicsStruct,
	gui_context_initialized: bool,
	gui_sdl_initialized: bool,
	gui_gpu_initialized: bool,
	gui_io: ^im.IO,
	gui_ini_filename: cstring,
	last_frame_start_ns: u64,
	frame_count: u64,
	debug_log_path: string,
	show_settings_gui: bool,
}

app_log :: proc(app: ^AppContext, message: string) {
	sdl.Log("%s", message)
	if app == nil || app.debug_log_path == "" do return
	// The file log remains available when a Windows GUI build has no console.
	file, err := os.open(app.debug_log_path, {.Write, .Append, .Create})
	if err != nil do return
	_, _ = os.write_string(file, fmt.tprintf("%s\n", message))
	_ = os.close(file)
}

Fail :: proc(message: cstring) -> sdl.AppResult {
	sdl.LogError(c.int(sdl.LogCategory.CUSTOM), "%s (%s)", message, sdl.GetError())
	return .FAILURE
}

app_request_quit :: proc(app: ^AppContext, result: sdl.AppResult) {
	app.app_quit = result
}

app_init :: proc(appstate: ^^AppContext) -> sdl.AppResult {
	app := new(AppContext)
	appstate^ = app
	app.app_quit = .CONTINUE
	app.present_mode = .IMMEDIATE
	app.debug_log_path = utils.get_pref_path_string("startup.log", allocator=context.allocator)
	_ = os.write_entire_file_from_string(app.debug_log_path, "")
	app_log(app, "AppInit: entered")

	// Load settings early so window and driver can respect them.
	app.settings = load_settings()
	app_log(app, fmt.tprintf("AppInit: settings loaded (vsync=%t, driver=%s)", app.settings.video.vsync, app.settings.graphics.driver))
	app.last_applied_video = app.settings.video

	if !sdl.SetAppMetadata(APP_NAME, APP_VERSION, APP_IDENTIFIER) {
		app_log(app, "AppInit: SetAppMetadata failed")
		return Fail("SDL app metadata setup failed")
	}
	if !sdl.Init({.VIDEO, .AUDIO}) {
		app_log(app, fmt.tprintf("AppInit: SDL.Init failed: %s", sdl.GetError()))
		return Fail("SDL initialisation failed")
	}
	app_log(app, "AppInit: SDL video/audio initialized")

	driver := load_and_set_driver_with_preference(app.settings.graphics.driver)
	app_log(app, fmt.tprintf("AppInit: selected GPU driver %s", driver))
	if driver == nil do return Fail("No supported SDL GPU driver was found")
	app.gpu, _ = utils.create_gpu(driver)
	app_log(app, fmt.tprintf("AppInit: GPU device creation %s", app.gpu != nil))
	if app.gpu == nil do return Fail("GPU device creation failed")

	active_driver := sdl.GetGPUDeviceDriver(app.gpu)
	if active_driver == nil do return Fail("Could not determine active GPU driver")
	switch string(active_driver) {
	case "vulkan":    app.shader_format = .SPIRV
	case "direct3d12": app.shader_format = .DXIL
	case "metal":     app.shader_format = .MSL
	case: return Fail("Active GPU driver has no supported shader format")
	}
	app_log(app, fmt.tprintf("AppInit: active GPU=%s shader format=%v", active_driver, app.shader_format))

	if app.settings.video.vsync {
		app.present_mode = .VSYNC
	} else {
		app.present_mode = .IMMEDIATE
	}

	props := sdl.CreateProperties()
	defer sdl.DestroyProperties(props)
	sdl.SetStringProperty(props, sdl.PROP_WINDOW_CREATE_TITLE_STRING, APP_NAME)
	sdl.SetNumberProperty(props, sdl.PROP_WINDOW_CREATE_X_NUMBER, i64(sdl.WINDOWPOS_CENTERED))
	sdl.SetNumberProperty(props, sdl.PROP_WINDOW_CREATE_Y_NUMBER, i64(sdl.WINDOWPOS_CENTERED))
	sdl.SetNumberProperty(props, sdl.PROP_WINDOW_CREATE_WIDTH_NUMBER, i64(app.settings.video.width))
	sdl.SetNumberProperty(props, sdl.PROP_WINDOW_CREATE_HEIGHT_NUMBER, i64(app.settings.video.height))
	sdl.SetBooleanProperty(props, sdl.PROP_WINDOW_CREATE_RESIZABLE_BOOLEAN, true)
	sdl.SetBooleanProperty(props, sdl.PROP_WINDOW_CREATE_FULLSCREEN_BOOLEAN, app.settings.video.fullscreen)
	sdl.SetBooleanProperty(props, sdl.PROP_WINDOW_CREATE_BORDERLESS_BOOLEAN, app.settings.video.borderless)

	app.window = sdl.CreateWindowWithProperties(props)
	app_log(app, fmt.tprintf("AppInit: window creation %s", app.window != nil))
	if app.window == nil do return Fail("Window creation failed")
	if !sdl.ClaimWindowForGPUDevice(app.gpu, app.window) {
		app_log(app, fmt.tprintf("AppInit: ClaimWindowForGPUDevice failed: %s", sdl.GetError()))
		return Fail("Could not claim window for GPU device")
	}
	if !sdl.SetGPUSwapchainParameters(app.gpu, app.window, .SDR, app.present_mode) {
		app_log(app, fmt.tprintf("AppInit: swapchain parameter setup failed: %s", sdl.GetError()))
		return Fail("Could not configure the swapchain")
	}
	app.swapchain_format = sdl.GetGPUSwapchainTextureFormat(app.gpu, app.window)
	app_log(app, fmt.tprintf("AppInit: swapchain format=%v", app.swapchain_format))
	if app.swapchain_format == .INVALID do return Fail("Invalid swapchain format")
	_ = sdl.SetGPUAllowedFramesInFlight(app.gpu, 1)
	app_log(app, "AppInit: starting graphics_init")
	if !graphics_init(app) do return Fail("Graphics initialisation failed")
	app_log(app, "AppInit: graphics_init complete")

	app_log(app, "AppInit: starting gui_setup")
	gui_setup(app)
	app_log(app, "AppInit: gui_setup complete")
	app_log(app, "AppInit: starting audio_init")
	audio_init(app)
	app_log(app, "AppInit: audio_init returned")

	// Set window icon from staged AppIcon.png
	icon_path := utils.get_base_path_cstring("AppIcon.png")
	defer delete(icon_path)
	icon_surface := img.Load(icon_path)
	if icon_surface != nil {
		if !sdl.SetWindowIcon(app.window, icon_surface) {
			sdl.Log("Failed to set window icon: %s", sdl.GetError())
		}
		sdl.DestroySurface(icon_surface)
	} else {
		sdl.Log("Could not load window icon from %s: %s", icon_path, sdl.GetError())
	}
	sdl.ShowWindow(app.window)
	app_log(app, "AppInit: window shown; initialization complete")

	sdl.Log("%s boilerplate initialised", cstring(APP_NAME))
	return .CONTINUE
}

app_event :: proc(app: ^AppContext, event: ^sdl.Event) -> sdl.AppResult {
	imgui_impl_sdl3.ProcessEvent(event)
	#partial switch event.type {
	case .QUIT:
		app_request_quit(app, .SUCCESS)
	case .KEY_DOWN:
		if event.key.repeat do return .CONTINUE
		if event.key.key == sdl.K_ESCAPE && (app.gui_io == nil || !app.gui_io.WantCaptureKeyboard) do app_request_quit(app, .SUCCESS)
	}
	return .CONTINUE
}

app_iterate :: proc(app: ^AppContext) -> sdl.AppResult {
	if app.app_quit != .CONTINUE do return app.app_quit
	frame_start := sdl.GetTicksNS()
	app.frame_count += 1
	if app.frame_count <= 4 do app_log(app, fmt.tprintf("AppIterate: frame %d entered", app.frame_count))
	dt := f32(frame_start-app.last_frame_start_ns) / 1_000_000_000.0
	if app.last_frame_start_ns == 0 || dt <= 0 || dt > 0.25 do dt = 1.0 / 60.0
	app.last_frame_start_ns = frame_start
	audio_update(app, dt)

	gui_render(app)
	if app.frame_count <= 4 do app_log(app, "AppIterate: gui_render complete")
	draw_data := im.GetDrawData()

	cmdbuf := sdl.AcquireGPUCommandBuffer(app.gpu)
	if cmdbuf == nil {
		app_log(app, fmt.tprintf("AppIterate: GPU command buffer acquisition failed: %s", sdl.GetError()))
		return Fail("Could not acquire GPU command buffer")
	}

	swapchain_texture: ^sdl.GPUTexture
	if !sdl.WaitAndAcquireGPUSwapchainTexture(cmdbuf, app.window, &swapchain_texture, nil, nil) {
		app_log(app, fmt.tprintf("AppIterate: swapchain texture acquisition failed: %s", sdl.GetError()))
		_ = sdl.CancelGPUCommandBuffer(cmdbuf)
		return Fail("Could not acquire swapchain texture")
	}

	if swapchain_texture != nil {
		clear_target := sdl.GPUColorTargetInfo{
			texture = swapchain_texture,
			clear_color = {0.08, 0.10, 0.14, 1.0},
			load_op = .CLEAR,
			store_op = .STORE,
		}
		if !graphics_render(app, cmdbuf, &clear_target) {
			app_log(app, fmt.tprintf("AppIterate: graphics_render failed: %s", sdl.GetError()))
			_ = sdl.CancelGPUCommandBuffer(cmdbuf)
			return Fail("Could not begin render pass")
		}

		imgui_impl_sdlgpu3.PrepareDrawData(draw_data, cmdbuf)
		ui_target := sdl.GPUColorTargetInfo{
			texture = swapchain_texture,
			load_op = .LOAD,
			store_op = .STORE,
		}
		ui_pass := sdl.BeginGPURenderPass(cmdbuf, &ui_target, 1, nil)
		if ui_pass != nil {
			imgui_impl_sdlgpu3.RenderDrawData(draw_data, cmdbuf, ui_pass)
			sdl.EndGPURenderPass(ui_pass)
		}
	}

	if !sdl.SubmitGPUCommandBuffer(cmdbuf) {
		app_log(app, fmt.tprintf("AppIterate: command submit failed: %s", sdl.GetError()))
		return Fail("GPU command submission failed")
	}
	if app.frame_count <= 4 do app_log(app, "AppIterate: frame submitted successfully")
	if app.settings.dirty do _ = save_settings(&app.settings)
	im.UpdatePlatformWindows()
	im.RenderPlatformWindowsDefault()
	if app.settings.video.fps_cap > 0 {
		frame_ns := 1_000_000_000 / u64(app.settings.video.fps_cap)
		elapsed := sdl.GetTicksNS() - frame_start
		if elapsed < frame_ns do sdl.DelayNS(frame_ns - elapsed)
	}
	free_all(context.temp_allocator)
	return app.app_quit
}

apply_live_settings :: proc(app: ^AppContext) {
	video := app.settings.video
	previous := app.last_applied_video
	if app.window != nil {
		if video.width != previous.width || video.height != previous.height {
			if !sdl.SetWindowSize(app.window, c.int(video.width), c.int(video.height)) {
				sdl.Log("Could not apply window size: %s", sdl.GetError())
				app.settings.video.width = previous.width
				app.settings.video.height = previous.height
			}
		}
		if video.fullscreen != previous.fullscreen && !sdl.SetWindowFullscreen(app.window, video.fullscreen) {
			sdl.Log("Could not apply fullscreen setting: %s", sdl.GetError())
			app.settings.video.fullscreen = previous.fullscreen
		}
		if video.borderless != previous.borderless && !sdl.SetWindowBordered(app.window, !video.borderless) {
			sdl.Log("Could not apply borderless setting: %s", sdl.GetError())
			app.settings.video.borderless = previous.borderless
		}
		if video.vsync != previous.vsync {
			mode := sdl.GPUPresentMode(.IMMEDIATE)
			if video.vsync do mode = .VSYNC
			if sdl.SetGPUSwapchainParameters(app.gpu, app.window, .SDR, mode) {
				app.present_mode = mode
			} else {
				sdl.Log("Could not apply VSync setting: %s", sdl.GetError())
				app.settings.video.vsync = previous.vsync
			}
		}
	}
	app.last_applied_video = app.settings.video
}

app_quit :: proc(app: ^AppContext, result: sdl.AppResult) {
	if app != nil {
		app_log(app, fmt.tprintf("AppQuit: entered with result=%v", result))
		save_settings(&app.settings)
		audio_shutdown(app)
		if app.graphics.initialized do graphics_quit(app)
		gui_cleanup(app)
		if app.window != nil {
			if app.gpu != nil do sdl.ReleaseWindowFromGPUDevice(app.gpu, app.window)
			sdl.DestroyWindow(app.window)
		}
		if app.gpu != nil do sdl.DestroyGPUDevice(app.gpu)
		if app.debug_log_path != "" do delete(app.debug_log_path)
		free(app)
	}
	if result == .SUCCESS {
		sdl.Log("%s exited successfully", cstring(APP_NAME))
	} else {
		sdl.Log("%s exited with failure", cstring(APP_NAME))
	}
	sdl.Quit()
}
