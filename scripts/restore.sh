#!/bin/bash

# ============================================
# Скрипт восстановления из резервной копии
# Nginx Proxy Manager
# ============================================

set -e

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
BACKUP_DIR=$PROXY_DIR/backups
DOCKER_DIR=$PROXY_DIR/docker

echo -e "${BLUE}🔄 Восстановление Nginx Proxy Manager из резервной копии${NC}"
echo "========================================================"

# Проверяем наличие директорий
if [ ! -d "$BACKUP_DIR" ]; then
    echo -e "${RED}❌ Директория с бэкапами не найдена: $BACKUP_DIR${NC}"
    exit 1
fi

# Показываем доступные бэкапы
echo -e "${BLUE}📋 Доступные резервные копии:${NC}"
echo ""

BACKUPS=($(ls -t $BACKUP_DIR/npm_backup_*.tar.gz 2>/dev/null))

if [ ${#BACKUPS[@]} -eq 0 ]; then
    echo -e "${RED}❌ Резервные копии не найдены!${NC}"
    exit 1
fi

# Выводим список с номерами
for i in "${!BACKUPS[@]}"; do
    BACKUP_FILE="${BACKUPS[$i]}"
    BACKUP_NAME=$(basename "$BACKUP_FILE")
    BACKUP_SIZE=$(du -h "$BACKUP_FILE" | cut -f1)
    BACKUP_DATE=$(stat -c %y "$BACKUP_FILE" | cut -d' ' -f1)
    
    echo "  $((i+1)). $BACKUP_NAME"
    echo "      Размер: $BACKUP_SIZE | Дата: $BACKUP_DATE"
    echo ""
done

# Запрашиваем выбор
echo -n -e "${YELLOW}Выберите номер резервной копии для восстановления (1-${#BACKUPS[@]}): ${NC}"
read CHOICE

# Проверяем выбор
if ! [[ "$CHOICE" =~ ^[0-9]+$ ]] || [ "$CHOICE" -lt 1 ] || [ "$CHOICE" -gt ${#BACKUPS[@]} ]; then
    echo -e "${RED}❌ Неверный выбор!${NC}"
    exit 1
fi

SELECTED_BACKUP="${BACKUPS[$((CHOICE-1))]}"
echo -e "${BLUE}Выбрана копия: $(basename "$SELECTED_BACKUP")${NC}"

# Подтверждение
echo ""
echo -e "${YELLOW}⚠️  ВНИМАНИЕ: Все текущие данные будут заменены данными из резервной копии!${NC}"
echo -n -e "${YELLOW}Вы уверены? (yes/no): ${NC}"
read CONFIRM

if [ "$CONFIRM" != "yes" ]; then
    echo -e "${RED}Отменено пользователем${NC}"
    exit 0
fi

# Создаем бэкап текущего состояния
echo -e "${BLUE}💾 Создание резервной копии текущего состояния...${NC}"
if [ -d "$DOCKER_DIR" ] && [ -f "$DOCKER_DIR/docker-compose.yml" ]; then
    CURRENT_BACKUP="$BACKUP_DIR/npm_before_restore_$(date +%Y%m%d_%H%M%S).tar.gz"
    cd $DOCKER_DIR
    tar -czf "$CURRENT_BACKUP" \
        --exclude='mysql/#innodb_temp' \
        --exclude='mysql/#innodb_redo' \
        --exclude='logs/*' \
        . 2>/dev/null || true
    echo -e "${GREEN}   ✅ Текущее состояние сохранено в: $(basename "$CURRENT_BACKUP")${NC}"
fi

# Останавливаем контейнеры
echo -e "${BLUE}⏹️  Останавливаем контейнеры...${NC}"
if [ -d "$DOCKER_DIR" ]; then
    cd $DOCKER_DIR
    docker-compose down || true
fi

# Очищаем директорию (сохраняя структуру)
echo -e "${BLUE}🧹 Подготовка директории...${NC}"
mkdir -p $DOCKER_DIR
cd $DOCKER_DIR

# Сохраняем список файлов до очистки
if [ -d "data" ] || [ -d "mysql" ] || [ -d "letsencrypt" ]; then
    echo -e "${YELLOW}   Очистка старых данных...${NC}"
    rm -rf data mysql letsencrypt logs 2>/dev/null || true
fi

# Распаковываем архив
echo -e "${BLUE}📦 Распаковка резервной копии...${NC}"
tar -xzf "$SELECTED_BACKUP" -C $DOCKER_DIR

# Проверяем наличие SQL дампа в архиве
SQL_DUMP=$(tar -tzf "$SELECTED_BACKUP" | grep "npm_db_dump.*\.sql" | head -1 || true)

if [ ! -z "$SQL_DUMP" ]; then
    echo -e "${BLUE}🗄️  Обнаружен SQL дамп: $SQL_DUMP${NC}"
    RESTORE_SQL=true
else
    RESTORE_SQL=false
fi

# Проверяем файлы
echo -e "${BLUE}🔍 Проверка восстановленных файлов...${NC}"
if [ -f "docker-compose.yml" ] && [ -f ".env" ]; then
    echo -e "${GREEN}   ✅ Основные файлы восстановлены${NC}"
else
    echo -e "${RED}❌ Не все файлы восстановлены корректно!${NC}"
    exit 1
fi

# Запускаем контейнеры
echo -e "${BLUE}🚀 Запуск контейнеров...${NC}"
docker-compose up -d

# Ждем запуска БД
if [ "$RESTORE_SQL" = true ]; then
    echo -e "${BLUE}⏳ Ожидание запуска базы данных...${NC}"
    sleep 10
    
    # Восстанавливаем из SQL дампа
    if [ -f "$SQL_DUMP" ]; then
        echo -e "${BLUE}🗄️  Восстановление базы данных из SQL дампа...${NC}"
        source .env
        
        docker exec -i nginx-proxy-manager-db mysql \
            -u root \
            -p"$MYSQL_ROOT_PASSWORD" \
            < "$SQL_DUMP" 2>/dev/null && {
                echo -e "${GREEN}   ✅ База данных восстановлена из SQL дампа${NC}"
                rm -f "$SQL_DUMP"
            } || {
                echo -e "${YELLOW}   ⚠️  Не удалось восстановить из SQL дампа${NC}"
            }
    fi
fi

# Проверяем статус
echo -e "${BLUE}📊 Проверка статуса контейнеров...${NC}"
sleep 5
docker-compose ps

# Проверяем логи на ошибки
echo -e "${BLUE}🔍 Проверка логов...${NC}"
ERROR_COUNT=$(docker-compose logs 2>&1 | grep -i "error" | wc -l)
if [ $ERROR_COUNT -gt 5 ]; then
    echo -e "${YELLOW}   ⚠️  Обнаружены ошибки в логах ($ERROR_COUNT)${NC}"
    echo -e "${YELLOW}   Проверьте: docker-compose logs${NC}"
else
    echo -e "${GREEN}   ✅ Критических ошибок не обнаружено${NC}"
fi

# Проверяем доступность
echo -e "${BLUE}🌐 Проверка доступности сервиса...${NC}"
sleep 5
if curl -s -o /dev/null -w "%{http_code}" http://localhost:81 | grep -q "200\|302\|301"; then
    echo -e "${GREEN}   ✅ Админ-панель доступна${NC}"
else
    echo -e "${YELLOW}   ⚠️  Админ-панель пока не отвечает${NC}"
    echo -e "${YELLOW}   Подождите еще 30 секунд и проверьте снова${NC}"
fi

echo ""
echo -e "${GREEN}===============================================${NC}"
echo -e "${GREEN}✅ Восстановление завершено!${NC}"
echo -e "${GREEN}===============================================${NC}"
echo ""

SERVER_IP=$(hostname -I | awk '{print $1}')

echo -e "${BLUE}📌 Информация:${NC}"
echo -e "   Админ-панель: ${YELLOW}http://${SERVER_IP}:81${NC}"
echo ""
echo -e "${BLUE}💡 Рекомендации:${NC}"
echo "   1. Проверьте работу всех проксированных сервисов"
echo "   2. Убедитесь, что SSL сертификаты актуальны"
echo "   3. Проверьте логи: docker-compose logs -f"
echo ""

if [ ! -z "$CURRENT_BACKUP" ]; then
    echo -e "${BLUE}🔄 Если нужно откатиться обратно:${NC}"
    echo "   Используйте бэкап: $(basename "$CURRENT_BACKUP")"
    echo "   Команда: $0"
fi
