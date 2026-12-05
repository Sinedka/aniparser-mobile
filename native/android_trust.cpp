#include <curl/curl.h>
#include <algorithm>
#include <cstdlib>
#include <memory>
#include <sstream>

#include "core_journal.hpp"

// Every upstream HTTP client constructs its session through curl_easy_init.
// Android provides its trust anchors via KeyStore rather than a default PEM.
extern "C" CURL *__real_curl_easy_init();

extern "C" CURL *__wrap_curl_easy_init() {
  CURL *handle = __real_curl_easy_init();
  if (!handle) return nullptr;
  const char *bundle = std::getenv("SSL_CERT_FILE");
  if (bundle && curl_easy_setopt(handle, CURLOPT_CAINFO, bundle) == CURLE_OK)
    return handle;
  curl_easy_cleanup(handle);
  return nullptr;
}

extern "C" CURLcode __real_curl_easy_perform(CURL *handle);

namespace {
curl_off_t info(CURL *handle, CURLINFO key) {
  curl_off_t value = 0;
  curl_easy_getinfo(handle, key, &value);
  return value;
}

void log_transfer(CURL *handle, CURLcode result) {
  std::string host = "?";
  char *url = nullptr;
  curl_easy_getinfo(handle, CURLINFO_EFFECTIVE_URL, &url);
  const std::unique_ptr<CURLU, decltype(&curl_url_cleanup)> parts(
      curl_url(), curl_url_cleanup);
  if (url && parts && curl_url_set(parts.get(), CURLUPART_URL, url, 0) == CURLUE_OK) {
    char *value = nullptr;
    if (curl_url_get(parts.get(), CURLUPART_HOST, &value, 0) == CURLUE_OK) {
      const std::unique_ptr<char, decltype(&curl_free)> name(value, curl_free);
      host = name.get();
    }
  }

  char *method = nullptr;
  long status = 0;
  long redirects = 0;
  curl_easy_getinfo(handle, CURLINFO_EFFECTIVE_METHOD, &method);
  curl_easy_getinfo(handle, CURLINFO_RESPONSE_CODE, &status);
  curl_easy_getinfo(handle, CURLINFO_REDIRECT_COUNT, &redirects);
  const auto dns = info(handle, CURLINFO_NAMELOOKUP_TIME_T);
  const auto connect = info(handle, CURLINFO_CONNECT_TIME_T);
  const auto tls = info(handle, CURLINFO_APPCONNECT_TIME_T);
  const auto ms = [](curl_off_t micros) { return std::max<curl_off_t>(0, micros) / 1000; };
  std::ostringstream line;
  line << "HTTP " << (method ? method : "?") << " · " << host;
  if (status != 0) line << " · " << status;
  if (result != CURLE_OK)
    line << " · cURL " << static_cast<int>(result) << " (" << curl_easy_strerror(result) << ')';
  line << " · " << ms(info(handle, CURLINFO_TOTAL_TIME_T)) << " мс"
       << " · DNS " << ms(dns) << " мс"
       << " · TCP " << ms(connect - dns) << " мс"
       << " · TLS " << ms(tls - connect) << " мс"
       << " · TTFB " << ms(info(handle, CURLINFO_STARTTRANSFER_TIME_T)) << " мс"
       << " · " << info(handle, CURLINFO_SIZE_DOWNLOAD_T) << " Б";
  if (redirects != 0) line << " · перенаправлений " << redirects;
  core_journal::write(result != CURLE_OK ? "error" : status >= 400 ? "warning" : "info",
                      line.str());
}
}

extern "C" CURLcode __wrap_curl_easy_perform(CURL *handle) {
  const auto result = __real_curl_easy_perform(handle);
  try {
    log_transfer(handle, result);
  } catch (...) {
    // Diagnostic collection must not change the result of the transfer.
  }
  return result;
}
