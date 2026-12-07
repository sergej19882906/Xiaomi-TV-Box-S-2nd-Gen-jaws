#!/bin/bash
# Настройки железа Mi Box S 2 (jaws), общие для ОБЕИХ сборок (server и lxqt):
#   - автозагрузка модулей ИК-приёмника и Bluetooth
#   - helper для показа ИК-кодов пульта
#   - автозапуск bluetooth.service
# Запуск:  sudo bash hardware-setup.sh /путь/к/rootfs
set -e
R="${1:?укажите путь к корневой ФС}"
[ -d "$R/etc" ] || { echo "Это не корень ФС: $R"; exit 1; }

echo "== Автозагрузка модулей ИК и Bluetooth =="
mkdir -p "$R/etc/modules-load.d"
cat > "$R/etc/modules-load.d/ir-remote.conf" <<'EOF'
# ИК-пульт Xiaomi Mi Box S 2:
#  meson_ir       - драйвер ИК-приёмника Amlogic S4 (amlogic,meson-s4-ir)
#  ir_nec_decoder - декодер NEC (пульт шлёт NEC)
#  rc_beelink_gs1 - таблица клавиш, на которую ссылается DTB (linux,rc-map-name)
#  rc_x96max      - запасная таблица NEC
meson_ir
ir_nec_decoder
rc_beelink_gs1
rc_x96max
EOF
cat > "$R/etc/modules-load.d/bluetooth.conf" <<'EOF'
# Bluetooth-пульт: BT-функция Broadcom BCM4335 (класс SDIO 02) подхватывается btsdio
btbcm
btsdio
EOF

echo "== Скрипт показа ИК-кодов =="
mkdir -p "$R/usr/local/bin"
cat > "$R/usr/local/bin/mibox-ir-codes" <<'EOF'
#!/bin/sh
# Показать ИК-коды пульта (нужен root).
echo "Ждём ИК-приёмник (/dev/rc0)..."
i=0
while [ $i -lt 30 ]; do
    [ -e /dev/rc0 ] && break
    i=$((i+1)); sleep 1
done
if [ ! -e /dev/rc0 ]; then
    echo "ИК-приёмник не появился. Проверьте: dmesg | grep -iE 'meson_ir|rc-core'"
    exit 1
fi
echo "Приёмник найден. Нажимайте кнопки пульта (Ctrl+C - выход)."
ir-keytable -c /dev/rc0
EOF
chmod +x "$R/usr/local/bin/mibox-ir-codes"

echo "== Автозапуск Bluetooth =="
mkdir -p "$R/etc/systemd/system/multi-user.target.wants"
ln -sf /lib/systemd/system/bluetooth.service "$R/etc/systemd/system/multi-user.target.wants/bluetooth.service"

echo "Готово: ИК-модули, Bluetooth-модули, helper ИК-кодов."
