#!/bin/bash

# ============================================
# Скрипт деплоя изменений Nginx Proxy Manager
# ============================================

set -e

echo "🚀 Начинаем деплой Nginx Proxy Manager..."
echo "=========================================="

# Цвета для вывода
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Получаем переменные из окружения
if [ -f "$HOME/proxy/docker/.env" ]; then
    source $HOME/proxy/docker/.env 2>/dev/null || true
fi

# Переменные
PROXY_DIR=${PROXY_DIR:-~/proxy}
DOCKER_DIR=$PROXY_DIR/docker
BACKUP_DIR=$PROXY_DIR/backups

# Проверяем наличие директории
if [ ! -d "$DOCKER_DIR" ]; then
    echo -e "${RED}❌ Директория $DOCKER_DIR не найдена!${NC}"
    echo -e "${YELLOW}   Запустите сначала init-server.sh${NC}"
    exit 1
fi

# Переходим в рабочую директорию
cd $DOCKER_DIR

# ============================================
# Создание резервной копии
# ============================================
echo -e "${BLUE}💾 Создание резервной копии...${NC}"
if [ -f "$PROXY_DIR/scripts/backup.sh" ]; then
    $PROXY_DIR/scripts/backup.sh
else
    echo -e "${YELLOW}   ⚠️  Скрипт бэкапа не найден, пропускаем${NC}"
fi

# ============================================
# Проверка конфигурации
# ============================================
echo -e "${BLUE}🔍 Проверка docker-compose конфигурации...${NC}"
if docker-compose config > /dev/null 2>&1; then
    echo -e "${GREEN}   ✅ Конфигурация корректна${NC}"
else
    echo -e "${RED}❌ Ошибка в конфигурации docker-compose!${NC}"
    docker-compose config
    exit 1
fi

# ============================================
# Проверка .env файла
# ============================================
if [ ! -f ".env" ]; then
    echo -e "${RED}❌ Файл .env не найден!${NC}"
    if [ -f ".env.example" ]; then
        echo -e "${YELLOW}   Копируем .env.example в .env${NC}"
        cp .env.example .env
        echo -e "${YELLOW}   ⚠️  Обязательно отредактируйте .env файл!${NC}"
    else
        echo -e "${RED}   Создайте файл .env на основе .env.example${NC}"
        exit 1
    fi
fi

# ============================================
# Получение текущего статуса
# ============================================
echo -e "${BLUE}📊 Текущий статус контейнеров:${NC}"
docker-compose ps

# ============================================
# Обновление Docker образов
# ============================================
echo -e "${BLUE}📦 Проверка обновлений Docker образов...${NC}"
docker-compose pull

# ============================================
# Применение изменений
# ============================================
echo -e "${BLUE}♻️  Применение изменений...${NC}"

# Проверяем, запущены ли контейнеры
if docker-compose ps | grep -q "Up"; then
    echo "   Обнаружены запущенные контейнеры"
    
    # Проверяем изменения в конфигурации
    CHANGES=$(docker-compose config | diff - <(docker-compose config 2>/dev/null) 2>/dev/null || true)
    
    if [ -n "$CHANGES" ]; then
        echo -e "${YELLOW}   ⚠️  Обнаружены изменения в конфигурации${NC}"
        echo "   Выполняем рестарт контейнеров..."
        docker-compose down
        sleep 2
        docker-compose up -d
    else
        echo "   Изменений в конфигурации не обнаружено"
        echo "   Выполняем обновление без остановки..."
        docker-compose up -d --no-recreate
    fi
else
    echo "   Контейнеры не запущены, запускаем..."
    docker-compose up -d
fi

# ============================================
# Ожидание запуска
# ============================================
echo -e "${BLUE}⏳ Ожидание запуска сервисов...${NC}"

# Функция проверки здоровья контейнера
check_health() {
    local container=$1
    local max_attempts=30
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        if docker inspect --format='{{.State.Health.Status}}' $container 2>/dev/null | grep -q "healthy"; then
            return 0
        fi
        
        if docker ps | grep -q $container; then
            echo -n "."
            sleep 2
        else
            return 1
        fi
        
        attempt=$((attempt + 1))
    done
    
    return 1
}

# Проверяем Nginx Proxy Manager
echo -n "   Ожидание Nginx Proxy Manager"
if check_health "nginx-proxy-manager"; then
    echo -e " ${GREEN}✅${NC}"
else
    echo -e " ${YELLOW}⚠️  (нет healthcheck или таймаут)${NC}"
fi

# Проверяем базу данных
echo -n "   Ожидание базы данных"
if check_health "nginx-proxy-manager-db"; then
    echo -e " ${GREEN}✅${NC}"
else
    echo -e " ${YELLOW}⚠️  (нет healthcheck или таймаут)${NC}"
fi

# ============================================
# Проверка статуса после деплоя
# ============================================
echo -e "${BLUE}✅ Проверка статуса после деплоя:${NC}"
docker-compose ps

# Проверяем доступность админ-панели
echo -e "${BLUE}🌐 Проверка доступности админ-панели...${NC}"
if curl -s -o /dev/null -w "%{http_code}" http://localhost:81 | grep -q "200\|302\|301"; then
    echo -e "${GREEN}   ✅ Админ-панель доступна${NC}"
else
    echo -e "${YELLOW}   ⚠️  Админ-панель пока не отвечает (может потребоваться больше времени)${NC}"
fi

# ============================================
# Очистка
# ============================================
echo -e "${BLUE}🧹 Очистка неиспользуемых ресурсов...${NC}"

# Удаляем старые образы
docker image prune -f > /dev/null 2>&1
echo -e "${GREEN}   ✅ Старые образы удалены${NC}"

# Удаляем неиспользуемые volumes (осторожно!)
# docker volume prune -f > /dev/null 2>&1

# ============================================
# Информация о ресурсах
# ============================================
echo -e "${BLUE}📊 Использование ресурсов:${NC}"
echo "   Образы:"
docker images | grep -E "(nginx-proxy-manager|mariadb)" | head -5

echo ""
echo "   Использование диска:"
df -h $DOCKER_DIR | tail -1

# ============================================
# Завершение
# ============================================
echo ""
echo -e "${GREEN}===============================================${NC}"
echo -e "${GREEN}✨ Деплой завершен успешно!${NC}"
echo -e "${GREEN}===============================================${NC}"
echo ""

# Получаем IP сервера
SERVER_IP=$(hostname -I | awk '{print $1}')

echo -e "${BLUE}📌 Информация о доступе:${NC}"
echo -e "   Админ-панель: ${YELLOW}http://${SERVER_IP}:81${NC}"
echo -e "   HTTP:         ${YELLOW}http://${SERVER_IP}${NC}"
echo -e "   HTTPS:        ${YELLOW}https://${SERVER_IP}${NC}"
echo ""
echo -e "${BLUE}📋 Полезные команды:${NC}"
echo "   Просмотр логов NPM:    docker logs -f nginx-proxy-manager"
echo "   Просмотр логов БД:     docker logs -f nginx-proxy-manager-db"
echo "   Интерактивные логи:    docker-compose -f $DOCKER_DIR/docker-compose.yml logs -f"
echo ""

# Проверяем наличие ошибок в логах
echo -e "${BLUE}🔍 Проверка логов на ошибки...${NC}"
ERROR_COUNT=$(docker logs nginx-proxy-manager 2>&1 | grep -i "error" | wc -l)
if [ $ERROR_COUNT -gt 0 ]; then
    echo -e "${YELLOW}   ⚠️  Обнаружено $ERROR_COUNT сообщений об ошибках в логах${NC}"
    echo -e "${YELLOW}   Проверьте логи: docker logs nginx-proxy-manager${NC}"
else
    echo -e "${GREEN}   ✅ Критических ошибок не обнаружено${NC}"
fi
