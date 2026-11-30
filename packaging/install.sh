#!/usr/bin/env bash
# Instalira plugin Unified Music. Pokrece se kao root iz raspakovanog paketa:
#   sudo bash install.sh
# Plugin ide tamo gde ga stavlja i Lyrion (cache/InstalledPlugins) i upisuje se u Lyrion sa svojim
# repozitorijumom, pa ga Lyrion posle azurira sam, kao bilo koji drugi plugin; ova skripta je potrebna
# samo za prvu instalaciju. Lyrion stoji dok se menjaju plugin i podesavanja (reprodukcija se prekida).
set -euo pipefail

STAGE="$(cd "$(dirname "$0")" && pwd)"
PLUGINS=/var/lib/squeezeboxserver/cache/InstalledPlugins/Plugins
MATERIAL="$PLUGINS/MaterialSkin"
UNIFIED="$PLUGINS/UnifiedMusic"
# rucne instalacije do 1.2.6 (Lyrion ih ne azurira)
OLD_UNIFIED="/usr/share/squeezeboxserver/Plugins/UnifiedMusic /var/lib/squeezeboxserver/Plugins/UnifiedMusic"
EXT_PREFS=/var/lib/squeezeboxserver/prefs/plugin/extensions.prefs
REPO_URL=https://nas963.github.io/lyrion-unified-music/repo.xml
OLD_BACKUP_POINTER=/var/lib/squeezeboxserver/backup-f1-latest

[ "$(id -u)" -eq 0 ] || { echo "Run as root: sudo bash install.sh"; exit 1; }
command -v systemctl >/dev/null || { echo "The package is for Debian/Ubuntu with systemd."; exit 1; }
systemctl cat lyrionmusicserver >/dev/null 2>&1 || { echo "The lyrionmusicserver service was not found."; exit 1; }
[ -f "$STAGE/UnifiedMusic/install.xml" ] || { echo "No plugin in $STAGE"; exit 1; }
[ -d "$MATERIAL" ] || { echo "First install Material Skin from the Lyrion settings."; exit 1; }
command -v python3 >/dev/null || { echo "python3 is required."; exit 1; }

RESTORE=""
if grep -q '<version>900\.' "$MATERIAL/install.xml"; then
    RESTORE="$(cat "$OLD_BACKUP_POINTER" 2>/dev/null || true)"
    [ -f "$RESTORE" ] || { echo "An old modified Material was found, but there is no backup to restore."; exit 1; }
fi

trap 'echo "ERROR: the installation did not finish. To undo: curl -fsSL https://github.com/nas963/lyrion-unified-music/releases/latest/download/get.sh | sudo bash -s uninstall"; systemctl start lyrionmusicserver || true' ERR
systemctl stop lyrionmusicserver
if [ -n "$RESTORE" ]; then
    rm -rf "$MATERIAL"
    tar xzf "$RESTORE" -C "$PLUGINS"
    chown -R squeezeboxserver:nogroup "$MATERIAL"
    echo "Restored the original Material Skin from $RESTORE"
fi
for old in $OLD_UNIFIED; do rm -rf "$old"; done
rm -rf "$UNIFIED"
cp -r "$STAGE/UnifiedMusic" "$UNIFIED"
chown -R squeezeboxserver:nogroup "$UNIFIED"
find "$UNIFIED" -type d -exec chmod 755 {} +
find "$UNIFIED" -type f -exec chmod 644 {} +
install -d -o squeezeboxserver -g nogroup -m 755 "$(dirname "$EXT_PREFS")"
python3 "$STAGE/lms-repo.py" add "$EXT_PREFS" UnifiedMusic "$REPO_URL"
chown squeezeboxserver:nogroup "$EXT_PREFS"
echo "The plugin is in $UNIFIED; Lyrion updates it (repository $REPO_URL)."
systemctl start lyrionmusicserver
systemctl is-active lyrionmusicserver
echo "INSTALLED"
