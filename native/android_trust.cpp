#include <curl/curl.h>
#include <cstdlib>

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
