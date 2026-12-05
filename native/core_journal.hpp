#pragma once

#include <string>
#include <string_view>

namespace core_journal {
void capture_streams();
void write(std::string_view level, std::string_view message) noexcept;
std::string snapshot(bool clear);
}
