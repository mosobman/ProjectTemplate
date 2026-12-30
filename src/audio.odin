package main

import "core:strings"
import "core:fmt"
import sdl "vendor:sdl3"
import mix "vendor:sdl3/mixer"
import utils "utils"

AudioSystem :: struct {
	// Tracks reference these assets, so keep them alive until playback stops.
	mixer: ^mix.Mixer,
	music_track: ^mix.Track,
	music_audio: ^mix.Audio,
	sfx_tracks: [8]^mix.Track,
	sfx_audio: [16]SFXAudio,
	sfx_next: int,
	master_gain: f32,
	music_gain: f32,
	sfx_gain: f32,
	initialized: bool,
}

SFXAudio :: struct {
	path: string,
	audio: ^mix.Audio,
}

audio_init :: proc(app: ^AppContext) {
	app_log(app, "Audio: SDL3_mixer Init starting")
	if !mix.Init() {
		app_log(app, fmt.tprintf("Audio: SDL3_mixer Init failed: %s", sdl.GetError()))
		return
	}
	app.audio.initialized = true
	app_log(app, "Audio: mixer library initialized")
	app.audio.mixer = mix.CreateMixerDevice(sdl.AUDIO_DEVICE_DEFAULT_PLAYBACK, nil)
	if app.audio.mixer == nil {
		app_log(app, fmt.tprintf("Audio: CreateMixerDevice failed: %s", sdl.GetError()))
		return
	}
	app.audio.music_track = mix.CreateTrack(app.audio.mixer)
	if app.audio.music_track == nil {
		app_log(app, fmt.tprintf("Audio: CreateTrack failed: %s", sdl.GetError()))
		return
	}
	path := utils.get_base_path_cstring("audio/demo-background.ogg")
	defer delete(path)
	app_log(app, fmt.tprintf("Audio: loading background music from %s", path))
	app.audio.music_audio = mix.LoadAudio(app.audio.mixer, path, false)
	if app.audio.music_audio == nil {
		app_log(app, fmt.tprintf("Audio: LoadAudio failed: %s", sdl.GetError()))
		return
	}
	if !mix.SetTrackAudio(app.audio.music_track, app.audio.music_audio) {
		app_log(app, fmt.tprintf("Audio: SetTrackAudio failed: %s", sdl.GetError()))
		return
	}
	_ = mix.SetTrackLoops(app.audio.music_track, -1)
	_ = mix.SetTrackGain(app.audio.music_track, 0)
	props := sdl.CreateProperties()
	defer sdl.DestroyProperties(props)
	sdl.SetNumberProperty(props, mix.PROP_PLAY_FADE_IN_MILLISECONDS_NUMBER, 900)
	sdl.SetFloatProperty(props, mix.PROP_PLAY_FADE_IN_START_GAIN_FLOAT, 0)
	if !mix.PlayTrack(app.audio.music_track, props) {
		app_log(app, fmt.tprintf("Audio: PlayTrack failed: %s", sdl.GetError()))
		return
	}
	for i in 0..<len(app.audio.sfx_tracks) {
		app.audio.sfx_tracks[i] = mix.CreateTrack(app.audio.mixer)
	}
	app.audio.master_gain = 1
	app.audio.music_gain = app.settings.audio.music_volume
	app.audio.sfx_gain = app.settings.audio.sfx_volume
	audio_apply_gains(app)
	app_log(app, "Audio: background music started; audio initialization complete")
}

audio_update :: proc(app: ^AppContext, dt: f32) {
	if app.audio.mixer == nil || app.audio.music_track == nil do return
	app.audio.master_gain = audio_smooth_gain(app.audio.master_gain, app.settings.audio.master_volume, dt)
	app.audio.music_gain = audio_smooth_gain(app.audio.music_gain, app.settings.audio.music_volume, dt)
	app.audio.sfx_gain = audio_smooth_gain(app.audio.sfx_gain, app.settings.audio.sfx_volume, dt)
	audio_apply_gains(app)
}

audio_smooth_gain :: proc(current, target, dt: f32) -> f32 {
	// A bounded time-based ramp keeps volume edits smooth across frame rates.
	alpha := clamp(dt / 0.18, 0, 1)
	return current + (target-current)*alpha
}

audio_apply_gains :: proc(app: ^AppContext) {
	if app.audio.mixer == nil do return
	_ = mix.SetMixerGain(app.audio.mixer, app.audio.master_gain)
	if app.audio.music_track != nil do _ = mix.SetTrackGain(app.audio.music_track, app.audio.music_gain)
	for track in app.audio.sfx_tracks {
		if track != nil do _ = mix.SetTrackGain(track, app.audio.sfx_gain)
	}
}

// Load a project-relative audio path before gameplay so playback avoids decoding work.
audio_preload_sfx :: proc(app: ^AppContext, asset_path: string) -> bool {
	if app.audio.mixer == nil do return false
		entry: ^SFXAudio
		for i in 0..<len(app.audio.sfx_audio) {
			if app.audio.sfx_audio[i].path == asset_path { entry = &app.audio.sfx_audio[i]; break }
			if entry == nil && app.audio.sfx_audio[i].audio == nil do entry = &app.audio.sfx_audio[i]
		}
		if entry == nil do return false
		if entry.audio == nil {
			path := utils.get_base_path_cstring(asset_path)
			entry.audio = mix.LoadAudio(app.audio.mixer, path, true)
			delete(path)
			if entry.audio == nil do return false
			entry.path = strings.clone(asset_path, context.allocator)
		}
	return true
}

// Play a preloaded effect on the reusable track pool; returns false if unavailable.
audio_play_sfx :: proc(app: ^AppContext, asset_path: string) -> bool {
	if app.audio.mixer == nil do return false
		entry: ^SFXAudio
		for i in 0..<len(app.audio.sfx_audio) {
			if app.audio.sfx_audio[i].path == asset_path { entry = &app.audio.sfx_audio[i]; break }
		}
		if entry == nil || entry.audio == nil do return false
		for offset in 0..<len(app.audio.sfx_tracks) {
			index := (app.audio.sfx_next + offset) % len(app.audio.sfx_tracks)
			track := app.audio.sfx_tracks[index]
			if track != nil && !mix.TrackPlaying(track) {
				_ = mix.SetTrackAudio(track, entry.audio)
				_ = mix.SetTrackGain(track, app.audio.sfx_gain)
				if mix.PlayTrack(track, 0) {
					app.audio.sfx_next = (index + 1) % len(app.audio.sfx_tracks)
					return true
				}
				return false
			}
		}
	return false
}

audio_shutdown :: proc(app: ^AppContext) {
	app_log(app, "Audio: shutdown starting")
		if app.audio.music_track != nil do _ = mix.StopTrack(app.audio.music_track, 0)
		for track in app.audio.sfx_tracks {
			if track != nil do _ = mix.StopTrack(track, 0)
		}
		for track in app.audio.sfx_tracks {
			if track != nil do mix.DestroyTrack(track)
		}
		if app.audio.music_track != nil do mix.DestroyTrack(app.audio.music_track)
		for i in 0..<len(app.audio.sfx_audio) {
			if app.audio.sfx_audio[i].audio != nil do mix.DestroyAudio(app.audio.sfx_audio[i].audio)
			if app.audio.sfx_audio[i].path != "" do delete(app.audio.sfx_audio[i].path)
		}
		if app.audio.music_audio != nil do mix.DestroyAudio(app.audio.music_audio)
		if app.audio.mixer != nil do mix.DestroyMixer(app.audio.mixer)
		if app.audio.initialized do mix.Quit()
	app_log(app, "Audio: shutdown complete")
}
