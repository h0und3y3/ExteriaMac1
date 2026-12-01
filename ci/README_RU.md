# Сборка Telegram Desktop 1.8.15 для OS X 10.9 на GitHub (macOS 15 Intel)

## Что исправлено

### 1. Почему клиент не работает в 2026 (рантайм)
В `Telegram/SourceFiles/mtproto/dc_options.cpp` были только старые RSA‑ключи серверов
(c3b42b02…, 0bc35f35…, 15ae5fa8…, aeae98e1…, 5a181b22…). У актуальных серверов Telegram
ключ `d09d1d85de64fd85` (тестовые — `b25898df208d2603`). Без общего ключа рукопожатие
MTProto не завершается, клиент вечно «Connecting…». Ключи добавлены (старые оставлены).

**Не проверено:** слой API клиента 105 (сейчас ~225). Сервер может отвечать
`UPDATE_APP_TO_LOGIN` при новом входе; уже сохранённая сессия (tdata) обычно продолжает работать.
Если после сборки вход не проходит — пришлите текст ошибки из лога (`~/Library/Application Support/Telegram Desktop/log.txt`).

### 2. Сборка
* `qtbase_5_6_2.diff` — снова оригинальный патч tdesktop (дописанный ранее кусок ломал `git apply`).
* `qtbase_5_6_2_xcode16.diff` — доп. патч Qt 5.6.2: конфликт `_bit_scan_*` с новым clang,
  `is_unsigned<enum>` (ошибка clang ≥16), флаги, единый libc++. Проверено: оба патча
  применяются подряд на чистый тег v5.6.2; QtCore/QtNetwork этим патчем собираются clang 18 на Linux.
* `libcxx17_macos10_8.diff` — libc++ 17 вызывает `clock_gettime()` (macOS 10.12+). На 10.9 приложение
  упало бы при первом `steady_clock`. Заменено на `mach_absolute_time`/`gettimeofday`.
* gyp: Python 3 «gyp‑next» (закреплён коммит) + `ci/patch_gyp_xcode.py` вместо старого gyp.diff.
  Проверено: весь проект генерируется (на Linux с заглушками xcodebuild).
* Сабмодулей в zip нет — `ci/fetch-submodules.sh` скачивает точные коммиты upstream v1.8.15.
* libc++ 17 теперь подключается ко ВСЕМ целям (раньше только к Telegram), включая libtgvoip.
* Зависимости в `/usr/local/tdeps` (на Intel‑раннере /usr/local принадлежит Homebrew).
* Убраны: crashpad, тесты (Catch), VideoToolbox/hwaccel и `_at` декодеры FFmpeg, LTO.
* Xcode выбирается параметром workflow (`auto` = 15.4, 16.2, 16.4, …); при ошибке линковки
  автоматически повторяется сборка с `-ld_classic`.
* Каждый этап зависимостей логируется (`Libraries/logs`), кэшируется и при падении сохраняется,
  чтобы повторный запуск продолжил с места ошибки. Логи — в artifact `logs`.

## Как запустить
1. Залейте содержимое в репозиторий GitHub.
2. (Рекомендуется) Settings → Secrets → `API_ID`, `API_HASH` с https://my.telegram.org.
   Без них используются тестовые 17349 (собирается, но сервер их ограничивает).
3. Actions → «macOS build» → Run workflow. Результат: artifact `Telegram-macOS` (zip, ad‑hoc подпись).
4. Первый запуск долгий (Qt + FFmpeg + libc++ ≈ 1.5–3 ч), следующие — из кэша.

## Честно о непроверенном
Собрать на настоящем macOS я не мог. Проверено на Linux: применение патчей, генерация проекта,
синтаксис скриптов, сборка ядра Qt современным clang. Если какой‑то этап упадёт — скачайте
artifact `logs` и пришлите первые ошибки (они же выведены в Summary задания).
