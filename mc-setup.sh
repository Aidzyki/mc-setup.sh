#!/bin/bash

set -e
export DEBIAN_FRONTEND=noninteractive

MC_VERSION="1.20.1"
MC_DIR="/opt/minecraft"

echo "🚀 [1/7] Обновляем систему и ставим нужные пакеты..."
apt-get update
apt-get install -y curl wget jq screen ufw
apt-get install -y openjdk-21-jre-headless || apt-get install -y openjdk-17-jre-headless

echo "💾 [2/7] Создаем файл подкачки (SWAP) на 2 ГБ (спасаем 1 ГБ ОЗУ)..."
if [ ! -f /swapfile ]; then
    fallocate -l 2G /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=2048
    chmod 600 /swapfile
    mkswap /swapfile
    swapon /swapfile
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
    sysctl vm.swappiness=60
    echo 'vm.swappiness=60' >> /etc/sysctl.conf
    echo "✅ SWAP на 2 ГБ успешно подключен!"
else
    echo "✅ SWAP уже существует."
fi

echo "🛡 [3/7] Открываем порты в фаерволе..."
ufw allow 22/tcp     # SSH
ufw allow 25565/tcp  # Порт Майнкрафта
ufw allow 25565/udp
ufw allow 24454/udp  # Порт для модов на голосовой чат (Simple Voice Chat / PlasmoVoice)
ufw --force enable

echo "📦 [4/7] Скачиваем ядро Fabric ${MC_VERSION}..."
mkdir -p "$MC_DIR/mods"
cd "$MC_DIR"
curl -fsSL "https://meta.fabricmc.net/v2/versions/loader/${MC_VERSION}/0.16.10/1.0.1/server/jar" -o server.jar

echo "⚡ [5/7] Автоматически качаем моды на оптимизацию ОЗУ (FerriteCore, Lithium, ModernFix, Fabric-API)..."
for MOD in "ferrite-core" "lithium" "fabric-api" "modernfix"; do
    echo " -> Качаем ${MOD}..."
    MOD_URL=$(curl -s "https://api.modrinth.com/v2/project/${MOD}/version?loaders=%5B%22fabric%22%5D&game_versions=%5B%22${MC_VERSION}%22%5D" | jq -r '.[0].files[0].url')
    if [ "$MOD_URL" != "null" ] && [ -n "$MOD_URL" ]; then
        curl -fsSL "$MOD_URL" -o "$MC_DIR/mods/${MOD}.jar"
    fi
done

echo "⚙️ [6/7] Принимаем EULA и настраиваем сервер под 1 ГБ ОЗУ..."
echo "eula=true" > "$MC_DIR/eula.txt"

cat <<EOF > "$MC_DIR/server.properties"
motd=\u00A7aСервер для друзей! \u00A77[1.20.1]
online-mode=false
max-players=5
view-distance=6
simulation-distance=4
difficulty=normal
gamemode=survival
pvp=true
enable-command-block=true
spawn-protection=0
network-compression-threshold=256
EOF

echo "🔥 [7/7] Создаем автозапуск сервера..."
cat <<EOF > /etc/systemd/system/minecraft.service
[Unit]
Description=Minecraft Fabric Server
After=network.target

[Service]
User=root
WorkingDirectory=$MC_DIR
ExecStart=/usr/bin/screen -DmS mc /usr/bin/java -Xms512M -Xmx750M -XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200 -XX:+UnlockExperimentalVMOptions -XX:+DisableExplicitGC -jar server.jar nogui
ExecStop=/usr/bin/screen -p 0 -S mc -X eval 'stuff "save-all"\015'
ExecStop=/usr/bin/screen -p 0 -S mc -X eval 'stuff "stop"\015'
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable minecraft
systemctl start minecraft

echo "=================================================="
echo "✅ ГОТОВО! Сервер запущен и генерирует мир (подожди 1-2 минуты)!"
echo "🌍 IP для входа в игру: $(curl -s ifconfig.me):25565"
echo "🖥 Чтобы открыть консоль сервера и выдать себе админку, введи: screen -r mc"
echo "=================================================="
