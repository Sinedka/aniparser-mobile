# AniParser в браузере

Публичная страница https://aniparser.site и панель https://panel.aniparser.site
обслуживаются разными виртуальными хостами nginx. Для www настроен редирект.
Сборка фронтенда не требуется. Общие файлы включают локальный шрифт Manrope
с лицензией OFL. Файлы из public, shared, panel устанавливаются в одноимённые
подкаталоги /var/www/aniparser-web с правами 0644. Не публикуйте весь проект.

## Вход владельца

Откройте панель и вставьте ключ из локального менеджера паролей либо
закрытого файла ~/.config/aniparser/panel.key. Сервер получает случайный
ключ из /etc/aniparser-sync/panel.key (root, 0600) через systemd LoadCredential
из deploy/panel.conf. Для смены создайте новый случайный ключ из 36 байт
в Base64URL, замените обе копии и перезапустите aniparser-sync. Не вводите
значение в аргументах команд, не добавляйте его в файлы сайта или Git.
Сессия на один час хранится в памяти сервера, браузер получает только
HttpOnly Secure SameSite=Strict cookie. Перезапуск завершает сеансы панели.

Статистика включает тестовые аккаунты. Число сеансов отражает действующие
записи устройств, а не количество людей онлайн. Время последней копии
обновляется после SQLite integrity_check. Журнал показывает 20 последних
действий. При блокировке все сессии устройства отзываются, новые входы
запрещены. После разблокировки нужно войти заново. Локальное содержимое
на устройстве пользователя остаётся доступным. Удаление аккаунтов, просмотр
паролей, ключей и пользовательских библиотек через панель не поддерживаются.

## Развёртывание

1. Сохраните действующие конфигурации и запустите aniparser-sync-backup.
   Обновите бинарник из third_party/aniparser_core/sync, скрипт backup.py и
   установите panel.conf в /etc/systemd/system/aniparser-sync.service.d/.
   Порядок сборки описан в ../third_party/aniparser_core/sync/deploy/README.md.
   После daemon-reload перезапустите aniparser-sync и проверьте /api/health.
2. Установите aniparser-web-acme.conf в /etc/nginx/conf.d, создайте
   /var/www/aniparser-web/.well-known/acme-challenge. Проверьте nginx -t
   перед каждой перезагрузкой конфигурации. Выпустите через certbot webroot
   два сертификата aniparser-web (корень и www) и aniparser-panel (panel).
3. Установите оставшиеся aniparser-*.conf в /etc/nginx/conf.d, а файлы
   .timer и .service в /etc/systemd/system. Проверьте nginx -t, перезагрузите
   конфигурацию nginx и включите aniparser-web-renew.timer после daemon-reload.
   Не открывайте порт PocketBase снаружи. /api/owner проксируется только
   на panel.aniparser.site и проверяет Origin, служебный заголовок и сессию.
4. Для локального теста соберите sync в out/panel-server относительно корня
   Core и выполните python3 tests/panel_local.py. Используется временная БД.
   Проверьте, что публичный хост не обслуживает /api/owner, а панель требует
   повторного входа после выхода.
