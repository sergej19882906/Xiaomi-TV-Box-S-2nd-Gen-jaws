# Собранный DTB

`meson-sc2-mibox-s2.dtb.b64` — точные байты DTB, который лежит в обеих сборках
(`/boot/dtb/amlogic/meson-sc2-mibox-s2.dtb`).

Восстановление:

```bash
base64 -d meson-sc2-mibox-s2.dtb.b64 > meson-sc2-mibox-s2.dtb
sha256sum meson-sc2-mibox-s2.dtb
# ожидается: совпадать с файлом, собранным tools/patch_dtb.py
```

Файл можно пересобрать с нуля из официального DTB пакета ophub
(`linux-dtb-meson64_6.18.67-1-s905x4-ophub_arm64.deb`) — скрипт
`../tools/patch_dtb.py` детерминирован, результат побайтово совпадает.
