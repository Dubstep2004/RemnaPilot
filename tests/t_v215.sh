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
o=$(run 'node_web_ask() { NODE_WEB=nginx; }; node_warp_ask() { :; }; node_script() { :; }; node_domain_check() { :; }; curl() { :; }; ask_node_params() { NP_DOMAIN=n.example.com; }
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
# сайт-заглушка через веб-сервер панели
d="$T/pw"; mkdir -p "$d"
run 'pi_nginx_compose' > "$d/ng.yml"; run 'pi_caddy_compose' > "$d/cd.yml"
for f in ng cd; do
  run "SS_DIR=/opt/selfsteal; ss_mount $d/$f.yml add; ss_mount $d/$f.yml add" >/dev/null
  check "$f: каталог сайта и порт добавлены один раз" '[[ $(grep -c "/opt/selfsteal:/opt/selfsteal:ro" "$d/$f.yml") == 1 && $(grep -c "127.0.0.1:8443:8443" "$d/$f.yml") == 1 ]]'
  check "$f: compose остался правильным YAML" 'python3 -c "import yaml,sys; c=yaml.safe_load(open(sys.argv[1])); s=list(c[\"services\"].values())[0]; assert \"/opt/selfsteal:/opt/selfsteal:ro\" in s[\"volumes\"] and \"127.0.0.1:8443:8443\" in s[\"ports\"] and \"0.0.0.0:443:443\" in s[\"ports\"]" "$d/$f.yml"'
  run "SS_DIR=/opt/selfsteal; ss_mount $d/$f.yml rm" >/dev/null
  check "$f: убирается без следа" '! grep -q selfsteal "$d/$f.yml"'
done
run 'pi_caddyfile p.example.com ""' > "$d/Caddyfile"; cp "$d/Caddyfile" "$d/Caddyfile.orig"
run "SS_DIR=/opt/selfsteal; ss_caddy_block $d/Caddyfile n.example.com; ss_caddy_block $d/Caddyfile n.example.com" >/dev/null
check "Caddy: блок сайта один, на :8443" '[[ $(grep -c "rp-selfsteal begin" "$d/Caddyfile") == 1 ]] && grep -q "^https://n.example.com:8443 {" "$d/Caddyfile" && grep -q "root \* /opt/selfsteal/html" "$d/Caddyfile"'
run "SS_DIR=/opt/selfsteal; ss_caddy_block $d/Caddyfile ''" >/dev/null
check "Caddy: убирается, Caddyfile как был" 'diff -q <(sed "/^$/d" "$d/Caddyfile") <(sed "/^$/d" "$d/Caddyfile.orig") >/dev/null'
run 'pi_nginx_conf p.example.com ""' > "$d/nginx.conf"; cp "$d/nginx.conf" "$d/nginx.orig"
run "SS_DIR=/opt/selfsteal; http_edit $d/nginx.conf rp-selfsteal \"\$(ss_nginx_block n.example.com)\"" >/dev/null
o=$(cat "$d/nginx.conf"); out_has "nginx: server на домене ноды" "server_name n.example.com;" "$o"; out_has "nginx: корень сайта" "root /opt/selfsteal/html;" "$o"; out_has "nginx: слушает 8443" "listen 8443 ssl;" "$o"
out_has "nginx: \$uri остался переменной nginx" 'try_files $uri $uri/ /index.html;' "$o"
check "nginx: фигурные скобки сбалансированы" '[[ $(tr -cd "{" < "$d/nginx.conf" | wc -c) == $(tr -cd "}" < "$d/nginx.conf" | wc -c) ]]'
run "http_edit $d/nginx.conf rp-selfsteal ''" >/dev/null
check "nginx: убирается, конфиг как был" 'diff -q "$d/nginx.conf" "$d/nginx.orig" >/dev/null'
o=$(run "SS_DIR=$d/ss; mkdir -p \$SS_DIR; echo panel-nginx > \$SS_DIR/web; echo n.example.com > \$SS_DIR/domain; ss_panel_on && ss_panel_dom")
out_has "признак «через веб-сервер панели»" "n.example.com" "$o"
o=$(printf '1\n1\n' | run "SS_DIR=$d/ss; pick_targets() { TARGETS=(local); }; selfsteal_install; echo rc=\$?")
out_has "отдельный selfsteal рядом не ставится" "уже стоит через веб-сервер панели" "$o"
# WARP
o=$(printf 'y\n' | run 'node_warp_ask; echo "W=$NODE_WARP"'); out_has "WARP: да" "W=1" "$o"
o=$(printf '\n' | run 'node_warp_ask; echo "W=${NODE_WARP:--}"'); out_has "WARP: по умолчанию нет" "W=-" "$o"
o=$(run 'NODE_WARP=1; run_on() { echo "RESULT OK warp=on, SOCKS5 127.0.0.1:40000"; }; node_warp_up local')
out_has "WARP ставится и показывает настройки" "warp=on" "$o"; out_has "…и что добавить в профиль" "outbounds" "$o"
o=$(run 'NODE_WARP=; run_on() { echo CALLED; }; node_warp_up local; echo done'); check "WARP: нет — ничего не делает" '[[ "$o" != *CALLED* ]]'
finish
