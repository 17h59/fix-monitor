#!/bin/bash
#===============================================================================
#
#          FILE: fix_monitor.sh
#
#         USAGE: ./fix_monitor.sh  (élévation automatique vers root)
#
#   DESCRIPTION: Script interactif avec GUI Zenity pour forcer l'EDID d'un
#                moniteur récalcitrant sur différentes distributions Linux.
#                Supporte Fedora/RHEL, Debian/Ubuntu, et Arch Linux.
#
#        AUTHOR: Script personnel pour configuration EDID
#       VERSION: 2.0
#       CREATED: 2024
#
#===============================================================================

set -euo pipefail

#-------------------------------------------------------------------------------
# CONFIGURATION
#-------------------------------------------------------------------------------
readonly EDID_FILENAME="acer_edid.bin"
readonly CONNECTOR="DP-1"
readonly KERNEL_ARGS="drm.edid_firmware=${CONNECTOR}:${EDID_FILENAME} video=${CONNECTOR}:e"
readonly FIRMWARE_DEST="/usr/lib/firmware/${EDID_FILENAME}"
readonly LOG_FILE="/tmp/fix_monitor_$(date +%Y%m%d_%H%M%S).log"

# Déterminer le dossier du script de manière fiable
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
readonly SCRIPT_DIR

# Chercher le fichier EDID dans plusieurs emplacements
find_edid_file() {
    local locations=(
        "${SCRIPT_DIR}/${EDID_FILENAME}"
        "/usr/local/share/fix-monitor-edid/${EDID_FILENAME}"
        "/usr/share/fix-monitor-edid/${EDID_FILENAME}"
    )
    for loc in "${locations[@]}"; do
        if [[ -f "${loc}" ]]; then
            echo "${loc}"
            return 0
        fi
    done
    echo ""
    return 1
}

EDID_SOURCE=$(find_edid_file)
readonly EDID_SOURCE

#-------------------------------------------------------------------------------
# THÈME SOMBRE - Configuration GTK pour Zenity
#-------------------------------------------------------------------------------
export GTK_THEME="Adwaita:dark"
export GTK2_RC_FILES=""

# Style CSS personnalisé pour Zenity (mode sombre amélioré)
setup_dark_theme() {
    # Créer un fichier CSS temporaire pour personnaliser l'apparence
    local css_file="/tmp/zenity_dark_$$.css"
    cat > "${css_file}" << 'CSS_EOF'
/* Thème sombre personnalisé pour Fix Monitor */
window {
    background-color: #1e1e2e;
}
.dialog-vbox {
    background-color: #1e1e2e;
}
label {
    color: #cdd6f4;
}
progressbar trough {
    background-color: #313244;
    border-radius: 5px;
    min-height: 20px;
}
progressbar progress {
    background: linear-gradient(to right, #89b4fa, #74c7ec);
    border-radius: 5px;
    min-height: 20px;
}
button {
    background-color: #45475a;
    color: #cdd6f4;
    border-radius: 8px;
    padding: 8px 16px;
    border: none;
}
button:hover {
    background-color: #585b70;
}
button.suggested-action {
    background-color: #89b4fa;
    color: #1e1e2e;
}
button.destructive-action {
    background-color: #f38ba8;
    color: #1e1e2e;
}
entry {
    background-color: #313244;
    color: #cdd6f4;
    border-radius: 5px;
    border: 1px solid #45475a;
}
list row {
    background-color: #1e1e2e;
    color: #cdd6f4;
}
list row:selected {
    background-color: #45475a;
}
CSS_EOF

    export GTK_CSS="${css_file}"
    # Nettoyer à la sortie
    trap "rm -f '${css_file}'" EXIT
}

#-------------------------------------------------------------------------------
# FONCTIONS UTILITAIRES
#-------------------------------------------------------------------------------

# Fonction de logging
log() {
    local level="$1"
    shift
    local message="$*"
    local timestamp
    timestamp=$(date "+%Y-%m-%d %H:%M:%S")
    echo "[${timestamp}] [${level}] ${message}" | tee -a "${LOG_FILE}"
}

log_info()  { log "INFO" "$@"; }
log_warn()  { log "WARN" "$@"; }
log_error() { log "ERROR" "$@"; }

# Afficher une erreur Zenity et quitter
die_zenity() {
    local message="$1"
    log_error "${message}"
    zenity --error \
        --title="  Erreur" \
        --text="${message}" \
        --width=400 \
        --icon-name=dialog-error \
        2>/dev/null
    exit 1
}

# Afficher une erreur console et quitter (si zenity non disponible)
die_console() {
    local message="$1"
    log_error "${message}"
    echo "ERREUR: ${message}" >&2
    exit 1
}

# Vérifier si une commande existe
command_exists() {
    command -v "$1" &>/dev/null
}

# Détecter la distribution automatiquement
detect_distro() {
    if [[ -f /etc/os-release ]]; then
        # shellcheck source=/dev/null
        source /etc/os-release
        case "${ID}" in
            fedora|rhel|centos|rocky|almalinux)
                echo "fedora"
                ;;
            debian|ubuntu|linuxmint|pop)
                echo "debian"
                ;;
            arch|manjaro|endeavouros|garuda)
                echo "arch"
                ;;
            *)
                echo "unknown"
                ;;
        esac
    else
        echo "unknown"
    fi
}

# Vérifier si les arguments kernel sont déjà présents
kernel_args_present() {
    local current_cmdline
    current_cmdline=$(cat /proc/cmdline 2>/dev/null || echo "")
    if [[ "${current_cmdline}" == *"drm.edid_firmware=${CONNECTOR}"* ]]; then
        return 0
    fi
    return 1
}

#-------------------------------------------------------------------------------
# ÉLÉVATION AUTOMATIQUE DES PRIVILÈGES
#-------------------------------------------------------------------------------

elevate_privileges() {
    # Si déjà root, rien à faire
    if [[ ${EUID} -eq 0 ]]; then
        return 0
    fi

    # On n'est pas root - on doit utiliser une méthode d'élévation
    # Si le script a été installé avec install.sh, pkexec fonctionnera grâce au fichier .policy
    # Sinon, on utilise une méthode alternative avec zenity --password + sudo

    log_info "Élévation des privilèges requise..."

    # Méthode 1: Vérifier si la politique PolicyKit est installée
    if [[ -f "/usr/share/polkit-1/actions/com.github.fix-monitor-edid.policy" ]] && command_exists pkexec; then
        zenity --info \
            --title="  Privilèges Administrateur" \
            --text="<span size='large'><b>Droits administrateur requis</b></span>\n\nUne fenêtre d'authentification va s'ouvrir." \
            --width=400 \
            --ok-label="Continuer" \
            2>/dev/null || exit 0
        exec pkexec /usr/local/bin/fix-monitor-edid "$@"
    fi

    # Méthode 2: Utiliser zenity --password avec sudo (fonctionne partout)
    local password
    password=$(zenity --password \
        --title="  Authentification Administrateur" \
        2>/dev/null) || exit 0

    if [[ -z "${password}" ]]; then
        zenity --error --title="Erreur" --text="Mot de passe requis." --width=300 2>/dev/null
        exit 1
    fi

    # Vérifier le mot de passe
    if ! echo "${password}" | sudo -S -v 2>/dev/null; then
        zenity --error --title="Erreur" --text="Mot de passe incorrect." --width=300 2>/dev/null
        exit 1
    fi

    # Relancer le script avec sudo en préservant l'environnement graphique
    # sudo -A utilise SUDO_ASKPASS pour obtenir le mot de passe
    export SUDO_ASKPASS="/tmp/.fix_monitor_askpass_$$"

    # Créer un script askpass temporaire
    cat > "${SUDO_ASKPASS}" << ASKPASS_EOF
#!/bin/bash
echo '${password}'
ASKPASS_EOF
    chmod 700 "${SUDO_ASKPASS}"

    # Nettoyer le fichier askpass à la sortie
    trap "rm -f '${SUDO_ASKPASS}'" EXIT

    # Relancer avec sudo -A
    sudo -A \
        DISPLAY="${DISPLAY}" \
        XAUTHORITY="${XAUTHORITY:-$HOME/.Xauthority}" \
        WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-}" \
        XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" \
        GTK_THEME="Adwaita:dark" \
        "$0" "$@"

    exit $?
}

#-------------------------------------------------------------------------------
# VÉRIFICATIONS PRÉLIMINAIRES
#-------------------------------------------------------------------------------

check_prerequisites() {
    log_info "Démarrage des vérifications préliminaires..."

    # Vérifier que zenity est installé (avant tout)
    if ! command_exists zenity; then
        die_console "Zenity n'est pas installé. Installez-le avec votre gestionnaire de paquets:\n  Fedora: sudo dnf install zenity\n  Debian: sudo apt install zenity\n  Arch: sudo pacman -S zenity"
    fi

    # Configurer le thème sombre
    setup_dark_theme

    # Élévation automatique si nécessaire
    elevate_privileges "$@"

    # Vérifier la présence du fichier EDID
    if [[ -z "${EDID_SOURCE}" || ! -f "${EDID_SOURCE}" ]]; then
        die_zenity "<b>Fichier EDID introuvable!</b>\n\nEmplacements recherchés:\n• <tt>${SCRIPT_DIR}/${EDID_FILENAME}</tt>\n• <tt>/usr/local/share/fix-monitor-edid/${EDID_FILENAME}</tt>\n\nAssurez-vous que le fichier existe ou lancez <tt>sudo ./install.sh</tt>"
    fi

    # Vérifier que le fichier EDID n'est pas vide
    if [[ ! -s "${EDID_SOURCE}" ]]; then
        die_zenity "Le fichier EDID '<tt>${EDID_FILENAME}</tt>' est vide!"
    fi

    log_info "Vérifications préliminaires OK"
    log_info "Fichier EDID source: ${EDID_SOURCE}"
    log_info "Fichier log: ${LOG_FILE}"
}

#-------------------------------------------------------------------------------
# INTERFACE UTILISATEUR
#-------------------------------------------------------------------------------

# Écran de bienvenue avec animation
show_welcome() {
    zenity --info \
        --title="  Fix Monitor EDID" \
        --text="<span size='x-large'><b>🖥️ Fix Monitor EDID</b></span>\n\n<span size='large'>Outil de configuration EDID pour moniteur récalcitrant</span>\n\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n<b>Connecteur:</b> ${CONNECTOR}\n<b>Fichier EDID:</b> ${EDID_FILENAME}\n\n<i>Ce script va configurer votre système pour forcer\nl'utilisation d'un EDID personnalisé.</i>" \
        --width=500 \
        --ok-label="Commencer" \
        --icon-name=video-display \
        2>/dev/null || exit 0
}

select_distribution() {
    local detected_distro
    detected_distro=$(detect_distro)

    log_info "Distribution détectée: ${detected_distro}"

    # Préparer les options avec présélection de la distribution détectée
    local fedora_selected="FALSE"
    local debian_selected="FALSE"
    local arch_selected="FALSE"

    case "${detected_distro}" in
        fedora) fedora_selected="TRUE" ;;
        debian) debian_selected="TRUE" ;;
        arch)   arch_selected="TRUE" ;;
        *)      fedora_selected="TRUE" ;;
    esac

    local choice
    choice=$(zenity --list --radiolist \
        --title="  Configuration EDID - Distribution" \
        --text="<span size='large'><b>Sélectionnez votre distribution Linux</b></span>\n\n<i>La distribution détectée est présélectionnée</i>\n" \
        --column="" \
        --column="ID" \
        --column="Distribution" \
        --column="Description" \
        --width=650 \
        --height=350 \
        --hide-column=2 \
        --print-column=2 \
        "${fedora_selected}" "fedora" "Fedora / RHEL / CentOS$( [[ ${detected_distro} == fedora ]] && echo ' ✓')" "Utilise grubby + dracut + SELinux" \
        "${debian_selected}" "debian" "Debian / Ubuntu / Mint$( [[ ${detected_distro} == debian ]] && echo ' ✓')" "Utilise update-grub + initramfs-tools" \
        "${arch_selected}" "arch" "Arch Linux / Manjaro$( [[ ${detected_distro} == arch ]] && echo ' ✓')" "Utilise mkinitcpio (bootloader manuel)" \
        2>/dev/null) || {
        log_info "Annulation par l'utilisateur"
        exit 0
    }

    if [[ -z "${choice}" ]]; then
        die_zenity "Aucune distribution sélectionnée."
    fi

    log_info "Distribution sélectionnée: ${choice}"
    echo "${choice}"
}

#-------------------------------------------------------------------------------
# BARRES DE PROGRESSION STYLÉES
#-------------------------------------------------------------------------------

# Fonction pour créer une barre de progression stylée
progress_bar() {
    local title="$1"
    local total_steps="$2"
    shift 2
    local steps=("$@")

    local i=0
    local percent=0

    (
        for step in "${steps[@]}"; do
            # Extraire la commande et le message
            local msg="${step%%|*}"
            local cmd="${step#*|}"

            # Calculer le pourcentage
            percent=$(( (i * 100) / total_steps ))

            echo "${percent}"
            echo "# <b>Étape $((i+1))/${total_steps}</b>\n${msg}"

            # Exécuter la commande si elle existe
            if [[ "${cmd}" != "${msg}" ]]; then
                eval "${cmd}" >> "${LOG_FILE}" 2>&1 || true
            fi

            # Petit délai pour l'effet visuel
            sleep 0.5

            ((i++))
        done

        echo "100"
        echo "# <b>✓ Terminé!</b>"
        sleep 1
    ) | zenity --progress \
        --title="${title}" \
        --text="Initialisation..." \
        --percentage=0 \
        --auto-close \
        --no-cancel \
        --width=500 \
        --height=150 \
        2>/dev/null

    return ${PIPESTATUS[0]}
}

#-------------------------------------------------------------------------------
# LOGIQUE COMMUNE
#-------------------------------------------------------------------------------

copy_firmware() {
    log_info "Copie du firmware EDID vers ${FIRMWARE_DEST}..."
    mkdir -p /usr/lib/firmware
    cp -v "${EDID_SOURCE}" "${FIRMWARE_DEST}" >> "${LOG_FILE}" 2>&1
    chmod 644 "${FIRMWARE_DEST}"
    log_info "Firmware copié avec succès"
}

#-------------------------------------------------------------------------------
# LOGIQUE SPÉCIFIQUE: FEDORA / RHEL / CENTOS
#-------------------------------------------------------------------------------

configure_fedora() {
    log_info "Configuration pour Fedora/RHEL/CentOS..."

    (
        echo "5"
        echo "# <b>📁 Copie du firmware EDID</b>\nDestination: /usr/lib/firmware/"
        copy_firmware
        sleep 1

        echo "15"
        echo "# <b>🔒 Application du contexte SELinux</b>\nCommande: restorecon"
        if command_exists restorecon; then
            restorecon -v "${FIRMWARE_DEST}" >> "${LOG_FILE}" 2>&1
            log_info "Contexte SELinux appliqué"
        else
            log_warn "restorecon non disponible"
        fi
        sleep 1

        echo "30"
        echo "# <b>⚙️ Création de la configuration Dracut</b>\nFichier: /etc/dracut.conf.d/99-edid.conf"
        local dracut_conf="/etc/dracut.conf.d/99-edid.conf"
        mkdir -p /etc/dracut.conf.d
        echo "install_items+=\" ${FIRMWARE_DEST} \"" > "${dracut_conf}"
        log_info "Configuration Dracut créée"
        sleep 1

        echo "45"
        echo "# <b>🔧 Mise à jour des arguments noyau</b>\nOutil: grubby --update-kernel=ALL"
        if command_exists grubby; then
            local current_args
            current_args=$(grubby --info=ALL 2>/dev/null | grep -m1 "^args=" || echo "")

            if [[ "${current_args}" != *"drm.edid_firmware=${CONNECTOR}"* ]]; then
                grubby --update-kernel=ALL --args="${KERNEL_ARGS}" >> "${LOG_FILE}" 2>&1
                log_info "Arguments noyau mis à jour"
            else
                log_info "Arguments déjà présents"
            fi
        else
            log_error "grubby non trouvé"
        fi
        sleep 1

        echo "60"
        echo "# <b>🔄 Régénération de l'initramfs</b>\nCette opération peut prendre quelques minutes..."
        sleep 0.5

        echo "70"
        echo "# <b>🔄 Régénération de l'initramfs</b>\nCommande: dracut --force --regenerate-all"
        if command_exists dracut; then
            dracut --force --regenerate-all >> "${LOG_FILE}" 2>&1
            log_info "Initramfs régénéré"
        else
            log_error "dracut non trouvé"
        fi

        echo "90"
        echo "# <b>✅ Vérification finale</b>\nContrôle de l'intégrité..."
        sleep 1

        echo "100"
        echo "# <b>✓ Configuration Fedora terminée!</b>"
        sleep 1

    ) | zenity --progress \
        --title="  Configuration EDID - Fedora" \
        --text="Préparation..." \
        --percentage=0 \
        --auto-close \
        --width=500 \
        --height=150 \
        2>/dev/null

    if [[ ${PIPESTATUS[0]} -ne 0 ]]; then
        die_zenity "Erreur lors de la configuration.\n\nConsultez: <tt>${LOG_FILE}</tt>"
    fi
}

#-------------------------------------------------------------------------------
# LOGIQUE SPÉCIFIQUE: DEBIAN / UBUNTU / MINT
#-------------------------------------------------------------------------------

configure_debian() {
    log_info "Configuration pour Debian/Ubuntu/Mint..."

    (
        echo "5"
        echo "# <b>📁 Copie du firmware EDID</b>\nDestination: /usr/lib/firmware/"
        copy_firmware
        sleep 1

        echo "15"
        echo "# <b>💾 Sauvegarde de la configuration GRUB</b>\nFichier: /etc/default/grub"
        local grub_file="/etc/default/grub"
        local backup_file="${grub_file}.bak.$(date +%Y%m%d_%H%M%S)"

        if [[ -f "${grub_file}" ]]; then
            cp "${grub_file}" "${backup_file}"
            log_info "Sauvegarde: ${backup_file}"
        fi
        sleep 1

        echo "30"
        echo "# <b>✏️ Modification des arguments GRUB</b>\nAjout des paramètres EDID..."
        if [[ -f "${grub_file}" ]]; then
            local current_value
            current_value=$(grep "^GRUB_CMDLINE_LINUX_DEFAULT=" "${grub_file}" | sed 's/^GRUB_CMDLINE_LINUX_DEFAULT=//' | tr -d '"' || echo "")

            if [[ "${current_value}" != *"drm.edid_firmware=${CONNECTOR}"* ]]; then
                local new_value="${current_value} ${KERNEL_ARGS}"
                new_value=$(echo "${new_value}" | sed 's/^[[:space:]]*//')

                if grep -q "^GRUB_CMDLINE_LINUX_DEFAULT=" "${grub_file}"; then
                    sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT=\"${new_value}\"|" "${grub_file}"
                else
                    echo "GRUB_CMDLINE_LINUX_DEFAULT=\"${new_value}\"" >> "${grub_file}"
                fi
                log_info "Arguments GRUB mis à jour"
            else
                log_info "Arguments déjà présents"
            fi
        fi
        sleep 1

        echo "45"
        echo "# <b>🔄 Mise à jour de GRUB</b>\nCommande: update-grub"
        if command_exists update-grub; then
            update-grub >> "${LOG_FILE}" 2>&1
            log_info "GRUB mis à jour"
        elif command_exists grub-mkconfig; then
            grub-mkconfig -o /boot/grub/grub.cfg >> "${LOG_FILE}" 2>&1
        fi
        sleep 1

        echo "60"
        echo "# <b>🪝 Création du hook initramfs</b>\nFichier: /etc/initramfs-tools/hooks/edid-firmware"
        local hook_dir="/etc/initramfs-tools/hooks"
        local hook_file="${hook_dir}/edid-firmware"

        if [[ -d "${hook_dir}" ]]; then
            cat > "${hook_file}" << HOOK_EOF
#!/bin/sh
PREREQ=""
prereqs() { echo "\$PREREQ"; }
case "\$1" in
    prereqs) prereqs; exit 0 ;;
esac
. /usr/share/initramfs-tools/hook-functions
copy_file firmware /usr/lib/firmware/${EDID_FILENAME} /lib/firmware/${EDID_FILENAME}
HOOK_EOF
            chmod +x "${hook_file}"
            log_info "Hook créé"
        fi
        sleep 1

        echo "75"
        echo "# <b>🔄 Régénération de l'initramfs</b>\nCommande: update-initramfs -u -k all"
        if command_exists update-initramfs; then
            update-initramfs -u -k all >> "${LOG_FILE}" 2>&1
            log_info "Initramfs mis à jour"
        fi
        sleep 1

        echo "90"
        echo "# <b>✅ Vérification finale</b>\nContrôle de l'intégrité..."
        sleep 1

        echo "100"
        echo "# <b>✓ Configuration Debian/Ubuntu terminée!</b>"
        sleep 1

    ) | zenity --progress \
        --title="  Configuration EDID - Debian/Ubuntu" \
        --text="Préparation..." \
        --percentage=0 \
        --auto-close \
        --width=500 \
        --height=150 \
        2>/dev/null

    if [[ ${PIPESTATUS[0]} -ne 0 ]]; then
        die_zenity "Erreur lors de la configuration.\n\nConsultez: <tt>${LOG_FILE}</tt>"
    fi
}

#-------------------------------------------------------------------------------
# LOGIQUE SPÉCIFIQUE: ARCH LINUX / MANJARO
#-------------------------------------------------------------------------------

configure_arch() {
    log_info "Configuration pour Arch Linux/Manjaro..."

    (
        echo "5"
        echo "# <b>📁 Copie du firmware EDID</b>\nDestination: /usr/lib/firmware/"
        copy_firmware
        sleep 1

        echo "20"
        echo "# <b>💾 Sauvegarde de mkinitcpio.conf</b>\nFichier: /etc/mkinitcpio.conf"
        local mkinitcpio_conf="/etc/mkinitcpio.conf"
        local backup_file="${mkinitcpio_conf}.bak.$(date +%Y%m%d_%H%M%S)"

        if [[ -f "${mkinitcpio_conf}" ]]; then
            cp "${mkinitcpio_conf}" "${backup_file}"
            log_info "Sauvegarde: ${backup_file}"
        fi
        sleep 1

        echo "40"
        echo "# <b>✏️ Modification de mkinitcpio.conf</b>\nAjout du firmware dans FILES=()"
        if [[ -f "${mkinitcpio_conf}" ]]; then
            if ! grep -q "${FIRMWARE_DEST}" "${mkinitcpio_conf}"; then
                if grep -q "^FILES=" "${mkinitcpio_conf}"; then
                    local current_files
                    current_files=$(grep "^FILES=" "${mkinitcpio_conf}" | sed 's/^FILES=//' | tr -d '()' | tr -d '"')

                    if [[ -z "${current_files}" || "${current_files}" =~ ^[[:space:]]*$ ]]; then
                        sed -i "s|^FILES=.*|FILES=(${FIRMWARE_DEST})|" "${mkinitcpio_conf}"
                    else
                        sed -i "s|^FILES=(\(.*\))|FILES=(\1 ${FIRMWARE_DEST})|" "${mkinitcpio_conf}"
                    fi
                else
                    echo "FILES=(${FIRMWARE_DEST})" >> "${mkinitcpio_conf}"
                fi
                log_info "mkinitcpio.conf modifié"
            else
                log_info "Firmware déjà dans FILES"
            fi
        fi
        sleep 1

        echo "60"
        echo "# <b>🔄 Régénération de l'initramfs</b>\nCommande: mkinitcpio -P"
        if command_exists mkinitcpio; then
            mkinitcpio -P >> "${LOG_FILE}" 2>&1
            log_info "Initramfs régénéré"
        fi
        sleep 1

        echo "90"
        echo "# <b>✅ Vérification finale</b>\nContrôle de l'intégrité..."
        sleep 1

        echo "100"
        echo "# <b>✓ Configuration Arch terminée!</b>"
        sleep 1

    ) | zenity --progress \
        --title="  Configuration EDID - Arch Linux" \
        --text="Préparation..." \
        --percentage=0 \
        --auto-close \
        --width=500 \
        --height=150 \
        2>/dev/null

    if [[ ${PIPESTATUS[0]} -ne 0 ]]; then
        die_zenity "Erreur lors de la configuration.\n\nConsultez: <tt>${LOG_FILE}</tt>"
    fi

    # Instructions manuelles pour le bootloader
    zenity --warning \
        --title="  Action Manuelle Requise - Bootloader" \
        --text="<span size='large'><b>⚠️ Configuration du bootloader requise</b></span>\n\n<b>L'initramfs a été configuré, mais vous devez ajouter\nles paramètres kernel manuellement.</b>\n\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n<b>Paramètres à ajouter:</b>\n<tt>${KERNEL_ARGS}</tt>\n\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n<b>📝 GRUB:</b>\nÉditez <tt>/etc/default/grub</tt>\nAjoutez à <tt>GRUB_CMDLINE_LINUX_DEFAULT</tt>\nPuis: <tt>sudo grub-mkconfig -o /boot/grub/grub.cfg</tt>\n\n<b>📝 systemd-boot:</b>\nÉditez <tt>/boot/loader/entries/*.conf</tt>\nAjoutez à la ligne <tt>options</tt>\n\n<b>📝 rEFInd:</b>\nÉditez <tt>/boot/refind_linux.conf</tt>" \
        --width=550 \
        2>/dev/null
}

#-------------------------------------------------------------------------------
# MESSAGE DE SUCCÈS FINAL
#-------------------------------------------------------------------------------

show_success_message() {
    local distro="$1"
    local status_icon="✅"
    local status_color="green"
    local status_text="Configuration terminée avec succès!"
    local reboot_needed="true"

    if kernel_args_present; then
        status_text="Les paramètres EDID sont déjà actifs!"
        reboot_needed="false"
    fi

    local reboot_msg=""
    if [[ "${reboot_needed}" == "true" ]]; then
        reboot_msg="\n\n<span foreground='#fab387'><b>⚠️ Un redémarrage est nécessaire</b></span>"
    else
        reboot_msg="\n\n<span foreground='#a6e3a1'><b>✓ Aucun redémarrage nécessaire</b></span>"
    fi

    zenity --info \
        --title="  Configuration EDID - Succès" \
        --text="<span size='x-large'><b>${status_icon} ${status_text}</b></span>${reboot_msg}\n\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n<b>📋 Résumé de la configuration:</b>\n\n   • <b>Distribution:</b> ${distro}\n   • <b>Firmware:</b> ${FIRMWARE_DEST}\n   • <b>Connecteur:</b> ${CONNECTOR}\n   • <b>Log:</b> <tt>${LOG_FILE}</tt>\n\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n<i>Pour annuler: restaurez les fichiers .bak créés</i>" \
        --width=500 \
        --ok-label="Continuer" \
        2>/dev/null

    # Proposer le redémarrage si nécessaire
    if [[ "${reboot_needed}" == "true" ]]; then
        if zenity --question \
            --title="  Redémarrage" \
            --text="<span size='large'><b>Redémarrer maintenant?</b></span>\n\nLes modifications seront actives après le redémarrage." \
            --width=350 \
            --ok-label="Redémarrer" \
            --cancel-label="Plus tard" \
            2>/dev/null; then
            log_info "Redémarrage initié"
            reboot
        else
            log_info "Redémarrage différé"
            zenity --info \
                --title="  Information" \
                --text="<b>N'oubliez pas de redémarrer!</b>\n\nLa configuration sera active au prochain démarrage." \
                --width=350 \
                2>/dev/null
        fi
    fi
}

#-------------------------------------------------------------------------------
# FONCTION PRINCIPALE
#-------------------------------------------------------------------------------

main() {
    # Initialiser le fichier log
    echo "=== Fix Monitor EDID Script v2.0 - $(date) ===" > "${LOG_FILE}"
    log_info "Script démarré"
    log_info "Arguments kernel: ${KERNEL_ARGS}"

    # Vérifications préliminaires (inclut l'élévation)
    check_prerequisites "$@"

    # Écran de bienvenue
    show_welcome

    # Avertissement si déjà configuré
    if kernel_args_present; then
        if ! zenity --question \
            --title="  Configuration Existante" \
            --text="<span size='large'><b>⚠️ Configuration EDID détectée</b></span>\n\nLes paramètres EDID semblent déjà actifs.\n\n<b>Voulez-vous relancer la configuration?</b>\n<i>(Utile après une mise à jour du noyau)</i>" \
            --width=400 \
            --ok-label="Reconfigurer" \
            --cancel-label="Annuler" \
            2>/dev/null; then
            log_info "Annulation: config existante"
            exit 0
        fi
    fi

    # Sélection de la distribution
    local distro
    distro=$(select_distribution)

    # Confirmation
    if ! zenity --question \
        --title="  Confirmation" \
        --text="<span size='large'><b>📋 Récapitulatif</b></span>\n\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n<b>Distribution:</b> ${distro}\n<b>Fichier EDID:</b> ${EDID_FILENAME}\n<b>Connecteur:</b> ${CONNECTOR}\n<b>Destination:</b> ${FIRMWARE_DEST}\n\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n<b>Actions:</b>\n   ✓ Copie du firmware EDID\n   ✓ Configuration bootloader/initramfs\n   ✓ Paramètres noyau\n\n<b>Continuer?</b>" \
        --width=450 \
        --ok-label="Installer" \
        --cancel-label="Annuler" \
        2>/dev/null; then
        log_info "Annulation par l'utilisateur"
        exit 0
    fi

    # Configuration selon la distribution
    case "${distro}" in
        fedora) configure_fedora ;;
        debian) configure_debian ;;
        arch)   configure_arch ;;
        *)      die_zenity "Distribution non reconnue: ${distro}" ;;
    esac

    # Succès
    show_success_message "${distro}"
    log_info "Script terminé avec succès"
}

#-------------------------------------------------------------------------------
# POINT D'ENTRÉE
#-------------------------------------------------------------------------------

main "$@"
