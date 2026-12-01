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
finish
