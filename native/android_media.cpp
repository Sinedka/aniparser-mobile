#include <spawn.h>

#include <cerrno>
#include <cstdlib>
#include <filesystem>
#include <string>
#include <string_view>
#include <vector>

// Core owns resolution, queueing, retries and publication. Its Android build
// launches the media executables extracted by Package Manager from the APK.
extern "C" int aniparser_spawn_media(pid_t* pid,
                                     const char* tool,
                                     const posix_spawn_file_actions_t* actions,
                                     const posix_spawnattr_t* attributes,
                                     char* const argv[],
                                     char* const env[]) {
  const char* ffmpeg = std::getenv("ANIPARSER_FFMPEG");
  const char* ca_file = std::getenv("SSL_CERT_FILE");
  if (!ffmpeg || !ca_file) return ENOENT;

  std::vector<std::string> args;
  std::vector<std::string> python_environment;
  std::vector<char*> child_environment;
  if (std::string_view(tool) == "yt-dlp") {
    const char* home = std::getenv("ANIPARSER_PYTHON_HOME");
    if (!home) return ENOENT;
    const auto tools = std::filesystem::path(ffmpeg).parent_path();
    args = {(tools / "libaniparser_ytdlp.so").string(),
            "-B",
            "-P",
            "-s",
            "-u",
            "-m",
            "aniparser_download"};
    for (auto arg = argv + 1; *arg; ++arg) {
      if (std::string_view(*arg) == "--") {
        args.insert(args.end(),
                    {"--ffmpeg-location", ffmpeg, "--progress", "--newline",
                     "--progress-delta", "0.5", "--progress-template",
                     "download:ANIPARSER_PROGRESS "
                     "%(progress.{downloaded_bytes,total_bytes,total_bytes_"
                     "estimate,speed,eta,fragment_index,fragment_count})j"});
      }
      args.emplace_back(*arg);
    }
    for (auto entry = env; *entry; ++entry) {
      const auto value = std::string_view(*entry);
      if (!value.starts_with("PYTHONHOME=") &&
          !value.starts_with("PYTHONPATH=") &&
          !value.starts_with("LD_LIBRARY_PATH="))
        child_environment.push_back(*entry);
    }
    python_environment = {
        std::string("PYTHONHOME=") + home,
        std::string("PYTHONPATH=") + home + "/yt-dlp.whl",
        "LD_LIBRARY_PATH=" + tools.string(),
    };
    for (auto &entry : python_environment)
      child_environment.push_back(entry.data());
    child_environment.push_back(nullptr);
  } else if (std::string_view(tool) == "ffmpeg") {
    args.emplace_back(ffmpeg);
    for (auto arg = argv + 1; *arg; ++arg) {
      if (std::string_view(*arg) == "-i" && arg[1] &&
          (std::string_view(arg[1]).starts_with("http://") ||
           std::string_view(arg[1]).starts_with("https://"))) {
        if (std::string_view(arg[1]).starts_with("https://"))
          args.insert(args.end(), {"-tls_verify", "1", "-ca_file", ca_file});
      }
      args.emplace_back(*arg);
    }
  } else {
    return ENOENT;
  }
  std::vector<char*> command;
  for (auto &arg : args) command.push_back(arg.data());
  command.push_back(nullptr);
  return posix_spawn(
      pid, args.front().c_str(), actions, attributes, command.data(),
      child_environment.empty() ? env : child_environment.data());
}
