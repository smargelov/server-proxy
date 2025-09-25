#!/bin/bash

# ============================================
# Автоматический скрипт установки для CI/CD
# Запускается без интерактивного ввода
# ============================================

set -e

# Проверяем, что запущен в автоматическом режиме
if [ "$1" != "--auto" ]; then
    echo "⚠️  Для автоматической установки используйте: $0 --auto"
    echo "    Для интерактивной установки используйте: init-server.sh"
    exit 1
fi

echo "🤖 Запуск автоматической установки..."

# Цвета для вывода
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Получаем переменные
PROXY_DIR=${PROXY_DIR:-~/proxy}
SERVER_USER=${SERVER_USER:-$USER}
LETSENCRYPT_EMAIL=${LETSENCRYPT_EMAIL:-}

# Проверяем критичные переменные
if [ -z "$LETSENCRYPT_EMAIL" ]; then
    echo "⚠️  LETSENCRYPT_EMAIL не установлен. Используется значение по умолчанию."
    LETSENCRYPT_EMAIL="admin@example.com"
fi

# Создаем директории
echo "📁 Создание директорий..."
mkdir -p $PROXY_DIR/{docker,backups,scripts,configs}
mkdir -p $PROXY_DIR/docker/{data,letsencrypt,mysql,logs}

# Проверяем Docker
if ! command -v docker &> /dev/null; then
    echo "📦 Установка Docker..."
    curl -fsSL https://get.docker.com | sh
    sudo usermod -aG docker $USER
    
    # Запускаем Docker
    sudo systemctl start docker
    sudo systemctl enable docker
    echo "✅ Docker установлен"
else
    echo "✅ Docker уже установлен"
fi

# Проверяем docker-compose
if ! command -v docker-compose &> /dev/null; then
    echo "📦 Установка docker-compose..."
    COMPOSE_VERSION=$(curl -s https://api.github.com/repos/docker/compose/releases/latest | grep -Po '"tag_name": "\K.*?(?=")')
    sudo curl -L "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
    sudo chmod +x /usr/local/bin/docker-compose
    echo "✅ docker-compose установлен"
else
    echo "✅ docker-compose уже установлен"
fi

# Создаем Docker сеть
docker network create web 2>/dev/null || echo "Сеть 'web' уже существует"

# Копируем файлы
if [ -d "$PROXY_DIR/docker" ]; then
    # Создаем .env с автоматически сгенерированными паролями
    if [ ! -f "$PROXY_DIR/docker/.env" ]; then
        cp $PROXY_DIR/docker/.env.example $PROXY_DIR/docker/.env
        
        # Генерируем безопасные пароли
        DB_PASS=$(openssl rand -base64 32 | tr -d "=+/" | cut -c1-25)
        ROOT_PASS=$(openssl rand -base64 32 | tr -d "=+/" | cut -c1-25)
        
        # Заменяем пароли
        sed -i "s/changeme_npm_db_password_here/${DB_PASS}/g" $PROXY_DIR/docker/.env
        sed -i "s/changeme_mysql_root_password_here/${ROOT_PASS}/g" $PROXY_DIR/docker/.env
        
        # Добавляем SERVER_USER и LETSENCRYPT_EMAIL если нет
        grep -q "^SERVER_USER=" $PROXY_DIR/docker/.env || echo "SERVER_USER=$USER" >> $PROXY_DIR/docker/.env
        grep -q "^PROXY_DIR=" $PROXY_DIR/docker/.env || echo "PROXY_DIR=$PROXY_DIR" >> $PROXY_DIR/docker/.env
        grep -q "^LETSENCRYPT_EMAIL=" $PROXY_DIR/docker/.env || echo "LETSENCRYPT_EMAIL=$LETSENCRYPT_EMAIL" >> $PROXY_DIR/docker/.env
        
        echo "✅ Файл .env создан с автоматическими паролями"
        
        # Сохраняем пароли в защищенный файл
        echo "DB_PASSWORD=${DB_PASS}" > $PROXY_DIR/.credentials
        echo "MYSQL_ROOT_PASSWORD=${ROOT_PASS}" >> $PROXY_DIR/.credentials
        chmod 600 $PROXY_DIR/.credentials
        echo "📧 Пароли БД сохранены в: $PROXY_DIR/.credentials"
echo "🔒 Let's Encrypt Email: $LETSENCRYPT_EMAIL"
    fi
fi

# Настраиваем firewall (неинтерактивно)
if command -v ufw &> /dev/null; then
    echo "🔥 Настройка firewall..."
    sudo ufw --force enable
    sudo ufw allow 22/tcp
    sudo ufw allow 80/tcp
    sudo ufw allow 443/tcp
    sudo ufw allow 81/tcp
    echo "✅ Firewall настроен"
fi

# Создаем systemd сервис
echo "⚙️ Создание systemd сервиса..."
sudo tee /etc/systemd/system/nginx-proxy-manager.service > /dev/null <<EOF
[Unit]
Description=Nginx Proxy Manager
Requires=docker.service
After=docker.service network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
User=$USER
Group=docker
WorkingDirectory=$PROXY_DIR/docker
ExecStart=/usr/local/bin/docker-compose up -d
ExecStop=/usr/local/bin/docker-compose down
ExecReload=/usr/local/bin/docker-compose restart
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable nginx-proxy-manager

# Настраиваем cron для бэкапов
(crontab -l 2>/dev/null | grep -v "proxy/scripts/backup.sh"; echo "0 3 * * * $PROXY_DIR/scripts/backup.sh > /dev/null 2>&1") | crontab -

# Запускаем контейнеры
echo "🚀 Запуск контейнеров..."
cd $PROXY_DIR/docker

# Для автоматического режима используем sudo для docker если нужно
if groups | grep -q docker; then
    docker-compose up -d
else
    sudo docker-compose up -d
fi

# Ждем запуска
echo "⏳ Ожидание запуска сервисов (30 сек)..."
sleep 30

# Проверяем статус
if curl -s -o /dev/null -w "%{http_code}" http://localhost:81 | grep -q "200\|302"; then
    echo "✅ Nginx Proxy Manager успешно запущен!"
else
    echo "⚠️  NPM еще запускается, проверьте через минуту"
fi

echo ""
echo "========================================="
echo "✅ Автоматическая установка завершена!"
echo "========================================="
echo ""
echo "📌 Информация о доступе:"
echo "   URL: http://$(hostname -I | awk '{print $1}'):81"
echo "   Email: admin@example.com"
echo "   Password: changeme"
echo ""
echo "⚠️  ВАЖНО: Измените стандартные учетные данные!"
echo "📄 Пароли БД сохранены в: $PROXY_DIR/.credentials"
echo ""
