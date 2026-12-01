#!/usr/bin/env bash
# v2.16: занятый порт 80 при установке selfsteal, нода на сервере с панелью
source "$(dirname "$0")/lib.sh"
F=$(funcs)
run() { bash -c 'source "'"$F"'"; C_WARN= C_ACC= C0= C_MUT= C_OK= C_ERR= CB= C_LINE=; '"$1" 2>&1 | nocolor; }
s=$(run 'port80_owner_script'); check "скрипт «кто занял 80» без ошибок синтаксиса" 'bash -n <<< "$s"'
o=$(bash <<< "$s"); check "порт 80 свободен — RP:FREE (или занят кем-то в CI)" '[[ "$o" == RP:FREE || "$o" == RP:OWNER* ]]'
if command -v ss >/dev/null && ! ss -ltnH 'sport = :80' | grep -q .; then
  python3 -m http.server 80 --bind 127.0.0.1 >/dev/null 2>&1 & P=$!; for i in 1 2 3 4 5 6 7 8 9 10; do ss -ltnH 'sport = :80' | grep -q . && break; sleep 0.3; done
  o=$(bash <<< "$s"); kill $P 2>/dev/null
  check "занят процессом — назван" '[[ "$o" == "RP:OWNER "* ]]'
fi
o=$(printf 'y\n' | run 'run_on() { echo "$2" > '"$T"'/cmd; echo RP:STOPPED; }; port80_free local "RP:OWNER docker oldnginx"; echo rc=$?')
out_has "docker-контейнер: предлагает остановить" "Остановить «oldnginx»" "$o"; out_has "…остановлен" "rc=0" "$o"
check "…и не запустится сам" 'grep -q "docker update --restart=no" "$T/cmd" && grep -q "docker stop" "$T/cmd"'
out_has "…и подсказывает, как вернуть" "docker start oldnginx" "$o"
o=$(printf 'y\n' | run 'run_on() { echo "$2" > '"$T"'/cmd2; echo RP:STOPPED; }; port80_free local "RP:OWNER systemd nginx.service"; echo rc=$?')
check "служба: systemctl disable --now" 'grep -q "systemctl disable --now .nginx.service." "$T/cmd2"'
o=$(printf 'y\n' | run 'run_on() { echo RP:STOPPED; }; port80_free local "RP:OWNER docker remnawave-nginx"; echo rc=$?')
check "веб-сервер панели не трогает" '[[ "$o" == *"не трогаю"* && "$o" == *rc=1* ]]'
o=$(printf 'n\n' | run 'run_on() { echo RP:STOPPED; }; port80_free local "RP:OWNER docker x"; echo rc=$?'); out_has "отказ — не останавливает" "rc=1" "$o"
o=$(printf '1\n' | run 'run_on() { case "$2" in *port80_owner*|*"ss -ltnpH"*pid=*) echo "RP:OWNER docker oldnginx";; *RP:STOPPED*) echo RP:STOPPED;; *) n=$(cat '"$T"'/n 2>/dev/null || echo 0); echo $((n+1)) > '"$T"'/n; [ $n = 0 ] && echo "RP:BUSY80 \"nginx\"" || echo "RP:VALID RP:CERT";; esac; }
  printf "y\n" > /dev/null; SS_T=local SS_WEB=caddy SS_DOM=n.example.com SS_RANDOM=1 RW_DIR=/nonexistent; reality_snippet() { :; }; selfsteal_install <<< "y"; echo rc=$?')
out_has "selfsteal: после остановки — повтор и успех" "Caddy работает" "$o"
check "selfsteal: домен ноды при установке ноды не проверяется второй раз" '[[ "$o" != *"указывает на ноду"* ]]'
o=$(run 'NODE_WEB=caddy; RW_DIR='"$T"'/rw; mkdir -p $RW_DIR; touch $RW_DIR/.env; proxy_find() { return 0; }; panel_selfsteal_up() { echo "PANEL_SS $1"; }; selfsteal_install() { echo SEPARATE; }; node_web_up local n.example.com')
out_has "нода на сервере с панелью — сайт через веб-сервер панели" "PANEL_SS n.example.com" "$o"
check "…а не отдельный Caddy" '[[ "$o" != *SEPARATE* ]]'
finish
