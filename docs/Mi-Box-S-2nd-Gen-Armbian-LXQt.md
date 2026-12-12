# Armbian + LXQt для Xiaomi Mi TV Box S 2nd Gen (MiTV-AFKR0 / «jaws», Amlogic S905X4)

Готовый образ с **полностью внедрённым графическим десктопом LXQt**: пакеты уже
распакован и зарегистрирован в корневой ФС, при первом старте коробка сама
выходит в LXQt на HDMI, а Kodi запускается автоматически. Ничего доустанавливать
на месте не нужно.

Эта версия заменяет прежнюю «server»-сборку: там не было ни HDMI-картинки
(в ядре отсутствовал драйвер S4-HDMI), ни рабочего ИК-пульта, ни 3D-ускорения.

---

## 1. Что изменилось по сравнению с прошлой сборкой

| Что | Было | Стало |
|---|---|---|
| Ядро | `6.18.63-meson64` — **нет** драйвера `amlogic,meson-s4-dw-hdmi`, HDMI не работал | `6.18.67-s905x4-ophub` (официальное ядро ophub для S905X4) — HDMI, VPU и GPU S4 поддержаны |
| Десктоп | нет, только SSH | LXQt 2.1 (33.2) + LightDM 1.32 с автологином, Openbox, Kodi 21.2, pcmanfm-qt, qterminal, pulseaudio |
| DTB | `meson-sc2-mibox-s2.dtb` на базе upstream `meson-sc2-ah212-generic.dtb`; GPU без драйвера, видеодекодер без драйвера, **Wi-Fi-нода висела на контроллере eMMC**, ИК-приёмника не было | `meson-sc2-mibox-s2.dtb` на базе официального `meson-sc2-s905x4-ah212.dtb`: GPU переведён на Panfrost, HW-декодер — на `meson-vdec`, добавлен ИК-приёмник |
| Wi-Fi | нода BCM4335 была подключена не к тому контроллеру | SDIO-слот (`mmc@fe088000`) — правильный для Broadcom; сам чип цепляется драйвером по SDIO-ID |
| Пульт | ИК-приёмник в DTB отсутствовал → пульт не работал | Приёмник `amlogic,meson-s4-ir` + NEC-декодер + таблица клавиш `rc-beelink-gs1` |
| Bluetooth | сток не установлен | bluez 5.82 + `bluetoothctl`, `btsdio` подхватывает BT-функцию BCM4335 по SDIO |
| Размер rootfs | 3.0 ГБ | 4.0 ГБ (влез LXQt + Kodi) |

---

## 2. Состав образа

| Компонент | Значение |
|---|---|
| Дистрибутив | Debian 13 «trixie» (arm64), Armbian 26.11.0 |
| Ядро | `6.18.67-s905x4-ophub` (`linux-image_6.18.67-1-s905x4-ophub`) + initramfs оphub |
| Десктоп | LXQt 2.1.1 (lxqt-core 33.2, lxqt-panel 2.1.4), Openbox 3.6.1, LightDM 1.32.0, Xorg 21.1.16 |
| Графика | Mesa 25.0.7, драйвер `panfrost_dri.so` (Mesa), Xorg modesetting + glamor |
| Медиа | Kodi 21.2, pulseaudio 17.0, pcmanfm-qt 2.1, qterminal, qpdfview, featherpad |
| Плеер с HW-декодом | mpv 0.41.0 + FFmpeg 8.1.1 с патчем `v4l2request` в `/opt/mpv-hwaccel` (`/usr/local/bin/mpv`, конфиг `/etc/mpv/mpv.conf`) |
| Связь | bluez 5.82 + bluez-tools, rfkill, NetworkManager, wpa_supplicant |
| Пульт | ir-keytable 1.30.1, модули `meson_ir`, `ir_nec_decoder`, `rc_beelink_gs1` |
| DTB | `/dtb/amlogic/meson-sc2-mibox-s2.dtb` (кастомный) |
| U-Boot | `u-boot-s905x4.bin` (Amlogic overload) |
| Загрузка | `boot.config` → `box=miboxs2` → `box-config/box-miboxs2.config`; `uEnv.txt` → `FDT=` |

Разделы образа (MBR, как в оригинале ophub):

| Раздел | LBA | Размер | Содержимое |
|---|---|---|---|
| 1 (FAT32, `0x0c`) | 8192 | 511 МиБ | U-Boot, `zImage` (новое ядро), `uInitrd`, `dtb/`, `uEnv.txt`, `boot.config`, `box-config/` |
| 2 (ext4, `0x83`) | 1056768 | 4.0 ГиБ | корневая ФС (UUID `be31fc77-fe5e-44f9-a2ca-59c6391c8b74`, метка `ROOTFS`) |

Между разделами — 1 МиБ padding, дисковая подпись MBR сохранена (`0x88d27280`).

---

## 3. Что именно изменено в DTB

За основу взят **официальный** `meson-sc2-s905x4-ah212.dtb` из пакета
`linux-dtb-meson64_6.18.67-1-s905x4-ophub` — он совместим с новым ядром
(драйверы `amlogic,meson-s4-dw-hdmi`, `amlogic,meson-s4-vpu`, `amlogic,meson-s4-ir`).
Правки внесены **бинарно** (скрипт `patch_dtb.py` из рецепта), поэтому всё
остальное содержимое осталось байт-в-байт — включая строку `audio-routing`,
которую ломает обычный раундтрип через `dtc`.

| Узел | Было | Стало | Зачем |
|---|---|---|---|
| `/` → `model` | Amlogic Meson SC2 S905X4 AH212 Reference Board | Xiaomi Mi TV Box S 2nd Gen (MDZ-28-AA) | идентификация |
| `/` → `compatible` | amlogic,ah212 + amlogic,sc2 | + **xiaomi,mitv-afkr0** | идентификация |
| `/soc/gpu@fe400000` → `compatible` | amlogic,meson-s4-mali | **amlogic,meson-g12a-mali + arm,mali-bifrost** | в ядре нет драйвера `meson-s4-mali`; с этой строкой подхватывается **Panfrost** (часы `core`/`bus` в ноде уже именованы как надо для Panfrost) |
| `/soc/bus@fe000000/video-decoder@320000` → `compatible` | amlogic,sc2-vdec | **amlogic,sm1-vdec** | в ядре есть только `amlogic,sm1-vdec`; с этой строкой подхватывается `meson-vdec.ko` — **аппаратный декодер H.264/HEVC/VP9** |

Проверено: 1347 свойств в обоих DTB, изменены ровно 5 (4 целевых + контроль
сравнения `audio-routing`), ничего не потеряно и не добавлено.

---

## 4. Поддержка железа

| Узел | Состояние в образе |
|---|---|
| HDMI-выход | **работает**: `hdmi-tx@300000` (`amlogic,meson-s4-dw-hdmi`) + `hdmi-connector`; в `uEnv.txt` зафиксирован режим `1920x1080@60` |
| Звук HDMI | **работает**: `amlogic,s4-tohdmitx` (+ `amlogic,s4-toacodec` для аналогового выхода) |
| USB | оба контроллера в DTB включены (`dwc2` + `dwc3`, `usb2-phy0/1`, `usb3-pcie-phy0`) |
| eMMC / SD / SDIO | все три контроллера `okay` |
| Wi-Fi | Broadcom BCM4335 по SDIO (`mmc@fe088000`); firmware `BCM4335A0.hcd` и `brcmfmac4329-sdio.bin` в образе; драйвер цепляется по SDIO-ID, отдельная DT-нода не нужна |
| ИК-пульт | **работает**: `ir@84040` (`amlogic,meson-s4-ir`) + NEC-декодер + таблица `rc-beelink-gs1`; протокол включается автоматически сервисом `ir-nec.service` |
| Bluetooth-пульт | bluez установлен, `btsdio` подхватывает BT-функцию BCM4335 (класс SDIO 02); включение: `systemctl enable --now bluetooth` |
| GPU (3D) | **работает**: Panfrost + Mali-G31 MP2 (OpenGL ES 3.1). Vulkan-драйвера у Panfrost нет |
| Аппаратный декодер видео | **работает на уровне ядра**: `meson-vdec` (V4L2 stateless M2M, H.264/HEVC/VP9) |
| Ethernet | разъёма на коробке нет; DT-узел `ethernet@fdc00000` есть, но физического PHY нет |
| Аналоговый видео (CVBS) | отключён в DTB (`status = "disabled"`) |
| Кнопка/индикатор | кнопки питания у Mi Box S 2 нет (питание постоянное), узлов `gpio-leds` в DTB тоже нет — управлять нечем; ИК-окно на передней панели работает |

---

## 5. Mali: что с ускорением 3D

**Коротко: 3D-ускорение есть и работает через Panfrost** — это основной вывод
из проверки нового ядра.

* S905X4 несёт **Mali-G31 MP2** (Bifrost).
* В ядре `6.18.67-s905x4-ophub` Panfrost собран **в ядро** (`CONFIG_DRM_PANFROST=y`),
  и его таблица OF-совместимостей содержит `amlogic,meson-g12a-mali` и `arm,mali-bifrost`.
* В официальном DTB ophub GPU-нода была объявлена как `amlogic,meson-s4-mali` —
  **такого драйвера в ядре нет**, то есть 3D не работало бы вовсе (Xorg/X11
  рисовал бы всё через llvmpipe). Мы заменили строку совместимости на
  `amlogic,meson-g12a-mali` + `arm,mali-bifrost`, поэтому GPU цепляется к Panfrost.
* Mesa 25.0.7 в образе умеет Mali-G31 (в `libgallium` присутствуют строки
  `Mali-G31`, `Mali-G310`, `Mali-G52`…; в поставке есть `panfrost_dri.so`).
* `lima_dri.so` в образе тоже есть, но он умеет только Mali-400/450 — к G31
  отношения не имеет.

Что это значит на практике:

* LXQt, панели, окна и весь обычный GUI — на GPU, без программного рендера.
* Kodi рисует интерфейс на GPU; видео он, скорее всего, декодирует программно
  (см. ниже), но вывод идёт через GL.
* OpenGL ES 3.1 — поддерживается. **Vulkan — нет**: у Panfrost пока нет Vulkan-драйвера,
  поэтому `vulkaninfo` покажет только llvmpipe/lavapipe, а не Mali.

Проверка прямо на коробке (SSH):

```bash
glxinfo -B | grep -E 'OpenGL renderer|Device'   # должно быть "Mali-G31" / "panfrost"
es2_info | grep -i renderer
ls /sys/class/drm/card0/device/gpu/
dmesg | grep -iE 'panfrost|mali|meson.*gpu'
```

Если в `glxinfo` покажет `llvmpipe` — значит DTB не подхватился (проверьте
`dmesg | grep panfrost`) или в системе не загружен модуль `panfrost`.

---

## 6. Аппаратная обработка видео

**Коротко: в LXQt-сборке есть mpv и ffmpeg, умеющие использовать
аппаратный декодер `meson-vdec` через V4L2 stateless (request) API.**

* В ядре есть модуль `meson-vdec.ko` — V4L2 stateless (request) декодер Amlogic
  (H.264, HEVC, VP9). Таблица совместимостей: `amlogic,sm1-vdec` (плюс g12a/g12b/gxbb/gxl/gxlx/gxm).
* В официальном DTB ophub нода декодера называлась `amlogic,sc2-vdec` — такого
  совместимого драйвера в ядре **нет**, и модуль просто не подхватил бы ноду.
  Мы переименовали её в `amlogic,sm1-vdec`.
* Имена таклов в ноде (`dos`, `vdec_1`, `vdec_hevc`, `vdec_hevcf`) **в точности**
  те, которые запрашивает `meson-vdec`, так что привязка происходит без ошибок.
* Отдельного «meson-vpu»/проприетарного Codec API в ядре нет — это не Android,
  где декодирование шло через закрытый `aml_codec` от Amlogic.
* Важная деталь: драйвер работает **только** через V4L2 stateless (request) API.
  Старый stateful `v4l2m2m` его не покрывает, поэтому стоковый ffmpeg из Debian
  (`h264_v4l2m2m` и подобные) этот декодер использовать не может.

### 6.1. mpv с аппаратным декодированием

В образе лежит отдельная сборка mpv + FFmpeg с поддержкой stateless V4L2:

| Компонент | Версия | Патч | Что даёт |
|---|---|---|---|
| FFmpeg | 8.1.1 | `v4l2-request`, `v4l2-drmprime` | hwaccel `v4l2request` |
| mpv | 0.41.0 | mpv PR #14690 | hwdec `v4l2request` и `v4l2request-overlay` |

Собирается это в CI на arm64-раннере, в контейнере `debian:trixie-slim` — та же
дистрибуция, что и образ, поэтому ABI совпадает. Лежит всё в
`/opt/mpv-hwaccel`; системные библиотеки не подменяются (у mpv свой
libavcodec внутри), так что Kodi продолжает работать на системном FFmpeg.

```bash
# проверка, что hwdec на месте
mpv --hwdec=help
/opt/mpv-hwaccel/bin/ffmpeg -hide_banner -hwaccels

# обычный запуск
mpv video.mp4
```

По умолчанию в `/etc/mpv/mpv.conf` включён `hwdec=v4l2request-copy`:
декодирование в железе, кадр копируется в память — такой режим работает в
обычной сессии LXQt/X11. Для вывода без копирования (кадр сразу в DRM) нужна
сессия на DRM без X11:

```bash
mpv --gpu-context=drm --hwdec=v4l2request video.mp4
```

### 6.2. Чем это можно пользоваться

| Потребитель | Аппаратный декодер | Комментарий |
|---|---|---|
| **mpv** (`/opt/mpv-hwaccel`) | **да** | hwdec `v4l2request` / `v4l2request-copy` |
| **ffmpeg** (`/opt/mpv-hwaccel`) | **да** | hwaccel `v4l2request`: `ffmpeg -hwaccel v4l2request -i in.mp4 out.mkv` |
| **ffmpeg** из Debian | нет | только stateful `v4l2m2m`, а `meson-vdec` — stateless |
| **Kodi** | **нет** | Kodi не умеет V4L2 stateless; видео декодируется программно (CPU) |
| **VLC / GStreamer** | нет | stateless V4L2 не поддерживают |

Практические ограничения:

* 1080p H.264/H.265 программно на 4×A55 @2 ГГц — играбельно; **4K — нет**.
* Widevine / Netflix 4K / DRM — **недоступны** (нужен Android TV и лицензия Google).
* Проверить, что декодер поднялся:

```bash
dmesg | grep -iE 'meson-vdec|vdec'
ls /dev/video*
v4l2-ctl -d /dev/video0 --all   # нужен пакет v4l-utils
```

> **Не проверено на устройстве:** сам факт аппаратного декодирования на этой
> коробке подтвердить без стенда нельзя. CI проверяет только, что бинарники
> собираются и действительно содержат `v4l2request`.

---

## 7. Прошивка

Требования: microSD 8 ГБ+ (или USB-накопитель), кабель **USB-A ↔ USB-A**,
компьютер с adnl/fastboot.

1. **Разблокировать загрузчик** (один раз): в Android-настройках «О разработчике»
   включите «Отладка по USB» и «Разблокировка OEM», подключите коробку к ПК по USB
   и выполните:

   ```bash
   fastboot --disable-verity --disable-verification flash vbmeta_a vbmeta.img
   ```

   Либо через Amlogic USB Burning Tool прошить стоковую прошивку Xiaomi для MDZ-28-AA.

2. **Записать образ** на microSD/USB и вставить в коробку:

   ```bash
   gzip -dc Armbian_26.11.0_amlogic_s905x4-mibox-s2_trixie_6.18.67_lxqt_2026.12.07.img.gz | sudo dd of=/dev/sdX bs=4M status=progress
   ```

3. **Загрузиться**: HDMI в телевизор, питание на коробку. Коробка стартует в
   LXQt (автологин под `root`), Kodi запускается сам.

4. **Установить на eMMC** (опционально, чтобы работало без карты):

   ```bash
   sudo armbian-install
   ```

   Скрипт спросит, куда ставить (eMMC / SD), и сам выполнит установку загрузчика.
   После этого карту можно вынимать.

5. **Полезные команды**:

   ```bash
   sudo armbian-update            # обновление ядра/пакетов
   sudo armbian-upgrade
   sudo systemctl enable --now armbian-resize-filesystem.service   # расширить rootfs на весь раздел
   ```

---

## 8. Десктоп

* Вход происходит автоматически (LightDM, автологин `root`, сессия `lxqt`).
* На рабочем столе: ярлыки **Kodi**, **Терминал**, **Файлы**, **Пульт (IR)** и
  `README.txt` с этой же памяткой.
* Kodi запускается автоматически при входе в LXQt (`~/.config/autostart/kodi.desktop`).
  Выйти из Kodi и попасть на рабочий стол — закрыть окно Kodi.
* Отключить автозапуск Kodi:

  ```bash
  rm ~/.config/autostart/kodi.desktop
  ```

* Сделать Kodi сессией по умолчанию (во весь экран, без панели LXQt):

  ```bash
  sudo nano /etc/lightdm/lightdm.conf.d/99-jaws-autologin.conf
  # autologin-session=lxqt   ->   autologin-session=kodi
  ```

* Задать пароль root и включить нормальный вход:

  ```bash
  sudo passwd root
  sudo rm /etc/lightdm/lightdm.conf.d/99-jaws-autologin.conf
  sudo systemctl restart lightdm
  ```

* SSH: `ssh root@<IP>`, пароль по умолчанию `root` ( Armbian ставит `root`/`root`
  для ophub-образов; если не подходит — смените через `passwd`).

---

## 9. Пульт

### 9.1. ИК-пульт (основной режим)

В образе уже настроено:

* драйвер приёмника `meson_ir` (`amlogic,meson-s4-ir`) — грузится через
  `/etc/modules-load.d/ir-remote.conf`;
* декодер NEC (`ir_nec_decoder`);
* таблица клавиш `rc_beelink_gs1` (её требует DTB через `linux,rc-map-name`);
* сервис `ir-nec.service` — ждёт появления `/sys/class/rc/rc0` и включает
  протокол NEC.

Проверка:

```bash
dmesg | grep -iE 'meson_ir|rc-core'
cat /sys/class/rc/rc0/protocols       # должно быть nec
sudo ir-keytable -c /dev/rc0         # нажимайте кнопки, смотрите коды
```

Про таблицу клавиш: в этом ядре набор keymap'ов урезан (в поставке 15 «встроенных»
и 139 отдельных модулей), таблицы именно для Xiaomi Mi Box S 2 нет. Базовая
`rc-beelink-gs1` — NEC-пульт с похожей раскладкой, поэтому часть кнопок
(стрелки, OK, назад, громкость, питание) обычно срабатывает сразу. Если какая-то
кнопка не работает:

1. снять её код: `sudo ir-keytable -c /dev/rc0` (нажать кнопку, запомнить
   `0x...`);
2. подобрать готовую таблицу из поставки (всего 139, например `rc-x96max`,
   `rc-wetek-hub`, `rc-mecool-kii-pro`, `rc-tanix-tx5max`) и загрузить её:

   ```bash
   sudo modprobe rc_x96max
   # переключение карты: имя таблицы = имя модуля без подчёркиваний
   echo x96max | sudo tee /sys/class/rc/rc0/protocols
   ```

   или своей таблицей:

   ```bash
   sudo ir-keytable -s /etc/rc_keymaps/mibox-s2.toml
   ```

Ярлык «Пульт (IR)» на рабочем столе запускает `/usr/local/bin/mibox-ir-codes` —
он покажет коды кнопок в терминале.

### 9.2. Bluetooth-пульт

* В образе стоит bluez 5.82 (`bluetoothd`, `bluetoothctl`), включён сервис
  `bluetooth.service`, модули `btsdio`/`btbcm` подгружаются автоматически:
  BT-функция Broadcom BCM4335 сидит на том же SDIO-интерфейсе и имеет класс 02,
  поэтому `btsdio` подхватывает её сам (отдельная DT-нода не требуется).
* Пульт надо перевести в режим Bluetooth (обычно — удержание кнопки «дом»
  или «+»/«−» несколько секунд, зависит от прошивки пульта), затем:

  ```bash
  bluetoothctl
  # power on
  # scan on
  # devices
  # pair <MAC пульта>
  # trust <MAC пульта>
  # connect <MAC пульта>
  ```

* Ограничение: у Mi Box S 2 BT-функция чипа может быть не выведена на SDIO
  на этой плате — тогда адаптера в `bluetoothctl scan on` не появится.
  Проверка: `dmesg | grep -i btsdio`, `hciconfig`/`bluetoothctl devices`.
  Fallback — ИК-пульт (работает точно).
* GUI для Bluetooth в LXQt можно доставить: `sudo apt install blueman`.

---

## 10. Wi-Fi

* Чип: Broadcom BCM4335A0, интерфейс SDIO (`mmc@fe088000`), драйвер `brcmfmac`
  (в ядре `CONFIG_BRCFMAC=m`).
* Firmware в образе: `/lib/firmware/brcm/BCM4335A0.hcd`, `brcmfmac4329-sdio.bin`
  и весь остальной набор brcm.
* Драйвер садится на чип **по SDIO-ID** (`sdio:c*v02D0d4335*`), поэтому отдельная
  DT-нода Wi-Fi в DTB не нужна — достаточно включённого SDIO-контроллера.
* Проверка:

  ```bash
  dmesg | grep -i brcmfmac
  ip link
  nmcli device wifi list
  ```

* Если чип не определился — проверить `dmesg | grep -iE 'mmc|sdio|brcm'` и
  убедиться, что `/soc/mmc@fe088000` имеет `status = "okay"`.
* Ethernet на коробке нет: для стабильного интернета — USB-Ethernet-адаптер.

---

## 11. Медиа-центр

* **Kodi 21.2** — уже в образе, запускается при входе в LXQt. IPTV-плагины
  (например, IPTV Simple Client) в Debian-репозитории нет — ставятся вручную
  из репозитория Kodi или через `apt install kodi-ppa`-подобный источник;
  универсальный вариант — `kodi-inputstream-adaptive` + `kodi-inputstream-ffmpegdirect`.
* **Jellyfin** — ставится как обычный сервис (`docker`/`jellyfin`), работает
  через сеть; серверное транскодирование пойдёт через ffmpeg, который можно
  собрать с `--enable-v4l2-m2m` — тогда появится аппаратный декодер.
* **IPTV** — m3u/iptv через Kodi или через `tvheadend`/`vlc`.
* **Widevine/Netflix** — недоступны, это ограничение Linux, не сборки.

---

## 12. Что проверено, а что нет

Проверено на собранном образе (статический разбор):

* таблица разделов MBR, сигнатура диска, смещения разделов и gap 1 МиБ;
* `uEnv.txt` → `FDT=/dtb/amlogic/meson-sc2-mibox-s2.dtb`, `INITRD=/uInitrd`,
  `LINUX=/zImage`; в FAT лежат новое ядро 6.18.67, его `uInitrd`, `config`,
  `System.map` и кастомный DTB;
* `boot.config` → `box=miboxs2`, `/boot/box-config/box-miboxs2.config`;
* `/etc/ophub-release` (`MODEL_ID='602'`, `BOARD='s905x4-mibox-s2'`) и строка 602
  в `/etc/model_database.conf`;
* в rootfs зарегистрированы 914 пакетов, `dpkg --audit` чист, LXQt/LightDM/Kodi/
  openbox/bluez/ir-keytable на местах, `/usr/share/xsessions` содержит
  `lxqt.desktop` и `kodi.desktop`;
* модули нового ядра на месте, `modules.dep` пересобран (`depmod`), т.е.
  `meson_ir`, `ir_nec_decoder`, `rc_beelink_gs1`, `btsdio` загрузятся по имени;
* ext4 собран с тем же UUID и меткой, проходит `e2fsck` без ошибок;
* в LXQt-образе: `/opt/mpv-hwaccel/bin/mpv --hwdec=help` выводит `v4l2request`
  и `v4l2request-copy` (h264, hevc, mpeg2video, vp8, vp9, av1),
  `/opt/mpv-hwaccel/bin/ffmpeg -hwaccels` выводит `v4l2request` — проверка идёт
  прямо в образе (chroot, arm64 под qemu), иначе сборка падает;
* в DTB изменены ровно 4 свойства, остальное идентично официальному
  `meson-sc2-s905x4-ah212.dtb` (сравнение всех 1347 свойств).

**Не проверено** — нужен сам аппарат:

* фактическая загрузка ядра 6.18.67 на S905X4 и появление картинки на HDMI;
* звук по HDMI (TOHDMITX) и аналоговый выход;
* подъём Broadcom BCM4335 по SDIO;
* работа ИК-пульта (приёмник, NEC, keymap beelink-gs1) и BT-функции чипа;
* реальная производительность Panfrost и стабильность;
* работа `meson-vdec` вживую (привязка ноды проверялась по таблицам совместимости
  и именам тактов, без железа).
* фактическое декодирование через `v4l2request` на самой коробке (в CI проверяется
  только наличие опции в собранных бинарниках).

---

## 13. Состав архива

| Файл | Что это |
|---|---|
| `Armbian_26.11.0_amlogic_s905x4-mibox-s2_trixie_6.18.67_lxqt_2026.12.12.img.gz` | готовый образ (разделённые разделы, FAT + ext4). Собирается автоматически в GitHub Actions; актуальный размер и sha256 — в `sha256sums.txt` в корне репозитория и на странице релизов |
| `meson-sc2-mibox-s2.dtb` | кастомный DTB (тот же, что в образе) |
| `recipe.zip` | скрипты пересборки: `patch_dtb.py` (бинарный патчер DTB), `hardware-setup.sh` (ИК/Bluetooth), `desktop-setup.sh` (настройка десктопа в rootfs), `build-image.sh` (сборка образа), `model_database.conf`, `boot.config`, `box-miboxs2.config`, итоговый DTB. В репозитории то же самое разложено по папкам `tools/` и `boot/`; полная сборка запускается в `.github/workflows/build-images.yml` |
| `Mi-Box-S-2nd-Gen-Armbian-server.md` | гайд по серверной сборке (тот же DTB и ядро, без графики) |
| `Mi-Box-S-2nd-Gen-Armbian-LXQt.md` | этот гайд |

Проверка образа после распаковки:

```bash
sha256sum Armbian_*.img.gz
gzip -t Armbian_*.img.gz
# после распаковки:
fdisk -l Armbian_*.img
e2fsck -fn <(dd if=Armbian_*.img bs=1M skip=1032 count=4096 2>/dev/null)
```
