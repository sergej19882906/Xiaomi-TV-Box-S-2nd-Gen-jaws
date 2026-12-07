#!/usr/bin/env bash
#
# Публикация образов в GitHub Release.
#
# Образы (913 МБ и 1,34 ГБ) не помещаются в git - лимит GitHub 100 МБ на файл,
# поэтому они выкладываются ассетами релиза.
#
# Требования:
#   - gh CLI (https://cli.github.com) с правами на репозиторий, ИЛИ
#     переменная окружения GITHUB_TOKEN с правом contents:write
#   - сами .img.gz в каталоге IMAGES_DIR (по умолчанию ./images или ../output)
#
# Использование:
#   bash ./publish-release.sh
#   TAG=2026.12.08 IMAGES_DIR=/path bash ./publish-release.sh
#
set -euo pipefail

REPO="${REPO:-sergej19882906/Xiaomi-TV-Box-S-2nd-Gen-jaws}"
TAG="${TAG:-2026.12.07}"
TITLE="${TITLE:-Armbian for Xiaomi Mi TV Box S 2nd Gen (jaws)}"
IMAGES_DIR="${IMAGES_DIR:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ -z "$IMAGES_DIR" ]; then
    for cand in ./images ../output ../../output .; do
        if ls "$cand"/*.img.gz >/dev/null 2>&1; then IMAGES_DIR="$cand"; break; fi
    done
fi
[ -n "$IMAGES_DIR" ] || { echo "Не найден каталог с образами. Укажите IMAGES_DIR=..."; exit 1; }

shopt -s nullglob
IMAGES=("$IMAGES_DIR"/*.img.gz)
[ "${#IMAGES[@]}" -gt 0 ] || { echo "В $IMAGES_DIR нет .img.gz"; exit 1; }

echo "== репозиторий: $REPO"
echo "== тег:        $TAG"
echo "== образы:"
for i in "${IMAGES[@]}"; do
    printf '   %s (%s байт)\n' "$(basename "$i")" "$(stat -c%s "$i")"
done

echo
echo "== проверка sha256 =="
if [ -f "$SCRIPT_DIR/sha256sums.txt" ]; then
    ( cd "$IMAGES_DIR" && sha256sum -c "$SCRIPT_DIR/sha256sums.txt" ) || {
        echo "WARNING: суммы не совпали, публикация продолжается"; }
else
    echo "sha256sums.txt не найден - проверка пропущена"
fi

NOTES_FILE="$(mktemp)"
trap 'rm -f "$NOTES_FILE"' EXIT
{
    echo "Образы Armbian для Xiaomi Mi TV Box S 2nd Gen (MiTV-AFKR0 / jaws, Amlogic S905X4)."
    echo
    echo "Ядро: 6.18.67-s905x4-ophub (ophub/kernel)."
    echo "DTB: meson-sc2-mibox-s2.dtb (правки Panfrost + meson-vdec + ИК-приёмник)."
    echo
    echo "Контрольные суммы:"
    echo
    sed 's/^/    /' "$SCRIPT_DIR/sha256sums.txt" 2>/dev/null || true
    echo
    echo "Инструкции: docs/Mi-Box-S-2nd-Gen-Armbian-LXQt.md и docs/Mi-Box-S-2nd-Gen-Armbian-server.md"
} > "$NOTES_FILE"

if command -v gh >/dev/null 2>&1; then
    echo
    echo "== публикация через gh CLI =="
    gh release create "$TAG" "${IMAGES[@]}" \
        --repo "$REPO" \
        --title "$TITLE" \
        --notes-file "$NOTES_FILE"
else
    echo
    echo "gh CLI не найден - публикация через REST API (нужен GITHUB_TOKEN)"
    [ -n "${GITHUB_TOKEN:-}" ] || { echo "Задайте GITHUB_TOKEN или установите gh CLI"; exit 1; }
    API="https://api.github.com/repos/$REPO"
    echo "== создание релиза $TAG =="
    python3 -c 'import json,sys; print(json.dumps({"tag_name":sys.argv[1],"name":sys.argv[2],"body":open(sys.argv[3]).read(),"draft":False,"prerelease":False}))' "$TAG" "$TITLE" "$NOTES_FILE" > /tmp/release_req.json
    curl -fsSL -X POST "$API/releases" \
        -H "Authorization: Bearer $GITHUB_TOKEN" \
        -H "Accept: application/vnd.github+json" \
        --data-binary @/tmp/release_req.json \
        -o /tmp/release.json
    UPLOAD_URL="$(python3 -c 'import json; print(json.load(open("/tmp/release.json"))["upload_url"])')"
    for img in "${IMAGES[@]}"; do
        echo "   загрузка $(basename "$img") ..."
        curl -fsSL -X POST "$UPLOAD_URL?name=$(python3 -c 'import urllib.parse,sys; print(urllib.parse.quote(sys.argv[1]))' "$(basename "$img")")" \
            -H "Authorization: Bearer $GITHUB_TOKEN" \
            -H "Content-Type: application/octet-stream" \
            --data-binary "@$img"
    done
fi

echo
echo "== готово =="
echo "https://github.com/$REPO/releases/tag/$TAG"
