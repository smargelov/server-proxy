#!/bin/bash

# ============================================
# Скрипт резервного копирования 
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
DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="$BACKUP_DIR/npm_backup_$DATE.tar.gz"
MAX_BACKUPS=10

echo -e "${BLUE}💾 Создание резервной копии Nginx Proxy Manager${NC}"
echo "================================================"

# Создаем директорию для бэкапов если не существует
mkdir -p $BACKUP_DIR

# Проверяем наличие docker директории
if [ ! -d "$DOCKER_DIR" ]; then
    echo -e "${RED}❌ Директория $DOCKER_DIR не найдена!${NC}"
    exit 1
fi

# Проверяем размер данных для бэкапа
echo -e "${BLUE}📊 Анализ размера данных...${NC}"
TOTAL_SIZE=$(du -sh $DOCKER_DIR 2>/dev/null | cut -f1)
echo -e "   Общий размер данных: ${YELLOW}$TOTAL_SIZE${NC}"

# Проверяем доступное место
AVAILABLE_SPACE=$(df -h $BACKUP_DIR | tail -1 | awk '{print $4}')
echo -e "   Доступное место: ${YELLOW}$AVAILABLE_SPACE${NC}"

# Останавливаем контейнеры для консистентного бэкапа БД (опционально)
# Раскомментируйте если нужен консистентный бэкап
# echo -e "${BLUE}⏸️  Останавливаем контейнеры для консистентного бэкапа...${NC}"
# cd $DOCKER_DIR
# docker-compose stop

# Создаем бэкап базы данных отдельно (более безопасно)
echo -e "${BLUE}🗄️  Создание дампа базы данных...${NC}"
if docker ps | grep -q nginx-proxy-manager-db; then
    # Получаем пароли из .env файла
    if [ -f "$DOCKER_DIR/.env" ]; then
        source $DOCKER_DIR/.env
        
        # Создаем SQL дамп
        docker exec nginx-proxy-manager-db mysqldump \
            -u root \
            -p"$MYSQL_ROOT_PASSWORD" \
            --single-transaction \
            --routines \
            --triggers \
            --databases ${DB_NAME:-npm} \
            > $BACKUP_DIR/npm_db_dump_$DATE.sql 2>/dev/null || {
                echo -e "${YELLOW}   ⚠️  Не удалось создать дамп БД (возможно, контейнер остановлен)${NC}"
            }
        
        if [ -f "$BACKUP_DIR/npm_db_dump_$DATE.sql" ]; then
            echo -e "${GREEN}   ✅ SQL дамп создан${NC}"
        fi
    else
        echo -e "${YELLOW}   ⚠️  Файл .env не найден, пропускаем SQL дамп${NC}"
    fi
else
    echo -e "${YELLOW}   ⚠️  Контейнер БД не запущен, пропускаем SQL дамп${NC}"
fi

# Создаем архив с данными
echo -e "${BLUE}📦 Создание архива...${NC}"
cd $DOCKER_DIR

# Список файлов и папок для бэкапа
BACKUP_ITEMS=(
    "data"
    "letsencrypt"
    ".env"
    "docker-compose.yml"
)

# Добавляем mysql папку если она существует
if [ -d "mysql" ]; then
    BACKUP_ITEMS+=("mysql")
fi

# Создаем архив
tar -czf $BACKUP_FILE \
    --exclude='mysql/#innodb_temp' \
    --exclude='mysql/#innodb_redo' \
    --exclude='mysql/*.pid' \
    --exclude='mysql/*.sock' \
    --exclude='logs/*' \
    --exclude='data/logs/*' \
    "${BACKUP_ITEMS[@]}" 2>/dev/null || {
        echo -e "${YELLOW}   ⚠️  Некоторые файлы не были добавлены в архив${NC}"
    }

# Добавляем SQL дамп в архив если он существует
if [ -f "$BACKUP_DIR/npm_db_dump_$DATE.sql" ]; then
    echo -e "${BLUE}   Добавление SQL дампа в архив...${NC}"
    cd $BACKUP_DIR
    tar -rzf $BACKUP_FILE npm_db_dump_$DATE.sql 2>/dev/null || \
    tar -czf ${BACKUP_FILE}.tmp npm_db_dump_$DATE.sql && \
    cat $BACKUP_FILE >> ${BACKUP_FILE}.tmp && \
    mv ${BACKUP_FILE}.tmp $BACKUP_FILE
    
    # Удаляем отдельный SQL файл
    rm -f npm_db_dump_$DATE.sql
fi

# Проверяем создание архива
if [ -f "$BACKUP_FILE" ]; then
    BACKUP_SIZE=$(du -h $BACKUP_FILE | cut -f1)
    echo -e "${GREEN}✅ Бэкап создан успешно!${NC}"
    echo -e "   Файл: ${YELLOW}$BACKUP_FILE${NC}"
    echo -e "   Размер: ${YELLOW}$BACKUP_SIZE${NC}"
else
    echo -e "${RED}❌ Ошибка создания бэкапа!${NC}"
    exit 1
fi

# Запускаем контейнеры обратно (если останавливали)
# cd $DOCKER_DIR
# docker-compose start

# Проверяем целостность архива
echo -e "${BLUE}🔍 Проверка целостности архива...${NC}"
if tar -tzf $BACKUP_FILE > /dev/null 2>&1; then
    echo -e "${GREEN}   ✅ Архив корректен${NC}"
else
    echo -e "${RED}   ❌ Архив поврежден!${NC}"
    exit 1
fi

# Ротация старых бэкапов
echo -e "${BLUE}🧹 Ротация старых бэкапов...${NC}"
BACKUP_COUNT=$(ls -1 $BACKUP_DIR/npm_backup_*.tar.gz 2>/dev/null | wc -l)

if [ $BACKUP_COUNT -gt $MAX_BACKUPS ]; then
    echo -e "   Найдено $BACKUP_COUNT бэкапов, максимум: $MAX_BACKUPS"
    
    # Удаляем самые старые бэкапы
    ls -t $BACKUP_DIR/npm_backup_*.tar.gz 2>/dev/null | tail -n +$((MAX_BACKUPS + 1)) | while read OLD_BACKUP; do
        echo -e "   Удаление: $(basename $OLD_BACKUP)"
        rm -f "$OLD_BACKUP"
    done
    
    echo -e "${GREEN}   ✅ Старые бэкапы удалены${NC}"
else
    echo -e "   Количество бэкапов ($BACKUP_COUNT) в пределах лимита ($MAX_BACKUPS)"
fi

# Показываем список текущих бэкапов
echo -e "${BLUE}📊 Текущие бэкапы:${NC}"
ls -lh $BACKUP_DIR/npm_backup_*.tar.gz 2>/dev/null | tail -5 | while read line; do
    echo "   $line"
done

# Подсчитываем общий размер бэкапов
TOTAL_BACKUP_SIZE=$(du -sh $BACKUP_DIR 2>/dev/null | cut -f1)
echo -e "${BLUE}   Общий размер всех бэкапов: ${YELLOW}$TOTAL_BACKUP_SIZE${NC}"

# Создаем файл с информацией о последнем бэкапе
cat > $BACKUP_DIR/last_backup.info << EOF
LAST_BACKUP_DATE=$DATE
LAST_BACKUP_FILE=$BACKUP_FILE
LAST_BACKUP_SIZE=$BACKUP_SIZE
BACKUP_STATUS=SUCCESS
EOF

echo ""
echo -e "${GREEN}===============================================${NC}"
echo -e "${GREEN}✅ Резервное копирование завершено успешно!${NC}"
echo -e "${GREEN}===============================================${NC}"
echo ""
echo -e "${BLUE}💡 Для восстановления из бэкапа:${NC}"
echo "   1. Остановите контейнеры: cd $DOCKER_DIR && docker-compose down"
echo "   2. Распакуйте архив: tar -xzf $BACKUP_FILE -C $DOCKER_DIR"
echo "   3. Запустите контейнеры: docker-compose up -d"
echo ""

# Опционально: копирование на удаленный сервер
# Раскомментируйте и настройте если нужно
# if [ ! -z "$REMOTE_BACKUP_HOST" ]; then
#     echo -e "${BLUE}☁️  Копирование на удаленный сервер...${NC}"
#     rsync -avz $BACKUP_FILE $REMOTE_BACKUP_USER@$REMOTE_BACKUP_HOST:$REMOTE_BACKUP_PATH/
#     echo -e "${GREEN}   ✅ Копия отправлена на $REMOTE_BACKUP_HOST${NC}"
# fi
