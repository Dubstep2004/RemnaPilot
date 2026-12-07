#!/usr/bin/env bash
# v2.18: Reality под сайт при добавлении ноды, диагностика, доступность из РФ, страны, бэкап и перенос нод
source "$(dirname "$0")/lib.sh"
F=$(funcs)
run() { bash -c 'source "'"$F"'"; C_WARN= C_ACC= C0= C_MUT= C_OK= C_ERR= CB= C_LINE=; '"$1" 2>&1 | nocolor; }

# страна и флаг
o=$(run 'flag_of de; flag_of XX; flag_of 1'); out_has "флаг DE" "🇩🇪" "$o"
o=$(run 'curl() { echo NL; }; ip_country 1.2.3.4'); out_has "страна по IP" "NL" "$o"
o=$(run 'curl() { case "$*" in *ipinfo*) echo "<html>";; *) echo "FI";; esac; }; ip_country 1.2.3.4'); out_has "запасной сервис страны" "FI" "$o"
o=$(printf '\n' | run 'ip_country() { echo DE; }; ask_country 1.2.3.4; echo "CC=$NODE_CC"'); out_has "страна по умолчанию — по IP" "CC=DE" "$o"
o=$(printf 'us\n' | run 'ip_country() { echo DE; }; ask_country 1.2.3.4; echo "CC=$NODE_CC"'); out_has "страну можно поменять" "CC=US" "$o"
o=$(printf 'zzz\n' | run 'ip_country() { :; }; ask_country 1.2.3.4; echo "CC=$NODE_CC"'); out_has "непонятный ввод — XX" "CC=XX" "$o"
o=$(printf '\n\n' | run 'need_panel(){ :; }; api_ready(){ :; }; ip_of() { echo 9.9.9.9; }; ip_country() { echo SE; }
  api() { case "$1 $2" in "GET /api/nodes") API_OUT="{\"response\":[{\"uuid\":\"A\",\"name\":\"n1\",\"address\":\"a.example\",\"countryCode\":\"XX\"},{\"uuid\":\"B\",\"name\":\"n2\",\"address\":\"b.example\",\"countryCode\":\"DE\"}]}";; PATCH*) echo "PATCH $3";; esac; return 0; }; node_flags')
out_has "страны: ноде без флага — SE" '{"uuid":"A","countryCode":"SE"}' "$o"
check "страны: ноду с флагом не трогает" '[[ "$o" != *\"uuid\":\"B\"* ]]'

# регистрация ноды со страной
o=$(run 'NODE_CC=FI; PN_PUUID=P; PN_INB=I; sleep(){ :; }; api() { case "$1" in POST) echo "BODY $3"; API_OUT="{\"response\":{\"uuid\":\"N\"}}";; GET) API_OUT="{\"response\":{\"isConnected\":true}}";; esac; }; pn_register n a.example 2222')
out_has "нода в панель — со страной" '"countryCode": "FI"' "$o"

# Reality под сайт-заглушку
o=$(run 'xt_keys() { XT_PK=$(printf "k%.0s" $(seq 1 43)); }
  api() { case "$1 $2" in
    "GET /api/config-profiles") API_OUT="{\"response\":{\"configProfiles\":[{\"name\":\"RP-Reality-n\",\"inbounds\":[{\"tag\":\"RP_REALITY\"}]}]}}";;
    "POST /api/config-profiles") echo "PROFILE $3" > '"$T"'/prof.json; API_OUT="{\"response\":{\"uuid\":\"PU\",\"inbounds\":[{\"uuid\":\"IU\"}]}}";;
    "GET /api/internal-squads") API_OUT="{\"response\":{\"internalSquads\":[{\"uuid\":\"S1\",\"inbounds\":[{\"uuid\":\"OLD\"}]}]}}";;
    "PATCH /api/internal-squads") echo "SQUAD $3" >> '"$T"'/sq.log;;
    "POST /api/hosts") echo "HOST $3";;
  esac; return 0; }
  ra_profile n.example.com 9443 443 && echo "R=$RA_PUUID $RA_INB $RA_NAME"; ra_host n.example.com 443 NODE "n Reality"')
out_has "профиль создан, имя не повторяется" "R=PU IU RP-Reality-n-2" "$o"
check "профиль: target — сайт-заглушка, SNI — домен ноды, порт 443" 'sed "s/^PROFILE //" "$T/prof.json" | python3 -c "import json,sys; i=json.load(sys.stdin)[\"config\"][\"inbounds\"][0]; r=i[\"streamSettings\"][\"realitySettings\"]; assert i[\"port\"]==443 and r[\"target\"]==\"127.0.0.1:9443\" and r[\"serverNames\"]==[\"n.example.com\"]"'
check "профиль: тег не совпадает с существующим" '! sed "s/^PROFILE //" "$T/prof.json" | python3 -c "import json,sys; i=json.load(sys.stdin)[\"config\"][\"inbounds\"][0]; assert i[\"tag\"]==\"RP_REALITY\""'
out_has "сквад: старые inbound сохранены, новый добавлен" '"inbounds": ["OLD", "IU"]' "$(cat "$T/sq.log")"
out_has "хост: адрес и SNI — домен ноды, привязан к ноде" '"address": "n.example.com", "port": 443, "sni": "n.example.com", "nodes": ["NODE"]' "$o"
o=$(run 'p=$(XT_PK=x NAME=n SNI=s.example PK=x SID=1 XPATH=/x SSL=/s P_REALITY=443 P_XHTTP=8443 P_TROJAN=443 P_HY2=443 TAKEN= python3 -c "$XT_PY" reality); echo "$p"')
out_has "готовые профили без target — как раньше (SNI:443)" '"target": "s.example:443"' "$o"

# диагностика
s=$(run 'diag_script'); check "скрипт диагностики без ошибок синтаксиса" 'bash -n <<< "$s"'
o=$(run 'diag_hint x443; diag_hint cert; diag_hint time'); out_has "подсказка: нет 443 → профиль Reality" "Готовые профили Xray → Reality" "$o"; out_has "подсказка: время" "Сервер → Время" "$o"
o=$(printf '1\n' | run 'pick_targets() { TARGETS=(local); }; RW_DIR=/none; run_on() { printf "RP:D node|ok|работает\nRP:D x443|warn|на 443/tcp никого\nRP:D disk|bad|диск занят на 95%%\n"; }; node_diag')
out_has "диагностика: проблема с подсказкой" "Ноды → Готовые профили Xray → Reality" "$o"
out_has "диагностика: итог" "Итог: проблем — 1, предупреждений — 1" "$o"

# доступность из РФ (check-host.net)
ch='curl() { case "$*" in
  *nodes/hosts*) echo "{\"nodes\":{\"ru1.node.check-host.net\":{\"location\":[\"ru\",\"Russia\",\"Moscow\"]},\"ru2.node.check-host.net\":{\"location\":[\"ru\",\"Russia\",\"Saint Petersburg\"]},\"de1.node.check-host.net\":{\"location\":[\"de\",\"Germany\",\"Frankfurt\"]}}}";;
  *check-tcp*) echo "{\"ok\":1,\"request_id\":\"R1\"}";;
  *check-result*) echo "$RES";; esac; }; sleep(){ :; }
  pick_targets() { TARGETS=(local); }; ss_target_ip() { echo 203.0.113.5; }; ss_info() { return 1; }'
RES='{"ru1.node.check-host.net":[{"time":0.05,"address":"203.0.113.5"}],"ru2.node.check-host.net":[{"time":0.07,"address":"203.0.113.5"}],"de1.node.check-host.net":[{"time":0.02,"address":"203.0.113.5"}]}'
o=$(printf '\n' | RES="$RES" run "$ch; ru_check"); out_has "РФ: открывается" "Из России порт 443 открывается" "$o"; out_has "…город и время" "Moscow, Russia" "$o"
RES='{"ru1.node.check-host.net":[{"error":"Connection timed out"}],"ru2.node.check-host.net":[{"error":"Connection timed out"}],"de1.node.check-host.net":[{"time":0.02,"address":"x"}]}'
o=$(printf '\n' | RES="$RES" run "$ch; ru_check"); out_has "РФ: заблокирован — вывод" "IP ноды заблокирован в РФ" "$o"
RES='{"ru1.node.check-host.net":[{"error":"Connection refused"}],"ru2.node.check-host.net":[{"error":"Connection refused"}],"de1.node.check-host.net":[{"error":"Connection refused"}]}'
o=$(printf '\n' | RES="$RES" run "$ch; ru_check"); out_has "закрыт отовсюду — порт" "закрыт или Xray на нём не слушает" "$o"
RES='{"ru1.node.check-host.net":[{"time":0.05}],"ru2.node.check-host.net":null,"de1.node.check-host.net":[{"time":0.02}]}'
o=$(printf '\n' | RES="$RES" run "$ch; ru_check"); out_has "часть узлов не ответила — частично" "частично" "$o"

# бэкап и восстановление
s=$(run 'node_backup_script'); check "скрипт бэкапа без ошибок синтаксиса" 'bash -n <<< "$s"'
check "бэкап: compose ноды, selfsteal, letsencrypt, данные Caddy, ufw, WARP" 'grep -q "opt/selfsteal" <<< "$s" && grep -q "etc/letsencrypt" <<< "$s" && grep -q "docker cp selfsteal:/data" <<< "$s" && grep -q "ufw show added" <<< "$s" && grep -q "warp=1" <<< "$s"'
echo "test-archive" > "$T/b.tgz"
s=$(run "node_restore_script $T/b.tgz"); check "скрипт восстановления без ошибок синтаксиса" 'bash -n <<< "$s"'
check "восстановление: архив внутри скрипта и раскрывается" '[[ "$(sed -n "/<<.RPB64./,/^RPB64$/p" <<< "$s" | sed "1d;\$d" | base64 -d)" == test-archive ]]'
check "восстановление: только безопасные правила ufw (allow/limit)" 'grep -q "\"ufw allow \"\*|\"ufw limit \"\*" <<< "$s"'
o=$(run 'run_on() { echo "$2" | grep -q base64 && printf "aGVsbG8="; }; target_fetch local /tmp/x '"$T"'/got && cat '"$T"'/got'); out_has "файл с ноды скачивается" "hello" "$o"
o=$(run 'NB_DIR='"$T"'/nb; run_on() { case "$2" in *rp-nb*) echo "RP:NB_OK 12K";; *base64*) printf "aGVsbG8=";; esac; }; node_backup_one "n1|root@h|22" && ls '"$T"'/nb; stat -c %a '"$T"'/nb/*.tgz')
out_has "бэкап сохранён под именем ноды" "n1-" "$o"; out_has "…только для root" "600" "$o"
o=$(run 'run_on() { printf "RP:NODE_UP\nRP:SS_UP\nRP:UFW 3\nRP:WARP\n"; }; node_restore_to x local; echo "W=$NR_WARP"')
out_has "восстановление: нода, selfsteal, firewall" "Правила firewall: 3" "$o"; out_has "…WARP поставить заново" "W=1" "$o"

# перенос: адрес-IP меняется в панели и в хостах, домен — подсказка про A-запись
mv_api='need_panel(){ :; }; api_ready(){ :; }; sleep(){ :; }; ip_country() { echo NL; }; NODES_FILE='"$T"'/nodes.list
  ip_of() { case "$1" in new.example|203.0.113.9) echo 203.0.113.9;; *) echo "$1";; esac; }
  node_backup_one() { NB_FILE=/tmp/b.tgz; echo "BACKUP $1"; }; node_restore_to() { NR_WARP=""; echo "RESTORE $2"; }
  api() { case "$1 $2" in
    "GET /api/nodes") API_OUT="{\"response\":[{\"uuid\":\"U1\",\"name\":\"de\",\"address\":\"$ADDR\",\"port\":2222}]}";;
    "GET /api/hosts") API_OUT="{\"response\":[{\"uuid\":\"H1\",\"address\":\"$ADDR\"},{\"uuid\":\"H2\",\"address\":\"other\"}]}";;
    "GET /api/nodes/U1") API_OUT="{\"response\":{\"isConnected\":true}}";;
    PATCH*) echo "PATCH $2 $3" >> '"$T"'/mv.log;; esac; return 0; }'
printf 'de root@198.51.100.7 22\n' > "$T/nodes.list"
rm -f "$T/mv.log"; o=$(printf '1\nnew.example\n\ny\nn\n' | ADDR=198.51.100.7 run "$mv_api; node_move"); o="$o
$(cat "$T/mv.log")"
out_has "перенос: старый найден в списке нод — бэкап с него" "BACKUP de|root@198.51.100.7|22" "$o"
out_has "…восстановление на новом" "RESTORE de|root@new.example|22" "$o"
out_has "…адрес ноды в панели → новый IP" '"address":"203.0.113.9"' "$o"
out_has "…хост со старым IP тоже" 'PATCH /api/hosts {"uuid":"H1","address":"203.0.113.9"}' "$o"
check "…чужой хост не тронут" '[[ "$o" != *H2* ]]'
out_has "…страна по новому IP" '"countryCode":"NL"' "$o"
check "…в списке нод новый сервер вместо старого" 'grep -q "root@new.example" "$T/nodes.list" && ! grep -q 198.51.100.7 "$T/nodes.list"'
printf 'de root@node.example 22\n' > "$T/nodes.list"
rm -f "$T/mv.log"; o=$(printf '1\nnew.example\n\ny\nn\n' | ADDR=node.example run "$mv_api; node_move"); o="$o
$(cat "$T/mv.log" 2>/dev/null)"
out_has "перенос ноды с доменом — подсказка про A-запись" "Поменяй A-запись: node.example → 203.0.113.9" "$o"
check "…адрес-домен в панели не меняется" '[[ "$o" != *"PATCH /api/nodes {\"uuid\":\"U1\",\"address\""* ]]'
# добавить ноду с сайтом-заглушкой: Reality-профиль, хост и 443 — сами
o=$(printf 'node.example.com\n\n\n\n\n\n1\n1\n\n' | run 'need_panel(){ :; }; api_ready(){ :; }; ip_of(){ echo 203.0.113.7; }; ip_country(){ echo DE; }; node_domain_check(){ :; }; sleep(){ :; }
  NODES_FILE='"$T"'/nl2; curl() { echo 198.51.100.1; }; ssh() { cat >/dev/null; }
  api() { case "$1 $2" in "GET /api/keygen") API_OUT="{\"response\":{\"secretKey\":\"SK\"}}";; esac; return 0; }
  node_web_up() { echo "WEB $1 $2 noreality=${SS_NOREALITY:-} nocheck=${SS_NOCHECK:-}"; }
  ra_profile() { echo "RA $*"; RA_PUUID=PU RA_INB=IU RA_NAME=RP-Reality-node; }
  pn_pick_profile() { echo PICK; }; pn_register() { echo "REG $* $PN_PUUID $PN_INB cc=$NODE_CC"; PN_UUID=NU; }
  ra_host() { echo "HOST $*"; }; open_port_on() { echo "OPEN $2"; }; ss_check_outside() { echo CHECK; }
  node_add_remote; echo rc=$?')
out_has "авто: selfsteal без своей настройки Reality и проверки" "WEB node.example.com|root@node.example.com|22 node.example.com noreality=1 nocheck=1" "$o"
out_has "авто: профиль Reality под сайт 9443 на 443" "RA node.example.com 9443 443" "$o"
out_has "авто: нода в панели с этим профилем и страной" "REG node.example.com node.example.com 2222 PU IU cc=DE" "$o"
out_has "авто: хост для клиентов" "HOST node.example.com 443 NU node.example.com Reality" "$o"
out_has "авто: 443 открыт" "OPEN 443/tcp" "$o"; out_has "авто: проверка снаружи в конце" "CHECK" "$o"
check "авто: существующий профиль не спрашивает" '[[ "$o" != *PICK* ]]'; out_has "авто: rc=0" "rc=0" "$o"
o=$(printf 'node.example.com\n\n\n\n\n\n1\n2\n\n' | run 'need_panel(){ :; }; api_ready(){ :; }; ip_of(){ echo 203.0.113.7; }; ip_country(){ :; }; node_domain_check(){ :; }
  NODES_FILE='"$T"'/nl3; curl() { :; }; ssh() { cat >/dev/null; }; api() { API_OUT="{\"response\":{\"secretKey\":\"SK\"}}"; return 0; }
  node_web_up() { echo WEB; }; ra_profile() { echo RA; }; pn_pick_profile() { echo PICK; PN_PUUID=P0; }; pn_register() { echo "REG $PN_PUUID"; PN_UUID=NU; }
  ra_host() { echo HOST; }; open_port_on() { :; }; ss_check_outside() { :; }; node_add_remote')
out_has "свой профиль: выбирается существующий" "REG P0" "$o"; check "…и Reality-профиль не создаётся" '[[ "$o" != *RA* && "$o" != *HOST* ]]'
finish
