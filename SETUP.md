# 🚀 Инструкция по настройке Server Proxy

> ⚠️ **Для frontend-разработчиков:** NPM в этом документе = **Nginx Proxy Manager**, не Node Package Manager!

Этот документ поможет вам настроить проект для вашего сервера.

## 📝 Что нужно изменить перед использованием

### 1. Форкните или клонируйте репозиторий

```bash
# Создайте свой репозиторий на GitHub
# Затем клонируйте локально
git clone https://github.com/yourusername/server-proxy
cd server-proxy
```

### 2. Обновите конфигурацию

#### В файле `docker/.env.example`:
- `SERVER_USER` - замените на ваше имя пользователя на сервере
- `SERVER_HOST` - IP адрес или домен вашего сервера
- `SERVER_PATH` - путь где будет располагаться проект (по умолчанию `~/proxy`)

#### В файле `README.md`:
- Замените `yourusername` на ваше имя пользователя GitHub
- Обновите примеры команд с вашими данными
- Добавьте информацию о ваших сервисах

#### В файле `LICENSE`:
- Замените `[Your Name]` на ваше имя

### 3. Настройте GitHub Secrets

#### 🆘 SSH ключи на macOS

**Создание SSH ключа:**
```bash
# 1. Проверьте, есть ли уже ключи
ls -la ~/.ssh/

# 2. Создайте новый ключ для этого проекта
ssh-keygen -t ed25519 -C "proxy-deploy" -f ~/.ssh/id_ed25519_proxy
# Нажмите Enter дважды (без пароля для автоматизации)

# 3. Скопируйте ПУБЛИЧНЫЙ ключ на сервер
ssh-copy-id -i ~/.ssh/id_ed25519_proxy.pub your_username@your_server_ip

# 4. Проверьте подключение
ssh -i ~/.ssh/id_ed25519_proxy your_username@your_server_ip
# Должно зайти без пароля
exit

# 5. Скопируйте ПРИВАТНЫЙ ключ для GitHub
cat ~/.ssh/id_ed25519_proxy | pbcopy
echo "✅ Приватный ключ скопирован в буфер обмена!"
```

#### 🔐 Добавление секретов в GitHub:

1. Откройте ваш репозиторий на GitHub
2. Перейдите: **Settings** → **Secrets and variables** → **Actions**
3. Нажмите **"New repository secret"**
4. Добавьте каждый секрет:

| Название секрета | Где взять значение | Пример |
|-----------------|-------------------|--------|
| `SERVER_HOST` | IP вашего сервера | `165.227.123.45` |
| `SERVER_USER` | Имя пользователя на сервере | `john` |
| `LETSENCRYPT_EMAIL` | Ваш email | `admin@yourdomain.com` |
| `SERVER_SSH_KEY` | **Cmd+V** (из буфера) | `-----BEGIN OPENSSH...` |
| `SERVER_PORT` | SSH порт (опционально) | `22` |
| `SERVER_PATH` | Путь на сервере (опционально) | `~/proxy` |

⚠️ **ВАЖНО для `SERVER_SSH_KEY`:**
- Ключ уже в буфере обмена после команды `pbcopy`
- Просто вставьте (Cmd+V) в поле "Secret"
- Ключ должен начинаться с `-----BEGIN` и заканчиваться `-----END`

### 4. Первоначальная установка на сервере

```bash
# Подключитесь к серверу
ssh your_username@your_server_ip

# Клонируйте ваш репозиторий
git clone https://github.com/yourusername/server-proxy ~/proxy
cd ~/proxy

# Настройте переменные окружения
cd docker
cp .env.example .env
nano .env  # Отредактируйте под ваши нужды

# Важно! Установите переменную SERVER_USER
echo "SERVER_USER=$USER" >> .env

# Запустите установку
cd ..
chmod +x scripts/init-server.sh
./scripts/init-server.sh
```

### 5. Настройка для разных провайдеров

#### DigitalOcean
```bash
# Обычно пользователь root или созданный вами
SERVER_USER=root  # или ваш пользователь
SERVER_HOST=your.droplet.ip
```

#### AWS EC2
```bash
# Обычно пользователь ubuntu или ec2-user
SERVER_USER=ubuntu
SERVER_HOST=ec2-xx-xx-xx-xx.compute.amazonaws.com
```

#### Hetzner
```bash
SERVER_USER=root  # или ваш пользователь
SERVER_HOST=your.server.ip
```

#### Собственный сервер
```bash
SERVER_USER=your_username
SERVER_HOST=your.server.domain
```

## 🤖 Полностью автоматическая установка

Проект поддерживает полностью автоматическую установку на чистый сервер!

### Как это работает:

1. **Настройте GitHub Secrets** (см. выше)
2. **Сделайте первый push** в main/master ветку
3. **GitHub Actions автоматически:**
   - Подключится к серверу
   - Обнаружит, что это первая установка
   - Запустит `auto-install.sh`
   - Установит Docker и Docker Compose
   - Настроит firewall
   - Сгенерирует безопасные пароли
   - Запустит Nginx Proxy Manager

### Что делает auto-install.sh:

- ✅ Устанавливает Docker и Docker Compose
- ✅ Создает Docker сеть `web`
- ✅ Настраивает firewall (ufw)
- ✅ Генерирует безопасные пароли (25 символов)
- ✅ Сохраняет пароли в `~/proxy/.credentials`
- ✅ Создает systemd сервис
- ✅ Настраивает автоматические бэкапы (cron)
- ✅ Запускает все контейнеры

### Требования для автоматической установки:

1. **Сервер должен быть доступен по SSH**
2. **Пользователь должен иметь sudo права**
3. **Настроены GitHub Secrets**

## 🔧 Переменные окружения

Все переменные, которые можно настроить:

| Переменная | По умолчанию | Описание | Обязательная |
|------------|--------------|----------|--------------|
| `SERVER_USER` | текущий пользователь | Имя пользователя на сервере | ✅ |
| `SERVER_HOST` | - | IP или домен сервера | ✅ |
| `LETSENCRYPT_EMAIL` | `admin@example.com` | Email для SSL сертификатов | ✅ |
| `SERVER_PATH` | `~/proxy` | Путь к проекту | ❌ |
| `PROXY_DIR` | `~/proxy` | Директория проекта | ❌ |
| `ADMIN_PORT` | 81 | Порт админ-панели NPM | ❌ |
| `DB_USER` | npm | Пользователь БД | ❌ |
| `DB_NAME` | npm | Имя БД | ❌ |
| `DB_PASSWORD` | - | Пароль БД (генерируется) | Авто |
| `MYSQL_ROOT_PASSWORD` | - | Root пароль MySQL (генерируется) | Авто |

## 📋 Чеклист настройки

- [ ] Форкнул/клонировал репозиторий
- [ ] Обновил `docker/.env.example` с моими данными
- [ ] Обновил README.md
- [ ] Обновил LICENSE
- [ ] Настроил GitHub Secrets
- [ ] Создал SSH ключ для GitHub Actions
- [ ] Запустил init-server.sh на сервере
- [ ] Настроил .env файл на сервере
- [ ] Запустил docker-compose
- [ ] Изменил стандартный пароль в админ-панели
- [ ] Настроил первый proxy host

## 🚨 Частые проблемы

### Ошибка: "Этот скрипт должен запускаться от пользователя..."

**Решение:** Установите переменную SERVER_USER:
```bash
export SERVER_USER=$USER
# или добавьте в .env файл
echo "SERVER_USER=$USER" >> docker/.env
```

### Ошибка: "network web not found"

**Решение:** Создайте сеть:
```bash
docker network create web
```

### GitHub Actions не может подключиться

**Решение:** Проверьте:
1. SSH ключ корректно добавлен в GitHub Secrets
2. Пользователь существует на сервере
3. SSH ключ добавлен в `~/.ssh/authorized_keys` на сервере

### Ошибка с SSH ключом на macOS

**Проблема:** "Permission denied (publickey)"

**Решение:**
```bash
# Проверьте права на ключ
ls -la ~/.ssh/id_ed25519_proxy
# Должно быть: -rw------- (600)

# Если нет, исправьте:
chmod 600 ~/.ssh/id_ed25519_proxy

# Проверьте подключение с отладкой:
ssh -vvv -i ~/.ssh/id_ed25519_proxy username@server-ip
```

**Проблема:** "Ключ скопировался неправильно в GitHub"

**Проверка:**
```bash
# Покажите первые и последние строки ключа:
head -n 1 ~/.ssh/id_ed25519_proxy
tail -n 1 ~/.ssh/id_ed25519_proxy

# Должно быть:
# -----BEGIN OPENSSH PRIVATE KEY-----
# -----END OPENSSH PRIVATE KEY-----
```

**Проблема:** "ssh-copy-id: command not found" на macOS

**Решение:**
```bash
# Установите через Homebrew:
brew install ssh-copy-id

# Или скопируйте ключ вручную:
cat ~/.ssh/id_ed25519_proxy.pub | ssh username@server-ip 'cat >> ~/.ssh/authorized_keys'
```

### Не могу зайти в админ-панель

**Решение:** Проверьте:
1. Порт 81 открыт в firewall: `sudo ufw allow 81`
2. Контейнер запущен: `docker ps | grep nginx-proxy-manager`
3. Логи: `docker logs nginx-proxy-manager`

## 📚 Дополнительные ресурсы

- [Nginx Proxy Manager Documentation](https://nginxproxymanager.com/guide/)
- [Docker Compose Documentation](https://docs.docker.com/compose/)
- [GitHub Actions Documentation](https://docs.github.com/en/actions)

---

После настройки проекта вы можете удалить этот файл или оставить для справки.
