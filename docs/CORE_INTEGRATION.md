# Сборка и проверка ядра

Из корня проекта на Linux x86_64 выполните:

```sh
git submodule update --init --recursive
nix develop
flutter pub get
./scripts/android-native-deps.sh arm64-android x64-android
flutter build apk --debug --target-platform android-arm64,android-x64
```

NDK собирает API, Core, cache и in-process фасад Server. vcpkg собирает CPR, curl, OpenSSL и их зависимости для каждой ABI в отдельный каталог. Минимальный API Android — 28, в соответствии с triplet vcpkg. Для USB используйте `adb devices -l` и `flutter run -d <serial>`. Для временного AVD с KVM запустите во втором терминале `nix develop .#emulator -c run-test-emulator`.

На Linux можно отдельно проверить C ABI, запись истории и позиции:

```sh
cmake -S native -B out/host -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build out/host -j2
ANIPARSER_DATA_DIR="$(mktemp -d)" LD_LIBRARY_PATH="$PWD/out/host" dart run tool/core_smoke.dart --live
```

Флаг `--live` дополнительно запрашивает расписание, карточку и варианты потока у реальных провайдеров. Для Android каталог данных задаёт MainActivity до запуска Flutter. Среда подготавливает SSL_CERT_FILE из системных сертификатов Android для OpenSSL.

## Вызовы

`aniparser_call` принимает UTF-8 JSON и возвращает выделенный библиотекой ответ. Обёртка Dart выполняет запрос в isolate и освобождает ответ через `aniparser_free`. Feed, поиск и полная карточка используют API ядра. Фасад сохраняет историю, избранное, взаимоисключающие статусы и позицию просмотра. Для карточек коллекции запрашиваются метаданные по странице ID. Ошибка запроса метаданных оставляет доступными сохранённые ID.

Ответ details содержит реальные players → dubbers → episodes. Обычный источник разрешается через getVideoOptions, AniLibria через getAnilibriaVideos. Core хранит последний выбор источника, озвучки, серии и времени на тайтл. Долговременное независимое хранение позиции каждой серии потребует расширения upstream.

Поля skips.opening.time и length конкретного видео задают старт и длительность в секундах. Это соответствует SkipButton.tsx в версии ПК. Для ветки AniLibria нормализатор ядра отдаёт ordinal и qualities без границ опенинга.
