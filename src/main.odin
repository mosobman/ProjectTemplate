package main

import "core:c"
import "core:os"
import "core:strings"
import "base:runtime"
import sdl "vendor:sdl3"
import utils "utils"

main :: proc() {
	utils.ORGANISATION = APP_ORGANISATION
	utils.TITLE = APP_NAME
	argc := c.int(len(os.args))
	argv := make([]cstring, int(argc), context.allocator)
	for i in 0..<int(argc) {
		argv[i] = strings.clone_to_cstring(os.args[i], context.allocator)
	}
	ret := c_main(argc, raw_data(argv))
	for arg in argv do delete(arg)
	delete(argv)
	os.exit(int(ret))
}

c_main :: proc "c" (argc: c.int, argv: [^]cstring) -> c.int {
	return sdl.RunApp(argc, argv, my_runapp_callback, nil)
}

my_runapp_callback :: proc "c" (argc: c.int, argv: [^]cstring) -> c.int {
	return sdl.EnterAppMainCallbacks(argc, argv, AppInit, AppIterate, AppEvent, AppQuit)
}

AppInit :: proc "c" (appstate: ^rawptr, argc: c.int, argv: [^]cstring) -> sdl.AppResult {
	context = runtime.default_context()
	return app_init(cast(^^AppContext)appstate)
}

AppEvent :: proc "c" (appstate: rawptr, event: ^sdl.Event) -> sdl.AppResult {
	context = runtime.default_context()
	return app_event(cast(^AppContext)appstate, event)
}

AppIterate :: proc "c" (appstate: rawptr) -> sdl.AppResult {
	context = runtime.default_context()
	return app_iterate(cast(^AppContext)appstate)
}

AppQuit :: proc "c" (appstate: rawptr, result: sdl.AppResult) {
	context = runtime.default_context()
	app_quit(cast(^AppContext)appstate, result)
}
