// TapeMyDesk additions, 2026-12-06. SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <nlohmann/json.hpp>
#include <obs-data.h>

nlohmann::json StudioDialogs(const std::string &operation, obs_data_t *args);
