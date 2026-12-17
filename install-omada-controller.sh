#!/bin/bash
#title           :install-omada-controller.sh
#description     :Installer for TP-Link Omada Software Controller
#supported       :Ubuntu LTS 20.04, 22.04, 24.04, 26.04
#author          :monsn0
#date            :2021-07-29
#updated         :2026-12-17

echo -e "\n~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~"
echo "TP-Link Omada Software Controller - Installer"
echo "https://github.com/monsn0/omada-installer"
echo -e "~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~\n"

if [ -e "/usr/bin/tpeap" ]; then
  echo -e "\e[1;31m[!] It appears the controller is already installed. Script only supports new installs. \e[0m\n"
  exit
fi

echo "[+] Verifying running as root"
if [ `id -u` -ne 0 ]; then
  echo -e "\e[1;31m[!] Script requires to be ran as root. Please rerun using sudo. \e[0m"
  exit
fi

echo "[+] Verifying supported CPU"
if ! lscpu | grep -iq avx; then
    echo -e "\e[1;31m[!] Your CPU does not support AVX. MongoDB 5.0+ requires an AVX supported CPU. \e[0m"
    exit
fi

echo "[+] Verifying supported OS"
# Supported Ubuntu releases. To add a new LTS, add one line to this map.
# Ubuntu version => MongoDB apt repo codename. MongoDB 8.0 has no "resolute"
# (26.04) repo, so 26.04 uses the noble (24.04) one.
declare -A MONGODB_REPO=(
    ["20.04"]=focal
    ["22.04"]=jammy
    ["24.04"]=noble
    ["26.04"]=noble
)

OS_ID=$(. /etc/os-release && echo "$ID")
OS_VERSION=$(. /etc/os-release && echo "$VERSION_ID")
echo "[~] Operating System: $(. /etc/os-release && echo "$PRETTY_NAME")"

OsVer=${MONGODB_REPO[$OS_VERSION]}
if [ "$OS_ID" != "ubuntu" ] || [ -z "$OsVer" ]; then
    SUPPORTED=$(printf '%s\n' "${!MONGODB_REPO[@]}" | sort | paste -sd, - | sed 's/,/, /g')
    echo -e "\e[1;31m[!] Script currently only supports Ubuntu LTS releases: $SUPPORTED! \e[0m"
    exit
fi

# MongoDB series to install. Defaults to 8.0, the newest series TP-Link lists as
# supported (Omada v5.15.20+ supports MongoDB 4.4 - 8.x). Override at your own
# risk, e.g.: sudo MONGODB_VERSION=9.0 bash install-omada-controller.sh
MongoVer=${MONGODB_VERSION:-8.0}
if ! [[ $MongoVer =~ ^[0-9]+\.[0-9]+$ ]]; then
    echo -e "\e[1;31m[!] Invalid MONGODB_VERSION '$MongoVer' (expected e.g. 8.0). \e[0m"
    exit
fi
if [ "$MongoVer" != "8.0" ]; then
    echo -e "\e[1;33m[!] MongoDB $MongoVer is not a TP-Link supported version (supported: 4.4 - 8.x). Use on a test system only! \e[0m"
    # Only 8.0 needs the codename workaround above; other series use the native repo.
    OsVer=$(. /etc/os-release && echo "$VERSION_CODENAME")
fi

echo "[+] Installing script prerequisites"
apt-get -qq update
apt-get -qq install gnupg curl &> /dev/null

echo "[+] Importing the MongoDB $MongoVer PGP key and creating the APT repository"
curl -fsSL https://www.mongodb.org/static/pgp/server-$MongoVer.asc | gpg --yes -o /usr/share/keyrings/mongodb-server-$MongoVer.gpg --dearmor
echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-$MongoVer.gpg ] https://repo.mongodb.org/apt/ubuntu $OsVer/mongodb-org/$MongoVer multiverse" > /etc/apt/sources.list.d/mongodb-org-$MongoVer.list
if ! apt-get -qq update || ! apt-cache policy mongodb-org | grep -q "Candidate: [0-9]"; then
    echo -e "\e[1;31m[!] MongoDB $MongoVer is not available for Ubuntu $OS_VERSION ($OsVer). \e[0m"
    rm -f /etc/apt/sources.list.d/mongodb-org-$MongoVer.list
    exit
fi

echo "[+] Downloading the latest Omada Software Controller package"
OmadaPackageUrl=$(curl -fsSL https://support.omadanetworks.com/us/product/omada-software-controller/?resourceType=download | grep -oPi '<a[^>]*href="\K[^"]*linux_x64_[0-9]*\.deb[^"]*' | head -n 1)
OmadaPackageBasename=$(basename $OmadaPackageUrl)
curl -sLo /tmp/$OmadaPackageBasename $OmadaPackageUrl

# Package dependencies
echo "[+] Installing MongoDB $MongoVer"
apt-get -qq install mongodb-org &> /dev/null
echo "[+] Installing OpenJDK 21 JRE (headless)"
apt-get -qq install openjdk-21-jre-headless &> /dev/null
echo "[+] Installing JSVC"
apt-get -qq install jsvc &> /dev/null

echo "[+] Installing Omada Software Controller $(echo $OmadaPackageBasename | tr "_" "\n" | sed -n '2p')"
dpkg -i /tmp/$OmadaPackageBasename &> /dev/null

hostIP=$(hostname -I | cut -f1 -d' ')
echo -e "\e[0;32m[~] Omada Software Controller has been successfully installed! :)\e[0m"
echo -e "\e[0;32m[~] Please visit https://${hostIP}:8043 to complete the inital setup wizard.\e[0m\n"
