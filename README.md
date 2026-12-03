# AniParser Mobile

Android-приложение на Flutter для поиска и просмотра аниме. На главной доступны онгоинги, расписание выхода серий и продолжение просмотра. В разделе «Моё» хранятся история, избранное и статусы просмотра. Полноэкранный плеер поддерживает выбор серии, источника, озвучки, качества и скорости.

Каталог, видеопотоки и прогресс обслуживает C++23-ядро в отдельном процессе Android. Flutter общается с ним по IPC v3 через локальный Unix-сокет. Изображения и видео загружаются по URL, которые возвращает ядро. [Исходники aniparser_core](https://github.com/sinedka/aniparser_core)

## Запуск на Android

Для сборки нужен Linux x86_64 с Nix и включёнными flakes. Приложение поддерживает Android 9 (API 28) и новее, а также архитектуры arm64 и x86_64.

```sh
git clone --recurse-submodules https://github.com/Sinedka/aniparser-mobile.git
cd aniparser-mobile
nix develop
flutter pub get
./scripts/android-native-deps.sh arm64-android x64-android
```

Если проект уже клонирован, получить ядро можно командой `git submodule update --init --recursive`.

На телефоне включите отладку по USB, подключите его и подтвердите разрешение на отладку. Найдите идентификатор устройства в выводе первой команды и подставьте его во вторую.

```sh
adb devices -l
flutter run -d <DEVICE_ID>
```

Для запуска на эмуляторе x86_64 с KVM откройте второй терминал в корне проекта и выполните `nix develop .#emulator -c run-test-emulator`. После загрузки эмулятор появится в списке ADB.

## Сборка APK

В подготовленном окружении выполните команду ниже. Готовый файл появится в `build/app/outputs/flutter-apk/app-debug.apk`.

```sh
flutter build apk --debug --target-platform android-arm64,android-x64
```

## Проверки

```sh
flutter analyze
flutter test
```

Для интеграционной проверки на Linux соберите IPC-сервер. Тест запустит его с временным каталогом и проверит сохранение данных после перезапуска процесса.

```sh
cmake -S native -B out/host -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build out/host --target aniparser_server -j2
dart run tool/core_smoke.dart
```

Флаг `--live` добавляет запросы к каталогу и видеопровайдерам. Сценарий повторного открытия карточки после отключения сети проверяется командой `flutter test tool/offline_details_test.dart`; для первого открытия нужен интернет.
