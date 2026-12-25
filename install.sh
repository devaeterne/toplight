#!/bin/zsh
# Toplight'ı kaynaktan derler ve kurar.
#   ./install.sh               ~/Applications içine kurar veya günceller, sonra açar
#   ./install.sh --uninstall   uygulamayı Çöp Sepeti'ne taşır
# INSTALL_DIR ile hedef klasör, NO_LAUNCH=1 ile açmadan kurulum seçilir.
set -euo pipefail
cd "${0:A:h}"

name="Toplight.app"
dest="${INSTALL_DIR:-$HOME/Applications}"
app="$dest/$name"

fail() { print -u2 "Hata: $1"; exit 1; }

quit_app() {
    pkill -x Toplight || return 0
    for _ in {1..20}; do pgrep -x Toplight >/dev/null || return 0; sleep 0.1; done
    fail "Çalışan Toplight kapanmadı. Elle kapatıp yeniden dene."
}

trash() {
    [[ -d "$1" ]] || return 0
    mkdir -p "$HOME/.Trash"
    mv "$1" "$HOME/.Trash/Toplight $(date +%Y%m%d-%H%M%S)-$$.app"
}

case "${1:-}" in
    "") ;;
    --uninstall)
        [[ -d "$app" ]] || fail "$app bulunamadı."
        quit_app
        trash "$app"
        print "Kaldırıldı. Uygulama Çöp Sepeti'nde; ayarların duruyor."
        exit 0 ;;
    *) fail "Bilinmeyen seçenek: $1" ;;
esac

[[ "$(uname)" == Darwin ]] || fail "Yalnız macOS'ta çalışır."
major="$(sw_vers -productVersion | cut -d. -f1)"
(( major >= 15 )) || fail "macOS 15 veya üstü gerekli."
xcode-select -p >/dev/null 2>&1 || fail "Önce Apple geliştirici araçlarını kur: xcode-select --install"
swift_major="$(xcrun swift --version 2>/dev/null | sed -nE 's/.*Swift version ([0-9]+).*/\1/p' | head -1)"
(( ${swift_major:-0} >= 6 )) || fail "Swift 6 gerekli. Xcode veya Command Line Tools'u güncelle."

print "Derleniyor. İlk seferde birkaç dakika sürebilir."
./build.sh
codesign --verify --strict "dist/$name" || fail "Derlenen uygulamanın imzası doğrulanamadı."

# Eski sürüme ancak yenisi hazır olunca dokunulur.
mkdir -p "$dest"
quit_app
trash "$app"
ditto "dist/$name" "$app"
print "Kuruldu: $app"
[[ -n "${NO_LAUNCH:-}" ]] || open "$app"
