# v2.14: смена веб-сервера при переустановке панели, selfsteal на nginx
source "$(dirname "$0")/lib.sh"
F=$(funcs)
run() { bash -c 'source "'"$F"'"; C_WARN= C_ACC= C0= C_MUT= C_OK= C_ERR= CB= C_LINE=; '"$1" 2>&1 | nocolor; }
s=$(run 'selfsteal_nginx_script ss.example.com 9443')
check "скрипт selfsteal на nginx без синтаксических ошибок" 'bash -n <<< "$s"'
out_has "сайт только на 127.0.0.1" 'listen 127.0.0.1:$P ssl;' "$s"
out_has "порт 80 — ACME и перенаправление" 'location /.well-known/acme-challenge/ { root /var/www/acme; }' "$s"
out_has "перенаправление на https сохранит \$host в nginx.conf" 'return 301 https://\$host\$request_uri;' "$s"
out_has "сертификат certbot через webroot" 'certbot certonly --webroot -w $S/acme' "$s"
out_has "хук продления перезагружает nginx" 'docker exec selfsteal nginx -s reload' "$s"
out_has "сертификат после Hysteria2 (standalone) продлевается через webroot" 'authenticator = webroot' "$s"
s=$(run 'selfsteal_script ss.example.com 9443'); check "скрипт Caddy без ошибок" 'bash -n <<< "$s"'
out_has "Caddy: прежний selfsteal останавливается перед установкой" 'docker compose down' "$s"
o=$(run 'type pi_web_up >/dev/null && echo HAS; declare -f panel_install | grep -c "pi_web_up"')
out_has "веб-сервер панели ставится одной функцией (установка и переустановка)" "HAS" "$o"
o=$(run 'declare -f panel_reinstall'); out_has "переустановка: выбор веб-сервера" "ВЕБ-СЕРВЕР" "$o"; out_has "…ставит новый через pi_web_up" 'pi_web_up "$new"' "$o"
# установка и переустановка как в eGames: типы установки, админ создаётся сам
o=$(run 'echo "${MENU_SECTIONS[0]}"')
out_has "«Установка»: типы установки" "@УСТАНОВКА 41 55 36 56 57 42 13" "$o"
out_has "«Установка»: типы переустановки" "@ПЕРЕУСТАНОВКА 58 43 54 59" "$o"
for id in 55 56 57 58 59; do o=$(run "item_info $id"); check "пункт $id есть" '[[ "$o" == *"|"* && "${o%%|*}" != "" ]]'; done
o=$(run 'declare -f run_item'); for f in "panel_install sub" node_install_local node_add_remote panel_node_reinstall panel_node_install; do out_has "меню вызывает $f" "$f" "$o"; done
o=$(run 'API_OUT=; api() { case "$2" in /api/auth/register) API_OUT="{\"response\":{\"accessToken\":\"JWT\"}}";; /api/tokens) API_OUT="{\"response\":{\"token\":\"TOK\"}}";; esac; return 0; }
  PI_ADMIN_FILE='"$T"'/adm.txt; API_CONF='"$T"'/api.token; pi_admin_create p.example.com && echo "U=$PI_ADMIN_U P=${#PI_ADMIN_P}"; cat '"$T"'/api.token; stat -c %a '"$T"'/adm.txt')
check "админ: случайный логин и длинный пароль" '[[ "$o" =~ U=admin[0-9a-f]{6}\ P=29 ]]'
out_has "админ: API-токен сохранён" "TOK" "$o"; out_has "админ: файл только для root" "600" "$o"
o=$(run 'RW_DIR='"$T"'/none; panel_install() { echo PANEL; return 0; }; panel_node_local() { echo NODE; }; panel_node_install')
out_has "панель + нода: нет панели — сначала панель" "PANEL" "$o"; out_has "…потом нода" "NODE" "$o"
o=$(run 'RW_DIR='"$T"'/none; panel_install() { return 10; }; panel_node_local() { echo NODE; }; panel_node_install; echo rc=$?')
check "панель + нода: отмена установки панели — ноду не ставим" '[[ "$o" == *rc=10* && "$o" != *NODE* ]]'
o=$(run 'panel_reinstall() { echo PR; }; node_dir() { echo /opt/remnanode; }; node_reinstall() { echo "NR $TARGETS_FORCE $NR_YES"; }; panel_node_reinstall')
out_has "переустановка панели + ноды: нода локальная, без второго вопроса" "NR local 1" "$o"
mkdir -p "$T/bin2"; cat > "$T/bin2/ssh" <<'S'
#!/bin/bash
cat > /dev/null; echo "SSH $*" >> "$CALLS"; exit 0
S
cat > "$T/bin2/curl" <<'S'
#!/bin/bash
echo 203.0.113.5
S
chmod +x "$T/bin2"/*
o=$(printf 'node.example.com\n\n\n\n\n\n3\n' | CALLS="$T/calls2" PATH="$T/bin2:$PATH" run 'NODES_FILE='"$T"'/nodes.list; need_panel(){ :; }; api_ready(){ :; }; ip_of(){ echo 198.51.100.7; }; node_domain_check(){ :; }; sleep(){ :; }
  api() { case "$1 $2" in "GET /api/config-profiles") API_OUT="{\"response\":{\"configProfiles\":[{\"uuid\":\"P1\",\"name\":\"Def\",\"inbounds\":[{\"uuid\":\"I1\",\"port\":443}]}]}}";;
    "GET /api/keygen") API_OUT="{\"response\":{\"secretKey\":\"SK\"}}";; "POST /api/nodes") echo "BODY $3"; API_OUT="{\"response\":{\"uuid\":\"N1\"}}";;
    "GET /api/nodes/N1") API_OUT="{\"response\":{\"isConnected\":true}}";; esac; return 0; }
  node_add_remote; echo rc=$?')
out_has "добавить ноду: ставит по SSH на root@домен" "SSH" "$(cat "$T/calls2" 2>/dev/null)"; out_has "…root@ подставлен" "root@node.example.com" "$(cat "$T/calls2" 2>/dev/null)"
out_has "…нода добавлена в панель по домену" '"address": "node.example.com"' "$o"
out_has "…с профилем и inbound" '"activeInbounds": ["I1"]' "$o"
out_has "…ждёт подключения" "Нода онлайн" "$o"; out_has "…без ошибок" "rc=0" "$o"
check "…и попала в список нод" 'grep -q "node.example.com 22" "$T/nodes.list"'
finish
