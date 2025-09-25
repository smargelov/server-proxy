#!/bin/bash

# ============================================
# Скрипт мониторинга Nginx Proxy Manager
# ============================================

set -e

# Цвета
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Получаем переменные из окружения
if [ -f "$HOME/proxy/docker/.env" ]; then
    source $HOME/proxy/docker/.env 2>/dev/null || true
fi

# Переменные
PROXY_DIR=${PROXY_DIR:-~/proxy}
DOCKER_DIR=$PROXY_DIR/docker
NPM_CONTAINER="nginx-proxy-manager"
DB_CONTAINER="nginx-proxy-manager-db"

clear

echo -e "${BLUE}════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}         📊 Nginx Proxy Manager - Мониторинг${NC}"
echo -e "${BLUE}════════════════════════════════════════════════════════${NC}"
echo ""

# Функция проверки контейнера
check_container() {
    local container=$1
    local name=$2
    
    if docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" | grep -q "^$container"; then
        STATUS=$(docker ps --format "{{.Status}}" -f name=$container)
        echo -e "${GREEN}✅ $name${NC}"
        echo -e "   Статус: $STATUS"
        
        # Проверяем здоровье если есть healthcheck
        HEALTH=$(docker inspect --format='{{if .State.Health}}{{.State.Health.Status}}{{else}}no healthcheck{{end}}' $container 2>/dev/null)
        if [ "$HEALTH" != "no healthcheck" ]; then
            if [ "$HEALTH" == "healthy" ]; then
                echo -e "   Здоровье: ${GREEN}$HEALTH${NC}"
            else
                echo -e "   Здоровье: ${YELLOW}$HEALTH${NC}"
            fi
        fi
    else
        echo -e "${RED}❌ $name - Не запущен${NC}"
        return 1
    fi
    return 0
}

# Проверка контейнеров
echo -e "${CYAN}🐳 Состояние контейнеров:${NC}"
echo "─────────────────────────────"
check_container $NPM_CONTAINER "Nginx Proxy Manager"
echo ""
check_container $DB_CONTAINER "База данных MariaDB"
echo ""

# Проверка портов
echo -e "${CYAN}🌐 Проверка портов:${NC}"
echo "─────────────────────────────"

check_port() {
    local port=$1
    local name=$2
    
    if netstat -tuln 2>/dev/null | grep -q ":$port "; then
        echo -e "${GREEN}✅ Порт $port ($name) - Открыт${NC}"
    else
        echo -e "${RED}❌ Порт $port ($name) - Закрыт${NC}"
    fi
}

check_port 80 "HTTP"
check_port 443 "HTTPS"
check_port 81 "Admin Panel"
echo ""

# Использование ресурсов
echo -e "${CYAN}💾 Использование ресурсов:${NC}"
echo "─────────────────────────────"

# CPU и память для контейнеров
if command -v docker &> /dev/null; then
    echo "Контейнеры:"
    docker stats --no-stream --format "table {{.Container}}\t{{.CPUPerc}}\t{{.MemUsage}}" | grep -E "(nginx-proxy|mariadb)" || echo "   Нет данных"
fi
echo ""

# Дисковое пространство
echo "Диск:"
DISK_USAGE=$(df -h $DOCKER_DIR | tail -1)
echo "   $DISK_USAGE"
echo ""

# Размер данных NPM
if [ -d "$DOCKER_DIR" ]; then
    echo "Размер данных:"
    [ -d "$DOCKER_DIR/data" ] && echo -e "   Data: $(du -sh $DOCKER_DIR/data 2>/dev/null | cut -f1)"
    [ -d "$DOCKER_DIR/letsencrypt" ] && echo -e "   Certs: $(du -sh $DOCKER_DIR/letsencrypt 2>/dev/null | cut -f1)"
    [ -d "$DOCKER_DIR/mysql" ] && echo -e "   MySQL: $(du -sh $DOCKER_DIR/mysql 2>/dev/null | cut -f1)"
fi
echo ""

# Проверка сертификатов
echo -e "${CYAN}🔒 SSL Сертификаты:${NC}"
echo "─────────────────────────────"

CERT_DIR="$DOCKER_DIR/letsencrypt/live"
if [ -d "$CERT_DIR" ]; then
    CERT_COUNT=$(find $CERT_DIR -maxdepth 1 -type d | wc -l)
    echo "Количество сертификатов: $((CERT_COUNT - 1))"
    
    # Проверяем даты истечения
    for cert_path in $CERT_DIR/*/cert.pem; do
        if [ -f "$cert_path" ]; then
            DOMAIN=$(basename $(dirname "$cert_path"))
            EXPIRY=$(openssl x509 -enddate -noout -in "$cert_path" 2>/dev/null | cut -d= -f2)
            EXPIRY_EPOCH=$(date -d "$EXPIRY" +%s 2>/dev/null || date -j -f "%b %d %H:%M:%S %Y %Z" "$EXPIRY" +%s 2>/dev/null)
            NOW_EPOCH=$(date +%s)
            DAYS_LEFT=$(( (EXPIRY_EPOCH - NOW_EPOCH) / 86400 ))
            
            if [ $DAYS_LEFT -lt 7 ]; then
                echo -e "   ${RED}⚠️  $DOMAIN - истекает через $DAYS_LEFT дней${NC}"
            elif [ $DAYS_LEFT -lt 30 ]; then
                echo -e "   ${YELLOW}⚠️  $DOMAIN - истекает через $DAYS_LEFT дней${NC}"
            else
                echo -e "   ${GREEN}✅ $DOMAIN - действителен еще $DAYS_LEFT дней${NC}"
            fi
        fi
    done
else
    echo "Сертификаты не найдены"
fi
echo ""

# Активные proxy хосты
echo -e "${CYAN}🔗 Proxy хосты:${NC}"
echo "─────────────────────────────"

if docker exec $NPM_CONTAINER test -f /data/database.sqlite 2>/dev/null; then
    # Получаем список хостов из БД
    HOSTS=$(docker exec $NPM_CONTAINER sqlite3 /data/database.sqlite "SELECT domain_names, forward_host, forward_port, enabled FROM proxy_host;" 2>/dev/null | head -10)
    
    if [ -n "$HOSTS" ]; then
        echo "$HOSTS" | while IFS='|' read -r domains forward_host forward_port enabled; do
            if [ "$enabled" == "1" ]; then
                echo -e "   ${GREEN}✅${NC} $domains → $forward_host:$forward_port"
            else
                echo -e "   ${YELLOW}⏸${NC}  $domains → $forward_host:$forward_port (отключен)"
            fi
        done
    else
        echo "   Нет настроенных хостов"
    fi
else
    echo "   База данных недоступна"
fi
echo ""

# Последние ошибки
echo -e "${CYAN}⚠️  Последние ошибки (если есть):${NC}"
echo "─────────────────────────────"

ERROR_COUNT=$(docker logs $NPM_CONTAINER 2>&1 | tail -100 | grep -iE "(error|fail|critical)" | wc -l)

if [ $ERROR_COUNT -gt 0 ]; then
    echo -e "${YELLOW}Найдено $ERROR_COUNT ошибок в последних 100 строках лога${NC}"
    echo "Последние 5 ошибок:"
    docker logs $NPM_CONTAINER 2>&1 | tail -100 | grep -iE "(error|fail|critical)" | tail -5 | while read line; do
        echo "   $line"
    done
else
    echo -e "${GREEN}Ошибок не обнаружено${NC}"
fi
echo ""

# Последние бэкапы
echo -e "${CYAN}💾 Резервные копии:${NC}"
echo "─────────────────────────────"

BACKUP_DIR=$PROXY_DIR/backups
if [ -d "$BACKUP_DIR" ]; then
    LAST_BACKUP=$(ls -t $BACKUP_DIR/npm_backup_*.tar.gz 2>/dev/null | head -1)
    if [ -n "$LAST_BACKUP" ]; then
        BACKUP_NAME=$(basename "$LAST_BACKUP")
        BACKUP_SIZE=$(du -h "$LAST_BACKUP" | cut -f1)
        BACKUP_DATE=$(stat -c %y "$LAST_BACKUP" 2>/dev/null | cut -d' ' -f1 || stat -f %Sm -t "%Y-%m-%d" "$LAST_BACKUP" 2>/dev/null)
        echo -e "Последний: ${GREEN}$BACKUP_NAME${NC}"
        echo "   Размер: $BACKUP_SIZE | Дата: $BACKUP_DATE"
        
        TOTAL_BACKUPS=$(ls $BACKUP_DIR/npm_backup_*.tar.gz 2>/dev/null | wc -l)
        TOTAL_SIZE=$(du -sh $BACKUP_DIR 2>/dev/null | cut -f1)
        echo "   Всего бэкапов: $TOTAL_BACKUPS | Общий размер: $TOTAL_SIZE"
    else
        echo -e "${YELLOW}Резервные копии не найдены${NC}"
    fi
else
    echo -e "${RED}Директория бэкапов не существует${NC}"
fi
echo ""

# Рекомендации
echo -e "${CYAN}💡 Быстрые команды:${NC}"
echo "─────────────────────────────"
echo "Логи NPM:      docker logs -f $NPM_CONTAINER"
echo "Перезапуск:    cd $DOCKER_DIR && docker-compose restart"
echo "Бэкап:         $PROXY_DIR/scripts/backup.sh"
echo "Админ-панель:  http://$(hostname -I | awk '{print $1}'):81"
echo ""

echo -e "${BLUE}════════════════════════════════════════════════════════${NC}"
echo -e "Обновлено: $(date '+%Y-%m-%d %H:%M:%S')"
