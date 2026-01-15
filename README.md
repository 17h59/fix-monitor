# Fix Monitor EDID

**Script personnel** pour réparer mon moniteur Acer qui fait de la merde avec l'EDID.

Ce repo existe uniquement pour que je puisse le cloner facilement sur chaque nouvelle installation Linux et avoir un écran fonctionnel en quelques clics.

## Le problème

Mon moniteur Acer refuse de transmettre correctement son EDID via DisplayPort, ce qui cause :
- Résolution incorrecte
- Fréquence de rafraîchissement limitée
- Parfois pas d'affichage du tout

## La solution

Forcer l'utilisation d'un fichier EDID personnalisé (`acer_edid.bin`) via les paramètres kernel :
```
drm.edid_firmware=DP-1:acer_edid.bin video=DP-1:e
```

## Installation

### Méthode 1 : Installation système (recommandée)

```bash
git clone https://github.com/TON_USERNAME/edid.git
cd edid
sudo ./install.sh
```

Ensuite tu peux :
- Chercher **"Fix Monitor"** dans ton menu d'applications
- Ou lancer `pkexec /usr/local/bin/fix-monitor-edid`

### Méthode 2 : Utilisation directe (sans installation)

```bash
git clone https://github.com/TON_USERNAME/edid.git
cd edid
./fix_monitor.sh
```

Le script demande automatiquement le mot de passe admin via une popup Zenity.

## Fonctionnalités

- Interface graphique sombre (thème Catppuccin)
- Détection automatique de la distribution
- Élévation de privilèges automatique (popup mot de passe)
- Barres de progression détaillées
- Logging complet dans `/tmp/fix_monitor_*.log`
- Sauvegardes automatiques des fichiers modifiés

## Distributions supportées

| Distribution | Bootloader | Initramfs | Auto |
|-------------|------------|-----------|------|
| Fedora / RHEL / CentOS | grubby | dracut | Oui |
| Debian / Ubuntu / Mint | GRUB | initramfs-tools | Oui |
| Arch / Manjaro | Manuel* | mkinitcpio | Partiel |

*Sur Arch, le script configure l'initramfs mais tu dois ajouter les paramètres kernel manuellement (trop de bootloaders différents : GRUB, systemd-boot, rEFInd...).

## Prérequis

- `zenity` (pour l'interface graphique)

```bash
# Fedora
sudo dnf install zenity

# Debian/Ubuntu
sudo apt install zenity

# Arch
sudo pacman -S zenity
```

## Contenu du repo

```
edid/
├── fix_monitor.sh                      # Script principal avec GUI
├── install.sh                          # Installateur système
├── com.github.fix-monitor-edid.policy  # Politique PolicyKit
├── acer_edid.bin                       # Fichier EDID de mon moniteur
└── README.md                           # Ce fichier
```

## Pour annuler

Le script crée des sauvegardes `.bak` de tous les fichiers modifiés. Pour revenir en arrière :

```bash
# Fedora
sudo rm /usr/lib/firmware/acer_edid.bin
sudo rm /etc/dracut.conf.d/99-edid.conf
sudo grubby --update-kernel=ALL --remove-args="drm.edid_firmware=DP-1:acer_edid.bin video=DP-1:e"
sudo dracut --force --regenerate-all

# Debian/Ubuntu
sudo rm /usr/lib/firmware/acer_edid.bin
sudo rm /etc/initramfs-tools/hooks/edid-firmware
sudo cp /etc/default/grub.bak.* /etc/default/grub  # Restaurer le backup
sudo update-grub
sudo update-initramfs -u -k all

# Arch
sudo rm /usr/lib/firmware/acer_edid.bin
sudo cp /etc/mkinitcpio.conf.bak.* /etc/mkinitcpio.conf  # Restaurer le backup
sudo mkinitcpio -P
# + retirer les paramètres kernel manuellement
```

## Désinstallation

```bash
sudo rm /usr/local/bin/fix-monitor-edid
sudo rm /usr/share/polkit-1/actions/com.github.fix-monitor-edid.policy
sudo rm /usr/share/applications/fix-monitor-edid.desktop
sudo rm -rf /usr/local/share/fix-monitor-edid
```

## Notes

- Le connecteur cible est `DP-1` (codé en dur dans le script)
- Si ton connecteur est différent (HDMI-1, DP-2, etc.), modifie la variable `CONNECTOR` dans le script
- Le fichier `acer_edid.bin` est spécifique à MON moniteur - il ne fonctionnera probablement pas avec le tien

## Comment obtenir ton propre EDID

Si tu as un problème similaire avec un autre moniteur :

```bash
# Lister les connecteurs
ls /sys/class/drm/

# Lire l'EDID actuel (si disponible)
cat /sys/class/drm/card0-DP-1/edid > mon_edid.bin

# Ou utiliser read-edid
sudo apt install read-edid  # ou équivalent
sudo get-edid > mon_edid.bin
```

---

*Script créé parce que j'en avais marre de refaire la manip à chaque réinstallation.*
