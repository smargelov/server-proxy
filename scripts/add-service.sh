#!/bin/bash

# ============================================
# Скрипт для добавления нового сервиса в proxy
# ============================================

set -e

# Цвета
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}🎯 Мастер добавления нового сервиса в Nginx Proxy Manager${NC}"
echo "========================================================"
echo ""

# Запрашиваем информацию о сервисе
echo -e "${YELLOW}Введите информацию о новом сервисе:${NC}"
echo ""

# Имя сервиса
read -p "Имя сервиса (например: n8n, quorum): " SERVICE_NAME
if [ -z "$SERVICE_NAME" ]; then
    echo -e "${RED}❌ Имя сервиса обязательно!${NC}"
    exit 1
fi

# Домен
read -p "Домен (например: n8n.yourdomain.com): " DOMAIN
if [ -z "$DOMAIN" ]; then
    echo -e "${RED}❌ Домен обязателен!${NC}"
    exit 1
fi

# Имя контейнера
read -p "Имя Docker контейнера [$SERVICE_NAME]: " CONTAINER_NAME
CONTAINER_NAME=${CONTAINER_NAME:-$SERVICE_NAME}

# Порт
read -p "Внутренний порт сервиса (например: 5678): " PORT
if [ -z "$PORT" ]; then
    echo -e "${RED}❌ Порт обязателен!${NC}"
    exit 1
fi

# WebSocket
read -p "Требуется поддержка WebSocket? (y/n) [n]: " WEBSOCKET
WEBSOCKET=${WEBSOCKET:-n}

# Получаем базовые пути
if [ -f "$HOME/proxy/docker/.env" ]; then
    source $HOME/proxy/docker/.env 2>/dev/null || true
fi

# Путь к проекту
DEFAULT_PROJECT_PATH="${HOME}/code/$SERVICE_NAME"
read -p "Путь к проекту сервиса [$DEFAULT_PROJECT_PATH]: " PROJECT_PATH
PROJECT_PATH=${PROJECT_PATH:-$DEFAULT_PROJECT_PATH}

echo ""
echo -e "${BLUE}📋 Проверка введенных данных:${NC}"
echo "   Сервис: $SERVICE_NAME"
echo "   Домен: $DOMAIN"
echo "   Контейнер: $CONTAINER_NAME"
echo "   Порт: $PORT"
echo "   WebSocket: $WEBSOCKET"
echo "   Путь к проекту: $PROJECT_PATH"
echo ""

read -p "Все верно? (y/n): " CONFIRM
if [ "$CONFIRM" != "y" ]; then
    echo -e "${RED}Отменено${NC}"
    exit 0
fi

# Создаем пример docker-compose.yml
echo ""
echo -e "${BLUE}🐳 Создаем пример docker-compose.yml для сервиса...${NC}"

COMPOSE_FILE="$PROJECT_PATH/docker-compose.proxy.yml"
mkdir -p "$PROJECT_PATH"

cat > "$COMPOSE_FILE" << EOF
# Docker Compose конфигурация для работы с Nginx Proxy Manager
# Этот файл можно объединить с основным docker-compose.yml
# или использовать отдельно с флагом -f

version: '3.8'

services:
  $SERVICE_NAME:
    # Добавьте образ и другие настройки вашего сервиса
    # image: your-image:latest
    container_name: $CONTAINER_NAME
    restart: unless-stopped
    
    # ВАЖНО: Не используйте ports, только expose!
    expose:
      - "$PORT"
    
    # Подключение к общей сети proxy
    networks:
      - web
      # - internal  # Добавьте если нужна внутренняя сеть
    
    environment:
      # Добавьте переменные окружения
      - NODE_ENV=production
EOF

if [ "$WEBSOCKET" == "y" ]; then
    cat >> "$COMPOSE_FILE" << EOF
      # WebSocket настройки (если требуются для вашего приложения)
      - WEBSOCKET_ENABLED=true
EOF
fi

cat >> "$COMPOSE_FILE" << EOF
    
    # volumes:
    #   - ./data:/app/data

networks:
  web:
    # Внешняя сеть для proxy
    external: true
    name: web
  
  # internal:
  #   # Внутренняя сеть (если нужна)
  #   driver: bridge
EOF

echo -e "${GREEN}✅ Файл создан: $COMPOSE_FILE${NC}"

# Создаем инструкцию для NPM
INSTRUCTION_FILE="$PROJECT_PATH/NPM_SETUP.md"

cat > "$INSTRUCTION_FILE" << EOF
# Настройка $SERVICE_NAME в Nginx Proxy Manager

## 1. Запуск сервиса

\`\`\`bash
cd $PROJECT_PATH
docker-compose -f docker-compose.proxy.yml up -d
\`\`\`

## 2. Настройка в NPM

1. Откройте админ-панель NPM: http://your-server-ip:81
2. Перейдите в **Proxy Hosts** → **Add Proxy Host**
3. Заполните:

### Details Tab:
- **Domain Names**: \`$DOMAIN\`
- **Scheme**: http
- **Forward Hostname / IP**: \`$CONTAINER_NAME\`
- **Forward Port**: \`$PORT\`
- **Cache Assets**: ☐ (выключено для API)
- **Block Common Exploits**: ☑
- **Websocket Support**: $([ "$WEBSOCKET" == "y" ] && echo "☑" || echo "☐")

### SSL Tab:
- **SSL Certificate**: Request a new SSL Certificate
- **Force SSL**: ☑
- **HTTP/2 Support**: ☑
- **HSTS Enabled**: ☑
- **HSTS Subdomains**: ☐
- **Email Address**: your-email@domain.com
- **I Agree to the Let's Encrypt Terms of Service**: ☑

EOF

if [ "$WEBSOCKET" == "y" ]; then
    cat >> "$INSTRUCTION_FILE" << EOF
### Advanced Tab (для WebSocket):
\`\`\`nginx
# WebSocket поддержка
proxy_http_version 1.1;
proxy_set_header Upgrade \$http_upgrade;
proxy_set_header Connection "upgrade";
proxy_set_header Host \$host;
proxy_set_header X-Real-IP \$remote_addr;
proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
proxy_set_header X-Forwarded-Proto \$scheme;
proxy_read_timeout 86400;
\`\`\`

EOF
fi

cat >> "$INSTRUCTION_FILE" << EOF
## 3. Проверка

После настройки сервис должен быть доступен по адресу:
- https://$DOMAIN

## 4. Отладка

Если что-то не работает:

\`\`\`bash
# Проверить статус контейнера
docker ps | grep $CONTAINER_NAME

# Проверить логи сервиса
docker logs $CONTAINER_NAME

# Проверить сеть
docker network inspect web | grep $CONTAINER_NAME

# Проверить доступность изнутри
docker exec nginx-proxy-manager curl http://$CONTAINER_NAME:$PORT
\`\`\`
EOF

echo -e "${GREEN}✅ Инструкция создана: $INSTRUCTION_FILE${NC}"

# Показываем следующие шаги
echo ""
echo -e "${GREEN}===============================================${NC}"
echo -e "${GREEN}✅ Конфигурация создана успешно!${NC}"
echo -e "${GREEN}===============================================${NC}"
echo ""
echo -e "${BLUE}📋 Следующие шаги:${NC}"
echo ""
echo "1. Отредактируйте docker-compose файл:"
echo -e "   ${YELLOW}nano $COMPOSE_FILE${NC}"
echo ""
echo "2. Запустите сервис:"
echo -e "   ${YELLOW}cd $PROJECT_PATH${NC}"
echo -e "   ${YELLOW}docker-compose -f docker-compose.proxy.yml up -d${NC}"
echo ""
echo "3. Настройте в NPM согласно инструкции:"
echo -e "   ${YELLOW}cat $INSTRUCTION_FILE${NC}"
echo ""
echo "4. Проверьте работу:"
echo -e "   ${YELLOW}curl https://$DOMAIN${NC}"
echo ""

# Опционально: добавляем в /etc/hosts для локального тестирования
echo -e "${BLUE}💡 Подсказка:${NC}"
echo "   Для локального тестирования добавьте в /etc/hosts:"
echo "   $(hostname -I | awk '{print $1}')  $DOMAIN"
