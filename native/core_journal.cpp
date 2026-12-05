#include "core_journal.hpp"

#include <algorithm>
#include <array>
#include <chrono>
#include <deque>
#include <iostream>
#include <memory>
#include <mutex>
#include <streambuf>

#include <nlohmann/json.hpp>

namespace {
constexpr std::size_t entry_limit = 300;
constexpr std::size_t message_limit = 512;

struct Journal {
  std::mutex mutex;
  std::deque<std::string> lines;
};

Journal &journal() {
  // Native workers and the standard streams may still log during shutdown.
  static auto *instance = new Journal;
  return *instance;
}

void capture_line(std::string_view line) {
  constexpr std::string_view command = "[ipc command] ";
  constexpr std::string_view ipc_error = "[ipc error] ";
  if (line.starts_with(command)) {
    const auto request = nlohmann::json::parse(line.substr(command.size()), nullptr, false);
    std::string message = "[ipc command]";
    if (request.is_object()) {
      if (const auto method = request.find("method");
          method != request.end() && method->is_string()) {
        const auto &name = method->get_ref<const std::string &>();
        if (name.size() <= 64 && name.find_first_not_of(
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ") == std::string::npos)
          message += ' ' + name;
      }
    }
    core_journal::write("info", message);
  } else if (line.starts_with(ipc_error)) {
    auto message = std::string("[ipc error] Ошибка обработки запроса");
    const auto reply = nlohmann::json::parse(line.substr(ipc_error.size()), nullptr, false);
    if (reply.is_object()) {
      if (const auto status = reply.find("status");
          status != reply.end() && status->is_number_integer())
        message += " · статус " + status->dump();
    }
    core_journal::write("error", message);
  } else if (line.starts_with("[api error] reproduce with:")) {
    // The reproduction command can contain the complete request URL.
  } else if (line.starts_with("[api error]")) {
    core_journal::write("error", line.substr(0, line.find(" message=")));
  } else if (line.starts_with("[save manager]") || line.starts_with("[core]")) {
    const auto end = std::min(line.find(':'), line.find(" failed to read "));
    const auto level = line.find("failed") != std::string_view::npos ||
                               line.find("read-only") != std::string_view::npos ||
                               line.starts_with("[save manager]")
                           ? "warning"
                           : "info";
    core_journal::write(level, line.substr(0, end));
  } else if (line.starts_with("[api queue]")) {
    core_journal::write("info", line);
  } else {
    core_journal::write("info", "Служебное сообщение нативной библиотеки");
  }
}

class JournalStream final : public std::streambuf {
  // std::cerr can flush after each insertion. Complete lines are collected
  // per thread, so interleaved writes cannot combine two messages.
  struct Pending {
    std::array<char, 4096> bytes;
    std::size_t used = 0;
  };

  static void append(char c) noexcept {
    thread_local Pending pending;
    if (c == '\n') {
      if (pending.used != 0) {
        try {
          capture_line({pending.bytes.data(), pending.used});
        } catch (...) {
          // Diagnostic collection must never interrupt a core operation.
        }
      }
      pending.used = 0;
    } else if (pending.used < pending.bytes.size()) {
      pending.bytes[pending.used++] = c;
    }
  }

  std::streambuf *original;

  int_type overflow(int_type value) override {
    if (traits_type::eq_int_type(value, traits_type::eof()))
      return traits_type::not_eof(value);
    const auto c = traits_type::to_char_type(value);
    append(c);
    return original->sputc(c);
  }

  std::streamsize xsputn(const char *data, std::streamsize size) override {
    for (std::streamsize i = 0; i < size; ++i) append(data[i]);
    return original->sputn(data, size);
  }

  int sync() override { return original->pubsync(); }

public:
  explicit JournalStream(std::streambuf *buffer) : original(buffer) {}
};
}

void core_journal::capture_streams() {
  static const bool installed = [] {
    auto err = std::make_unique<JournalStream>(std::cerr.rdbuf());
    auto log = std::make_unique<JournalStream>(std::clog.rdbuf());
    auto out = std::make_unique<JournalStream>(std::cout.rdbuf());
    std::cerr.rdbuf(err.release());
    std::clog.rdbuf(log.release());
    std::cout.rdbuf(out.release());
    return true;
  }();
  (void)installed;
}

void core_journal::write(std::string_view level, std::string_view message) noexcept {
  try {
    using namespace std::chrono;
    const auto time = duration_cast<milliseconds>(system_clock::now().time_since_epoch());
    std::string line = std::to_string(time.count());
    line += '\t';
    line += level;
    line += '\t';
    for (const char c : message.substr(0, message_limit))
      line += c == '\t' || c == '\r' || c == '\n' ? ' ' : c;
    auto &store = journal();
    std::lock_guard lock(store.mutex);
    if (store.lines.size() == entry_limit) store.lines.pop_front();
    store.lines.push_back(std::move(line));
  } catch (...) {
    // Logging must never interrupt the operation being measured.
  }
}

std::string core_journal::snapshot(bool clear) {
  auto &store = journal();
  std::lock_guard lock(store.mutex);
  if (clear) store.lines.clear();
  std::string result;
  for (const auto &line : store.lines) {
    result += line;
    result += '\n';
  }
  return result;
}
