# HANDOFF — состояние работ

> Этот файл читает новый агент в первую очередь. Обновляйте его при передаче
> смены. Рабочая папка: /home/j0schi/SteamLibrary/steamapps/common/ProjectZomboid

## Что уже сделано

- (перечислить закрытые пункты со ссылками на файлы/коммиты)
- сборка: `work/PersonalKnox-dev/tools/build.py`, `work/PersonalWorldGen-dev/tools/build_mod.py`
- dev-сценарий: `~/Zomboid-dev/PersonalKnox/` (`console.txt`, `Lua/PersonalKnox-dev-scenario-result.json`)

## Что осталось

- (список задач; каждая должна иметь проверяемый результат)

## Как проверять

- сборка: `cd work/PersonalKnox-dev && python3 tools/build.py`
- сценарий: запуск через защищённый `~/Zomboid/PersonalKnox-dev/tools/launch_dev.sh`
  с `--source /…/work/PersonalKnox-dev --build …`
- результат: `Lua/PersonalKnox-dev-scenario-result.json` → `"status":"OK"`

## Правила (не нарушать)

1. Не запускать игру после каждой мелкой правки — только когда задача реально
   завершена и проверки зелёные.
2. Не менять `AGENTS.md`, `tools/launch_dev.sh`, `.goal-gate/goal.md` —
   они защищены (и на уровне ФС).
3. Работать в `work/…` копиях; исходный `~/Zomboid` не трогать.
4. Запуск игры — только с `--source` на work-копию и `--build`.
5. Если что-то непонятно — сначала прочитать этот файл и `AGENTS.md`, потом
   спрашивать человека.
