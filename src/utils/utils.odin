package utils

import "core:os"
import "core:strings"
import sdl "vendor:sdl3"
import img "vendor:sdl3/image"
import im "shared:imgui"

basepath,   prefpath:   string
basepath_c, prefpath_c: cstring
ORGANISATION, TITLE: cstring

ret_path :: proc(prefix: string, path: ..string, allocator := context.temp_allocator) -> string {
	out0, _ := os.join_path(path,           allocator=context.allocator)
	out1, _ := os.join_path({prefix, out0}, allocator=context.allocator)
	out2, _ := os.get_absolute_path(out1,   allocator=allocator)
	delete(out0)
	delete(out1)
	return out2
}

get_base_path_string :: proc(asset_path: ..string, allocator := context.temp_allocator) -> string {
	if basepath == "" {
		basepath_c = sdl.GetBasePath()
		if basepath_c != nil do basepath = string(basepath_c)
	}
	return ret_path(basepath, ..asset_path, allocator=allocator)
}

get_base_path_cstring :: proc(asset_path: ..string, allocator := context.temp_allocator) -> cstring {
	out := get_base_path_string(..asset_path, allocator=context.allocator)
	out_c := strings.clone_to_cstring(out, allocator=allocator)
	delete(out)
	return out_c
}

get_pref_path_string :: proc(asset_path: ..string, allocator := context.temp_allocator) -> string {
	if prefpath == "" {
		prefpath_c = cstring(sdl.GetPrefPath(ORGANISATION, TITLE))
		if prefpath_c != nil do prefpath = string(prefpath_c)
	}
	return ret_path(prefpath, ..asset_path, allocator=allocator)
}

get_pref_path_cstring :: proc(asset_path: ..string, allocator := context.temp_allocator) -> cstring {
	out := get_pref_path_string(..asset_path, allocator=context.allocator)
	out_c := strings.clone_to_cstring(out, allocator=allocator)
	delete(out)
	return out_c
}

load_asset :: proc(asset_path: ..string) -> (contents: rawptr, file_size: uint) {
	full_path := get_base_path_cstring(..asset_path, allocator=context.allocator)
	contents = sdl.LoadFile(full_path, &file_size)
	delete(full_path)
	return
}

load_file :: proc(path: string) -> (contents: rawptr, file_size: uint) {
	path_c := strings.clone_to_cstring(path, allocator=context.temp_allocator)
	contents = sdl.LoadFile(path_c, &file_size)
	return
}

Image :: struct {
	gpu: ^sdl.GPUTexture,
	using _: struct #raw_union {
		size: [2]i32,
		using _: struct { width, height: i32 },
	},
	ref: im.TextureRef,
}

load_image :: proc(device: ^sdl.GPUDevice, asset_path: ..string) -> (image: Image, ok: bool) {
	full_path := get_base_path_cstring(..asset_path, allocator=context.allocator)
	defer delete(full_path)

	cmd := sdl.AcquireGPUCommandBuffer(device)
	if cmd == nil do return {}, false
	copy_pass := sdl.BeginGPUCopyPass(cmd)
	if copy_pass == nil {
		_ = sdl.CancelGPUCommandBuffer(cmd)
		return {}, false
	}

	image.gpu = img.LoadGPUTexture(device, copy_pass, full_path, &image.width, &image.height)
	if image.gpu == nil {
		sdl.EndGPUCopyPass(copy_pass)
		_ = sdl.CancelGPUCommandBuffer(cmd)
		return {}, false
	}
	image.ref = {_TexID=(cast(im.TextureID)cast(uintptr)(image.gpu))}

	sdl.EndGPUCopyPass(copy_pass)
	ok = sdl.SubmitGPUCommandBuffer(cmd)
	return
}

create_gpu :: proc(device_name: cstring) -> (gpu: ^sdl.GPUDevice, ok: bool) {
	props := sdl.CreateProperties()
	defer sdl.DestroyProperties(props)
	sdl.SetBooleanProperty(props, sdl.PROP_GPU_DEVICE_CREATE_DEBUGMODE_BOOLEAN, ODIN_DEBUG)
	sdl.SetBooleanProperty(props, sdl.PROP_GPU_DEVICE_CREATE_VERBOSE_BOOLEAN, false)
	sdl.SetStringProperty(props, sdl.PROP_GPU_DEVICE_NAME_STRING, device_name)
	switch device_name {
	case "vulkan":
		sdl.SetBooleanProperty(props, sdl.PROP_GPU_DEVICE_CREATE_SHADERS_SPIRV_BOOLEAN, true)
	case "direct3d12":
		sdl.SetBooleanProperty(props, sdl.PROP_GPU_DEVICE_CREATE_SHADERS_DXIL_BOOLEAN, true)
	case "metal":
		sdl.SetBooleanProperty(props, sdl.PROP_GPU_DEVICE_CREATE_SHADERS_MSL_BOOLEAN, true)
	case:
		return nil, false
	}
	gpu = sdl.CreateGPUDeviceWithProperties(props)
	return gpu, gpu != nil
}

// The renderer requires D32_FLOAT for hardware depth and keeps a separate
// R32_FLOAT color attachment for sampling.
choose_depth_format :: proc(device: ^sdl.GPUDevice) -> (format: sdl.GPUTextureFormat, ok: bool) {
	if sdl.GPUTextureSupportsFormat(device, .D32_FLOAT, .D2, {.DEPTH_STENCIL_TARGET}) {
		return .D32_FLOAT, true
	}
	return .INVALID, false
}

rgb_3 :: proc(r, g, b: int) -> [3]f32 {
	return {f32(r), f32(g), f32(b)} / 255.0
}

rgb_4 :: proc(r, g, b: int, a: int = 255) -> [4]f32 {
	return {f32(r), f32(g), f32(b), f32(a)} / 255.0
}

rgb :: proc {
	rgb_3,
	rgb_4,
}
