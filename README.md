# Xiaomi TV Box S (2nd Gen) «jaws» — Armbian

Кастомная сборка Armbian для **Xiaomi Mi TV Box S 2nd Gen** (MiTV-AFKR0, MDZ-28-AA,
внутреннее имя `jaws`) на SoC **Amlogic S905X4 (SC2)**, 2 ГБ RAM, 8 ГБ eMMC,
без Ethernet, Wi-Fi Broadcom BCM4335.

Две готовые сборки: **headless-сервер** и **с графическим десктопом LXQt + Kodi**.
Обе собраны из официальных пакетов `ophub/kernel` (ядро `6.18.67-s905x4-ophub`) и
официального DTB `meson-sc2-s905x4-ah212`, исправленного под эту коробку.

> Проект не связан с Xiaomi; все прошивки и пакеты — из открытых репозиториев
> Armbian/ophub.

---

## Сборки

| Сборка | Файл | Размер | sha256 |
|---|---|---|---|
| LXQt-десктоп + Kodi + mpv с HW-декодом | `Armbian_26.11.0_amlogic_s905x4-mibox-s2_trixie_6.18.67_lxqt_2026.12.12.img.gz` | 1 484 977 951 Б | `ec1d483f86db136785edeb848abf5c1900b1b4de7ef5455d41d363e6b921621c` |
| Серверная (headless) | `Armbian_26.11.0_amlogic_s905x4-mibox-s2_trixie_6.18.67_server_2026.12.12.img.gz` | 983 347 359 Б | `c80f75cf18e50e93bf0c0171330474d1573e7f63a452734d03b8a6d5b0e8a5a7` |

Обе сборки получены **в GitHub Actions**: каждый прогон публикует новый релиз,
а файл `sha256sums.txt` в корне репозитория обновляется автоматически
(коммит от `github-actions[bot]`).

```
https://github.com/sergej19882906/Xiaomi-TV-Box-S-2nd-Gen-jaws/releases
```

Образы **не хранятся в git** (лимит GitHub — 100 МБ на файл) — они лежат
в релизах этого репозитория. Скачать и проверить:

```bash
git clone https://github.com/sergej19882906/Xiaomi-TV-Box-S-2nd-Gen-jaws.git
cd Xiaomi-TV-Box-S-2nd-Gen-jaws
sha256sum -c sha256sums.txt
```

Собрать и опубликовать вручную (не в CI) — `bash publish-release.sh`
(нужен gh CLI или `GITHUB_TOKEN` с правом `contents:write`).

> Часть скриптов лежит в git без бита исполнения (`100644` — `publish-release.sh`,
> `tools/build-image.sh`, `tools/patch_dtb.py`, `tools/dtb_dump.py`), поэтому
> запускайте их через `bash script.sh`; остальные уже помечены `100755`.

Полные инструкции — в `docs/`:

* [docs/Mi-Box-S-2nd-Gen-Armbian-LXQt.md](docs/Mi-Box-S-2nd-Gen-Armbian-LXQt.md) — сборка с LXQt и Kodi
* [docs/Mi-Box-S-2nd-Gen-Armbian-server.md](docs/Mi-Box-S-2nd-Gen-Armbian-server.md) — серверная сборка

---

## Поддержка железа

| Узел | Состояние |
|---|---|
| HDMI 2.1 | **работает** — `amlogic,meson-s4-dw-hdmi`, режим 1920x1080@60 зафиксирован в `uEnv.txt` |
| Звук HDMI | **работает** — `amlogic,s4-tohdmitx`; есть аналоговый выход (`s4-toacodec`) и SPDIF/TDM |
| USB | оба контроллера включены (`dwc2` + `dwc3`, USB2/USB3 PHY) |
| eMMC / SD / SDIO | все три контроллера `okay` |
| Wi-Fi | Broadcom BCM4335A0 по SDIO; firmware `BCM4335A0.hcd` + `brcmfmac4329-sdio.bin` в комплекте; драйвер цепляется по SDIO-ID |
| ИК-пульт | **работает** — `amlogic,meson-s4-ir` + NEC-декодер + таблица `rc-beelink-gs1` |
| Bluetooth-пульт | bluez 5.82, `btsdio` подхватывает BT-функцию BCM4335 по SDIO |
| GPU (3D) | Mali-G31 MP2 через **Panfrost** (OpenGL ES 3.1). Vulkan у Panfrost нет |
| Аппаратный декодер | `meson-vdec` (V4L2 stateless/request API, H.264/HEVC/VP9) — в LXQt-сборке работает через mpv и ffmpeg с патчем `v4l2request`; Kodi — нет |
| Ethernet | разъёма на коробке нет (только USB-адаптер или Wi-Fi) |
| Аналоговый видео | отключён в DTB |
| Кнопка/индикатор | кнопки питания нет, `gpio-leds` в DTB нет |

---

## Аппаратное декодирование видео (mpv)

Драйвер `meson-vdec` в нашем ядре умеет только **V4L2 stateless (request) API**.
Стоковые Debian-пакеты этот API не поддерживают: у mpv 0.40 нет опции
`v4l2request`, FFmpeg 7.1 знает только старый stateful `v4l2m2m`, Kodi 21.2 —
тоже без stateless V4L2. Поэтому в LXQt-сборку добавляются собственные бинарники,
собранные в CI на arm64-раннере (контейнер `debian:trixie-slim` — та же
дистрибуция, что и образ, поэтому ABI совпадает):

| Компонент | Версия | Патч | Что даёт |
|---|---|---|---|
| FFmpeg | 8.1.1 | `v4l2-request`, `v4l2-drmprime` | hwaccel `v4l2request` |
| mpv | 0.41.0 | mpv PR #14690 | hwdec `v4l2request` и `v4l2request-overlay` |

Куда это попадает в образе:

* `/opt/mpv-hwaccel/bin/mpv` и `/opt/mpv-hwaccel/bin/ffmpeg` — самодостаточная
  сборка (свой libavcodec внутри, системные библиотеки не подменяются);
* `/usr/local/bin/mpv` — обёртка на этот бинарник;
* `/etc/mpv/mpv.conf` — `hwdec=v4l2request-copy` по умолчанию;
* пункт меню «mpv (аппаратное декодирование)».

Как пользоваться:

```bash
mpv --hwdec=help                                  # в списке должен быть v4l2request
/opt/mpv-hwaccel/bin/ffmpeg -hide_banner -hwaccels   # v4l2request
mpv video.mp4                                     # декодирование в железе
```

* В обычной сессии LXQt/X11 работает `hwdec=v4l2request-copy`: декодирование
  в железе, кадр копируется в память.
* В сессии на DRM без X11 — нулевое копирование:
  `mpv --gpu-context=drm --hwdec=v4l2request`.

Kodi и прочие потребители системного FFmpeg работают как раньше: подмены
`libavcodec.so.61` в образе нет.

> **Не проверено на устройстве:** реальное декодирование подтвердить без
> стенда нельзя. В CI проверяется, что бинарники собираются и действительно
> содержат `v4l2request`.

---

## Что изменено в DTB

Базой взят **официальный** `meson-sc2-s905x4-ah212.dtb` из пакета
`linux-dtb-meson64_6.18.67-1-s905x4-ophub_arm64.deb` — он совместим с ядром
6.18.67 (S4-HDMI, S4-VPU, S4-IR). Правки внесены **бинарно**
(`tools/patch_dtb.py`), всё остальное осталось байт-в-байт:

| Узел | Было | Стало | Зачем |
|---|---|---|---|
| `/` → `model` | Amlogic Meson SC2 S905X4 AH212 Reference Board | Xiaomi Mi TV Box S 2nd Gen (MDZ-28-AA) | идентификация |
| `/` → `compatible` | amlogic,ah212 + amlogic,sc2 | + **xiaomi,mitv-afkr0** | идентификация |
| `/soc/gpu@fe400000` | amlogic,meson-s4-mali | **amlogic,meson-g12a-mali + arm,mali-bifrost** | драйвера `meson-s4-mali` в ядре нет — с этой строкой GPU работает через Panfrost |
| `/soc/bus@fe000000/video-decoder@320000` | amlogic,sc2-vdec | **amlogic,sm1-vdec** | ядро знает только `amlogic,sm1-vdec` — с этой строкой цепляется `meson-vdec.ko` (HW-декодер) |

Проверка: 1347 свойств в обоих DTB, изменены ровно 4, ничего не потеряно и не
добавлено.

> Не пользуйтесь раундтрипом через `dtc` (`dtc -I dtb -O dts` → правка →
> `dtc -I dts -O dtb`): он портит строковые свойства, в частности превращает
> `audio-routing` (NUL + "10") в 0x08. `tools/patch_dtb.py` правит байты
> напрямую.

Точные байты собранного DTB — в `dtb/meson-sc2-mibox-s2.dtb.b64`
(восстановить: `base64 -d dtb/meson-sc2-mibox-s2.dtb.b64 > meson-sc2-mibox-s2.dtb`).

---

## Сборка в GitHub Actions

Образы собирает сам GitHub — вручную ничего собирать не нужно.
Workflow `.github/workflows/build-images.yml`:

* забирает базовый образ Armbian (trixie, S905X4) из официальных релизов
  `ophub/amlogic-s9xxx-armbian` (модель `x96-max-plus-ultra` — тот же SoC SC2);
* ставит вендорённое ядро `6.18.67-s905x4-ophub` из каталога `kernel/`;
* подставляет кастомный DTB (`dtb/`) и конфигурацию загрузчика (`boot/`);
* в **обеих** сборках доустанавливает bluez, bluez-tools и ir-keytable и
  настраивает ИК-приёмник и Bluetooth (`tools/hardware-setup.sh`, пакеты —
  `tools/ci/hardware-packages.txt`);
* для варианта `lxqt` доустанавливает LXQt и Kodi из `deb.debian.org`
  (версии зафиксированы в `tools/ci/desktop-packages.txt`);
* отдельной задачей на arm64-раннере собирает mpv + FFmpeg с патчем
  `v4l2request` (`tools/ci/build-mpv-hwaccel.sh`, Dockerfile в
  `tools/ci/mpv/`) и кладёт их в LXQt-образ как `/opt/mpv-hwaccel`;
* собирает `.img.gz`, сохраняет его артефактом и выкладывает в GitHub Release;
* удаляет предыдущие релизы — в репозитории остаётся только свежая сборка;
* обновляет `sha256sums.txt` в корне репозитория (коммит от `github-actions[bot]`).

Запуск вручную: **Actions → Сборка образов Mi Box S 2 (jaws) → Run workflow**.

| Параметр | Значения | По умолчанию |
|---|---|---|
| `variant` | `both` / `server` / `lxqt` | `both` |
| `base_image_url` | свой URL базового образа | пусто (ищем самый свежий) |
| `publish` | публиковать в Release | `true` |
| `release_tag` | тег релиза | `ci-<номер прогона>` |

Триггеры: ручной запуск, коммит в `main` — если изменены `tools/ci/`, `dtb/`,
`boot/`, файлы ядра в `kernel/` или сам workflow — и еженедельное расписание
(понедельник 04:23 UTC).

Полный конвейер — `tools/ci/build-image-ci.sh`, помощник для MBR — `tools/ci/mbr.py`,
закреплённый базовый образ с URL и sha256 — `tools/ci/base-image.txt`,
фиксированные версии и суммы пакетов — `tools/ci/desktop-packages.txt` (499, LXQt+Kodi)
и `tools/ci/hardware-packages.txt` (3, ИК/BT для обеих сборок).

Сборка самодостаточна: всё, что определяет результат, лежит в репозитории — ядро
(`kernel/`, 89 МБ), кастомный DTB (`dtb/`), конфиги загрузчика и таблица
моделей (`boot/`), состав и версии пакетов (манифесты `tools/ci/*.txt` с URL
и sha256) и сами скрипты сборки.

Не хранятся в git только два крупных внешних входа, и оба закреплены по
контрольной сумме: базовый образ Armbian (872 МБ, `tools/ci/base-image.txt`) и
502 пакета `.deb` из deb.debian.org. При скачивании суммы сверяются, при
расхождении сборка падает. Если ассет базового образа исчезнет в скользящих
релизах ophub, workflow сам найдёт самый свежий образ той же модели
(`x96-max-plus-ultra`).

> **Почему ядро лежит в репозитории.** Серия `s905x4-ophub` (с драйвером
> `amlogic,meson-s4-dw-hdmi`, без которого на SC2 не работает HDMI) публиковалась
> в релизе `ophub/kernel` тега `kernel_s905x4` как `deb-6.18.67.tar.gz`, но 7
> декабря 2026 года релиз был перезаписан более старыми сборками. Опубликованный
> ранее `6.18.67-1-s905x4-ophub` (ядро, модули, DTB-набор) теперь лежит в
> каталоге `kernel/` этого репозитория — 89 МБ, GPL-2.0, сборка ophub/armbian.

## Пересборка

Полностью автоматический путь — тот же, что и в CI:

```bash
# нужны: root, qemu-user-static для arm64, ~12 ГБ свободного места и интернет
sudo VARIANT=server WORKDIR=/tmp/mibox-build bash tools/ci/build-image-ci.sh
sudo VARIANT=lxqt   WORKDIR=/tmp/mibox-build bash tools/ci/build-image-ci.sh
```

Ручной рецепт по шагам (без chroot) — если образ собирается из уже подготовленного rootfs:

```bash
# 1. DTB из официального пакета ophub
python3 tools/patch_dtb.py meson-sc2-s905x4-ah212.dtb meson-sc2-mibox-s2.dtb \
    '/:model:Xiaomi Mi TV Box S 2nd Gen (MDZ-28-AA)' \
    '/:compatible:amlogic,ah212\0amlogic,sc2\0xiaomi,mitv-afkr0' \
    '/soc/gpu@fe400000:compatible:amlogic,meson-g12a-mali\0arm,mali-bifrost' \
    '/soc/bus@fe000000/video-decoder@320000:compatible:amlogic,sm1-vdec'

# 2. ИК-приёмник и Bluetooth — обязательно для обеих сборок
sudo bash tools/hardware-setup.sh /path/to/rootfs

# 3. десктоп (только для LXQt-сборки)
sudo bash tools/desktop-setup.sh /path/to/rootfs

# 4. образ
sudo ROOT_SIZE_BLOCKS=1048576 bash tools/build-image.sh /path/to/rootfs boot.part head.bin out.img.gz
```

> В ручном рецепте не пропускайте шаг 2: без него образ соберётся, но останется
> без ИК-приёмника и Bluetooth.

Подробности — в `tools/RECIPE-README.txt`.

---

## Что проверено, а что нет

Проверено статическим разбором собранных образов: таблица разделов MBR и
сигнатура диска, содержимое FAT-раздела (новое ядро, `uInitrd`, `config`,
`System.map`, кастомный DTB), `uEnv.txt`/`boot.config`/`box-config`,
`/etc/ophub-release`, таблица моделей, состав пакетов dpkg, `modules.dep`,
свойства DTB (сверка всех 1347), целостность ext4 (`e2fsck`).

По последней сборке (релиз `ci-26`): в серверной сборке 486 пакетов, в LXQt — 982,
все со статусом `install ok installed`; `dpkg --audit` пуст. В LXQt-сборке
проверено прямо в образе (в chroot, arm64 под qemu): `mpv --hwdec=help` выводит
`v4l2request` и `v4l2request-copy` (h264, hevc, mpeg2video, vp8, vp9, av1),
`ffmpeg -hwaccels` выводит `v4l2request`; если проверка не проходит — сборка
падает. В серверной сборке присутствуют
`bluez%BT/, `bluez-tools%BT/, `ir-keytable` и helper `mibox-ir-codes`
(0755) вместе с %BT/etc/modules-load.d/ir-remote.conf` и `bluetooth.conf` —
то есть ИК-приёмник и Bluetooth настроены в обеих сборках.

**Требует реального устройства:** загрузка ядра и картинка на HDMI, звук по HDMI,
подъём Wi-Fi с конкретным Broadcom-чипом, ИК- и Bluetooth-пульт, стабильность
Panfrost, установка на eMMC через `armbian-install`.

---

## Ограничения

| Что | Состояние |
|---|---|
| Widevine / Netflix 4K | **нет** — нужен Android TV с лицензией Google |
| Аппаратное декодирование | в LXQt-сборке работает через mpv/ffmpeg с патчем `v4l2request`; Kodi его по-прежнему не умеет; на устройстве не проверено |
| RAM | 2 ГБ — LXQt+Kodi впритык, медиа-сервер без графики комфортнее |
| Ethernet | нет |

---

## Состав репозитория

| Путь | Что это |
|---|---|
| `docs/` | полные гайды по обеим сборкам |
| `tools/patch_dtb.py` | бинарный патчер DTB |
| `tools/build-image.sh` | сборка ext4 + образа + упаковка |
| `tools/desktop-setup.sh` | настройка LXQt/LightDM/Kodi в rootfs |
| `tools/hardware-setup.sh` | общие настройки ИК/Bluetooth в rootfs (обе сборки) |
| `tools/mpv-setup.sh` | установка mpv с HW-декодом (v4l2request) в LXQt-образ |
| `tools/ci/build-mpv-hwaccel.sh` | сборка mpv+FFmpeg (v4l2request) для arm64 в CI |
| `tools/ci/mpv/` | Dockerfile и патчи v4l2-request / mpv PR #14690 |
| `tools/dtb_dump.py` | разбор DTB без внешних зависимостей |
| `boot/` | `boot.config`, `box-miboxs2.config`, `model_database.conf` (ophub) |
| `dtb/` | собранный DTB в base64 |
| `kernel/` | вендорённое ядро `6.18.67-s905x4-ophub` (vmlinuz, initrd, модули, config) |
| `tools/ci/` | скрипты CI-сборки: `build-image-ci.sh`, `mbr.py`, манифесты пакетов (`desktop-packages.txt`, `hardware-packages.txt`), `base-image.txt` |
| `.github/workflows/build-images.yml` | workflow сборки образов |
| `publish-release.sh` | ручная публикация образов в GitHub Release |
