#!/usr/bin/env bash
# v2.17: selfsteal — проверка «снаружи» и просмотр сайта через порт только для своего IP
source "$(dirname "$0")/lib.sh"
F=$(funcs)
run() { bash -c 'source "'"$F"'"; C_WARN= C_ACC= C0= C_MUT= C_OK= C_ERR= CB= C_LINE=; '"$1" 2>&1 | nocolor; }
S="$T/ss"; mkdir -p "$S"
printf '{\n    https_port 9443\n}\nhttps://c.example.com {\n    bind 127.0.0.1\n}\n' > "$S/Caddyfile"; echo c.example.com > "$S/domain"; echo caddy > "$S/web"
o=$(run "SS_DIR=$S; ss_info_script" | bash); out_has "состояние: Caddy, домен, порт сайта" "RP:SS caddy c.example.com 9443" "$o"
rm "$S/Caddyfile"; echo nginx > "$S/web"; printf '    server {\n        listen 127.0.0.1:9555 ssl;\n' > "$S/nginx.conf"
o=$(run "SS_DIR=$S; ss_info_script" | bash); out_has "состояние: Nginx, порт из nginx.conf" "RP:SS nginx c.example.com 9555" "$o"
echo panel-caddy > "$S/web"; o=$(run "SS_DIR=$S; ss_info_script" | bash); out_has "состояние: через веб-сервер панели — 8443" "RP:SS panel-caddy c.example.com 8443" "$o"
echo nginx > "$S/web"; echo "8444 203.0.113.9 1700000000" > "$S/preview"
o=$(run "SS_DIR=$S; run_on() { bash -c \"\$2\"; }; ss_info local && echo \"\$SI_WEB|\$SI_DOM|\$SI_PORT|\$SI_PV|\$SI_PVIP|\$SI_PVEND\"")
out_has "ss_info: все поля, включая открытый просмотр" "nginx|c.example.com|9555|8444|203.0.113.9|1700000000" "$o"
rm -rf "$S"; o=$(run "SS_DIR=$S; run_on() { bash -c \"\$2\"; }; ss_info local; echo rc=\$?"); out_has "selfsteal нет — 1" "rc=1" "$o"

# скрипт просмотра: моки docker/iptables/ss/systemd-run/curl
B="$T/bin"; mkdir -p "$B" "$S"; L="$T/calls"
for c in docker iptables ip6tables systemd-run systemctl curl; do printf '#!/bin/sh\necho "%s $*" >> "%s"\n' "$c" "$L" > "$B/$c"; done
printf '#!/bin/sh\nexit 0\n' > "$B/ss"; chmod +x "$B"/*
printf '{\n    https_port 9443\n}\n\nhttps://c.example.com {\n    bind 127.0.0.1\n    root * /srv\n    file_server\n}\n' > "$S/Caddyfile"; cp "$S/Caddyfile" "$T/Caddyfile.orig"
ino=$(stat -c %i "$S/Caddyfile")
o=$(run "SS_DIR=$S; ss_preview_script open caddy c.example.com 9443 8444 203.0.113.9 30" | PATH="$B:$PATH" bash 2>&1)
out_has "Caddy: открыт" "RP:PVOK" "$o"
check "Caddy: блок просмотра на :8444 с bind 0.0.0.0" 'grep -A2 "^https://c.example.com:8444 {" "$S/Caddyfile" | grep -q "bind 0.0.0.0"'
check "Caddy: файл тот же (inode) — контейнер видит изменения" '[[ "$(stat -c %i "$S/Caddyfile")" == "$ino" ]]'
check "Caddy: перезагрузка конфига" 'grep -q "docker exec selfsteal caddy reload" "$L"'
check "правило: ACCEPT только с 203.0.113.9" 'grep -q "iptables -I INPUT -p tcp --dport 8444 -s 203.0.113.9 -j ACCEPT -m comment --comment rp-preview" "$L"'
check "правило: остальным DROP (IPv4 и IPv6)" 'grep -q "^iptables -I INPUT -p tcp --dport 8444 -j DROP" "$L" && grep -q "^ip6tables -I INPUT -p tcp --dport 8444 -j DROP" "$L"'
check "таймер на 30 минут" 'grep -q "systemd-run .*--on-active=30m" "$L"'
check "состояние записано" '[[ "$(cut -d" " -f1,2 "$S/preview")" == "8444 203.0.113.9" ]]'
: > "$L"; o=$(run "SS_DIR=$S; ss_preview_script close caddy c.example.com 9443 0 - 0" | PATH="$B:$PATH" bash 2>&1)
out_has "закрыт" "RP:CLOSED" "$o"
check "Caddyfile как был" 'diff -q <(sed "/^$/d" "$S/Caddyfile") <(sed "/^$/d" "$T/Caddyfile.orig") >/dev/null'
check "таймер остановлен, состояние убрано" 'grep -q "systemctl stop rp-preview-close.timer" "$L" && [[ ! -e "$S/preview" ]]'
rm -f "$S/Caddyfile"; printf 'http {\n    server {\n        listen 127.0.0.1:9443 ssl;\n        server_name n.example.com;\n    }\n}\n' > "$S/nginx.conf"; cp "$S/nginx.conf" "$T/nginx.orig"
o=$(run "SS_DIR=$S; ss_preview_script open nginx n.example.com 9443 8444 203.0.113.9 0" | PATH="$B:$PATH" bash 2>&1)
check "Nginx: второй listen 0.0.0.0:8444 рядом с 127.0.0.1:9443" 'grep -A1 "listen 127.0.0.1:9443 ssl;" "$S/nginx.conf" | grep -q "listen 0.0.0.0:8444 ssl; # rp-preview"'
check "без таймера при 0 минут" '! grep -q systemd-run "$L"'
run "SS_DIR=$S; ss_preview_script close nginx n.example.com 9443 0 - 0" | PATH="$B:$PATH" bash >/dev/null 2>&1
check "Nginx: убрано без следа" 'diff -q "$S/nginx.conf" "$T/nginx.orig" >/dev/null'
s=$(run "SS_DIR=$S; ss_preview_script open nginx n.example.com 9443 8444 2001:db8::1 5"); check "IPv6-адрес → ip6tables ACCEPT" 'grep -q "fam=ip6tables" <<< "$s" && bash -n <<< "$s"'

# ss_preview: проверка ввода и сайт через веб-сервер панели
o=$(printf '1\n' | run 'pick_targets() { TARGETS=(local); }; ss_info() { SI_WEB=panel-nginx SI_DOM=d.example.com SI_PORT=8443; }; ss_preview; echo rc=$?')
out_has "через веб-сервер панели — подсказка про SSH-туннель" "ssh -L 8443:127.0.0.1:8443" "$o"
o=$(printf 'abc\n' | SSH_CONNECTION= run 'pick_targets() { TARGETS=(local); }; ss_info() { SI_WEB=caddy SI_DOM=d.example.com SI_PORT=9443; }; ss_preview; echo rc=$?')
out_has "неправильный IP — понятная ошибка" "Некорректный IP" "$o"
o=$(printf '\n\n\n' | SSH_CONNECTION="198.51.100.4 5555 10.0.0.1 22" run 'pick_targets() { TARGETS=(local); }; ss_info() { SI_WEB=caddy SI_DOM=d.example.com SI_PORT=9443; }; run_on() { echo "$2" > '"$T"'/pv.sh; echo RP:PVOK; }; ss_preview; echo rc=$?')
out_has "IP по умолчанию — с которого зашёл по SSH" "только с 198.51.100.4" "$o"; out_has "…порт 8444, 60 минут" "через 60 мин" "$o"
check "…в скрипт ушли нужные значения" 'grep -q "dport 8444 -s 198.51.100.4" "$T/pv.sh" && grep -q "on-active=60m" "$T/pv.sh"'

# проверка «снаружи»: моки curl/ip_of/run_on
chk() { run 'ss_info() { SI_WEB=caddy SI_DOM=d.example.com SI_PORT=9443; }; ss_target_ip() { echo 203.0.113.5; }; ip_of() { echo '"$1"'; }
  run_on() { case "$2" in *127.0.0.1*) echo "<title>Parcel Lite</title>";; *"sport = :443"*) echo '"'$2'"';; esac; }
  curl() { '"$3"'; }; ss_check_outside local; echo rc=$?'; }
o=$(chk 203.0.113.5 "" 'echo "<title>Parcel Lite</title>"; return 0')
out_has "всё хорошо — тот же сайт" "Открывается твой сайт-заглушка: «Parcel Lite»" "$o"; out_has "…rc=0" "rc=0" "$o"
o=$(chk 203.0.113.5 "" 'return 7'); out_has "никто не слушает 443 — причина" "Порт 443 на ноде никто не слушает" "$o"
out_has "…что сделать: Reality с target" "target 127.0.0.1:9443" "$o"; out_has "…ошибка" "rc=1" "$o"
o=$(chk 203.0.113.5 '"\"xray\""' 'return 7'); out_has "443 слушается, но закрыт — firewall" "firewall" "$o"
o=$(chk 203.0.113.5 "" 'return 60'); out_has "не тот сертификат" "сертификат не для d.example.com" "$o"
o=$(chk 203.0.113.5 "" 'echo "<title>Other</title>"; return 0'); out_has "другая страница" "Открывается другая страница: «Other»" "$o"
o=$(chk 198.51.100.1 "" 'echo "<title>Parcel Lite</title>"; return 0'); out_has "DNS на другой IP — предупреждение" "а нода — 203.0.113.5" "$o"
o=$(chk "" "" 'return 0'); out_has "нет A-записи" "нет A-записи" "$o"
finish
