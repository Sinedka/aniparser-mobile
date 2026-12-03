#include <jni.h>
#include <memory>
#include <string>

#include "ipc_server.hpp"
#include "server.hpp"

namespace {
struct Service {
  Core core;
  Server server{core};
  IpcServer ipc;
  explicit Service(std::string path) : ipc(server, std::move(path)) {}
};
// JNI lifecycle calls are serialized by the service lifecycle executor.
std::unique_ptr<Service> service;
}

extern "C" JNIEXPORT jboolean JNICALL
Java_ru_aniparser_aniparser_1mobile_CoreService_startServer(
    JNIEnv *env, jobject, jstring endpoint) {
  if (service) return JNI_TRUE;
  const char *path = env->GetStringUTFChars(endpoint, nullptr);
  if (!path) return JNI_FALSE;
  try {
    auto next = std::make_unique<Service>(path);
    env->ReleaseStringUTFChars(endpoint, path);
    path = nullptr;
    if (!next->ipc.start()) return JNI_FALSE;
    service = std::move(next);
    return JNI_TRUE;
  } catch (...) {
    if (path) env->ReleaseStringUTFChars(endpoint, path);
    return JNI_FALSE;
  }
}

extern "C" JNIEXPORT void JNICALL
Java_ru_aniparser_aniparser_1mobile_CoreService_stopServer(JNIEnv *, jobject) {
  service.reset();
}
