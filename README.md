# 🚀 Server Proxy Configuration

> Централизованная конфигурация **Nginx Proxy Manager** для управления reverse proxy, SSL сертификатами и маршрутизацией на сервере.

⚠️ **Важно для frontend-разработчиков:** В этом проекте NPM = **Nginx Proxy Manager**, а НЕ Node Package Manager!

[![Deploy Status](https://github.com/smargelov/server-proxy/workflows/Deploy%20Nginx%20Proxy%20Manager/badge.svg)](https://github.com/smargelov/server-proxy/actions)

## 📋 Оглавление

- [Возможности](#-возможности)
- [Архитектура](#-архитектура)
- [Быстрый старт](#-быстрый-старт)
- [Установка](#-установка)
- [Настройка GitHub Actions](#-настройка-github-actions)
- [Управление](#-управление)
- [Добавление сервисов](#-добавление-сервисов)
- [Резервное копирование](#-резервное-копирование)
- [Безопасность](#-безопасность)
- [Решение проблем](#-решение-проблем)

## ✨ Возможности

- 🔒 **Автоматические SSL сертификаты** через Let's Encrypt
- 🎛️ **Веб-интерфейс** для управления proxy хостами
- 🔄 **Автоматический деплой** через GitHub Actions
- 💾 **Автоматические бэкапы** с ротацией
- 🐳 **Docker-based** архитектура
- 📊 **Мониторинг** и логирование
- 🔐 **Access Lists** и базовая HTTP аутентификация
- ⚡ **WebSocket** поддержка

## 🏗 Архитектура

```
Internet
    ↓
[Server]
    ↓
Nginx Proxy Manager (ports 80, 443, 81)
    ↓
Docker Network (web)
    ├── App 1
    ├── App 2
    └── Other Services
```

## 🚀 Быстрый старт

### 🤖 Автоматическая установка (через GitHub Actions)

**После настройки GitHub Secrets, первый push автоматически:**
1. Установит Docker и Docker Compose
2. Настроит firewall
3. Создаст необходимые директории
4. Сгенерирует безопасные пароли для БД
5. Настроит email для Let's Encrypt
6. Запустит Nginx Proxy Manager

Требуется только настроить GitHub Secrets!

### Требования

- Ubuntu 20.04+ / Debian 10+
- Минимум 1GB RAM
- Docker и Docker Compose
- Домен с настроенными DNS записями

### Первоначальная установка

1. **Подключитесь к серверу:**
```bash
ssh username@your-server-ip
```

2. **Клонируйте репозиторий:**
```bash
git clone https://github.com/yourusername/server-proxy ~/proxy
cd ~/proxy
```

3. **Запустите установку:**
```bash
chmod +x scripts/init-server.sh
./scripts/init-server.sh
```

⚠️ **ВАЖНО:** Перед запуском установите переменные окружения:
```bash
export SERVER_USER=$USER  # Или укажите в docker/.env
```

4. **Настройте переменные окружения:**
```bash
cd ~/proxy/docker
cp .env.example .env
nano .env  # Установите безопасные пароли
```

5. **Запустите сервисы:**
```bash
docker-compose up -d
```

6. **Откройте админ-панель:**
- URL: `http://your-server-ip:81`
- Email: `admin@example.com`
- Password: `changeme`
- ⚠️ **Сразу измените учетные данные!**

## 📦 Установка

### Автоматическая установка

Скрипт `init-server.sh` автоматически:
- Установит Docker и Docker Compose если их нет
- Создаст необходимые директории
- Настроит Docker сеть `web`
- Создаст systemd сервис
- Настроит firewall (ufw)
- Настроит cron для автоматических бэкапов

### Ручная установка

Если предпочитаете ручную установку, см. [документацию по ручной установке](docs/MANUAL_INSTALL.md).

## 🔧 Настройка GitHub Actions

### 1. Создайте SSH ключ (если нет)

#### На macOS:

**Проверьте существующие ключи:**
```bash
# Посмотрите, есть ли уже SSH ключи
ls -la ~/.ssh/
# Ищите файлы: id_rsa, id_ed25519, id_ecdsa
```

**Создайте новый SSH ключ:**
```bash
# Рекомендуется использовать Ed25519 (более безопасный и быстрый)
ssh-keygen -t ed25519 -C "github-actions-proxy" -f ~/.ssh/id_ed25519_proxy

# Или классический RSA (если Ed25519 не поддерживается)
ssh-keygen -t rsa -b 4096 -C "github-actions-proxy" -f ~/.ssh/id_rsa_proxy
```

**При создании ключа:**
- Нажмите Enter для сохранения в предложенном месте
- Можно оставить пароль пустым для автоматизации (нажать Enter дважды)
- Или установить пароль для дополнительной безопасности

**Добавьте ключ в SSH-agent (опционально, для удобства):**
```bash
# Запустите ssh-agent
eval "$(ssh-agent -s)"

# Для macOS Monterey (12.0) и новее
echo "Host *
  AddKeysToAgent yes
  UseKeychain yes
  IdentityFile ~/.ssh/id_ed25519_proxy" >> ~/.ssh/config

# Добавьте ключ в agent
ssh-add --apple-use-keychain ~/.ssh/id_ed25519_proxy
```

**Скопируйте публичный ключ на сервер:**
```bash
# Способ 1: Используя ssh-copy-id (рекомендуется)
ssh-copy-id -i ~/.ssh/id_ed25519_proxy.pub username@your-server-ip

# Способ 2: Вручную
# Сначала скопируйте публичный ключ в буфер обмена
cat ~/.ssh/id_ed25519_proxy.pub | pbcopy

# Затем подключитесь к серверу
ssh username@your-server-ip

# На сервере добавьте ключ
mkdir -p ~/.ssh
chmod 700 ~/.ssh
echo "ВСТАВЬТЕ_КЛЮЧ_ИЗ_БУФЕРА" >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
```

**Проверьте подключение:**
```bash
ssh -i ~/.ssh/id_ed25519_proxy username@your-server-ip
# Должно подключиться без запроса пароля
```

### 2. Добавьте секреты в GitHub

#### Получение приватного ключа для GitHub Actions:

**На macOS - скопируйте приватный ключ в буфер:**
```bash
# Для Ed25519
cat ~/.ssh/id_ed25519_proxy | pbcopy

# Или для RSA
cat ~/.ssh/id_rsa_proxy | pbcopy

# Ключ теперь в буфере обмена, готов для вставки
```

**Альтернативный способ - отобразить в терминале:**
```bash
# Откройте ключ в текстовом редакторе
cat ~/.ssh/id_ed25519_proxy
# Выделите всё от -----BEGIN до -----END, включая эти строки
```

#### Добавление в GitHub:

1. Перейдите в ваш репозиторий на GitHub
2. Settings → Secrets and variables → Actions
3. Нажмите "New repository secret"
4. Добавьте каждый секрет:

| Секрет | Значение | Описание |
|--------|----------|----------|
| `SERVER_HOST` | `your.server.ip` | IP адрес или домен сервера |
| `SERVER_USER` | `your_username` | Имя пользователя на сервере |
| `LETSENCRYPT_EMAIL` | `your@email.com` | Email для Let's Encrypt сертификатов |
| `SERVER_SSH_KEY` | `содержимое приватного ключа` | Приватный SSH ключ (из буфера обмена) |
| `SERVER_PORT` | `22` | SSH порт (опционально) |
| `SERVER_PATH` | `~/proxy` | Путь к проекту на сервере (опционально) |

⚠️ **Важно:** Для `SERVER_SSH_KEY` вставьте содержимое из буфера (Cmd+V) - это весь приватный ключ вместе с -----BEGIN и -----END.

### 3. Workflow

После настройки, каждый push в `main`/`master` ветку автоматически:
1. Создаст резервную копию
2. Обновит конфигурацию
3. Применит изменения
4. Проверит статус

## 🎛 Управление

### Основные команды

```bash
# Просмотр статуса
cd ~/proxy/docker && docker-compose ps

# Просмотр логов
docker-compose logs -f nginx-proxy-manager

# Перезапуск
docker-compose restart

# Остановка
docker-compose down

# Обновление
docker-compose pull && docker-compose up -d
```

### Скрипты управления

| Скрипт | Описание |
|--------|----------|
| `scripts/deploy.sh` | Деплой с проверками и бэкапом |
| `scripts/backup.sh` | Создание резервной копии |
| `scripts/restore.sh` | Восстановление из бэкапа |
| `scripts/init-server.sh` | Первоначальная настройка |

## 🌐 Добавление сервисов

### Через веб-интерфейс

1. Откройте админ-панель NPM
2. Перейдите в **Proxy Hosts** → **Add Proxy Host**
3. Настройте:
   - **Domain Names**: `app.yourdomain.com`
   - **Forward Hostname**: имя контейнера (например, `quorum`)
   - **Forward Port**: порт приложения (например, `8545`)
   - **SSL**: включите и выберите "Request a new SSL Certificate"

### Настройка приложений

В ваших приложениях обновите `docker-compose.yml`:

```yaml
services:
  your-app:
    container_name: your-app
    # Удалите ports, используйте только expose
    expose:
      - "8080"
    networks:
      - web

networks:
  web:
    external: true
```

### Примеры конфигураций

<details>
<summary><b>Example App</b></summary>

```yaml
services:
  app:
    container_name: my-app
    expose:
      - "8080"
      - "8081"
    networks:
      - web
    environment:
      - VIRTUAL_HOST=app.yourdomain.com
```
</details>

<details>
<summary><b>n8n</b></summary>

```yaml
services:
  n8n:
    image: n8nio/n8n
    container_name: n8n
    expose:
      - "5678"
    networks:
      - web
    environment:
      - N8N_HOST=n8n.yourdomain.com
      - N8N_PROTOCOL=https
      - WEBHOOK_URL=https://n8n.yourdomain.com/
```
</details>

## 💾 Резервное копирование

### Автоматические бэкапы

Настроены ежедневно в 3:00 AM через cron. Хранятся последние 10 копий.

### Ручное создание бэкапа

```bash
~/proxy/scripts/backup.sh
```

### Восстановление

```bash
~/proxy/scripts/restore.sh
# Выберите бэкап из списка
```

### Структура бэкапа

Бэкап включает:
- Конфигурацию NPM (`data/`)
- SSL сертификаты (`letsencrypt/`)
- База данных (`mysql/` + SQL дамп)
- Переменные окружения (`.env`)
- Docker конфигурация (`docker-compose.yml`)

## 🔒 Безопасность

### Firewall (ufw)

```bash
# Проверка статуса
sudo ufw status

# Базовые правила (уже настроены в init-server.sh)
sudo ufw allow 22/tcp   # SSH
sudo ufw allow 80/tcp   # HTTP
sudo ufw allow 443/tcp  # HTTPS
sudo ufw allow 81/tcp   # NPM Admin

# Закрыть админ-панель после настройки
sudo ufw delete allow 81/tcp
```

### SSL/TLS

- Автоматическое получение сертификатов Let's Encrypt
- Автоматическое обновление сертификатов
- Поддержка wildcard сертификатов (требует DNS challenge)
- HTTP → HTTPS редирект

### Access Lists

В NPM можно создать Access Lists для ограничения доступа:
1. Access Lists → Add Access List
2. Настройте разрешенные IP или требуйте аутентификацию
3. Примените к нужным Proxy Hosts

## 🐛 Решение проблем

### Порт 80/443 уже занят

```bash
# Найти процесс
sudo netstat -tulpn | grep -E ':80|:443'
sudo lsof -i :80

# Остановить конфликтующий сервис
sudo systemctl stop apache2  # или nginx
sudo systemctl disable apache2
```

### Сеть 'web' не найдена

```bash
docker network create web
cd ~/proxy/docker && docker-compose up -d
```

### Сброс пароля админа

```bash
cd ~/proxy/docker
docker exec -it nginx-proxy-manager sqlite3 /data/database.sqlite

# В SQLite:
UPDATE user SET is_deleted=0 WHERE email='admin@example.com';
.quit
```

### Проверка логов

```bash
# Все логи
docker-compose logs

# Только NPM
docker logs nginx-proxy-manager

# Только БД
docker logs nginx-proxy-manager-db

# В реальном времени
docker-compose logs -f --tail=100
```

### Нет доступа к админ-панели

1. Проверьте firewall: `sudo ufw status`
2. Проверьте контейнер: `docker ps | grep nginx-proxy-manager`
3. Проверьте логи: `docker logs nginx-proxy-manager`
4. Проверьте порт: `curl http://localhost:81`

## 📚 Дополнительная документация

- [Расширенная конфигурация](docs/ADVANCED.md)
- [Настройка мониторинга](docs/MONITORING.md)
- [Миграция с другого сервера](docs/MIGRATION.md)
- [API и автоматизация](docs/API.md)

## 🤝 Contributing

Приветствуются Pull Requests! Пожалуйста:

1. Форкните репозиторий
2. Создайте feature ветку (`git checkout -b feature/AmazingFeature`)
3. Закоммитьте изменения (`git commit -m 'Add AmazingFeature'`)
4. Запушьте ветку (`git push origin feature/AmazingFeature`)
5. Откройте Pull Request

## 📝 Лицензия

MIT License - см. файл [LICENSE](LICENSE)

## 🔑 Управление SSH ключами на macOS

### Полезные команды

```bash
# Посмотреть все SSH ключи
ls -la ~/.ssh/

# Проверить, какой ключ используется для сервера
ssh -vT username@server-ip

# Скопировать ключ в буфер macOS
cat ~/.ssh/id_ed25519_proxy | pbcopy

# Посмотреть fingerprint ключа
ssh-keygen -lf ~/.ssh/id_ed25519_proxy.pub

# Проверить, какие ключи загружены в ssh-agent
ssh-add -l

# Удалить все ключи из ssh-agent
ssh-add -D

# Добавить ключ в Keychain macOS
ssh-add --apple-use-keychain ~/.ssh/id_ed25519_proxy
```

### Организация ключей

Рекомендуемая структура именования:
```
~/.ssh/
├── id_ed25519         # Основной личный ключ
├── id_ed25519.pub     # Публичный ключ
├── id_ed25519_proxy   # Ключ для Nginx Proxy Manager
├── id_ed25519_proxy.pub # Публичный ключ
├── id_ed25519_work    # Рабочий ключ
└── config             # Конфигурация SSH
```

### SSH Config для удобства

Создайте или отредактируйте `~/.ssh/config`:

```bash
# Настройка для сервера с Nginx Proxy Manager
Host proxy-server
    HostName your.server.ip
    User your_username
    IdentityFile ~/.ssh/id_ed25519_proxy
    AddKeysToAgent yes
    UseKeychain yes

# Теперь можно подключаться так:
# ssh proxy-server
```

## 🆘 Поддержка

- [Создать Issue](https://github.com/smargelov/server-proxy/issues)
- [Документация NPM](https://nginxproxymanager.com/guide/)
- [Docker документация](https://docs.docker.com/)

## 📊 Статус

- ✅ Production Ready
- 🔄 Автоматический деплой настроен
- 💾 Автоматические бэкапы работают
- 🔒 SSL сертификаты настроены

---

Made with ❤️ for reliable proxy management
