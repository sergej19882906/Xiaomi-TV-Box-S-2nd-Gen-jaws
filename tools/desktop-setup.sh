#!/bin/bash
# Настройка десктопа LXQt прямо в распакованной корневой ФС образа.
# Запуск:  sudo bash desktop-setup.sh /путь/к/rootfs
#
# ВАЖНО: скрипт правит файлы внутри корневой ФС; применяйте ДО сборки образа.
# Настройки железа (ИК/Bluetooth) вынесены в tools/hardware-setup.sh —
# они применяются к ОБЕИМ сборкам, а не только к LXQt.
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

echo "Готово: LXQt, LightDM-автологин, Kodi, ярлыки."
