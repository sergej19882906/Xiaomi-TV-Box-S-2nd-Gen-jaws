# Armbian (серверная сборка) для Xiaomi Mi TV Box S 2nd Gen (MiTV-AFKR0 / «jaws», Amlogic S905X4)

Кастомная сборка под конкретную коробку: готовый образ, DTB, рецепт пересборки и
пошаговая инструкция по прошивке и настройке медиа-центра.

Это **пересборка** предыдущей серверной версии: та же база, но с исправлениями,
найденными при разборе железа и ядер. Без графического оболочки (для неё есть
отдельная сборка с LXQt).

---

## 1. Что исправлено (по сравнению с версией от 26.11.2026)

| Что | Было | Стало |
|---|---|---|
| Ядро | `6.18.63-meson64` — **нет** драйвера `amlogic,meson-s4-dw-hdmi`, на S905X4 HDMI не работал | `6.18.67-s905x4-ophub` (официальное ядро ophub для S905X4): есть S4-HDMI, S4-VPU, S4-IR |
| База DTB | upstream `meson-sc2-ah212-generic.dtb` | официальный `meson-sc2-s905x4-ah212.dtb` из пакета `linux-dtb-meson64_6.18.67-1-s905x4-ophub` |
| GPU в DTB | `amlogic,meson-g12a-mali` + `arm,mali-bifrost` (нормально) | `amlogic,meson-s4-mali` — **такого драйвера в ядре нет** → заменено на `amlogic,meson-g12a-mali` + `arm,mali-bifrost` (Panfrost) |
| Декодер видео в DTB | ноды не было | нода `video-decoder@320000` переименована `amlogic,sc2-vdec` → `amlogic,sm1-vdec` — теперь цепляется `meson-vdec.ko` (HW-декодер) |
| Wi-Fi в DTB | добавлена нода `/soc/mmc@fe08c000/wifi@1` (`brcm,bcm4335a0`) — **на контроллере eMMC**, а не SDIO; плюс этот compatible перехватывал драйвер `hci_uart` | нода удалена: brcmfmac садится на BCM4335 по SDIO-ID (`sdio:c*v02D0d4335*`), SDIO-контроллер `mmc@fe088000` включён штатно |
| ИК-пульт | приёмника в DTB не было → пульт не работал | добавлен `ir@84040` (`amlogic,meson-s4-ir`) + NEC-декодер + таблица `rc-beelink-gs1`, всё грузится автоматически |
| Bluetooth | bluez не было | bluez 5.82 + `bluetoothctl`; BT-функция BCM4335 подхватывается `btsdio` по SDIO |
| Метаданные | `release=6.18.63-meson64`, `KERNEL_VERSION=6.18.63` | `release=6.18.67-s905x4-ophub`, `KERNEL_VERSION=6.18.67`, `KERNEL_SIGNATURE=s905x4-ophub` |
| База dpkg | `linux-image-current-meson64` числился установленным, а файлов уже нет | пакет вычищен, `dpkg --audit` пуст |

---

## 2. Что внутри

| Компонент | Значение |
|---|---|
| Дистрибутив | Debian 13 «trixie» (arm64), сборка Armbian 26.11.0 |
| Ядро | `6.18.67-s905x4-ophub` (`linux-image_6.18.67-1-s905x4-ophub`) + initramfs ophub |
| DTB по умолчанию | `meson-sc2-mibox-s2.dtb` (собран под эту коробку) |
| U-Boot | `u-boot-s905x4.bin` (Amlogic overload), в комплекте также `u-boot.sd` / `u-boot.usb` |
| Загрузка | `boot.config` → `box=miboxs2` → `box-config/box-miboxs2.config`; параллельно `uEnv.txt` → `FDT=` |
| Прошивки Wi-Fi | полный набор `brcmfmac*` (4335 / 43430 / 43436 / 4354 / 4356) в `/lib/firmware/brcm/` |
| Дополнительно | bluez 5.82 + bluez-tools, ir-keytable 1.30.1 (для ИК-пульта) |
| Разделы | 1: FAT32 511 МиБ (lba 8192), 2: ext4 3.0 ГиБ (lba 1056768, UUID `be31fc77-fe5e-44f9-a2ca-59c6391c8b74`, метка `ROOTFS`) |

Графической оболочки нет — образ для headless-медиа-сервера (Jellyfin/Kodi
в systemd-юните, IPTV через `tvheadend`).

### Что изменено в DTB

Базой взят **официальный** `meson-sc2-s905x4-ah212.dtb` из пакета
`linux-dtb-meson64_6.18.67-1-s905x4-ophub_arm64.deb` — он совместим с новым
ядром (драйверы `amlogic,meson-s4-dw-hdmi`, `amlogic,meson-s4-vpu`,
`amlogic,meson-s4-ir`).

Правки внесены **бинарно** (скрипт `patch_dtb.py` из рецепта), остальное
побайтово идентично эталону — включая строку `audio-routing`, которую портит
любой раундтрип через `dtc`:

| Узел | Было | Стало |
|---|---|---|
| `/` → `model` | Amlogic Meson SC2 S905X4 AH212 Reference Board | Xiaomi Mi TV Box S 2nd Gen (MDZ-28-AA) |
| `/` → `compatible` | amlogic,ah212 + amlogic,sc2 | + **xiaomi,mitv-afkr0** |
| `/soc/gpu@fe400000` → `compatible` | amlogic,meson-s4-mali | **amlogic,meson-g12a-mali + arm,mali-bifrost** (Panfrost) |
| `/soc/bus@fe000000/video-decoder@320000` → `compatible` | amlogic,sc2-vdec | **amlogic,sm1-vdec** (мезon-vdec, HW-декодер) |

Проверено: 1347 свойств в обоих DTB, изменены ровно 4, ничего не потеряно.

---

## 3. Что понадобится

- microSD-карта 8 ГБ+ (или USB-накопитель);
- кабель **USB-A ↔ USB-A** — для разблокировки загрузчика через fastboot/adnl;
- Windows или Linux для `fastboot`/`adnl` (нужны один раз, для снятия блокировки);
- терпение: eMMC коробки — 8 ГБ, из них под систему реально уйдёт ~4–5 ГБ.

> **Важно.** В коробке нет Widevine. Netflix/Disney+ в HD/4K работать не будут
> вообще — в отличие от стокового Android TV, который за счёт сертификата Xiaomi
> даёт 4K. Плата этого не вернуть: сертификаты DRM хранятся в TEE/разделе
> vendor, и Armbian их не подхватывает. Если 4K-стриминг обязателен — оставайтесь
> на Android TV (с root, если нужен Kodi).

---

## 4. Шаг 1. Разблокировка загрузчика

У коробки `secure: no` — блокировка снимается штатно, терять прошивку не нужно.

**Шаг 1.1.** На коробке: Настройки → О системе → Сборка → 4 раза нажать «Номер сборки»
(включить «Отладка по USB» → «Разблокировка OEM»).

**Шаг 1.2.** Подключить коробку к ПК по USB (в коробке USB-A, поэтому нужен кабель USB-A ↔ USB-A),
выполнить:

```
adb reboot bootloader
fastboot devices
fastboot flashing unlock
fastboot flashing unlock_critical
fastboot getvar unlocked        # должно быть unlocked: yes
```

**Шаг 1.3.** Обойти AVB (иначе ядро не стартует — проверяется подписью `vbmeta`):

```
fastboot --disable-verity --disable-verification flash vbmeta_a vbmeta.img
fastboot --disable-verity --disable-verification flash vbmeta_b vbmeta.img
```

`vbmeta.img` берётся из стокового fastboot-пакета MDZ-28-AA
(см. `x011/Root-Xiaomi-TV-Box-S-2nd-Gen-MDZ-28-AA` и writeup `therosaer` в gist).

**Шаг 1.4.** Если коробка не видна в fastboot: путь через `adnl` (наблюдение —
устройство появляется в DNL-режиме почти сразу после подачи питания при подключённом
USB, без загрузки Android):

```
./adnl getvar identify
fastboot reboot bootloader
fastboot flashing unlock
```

---

## 5. Шаг 2. Первая загрузка с карты

1. Записать образ на microSD:

```bash
gzip -dc Armbian_26.11.0_amlogic_s905x4-mibox-s2_trixie_6.18.67_server_2026.12.07.img.gz | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
```

   Лить через balenaEtcher / Rufus / ApplePi.

2. Вставить карту в **USB**-порт коробки (в коробке один USB-A), HDMI — в телевизор,
   питание — подключить.
3. Включить коробку. Штатный u-boot Xiaomi сам подхватывает с карты файл
   `s905_autoscript.cmd` → тот грузит `u-boot.ext` (= `u-boot-s905x4.bin`) →
   mainline-u-boot читает `uEnv.txt` с этой же карты → стартует Armbian с карты.
   Никаких «зубочисток» и кнопки Reset на этой коробке не нужно.

   Важно: на карте **не должно** быть файла `boot_android` — если он есть, u-boot
   намеренно прервёт загрузку Linux (штатная защита ophub от загрузки Android-системы).
   В нашем образе такого файла нет.

4. Первый запуск: спросит root-пароль и логин (логин по умолчанию `root`,
   пароль — тот, что задали), дальше — обычный первый старт Armbian.

Если с карты не загружается — см. раздел 9 (прошивка напрямую в eMMC).

---

## 6. Шаг 3. Установка на внутреннюю память (eMMC)

Из работающей системы:

```
armbian-install            # интерактивный установщик ophub
```

Скрипт сам определит модель по `/etc/ophub-release` (`BOARD='s905x4-mibox-s2'`),
перенесёт ядро, DTB и rootfs в разделы eMMC, заменит загрузчик и попросит
перезагрузку. **Перед этим убедитесь, что система на карте работает** — установка
на eMMC единственный шаг, где ошибка приводит к «окирпичиванию».

После установки:

```
df -h /                     # должен быть раздел ~4-5 ГБ на eMMC
```

---

## 7. Шаг 4. Wi-Fi

BCM4335A0 подключается по SDIO; отдельной DT-ноды для него не нужно — brcmfmac
садится на чип по SDIO-ID (`sdio:c*v02D0d4335*`), а SDIO-контроллер
`mmc@fe088000` включён в DTB.

Проверка:

```
dmesg | grep -iE "brcm|mmc|firmware" | head -40
ip link                      # должен появиться интерфейс wlan0
cat /sys/bus/sdio/devices/*/modalias
```

Типичные сценарии:

| Симптом | Что делать |
|---|---|
| `brcmfmac` не находит чип | проверить, что модуль загружен: `lsmod | grep brcmfmac`; firmware `brcmfmac4329-sdio.bin` и `BCM4335A0.hcd` уже лежат в `/lib/firmware/brcm/` |
| SDIO-контроллер не поднялся | `dmesg | grep -i mmc`; проверить `status = "okay"` у `/soc/mmc@fe088000` в DTB |
| Чип не BCM4335, а BCM4358 | положить `brcmfmac4358-sdio.bin` в `/lib/firmware/brcm/` (файл вытаскивается из стоковой прошивки Xiaomi, раздел `vendor`), затем `modprobe -r brcmfmac && modprobe brcmfmac` |

### 7.1. Переключение DTB без перепрошивки

Все DTB SC2 лежат в `/boot/dtb/amlogic/`. Чтобы попробовать другой:

```
sudo nano /boot/uEnv.txt
# FDT=/dtb/amlogic/meson-sc2-mibox-s2.dtb
# заменить, например, на:
# FDT=/dtb/amlogic/meson-sc2-ah212-generic.dtb
sudo reboot
```

Доступные варианты:

| DTB | Когда пробовать |
|---|---|
| `meson-sc2-mibox-s2.dtb` | основной (эталон S905X4 + Panfrost + HW-декодер + ИК) |
| `meson-sc2-ah212-generic.dtb` | upstream-эталон без правок, если что-то не заработало |
| `meson-sc2-s905x4-ah212.dtb` | официальный DTB ophub для S905X4 |
| `meson-sc2-x96maxplusultra.dtb` | реальная коробка на S905X4 с Wi-Fi rtl8822cs (для проверки HDMI/USB) |
| `meson-sc2-vontarx4-gbit.dtb` | вариант с Broadcom BCM4335 и гигабитом |

Для Devmfc-пути загрузки (когда читается `boot.config`) правится
`/boot/box-config/box-miboxs2.config` → строка `dtb_img=`.

---

## 8. Пульт

### 8.1. ИК-пульт (основной)

В образе настроено: драйвер `meson_ir` (совместимость `amlogic,meson-s4-ir`),
декодер NEC и таблица клавиш `rc-beelink_gs1` — всё грузится через
`/etc/modules-load.d/ir-remote.conf`; сервис `ir-nec.service` включает протокол
NEC, как только появится `/sys/class/rc/rc0`.

```
dmesg | grep -iE 'meson_ir|rc-core'
cat /sys/class/rc/rc0/protocols       # должно быть nec
sudo ir-keytable -c /dev/rc0         # нажимать кнопки, смотреть коды
```

Готовой таблицы именно для Xiaomi в этом ядре нет, поэтому часть кнопок может
не совпасть: коды снимаются один раз (`ir-keytable -c`) и прописываются через
`ir-keytable -s`; либо подключается другая готовая — в поставке 139 keymap-модулей
(`rc-x96max`, `rc-wetek-hub`, `rc-mecool-kii-pro`, `rc-tanix-tx5max` …).

### 8.2. Bluetooth-пульт

В образе стоит bluez 5.82 и включён сервис `bluetooth.service`; BT-функция
BCM4335 сидит на том же SDIO (класс 02) и подхватывается модулем `btsdio` сам.

```
systemctl enable --now bluetooth
bluetoothctl
# power on
# scan on
# devices
# pair <MAC пульта>
# trust <MAC пульта>
# connect <MAC пульта>
```

Пульт надо перевести в BT-режим (обычно удержание кнопки «дом» или «+»/«−»).
Оговорка: BT-функция чипа на этой плате может быть не выведена на SDIO — тогда
адаптера в `scan on` не появится, fallback — ИК-пульт.

---

## 9. Медиа-центр

### Kodi

```
sudo apt update
sudo apt install -y kodi kodi-bin kodi-data
```

Автозапуск в терминале (без GUI-сессии):

```
sudo tee /etc/systemd/system/kodi.service >/dev/null <<'EOF'
[Unit]
Description=Kodi standalone
After=network-online.target
[Service]
User=root
ExecStart=/usr/bin/kodi-standalone --standalone
Restart=on-failure
[Install]
WantedBy=multi-user.target
EOF
sudo systemctl enable --now kodi
```

**Kodi аппаратный декодер не использует** — он не умеет V4L2 stateless M2M,
видео идёт через CPU. 1080p нормально, 4K — тяжело.

### Аппаратный декодер (для ffmpeg / Jellyfin)

В ядре работает `meson-vdec` (V4L2 stateless/request: H.264, HEVC, VP9) — нода
декодера в DTB переведена на `amlogic,sm1-vdec`, и драйвер её подхватывает.

**Важно:** драйвер умеет только V4L2 stateless (request) API. Старый stateful
`v4l2m2m`, который есть в стоковом ffmpeg из Debian, его не покрывает —
декодеры `h264_v4l2m2m` и подобные с `meson-vdec` не работают.

```
dmesg | grep -iE 'meson-vdec|vdec'
ls /dev/video*
sudo apt install -y v4l-utils
v4l2-ctl -d /dev/video0 --all
```

Чтобы декодировать в железе, нужен ffmpeg с hwaccel `v4l2request` —
такая сборка (FFmpeg 8.1.1 + mpv 0.41.0) уже есть **в LXQt-сборке**,
в `/opt/mpv-hwaccel`. В серверной сборке её нет: сервер headless, и ставить
плеер там незачем.

```bash
# в LXQt-сборке:
/opt/mpv-hwaccel/bin/ffmpeg -hide_banner -hwaccels          # v4l2request
/opt/mpv-hwaccel/bin/ffmpeg -hwaccel v4l2request -i input.mp4 out.mkv
```

Jellyfin привозит собственный ffmpeg: там нужен именно hwaccel
`v4l2request` (проверьте `ffmpeg -hwaccels`), а не `v4l2m2m`.

### Jellyfin

Официальный репозиторий Jellyfin поддерживает **arm64 и Debian 13 «trixie»**,
поэтому ставится штатно — это легче Docker-варианта на 2 ГБ RAM:

```
curl -fsSL https://repo.jellyfin.org/install-debuntu.sh | sudo bash
sudo apt install -y jellyfin
sudo systemctl enable --now jellyfin
```

Веб-интерфейс: `http://<ip>:8096`. На 2 ГБ RAM Jellyfin и Kodi одновременно
лучше не запускать.

### IPTV

- Kodi → дополнения → «PVR IPTV Simple Client» → загрузить `playlist.m3u`;
- либо `tvheadend` (apt) для DVB/спутника и записи;
- для просто «поток по ссылке» хватит `mpv`/`ffplay` (`sudo apt install mpv`).

### GPU (3D)

Mali-G31 MP2 работает через **Panfrost** (встроен в ядро): GPU-нода в DTB
переведена на `amlogic,meson-g12a-mali` + `arm,mali-bifrost`. OpenGL ES 3.1 —
да, Vulkan у Panfrost — нет.

```
glxinfo -B | grep -E 'OpenGL renderer|Device'   # ожидается Mali-G31 / panfrost
dmesg | grep -i panfrost
```

### Сеть без Ethernet

В коробке Ethernet нет. Варианты: USB-Ethernet-адаптер (скорость упирается в
USB 2.0), либо Wi-Fi, либо раздача сети с роутера.

---

## 10. Если коробка не грузится с карты — прошивка напрямую в eMMC

Вариант для случая, когда внешняя загрузка не работает. Разблокировка уже выполнена
(раздел 4), поэтому:

```
# вытащить раздел boot из подготовленного образа
dd if=Armbian_...img of=boot.part bs=512 skip=8192 count=1046528
fastboot flash boot boot.part
fastboot flash bootloader u-boot-s905x4.bin
fastboot reboot
```

После этого коробка стартует Armbian с eMMC; rootfs ставится через `armbian-install`.

### Откат на стоковую прошивку

Прошивка Xiaomi для MDZ-28-AA через **Amlogic USB Burning Tool** (файл стоковой
прошивки берётся с 4pda/профильных ресурсов). Коробка входит в DNL-режим при
подключённом USB и питании без загрузки Android — это позволяет восстановить
устройство даже после неудачной прошивки.

---

## 11. Пересборка образа (всё в репозитории)

Сборка автоматизирована: репозиторий содержит всё, что определяет образ, а
GitHub Actions собирает оба варианта по кнопке «Run workflow» (а также по push
в `main` и по расписанию — понедельник 04:23 UTC).

| Файл/папка | Роль |
|---|---|
| `.github/workflows/build-images.yml` | workflow: сборка обеих сборок + публикация в Release + обновление `sha256sums.txt` |
| `tools/ci/build-image-ci.sh` | основной сценарий: базовый образ → rootfs → образ диска |
| `tools/ci/base-image.txt` | закреплённый базовый образ (URL + sha256) |
| `tools/ci/desktop-packages.txt` | манифест десктопных пакетов (499 шт., URL + sha256) |
| `tools/ci/hardware-packages.txt` | манифест пакетов ИК/BT для серверной сборки (URL + sha256) |
| `tools/ci/mbr.py` | таблица разделов MBR (размер rootfs задаёт скрипт) |
| `tools/hardware-setup.sh` | общие настройки железа: модули ИК, Bluetooth, helper ИК-кодов |
| `tools/desktop-setup.sh` | настройки графической сборки: LXQt, LightDM-автологин, Kodi |
| `tools/patch_dtb.py` | бинарный патчер DTB (правит ровно 4 свойства, остальное байт-в-байт) |
| `dtb/meson-sc2-mibox-s2.dtb.b64` | кастомный DTB в base64 (тот же, что в образе) |
| `kernel/` | ядро 6.18.67-s905x4-ophub: `vmlinuz`, `uInitrd`, `initrd.img`, `System.map`, `config`, модули |
| `boot/` | `boot.config`, `box-miboxs2.config`, `uEnv.txt`, строка модели в `model_database.conf` |

Локально (нужен root и `qemu-user-static` для arm64):

```bash
VARIANT=server WORKDIR=/tmp/mibox-build bash tools/ci/build-image-ci.sh
VARIANT=lxqt   WORKDIR=/tmp/mibox-build bash tools/ci/build-image-ci.sh
```

---

## 12. Ограничения (честно)

| Что | Состояние |
|---|---|
| Widevine / Netflix 4K | **нет** — нужен Android TV |
| Аппаратное декодирование видео | **есть** в ядре (`meson-vdec`, только stateless API); рабочий ffmpeg/mpv с `v4l2request` — в LXQt-сборке; Kodi — нет (программно) |
| 3D (Mali-G31) | Panfrost, OpenGL ES 3.1; Vulkan нет |
| RAM | 2 ГБ — Kodi/Jellyfin по отдельности, вместе — впритык |
| Ethernet | нет, только USB-адаптер или Wi-Fi |
| Wi-Fi | Broadcom BCM4335 по SDIO, firmware в комплекте; проверено только статически |
| Кнопка/индикатор | кнопки питания нет, `gpio-leds` в DTB нет |

---

## 13. Что проверено, а что нет

Проверено на собранном образе (разбор разделов, содержимого и метаданных):

- таблица разделов MBR совпадает с оригиналом ophub (сигнатура диска `0x88d27280`,
  part1 lba 8192 / 511 МиБ, part2 lba 1056768 / 3.0 ГиБ, gap 1 МиБ);
- `uEnv.txt` → `FDT=/dtb/amlogic/meson-sc2-mibox-s2.dtb`, `LINUX=/zImage`,
  `INITRD=/uInitrd`; в FAT лежат ядро 6.18.67, его `uInitrd`, `config`,
  `System.map` и кастомный DTB; файлы старого ядра удалены;
- `boot.config` → `box=miboxs2`, `release=6.18.67-s905x4-ophub`;
  `/boot/box-config/box-miboxs2.config` → `dtb_img=dtb/amlogic/meson-sc2-mibox-s2.dtb`;
- `/etc/ophub-release`: `MODEL_ID='602'`, `BOARD='s905x4-mibox-s2'`,
  `KERNEL_VERSION='6.18.67'`, `KERNEL_SIGNATURE='s905x4-ophub'`;
  в `/etc/model_database.conf` строка 602;
- DTB: изменены ровно 4 свойства относительно официального
  `meson-sc2-s905x4-ah212.dtb` (сверка всех 1347 свойств), ничего не потеряно;
- в rootfs: модули нового ядра на месте, `modules.dep` пересобран (`meson_ir`,
  `ir_nec_decoder`, `rc_beelink_gs1`, `rc_x96max`, `btsdio` загрузятся по имени),
  bluez 5.82 и ir-keytable установлены, `dpkg --audit` пуст;
- ext4 собран с тем же UUID и меткой, проходит `e2fsck` без ошибок.

**Не проверено** (нужен сам аппарат): загрузка ядра и картинка на HDMI, звук по HDMI,
подъём Wi-Fi с конкретным Broadcom-чипом, ИК- и BT-пульт, стабильность Panfrost,
`armbian-install` на eMMC.

---

## 14. Контрольная сумма

Файл образа: `Armbian_26.11.0_amlogic_s905x4-mibox-s2_trixie_6.18.67_server_2026.12.07.img.gz`

Сумма не зашита в текст гайда: после каждой сборки workflow сам обновляет файл
`sha256sums.txt` в корне репозитория (коммит от `github-actions[bot]`), а сами
образы лежат в релизах, где sha256 указан у каждого ассета.

```
sha256sum -c sha256sums.txt
```

Релизы с образами: https://github.com/sergej19882906/Xiaomi-TV-Box-S-2nd-Gen-jaws/releases
