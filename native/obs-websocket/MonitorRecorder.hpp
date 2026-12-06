// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <obs.hpp>
#include <atomic>
#include <condition_variable>
#include <mutex>
#include <memory>
#include <string>
#include <vector>

// A private canvas and audio bus keep monitor recordings independent of the program output.
class MonitorRecorder {
public:
	static constexpr int AudioBitrateKbps = 160;
	MonitorRecorder() = default;
	MonitorRecorder(const MonitorRecorder &) = delete;
	~MonitorRecorder();
	void prepare(const std::string &display, unsigned width, unsigned height, const std::string &path,
		   const std::string &microphone, bool systemAudio, int videoBitrateKbps, bool grouped, bool software, MonitorRecorder *audioOwner);
	bool hasFrame() const;
	bool hasPackets() const { return obs_output_get_total_frames(output) > 0; }
	bool join(obs_encoder_group_t *group) { return obs_encoder_set_group(videoEncoder, group); }
	void startOutput();
	void forceIfActive();
	void setMicrophone(const std::string &uid);
	void setSystemAudio(bool enabled);
	bool pause(bool paused, uint64_t cutoff);
	void stop(uint64_t cutoff = 0);
	bool finished() const { return ended.load(); }
	bool paused() const { return savedPause.load(); }
	std::string stopError();

private:
	struct Sample {
		uint64_t frame = UINT64_MAX;
		float left = 0, right = 0;
	};
	struct Tap {
		std::mutex lock;
		std::vector<Sample> samples;
		uint32_t rate = 0;
		size_t channels = 0;
		bool enabled = false;
		void enable(bool value);
		static void capture(void *, obs_source_t *, const audio_data *, bool);
		void mix(uint64_t frame, audio_output_data &bus);
	};
	Tap mic, desktop;
	audio_t *audio = nullptr;
	video_t *directVideo = nullptr;
	OBSCanvasAutoRelease canvas;
	OBSSourceAutoRelease screen, micSource;
	OBSEncoderAutoRelease videoEncoder, audioEncoder;
	OBSOutputAutoRelease output;
	std::mutex stopMutex;
	std::condition_variable stopCondition;
	std::atomic<bool> ended{false}, savingPause{false}, savedPause{false};
	bool started = false, stopping = false;
	unsigned sourceWidth = 0, sourceHeight = 0;
	std::string failure;
	static bool mixAudio(void *, uint64_t, uint64_t, uint64_t *, uint32_t, audio_output_data *);
	static void outputStopped(void *, calldata_t *);
};

// One capture and file per display, with one shared audio mix and a common video start clock.
class MonitorRecordingGroup {
public:
	~MonitorRecordingGroup();
	void add(const std::string &display, unsigned width, unsigned height, const std::string &path,
		 const std::string &microphone, bool systemAudio, int videoBitrateKbps, bool grouped);
	bool hasFrame() const;
	bool hasPackets() const;
	void startOutput();
	void stop();
	bool pause(bool value);
	bool paused() const;
	void forceIfActive();
	bool anyFinished() const;
	bool finished() const;
	std::string stopError();
	void setMicrophone(const std::string &uid) { members.front()->setMicrophone(uid); }
	void setSystemAudio(bool enabled) { members.front()->setSystemAudio(enabled); }
	bool started = false;
private:
	std::vector<std::unique_ptr<MonitorRecorder>> members;
	obs_encoder_group_t *clock = nullptr;
};
