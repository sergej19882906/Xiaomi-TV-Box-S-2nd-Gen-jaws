Mi Box S 2 (MDZ-28-AA / MiTV-AFKR0) - Armbian + LXQt, рецепт пересборки
=======================================================================

Состав архива:
  boot.config              - конфиг загрузчика ophub из образа (box=miboxs2,
                             release=6.18.67-s905x4-ophub)
  box-miboxs2.config       - описание коробки: путь к DTB, имя загрузчика
  model_database.conf      - таблица моделей ophub (добавлена строка 602)
  meson-sc2-mibox-s2.dtb   - итоговый кастомный DTB
  patch_dtb.py             - бинарный патчер DTB (меняет только нужные свойства)
  desktop-setup.sh         - настройка LXQt/LightDM/Kodi/ИК/BT внутри rootfs
  build-image.sh           - сборка ext4 + образа + упаковка


1. DTB
------
Базой взят официальный meson-sc2-s905x4-ah212.dtb из пакета
linux-dtb-meson64_6.18.67-1-s905x4-ophub_arm64.deb (совместим с ядром
6.18.67-s905x4-ophub: в нём есть драйверы amlogic,meson-s4-dw-hdmi,
amlogic,meson-s4-vpu, amlogic,meson-s4-ir).

Вносимые правки (4 свойства):

  /                                                  model
      "Amlogic Meson SC2 S905X4 AH212 Reference Board"
      -> "Xiaomi Mi TV Box S 2nd Gen (MDZ-28-AA)"

  /                                                  compatible
      "amlogic,ah212" + "amlogic,sc2"
      -> + "xiaomi,mitv-afkr0"

  /soc/gpu@fe400000                                  compatible
      "amlogic,meson-s4-mali"
      -> "amlogic,meson-g12a-mali" + "arm,mali-bifrost"
      (в ядре нет драйвера meson-s4-mali; с этой строкой GPU цепляется
       к Panfrost - встроенному в ядро драйверу Mali-G31)

  /soc/bus@fe000000/video-decoder@320000              compatible
      "amlogic,sc2-vdec"
      -> "amlogic,sm1-vdec"
      (в ядре есть только amlogic,sm1-vdec - это и есть HW-декодер
       meson-vdec, V4L2 stateless M2M, H.264/HEVC/VP9)

Применение:

  python3 patch_dtb.py meson-sc2-s905x4-ah212.dtb meson-sc2-mibox-s2.dtb \
      '/:model:Xiaomi Mi TV Box S 2nd Gen (MDZ-28-AA)' \
      '/:compatible:amlogic,ah212\0amlogic,sc2\0xiaomi,mitv-afkr0' \
      '/soc/gpu@fe400000:compatible:amlogic,meson-g12a-mali\0arm,mali-bifrost' \
      '/soc/bus@fe000000/video-decoder@320000:compatible:amlogic,sm1-vdec'

ВАЖНО: не пользуйтесь раундтрипом через dtc
(dtc -I dtb -O dts -> правка -> dtc -I dts -O dtb): он портит строковые
свойства, в частности превращает "audio-routing" (NUL+"10") в 0x08.
patch_dtb.py правит байты напрямую и оставляет всё остальное без изменений.


2. Ядро
-------
Взят официальный пакет ophub:
  linux-image_6.18.67-1-s905x4-ophub_arm64.deb      (ядро + модули + initramfs)
  linux-dtb-meson64_6.18.67-1-s905x4-ophub_arm64.deb (DTB-набор)
  linux-headers_6.18.67-1-s905x4-ophub_arm64.deb
  linux-libc-dev_6.18.67-1-s905x4-ophub_arm64.deb

Почему не 6.18.63-meson64 из старой сборки: в нём НЕТ драйвера
amlogic,meson-s4-dw-hdmi (в ядре есть только amlogic,meson-g12a-dw-hdmi),
поэтому HDMI на S905X4 не работал вовсе. В 6.18.67-s905x4-ophub этот драйвер
есть (3 вхождения), также есть amlogic,meson-s4-vpu и amlogic,meson-s4-ir.

После распаковки модулей обязательно пересоберите индексы:

  depmod -b <rootfs> 6.18.67-s905x4-ophub

(в пакете ophub нет записей об IR-модулях и keymap'ах в modules.dep)


3. Десктоп
----------
Всё ставится офлайн в корневую ФС (dpkg -i *.deb в arm64-chroot),
никаких установок "на месте" пользователю делать не нужно.

  LXQt 2.1 (lxqt-core 33.2, lxqt-session 2.1.1, lxqt-panel 2.1.4)
  lightdm 1.32 + gtk-greeter
  xserver-xorg-core 21.1.16, modesetting, evdev
  mesa 25.0.7 (libgl1-mesa-dri -> panfrost_dri.so)
  dbus-x11, xsettingsd, pulseaudio 17.0
  kodi 21.2, pcmanfm-qt, qterminal, qpdfview, featherpad
  openbox 3.6.1 (WM для LXQt)
  bluez 5.82 + bluez-tools, rfkill
  ir-keytable 1.30.1

  bash desktop-setup.sh <rootfs>


4. Сборка образа
----------------
  bash build-image.sh <rootfs> <boot.part> <head.bin> out.img.gz

  Размер rootfs задаётся переменной ROOT_SIZE_BLOCKS (блоки по 4096 байт):
  1048576 = 4 ГиБ (сборка с LXQt), 768000 = 3 ГиБ (серверная сборка).
  MBR в head.bin должен соответствовать выбранному размеру раздела 2.

  Разделы:
    part1 FAT32  lba 8192     535822336 Б  (U-Boot, zImage, uInitrd, dtb/)
    gap                       1048576 Б
    part2 ext4  lba 1056768  4294967296 Б  (rootfs, UUID be31fc77-...,
                                              метка ROOTFS)

  head.bin - первые 4 МиБ образа; в его MBR прописан раздел 2 размером
  4 ГиБ (lba 1056768, 8388608 секторов), сигнатура диска 0x88d27280
  сохранена от оригинала ophub.

  После сборки в boot-разделе должны лежать:
    zImage                       = vmlinuz-6.18.67-s905x4-ophub
    uInitrd                      = uInitrd-6.18.67-s905x4-ophub
    vmlinuz-6.18.67-s905x4-ophub
    uInitrd-6.18.67-s905x4-ophub
    config-6.18.67-s905x4-ophub
    System.map-6.18.67-s905x4-ophub
    dtb/amlogic/meson-sc2-mibox-s2.dtb
    uEnv.txt (FDT=dtb/amlogic/meson-sc2-mibox-s2.dtb)
    boot.config (box=miboxs2, release=6.18.67-s905x4-ophub)
    box-config/box-miboxs2.config

  Файлы старого ядра (vmlinuz-6.18.63-meson64 и т.п.) из boot-раздела
  удаляются.
