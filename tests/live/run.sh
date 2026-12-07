#!/bin/bash
# Проверка на НАСТОЯЩЕЙ Remnawave: ставит панель по официальной инструкции (docs.rw) и гоняет RemnaPilot.
# Запускается в GitHub Actions (.github/workflows/live.yml) на чистой машине. На своём сервере НЕ запускать:
# тест ставит и ломает панель в /opt/remnawave.
set -o pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RP="$ROOT/remnapilot.sh"
RW=/opt/remnawave
FAILS=0; PASSES=0

[[ -n "${CI:-}${RP_LIVE_FORCE:-}" ]] || { echo "Только для CI (или RP_LIVE_FORCE=1 на одноразовой машине)"; exit 1; }
[[ $EUID -eq 0 ]] || { echo "Нужен root"; exit 1; }
[[ -e "$RW/.env" && -z "${RP_LIVE_FORCE:-}" ]] && { echo "Панель уже установлена — тест её сломает. Выход."; exit 1; }

ok()   { printf '  \e[32m✔\e[0m %s\n' "$1"; PASSES=$((PASSES + 1)); }
bad()  { printf '  \e[31m✖ %s\e[0m\n' "$1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
has()  { if grep -qF -- "$2" <<< "$3"; then ok "$1"; else bad "$1 — нет «$2»"; printf '%s\n' "$3" | tail -25 | sed 's/^/      │ /'; fi; }
sec()  { printf '\n\e[1m▸ %s\e[0m\n' "$1"; }
plain() { sed -E 's/\x1b\[[0-9;]*[A-Za-z]//g' | tr -d '\r'; }
noerr() { # название, вывод — нет ошибок самого bash
  local e; e=$(grep -E "line [0-9]+:|command not found|syntax error|unbound variable|bad substitution" <<< "$2")
  if [[ -z "$e" ]]; then ok "$1: без ошибок bash"; else bad "$1: ошибки bash"; printf '%s\n' "$e" | head -5 | sed 's/^/      │ /'; fi
}
rw()   { bash "$RP" "$@" 2>&1 | plain; }
F="$(mktemp)"; awk '/^# ---------- старт/{exit} {print}' "$RP" > "$F"
fn()   { bash -c 'source "'"$F"'"; RW_DIR='"$RW"'; JOURNAL=/var/log/remnapilot.log; '"$1" 2>&1 | plain; }
psql_q() { docker exec remnawave-db psql -U postgres -d postgres -tAc "$1" 2>&1; }
panel_up() { # ждёт, пока контейнер панели здоров (healthcheck образа), до 3 минут
  local i st; for i in $(seq 1 60); do
    st=$(docker inspect -f '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{end}}' remnawave 2>/dev/null)
    [[ "$st" == "running healthy" ]] && return 0
    sleep 3
  done; echo "      │ состояние панели: $st"; return 1
}
envv() { grep -m1 "^$1=" "$RW/.env" | cut -d= -f2- | tr -d '"'; }

# ─────────────────────────────────────────────────────────────
sec "Установка панели через RemnaPilot (Панель → Установить панель)"
mkdir -p /etc/rw; touch "$HOME/.rw-nocmd"
# домены не существуют → RemnaPilot предупредит и спросит (y); веб-сервер 1 = nginx;
# Let's Encrypt для .test не выпустит → на «другой способ?» отвечаем 0 — панель остаётся с временным сертификатом
out=$(printf 'panel.rp-live.test\nsub.rp-live.test\ny\n1\n0\n' | fn 'apply_ui; panel_install; echo "rc=$?"')
noerr "установка панели" "$out"
printf '%s\n' "$out" | grep -E '/7|✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "шаги установки 7/7" "7/7" "$out"
has "честно: сертификат не выпущен (домен .test)" "Сертификат Let's Encrypt не выпущен" "$out"
check "панель запустилась" panel_up
has "v2.14: администратор создан сам" "Администратор создан" "$out"
ADMU=$(sed -n 's/^Логин: //p' /root/remnawave-admin.txt 2>/dev/null); APASS=$(sed -n 's/^Пароль: //p' /root/remnawave-admin.txt 2>/dev/null)
check "…логин и пароль показаны в конце" '[[ -n "$ADMU" ]] && grep -q "Логин:  $ADMU" <<< "$out"'
check "…файл с паролем только для root" '[[ "$(stat -c %a /root/remnawave-admin.txt)" == 600 ]]'
check "…API-токен RemnaPilot создан" '[[ -s /etc/rw/api.token ]]'
check "nginx запущен" '[[ "$(docker inspect -f "{{.State.Status}}" remnawave-nginx 2>/dev/null)" == running ]]'
check "конфиг nginx правильный (nginx -t)" 'docker exec remnawave-nginx nginx -t >/dev/null 2>&1'
check "секреты случайные" '[[ "$(envv APP_SECRET)" =~ ^[0-9a-f]{128}$ ]]'
check "домены в .env" '[[ "$(envv FRONT_END_DOMAIN)" == panel.rp-live.test && "$(envv SUB_PUBLIC_DOMAIN)" == sub.rp-live.test ]]'
code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 --resolve panel.rp-live.test:443:127.0.0.1 https://panel.rp-live.test/)
check "панель открывается через nginx (HTTP $code)" '[[ "$code" =~ ^[23] ]]'
body=$(curl -sk --max-time 10 --resolve sub.rp-live.test:443:127.0.0.1 https://sub.rp-live.test/nonexistent-short-uuid)
code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 --resolve sub.rp-live.test:443:127.0.0.1 https://sub.rp-live.test/nonexistent-short-uuid)
echo "      │ подписка: HTTP $code · $(head -c 160 <<< "$body")"
check "домен подписки доходит до панели (не 502 и не ошибка nginx)" '[[ "$code" =~ ^[0-9]+$ && "$code" != 502 && "$code" != 000 ]] && ! grep -qi "<center>nginx" <<< "$body"'
code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 --resolve other.rp-live.test:443:127.0.0.1 https://other.rp-live.test/)
check "чужой домен отклоняется (ssl_reject_handshake)" '[[ "$code" == 000 ]]'
out=$(printf 'x\n\n1\n' | fn 'panel_install'); has "повторная установка — отказ" "Панель уже установлена" "$out"
docker ps --format '   {{.Names}}  {{.Image}}  {{.Status}}'
cd "$ROOT" || exit 1

# ─────────────────────────────────────────────────────────────
sec "Самопроверка и статус"
out=$(rw --selftest); noerr "selftest" "$out"; has "selftest видит Docker Compose" "docker compose" "$out"
printf '%s\n' "$out" | sed -n '1,40p' | sed 's/^/      │ /'
out=$(rw --check-updates); noerr "check-updates" "$out"
out=$(rw --cert-status); noerr "cert-status" "$out"
out=$(fn 'apply_ui; dps_refresh; status_box_full'); noerr "рамка статуса" "$out"
has "статус: панель работает" "работает" "$out"
printf '%s\n' "$out" | sed 's/^/      │ /'

# ─────────────────────────────────────────────────────────────
sec "Смена домена"
out=$(rw --dry-run --skip-cert new.rp-live.test); noerr "предпросмотр" "$out"
check "предпросмотр ничего не поменял" '[[ "$(envv FRONT_END_DOMAIN)" == panel.rp-live.test ]]'
# домена нет в DNS → RemnaPilot спросит «всё равно применить?» → отвечаем «y»
out=$(printf 'y\n' | rw --skip-cert new.rp-live.test); noerr "смена домена" "$out"
has "предупредил, что домена нет в DNS" "не найден в DNS" "$out"
check "FRONT_END_DOMAIN сменился" '[[ "$(envv FRONT_END_DOMAIN)" == new.rp-live.test ]]'
check "отдельный домен подписки не тронут" '[[ "$(envv SUB_PUBLIC_DOMAIN)" == sub.rp-live.test ]]'
check "nginx: server_name сменился" 'grep -q "server_name new.rp-live.test;" "$RW/nginx/nginx.conf"'
check "nginx после смены домена работает" 'docker exec remnawave-nginx nginx -t >/dev/null 2>&1'
check "панель работает после смены домена" panel_up
check "в журнале — успех" 'grep -q "| OK    | Смена домена$" /var/log/remnapilot.log'
check "предпросмотр записан в журнал как предпросмотр" 'grep -q "Предпросмотр смены домена" /var/log/remnapilot.log'
out=$(printf '1\n' | fn 'rollback'); noerr "откат домена" "$out"
check "откат вернул старый домен" '[[ "$(envv FRONT_END_DOMAIN)" == panel.rp-live.test ]]'
check "панель работает после отката" panel_up

# ─────────────────────────────────────────────────────────────
sec "Бэкап и восстановление базы"
psql_q "CREATE TABLE rp_live_marker(v text); INSERT INTO rp_live_marker VALUES ('до бэкапа');" >/dev/null
out=$(fn 'backup_db live'); noerr "бэкап" "$out"
dump=$(ls -1t "$RW"/backups/db-*-live.sql.gz 2>/dev/null | head -1)
check "дамп создан и не пустой" '[[ -s "$dump" ]] && (( $(zcat "$dump" | wc -l) > 100 ))'
zcat "$dump" > /tmp/dump.sql
check "в дампе есть данные панели" 'grep -q "rp_live_marker" /tmp/dump.sql'
psql_q "DROP TABLE rp_live_marker;" >/dev/null
check "маркер удалён перед восстановлением" '! psql_q "SELECT v FROM rp_live_marker" | grep -q "до бэкапа"'
out=$(printf 'YES\n' | fn "RESTORE_FILE='$dump' restore_db"); noerr "восстановление" "$out"
has "восстановление прошло" "База восстановлена" "$out"
check "данные вернулись из дампа" 'psql_q "SELECT v FROM rp_live_marker" | grep -q "до бэкапа"'
check "панель работает после восстановления" panel_up

head -c 3000 "$dump" > /tmp/broken.sql.gz
out=$(printf 'YES\n' | fn "RESTORE_FILE=/tmp/broken.sql.gz restore_db")
has "обрезанный дамп — понятная ошибка" "Дамп повреждён" "$out"
check "…и база не тронута" 'psql_q "SELECT v FROM rp_live_marker" | grep -q "до бэкапа"'

out=$(rw --backup); noerr "автобэкап" "$out"
arc=$(ls -1t "$RW"/backups/remnawave-*.tar.gz 2>/dev/null | head -1)
check "архив автобэкапа создан" '[[ -s "$arc" ]]'
list=$(tar -tzf "$arc" 2>&1)
check "в архиве дамп базы и .env" 'grep -q "\.sql\.gz$" <<< "$list" && grep -q "remnawave.env" <<< "$list"'

# ─────────────────────────────────────────────────────────────
sec "Обновление панели"
out=$(rw --update); rc=$?; noerr "обновление" "$out"
check "обновление прошло (код 0)" '[[ $rc == 0 ]]'
has "шаги с прогрессом" "4/4" "$out"
has "бэкап перед обновлением" "Бэкап БД" "$out"
check "панель работает после обновления" panel_up
printf '%s\n' "$out" | grep -E '/4|✔|✖' | sed 's/^/      │ /'

# ─────────────────────────────────────────────────────────────
sec "Понятные ошибки на настоящих сообщениях Docker"
cp -a "$RW/docker-compose.yml" /tmp/compose.good
sed -i -E 's~(image:[[:space:]]*["'"'"']?remnawave/backend:)[^"'"'"'[:space:]]+~\19.99.99-нет-такой~' "$RW/docker-compose.yml"
sed -i 's/9.99.99-нет-такой/9.99.99-does-not-exist/' "$RW/docker-compose.yml"
out=$(rw --update); rc=$?
check "несуществующая версия → ошибка" '[[ $rc != 0 ]]'
has "причина: такой версии образа нет" "такой версии образа нет" "$out"
has "подсказка, что делать" "Что делать:" "$out"
printf '%s\n' "$out" | grep -A4 '✖' | head -12 | sed 's/^/      │ /'
cp -a /tmp/compose.good "$RW/docker-compose.yml"
(cd "$RW" && docker compose up -d >/dev/null 2>&1)
check "панель вернулась после правильной версии" panel_up

cp -a "$RW/.env" /tmp/env.good
sed -i -E 's|^(DATABASE_URL="postgresql://postgres:)[^@]*(@.*)|\1wrong-password\2|' "$RW/.env"
out=$(rw --update); rc=$?
check "неверный пароль базы → панель не запустилась (код ≠ 0)" '[[ $rc != 0 ]]'
has "причина: пароль базы не совпадает" "пароль базы в .env не совпадает" "$out"
printf '%s\n' "$out" | grep -A4 '✖' | head -12 | sed 's/^/      │ /'
cp -a /tmp/env.good "$RW/.env"
(cd "$RW" && docker compose up -d --force-recreate >/dev/null 2>&1)
check "панель вернулась с правильным паролем" panel_up

# ─────────────────────────────────────────────────────────────
sec "Английский режим на настоящей панели"
out=$(RP_LANG=en bash "$RP" --update 2>&1 | plain); noerr "EN обновление" "$out"
left=$(perl -CSD -Mutf8 -ne 'print if /\p{Cyrillic}/' <<< "$out" | grep -v 'rp_live_marker\|до бэкапа' | sort -u)
check "в EN-выводе обновления нет русского" '[[ -z "$left" ]]'; [[ -n "$left" ]] && printf '%s\n' "$left" | head -10 | sed 's/^/      │ /'

# ─────────────────────────────────────────────────────────────
sec "Смена домена ноды (на настоящей базе)"
psql_q "INSERT INTO nodes (name, address, port) VALUES ('rp-live-node', 'old-node.rp-live.test', 2222);
        INSERT INTO hosts (remark, address, port, sni) VALUES ('rp-live-host', 'old-node.rp-live.test', 443, 'old-node.rp-live.test');" >/dev/null
n=$(psql_q "SELECT count(*) FROM nodes WHERE view_position <= (SELECT view_position FROM nodes WHERE name = 'rp-live-node')")
out=$(printf '%s\nnew-node.rp-live.test\ny\n' "$n" | fn 'apply_ui; node_domain_change; echo "rc=$?"'); noerr "смена домена ноды" "$out"
printf '%s\n' "$out" | grep -E '/3|✔|✖|⚠|→|rc=' | sed 's/^/      │ /'
check "адрес ноды сменился" '[[ "$(psql_q "SELECT address FROM nodes WHERE name = '"'"'rp-live-node'"'"'")" == new-node.rp-live.test ]]'
check "адрес и SNI хоста сменились" '[[ "$(psql_q "SELECT address || '"'"' '"'"' || sni FROM hosts WHERE remark = '"'"'rp-live-host'"'"'")" == "new-node.rp-live.test new-node.rp-live.test" ]]'
check "бэкап перед сменой сделан" 'ls "$RW"/backups/db-*-node-domain.sql.gz >/dev/null 2>&1'
check "панель работает после смены домена ноды" panel_up

sec "Firewall: список правил"
out=$(fn 'apply_ui; fw_rules'); noerr "список правил" "$out"; printf '%s\n' "$out" | head -12 | sed 's/^/      │ /'
has "список показывает порт панели" "443" "$out"

sec "Журнал"
out=$(fn 'apply_ui; journal_fmt all "" 30'); printf '%s\n' "$out" | sed 's/^/      │ /'
has "журнал по дням" "Сегодня," "$out"

# ─────────────────────────────────────────────────────────────
sec "v2.8: доступ к API (логин админа → токен)"
API="http://127.0.0.1:3000"; H=(-H "X-Forwarded-For: 127.0.0.1" -H "X-Forwarded-Proto: https" -H "Content-Type: application/json")
rm -f /etc/rw/api.token   # проверяем вход логином и паролем админа, созданного установкой
reg=$(curl -s "${H[@]}" -d "{\"username\":\"$ADMU\",\"password\":\"$APASS\"}" "$API/api/auth/login")
check "админ из установки входит через API" 'grep -q accessToken <<< "$reg"' || echo "      │ $reg" | head -c 300
out=$(printf '\n%s\nwrong-password\n' "$ADMU" | fn 'apply_ui; api_ready; echo "rc=$?"'); has "неверный пароль — понятно" "неверный логин или пароль" "$out"
out=$(printf '\n%s\n%s\n' "$ADMU" "$APASS" | fn 'apply_ui; api_ready; echo "rc=$?"'); noerr "api_ready" "$out"
has "токен создан и сохранён" "Доступ к API сохранён" "$out"
check "…файл токена только для root" '[[ "$(stat -c %a /etc/rw/api.token)" == 600 ]]'
out=$(fn 'api GET /api/keygen && echo "OK $API_CODE"'); has "API отвечает с сохранённым токеном" "OK 200" "$out"
out=$(fn 'api_ready; echo "rc=$?"'); has "повторно токен не спрашивает" "rc=0" "$out"
check "…и вопросов не было" '! grep -q "API-токен" <<< "$out"'

sec "v2.8: панель и нода на одном сервере"
out=$(printf '\n\n\n' | fn 'apply_ui; panel_node_local; echo "rc=$?"'); noerr "нода на сервере панели" "$out"
printf '%s\n' "$out" | grep -E '/4|✔|✖|⚠|rc=' | sed 's/^/      │ /'
check "контейнер remnanode запущен" '[[ "$(docker inspect -f "{{.State.Status}}" remnanode 2>/dev/null)" == running ]]'
check "в compose ноды есть NET_ADMIN" 'grep -q NET_ADMIN /opt/remnanode/docker-compose.yml'
gw=$(docker network inspect remnawave-network -f '{{range .IPAM.Config}}{{.Gateway}}{{end}}')
check "нода добавлена в панель с адресом шлюза ($gw)" '[[ -n "$gw" ]] && psql_q "SELECT address FROM nodes WHERE port = 2222" | grep -qx "$gw"'
has "панель подключилась к ноде" "Нода онлайн" "$out"
out=$(printf '\n' | fn 'apply_ui; panel_node_local; echo "rc=$?"'); has "повторно — нода уже стоит" "Нода на этом сервере уже стоит" "$out"

sec "v2.8: блокировка торрентов и рекламы (правила Xray через API)"
prof() { fn 'api GET /api/config-profiles >/dev/null; echo "$API_OUT"'; }
out=$(fn 'apply_ui; xr_toggle on torrent; echo "rc=$?"'); noerr "торренты вкл" "$out"; has "профили обновлены" "Обновлено профилей" "$out"
check "в профиле правило bittorrent → blackhole" 'prof | python3 -c "import json,sys; c=json.load(sys.stdin)[\"response\"][\"configProfiles\"][0][\"config\"]; r=c[\"routing\"][\"rules\"][0]; assert r[\"protocol\"]==[\"bittorrent\"]; assert any(o.get(\"protocol\")==\"blackhole\" and o.get(\"tag\")==r[\"outboundTag\"] for o in c[\"outbounds\"])"'
out=$(fn 'apply_ui; xr_toggle on ads; echo "rc=$?"'); has "реклама вкл" "Обновлено профилей" "$out"
out=$(fn 'xr_status torrent; xr_status ads'); check "статус: обе блокировки включены" '[[ "$(tr "\n" " " <<< "$out")" =~ ^[1-9]/[0-9]+\ [1-9]/[0-9]+ ]]'
out=$(fn 'apply_ui; xr_toggle off ads; xr_toggle off torrent; echo "rc=$?"'); has "выключены" "rc=0" "$out"
check "правил RemnaPilot в профилях не осталось" '! prof | grep -q "rp-torrent\|rp-ads"'
out=$(fn 'apply_ui; tb_plugin on; echo "rc=$?"'); noerr "Torrent Blocker" "$out"
printf '%s\n' "$out" | grep -E '✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "Torrent Blocker включён" "Torrent Blocker включён" "$out"
has "…плагин подключён к ноде" "плагин подключён" "$out"
has "…NET_ADMIN у ноды уже есть" "NET_ADMIN уже есть" "$out"
check "плагин RemnaPilot в базе" 'psql_q "SELECT count(*) FROM node_plugin WHERE name = '"'"'RemnaPilot'"'"'" | grep -qx 1'
out=$(fn 'tb_state'); has "состояние: вкл" "вкл" "$out"
out=$(fn 'apply_ui; tb_plugin off; tb_state'); has "выключен" "выкл" "$out"

sec "v2.8: закрыть вход в панель (nginx)"
cp -a "$RW/nginx/nginx.conf" /tmp/nginx.before-access
pc() { curl -sk -o /dev/null -w '%{http_code}' --max-time 10 --resolve panel.rp-live.test:443:127.0.0.1 "$@"; }
out=$(printf '203.0.113.7\n' | fn 'apply_ui; acc_ips_ask; echo "rc=$?"'); noerr "только IP" "$out"; has "закрыто по IP" "Вход в панель закрыт" "$out"
check "nginx принял конфиг" 'docker exec remnawave-nginx nginx -t >/dev/null 2>&1'
code=$(pc https://panel.rp-live.test/); check "чужому IP — 404 (HTTP $code)" '[[ "$code" == 404 ]]'
out=$(fn 'apply_ui; acc_key_new; echo "rc=$?"'); has "секретная ссылка" "Секретная ссылка: https://panel.rp-live.test/" "$out"
key=$(grep -m1 '^KEY=' /etc/rw/access.conf | cut -d= -f2)
code=$(pc "https://panel.rp-live.test/$key"); check "ссылка ставит куку и перекидывает в панель (HTTP $code)" '[[ "$code" == 302 ]]'
hdr=$(curl -sk -D - -o /dev/null --max-time 10 --resolve panel.rp-live.test:443:127.0.0.1 "https://panel.rp-live.test/$key")
check "…кука Secure, HttpOnly" 'grep -qi "set-cookie: rp_key=$key; Path=/; Max-Age=31536000; Secure; HttpOnly" <<< "$hdr"'
code=$(pc -H "Cookie: rp_key=$key" https://panel.rp-live.test/); check "с кукой панель открывается (HTTP $code)" '[[ "$code" =~ ^[23] ]]'
code=$(pc -H "Cookie: rp_key=wrong" https://panel.rp-live.test/); check "с чужой кукой — 404" '[[ "$code" == 404 ]]'
code=$(pc https://panel.rp-live.test/api/sub/nonexistent); body=$(curl -sk --max-time 10 --resolve panel.rp-live.test:443:127.0.0.1 https://panel.rp-live.test/api/sub/nonexistent)
check "подписка на домене панели доходит до панели (не страница nginx)" '! grep -qi "<center>nginx" <<< "$body"'
out=$(fn 'apply_ui; acc_off; echo "rc=$?"'); has "открыт для всех" "открыт для всех" "$out"
check "конфиг nginx вернулся как был" 'cmp -s "$RW/nginx/nginx.conf" /tmp/nginx.before-access'
code=$(pc https://panel.rp-live.test/); check "панель снова открывается (HTTP $code)" '[[ "$code" =~ ^[23] ]]'

sec "v2.8: защита от перебора пароля (nginx + fail2ban)"
out=$(fn 'apply_ui; bf_enable; echo "rc=$?"'); noerr "перебор" "$out"
printf '%s\n' "$out" | grep -E '/3|✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "включено" "rc=0" "$out"
check "nginx принял конфиг" 'docker exec remnawave-nginx nginx -t >/dev/null 2>&1'
check "каталог логов подключён к nginx" 'docker inspect -f "{{range .Mounts}}{{.Destination}} {{end}}" remnawave-nginx | grep -qw /var/log/rp'
codes=""; for i in $(seq 1 16); do codes+="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 --resolve panel.rp-live.test:443:127.0.0.1 -H 'Content-Type: application/json' -d '{"username":"rpadmin","password":"wrong"}' https://panel.rp-live.test/api/auth/login) "; done
echo "      │ коды: $codes"
check "неверный пароль доходит до панели (4xx, не 502)" 'grep -qE "(^| )4(0[0-3]) " <<< " $codes"'
check "после 10 попыток — 429" 'grep -q "429" <<< "$codes"'
check "попытки входа пишутся в лог" '[[ -s /var/log/remnawave-panel/auth.log ]]'
m=$(fail2ban-regex /var/log/remnawave-panel/auth.log /etc/fail2ban/filter.d/remnawave-panel.conf 2>&1 | grep -m1 -oE "Failregex: [0-9]+ total" | grep -oE "[0-9]+")
check "фильтр fail2ban узнаёт неудачные входы ($m)" '(( ${m:-0} >= 10 ))'
check "jail fail2ban запущен" 'fail2ban-client status remnawave-panel >/dev/null 2>&1'
out=$(fn 'apply_ui; bf_disable; echo "rc=$?"'); has "выключено" "Защита от перебора выключена" "$out"
check "nginx после выключения работает" 'docker exec remnawave-nginx nginx -t >/dev/null 2>&1'
check "jail удалён" '! fail2ban-client status remnawave-panel >/dev/null 2>&1'

sec "v2.8: страница подписки"
out=$(printf '\n' | fn 'apply_ui; subpage_install; echo "rc=$?"'); noerr "страница подписки" "$out"
printf '%s\n' "$out" | grep -E '/4|✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "установлена" "rc=0" "$out"
check "контейнер страницы подписки запущен" '[[ "$(docker inspect -f "{{.State.Status}}" remnawave-subscription-page 2>/dev/null)" == running ]]'
check "nginx: домен подписки → страница подписки" 'grep -q "proxy_pass http://remnawave-subscription-page:3010;" "$RW/nginx/nginx.conf"'
check "nginx принял конфиг" 'docker exec remnawave-nginx nginx -t >/dev/null 2>&1'
su=$(fn 'api POST /api/users "{\"username\":\"rpliveuser\",\"expireAt\":\"2030-01-01T00:00:00.000Z\"}" >/dev/null; jget "j[\"response\"][\"shortUuid\"]" <<< "$API_OUT"')
echo "      │ пользователь для проверки: ${su:-не создан}"
page=$(curl -sk --max-time 15 -A 'Mozilla/5.0' --resolve sub.rp-live.test:443:127.0.0.1 "https://sub.rp-live.test/$su")
check "страница подписки открывается по ссылке пользователя (HTML)" '[[ -n "$su" ]] && grep -qi "<html" <<< "$page"' || { head -c 300 <<< "$page" | sed 's/^/      │ /'; docker logs --tail 15 remnawave-subscription-page 2>&1 | sed 's/^/      │ /'; }
check "в .env страницы — токен API" 'grep -q "^REMNAWAVE_API_TOKEN=..*" "$RW/subscription/.env"'
out=$(printf 'y\n' | fn 'apply_ui; subpage_remove; echo "rc=$?"'); has "убрана" "Страница подписки убрана" "$out"
check "контейнер страницы удалён" '! docker ps -a --format "{{.Names}}" | grep -qx remnawave-subscription-page'
check "nginx снова отдаёт подписку из панели" 'grep -q "proxy_pass http://remnawave/api/sub/;" "$RW/nginx/nginx.conf" && docker exec remnawave-nginx nginx -t >/dev/null 2>&1'

sec "v2.8: переустановка панели с сохранением данных"
nodes_before=$(psql_q "SELECT count(*) FROM nodes")
out=$(printf '\ny\n' | fn 'apply_ui; panel_reinstall; echo "rc=$?"'); noerr "переустановка" "$out"
printf '%s\n' "$out" | grep -E '/5|✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "переустановлена" "Панель переустановлена" "$out"
check "панель работает" panel_up
check "данные на месте (маркер)" 'psql_q "SELECT v FROM rp_live_marker" | grep -q "до бэкапа"'
check "ноды на месте ($nodes_before)" '[[ "$(psql_q "SELECT count(*) FROM nodes")" == "$nodes_before" ]]'
out=$(fn 'api GET /api/keygen && echo "OK $API_CODE"'); has "API-токен работает после переустановки" "OK 200" "$out"
check "nginx работает" '[[ "$(docker inspect -f "{{.State.Status}}" remnawave-nginx 2>/dev/null)" == running ]]'

sec "v2.14: переустановка панели со сменой веб-сервера nginx → Caddy → nginx"
out=$(printf '2\ny\n' | fn 'apply_ui; panel_reinstall; echo "rc=$?"'); noerr "смена на Caddy" "$out"
printf '%s\n' "$out" | grep -E '/6|✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "переустановлена" "Панель переустановлена" "$out"
check "Caddy запущен, nginx панели удалён" '[[ "$(docker inspect -f "{{.State.Status}}" caddy 2>/dev/null)" == running ]] && ! docker ps -a --format "{{.Names}}" | grep -qx remnawave-nginx'
check "Caddyfile с доменами панели и подписки" 'grep -q "panel.rp-live.test" "$RW/caddy/Caddyfile" && grep -q "sub.rp-live.test" "$RW/caddy/Caddyfile"'
check "Caddy принял конфиг" 'docker exec caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null 2>&1'
check "старый nginx сохранён в копии" 'ls -d "$RW"/backups/reinstall-*/nginx >/dev/null 2>&1'
check "данные на месте" 'psql_q "SELECT v FROM rp_live_marker" | grep -q "до бэкапа"'
out=$(printf '2\ny\n' | fn 'apply_ui; panel_reinstall; echo "rc=$?"'); noerr "смена обратно на nginx" "$out"
has "переустановлена снова" "Панель переустановлена" "$out"
check "nginx снова работает, Caddy удалён" '[[ "$(docker inspect -f "{{.State.Status}}" remnawave-nginx 2>/dev/null)" == running ]] && ! docker ps -a --format "{{.Names}}" | grep -qx caddy'
check "nginx принял конфиг" 'docker exec remnawave-nginx nginx -t >/dev/null 2>&1'
code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 --resolve panel.rp-live.test:443:127.0.0.1 https://panel.rp-live.test/); check "панель открывается через nginx (HTTP $code)" '[[ "$code" =~ ^[23] ]]'
check "панель работает" panel_up

sec "v2.8: selfsteal на этом сервере"
out=$(printf '1\n1\nss.rp-live.test\n\n10\n2\n0\n' | fn 'apply_ui; selfsteal_install; echo "rc=$?"'); noerr "selfsteal" "$out"
printf '%s\n' "$out" | grep -E '/3|✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "Caddy работает" "Caddy работает" "$out"
check "контейнер selfsteal запущен" '[[ "$(docker inspect -f "{{.State.Status}}" selfsteal 2>/dev/null)" == running ]]'
check "сайт слушает только 127.0.0.1:9443" 'ss -ltnH "sport = :9443" | grep -q "127.0.0.1:9443" && ! ss -ltnH "sport = :9443" | grep -q "0.0.0.0:9443"'
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 http://127.0.0.1/ -H 'Host: ss.rp-live.test'); check "порт 80 перекидывает на https (HTTP $code)" '[[ "$code" == 301 || "$code" == 308 ]]'
check "сайт-заглушка — кофейня на русском" 'grep -q "кофе" /opt/selfsteal/html/index.html'
out=$(printf '1\n37\n' | fn 'apply_ui; selfsteal_site_change'); has "сайт сменён" "Стандартная страница nginx" "$out"
check "selfsteal отдаёт новый сайт сразу, без перезапуска" 'docker exec selfsteal cat /srv/index.html | grep -q "Welcome to nginx"'
out=$(printf '1\n127.0.0.1\n8445\n0\n' | fn 'apply_ui; ss_preview; echo "rc=$?"'); noerr "v2.17: просмотр на Caddy" "$out"
has "v2.17: Caddy принял порт просмотра" "Открыто: https://ss.rp-live.test:8445" "$out"
check "…в Caddyfile блок просмотра" 'grep -q "^https://ss.rp-live.test:8445 {" /opt/selfsteal/Caddyfile'
out=$(printf '1\n1\n' | fn 'apply_ui; ss_preview'); has "v2.17: Caddy — просмотр закрыт" "Просмотр закрыт" "$out"
check "…блок и правила убраны" '! grep -q rp-preview /opt/selfsteal/Caddyfile && ! iptables -S INPUT | grep -q rp-preview'
out=$(printf '1\n' | fn 'apply_ui; selfsteal_remove'); has "selfsteal удалён" "selfsteal удалён" "$out"
check "контейнер selfsteal удалён" '! docker ps -a --format "{{.Names}}" | grep -qx selfsteal'

sec "v2.14: selfsteal на nginx"
out=$(printf '1\n2\nss2.rp-live.test\n\n10\n1\n0\n' | fn 'apply_ui; selfsteal_install; echo "rc=$?"'); noerr "selfsteal nginx" "$out"
printf '%s\n' "$out" | grep -E '/3|✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "Nginx работает" "Nginx работает" "$out"
check "контейнер selfsteal на nginx" '[[ "$(docker inspect -f "{{.Config.Image}}" selfsteal 2>/dev/null)" == nginx:* ]]'
check "nginx принял конфиг" 'docker exec selfsteal nginx -t >/dev/null 2>&1'
check "сайт слушает только 127.0.0.1:9443" 'ss -ltnH "sport = :9443" | grep -q "127.0.0.1:9443" && ! ss -ltnH "sport = :9443" | grep -q "0.0.0.0:9443"'
page=$(curl -sk --max-time 5 --resolve ss2.rp-live.test:9443:127.0.0.1 https://ss2.rp-live.test:9443/)
check "сайт отдаётся по TLS (кофейня на английском)" 'grep -qi "coffee" <<< "$page"'
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 http://127.0.0.1/ -H 'Host: ss2.rp-live.test'); check "порт 80 перекидывает на https (HTTP $code)" '[[ "$code" == 301 ]]'
check "ACME-проверка доступна на 80" 'mkdir -p /opt/selfsteal/acme/.well-known/acme-challenge && echo tok > /opt/selfsteal/acme/.well-known/acme-challenge/t && [[ "$(curl -s --max-time 5 http://127.0.0.1/.well-known/acme-challenge/t -H "Host: ss2.rp-live.test")" == tok ]]'
check "хук продления для nginx" '[[ -x /etc/letsencrypt/renewal-hooks/deploy/rp-selfsteal.sh ]]'
out=$(printf '1\n25\n2\n' | fn 'apply_ui; selfsteal_site_change'); has "сайт сменён" "IT-студия" "$out"
check "nginx отдаёт новый сайт сразу" 'curl -sk --max-time 5 --resolve ss2.rp-live.test:9443:127.0.0.1 https://ss2.rp-live.test:9443/ | grep -q "веб- и мобильные"'
for pth in services cases team; do
  check "v2.19: раздел /$pth/ открывается (nginx)" 'curl -sk --max-time 5 --resolve ss2.rp-live.test:9443:127.0.0.1 https://ss2.rp-live.test:9443/$pth/ | grep -q "class=\"on\" href=\"/$pth/\""'
done
sec "v2.17: проверка «снаружи» и просмотр сайта только для своего IP"
grep -q " ss2.rp-live.test" /etc/hosts || echo "127.0.0.1 ss2.rp-live.test" >> /etc/hosts
out=$(printf '1\n' | fn 'apply_ui; ss_check_outside; echo "rc=$?"'); noerr "проверка снаружи" "$out"
printf '%s\n' "$out" | grep -E '✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "DNS проверен" "DNS: ss2.rp-live.test" "$out"
has "на 443 не тот сертификат — понятно, что поправить" "сертификат не для ss2.rp-live.test" "$out"
has "…и подсказан target" "target 127.0.0.1:9443" "$out"
check "…и вернула ошибку" '[[ "$out" != *rc=0* ]]'
out=$(printf '1\n127.0.0.1\n8444\n5\n' | fn 'apply_ui; ss_preview; echo "rc=$?"'); noerr "просмотр сайта" "$out"
printf '%s\n' "$out" | grep -E '✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "открыт" "Открыто: https://ss2.rp-live.test:8444" "$out"
check "порт 8444 открыт только для 127.0.0.1 (правила iptables)" 'iptables -S INPUT | grep -- "--comment rp-preview" | grep -q "127.0.0.1/32.*ACCEPT" && iptables -S INPUT | grep -- "--comment rp-preview" | grep -q "DROP"'
check "сайт виден на 8444" 'curl -sk --max-time 5 --resolve ss2.rp-live.test:8444:127.0.0.1 https://ss2.rp-live.test:8444/ | grep -qi "<html"'
check "закроется сам (таймер)" 'systemctl list-timers --all 2>/dev/null | grep -q rp-preview-close'
check "nginx принял конфиг" 'docker exec selfsteal nginx -t >/dev/null 2>&1'
out=$(fn 'apply_ui; ss_info local; echo "PV=$SI_PV IP=$SI_PVIP"'); has "состояние просмотра сохранено" "PV=8444 IP=127.0.0.1" "$out"
out=$(printf '1\n1\n' | fn 'apply_ui; ss_preview; echo "rc=$?"'); has "просмотр закрыт" "Просмотр закрыт" "$out"
check "правила убраны" '! iptables -S INPUT | grep -q rp-preview'
check "порт 8444 больше не слушается" '! ss -ltnH "sport = :8444" | grep -q .'
check "в nginx.conf следов нет, сайт на 9443 работает" '! grep -q rp-preview /opt/selfsteal/nginx.conf && curl -sk --max-time 5 --resolve ss2.rp-live.test:9443:127.0.0.1 https://ss2.rp-live.test:9443/ | grep -qi "<html"'
check "таймер убран" '! systemctl list-timers --all 2>/dev/null | grep -q rp-preview-close'
sed -i '/ ss2.rp-live.test$/d' /etc/hosts
out=$(printf '1\n' | fn 'apply_ui; selfsteal_remove'); has "selfsteal nginx удалён" "selfsteal удалён" "$out"
check "хук продления удалён" '[[ ! -e /etc/letsencrypt/renewal-hooks/deploy/rp-selfsteal.sh ]]'

sec "v2.15: сайт-заглушка через веб-сервер панели (панель + нода на одном сервере)"
out=$(printf '0\n0\n' | fn 'apply_ui; panel_selfsteal_up ss4.rp-live.test; echo "rc=$?"'); noerr "сайт через nginx панели" "$out"
printf '%s\n' "$out" | grep -E '✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "установлен" "rc=0" "$out"
check "nginx панели принял конфиг" 'docker exec remnawave-nginx nginx -t >/dev/null 2>&1'
check "каталог сайта смонтирован в nginx панели" 'docker exec remnawave-nginx test -s /opt/selfsteal/html/index.html'
page=$(curl -sk --max-time 5 --resolve ss4.rp-live.test:8443:127.0.0.1 https://ss4.rp-live.test:8443/)
check "сайт открывается на 127.0.0.1:8443" 'grep -qi "<html" <<< "$page" && ! grep -q "Welcome to nginx" <<< "$page"'
sub=$(basename "$(ls -d /opt/selfsteal/html/*/ 2>/dev/null | head -1)")
check "v2.19: у сайта есть разделы ($sub) и они открываются" '[[ -n "$sub" ]] && curl -sk --max-time 5 --resolve ss4.rp-live.test:8443:127.0.0.1 https://ss4.rp-live.test:8443/$sub/ | grep -q "class=\"on\" href=\"/$sub/\""'
check "порт 8443 — только 127.0.0.1" 'ss -ltnH "sport = :8443" | grep -q "127.0.0.1:8443" && ! ss -ltnH "sport = :8443" | grep -qE "(0\.0\.0\.0|\*|\[::\]):8443"'
code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 --resolve ss4.rp-live.test:443:127.0.0.1 https://ss4.rp-live.test/); check "на публичном 443 сайта нет (рукопожатие отклонено)" '[[ "$code" == 000 ]]'
code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 --resolve panel.rp-live.test:443:127.0.0.1 https://panel.rp-live.test/); check "панель работает как раньше (HTTP $code)" '[[ "$code" =~ ^[23] ]]'
out=$(fn 'apply_ui; remove_domains' <<< '0'); check "«Удалить старые домены» не предлагает домен сайта" '! grep -q "ss4.rp-live.test" <<< "$(sed -n "/СТАРЫЕ ДОМЕНЫ/,\$p" <<< "$out")"'
out=$(printf '1\n37\n' | fn 'apply_ui; selfsteal_site_change'); has "сайт сменён" "Стандартная страница nginx" "$out"
check "nginx панели отдаёт новый сайт сразу" 'curl -sk --max-time 5 --resolve ss4.rp-live.test:8443:127.0.0.1 https://ss4.rp-live.test:8443/ | grep -q "Welcome to nginx"'
out=$(fn 'apply_ui; selfsteal_menu' <<< '0'); has "в меню selfsteal — «веб-сервер панели»" "веб-сервер панели" "$out"
out=$(printf '1\n' | fn 'apply_ui; selfsteal_remove'); has "убран" "убран из веб-сервера панели" "$out"
check "блок и монтирование убраны" '! grep -q rp-selfsteal /opt/remnawave/nginx/nginx.conf && ! grep -q "/opt/selfsteal\|8443" /opt/remnawave/nginx/docker-compose.yml'
check "nginx панели работает" 'docker exec remnawave-nginx nginx -t >/dev/null 2>&1'
code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 --resolve panel.rp-live.test:443:127.0.0.1 https://panel.rp-live.test/); check "панель открывается (HTTP $code)" '[[ "$code" =~ ^[23] ]]'

sec "v2.9: Hysteria2 на ноде (сертификат, NET_ADMIN, /dev/shm)"
HD=hy.rp-live.test; mkdir -p /etc/letsencrypt/live/$HD
openssl req -x509 -nodes -newkey rsa:2048 -days 30 -subj "/CN=$HD" -keyout /etc/letsencrypt/live/$HD/privkey.pem -out /etc/letsencrypt/live/$HD/fullchain.pem >/dev/null 2>&1
out=$(printf '1\n%s\n' "$HD" | fn 'apply_ui; hy2_node_setup; echo "rc=$?"'); noerr "подготовка ноды" "$out"
printf '%s\n' "$out" | grep -E '/4|✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "нода готова" "rc=0" "$out"
has "сертификат уже был — не перевыпускается" "уже есть" "$out"
check "compose ноды: сертификат и /dev/shm" 'grep -q "/etc/letsencrypt/live/$HD/fullchain.pem:/var/lib/remnawave/configs/xray/ssl/cert.pem:ro" /opt/remnanode/docker-compose.yml && grep -q "/dev/shm:/dev/shm:rw" /opt/remnanode/docker-compose.yml'
check "NET_ADMIN один раз" '[[ "$(grep -c NET_ADMIN /opt/remnanode/docker-compose.yml)" == 1 ]]'
check "сертификат виден внутри ноды" 'docker exec remnanode test -s /var/lib/remnawave/configs/xray/ssl/cert.key'
check "хук продления перезапускает ноду" '[[ -x /etc/letsencrypt/renewal-hooks/deploy/restart-remnanode.sh ]] && grep -q "docker compose restart remnanode" /etc/letsencrypt/renewal-hooks/deploy/restart-remnanode.sh'
check "нода работает" '[[ "$(docker inspect -f "{{.State.Status}}" remnanode 2>/dev/null)" == running ]]'

sec "v2.13: переустановка ноды"
out=$(printf '1\n1\ny\n' | fn 'apply_ui; node_reinstall; echo "rc=$?"'); noerr "переустановка ноды" "$out"
has "нода переустановлена" "нода переустановлена" "$out"
check "нода работает" '[[ "$(docker inspect -f "{{.State.Status}}" remnanode 2>/dev/null)" == running ]]'
check "настройки сохранились (сертификат и NET_ADMIN в compose)" 'grep -q "cert.pem:ro" /opt/remnanode/docker-compose.yml && grep -q NET_ADMIN /opt/remnanode/docker-compose.yml'
for i in $(seq 1 20); do st=$(fn 'api GET /api/nodes >/dev/null; echo "$API_OUT"' | python3 -c 'import json,sys; print(" ".join(n["name"]+":"+str(n["isConnected"]) for n in json.load(sys.stdin)["response"]))'); grep -q "local:True" <<< "$st" && break; sleep 3; done
check "панель снова видит ноду" 'grep -q "local:True" <<< "$st"'

sec "v2.15: переустановка ноды на сервере с панелью — сайт через веб-сервер панели, потом убрать"
out=$(printf '1\n3\ny\nss3.rp-live.test\n0\n0\n' | fn 'apply_ui; node_reinstall; echo "rc=$?"'); noerr "переустановка с сайтом" "$out"
printf '%s\n' "$out" | grep -E '✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "нода переустановлена" "нода переустановлена" "$out"
has "панель здесь же — сайт через её веб-сервер" "отдаст её веб-сервер" "$out"
has "сайт-заглушка выбран случайно и подсказано, как сменить" "Сменить сайт-заглушку" "$out"
check "отдельного контейнера selfsteal нет" '! docker ps -a --format "{{.Names}}" | grep -qx selfsteal'
check "сайт на 127.0.0.1:8443" 'curl -sk --max-time 5 --resolve ss3.rp-live.test:8443:127.0.0.1 https://ss3.rp-live.test:8443/ | grep -qi "<html"'
out=$(printf '1\n1\ny\n' | fn 'apply_ui; node_reinstall; echo "rc=$?"'); has "повторно: показан «веб-сервер панели»" "веб-сервер панели" "$out"
check "…и сайт на месте" 'grep -q rp-selfsteal /opt/remnawave/nginx/nginx.conf'
out=$(printf '1\n4\ny\n' | fn 'apply_ui; node_reinstall; echo "rc=$?"'); has "сайт убран" "убран из веб-сервера панели" "$out"
check "блок и порт 8443 убраны" '! grep -q rp-selfsteal /opt/remnawave/nginx/nginx.conf && ! grep -q 8443 /opt/remnawave/nginx/docker-compose.yml'
check "nginx панели работает" 'docker exec remnawave-nginx nginx -t >/dev/null 2>&1'
check "нода работает" '[[ "$(docker inspect -f "{{.State.Status}}" remnanode 2>/dev/null)" == running ]]'

sec "v2.9: готовые профили Xray — всё в одном (Reality + XHTTP + Hysteria2)"
# SNI по умолчанию, домен ноды, порты 10443/18443 (443/tcp занят nginx панели), UDP 443; все ноды; хосты на домен ноды; порты не открывать
out=$(printf '\n%s\n10443\n18443\n\na\n\nn\n' "$HD" | fn 'apply_ui; xt_create combo; echo "rc=$?"'); noerr "профиль всё в одном" "$out"
printf '%s\n' "$out" | grep -E '/4|✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "создан" "rc=0" "$out"
profs=$(fn 'api GET /api/config-profiles >/dev/null; echo "$API_OUT"')
check "в панели профиль RP-Combo с тремя inbound" 'python3 -c "import json,sys; p=[x for x in json.load(sys.stdin)[\"response\"][\"configProfiles\"] if x[\"name\"]==\"RP-Combo\"][0]; assert sorted(i[\"tag\"] for i in p[\"inbounds\"])==[\"RP_HYSTERIA2\",\"RP_REALITY\",\"RP_XHTTP\"]" <<< "$profs"'
sq=$(fn 'api GET /api/internal-squads >/dev/null; echo "$API_OUT"')
check "inbound добавлены в сквад" 'python3 -c "import json,sys; s=json.load(sys.stdin)[\"response\"][\"internalSquads\"]; t=[i[\"tag\"] for x in s for i in x[\"inbounds\"]]; assert {\"RP_REALITY\",\"RP_XHTTP\",\"RP_HYSTERIA2\"} <= set(t), t" <<< "$sq"'
check "созданы хосты для клиентов (3)" '[[ "$(psql_q "SELECT count(*) FROM hosts WHERE remark LIKE '"'"'RP-Combo %'"'"'")" == 3 ]]'
ok_ports=0; for i in $(seq 1 50); do
  ss -ltnH 'sport = :10443' | grep -q . && ss -ltnH 'sport = :18443' | grep -q . && ss -lunH 'sport = :443' | grep -q . && { ok_ports=1; break; }; sleep 3; done
check "Xray на ноде слушает Reality 10443/tcp, XHTTP 18443/tcp, Hysteria2 443/udp" '(( ok_ports ))'
(( ok_ports )) || { ss -ltnup | grep -E ":(10443|18443|443)\b" | sed 's/^/      │ /'; docker logs --tail 30 remnanode 2>&1 | sed 's/^/      │ /'; }
for i in $(seq 1 20); do
  out=$(fn 'api GET /api/nodes >/dev/null; echo "$API_OUT"' | python3 -c 'import json,sys; print(" ".join(n["name"]+":"+str(n["isConnected"])+":"+str(n.get("xrayUptime")) for n in json.load(sys.stdin)["response"]))')
  grep -qE "local:True" <<< "$out" && break; sleep 3
done
echo "      │ ноды: $out"
check "локальная нода на связи после переключения" 'grep -qE "local:True" <<< "$out"'

sec "v2.9: готовые профили — по одному"
out=$(printf '\n11443\n0\n0\nn\n' | fn 'apply_ui; xt_create reality; echo "rc=$?"'); has "VLESS + Reality" "rc=0" "$out"
out=$(printf '\n12443\n0\n0\nn\n' | fn 'apply_ui; xt_create xhttp; echo "rc=$?"'); has "VLESS + XHTTP" "rc=0" "$out"
out=$(printf '%s\n13443\n0\n0\nn\n' "$HD" | fn 'apply_ui; xt_create trojan; echo "rc=$?"'); has "Trojan" "rc=0" "$out"
out=$(printf '%s\n8443\n0\n0\nn\n' "$HD" | fn 'apply_ui; xt_create hy2; echo "rc=$?"'); has "Hysteria2" "rc=0" "$out"
out=$(printf '\n11443\n0\n0\nn\n' | fn 'apply_ui; xt_create reality; echo "rc=$?"'); has "повторно — новое имя RP-Reality-2" "RP-Reality-2" "$out"
profs=$(fn 'api GET /api/config-profiles >/dev/null; echo "$API_OUT"')
check "в панели все профили" 'for n in RP-Reality RP-XHTTP RP-Trojan RP-Hysteria2 RP-Reality-2; do grep -q "\"$n\"" <<< "$profs" || exit 1; done'

sec "v2.11: подбор SNI"
out=$(printf '1\n0\n' | fn 'apply_ui; sni_run list "www.microsoft.com github.com expired.badssl.com self-signed.badssl.com"; echo "rc=$?"'); noerr "SNI: список" "$out"
printf '%s\n' "$out" | grep -E '✔|⚠|✖|Ещё|Запасные|rc=' | sed 's/^/      │ /'
has "есть лучший SNI" "Лучший SNI:" "$out"
check "сайты с плохим сертификатом не в таблице" '! grep -E "^ +[0-9]+ [✔⚠] (expired|self-signed)" <<< "$(plain <<< "$out")"'
has "…а посчитаны как неподходящие" "Ещё не подходят: 2" "$out"
check "строки не длиннее 80 знаков" 'python3 -c "import sys; assert max(len(l) for l in sys.stdin.read().splitlines()) <= 80" <<< "$(plain <<< "$out")"'
out=$(printf '1\n1\n1\n' | fn 'apply_ui; sni_run list "github.com"; echo "rc=$?"'); noerr "SNI: прописать в Reality" "$out"
has "SNI прописан в inbound" "serverNames github.com" "$out"
profs=$(fn 'api GET /api/config-profiles >/dev/null; echo "$API_OUT"')
check "в профиле Reality: serverNames и target github.com" 'python3 -c "
import json,sys
ok=any((i.get(\"streamSettings\") or {}).get(\"realitySettings\",{}).get(\"serverNames\")==[\"github.com\"] and i[\"streamSettings\"][\"realitySettings\"].get(\"target\",i[\"streamSettings\"][\"realitySettings\"].get(\"dest\"))==\"github.com:443\"
  for p in json.load(sys.stdin)[\"response\"][\"configProfiles\"] for i in (p.get(\"config\") or {}).get(\"inbounds\",[]))
assert ok" <<< "$profs"'
out=$(printf '1\n0\n' | fn 'apply_ui; sni_run neighbors; echo "rc=$?"'); noerr "SNI: соседи" "$out"
printf '%s\n' "$out" | grep -E 'IP:|подсети|Настоящих|Лучший|rc=' | sed 's/^/      │ /'
has "соседи: подсеть просканирована" "в подсети:" "$out"
check "соседи: мусора в таблице нет" '! grep -E "^ +[0-9]+ [✔⚠] .*(nip\.io|\.invalid|hysteria|vpn)" <<< "$(plain <<< "$out")"'

sec "v2.8: IPv6"
v6=$(cat /proc/sys/net/ipv6/conf/all/disable_ipv6)
out=$(printf '1\n' | fn 'apply_ui; ipv6_set off; echo "rc=$?"'); noerr "IPv6 выкл" "$out"; has "выключен" "IPv6 выключен" "$out"
check "IPv6 выключен в ядре" '[[ "$(cat /proc/sys/net/ipv6/conf/all/disable_ipv6)" == 1 ]]'
check "настройка сохранится после перезагрузки" '[[ -f /etc/sysctl.d/99-remnapilot-ipv6.conf ]]'
out=$(printf '1\n' | fn 'apply_ui; ipv6_set on; echo "rc=$?"'); has "включён" "IPv6 включён" "$out"
check "IPv6 снова включён" '[[ "$(cat /proc/sys/net/ipv6/conf/all/disable_ipv6)" == 0 && ! -f /etc/sysctl.d/99-remnapilot-ipv6.conf ]]'
check "панель работает" panel_up

sec "v2.18: диагностика, страны, бэкап и восстановление ноды, Reality под сайт"
out=$(printf '1\n' | fn 'apply_ui; node_diag; echo "rc=$?"'); noerr "диагностика ноды" "$out"
printf '%s\n' "$out" | grep -E '●|○|✔|✖|⚠|Итог' | head -20 | sed 's/^/      │ /'
has "нода работает" "работает" "$out"; has "Xray и порты" "Xray слушает" "$out"; has "время и диск" "диск занят на" "$out"
has "что видит панель" "панель: «" "$out"; has "итог" "Итог:" "$out"
out=$(printf 'y\n\n' | fn 'apply_ui; node_flags; echo "rc=$?"'); noerr "страны нод" "$out"
printf '%s\n' "$out" | grep -E '●|○|✔|⚠' | head -6 | sed 's/^/      │ /'
cc=$(fn 'api GET /api/nodes >/dev/null; echo "$API_OUT"' | python3 -c 'import json,sys; print(" ".join(n.get("countryCode") or "" for n in json.load(sys.stdin)["response"]))')
check "у нод есть страна, а не XX ($cc)" '[[ -n "$cc" && "$cc" != *XX* ]] || grep -q "не определил" <<< "$out"'
out=$(printf '1\n443\n' | fn 'apply_ui; ru_check; echo "rc=$?"'); noerr "доступность из РФ" "$out"
printf '%s\n' "$out" | grep -E '●|○|✔|✖|⚠' | head -12 | sed 's/^/      │ /'
check "проверка из РФ дала вывод" 'grep -qE "Из России|ни из России|частично|check-host.net" <<< "$out"'
rm -rf /root/remnapilot-backups/nodes
out=$(printf '1\n' | fn 'apply_ui; node_backup_run; echo "rc=$?"'); noerr "бэкап ноды" "$out"
f=$(ls -1t /root/remnapilot-backups/nodes/*.tgz 2>/dev/null | head -1)
check "бэкап сохранён ($(basename "${f:-нет}"))" '[[ -s "$f" ]]'
check "…внутри compose и .env ноды" 'tar -tzf "$f" | grep -q "opt/remnanode/docker-compose.yml"'
check "…и метаданные" 'tar -tzf "$f" | grep -q "tmp/rp-nb/meta"'
check "…файл только для root" '[[ "$(stat -c %a "$f")" == 600 ]]'
docker rm -f remnanode >/dev/null 2>&1
out=$(printf '1\n\n' | fn 'apply_ui; node_restore_run; echo "rc=$?"'); noerr "восстановление ноды" "$out"
printf '%s\n' "$out" | grep -E '✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "нода запущена из бэкапа" "Нода запущена" "$out"
check "контейнер ноды снова работает" '[[ "$(docker inspect -f "{{.State.Status}}" remnanode 2>/dev/null)" == running ]]'
for i in $(seq 1 20); do st=$(fn 'api GET /api/nodes >/dev/null; echo "$API_OUT"' | python3 -c 'import json,sys; print(" ".join(n["name"]+":"+str(n["isConnected"]) for n in json.load(sys.stdin)["response"]))'); grep -q "local:True" <<< "$st" && break; sleep 3; done
check "панель снова видит ноду после восстановления" 'grep -q "local:True" <<< "$st"'
out=$(fn 'apply_ui; api_ready >/dev/null; ra_profile ss9.rp-live.test 9443 443 && echo "PU=$RA_PUUID IU=$RA_INB"; nu=$(api GET /api/nodes >/dev/null; jget "j[\"response\"][0][\"uuid\"]" <<< "$API_OUT"); ra_host ss9.rp-live.test 443 "$nu" "RP live Reality"'); noerr "Reality под сайт-заглушку" "$out"
printf '%s\n' "$out" | grep -E '✔|✖|⚠' | sed 's/^/      │ /'
pu=$(grep -oP 'PU=\K\S+' <<< "$out")
pj=$(fn "api GET /api/config-profiles/$pu >/dev/null; echo \"\$API_OUT\"")
check "профиль: Reality на 443, target 127.0.0.1:9443, SNI домена" 'python3 -c "import json,sys; i=json.load(sys.stdin)[\"response\"][\"config\"][\"inbounds\"][0]; r=i[\"streamSettings\"][\"realitySettings\"]; assert i[\"port\"]==443 and r[\"target\"]==\"127.0.0.1:9443\" and r[\"serverNames\"]==[\"ss9.rp-live.test\"]" <<< "$pj"'
has "inbound добавлен в сквады" "Inbound добавлен в сквады" "$out"
has "хост для клиентов создан" "Хост для клиентов: ss9.rp-live.test:443" "$out"
hj=$(fn 'api GET /api/hosts >/dev/null; echo "$API_OUT"')
check "…в панели: адрес и SNI — домен ноды" 'python3 -c "import json,sys; h=[x for x in json.load(sys.stdin)[\"response\"] if x[\"address\"]==\"ss9.rp-live.test\"]; assert h and h[0][\"sni\"]==\"ss9.rp-live.test\" and h[0][\"port\"]==443" <<< "$hj"'
# убрать за собой: хост и профиль
for h in $(python3 -c 'import json,sys; print(" ".join(x["uuid"] for x in json.load(sys.stdin)["response"] if x["address"]=="ss9.rp-live.test"))' <<< "$hj"); do fn "api DELETE /api/hosts/$h >/dev/null"; done
fn "api DELETE /api/config-profiles/$pu >/dev/null"

sec "v2.8: меню на английском — новые экраны"
echo flat > /etc/rw/menu_mode
for n in 2 4 5 6 7 23 24 25 32 33 34 35 36 37 40; do
  o=$(printf '%s\n\n\n0\n\n0\n0\n0\n' "$n" | RP_LANG=en RP_NO_LIVE=1 TERM=xterm-256color timeout 60 script -qc "bash '$RP'" /dev/null 2>&1 | plain)
  left=$(perl -CSD -Mutf8 -ne 'print if /\p{Cyrillic}/ && !/Язык|Русский/' <<< "$o" | sort -u)
  check "пункт $n на английском" '[[ -z "$left" ]]'; [[ -n "$left" ]] && printf '%s\n' "$left" | head -5 | sed 's/^/      │ /'
done
docker rm -f remnanode >/dev/null 2>&1; rm -rf /opt/remnanode

# ─────────────────────────────────────────────────────────────
sec "Удаление ноды (на этом сервере)"
mkdir -p /opt/remnanode && printf 'services:\n  remnanode:\n    image: alpine:3.20\n    container_name: remnanode\n    command: sleep infinity\n' > /opt/remnanode/docker-compose.yml
(cd /opt/remnanode && docker compose up -d >/dev/null 2>&1)
check "тестовая нода запущена" '[[ "$(docker inspect -f "{{.State.Status}}" remnanode 2>/dev/null)" == running ]]'
out=$(printf '1\nнет\n' | fn 'apply_ui; node_uninstall; echo "rc=$?"'); has "без слова УДАЛИТЬ — отмена" "rc=10" "$out"
check "…нода на месте" '[[ -d /opt/remnanode ]]'
out=$(printf '1\nУДАЛИТЬ\n' | fn 'apply_ui; node_uninstall; echo "rc=$?"'); noerr "удаление ноды" "$out"
printf '%s\n' "$out" | grep -E '/2|✔|✖|rc=' | sed 's/^/      │ /'
check "контейнер ноды удалён" '! docker ps -a --format "{{.Names}}" | grep -qx remnanode'
check "каталог ноды удалён" '[[ ! -e /opt/remnanode ]]'

sec "Удаление панели"
out=$(printf 'УДАЛИТЬ\n' | fn 'apply_ui; panel_uninstall; echo "rc=$?"'); noerr "удаление панели" "$out"
printf '%s\n' "$out" | grep -E '/4|✔|✖|⚠|rc=' | sed 's/^/      │ /'
has "панель удалена" "Панель удалена" "$out"
check "контейнеры панели удалены" '! docker ps -a --format "{{.Names}}" | grep -qE "^(remnawave|remnawave-db|remnawave-redis|remnawave-nginx)$"'
check "данные базы удалены (том)" '! docker volume ls --format "{{.Name}}" | grep -q remnawave-db-data'
check "каталог панели удалён" '[[ ! -e /opt/remnawave ]]'
bk=$(ls -1t /root/remnawave-removed-*.tar.gz 2>/dev/null | head -1)
check "последний бэкап сохранён вне панели" '[[ -s "$bk" ]] && grep -q "\.sql\.gz$" < <(tar -tzf "$bk")'
zdump=$(tar -xzOf "$bk" --wildcards "*.sql.gz" 2>/dev/null | zcat 2>/dev/null)
check "…и в нём настоящие данные (маркер из теста бэкапа)" 'grep -q rp_live_marker <<< "$zdump"'

echo
if (( FAILS )); then printf '\e[31mНе прошло: %d из %d\e[0m\n' "$FAILS" $((FAILS + PASSES)); exit 1; fi
printf '\e[32mВсе проверки на настоящей панели прошли: %d\e[0m\n' "$PASSES"
