// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <obs.h>
#include <nlohmann/json.hpp>

void InstallMonitorControls();
void RemoveMonitorControls();
nlohmann::json MonitorControlsRequest(obs_data_t *args);
