#include <jni.h>
#include <memory>
#include <string>

#include "core_journal.hpp"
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

extern "C" JNIEXPORT void JNICALL
Java_ru_aniparser_aniparser_1mobile_CoreService_captureCoreLogs(JNIEnv *, jobject) {
  try {
    core_journal::capture_streams();
    core_journal::snapshot(true);
  } catch (...) {
    core_journal::write("warning", "Не удалось подключить сбор нативных сообщений");
  }
}

extern "C" JNIEXPORT jbyteArray JNICALL
Java_ru_aniparser_aniparser_1mobile_CoreService_readCoreLogs(
    JNIEnv *env, jobject, jboolean clear) {
  try {
    const auto snapshot = core_journal::snapshot(clear == JNI_TRUE);
    const auto size = static_cast<jsize>(snapshot.size());
    const auto bytes = env->NewByteArray(size);
    if (bytes && size != 0)
      env->SetByteArrayRegion(bytes, 0, size,
                              reinterpret_cast<const jbyte *>(snapshot.data()));
    return bytes;
  } catch (...) {
    return nullptr;
  }
}
