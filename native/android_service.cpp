#include <jni.h>
#include <memory>
#include <string>

#include "core_journal.hpp"
#include "ipc_server.hpp"
#include "server.hpp"

namespace {
JavaVM* vm=nullptr;
jobject owner=nullptr;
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
    JNIEnv *env, jobject self, jstring endpoint) {
  if (service) return JNI_TRUE;
  if(env->GetJavaVM(&vm)!=JNI_OK)return JNI_FALSE;
  if(owner)env->DeleteGlobalRef(owner);
  owner=env->NewGlobalRef(self);
  if(!owner)return JNI_FALSE;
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
Java_ru_aniparser_aniparser_1mobile_CoreService_stopServer(JNIEnv *env, jobject) {
  service.reset();
  if(owner)env->DeleteGlobalRef(owner);
  owner=nullptr;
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

std::string androidSession(const std::string *value) {
  JNIEnv *env = nullptr;
  bool attach = vm->GetEnv(reinterpret_cast<void **>(&env), JNI_VERSION_1_6) ==
                JNI_EDETACHED;
  if (attach && vm->AttachCurrentThread(&env, nullptr) != JNI_OK)
    throw std::runtime_error("Keystore unavailable");
  struct Scope {
    JNIEnv *env;
    bool attach;
    ~Scope() {
      env->PopLocalFrame(nullptr);
      if (attach)
        vm->DetachCurrentThread();
    }
  };
  if (env->PushLocalFrame(8) < 0) {
    env->ExceptionClear();
    if (attach)
      vm->DetachCurrentThread();
    throw std::runtime_error("Keystore unavailable");
  }
  Scope scope{env, attach};
  auto check = [&] {
    if (env->ExceptionCheck()) {
      env->ExceptionClear();
      throw std::runtime_error("Keystore unavailable");
    }
  };
  auto cls = env->GetObjectClass(owner);
  check();
  auto method = env->GetMethodID(cls, "session", "([B)[B");
  check();
  jbyteArray arg = nullptr;
  if (value) {
    arg = env->NewByteArray(value->size());
    check();
    env->SetByteArrayRegion(arg, 0, value->size(),
                            reinterpret_cast<const jbyte *>(value->data()));
    check();
  }
  auto bytes =
      static_cast<jbyteArray>(env->CallObjectMethod(owner, method, arg));
  check();
  std::string result(env->GetArrayLength(bytes), '\0');
  env->GetByteArrayRegion(bytes, 0, result.size(),
                          reinterpret_cast<jbyte *>(result.data()));
  check();
  return result;
}
