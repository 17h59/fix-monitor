#!/bin/bash
#===============================================================================
# Installateur pour Fix Monitor EDID
# Lance ce script UNE FOIS avec sudo pour installer l'outil système
#===============================================================================

set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Couleurs
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${GREEN}╔════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║     Fix Monitor EDID - Installation        ║${NC}"
echo -e "${GREEN}╚════════════════════════════════════════════╝${NC}"
echo

# Vérifier root
if [[ ${EUID} -ne 0 ]]; then
    echo -e "${RED}Erreur: Ce script doit être lancé avec sudo${NC}"
    echo "Usage: sudo ./install.sh"
    exit 1
fi

echo -e "${YELLOW}[1/4]${NC} Installation du script principal..."
cp "${SCRIPT_DIR}/fix_monitor.sh" /usr/local/bin/fix-monitor-edid
chmod 755 /usr/local/bin/fix-monitor-edid
echo "       → /usr/local/bin/fix-monitor-edid"

echo -e "${YELLOW}[2/4]${NC} Installation de la politique PolicyKit..."
cp "${SCRIPT_DIR}/com.github.fix-monitor-edid.policy" /usr/share/polkit-1/actions/
echo "       → /usr/share/polkit-1/actions/com.github.fix-monitor-edid.policy"

echo -e "${YELLOW}[3/4]${NC} Copie du fichier EDID..."
cp "${SCRIPT_DIR}/acer_edid.bin" /usr/local/share/fix-monitor-edid/ 2>/dev/null || {
    mkdir -p /usr/local/share/fix-monitor-edid
    cp "${SCRIPT_DIR}/acer_edid.bin" /usr/local/share/fix-monitor-edid/
}
echo "       → /usr/local/share/fix-monitor-edid/acer_edid.bin"

echo -e "${YELLOW}[4/4]${NC} Création du raccourci bureau..."
cat > /usr/share/applications/fix-monitor-edid.desktop << 'EOF'
[Desktop Entry]
Name=Fix Monitor EDID
Name[fr]=Réparer EDID Moniteur
Comment=Configure EDID override for problematic monitors
Comment[fr]=Configure le forçage EDID pour moniteurs récalcitrants
Exec=pkexec /usr/local/bin/fix-monitor-edid
Icon=video-display
Terminal=false
Type=Application
Categories=System;Settings;HardwareSettings;
Keywords=monitor;display;edid;screen;
EOF
echo "       → /usr/share/applications/fix-monitor-edid.desktop"

echo
echo -e "${GREEN}✓ Installation terminée!${NC}"
echo
echo "Tu peux maintenant:"
echo "  • Chercher 'Fix Monitor' dans ton menu d'applications"
echo "  • Ou lancer: pkexec /usr/local/bin/fix-monitor-edid"
echo
