// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#ifdef __APPLE__
#include "MonitorControls.hpp"
#endif
#include "StudioControl.h"
#include "StudioDialogs.h"
#include <obs-frontend-api.h>
#include <obs-websocket-api.h>
#include <obs.hpp>
#include <nlohmann/json.hpp>
#include <QApplication>
#include <QMainWindow>
#include <QMenuBar>
#include <QMenu>
#include <QThread>
#include <stdexcept>

namespace {
using Json = nlohmann::json;

Json Properties(obs_properties_t *properties)
{
	Json rows = Json::array();
	for (auto p = obs_properties_first(properties); p; obs_property_next(&p)) {
		static const char *types[] = {"invalid","bool","int","float","text","path","list","color","button",
			"font","editableList","frameRate","group","colorAlpha"};
		auto t = obs_property_get_type(p);
		const char *label = obs_property_description(p);
		Json row = {{"name", obs_property_name(p)}, {"label", label ? label : ""},
			{"type", t <= OBS_PROPERTY_COLOR_ALPHA ? types[t] : "unknown"},
			{"visible", obs_property_visible(p)}, {"enabled", obs_property_enabled(p)}};
		if (t == OBS_PROPERTY_INT) {
			row["min"] = obs_property_int_min(p);
			row["max"] = obs_property_int_max(p);
			row["step"] = obs_property_int_step(p);
		} else if (t == OBS_PROPERTY_FLOAT) {
			row["min"] = obs_property_float_min(p);
			row["max"] = obs_property_float_max(p);
			row["step"] = obs_property_float_step(p);
		} else if (t == OBS_PROPERTY_GROUP) {
			row["children"] = Properties(obs_property_group_content(p));
		} else if (t == OBS_PROPERTY_LIST) {
			auto &options = row["options"] = Json::array();
			for (size_t i = 0; i < obs_property_list_item_count(p); ++i) {
				const char *name = obs_property_list_item_name(p, i);
				Json option = {{"label", name ? name : ""}, {"disabled", obs_property_list_item_disabled(p,i)}};
				switch (obs_property_list_format(p)) {
				case OBS_COMBO_FORMAT_STRING: {
					const char *value = obs_property_list_item_string(p, i);
					option["value"] = value ? value : "";
					break;
				}
				case OBS_COMBO_FORMAT_FLOAT: option["value"] = obs_property_list_item_float(p,i); break;
				case OBS_COMBO_FORMAT_INT: option["value"] = obs_property_list_item_int(p,i); break;
				case OBS_COMBO_FORMAT_BOOL: option["value"] = obs_property_list_item_bool(p,i); break;
				default: break;
				}
				options.push_back(std::move(option));
			}
		}
		rows.push_back(std::move(row));
	}
	return rows;
}

Json SourceProperties(obs_data_t *args)
{
	auto uuid = obs_data_get_string(args,"sourceUuid");
	auto name = obs_data_get_string(args,"sourceName");
	OBSSourceAutoRelease source = *uuid ? obs_get_source_by_uuid(uuid) : obs_get_source_by_name(name);
	if (!source) throw std::runtime_error("Source not found. Use GetInputList or GetSceneList.");
	auto filter = obs_data_get_string(args,"filterName");
	OBSSourceAutoRelease selected = *filter ? obs_source_get_filter_by_name(source, filter) : obs_source_get_ref(source);
	if (!selected) throw std::runtime_error("Filter not found on this source.");
	std::unique_ptr<obs_properties_t, decltype(&obs_properties_destroy)> props(obs_source_properties(selected), obs_properties_destroy);
	return {{"properties", props ? Properties(props.get()) : Json::array()}};
}

struct MenuEntry { QString path; QAction *action; bool enabled; };
void ReadMenu(const QList<QAction *> &actions, const QString &parent, bool enabled, QList<MenuEntry> &entries)
{
	for (auto action : actions) {
		if (action->isSeparator() || !action->isVisible() || action->text().isEmpty()) continue;
		const QString label = QString(action->text()).remove('&');
		const QString path = parent.isEmpty() ? label : parent + " > " + label;
		bool available = enabled && action->isEnabled();
		if (auto menu = action->menu()) ReadMenu(menu->actions(), path, available, entries);
		else entries.append({path, action, available});
	}
}

std::string TakeString(char *value)
{
	std::string result = value ? value : "";
	bfree(value);
	return result;
}

Json Execute(QMainWindow *window, const std::string &op, obs_data_t *args)
{
#ifdef __APPLE__
	if (op == "MonitorControls") return MonitorControlsRequest(args);
#endif
	if (op == "ListDialogControls" || op == "SetDialogControl") return StudioDialogs(op, args);
	if (op == "SourceProperties") return SourceProperties(args);
	if (op == "EncoderTypes") {
		Json encoders = Json::array();
		const char *id;
		for (size_t i = 0; obs_enum_encoder_types(i, &id); ++i)
			encoders.push_back({{"id", id}, {"name", obs_encoder_get_display_name(id)}, {"codec", obs_get_encoder_codec(id)}});
		return {{"encoders", encoders}};
	}
	if (op == "FrontendState")
		return {{"previewEnabled", obs_frontend_preview_enabled()}, {"safeMode", obs_frontend_is_safe_mode_enabled()},
			{"lastRecording", TakeString(obs_frontend_get_last_recording())},
			{"lastReplay", TakeString(obs_frontend_get_last_replay())},
			{"lastScreenshot", TakeString(obs_frontend_get_last_screenshot())}};
	if (op == "SetPreview") {
		if (!obs_data_has_user_value(args, "enabled")) throw std::runtime_error("Provide enabled.");
		obs_frontend_set_preview_enabled(obs_data_get_bool(args, "enabled"));
		return {{"previewEnabled", obs_frontend_preview_enabled()}};
	}
	if (op == "SaveCollection") {
		obs_frontend_save();
		return {{"saveRequested", true}};
	}
	if (op == "CreateCanvas") {
		auto name = obs_data_get_string(args, "name");
		OBSCanvasAutoRelease existing = obs_get_canvas_by_name(name);
		if (!*name || existing) throw std::runtime_error("Choose a new canvas name.");
		obs_video_info info{};
		if (!obs_get_video_info(&info)) throw std::runtime_error("Video unavailable.");
		auto width = obs_data_get_int(args,"width"), height = obs_data_get_int(args,"height");
		if (width < 2 || width > 16384 || height < 2 || height > 16384 || width % 2 || height % 2)
			throw std::runtime_error("Use even dimensions between 2 and 16384.");
		info.base_width = info.output_width = static_cast<uint32_t>(width);
		info.base_height = info.output_height = static_cast<uint32_t>(height);
		OBSCanvasAutoRelease canvas = obs_frontend_add_canvas(name, &info, PROGRAM);
		if (!canvas) throw std::runtime_error("OBS could not create the canvas.");
		return {{"canvasUuid", obs_canvas_get_uuid(canvas)}};
	}
	if (op == "RemoveCanvas") {
		OBSCanvasAutoRelease canvas = obs_get_canvas_by_uuid(obs_data_get_string(args,"canvasUuid"));
		if (!canvas || (obs_canvas_get_flags(canvas) & MAIN) || !obs_frontend_remove_canvas(canvas))
			throw std::runtime_error("Only an existing additional frontend canvas can be removed.");
		return {{"removed", true}};
	}
	QList<MenuEntry> entries;
	ReadMenu(window->menuBar()->actions(), {}, !QApplication::activeModalWidget(), entries);
	if (op == "ListMenuActions") {
		Json rows = Json::array();
		auto query = QString::fromUtf8(obs_data_get_string(args,"query"));
		for (const auto &entry : entries)
			if (entry.path.contains(query, Qt::CaseInsensitive))
				rows.push_back({{"path", entry.path.toStdString()}, {"enabled", entry.enabled},
					{"checkable", entry.action->isCheckable()}, {"checked", entry.action->isChecked()}});
		return {{"actions", rows}};
	}
	if (op == "TriggerMenuAction") {
		QAction *found = nullptr;
		for (const auto &entry : entries) {
			if (entry.path != QString::fromUtf8(obs_data_get_string(args,"path"))) continue;
			if (!entry.enabled || found) throw std::runtime_error("Action disabled or ambiguous.");
			found = entry.action;
		}
		if (!found) throw std::runtime_error("Action no longer exists. List menu actions again.");
		QMetaObject::invokeMethod(found, &QAction::trigger, Qt::QueuedConnection);
		return {{"queued", true}};
	}
	throw std::runtime_error("Unknown native operation.");
}

void Call(obs_data_t *args, obs_data_t *response, void *context)
{
	auto window = static_cast<QMainWindow *>(obs_frontend_get_main_window());
	if (!window) { obs_data_set_string(response, "error", "Frontend unavailable."); return; }
	auto run = [&] {
		try {
			auto result = Execute(window, static_cast<const char *>(context), args);
			obs_data_set_string(response, "json", result.dump().c_str());
		} catch (const std::exception &e) { obs_data_set_string(response, "error", e.what()); }
	};
	if (QThread::currentThread() == window->thread()) run();
	else QMetaObject::invokeMethod(window, run, Qt::BlockingQueuedConnection);
}
} // namespace

void RegisterStudioControl()
{
	auto vendor = obs_websocket_register_vendor("studio-control");
	if (!vendor) return;
	for (auto op : {
#ifdef __APPLE__
			"MonitorControls",
#endif
			"SourceProperties","EncoderTypes","FrontendState","SetPreview","SaveCollection","CreateCanvas",
			"RemoveCanvas","ListMenuActions","TriggerMenuAction","ListDialogControls","SetDialogControl"})
		if (!obs_websocket_vendor_register_request(vendor, op, Call, const_cast<char *>(op)))
			blog(LOG_ERROR, "Could not register studio-control operation %s", op);
}
