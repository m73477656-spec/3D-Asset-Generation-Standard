# Как использовать шаблоны

Шаблоны в этой папке предназначены для копирования в отдельный репозиторий конкретного 3D-генератора. Сам репозиторий 3D-Asset-Generation-Standard хранит стандарт и примеры; он не является репозиторием готового генератора модели.

## 1. Создай репозиторий генератора

Например, для отдельного генератора дерева или камня создай свой GitHub-репозиторий. В нём Python-файл должен находиться по пути, который будет указан в конфигурации.

Пример структуры отдельного проекта:

~~~text
TREE-GENERATOR/
├── RUN_3D_GENERATOR.bat
├── launcher_config.ini
├── Tools/
│   ├── Blender/
│   │   └── generate_model.py
│   └── Windows/
│       ├── launcher.ps1
│       └── update_script.ps1
├── _launcher_cache/
├── Output/
└── logs/
~~~

## 2. Скопируй шаблоны

- templates/RUN_3D_GENERATOR.bat — в корень проекта.
- templates/launcher_config.ini — в корень проекта.
- templates/launcher.ps1 — в Tools/Windows/.
- templates/update_script.ps1 — в Tools/Windows/.
- templates/generate_model_template.py — в Tools/Blender/; переименуй в generate_model.py.

## 3. Настрой launcher_config.ini

Укажи реальный GitHub-репозиторий, в котором будет храниться актуальный Python-генератор:

~~~ini
[GITHUB]
OWNER=your-github-owner
REPOSITORY=your-generator-repository
BRANCH=main
SCRIPT_PATH=Tools/Blender/generate_model.py
~~~

OWNER и REPOSITORY относятся к репозиторию генератора, а не к этому репозиторию со стандартом и промтами.

Заполни при необходимости полный путь к blender.exe. Относительные пути в конфигурации считаются от корня проекта.

## 4. Замени демонстрационную геометрию

Файл generate_model_template.py создаёт простой демонстрационный куб, чтобы показать контракт между Blender и Launcher. Это smoke-test шаблон, а не генератор дерева, камня или другого законченного игрового ассета.

Замени функцию create_demo_asset() и выходные имена файлов на реализацию конкретного объекта. Сохрани поддержку аргументов project-root, output-dir, status-file и JSON status-контракта.

## 5. Синхронизируй резервную копию

Файл Tools/Blender/generate_model.py является bundled fallback. Он должен быть рабочей версией того же генератора и поддерживать тот же интерфейс аргументов, что и версия на GitHub.

После изменения генератора синхронизируй резервную копию, иначе в offline-режиме пользователь может запустить более старую реализацию.

## 6. Проверь запуск

Выполни сценарии из ../tests/LAUNCHER-TEST-CHECKLIST.md. Проверяй запуск на целевой Windows-системе с установленным Blender. Не считай шаблон проверенным на реальной машине, пока не выполнен фактический запуск.
