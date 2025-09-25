#!/bin/bash

# ============================================
# Скрипт первоначальной настройки сервера
# для Nginx Proxy Manager
# ============================================

set -e

echo "🚀 Инициализация Nginx Proxy Manager на сервере..."
echo "=================================================="

# Цвета для вывода
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Получаем имя пользователя из переменных окружения или .env
if [ -f "$HOME/proxy/docker/.env" ]; then
    source $HOME/proxy/docker/.env 2>/dev/null || true
fi

TARGET_USER=${SERVER_USER:-$USER}
PROXY_DIR=${PROXY_DIR:-~/proxy}

# Проверяем, что скрипт запущен от правильного пользователя
if [ "$USER" != "$TARGET_USER" ] && [ -n "$SERVER_USER" ]; then
    echo -e "${RED}❌ Этот скрипт должен запускаться от пользователя $TARGET_USER${NC}"
    echo -e "${YELLOW}   Текущий пользователь: $USER${NC}"
    echo -e "${YELLOW}   Если это ваш пользователь, установите SERVER_USER=$USER в .env${NC}"
    exit 1
fi

# Проверяем ОС
echo -e "${BLUE}📋 Информация о системе:${NC}"
echo "   OS: $(lsb_release -d 2>/dev/null | cut -f2 || cat /etc/os-release | grep PRETTY_NAME | cut -d'"' -f2)"
echo "   Kernel: $(uname -r)"
echo "   User: $USER"
echo "   Home: $HOME"
echo ""

# Создаем директории
echo -e "${BLUE}📁 Создание директорий...${NC}"
mkdir -p $PROXY_DIR/{docker,backups,scripts,configs}
mkdir -p $PROXY_DIR/docker/{data,letsencrypt,mysql,logs}
echo -e "${GREEN}   ✅ Директории созданы${NC}"

# ============================================
# Установка Docker
# ============================================
if ! command -v docker &> /dev/null; then
    echo -e "${YELLOW}⚠️  Docker не установлен. Начинаем установку...${NC}"
    
    # Удаляем старые версии если есть
    sudo apt-get remove -y docker docker-engine docker.io containerd runc 2>/dev/null || true
    
    # Обновляем пакеты
    sudo apt-get update
    sudo apt-get install -y \
        apt-transport-https \
        ca-certificates \
        curl \
        gnupg \
        lsb-release
    
    # Добавляем GPG ключ Docker
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
    
    # Добавляем репозиторий Docker
    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu \
      $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
    
    # Устанавливаем Docker
    sudo apt-get update
    sudo apt-get install -y docker-ce docker-ce-cli containerd.io
    
    # Добавляем пользователя в группу docker
    sudo usermod -aG docker $USER
    
    # Запускаем и включаем Docker
    sudo systemctl start docker
    sudo systemctl enable docker
    
    echo -e "${GREEN}✅ Docker установлен${NC}"
    echo -e "${YELLOW}⚠️  Необходимо перелогиниться для применения изменений групп${NC}"
else
    echo -e "${GREEN}✅ Docker уже установлен: $(docker --version)${NC}"
fi

# ============================================
# Установка Docker Compose
# ============================================
if ! command -v docker-compose &> /dev/null; then
    echo -e "${YELLOW}⚠️  docker-compose не установлен. Начинаем установку...${NC}"
    
    # Получаем последнюю версию
    COMPOSE_VERSION=$(curl -s https://api.github.com/repos/docker/compose/releases/latest | grep -Po '"tag_name": "\K.*?(?=")')
    
    # Скачиваем и устанавливаем
    sudo curl -L "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
    sudo chmod +x /usr/local/bin/docker-compose
    
    echo -e "${GREEN}✅ docker-compose установлен: $(docker-compose --version)${NC}"
else
    echo -e "${GREEN}✅ docker-compose уже установлен: $(docker-compose --version)${NC}"
fi

# ============================================
# Создание Docker сети
# ============================================
echo -e "${BLUE}🌐 Настройка Docker сети...${NC}"
if docker network ls | grep -q " web "; then
    echo -e "${GREEN}   ✅ Сеть 'web' уже существует${NC}"
else
    docker network create web
    echo -e "${GREEN}   ✅ Сеть 'web' создана${NC}"
fi

# ============================================
# Копирование файлов
# ============================================
echo -e "${BLUE}📋 Копирование конфигурационных файлов...${NC}"

# Проверяем наличие файлов для копирования
if [ -d "docker" ]; then
    cp -r docker/* $PROXY_DIR/docker/ 2>/dev/null || true
    echo -e "${GREEN}   ✅ Docker файлы скопированы${NC}"
fi

if [ -d "scripts" ]; then
    cp scripts/*.sh $PROXY_DIR/scripts/ 2>/dev/null || true
    chmod +x $PROXY_DIR/scripts/*.sh
    echo -e "${GREEN}   ✅ Скрипты скопированы и сделаны исполняемыми${NC}"
fi

if [ -d "configs" ]; then
    cp -r configs/* $PROXY_DIR/configs/ 2>/dev/null || true
    echo -e "${GREEN}   ✅ Конфигурации скопированы${NC}"
fi

# ============================================
# Создание .env файла
# ============================================
if [ ! -f $PROXY_DIR/docker/.env ]; then
    if [ -f $PROXY_DIR/docker/.env.example ]; then
        cp $PROXY_DIR/docker/.env.example $PROXY_DIR/docker/.env
        
        # Генерируем случайные пароли
        DB_PASS=$(openssl rand -base64 32 | tr -d "=+/" | cut -c1-25)
        ROOT_PASS=$(openssl rand -base64 32 | tr -d "=+/" | cut -c1-25)
        
        # Заменяем пароли в .env файле
        sed -i "s/changeme_npm_db_password_here/${DB_PASS}/g" $PROXY_DIR/docker/.env
        sed -i "s/changeme_mysql_root_password_here/${ROOT_PASS}/g" $PROXY_DIR/docker/.env
        
        echo -e "${YELLOW}⚠️  Создан файл .env с сгенерированными паролями${NC}"
        echo -e "${BLUE}   Файл: $PROXY_DIR/docker/.env${NC}"
        echo -e "${YELLOW}   Обязательно сохраните пароли в безопасном месте!${NC}"
    else
        echo -e "${RED}❌ Не найден файл .env.example${NC}"
    fi
else
    echo -e "${GREEN}✅ Файл .env уже существует${NC}"
fi

# ============================================
# Настройка firewall (ufw)
# ============================================
echo -e "${BLUE}🔥 Настройка firewall...${NC}"
if command -v ufw &> /dev/null; then
    # Проверяем статус ufw
    if sudo ufw status | grep -q "Status: active"; then
        echo -e "${GREEN}   ✅ Firewall уже активен${NC}"
    else
        # Настраиваем правила
        sudo ufw default deny incoming
        sudo ufw default allow outgoing
        sudo ufw allow ssh
        sudo ufw allow 80/tcp
        sudo ufw allow 443/tcp
        sudo ufw allow 81/tcp  # NPM admin panel
        
        # Активируем firewall
        echo "y" | sudo ufw enable
        echo -e "${GREEN}   ✅ Firewall настроен и активирован${NC}"
    fi
    
    # Показываем статус
    echo -e "${BLUE}   Статус firewall:${NC}"
    sudo ufw status numbered | head -n 15
else
    echo -e "${YELLOW}   ⚠️  ufw не установлен${NC}"
fi

# ============================================
# Создание systemd сервиса
# ============================================
echo -e "${BLUE}⚙️  Создание systemd сервиса...${NC}"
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
echo -e "${GREEN}   ✅ Systemd сервис создан и включен${NC}"

# ============================================
# Создание cron задачи для бэкапов
# ============================================
echo -e "${BLUE}⏰ Настройка автоматических бэкапов...${NC}"
(crontab -l 2>/dev/null | grep -v "proxy/scripts/backup.sh"; echo "0 3 * * * $PROXY_DIR/scripts/backup.sh > /dev/null 2>&1") | crontab -
echo -e "${GREEN}   ✅ Cron задача для ежедневных бэкапов создана (3:00 AM)${NC}"

# ============================================
# Проверка готовности
# ============================================
echo ""
echo -e "${GREEN}===============================================${NC}"
echo -e "${GREEN}✅ Инициализация завершена успешно!${NC}"
echo -e "${GREEN}===============================================${NC}"
echo ""
echo -e "${BLUE}📋 Следующие шаги:${NC}"
echo ""
echo "1. Проверьте и при необходимости отредактируйте конфигурацию:"
echo -e "   ${YELLOW}nano $PROXY_DIR/docker/.env${NC}"
echo ""
echo "2. Запустите Nginx Proxy Manager:"
echo -e "   ${YELLOW}cd $PROXY_DIR/docker && docker-compose up -d${NC}"
echo ""
echo "3. Дождитесь запуска (около 30 секунд) и откройте админ-панель:"
echo -e "   ${YELLOW}http://$(hostname -I | awk '{print $1}'):81${NC}"
echo ""
echo "4. Используйте стандартные учетные данные для первого входа:"
echo -e "   Email: ${YELLOW}admin@example.com${NC}"
echo -e "   Password: ${YELLOW}changeme${NC}"
echo ""
echo "5. После входа обязательно измените email и пароль!"
echo ""
echo -e "${BLUE}📌 Полезные команды:${NC}"
echo "   Просмотр логов:    docker-compose -f $PROXY_DIR/docker/docker-compose.yml logs -f"
echo "   Перезапуск:        docker-compose -f $PROXY_DIR/docker/docker-compose.yml restart"
echo "   Остановка:         docker-compose -f $PROXY_DIR/docker/docker-compose.yml down"
echo "   Создание бэкапа:   $PROXY_DIR/scripts/backup.sh"
echo ""

# Проверяем, нужно ли перелогиниться
if ! groups | grep -q docker; then
    echo -e "${YELLOW}⚠️  ВАЖНО: Необходимо перелогиниться для применения прав docker!${NC}"
    echo -e "${YELLOW}   Выполните: exit и затем подключитесь снова${NC}"
fi
