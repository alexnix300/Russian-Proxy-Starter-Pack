# Настройка системного прокси на macOS

Все HTTP/HTTPS запросы с macOS (терминал, браузеры, приложения) будут
проходить через удалённый прокси-сервер для обхода блокировок.

## Архитектура

```
macOS (Клиент)                             Прокси-сервер (Ubuntu)
┌──────────────────────────┐               ┌────────────────────────┐
│  Терминал (curl, npm...) │               │                        │
│  Браузеры (Safari, etc.) │──Wi-Fi/Eth──▶ │  Squid (порт 3128)     │──▶ Интернет
│  Все приложения          │               │                        │
└──────────────────────────┘               └────────────────────────┘
```

---

## Часть 1: Настройка Squid на прокси-сервере

> Если прокси уже настроен — переходи к Части 2.

### 1.1 Подключись к серверу

```bash
ssh root@PROXY_SERVER_IP
```

### 1.2 Установи Squid

```bash
sudo apt update && sudo apt install -y squid
```

### 1.3 Узнай внешний IP macOS

На macOS выполни:

```bash
curl -4 ifconfig.me
```

Запиши этот IP — он нужен для ACL.

### 1.4 Настрой Squid

Замени `MAC_MINI_IP` на внешний IP macOS:

```bash
MAC_MINI_IP="СЮДА_ВНЕШНИЙ_IP"

sudo bash -c "cat > /etc/squid/squid.conf << EOF
http_port 3128

acl mac_mini src $MAC_MINI_IP
http_access allow mac_mini
http_access deny all

access_log /var/log/squid/access.log
EOF"
```

### 1.5 Запусти и включи автозапуск

```bash
sudo systemctl restart squid
sudo systemctl enable squid
sudo systemctl status squid
```

### 1.6 Открой порт

```bash
sudo ufw allow 3128/tcp
```

---

## Часть 2: Системный прокси на macOS

### 2.1 Определи активные сетевые интерфейсы

```bash
networksetup -listallnetworkservices
```

Ты увидишь что-то вроде:

```
Wi-Fi
Ethernet
```

Названия могут отличаться — например `USB 10/100/1000 LAN` вместо `Ethernet`.
Запомни точные названия — они понадобятся ниже.

### 2.2 Настрой прокси для всех интерфейсов

Замени `PROXY_SERVER_IP` на реальный IP прокси-сервера.
Выполни для **каждого** активного интерфейса (Wi-Fi и Ethernet):

```bash
PROXY_HOST="PROXY_SERVER_IP"
PROXY_PORT="3128"

# === Wi-Fi ===
networksetup -setwebproxy "Wi-Fi" $PROXY_HOST $PROXY_PORT
networksetup -setsecurewebproxy "Wi-Fi" $PROXY_HOST $PROXY_PORT
networksetup -setwebproxystate "Wi-Fi" on
networksetup -setsecurewebproxystate "Wi-Fi" on

# === Ethernet ===
# (замени "Ethernet" на точное название из шага 2.1)
networksetup -setwebproxy "Ethernet" $PROXY_HOST $PROXY_PORT
networksetup -setsecurewebproxy "Ethernet" $PROXY_HOST $PROXY_PORT
networksetup -setwebproxystate "Ethernet" on
networksetup -setsecurewebproxystate "Ethernet" on
```

### 2.3 Настрой прокси для терминала

macOS системный прокси **не влияет** на терминальные команды (curl, git, npm, и т.д.).
Терминал использует переменные окружения. Добавь их в shell-профиль:

```bash
# Определи, какой shell используется
echo $SHELL
```

Если `/bin/zsh` (по умолчанию на macOS):

```bash
cat >> ~/.zshrc << 'PROXYEOF'

# Удалённый прокси
export HTTP_PROXY="http://PROXY_SERVER_IP:3128"
export HTTPS_PROXY="http://PROXY_SERVER_IP:3128"
export http_proxy="http://PROXY_SERVER_IP:3128"
export https_proxy="http://PROXY_SERVER_IP:3128"
export NO_PROXY="localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8"
export no_proxy="localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8"
PROXYEOF
```

**Важно:** Замени `PROXY_SERVER_IP` на реальный IP перед выполнением.

Примени изменения:

```bash
source ~/.zshrc
```

`NO_PROXY` исключает локальные адреса — без него запросы к `localhost` тоже пойдут
через прокси и сломают локальную разработку.

### 2.4 Проверь, что всё работает

```bash
# Терминал — должен показать IP прокси-сервера
curl https://httpbin.org/ip

# Прямая проверка через прокси
curl -x http://PROXY_SERVER_IP:3128 https://httpbin.org/ip

# Проверка OpenAI
curl https://api.openai.com/v1/models -H "Authorization: Bearer test" -I

# Проверка Anthropic (Claude)
curl https://api.anthropic.com/v1/messages \
  -H "x-api-key: test" \
  -H "anthropic-version: 2023-06-01" -I
```

Все ответы должны приходить без ошибок блокировки (403/451).
`httpbin.org/ip` должен показывать IP прокси-сервера.

---

## Часть 3: Прокси для GUI (System Settings)

Шаг 2.2 делает то же самое, но если хочешь через GUI:

1. **System Settings** → **Network**
2. Выбери **Wi-Fi** → **Details...** → **Proxies**
3. Включи **Web Proxy (HTTP)**: сервер `PROXY_SERVER_IP`, порт `3128`
4. Включи **Secure Web Proxy (HTTPS)**: сервер `PROXY_SERVER_IP`, порт `3128`
5. В поле **Bypass proxy settings for these Hosts & Domains** добавь:
   ```
   localhost, 127.0.0.1, *.local, 192.168.0.0/16, 10.0.0.0/8
   ```
6. **OK** → **Apply**
7. Повтори для **Ethernet**

---

## Часть 4: Динамический IP macOS

Если внешний IP macOS меняется, используй аутентификацию на Squid.

### На прокси-сервере:

```bash
sudo apt install -y apache2-utils

# Создай пользователя (введи пароль дважды)
sudo htpasswd -c /etc/squid/passwords proxy_user

# Обнови конфиг
sudo bash -c "cat > /etc/squid/squid.conf << 'EOF'
http_port 3128

auth_param basic program /usr/lib/squid/basic_ncsa_auth /etc/squid/passwords
auth_param basic realm Proxy
acl authenticated proxy_auth REQUIRED
http_access allow authenticated
http_access deny all

access_log /var/log/squid/access.log
EOF"

sudo systemctl restart squid
```

### На macOS:

Обнови все прокси-настройки, добавив логин и пароль:

**Терминал (`~/.zshrc`):**

```bash
export HTTP_PROXY="http://proxy_user:ПАРОЛЬ@PROXY_SERVER_IP:3128"
export HTTPS_PROXY="http://proxy_user:ПАРОЛЬ@PROXY_SERVER_IP:3128"
export http_proxy="http://proxy_user:ПАРОЛЬ@PROXY_SERVER_IP:3128"
export https_proxy="http://proxy_user:ПАРОЛЬ@PROXY_SERVER_IP:3128"
export NO_PROXY="localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8"
export no_proxy="localhost,127.0.0.1,*.local,192.168.0.0/16,10.0.0.0/8"
```

**System Settings (GUI):**

В настройках прокси для Wi-Fi/Ethernet включи галочку
**"Proxy server requires password"** и введи логин `proxy_user` и пароль.

**networksetup (CLI):**

```bash
PROXY_HOST="PROXY_SERVER_IP"
PROXY_PORT="3128"
PROXY_USER="proxy_user"
PROXY_PASS="ПАРОЛЬ"

# Wi-Fi
networksetup -setwebproxy "Wi-Fi" $PROXY_HOST $PROXY_PORT on $PROXY_USER $PROXY_PASS
networksetup -setsecurewebproxy "Wi-Fi" $PROXY_HOST $PROXY_PORT on $PROXY_USER $PROXY_PASS

# Ethernet
networksetup -setwebproxy "Ethernet" $PROXY_HOST $PROXY_PORT on $PROXY_USER $PROXY_PASS
networksetup -setsecurewebproxy "Ethernet" $PROXY_HOST $PROXY_PORT on $PROXY_USER $PROXY_PASS
```

---

## Часть 5: Быстрое включение/выключение прокси

Добавь алиасы в `~/.zshrc` для удобства:

```bash
cat >> ~/.zshrc << 'ALIASEOF'

# Быстрое управление прокси
proxy-on() {
  export HTTP_PROXY="http://PROXY_SERVER_IP:3128"
  export HTTPS_PROXY="http://PROXY_SERVER_IP:3128"
  export http_proxy="http://PROXY_SERVER_IP:3128"
  export https_proxy="http://PROXY_SERVER_IP:3128"
  networksetup -setwebproxystate "Wi-Fi" on
  networksetup -setsecurewebproxystate "Wi-Fi" on
  networksetup -setwebproxystate "Ethernet" on
  networksetup -setsecurewebproxystate "Ethernet" on
  echo "Прокси включён"
}

proxy-off() {
  unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy
  networksetup -setwebproxystate "Wi-Fi" off
  networksetup -setsecurewebproxystate "Wi-Fi" off
  networksetup -setwebproxystate "Ethernet" off
  networksetup -setsecurewebproxystate "Ethernet" off
  echo "Прокси выключен"
}

proxy-status() {
  echo "=== Переменные окружения ==="
  echo "HTTP_PROXY=$HTTP_PROXY"
  echo "HTTPS_PROXY=$HTTPS_PROXY"
  echo ""
  echo "=== Wi-Fi ==="
  networksetup -getwebproxy "Wi-Fi"
  networksetup -getsecurewebproxy "Wi-Fi"
  echo ""
  echo "=== Ethernet ==="
  networksetup -getwebproxy "Ethernet"
  networksetup -getsecurewebproxy "Ethernet"
  echo ""
  echo "=== Внешний IP ==="
  curl -s https://httpbin.org/ip
}
ALIASEOF

source ~/.zshrc
```

Замени `PROXY_SERVER_IP` на реальный IP (если используешь аутентификацию —
добавь `proxy_user:ПАРОЛЬ@` перед IP).

Использование:

```bash
proxy-on      # Включить прокси
proxy-off     # Выключить прокси
proxy-status  # Посмотреть текущий статус
```

---

## Часть 6: Диагностика

### Терминал не использует прокси

```bash
# Проверь переменные
echo $HTTP_PROXY
echo $HTTPS_PROXY

# Если пусто — source ~/.zshrc или открой новый терминал
```

### Браузер не использует прокси

```bash
# Проверь настройки системного прокси
networksetup -getwebproxy "Wi-Fi"
networksetup -getsecurewebproxy "Wi-Fi"

# Enabled: Yes, Server: PROXY_SERVER_IP, Port: 3128
```

### Прокси не подключается

```bash
# Проверь сетевое подключение к прокси
nc -zv PROXY_SERVER_IP 3128

# Должно вывести: Connection to PROXY_SERVER_IP port 3128 [tcp/*] succeeded!
```

### Squid отклоняет запросы

На прокси-сервере:

```bash
# Проверь логи
sudo tail -50 /var/log/squid/access.log

# Если видишь TCP_DENIED — внешний IP macOS не совпадает с ACL
# Узнай текущий IP macOS и обнови ACL
```

### Локальная разработка сломалась

Если `localhost:3000` не работает — проверь `NO_PROXY`:

```bash
echo $NO_PROXY
# Должен содержать: localhost,127.0.0.1
```

---

## Часть 7: Полный сброс (удаление всего)

Если что-то пошло не так и нужно начать с чистого листа — выполни всё ниже.
После этого macOS будет в том же состоянии, что и до настройки прокси.

### 7.1 Отключи системный прокси (macOS)

```bash
# Wi-Fi
networksetup -setwebproxystate "Wi-Fi" off
networksetup -setsecurewebproxystate "Wi-Fi" off
networksetup -setautoproxystate "Wi-Fi" off

# Ethernet (замени на точное название интерфейса)
networksetup -setwebproxystate "Ethernet" off
networksetup -setsecurewebproxystate "Ethernet" off
networksetup -setautoproxystate "Ethernet" off
```

Проверь, что отключилось:

```bash
networksetup -getwebproxy "Wi-Fi"
networksetup -getsecurewebproxy "Wi-Fi"
networksetup -getwebproxy "Ethernet"
networksetup -getsecurewebproxy "Ethernet"
# Все должны показывать Enabled: No
```

### 7.2 Удали переменные прокси из ~/.zshrc (macOS)

Открой `~/.zshrc` в редакторе и удали все строки, связанные с прокси:

```bash
nano ~/.zshrc
```

Удали следующие строки (и всё между ними):

```
# Удалённый прокси
export HTTP_PROXY=...
export HTTPS_PROXY=...
export http_proxy=...
export https_proxy=...
export NO_PROXY=...
export no_proxy=...
```

А также блоки функций `proxy-on`, `proxy-off`, `proxy-status` — всё что было
добавлено в Части 2.3 и Части 5.

Или автоматически (удалит строки с PROXY из `.zshrc`):

```bash
# Создай бэкап
cp ~/.zshrc ~/.zshrc.backup.$(date +%Y%m%d%H%M%S)

# Удали все строки с proxy (регистронезависимо) и функции
grep -iv 'proxy\|proxy-on\|proxy-off\|proxy-status' ~/.zshrc > ~/.zshrc.clean
mv ~/.zshrc.clean ~/.zshrc
```

**Важно:** Автоматическая очистка может удалить лишнее, если слово "proxy" встречается
в других настройках. Проверь результат:

```bash
cat ~/.zshrc
```

Если что-то удалилось лишнее — восстанови из бэкапа:

```bash
# Найди бэкап
ls ~/.zshrc.backup.*

# Восстанови
cp ~/.zshrc.backup.XXXXXXXX ~/.zshrc
```

### 7.3 Очисти переменные в текущей сессии терминала

```bash
unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy NO_PROXY no_proxy
source ~/.zshrc
```

### 7.4 Проверь, что прокси полностью удалён

```bash
# Переменные должны быть пустыми
echo "HTTP_PROXY=$HTTP_PROXY"
echo "HTTPS_PROXY=$HTTPS_PROXY"

# Внешний IP должен быть локальным (IP macOS)
curl https://httpbin.org/ip

# Системный прокси должен быть выключен
networksetup -getwebproxy "Wi-Fi"
networksetup -getsecurewebproxy "Wi-Fi"
```

### 7.5 (Опционально) Удали Squid на прокси-сервере

Если хочешь также убрать прокси-сервер:

```bash
ssh root@PROXY_SERVER_IP

sudo systemctl stop squid
sudo systemctl disable squid
sudo apt remove --purge -y squid
sudo rm -rf /etc/squid
sudo rm -rf /var/log/squid

# Закрой порт
sudo ufw deny 3128/tcp
```

### 7.6 Итоговая проверка

После всех шагов убедись:

```bash
# 1. Нет переменных прокси
env | grep -i proxy
# Должно быть пусто

# 2. Системный прокси выключен
networksetup -getwebproxy "Wi-Fi"
# Enabled: No

# 3. Внешний IP — локальный
curl https://httpbin.org/ip
# Должен показывать IP твоего провайдера, а не IP прокси

# 4. Интернет работает напрямую
curl -I https://google.com
# Должен вернуть HTTP/2 200 (или 301)
```

Если всё показывает правильные значения — macOS полностью очищен от прокси-настроек
и можно начинать настройку заново с Части 1.

---

## Чеклист

- [ ] Прокси-сервер: Squid установлен, запущен, порт 3128 открыт
- [ ] Прокси-сервер: ACL содержит IP macOS (или настроена аутентификация)
- [ ] macOS: `curl -x http://PROXY_SERVER_IP:3128 https://httpbin.org/ip` — показывает IP прокси-сервера
- [ ] macOS: Системный прокси настроен для Wi-Fi (`networksetup -getwebproxy "Wi-Fi"` → Enabled: Yes)
- [ ] macOS: Системный прокси настроен для Ethernet (`networksetup -getwebproxy "Ethernet"` → Enabled: Yes)
- [ ] macOS: Переменные в `~/.zshrc` (`echo $HTTPS_PROXY` → не пусто)
- [ ] macOS: `curl https://httpbin.org/ip` без флага `-x` — показывает IP прокси-сервера
- [ ] macOS: `NO_PROXY` содержит `localhost,127.0.0.1`
- [ ] macOS: Браузер Safari → https://httpbin.org/ip — показывает IP прокси-сервера
- [ ] macOS: `proxy-on` / `proxy-off` / `proxy-status` работают
