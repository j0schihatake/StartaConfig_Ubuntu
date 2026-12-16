# StartaConfig_Ubuntu

## Актуальное развёртывание: 06.12.2026

Рабочий каталог этой установки: `/home/j0schi/Program/Strata`.
Две готовые модели находятся на SSD в `model/models/`:

| Модель | Профиль | API | Простой до выгрузки |
| --- | --- | --- | --- |
| IQ2_XS | `/etc/strata/iq2-xs-performance.json` | `127.0.0.1:8080` | 300 с |
| Qwen4-35B-A3B UD-IQ4_XS | `local/strata-qwen4-iq4_xs.json` | `127.0.0.1:8080` | 300 с |

Qwen4 использует один файл
`model/models/Qwen4_IQ4_XS/Qwen4-35B-A3B-IQ4_XS-Strata.gguf`
(31 442 660 544 байта), профиль экспертов в том же каталоге и отдельный
`model/packs/qwen4-iq4_xs` с токенизатором. Все эти файлы нужны для запуска.
Исходные загрузки и временные копии Qwen4 удалены после проверки.
Веса обеих моделей защищены от записи; модели и бинарники не хранятся в Git.
Этот подготовленный GGUF проверен в Strata; совместимость с Ollama не проверялась.

Установлены Control 0.1.75.2, основной движок 0.1.73 CUDA 12 и движок
Qwen4 `strata-q4-lite` 0.1.75.1 CUDA 12. Сведения о компонентах сохранены
в `local/components/installed-versions.json`. Старый движок 0.1.50 оставлен на диске.
Конфиги содержат абсолютные пути этой машины: при переносе нужно изменить
пути в обоих профилях Qwen4 и подготовить веса с pack на целевой машине.

### Контекст модели

При запуске через ярлык `tools/strata-context.py` читает из GGUF по пути
`--native` ключ `<general.architecture>.context_length` штатным модулем Control.
Для текущих весов IQ2_XS это 262 144 токена, для Qwen4 — 1 048 576.
Это пределы моделей. Фактическая ёмкость зависит от доступной памяти.

При расхождении обновляются `--max-context` в `args` и, если есть, `args_written`.
Для системного профиля IQ2_XS нужен sudo, прежний файл получает суффикс `~`.
Служба со старым контекстом перезапускается. Ярлык сверяет модель и
`max_context` через `/health`. Для Qwen4 проверка повторяется после загрузки.
После обновления запустите установщик ярлыков, чтобы обновить копию запуска IQ2_XS.

Проверка без записи выводит имя модели, предел и признак расхождения (1 или 0).

```bash
python3 tools/strata-context.py /etc/strata/iq2-xs-performance.json
python3 tools/strata-context.py local/strata-qwen4-iq4_xs.json
```

### Установка и запуск ярлыка

Требуются установленный Strata Control с `local/terminal/bin/strata`,
компоненты в `local/components`, готовая модель с pack, Python 3, curl,
systemd user session и GNOME Terminal для ярлыка.
После восстановления файлов модели и компонентов:

```bash
bash tools/install-qwen4-shortcut.sh
bash tools/start-strata-qwen4.sh --no-open
curl -fsS http://127.0.0.1:8080/health
```

Установщик создаёт ярлыки `~/Desktop/strata-stop.desktop` (полная остановка
обеих служб) и `~/Desktop/strata-qwen4.desktop` (или системный каталог
рабочего стола), `~/.local/bin/strata-qwen4-start.sh` и
`~/.config/systemd/user/strata-qwen4.service`. Загрузка при входе не включается.
Известный прежний `~/.local/bin/strata-start.sh` получает переключение моделей;
его копия сохраняется как `strata-start.sh.before-qwen4`. При выборе одной
модели скрипт останавливает другую службу и освобождает общий порт 8080. Для старого системного сервиса
по-прежнему может потребоваться sudo.

Оба ярлыка запуска используют один адрес `http://127.0.0.1:8080`:
Javader в меню `/model` → `strata` получает текущую модель через `/v1/models`.
Две службы одновременно на этом порту не запускаются. Если адрес Strata
в Javader вручную менялся на 8081, верните его на 8080 в меню провайдера.
Ярлык «Остановить Strata» запускает `tools/stop-strata.sh`, останавливая
`strata-qwen4.service` пользователя, системную `strata.service` и прежнюю
пользовательскую `strata-iq2xs.service`, если она запущена. Это полная остановка,
в отличие от `local/stop-strata.sh`, который только выгружает старую модель.
Для системной службы sudo запрашивает пароль в окне терминала. Остановка
не отключает её запуск при следующей загрузке системы. Параллельные клики
защищены общим lock-файлом в пользовательском runtime-каталоге.
Проверка сценариев без запуска моделей: `python3 tools/test-strata-launchers.py`.

Журнал: `journalctl --user -u strata-qwen4 -n 40`.
Откат ярлыка и службы: `bash tools/install-qwen4-shortcut.sh --off`.
Модель и профили при откате сохраняются; прежний скрипт возвращается,
если установленная версия не изменена пользователем.

### Подготовка и обновление

Обновление установленного Control и основного движка штатным подписанным
обновлятором (может загрузить более новые версии):

```bash
STRATA_COMPONENTS_DIR="$PWD/local/components" local/terminal/bin/strata update \
  --components-dir "$PWD/local/components" \
  --model-config /etc/strata/iq2-xs-performance.json --output jsonl
```

Qwen4 готовится штатным `strata launch --family qwen4-35b-a3b --model UD-IQ4_XS`
с выбранным каталогом данных и CUDA 12. Это скачивание исходников весов;
для повторной подготовки потребуется дополнительное свободное место.
`tools/prepare-qwen4-ssd.py` переносит уже подготовленный runtime на SSD
с проверкой места и SHA-256. Это промежуточный этап: он пишет профиль
с отдельными файлами. `tools/merge-qwen4-gguf.py --trunk ... --ple ...
--output ... --report ...` объединяет подготовленный 40-слойный trunk и PLE
в один GGUF, проверяя неизменность каждого тензора и запас места 2 ГиБ.
После объединения обязательно пересобрать pack штатным `iq_pack.py` из
активного Control с `--compat-bf16`: смещения старого pack уже не подходят.
В конечном профиле `--native`, `--native-dense-gguf` и `--ple-gguf` указывают
на общий GGUF. Готовые профили сохранены в `local/` и `local/install/`.
Исходники можно удалять только после проверки объединённого файла и ответов.
Не запускайте перенос поверх готовой защищённой модели как способ старта.

При испытаниях Qwen4 использовались контекст 32768, KV int8, MTP и thinking выключены, резерв VRAM 512 МиБ.
Короткие проверки дали около 36 токенов/с после прогрева и первый токен
за 0,09–0,11 с; прежняя IQ2_XS — около 26 токенов/с. Это локальные короткие
замеры, они не оценивают общее качество модели. Проверены полные ответы,
OpenAI и Anthropic API, поиск значения в запросе на 7719 токенов и повторный
запуск через службу после защиты весов от записи.
Результаты: `analysis/strata-update-20261206-034427/`.
Программных квот CPU/памяти в старой службе не обнаружено;
в финальной проверке не было активного температурного троттлинга GPU.
Защиты оборудования и лимиты питания не менялись.

Ниже — историческое описание прежних установок.


## Уточнение после проверки 12.11.2026

Ниже сохранено описание прежнего профиля IQ1_M. Фактически системный сервис
сейчас запускает `local/strata-iq2_xs.json`: IQ2_XS, контекст 65536,
`--prefill auto`, MTP `--spec 4`, `--kv int8 --kv-resident 32768`.
Дублирующий пользовательский `strata-iq2xs.service`, который конфликтовал
за порт 8080, отключён. Рабочий системный сервис оставлен включённым.

Замеры и экспериментальный профиль лежат в
`../analysis/strata-performance-2026-11-12/`. Увеличение резерва VRAM до
1280 МиБ в коротком тесте снизило скорость, поэтому этот вариант не применён.
`../tools/apply-strata-performance.sh` устанавливает отдельный systemd override,
который меняет только простой до выгрузки: 600 → 300 секунд (5 минут).
Для установки нужен root. Для уже установленного override изменить интервал:
`sudo bash ../tools/set-strata-idle.sh 300`.
Откат: `sudo bash ../tools/apply-strata-performance.sh --off`.

Замер: `bash ../tools/bench-strata.sh LABEL 128 8080 --repeat 2`.
Сначала нужно загрузить модель через `/load`; результат — JSONL с временем
до первого токена и скоростью выдачи. SSE-скорость приблизительная;
показания движка доступны в `/metrics`. Короткий тест не измеряет работу
на длинном контексте.

Конфигурация и скрипты для локального сервиса **Strata** с моделью
**Qwen3.8-Flash-Next Coder IQ1_M** (GSQ-RCO, IQ1_M) на ноутбуке MSI GT62VR
(GTX 1070, 8 ГБ VRAM, 64 ГБ RAM, Ubuntu).

## Что лежит

```
local/
  start-strata.sh              запуск сервиса + загрузка модели (sudo systemctl)
  stop-strata.sh               выгрузка модели из памяти (сервис остаётся)
  strata-iq2_xs.json           старый профиль IQ2_XS (запасной)
  install/
    strata-coder-iq1_m.json    рабочий профиль Coder IQ1_M (current)
systemd/
  strata.service               системный юнит (запуск при загрузке, User=j0schi)
  strata.service.user-iq2xs.bak  прежний пользовательский юнит IQ2_XS
tools/
  download-coder-iq1m.sh       скачивание двух шардов IQ1_M с Hugging Face
  bench-strata.sh              замер скорости (tok/s) на фиксированном промпте
  lock-strata-configs.sh       chattr +i на профили и юнит (только root)
  system-strata-service.sh     перевод сервиса из user- в system-юнит и обратно
```

## Ключевые настройки профиля Coder IQ1_M

- `lazy_load: true`, `idle_unload_s: 600` — модель грузится по первому запросу
  и выгружается через 10 минут простоя (иначе держит ~28 ГБ RAM).
- `--max-context 262144` (максимум модели; `qwen4exp.context_length`),
  `--kv int8 --kv-grow` — KV занимает VRAM по мере роста контекста.
- `--expert-cache auto`, `--prefill 256`, `--spec 2` — подобрано замерами:
  ~6–8 ток/с на GTX 1070; 64K контекста комфортнее, 256K — ёмкость.

## Установка

1. Скопировать `local/*` в каталог запуска Strata (например
   `~/Program/Strata/local/`).
2. Юнит: `sudo cp systemd/strata.service /etc/systemd/system/`,
   `sudo systemctl daemon-reload && sudo systemctl enable --now strata`.
3. Модель: `bash tools/download-coder-iq1m.sh` (два шарда ~58 ГБ) и собрать
   pack: `python3 tools/iq_pack.py --gguf <shard1> --out model/packs/coder-iq1_m`.
4. Закрепить конфиги: `sudo bash tools/lock-strata-configs.sh`.

## Проверка

```bash
curl -s http://127.0.0.1:8080/health
# {"status":"ok","model":"qwen3.8-flash-next-coder-iq1_m","max_context":262144,"loaded":false,...}

curl -s -X POST "http://127.0.0.1:8080/unload?wait=1"   # выгрузить модель
sudo systemctl restart strata                            # только админ
```

## Безопасность

- Сервис системный: start/stop/restart и правка юнита — только root.
- Профили и юнит закреплены `chattr +i`; снять: `sudo bash tools/lock-strata-configs.sh --off`.
- Сервис слушает только `127.0.0.1:8080`; внешний доступ закрыт (lanblock).
