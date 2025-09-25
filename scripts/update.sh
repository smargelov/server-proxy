#!/bin/bash

# ============================================
# Скрипт обновления Nginx Proxy Manager
# ============================================

set -e

# Цвета
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}🔄 Обновление Nginx Proxy Manager${NC}"
echo "====================================="

# Получаем переменные из окружения
if [ -f "$HOME/proxy/docker/.env" ]; then
    source $HOME/proxy/docker/.env 2>/dev/null || true
fi

PROXY_DIR=${PROXY_DIR:-~/proxy}
DOCKER_DIR=$PROXY_DIR/docker

# Проверяем директорию
if [ ! -d "$DOCKER_DIR" ]; then
    echo -e "${RED}❌ Директория $DOCKER_DIR не найдена!${NC}"
    exit 1
fi

cd $DOCKER_DIR

# Проверяем текущие версии
echo -e "${BLUE}📊 Текущие версии:${NC}"
docker images | grep -E "(nginx-proxy-manager|mariadb)" | head -5
echo ""

# Создаем бэкап
echo -e "${BLUE}💾 Создание резервной копии перед обновлением...${NC}"
$PROXY_DIR/scripts/backup.sh
echo ""

# Проверяем доступные обновления
echo -e "${BLUE}🔍 Проверка обновлений...${NC}"
docker-compose pull --quiet 2>/dev/null || docker-compose pull

# Проверяем, есть ли обновления
UPDATES=$(docker-compose pull 2>&1 | grep "Downloaded newer image" | wc -l)

if [ $UPDATES -gt 0 ]; then
    echo -e "${GREEN}✅ Найдены обновления!${NC}"
    
    echo -e "${BLUE}🔄 Применение обновлений...${NC}"
    docker-compose up -d
    
    echo -e "${GREEN}✅ Обновление завершено!${NC}"
else
    echo -e "${YELLOW}ℹ️  Обновления не найдены. Все компоненты актуальны.${NC}"
fi

# Очистка старых образов
echo -e "${BLUE}🧹 Очистка старых образов...${NC}"
docker image prune -f

echo ""
echo -e "${BLUE}📊 Новые версии:${NC}"
docker images | grep -E "(nginx-proxy-manager|mariadb)" | head -5

echo ""
echo -e "${GREEN}✨ Готово!${NC}"
