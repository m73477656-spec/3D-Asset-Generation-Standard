# Спецификация Windows BAT Launcher

## 1. Назначение
Launcher запускает Blender-генератор двойным щелчком по BAT-файлу. Перед запуском он получает актуальный Python-скрипт из доверенного GitHub-репозитория, сохраняет его в cache, проверяет Blender, запускает генерацию и проверяет результаты.

BAT — точка входа пользователя. Сложную логику чтения INI, HTTP, поиска Blender и проверки JSON реализуй в PowerShell.

## 2. Структура проекта

~~~text
3D_ASSET_PROJECT/
├── RUN_3D_GENERATOR.bat
├── launcher_config.ini
├── Tools/
│   ├── Blender/generate_model.py
│   └── Windows/
│       ├── launcher.ps1
│       └── update_script.ps1
├── _launcher_cache/
├── Output/
└── logs/
    ├── launcher.log
    ├── blender.log
    └── generation_status.json
~~~

Назначение:
- BAT — пользовательский запуск.
- launcher_config.ini — настройки.
- launcher.ps1 — координатор запуска.
- update_script.ps1 — загрузка и замена генератора.
- Tools/Blender/generate_model.py — резервная копия.
- _launcher_cache/generate_model.py — последняя успешно скачанная версия.
- Output — результаты.
- logs — журналы и статус текущего запуска.

## 3. Последовательность
1. BAT определяет корневую папку и вызывает launcher.ps1.
2. PowerShell читает конфигурацию.
3. Проверяет GitHub owner, repository, branch и script path.
4. Формирует URL вида https://raw.githubusercontent.com/OWNER/REPOSITORY/BRANCH/PATH.
5. Скачивает файл во временный файл.
6. Проверяет успешность HTTP-запроса, размер и признаки HTML-страницы.
7. Только после проверки обновляет cache.
8. При сетевой ошибке применяет последний cache; при первом запуске допускается bundled fallback.
9. Находит Blender и проверяет версию.
10. Удаляет статус предыдущего запуска и вызывает Blender с актуальным cache-скриптом.
11. Python-генератор создаёт результаты и записывает JSON status-файл.
12. Launcher проверяет код возврата, status=success и существование каждого файла в artifacts.
13. Показывает успех только после проверок.

## 4. Конфигурация
См. templates/launcher_config.ini. Поля:
- GITHUB.OWNER — владелец.
- GITHUB.REPOSITORY — репозиторий с генератором.
- GITHUB.BRANCH — ветка или ref.
- GITHUB.SCRIPT_PATH — путь к скрипту внутри репозитория.
- BLENDER.EXECUTABLE — необязательный полный путь к blender.exe.
- BLENDER.MIN_VERSION — минимальная версия.
- PROJECT.OUTPUT_DIRECTORY — папка результатов.
- PROJECT.CACHE_DIRECTORY — cache.
- PROJECT.FALLBACK_SCRIPT — резервный генератор.
- PROJECT.OFFLINE_FALLBACK — разрешить bundled fallback.

Конфигурация должна реально читаться PowerShell-кодом. Относительные пути вычисляй от корня проекта; поддерживай пробелы и кириллицу.

## 5. Контракт BAT
BAT должен:
- определить корень через %~dp0;
- проверить наличие launcher.ps1;
- вызвать PowerShell с -NoLogo -NoProfile -ExecutionPolicy Bypass;
- сохранить код завершения PowerShell;
- показать понятный результат;
- при запуске двойным щелчком оставить окно открытым;
- вернуть исходный код ошибки через exit /b.

Не помещай в BAT токены, пароли или сложную бизнес-логику.

## 6. Контракт обновлятора
update_script.ps1 принимает URL, Destination, необязательный FallbackFile и LogFile.

Обязательные свойства:
- только HTTPS;
- до трёх попыток с timeout;
- временный файл рядом с Destination;
- проверка непустого размера и отсутствие HTML/страницы ошибки;
- замена cache только после проверки;
- сохранение предыдущей рабочей версии до успешного обновления;
- логирование времени, размера и SHA256;
- при сбое — cache, затем bundled fallback, затем фатальная ошибка.

SHA256 из того же изменяемого публичного источника не защищает от подмены этого источника. Для проверки доверия используй фиксированный commit, подписанный release или хеш из независимого доверенного источника.

## 7. Поиск Blender
Порядок:
1. Путь BLENDER.EXECUTABLE из конфигурации.
2. blender.exe из PATH.
3. Стандартные каталоги Program Files и LocalAppData.
4. Сообщение с предложением указать полный путь в INI.

Запусти blender.exe --version, извлеки версию и сравни с MIN_VERSION. Если версия ниже минимальной, остановись до генерации. Не обновляй Blender автоматически.

## 8. Контракт запуска Blender Python

~~~powershell
& $BlenderExe --background --factory-startup --python $ScriptPath -- --project-root $ProjectRoot --output-dir $OutputDir --status-file $StatusFile
~~~

Аргументы после разделителя получает Python через sys.argv. Проверяй их наличие и корректность. После успешного обновления запускай файл из cache, а не устаревшую резервную копию.

## 9. Статус JSON и критерий успеха

~~~json
{
  "status": "success",
  "generator_version": "1.0.0",
  "created_at": "2026-01-01T12:00:00Z",
  "artifacts": [
    "C:/Project/Output/asset.blend",
    "C:/Project/Output/asset.glb"
  ],
  "message": "Generation completed"
}
~~~

При ошибке status=failed и краткое описание в message. Записывай JSON через временный файл и замену.

Успех принимается только если Blender завершился без критической ошибки, status-файл существует и содержит success, список artifacts не пуст, каждый файл существует и имеет ненулевой размер.

## 10. Логи
Разделяй:
- launcher.log — конфигурация, поиск Blender, обновление и итог;
- blender.log — stdout/stderr Blender;
- generation_status.json — машинно-читаемый результат.

Не записывай секреты в логи. Ошибка должна подсказывать действие: установить Blender, исправить путь, проверить сеть, GitHub URL или открыть blender.log.

## 11. Offline
- Интернет есть — скачай актуальный скрипт.
- Интернет недоступен — используй последний cache.
- Cache отсутствует, fallback включён и существует — скопируй fallback в cache.
- Cache и fallback отсутствуют — остановись с кодом ошибки.

Показывай предупреждение, когда запускается локальная версия, которая может быть не последней.

## 12. Безопасность
Python-код с GitHub исполняется с правами текущего пользователя. Используй только доверенные репозитории. Для релизов предпочитай immutable commit SHA или tag. Плавающую main используй только по осознанному выбору пользователя. Не встраивай PAT в BAT, INI или исходники. Для приватного GitHub нужна отдельная защищённая авторизация.

## 13. Проверка
Проведи сценарии из tests/LAUNCHER-TEST-CHECKLIST.md на реальной Windows-системе. Если среда недоступна, сообщи о статической проверке и не заявляй, что запуск подтверждён.
