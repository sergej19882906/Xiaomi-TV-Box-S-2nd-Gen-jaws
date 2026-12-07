#!/bin/bash
# Настройка десктопа LXQt прямо в распакованной корневой ФС образа.
# Запуск:  sudo bash desktop-setup.sh /путь/к/rootfs
#
# ВАЖНО: скрипт правит файлы внутри корневой ФС; применяйте ДО сборки образа.
set -e
R="${1:?укажите путь к корневой ФС}"
[ -d "$R/etc" ] || { echo "Это не корень ФС: $R"; exit 1; }

echo "== LightDM: автологин root -> LXQt =="
mkdir -p "$R/etc/lightdm/lightdm.conf.d"
cat > "$R/etc/lightdm/lightdm.conf.d/99-jaws-autologin.conf" <<'EOF'
# Mi Box S 2: автозапуск LXQt на ТВ без логина.
# Отключить автологин: удалить этот файл и включить lightdm-greeter.
[Seat:*]
autologin-user=root
autologin-user-timeout=0
autologin-session=lxqt
user-session=lxqt
greeter-hide-users=true
EOF
mkdir -p "$R/etc/systemd/system/multi-user.target.wants"
ln -sf /lib/systemd/system/lightdm.service "$R/etc/systemd/system/multi-user.target.wants/lightdm.service"
ln -sf /lib/systemd/system/bluetooth.service "$R/etc/systemd/system/multi-user.target.wants/bluetooth.service"

echo "== LXQt: WM по умолчанию openbox (иначе показывается диалог выбора WM) =="
mkdir -p "$R/root/.config/lxqt"
cat > "$R/root/.config/lxqt/session.conf" <<'EOF'
[General]
window_manager=openbox
leave_confirmation=false
EOF

echo "== Kodi в автозапуск LXQt =="
mkdir -p "$R/root/.config/autostart"
cat > "$R/root/.config/autostart/kodi.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Kodi
Comment=Медиа-центр Kodi
Exec=/usr/bin/kodi-standalone
Icon=kodi
Terminal=false
X-GNOME-Autostart-enabled=true
EOF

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

echo "== Ярлыки на рабочем столе =="
mkdir -p "$R/root/Desktop"
cat > "$R/root/Desktop/kodi.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Kodi
Comment=Медиа-центр
Exec=/usr/bin/kodi-standalone
Icon=kodi
Terminal=false
EOF
cat > "$R/root/Desktop/terminal.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Терминал
Comment=Командная строка
Exec=/usr/bin/qterminal
Icon=utilities-terminal
Terminal=false
EOF
cat > "$R/root/Desktop/files.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Файлы
Comment=Файловый менеджер
Exec=/usr/bin/pcmanfm-qt
Icon=system-file-manager
Terminal=false
EOF
cat > "$R/root/Desktop/ir-remote.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Пульт (IR)
Comment=Показать коды ИК-пульта
Exec=/usr/local/bin/mibox-ir-codes
Icon=input-keyboard
Terminal=true
EOF
chmod +x "$R/root/Desktop"/*.desktop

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

echo "== /etc/ophub-release: новое ядро =="
sed -i "s/^KERNEL_VERSION=.*/KERNEL_VERSION='6.18.67'/; s/^KERNEL_SIGNATURE=.*/KERNEL_SIGNATURE='s905x4-ophub'/" "$R/etc/ophub-release"

echo "Готово. Не забудьте пересобрать modules.dep: depmod -b <rootfs> 6.18.67-s905x4-ophub"
