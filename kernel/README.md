# Ядро `6.18.67-s905x4-ophub`

Каталог содержит собранное ядро для Xiaomi Mi TV Box S 2nd Gen (MiTV-AFKR0 /
`jaws`, Amlogic S905X4 / SC2), на котором собираются образы этого репозитория.

| Файл | Что это |
|---|---|
| `vmlinuz-6.18.67-s905x4-ophub` | ядро (ARM64 Image) |
| `uInitrd-6.18.67-s905x4-ophub` | initramfs с обёрткой U-Boot |
| `initrd.img-6.18.67-s905x4-ophub` | тот же initramfs без обёртки |
| `System.map-6.18.67-s905x4-ophub` | карта символов |
| `config-6.18.67-s905x4-ophub` | конфигурация сборки |
| `modules-6.18.67-s905x4-ophub.tar.gz` | дерево модулей /lib/modules/6.18.67-s905x4-ophub |

## Происхождение

Сборка ophub/armbian для серии `s905x4` (подпись ядра `s905x4-ophub`,
инструментарий Arm GNU Toolchain 15.3). Опубликована была в релизе
`ophub/kernel` тега `kernel_s905x4` как `deb-6.18.67.tar.gz` — 7 декабря 2026
года релиз был перезаписан более старыми сборками серии, и пакет с
`linux-image_6.18.67-1-s905x4-ophub_arm64.deb` стал недоступен. Поэтому ядро
приложено здесь, чтобы сборка была воспроизводимой и не зависела от того, что
происходит с чужими релизами.

## Почему именно эта версия

* В стоковом `6.18.63-meson64` нет драйвера `amlogic,meson-s4-dw-hdmi` — HDMI
  на S905X4 не работает вовсе. В этой сборке драйвер есть (3 вхождения в
  `vmlinuz`), как и `amlogic,meson-s4-vpu`, `amlogic,meson-s4-ir`.
* `CONFIG_DRM_PANFROST=y` — GPU Mali-G31 MP2 через Panfrost (OpenGL ES 3.1).
* `meson-vdec.ko` — аппаратный декодер (V4L2 stateless M2M, H.264/HEVC/VP9).

## Лицензия

Ядро Linux — GPL-2.0. Сборка ophub/armbian — GPL-2.0. Файлы взяты без
изменений из собранного образа этого проекта.
