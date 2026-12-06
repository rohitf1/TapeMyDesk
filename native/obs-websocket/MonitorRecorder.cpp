// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#include "MonitorRecorder.hpp"
#include <algorithm>
#include <chrono>
#include <stdexcept>
#include <util/platform.h>

void MonitorRecorder::Tap::enable(bool value)
{
	std::lock_guard guard(lock);
	if (enabled != value) {
		enabled = value;
		std::fill(samples.begin(), samples.end(), Sample{});
	}
}

void MonitorRecorder::Tap::capture(void *context, obs_source_t *, const audio_data *data, bool muted)
{
	auto &tap = *static_cast<Tap *>(context);
	std::lock_guard guard(tap.lock);
	if (!tap.enabled || muted || !data->frames || !data->data[0])
		return;
	auto first = ns_to_audio_frames(tap.rate, data->timestamp);
	const auto *left = reinterpret_cast<const float *>(data->data[0]);
	const auto *right = tap.channels > 1 && data->data[1] ? reinterpret_cast<const float *>(data->data[1]) : left;
	for (size_t i = 0; i < data->frames; ++i) {
		auto frame = first + i;
		tap.samples[frame % tap.samples.size()] = {frame, left[i], right[i]};
	}
}

void MonitorRecorder::Tap::mix(uint64_t first, audio_output_data &bus)
{
	std::lock_guard guard(lock);
	if (!enabled)
		return;
	for (size_t i = 0; i < AUDIO_OUTPUT_FRAMES; ++i) {
		auto frame = first + i;
		const auto &s = samples[frame % samples.size()];
		if (s.frame == frame) {
			bus.data[0][i] += s.left;
			bus.data[1][i] += s.right;
		}
	}
}

bool MonitorRecorder::mixAudio(void *ctx, uint64_t start, uint64_t, uint64_t *timestamp, uint32_t mixes, audio_output_data *buses)
{
	auto &r = *static_cast<MonitorRecorder *>(ctx);
	// CoreAudio and ScreenCaptureKit deliver timestamped samples asynchronously.
	*timestamp = start > 150000000 ? start - 150000000 : 0;
	if (mixes & 1) {
		auto frame = ns_to_audio_frames(r.mic.rate, *timestamp);
		r.mic.mix(frame, buses[0]);
		r.desktop.mix(frame, buses[0]);
	}
	return true;
}

void MonitorRecorder::setSystemAudio(bool enabled)
{
	desktop.enable(enabled);
}

void MonitorRecorder::setMicrophone(const std::string &uid)
{
	OBSSourceAutoRelease replacement;
	if (!uid.empty()) {
		OBSDataAutoRelease settings = obs_data_create();
		obs_data_set_string(settings, "device_id", uid.c_str());
		replacement = obs_source_create_private("coreaudio_input_capture", "Monitor recorder microphone", settings);
		if (!replacement)
			throw std::runtime_error("Could not open the selected microphone.");
		obs_source_set_audio_mixers(replacement, 0);
	}
	if (micSource) {
		obs_source_remove_audio_capture_callback(micSource, Tap::capture, &mic);
		obs_source_dec_active(micSource);
	}
	mic.enable(false);
	micSource = std::move(replacement);
	if (micSource) {
		mic.enable(true);
		obs_source_add_audio_capture_callback(micSource, Tap::capture, &mic);
		obs_source_inc_active(micSource);
	}
}

void MonitorRecorder::prepare(const std::string &display, unsigned width, unsigned height, const std::string &path,
			    const std::string &microphone, bool systemAudio, int videoBitrateKbps, bool grouped, bool software, MonitorRecorder *audioOwner)
{
	obs_video_info vi{};
	obs_audio_info ai{};
	if (!obs_get_video_info(&vi) || !obs_get_audio_info(&ai))
		throw std::runtime_error("OBS audio and video must be running.");
	const bool direct = grouped && width == 3840 && height == 2160;
	vi.base_width = vi.output_width = 3840;
	vi.base_height = vi.output_height = 2160;
	vi.output_format = VIDEO_FORMAT_NV12;
	vi.colorspace = VIDEO_CS_709;
	vi.range = VIDEO_RANGE_PARTIAL;
	if (!direct) {
		canvas = obs_canvas_create_private("Monitor recorder", &vi, DEVICE);
		if (!canvas || !obs_canvas_get_video(canvas))
			throw std::runtime_error("Could not create the monitor canvas.");
	}
	if (!audioOwner) {
		for (auto *tap : {&mic, &desktop}) {
			tap->rate = ai.samples_per_sec;
			tap->channels = get_audio_channels(ai.speakers);
			tap->samples.resize(ai.samples_per_sec);
		}
		audio_output_info info{};
		info.name = "Monitor recorder audio";
		info.samples_per_sec = ai.samples_per_sec;
		info.format = AUDIO_FORMAT_FLOAT_PLANAR;
		info.speakers = SPEAKERS_STEREO;
		info.input_callback = mixAudio;
		info.input_param = this;
		if (audio_output_open(&audio, &info) != AUDIO_OUTPUT_SUCCESS)
			throw std::runtime_error("Could not open the monitor audio mix.");
	}
	OBSDataAutoRelease settings = obs_data_create();
	obs_data_set_string(settings, "display_uuid", display.c_str());
	obs_data_set_int(settings, "type", 0);
	obs_data_set_bool(settings, "monitor_direct_video", direct);
	// The ScreenCaptureKit source excludes the pinned panels by window identity.
	obs_data_set_bool(settings, "hide_obs", false);
	obs_data_set_bool(settings, "show_cursor", true);
	// Keep the stream running so muting or unmuting audio does not interrupt video.
	obs_data_set_bool(settings, "capture_audio", !audioOwner);
	obs_data_set_bool(settings, "wait_for_complete_frame", true);
	screen = obs_source_create_private("screen_capture", "Monitor recorder display", settings);
	if (!screen)
		throw std::runtime_error("Could not open the selected display.");
	obs_source_set_audio_mixers(screen, 0);
	if (!audioOwner) {
		setSystemAudio(systemAudio);
		obs_source_add_audio_capture_callback(screen, Tap::capture, &desktop);
	}
	sourceWidth = width;
	sourceHeight = height;
	if (direct) {
		calldata_t result{};
		proc_handler_call(obs_source_get_proc_handler(screen), "get_monitor_video", &result);
		directVideo = static_cast<video_t *>(calldata_ptr(&result, "video"));
		calldata_free(&result);
		if (!directVideo) throw std::runtime_error("The direct monitor capture is unavailable.");
		obs_source_inc_active(screen);
	} else if (width == 3840 && height == 2160) {
		obs_canvas_set_channel(canvas, 0, screen);
	} else {
		OBSDataAutoRelease sceneSettings = obs_data_create();
		obs_data_set_bool(sceneSettings, "custom_size", true);
		obs_data_set_int(sceneSettings, "cx", 3840);
		obs_data_set_int(sceneSettings, "cy", 2160);
		OBSSourceAutoRelease frame = obs_source_create_private("scene", "Monitor recording frame", sceneSettings);
		if (!frame) throw std::runtime_error("Could not create the 4K recording frame.");
		obs_source_load(frame);
		auto *item = obs_scene_add(obs_scene_from_source(frame), screen);
		if (!item) throw std::runtime_error("Could not frame the selected monitor.");
		obs_transform_info transform{};
		vec2_set(&transform.scale, 1, 1);
		transform.alignment = OBS_ALIGN_TOP | OBS_ALIGN_LEFT;
		transform.bounds_type = OBS_BOUNDS_SCALE_INNER;
		transform.bounds_alignment = OBS_ALIGN_CENTER;
		vec2_set(&transform.bounds, 3840, 2160);
		obs_sceneitem_set_info2(item, &transform);
		obs_sceneitem_set_scale_filter(item, OBS_SCALE_LANCZOS);
		obs_canvas_set_channel(canvas, 0, frame);
	}
	if (!audioOwner) setMicrophone(microphone);

	OBSDataAutoRelease videoSettings = obs_data_create();
	obs_data_set_string(videoSettings, "rate_control", grouped && !software ? "ABR" : "CBR");
	obs_data_set_bool(videoSettings, "realtime_capture", grouped);
	obs_data_set_int(videoSettings, "bitrate", videoBitrateKbps);
	obs_data_set_int(videoSettings, "keyint_sec", 2);
	// The stop timestamp is a decode timestamp. Preserve presentation order at a pause cut.
	obs_data_set_bool(videoSettings, "bframes", false);
	obs_data_set_int(videoSettings, "bf", 0);
	const char *hardware = "com.apple.videotoolbox.videoencoder.ave.avc";
	if (software) {
		obs_data_set_string(videoSettings, "preset", "ultrafast");
		obs_data_set_string(videoSettings, "tune", "zerolatency");
		obs_data_set_string(videoSettings, "profile", "high");
	}
	videoEncoder = obs_video_encoder_create(!software && obs_get_encoder_codec(hardware) ? hardware : "obs_x264", "Monitor recorder H.264",
						videoSettings, nullptr);
	OBSDataAutoRelease aacSettings = obs_data_create();
	obs_data_set_int(aacSettings, "bitrate", AudioBitrateKbps);
	audioEncoder = obs_audio_encoder_create("ffmpeg_aac", "Monitor recorder AAC", aacSettings, 0, nullptr);
	if (!videoEncoder || !audioEncoder)
		throw std::runtime_error("H.264 or AAC encoding is unavailable.");
	obs_encoder_set_video(videoEncoder, directVideo ? directVideo : obs_canvas_get_video(canvas));
	obs_encoder_set_audio(audioEncoder, audioOwner ? audioOwner->audio : audio);
	OBSDataAutoRelease file = obs_data_create();
	obs_data_set_string(file, "path", path.c_str());
	obs_data_set_bool(file, "monitor_pause_checkpoints", true);
	output = obs_output_create("mp4_output", "Monitor recorder MP4", file, nullptr);
	if (!output)
		throw std::runtime_error("OBS could not create the MP4 output.");
	obs_output_set_video_encoder(output, videoEncoder);
	obs_output_set_audio_encoder(output, audioEncoder, 0);
	signal_handler_connect(obs_output_get_signal_handler(output), "stop", outputStopped, this);
}

bool MonitorRecorder::hasFrame() const
{
	if (directVideo) {
		calldata_t result{};
		proc_handler_call(obs_source_get_proc_handler(screen), "get_monitor_video", &result);
		bool ready = calldata_bool(&result, "ready");
		calldata_free(&result);
		return ready;
	}
	return screen && obs_source_get_width(screen) == sourceWidth && obs_source_get_height(screen) == sourceHeight;
}

void MonitorRecorder::startOutput()
{
	if (!obs_output_start(output)) {
		const char *why = obs_output_get_last_error(output);
		throw std::runtime_error(why && *why ? why : "Could not start recording. Check the folder and encoder.");
	}
	started = true;
}

void MonitorRecorder::outputStopped(void *ctx, calldata_t *data)
{
	auto &r = *static_cast<MonitorRecorder *>(ctx);
	std::lock_guard guard(r.stopMutex);
	auto code = calldata_int(data, "code");
	if (code != OBS_OUTPUT_SUCCESS) {
		const char *why = calldata_string(data, "last_error");
		r.failure = why && *why ? why : "Recording stopped with output error " + std::to_string(code);
	}
	if (r.savingPause && code == OBS_OUTPUT_SUCCESS)
		r.savedPause = true;
	else
		r.ended = true;
	r.savingPause = false;
	r.stopCondition.notify_all();
}

std::string MonitorRecorder::stopError()
{
	std::lock_guard guard(stopMutex);
	return failure;
}

static bool checkpointProc(obs_output_t *output, const char *name)
{
	calldata_t result{};
	bool ok = proc_handler_call(obs_output_get_proc_handler(output), name, &result) && calldata_bool(&result, "ok");
	calldata_free(&result);
	return ok;
}

bool MonitorRecorder::pause(bool value, uint64_t cutoff)
{
	if (!started || stopping || ended || savingPause) return false;
	if (value == paused()) return true;
	if (value) {
		if (!checkpointProc(output, "checkpoint_on_stop")) return false;
		savingPause = true;
		obs_output_stop_at(output, cutoff);
		return true;
	}
	if (!obs_output_start(output)) return false;
	savedPause = false;
	return true;
}

void MonitorRecorder::stop(uint64_t cutoff)
{
	if (!started || stopping || ended) return;
	stopping = true;
	if (savingPause) {
		std::unique_lock guard(stopMutex);
		if (!stopCondition.wait_for(guard, std::chrono::seconds(5), [this] { return !savingPause; })) {
			guard.unlock();
			obs_output_force_stop(output);
			guard.lock();
			stopCondition.wait(guard, [this] { return !savingPause; });
		}
	}
	if (savedPause) {
		const bool ok = checkpointProc(output, "finish_checkpoint");
		std::lock_guard guard(stopMutex);
		if (!ok) failure = "Could not finalize the paused recording on the drive.";
		ended = true;
		stopCondition.notify_all();
	} else if (!ended) {
		obs_output_stop_at(output, cutoff);
	}
}

void MonitorRecorder::forceIfActive()
{
	if (started && !ended && !savedPause && obs_output_active(output))
		obs_output_force_stop(output);
}

MonitorRecorder::~MonitorRecorder()
{
	stop();
	if (started && !ended) {
		std::unique_lock guard(stopMutex);
		if (!stopCondition.wait_for(guard, std::chrono::seconds(4), [this] { return ended.load(); })) {
			guard.unlock();
			obs_output_force_stop(output);
			guard.lock();
			stopCondition.wait(guard, [this] { return ended.load(); });
		}
	}
	if (output)
		signal_handler_disconnect(obs_output_get_signal_handler(output), "stop", outputStopped, this);
	output = nullptr;
	videoEncoder = nullptr;
	audioEncoder = nullptr;
	if (audio)
		audio_output_close(audio);
	setMicrophone("");
	if (screen && audio)
		obs_source_remove_audio_capture_callback(screen, Tap::capture, &desktop);
	if (directVideo) obs_source_dec_active(screen);
	if (canvas)
		obs_canvas_set_channel(canvas, 0, nullptr);
}

MonitorRecordingGroup::~MonitorRecordingGroup()
{
	stop();
	// Release every dependent AAC encoder before closing the first member's audio bus.
	while (!members.empty()) members.pop_back();
	obs_encoder_group_destroy(clock);
}

void MonitorRecordingGroup::add(const std::string &display, unsigned width, unsigned height, const std::string &path,
				const std::string &microphone, bool systemAudio, int videoBitrateKbps, bool grouped)
{
	auto member = std::make_unique<MonitorRecorder>();
	// The M4 media engine sustains two concurrent 4K30 H.264 streams. Use x264 for additional displays.
	const bool software = members.size() >= 2;
	member->prepare(display, width, height, path, microphone, systemAudio, videoBitrateKbps, grouped, software,
			members.empty() ? nullptr : members.front().get());
	members.push_back(std::move(member));
}

void MonitorRecordingGroup::startOutput()
{
	if (members.size() > 1) {
		clock = obs_encoder_group_create();
		for (auto &member : members)
			if (!clock || !member->join(clock))
				throw std::runtime_error("Could not synchronize the selected monitors.");
	}
	for (auto &member : members) member->startOutput();
	started = true;
}

bool MonitorRecordingGroup::hasFrame() const
{
	return std::all_of(members.begin(), members.end(), [](auto &m) { return m->hasFrame(); });
}

bool MonitorRecordingGroup::hasPackets() const
{
	return std::all_of(members.begin(), members.end(), [](auto &m) { return m->hasPackets(); });
}

bool MonitorRecordingGroup::pause(bool value)
{
	const uint64_t cutoff = value ? os_gettime_ns() : 0;
	for (auto &member : members)
		if (!member->pause(value, cutoff)) return false;
	return true;
}

bool MonitorRecordingGroup::paused() const
{
	return std::all_of(members.begin(), members.end(), [](auto &m) { return m->paused(); });
}

void MonitorRecordingGroup::stop()
{
	const uint64_t cutoff = os_gettime_ns();
	for (auto &member : members) member->stop(cutoff);
}

void MonitorRecordingGroup::forceIfActive()
{
	for (auto &member : members) member->forceIfActive();
}

bool MonitorRecordingGroup::anyFinished() const
{
	return std::any_of(members.begin(), members.end(), [](auto &m) { return m->finished(); });
}

bool MonitorRecordingGroup::finished() const
{
	return std::all_of(members.begin(), members.end(), [](auto &m) { return m->finished(); });
}

std::string MonitorRecordingGroup::stopError()
{
	for (auto &member : members) {
		auto error = member->stopError();
		if (!error.empty()) return error;
	}
	return {};
}
