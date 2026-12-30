package main

import sdl "vendor:sdl3"

GraphicsStruct :: struct {
	initialized: bool,
}

graphics_init :: proc(app: ^AppContext) -> bool {
	app_log(app, "Graphics: initializing clear renderer")
	sdl.Log("[GraphicsInit] initialising minimal renderer")
	app.graphics.initialized = true
	app_log(app, "Graphics: initialized")
	return true
}

graphics_update_camera :: proc(app: ^AppContext) {
	// No-op: template project has no scene camera.
}

graphics_render :: proc(app: ^AppContext, cmdbuf: ^sdl.GPUCommandBuffer, swapchain_target: ^sdl.GPUColorTargetInfo) -> bool {
	if app.frame_count <= 4 do app_log(app, "Graphics: begin clear render pass")
	if !app.graphics.initialized || swapchain_target == nil do return false
	pass := sdl.BeginGPURenderPass(cmdbuf, swapchain_target, 1, nil)
	if pass == nil do return false
	sdl.EndGPURenderPass(pass)
	if app.frame_count <= 4 do app_log(app, "Graphics: clear render pass complete")
	return true
}

graphics_quit :: proc(app: ^AppContext) {
	app.graphics.initialized = false
}
