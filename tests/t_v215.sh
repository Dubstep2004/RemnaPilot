#!/usr/bin/env bash
# v2.15: веб-сервер (Nginx/Caddy) со случайным сайтом-заглушкой при установке и переустановке ноды
source "$(dirname "$0")/lib.sh"
F=$(funcs)
run() { bash -c 'source "'"$F"'"; C_WARN= C_ACC= C0= C_MUT= C_OK= C_ERR= CB= C_LINE=; '"$1" 2>&1 | nocolor; }
for a in "1 caddy" "2 nginx" "3 -" "'' caddy"; do
  set -- $a; inp=$1; [[ $inp == "''" ]] && inp=""
  o=$(printf '%s\n' "$inp" | run 'node_web_ask; echo "W=${NODE_WEB:--}"'); out_has "установка ноды: выбор «${inp:-Enter}» → $2" "W=$2" "$o"
done
o=$(run 'for i in $(seq 1 40); do ss_random; echo "$SS_KIND $SS_LANG"; done' | sort -u)
check "случайный сайт — не «скоро» и не nginx" '! grep -qE "^(soon|nginx|custom) " <<< "$o"'
check "случайный сайт — разные" '[[ $(wc -l <<< "$o") -ge 3 ]]'
o=$(run 'node_web_ask() { NODE_WEB=nginx; }; node_script() { :; }; node_domain_check() { :; }; curl() { :; }; ask_node_params() { NP_DOMAIN=n.example.com; }
  selfsteal_install() { echo "SS $SS_T $SS_WEB $SS_DOM $SS_RANDOM"; }; bash() { cat >/dev/null; }; node_install_local')
out_has "нода на этом сервере → selfsteal со случайным сайтом" "SS local nginx n.example.com 1" "$o"
o=$(printf '3\n' | run 'run_on() { echo "RP:SS caddy old.example.com"; }; node_reweb_ask local; echo "R=$NODE_REWEB D=$NODE_REWEB_DOM"')
out_has "переустановка: текущий показан" "Оставить как есть" "$o"; out_has "…Caddy → Nginx, домен прежний" "R=nginx D=old.example.com" "$o"
o=$(printf '4\n' | run 'run_on() { echo "RP:NOSS"; }; node_reweb_ask local; echo "rc=$?"')
check "нет веб-сервера — «убрать» не предлагается" '[[ "$o" == *rc=10* && "$o" != *"Убрать веб-сервер"* ]]'
o=$(run 'run_on() { echo "$2" | grep -q "RP:REMOVED" && echo RM; }; selfsteal_install() { echo "SS $SS_T $SS_WEB $SS_DOM"; }; NODE_REWEB_DOM=d.example.com; node_reweb_apply local caddy')
out_has "смена: старый убирается, новый ставится" "SS local caddy d.example.com" "$o"
o=$(run 'run_on() { echo X; }; node_reweb_apply local keep; echo rc=$?'); check "оставить — ничего не трогает" '[[ "$o" == rc=0 ]]'
o=$(printf '1\n9\n' | run 'pick_targets() { TARGETS=(local); }; run_on() { echo "RP:NOSS"; }; node_reinstall; echo rc=$?')
out_has "переустановка ноды спрашивает веб-сервер" "ВЕБ-СЕРВЕР НА НОДЕ" "$o"
finish
