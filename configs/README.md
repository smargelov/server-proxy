# Конфигурационные файлы

Эта директория предназначена для хранения дополнительных конфигурационных файлов, которые могут понадобиться для кастомизации Nginx Proxy Manager.

## Возможные файлы

### custom-nginx.conf
Пользовательские настройки Nginx, которые будут применяться глобально.

### ssl-options.conf
Дополнительные настройки SSL/TLS для усиления безопасности.

### rate-limit.conf
Настройки для ограничения количества запросов.

## Применение конфигураций

Файлы из этой директории можно подключить в NPM через веб-интерфейс в разделе "Advanced" при настройке proxy хостов.

## Примеры

### Усиленная безопасность SSL

```nginx
# ssl-options.conf
ssl_protocols TLSv1.2 TLSv1.3;
ssl_ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384;
ssl_prefer_server_ciphers off;
ssl_session_timeout 1d;
ssl_session_cache shared:SSL:10m;
ssl_session_tickets off;
ssl_stapling on;
ssl_stapling_verify on;
add_header Strict-Transport-Security "max-age=63072000" always;
```

### WebSocket поддержка

```nginx
# websocket.conf
proxy_http_version 1.1;
proxy_set_header Upgrade $http_upgrade;
proxy_set_header Connection "upgrade";
proxy_set_header Host $host;
proxy_set_header X-Real-IP $remote_addr;
proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
proxy_set_header X-Forwarded-Proto $scheme;
proxy_read_timeout 86400;
```

### Защита от DDoS

```nginx
# rate-limit.conf
limit_req_zone $binary_remote_addr zone=general:10m rate=10r/s;
limit_req_zone $binary_remote_addr zone=login:10m rate=5r/m;
limit_conn_zone $binary_remote_addr zone=addr:10m;

# В location блоке:
# limit_req zone=general burst=20 nodelay;
# limit_conn addr 10;
```
