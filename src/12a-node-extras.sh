# ---------- панель и нода на одном сервере ----------
# Нода ставится рядом с панелью (network_mode: host), панель подключается к ней через шлюз
# docker-сети remnawave-network — порт ноды не нужно открывать наружу.
net_gw() { docker network inspect remnawave-network -f '{{range .IPAM.Config}}{{.'"$1"'}} {{end}}' 2>/dev/null | awk '{print $1}'; }

panel_node_local() {
  need_panel || return 1
  if node_dir >/dev/null 2>&1; then fail "Нода на этом сервере уже стоит ($(node_dir))"; todo "обновить: Панель → Обновления" "удалить: Установка → Удалить ноду"; return 1; fi
  local port gw sub key profs n pick puuid pname ports inb name body uuid i st web443 log
  gw=$(net_gw Gateway); sub=$(net_gw Subnet)
  [[ -n "$gw" ]] || { fail "Не нашёл docker-сеть remnawave-network"; cause "панель запущена не по инструкции docs.rw"; return 1; }
  api_ready || return $?
  echo "Поставлю ноду на этот сервер и сразу добавлю её в панель. Панель подключится к ней изнутри (через $gw)."
  ask "Порт ноды (NODE_PORT) [2222]"; read -r port; port="${port:-2222}"
  [[ "$port" =~ ^[0-9]+$ ]] && (( port > 0 && port < 65536 )) || { fail "Некорректный порт: $port"; return 1; }
  port_busy "$port" && { fail "Порт $port занят: $(port_owner "$port")"; todo "выбери другой порт"; return 1; }

  api GET /api/config-profiles || { fail "Не получил профили конфигурации" ; cause "$(api_msg)"; return 1; }
  profs=$(jget '"\n".join(p["uuid"]+"\t"+p["name"]+"\t"+",".join(i["uuid"] for i in p.get("inbounds",[]))+"\t"+" ".join(str(i.get("port")) for i in p.get("inbounds",[])) for p in j["response"]["configProfiles"])' <<< "$API_OUT")
  [[ -n "$profs" ]] || { fail "В панели нет профиля конфигурации"; todo "создай его в панели: Конфиг-профили → +" "и запусти этот пункт ещё раз"; return 1; }
  n=$(wc -l <<< "$profs")
  if (( n > 1 )); then
    section "ПРОФИЛЬ КОНФИГУРАЦИИ"
    i=0; while IFS=$'\t' read -r _ name _ _; do i=$((i+1)); item $i "$name"; done <<< "$profs"
    ask "Профиль [1]"; read -r pick; pick="${pick:-1}"
    [[ "$pick" =~ ^[0-9]+$ ]] && (( pick >= 1 && pick <= n )) || { echo "  Отменено."; return $RP_CANCEL; }
  else pick=1; fi
  IFS=$'\t' read -r puuid pname inb ports <<< "$(sed -n "${pick}p" <<< "$profs")"
  web443=$(port_busy 443 && port_owner 443)
  local ssd=""
  section "САЙТ-ЗАГЛУШКА (SELFSTEAL)"
  echo "  Веб-сервер панели отдаст случайный сайт на домене ноды на 127.0.0.1:$SS_PANEL_PORT — Reality будет маскироваться под него."
  pi_ask_domain "Домен ноды для сайта (Enter — без сайта)" ssd 1 || return $RP_CANCEL
  [[ -n "$ssd" && "$ssd" == "$(detect_old)" ]] && { fail "Это домен панели — для сайта нужен домен ноды"; return 1; }
  node_warp_ask
  [[ " $ports " == *" 443 "* && -n "$web443" ]] && yel "⚠ В профиле «$pname» есть inbound на порту 443, а его занимает веб-сервер панели ($web443) — этот inbound не запустится. Смени ему порт или используй Selfsteal (Ноды → Selfsteal для Reality)."

  steps 4
  step "Ставлю ноду"
  api GET /api/keygen; key=$(jget 'j["response"].get("secretKey") or j["response"].get("pubKey")' <<< "$API_OUT")
  [[ -n "$key" ]] || { fail "Панель не отдала SECRET_KEY"; cause "$(api_msg)"; steps_done; return 1; }
  log=$(node_script "$port" "$key" "$sub" | bash 2>&1) || { fail "Нода не установилась" docker "$log"; steps_done; return 1; }
  wait_healthy remnanode 30 || { fail "Нода не запустилась" container "$(docker logs --tail 40 remnanode 2>&1)"; steps_done; return 1; }
  green "✔ Нода работает (порт $port, доступ только из docker-сети $sub)"

  step "Добавляю ноду в панель"
  name="$(hostname -s | cut -c1-24)"; (( ${#name} >= 3 )) || name="local-node"; name="$name-local"; name="${name:0:30}"
  local cc; cc=$(ip_country "$(curl -4 -s --max-time 5 https://ifconfig.me)")
  body=$(N="$name" A="$gw" P="$port" CC="${cc:-XX}" U="$puuid" I="$inb" python3 -c 'import json,os
print(json.dumps({"name":os.environ["N"],"address":os.environ["A"],"port":int(os.environ["P"]),"countryCode":os.environ["CC"],
 "configProfile":{"activeConfigProfileUuid":os.environ["U"],"activeInbounds":[x for x in os.environ["I"].split(",") if x]}}))')
  api POST /api/nodes "$body" || { fail "Нода не добавилась в панель"; cause "$(api_msg)"; todo "добавь вручную: панель → Ноды → + , адрес $gw, порт $port"; steps_done; return 1; }
  uuid=$(jget 'j["response"]["uuid"]' <<< "$API_OUT")
  green "✔ В панели: «$name» ($gw:$port), профиль «$pname»"

  step "Жду, пока панель подключится к ноде"
  for i in $(seq 1 20); do
    api GET "/api/nodes/$uuid" && st=$(jget 'j["response"]["isConnected"]' <<< "$API_OUT")
    [[ "$st" == true ]] && break; sleep 3
  done
  if [[ "$st" == true ]]; then green "✔ Нода онлайн"
  else st=$(jget 'j["response"].get("lastStatusMessage") or ""' <<< "$API_OUT"); yel "⚠ Панель пока не подключилась к ноде: $st"; todo "логи ноды: docker logs --tail 30 remnanode"; fi
  steps_done "Нода на сервере панели"
  echo "  Хосты для клиентов укажи с публичным адресом сервера (домен или IP), не $gw."
  [[ -n "$ssd" ]] && panel_selfsteal_up "$ssd"
  node_warp_up local
}

# ---------- правила Xray во всех профилях: торренты, реклама ----------
XR_PY='
import json,sys
act,kind=sys.argv[1],sys.argv[2]
tag={"torrent":"rp-torrent","ads":"rp-ads"}[kind]
out=[]; sniff=0
for p in json.load(sys.stdin)["response"]["configProfiles"]:
    cfg=p.get("config") or {}
    if not isinstance(cfg,dict): continue
    rules=cfg.setdefault("routing",{}).setdefault("rules",[])
    had=any(r.get("ruleTag")==tag for r in rules)
    if act=="status":
        out.append(("1" if had else "0")+"\t"+p["name"]); continue
    rules[:]=[r for r in rules if r.get("ruleTag")!=tag]
    if act=="on":
        obs=cfg.setdefault("outbounds",[])
        bl=next((o["tag"] for o in obs if o.get("protocol")=="blackhole" and o.get("tag")),None)
        if not bl:
            bl="rp-block" if any(o.get("tag")=="BLOCK" for o in obs) else "BLOCK"
            obs.append({"tag":bl,"protocol":"blackhole"})
        r={"type":"field","ruleTag":tag,"outboundTag":bl}
        if kind=="torrent": r["protocol"]=["bittorrent"]
        else: r["domain"]=["geosite:category-ads-all"]
        rules.insert(0,r)
        for ib in cfg.get("inbounds",[]):
            s=ib.get("sniffing")
            if not isinstance(s,dict) or not s.get("enabled"):
                ib["sniffing"]={"enabled":True,"destOverride":["http","tls","quic"]}; sniff+=1
            else:
                d=s.setdefault("destOverride",[])
                for x in ("http","tls"):
                    if x not in d: d.append(x); sniff+=1
    elif not had: continue
    out.append(json.dumps({"uuid":p["uuid"],"config":cfg},ensure_ascii=False))
if act!="status": out.append("#sniff\t%d"%sniff)
print("\n".join(out))
'

xr_status() { # вид → «вкл в N из M профилей»
  api GET /api/config-profiles 2>/dev/null || { echo "?"; return; }
  python3 -c "$XR_PY" status "$1" <<< "$API_OUT" 2>/dev/null | awk -F'\t' '{n++; o+=$1} END{print o+0 "/" n+0}'
}

xr_toggle() { # on|off вид
  api_ready || return $?
  api GET /api/config-profiles || { fail "Не получил профили конфигурации"; cause "$(api_msg)"; return 1; }
  local lines l ok=0 bad=0 sn=0
  lines=$(python3 -c "$XR_PY" "$1" "$2" <<< "$API_OUT") || { fail "Не разобрал профили конфигурации"; return 1; }
  while IFS= read -r l; do
    [[ -n "$l" ]] || continue
    [[ "$l" == "#sniff"* ]] && { sn="${l#*$'\t'}"; continue; }
    if api PATCH /api/config-profiles "$l"; then ok=$((ok+1)); else bad=$((bad+1)); fail "Профиль не обновился"; cause "$(api_msg)"; fi
  done <<< "$lines"
  (( ok + bad )) || { echo "  Менять нечего — в профилях этого правила нет."; return 0; }
  (( ok )) && green "✔ Обновлено профилей: $ok — панель сама перезапустит Xray на нодах"
  [[ "$1" == on ]] && (( sn )) && info "Включил распознавание трафика (sniffing) у inbound: без него Xray не видит торренты и домены"
  (( bad == 0 ))
}

# ---------- Torrent Blocker (плагин ноды, панель 2.7+) ----------
TB_PY='
import json,sys
mode,plug=sys.argv[1],sys.argv[2]
j=json.load(sys.stdin)["response"]
if mode=="find":
    print(next((p["uuid"] for p in j["nodePlugins"] if p["name"]=="RemnaPilot"),""))
elif mode=="cfg":
    c=j.get("pluginConfig") or {}
    on=sys.argv[3]=="on"
    tb=c.get("torrentBlocker") or {"blockDuration":3600,"ignoreLists":{"ip":[]}}
    tb["enabled"]=on; tb.setdefault("blockDuration",3600); tb.setdefault("ignoreLists",{"ip":[]})
    c["torrentBlocker"]=tb
    print(json.dumps({"uuid":plug,"pluginConfig":c}))
elif mode=="nodes":
    for n in j:
        a=n.get("activePluginUuid")
        print(n["uuid"]+"\t"+("free" if not a else ("ours" if a==plug else "other"))+"\t"+n["name"])
'

node_cap_script() {
  cat <<'EOF'
d=""; for x in /opt/remnanode /opt/remnawave-node; do [ -f "$x/docker-compose.yml" ] && { d=$x; break; }; done
[ -n "$d" ] || { echo "RP:NOCOMPOSE"; exit 3; }
cd "$d"
k=$(uname -r | awk -F. '{print $1*100+$2}'); [ "$k" -ge 507 ] || echo "RP:OLDKERNEL $(uname -r)"
grep -q NET_ADMIN docker-compose.yml && { echo "RP:CAP_OK"; exit 0; }
cp docker-compose.yml docker-compose.yml.bak-cap
perl -0777 -i -pe '$ok = s/^([ \t]*)(image:[ \t]*\S*remnawave\/node\S*[^\n]*\n)/$1$2$1cap_add:\n$1  - NET_ADMIN\n/m; END { exit !$ok }' docker-compose.yml || { cp docker-compose.yml.bak-cap docker-compose.yml; echo "RP:NOIMAGE"; exit 4; }
docker compose up -d >/dev/null 2>&1 && echo "RP:CAP_ADDED" || { cp docker-compose.yml.bak-cap docker-compose.yml; echo "RP:UPFAIL"; exit 5; }
EOF
}

tb_plugin() { # on|off
  api_ready || return $?
  api GET /api/node-plugins || { fail "Torrent Blocker недоступен"; cause "$( [[ "$API_CODE" == 404 ]] && echo "плагины нод появились в Remnawave 2.7 — обнови панель и ноды" || api_msg)"; return 1; }
  local plug cfg l nu st nm others=() t out
  plug=$(python3 -c "$TB_PY" find "" <<< "$API_OUT")
  if [[ -z "$plug" ]]; then
    [[ "$1" == off ]] && { echo "  Плагина RemnaPilot нет — выключать нечего."; return 0; }
    api POST /api/node-plugins '{"name":"RemnaPilot"}' || { fail "Плагин не создался"; cause "$(api_msg)"; return 1; }
    plug=$(jget 'j["response"]["uuid"]' <<< "$API_OUT")
  fi
  api GET "/api/node-plugins/$plug" || { fail "Плагин не читается"; cause "$(api_msg)"; return 1; }
  cfg=$(python3 -c "$TB_PY" cfg "$plug" "$1" <<< "$API_OUT")
  api PATCH /api/node-plugins "$cfg" || { fail "Плагин не обновился"; cause "$(api_msg)"; return 1; }
  if [[ "$1" == off ]]; then green "✔ Torrent Blocker выключен (плагин «RemnaPilot»)"; return 0; fi
  green "✔ Torrent Blocker включён в плагине «RemnaPilot»: IP с торрентом блокируется на 1 час"
  api GET /api/nodes || { fail "Не получил список нод"; cause "$(api_msg)"; return 1; }
  while IFS=$'\t' read -r nu st nm; do
    [[ -n "$nu" ]] || continue
    case "$st" in
      free) api PATCH /api/nodes "{\"uuid\":\"$nu\",\"activePluginUuid\":\"$plug\"}" && green "✔ Нода «$nm»: плагин подключён" || yel "⚠ Нода «$nm»: $(api_msg)" ;;
      other) others+=("$nm") ;;
    esac
  done < <(python3 -c "$TB_PY" nodes "$plug" <<< "$API_OUT")
  (( ${#others[@]} )) && yel "⚠ У нод ${others[*]} свой плагин — включи Torrent Blocker в нём (панель → Плагины нод)."
  section "NET_ADMIN ДЛЯ НОД"
  echo "  Нодам нужно право NET_ADMIN, чтобы блокировать IP (nftables). Добавлю его в docker-compose нод."
  local targets=(); node_dir >/dev/null 2>&1 && targets+=(local)
  [[ -s "$NODES_FILE" ]] && while read -r nm h p; do [[ -n "$nm" ]] && targets+=("$nm|$h|$p"); done < "$NODES_FILE"
  (( ${#targets[@]} )) || { echo "  Нод в RemnaPilot нет — добавь NET_ADMIN вручную: cap_add: [NET_ADMIN] в docker-compose ноды."; return 0; }
  for t in "${targets[@]}"; do
    out=$(run_on "$t" "$(node_cap_script)" 2>&1 </dev/null)
    case "$out" in
      *RP:CAP_ADDED*) green "✔ $(target_name "$t"): NET_ADMIN добавлен, нода перезапущена" ;;
      *RP:CAP_OK*)    green "✔ $(target_name "$t"): NET_ADMIN уже есть" ;;
      *RP:NOCOMPOSE*) yel "⚠ $(target_name "$t"): не нашёл docker-compose ноды" ;;
      *)              yel "⚠ $(target_name "$t"): не получилось"; why_first "$out" ssh docker ;;
    esac
    [[ "$out" == *RP:OLDKERNEL* ]] && yel "  ядро ${out##*RP:OLDKERNEL } — Torrent Blocker нужен Linux 5.7+"
  done
}

tb_state() { # вкл|выкл|нет — состояние Torrent Blocker в плагине RemnaPilot
  api GET /api/node-plugins 2>/dev/null || { echo "нет"; return; }
  local plug; plug=$(python3 -c "$TB_PY" find "" <<< "$API_OUT" 2>/dev/null)
  [[ -n "$plug" ]] && api GET "/api/node-plugins/$plug" && [[ "$(jget '(j["response"].get("pluginConfig") or {}).get("torrentBlocker",{}).get("enabled")' <<< "$API_OUT")" == true ]] && echo "вкл" || echo "выкл"
}

block_state_line() { # подпись, «N/M»
  local n="${2%/*}" m="${2#*/}"
  if [[ "$2" == "?" ]]; then box_line "$(dot warn) $(padr "$1" 16)${C0}нет доступа к API"
  elif (( n > 0 )); then box_line "$(dot ok) $(padr "$1" 16)${C0}включено ($n из $m профилей)"
  else box_line "$(dot warn) $(padr "$1" 16)${C0}выключено"; fi
}

torrent_menu() {
  local c
  need_panel || { pause; return; }
  [[ -s "$API_CONF" ]] || { api_ready || { pause; return; }; }
  while true; do
    screen "Блокировка торрентов"; echo
    box_top; block_state_line "Правило Xray" "$(xr_status torrent)"
    box_line "$(dot "$([[ "$(tb_state)" == вкл ]] && echo ok || echo warn)") $(padr "Torrent Blocker" 16)$(tb_state)"; box_bottom
    echo "  Правило Xray — торрент-трафик не уходит дальше ноды (работает в любой версии)."
    echo "  Torrent Blocker — плагин ноды: ещё и блокирует IP пользователя на час (Remnawave 2.7+)."
    section "ДЕЙСТВИЯ"
    item 1 "Включить правило Xray" "во всех профилях конфигурации"
    item 2 "Выключить правило Xray"
    item 3 "Включить Torrent Blocker" "плагин + NET_ADMIN нодам"
    item 4 "Выключить Torrent Blocker"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Торренты: правило Xray" xr_toggle on torrent; pause ;;
      2) run_action "Торренты: правило Xray выкл" xr_toggle off torrent; pause ;;
      3) run_action "Торренты: Torrent Blocker" tb_plugin on; pause ;;
      4) run_action "Торренты: Torrent Blocker выкл" tb_plugin off; pause ;;
      0|q|"") return ;;
    esac
  done
}

ads_menu() {
  local c
  need_panel || { pause; return; }
  [[ -s "$API_CONF" ]] || { api_ready || { pause; return; }; }
  while true; do
    screen "Блокировка рекламы и трекеров"; echo
    box_top; block_state_line "Реклама/трекеры" "$(xr_status ads)"; box_bottom
    echo "  Xray на нодах не пускает к рекламным и следящим доменам (список geosite:category-ads-all)."
    echo "  Для всех клиентов сразу, в приложениях ничего настраивать не нужно."
    section "ДЕЙСТВИЯ"
    item 1 "Включить" "во всех профилях конфигурации"
    item 2 "Выключить"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Реклама: блокировка" xr_toggle on ads; pause ;;
      2) run_action "Реклама: блокировка выкл" xr_toggle off ads; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- Selfsteal для Reality ----------
# На ноде Caddy отдаёт настоящий сайт с сертификатом на домен ноды (только на 127.0.0.1),
# а Reality маскируется под него: target 127.0.0.1:порт, serverNames — домен ноды.
SS_DIR="/opt/selfsteal"

selfsteal_script() { # домен, порт
  cat <<EOF
command -v docker >/dev/null 2>&1 || { echo "RP:NODOCKER"; exit 3; }
[ -f $SS_DIR/docker-compose.yml ] && (cd $SS_DIR && docker compose down >/dev/null 2>&1); rm -f $SS_DIR/nginx.conf
if ss -ltnH 'sport = :80' | grep -q .; then echo "RP:BUSY80 \$(ss -ltnpH 'sport = :80' | grep -o '"[^"]*"' | head -1)"; exit 4; fi
if ss -ltnH 'sport = :$2' | grep -q .; then echo "RP:BUSYPORT"; exit 4; fi
mkdir -p $SS_DIR/html && cd $SS_DIR && echo "$1" > domain && echo caddy > web
cat > Caddyfile <<'CF'
# Создано RemnaPilot: сайт для маскировки Reality (selfsteal). Слушает только 127.0.0.1:$2.
{
    https_port $2
    auto_https disable_redirects
}

http://$1 {
    bind 0.0.0.0
    redir https://{host}{uri} permanent
}

https://$1 {
    bind 127.0.0.1
    root * /srv
    file_server
    header -Server
}
CF
[ -f html/index.html ] || cat > html/index.html <<'HTML'
<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>$1</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;font:16px/1.6 system-ui,sans-serif;background:#f6f6f4;color:#222}
main{max-width:34rem;padding:2rem;text-align:center}h1{font-weight:600;margin:0 0 .5rem}p{color:#666;margin:0}</style></head>
<body><main><h1>$1</h1><p>We are working on something new. Please check back soon.</p></main></body></html>
HTML
cat > docker-compose.yml <<'YML'
services:
  selfsteal:
    image: caddy:2.9
    container_name: selfsteal
    hostname: selfsteal
    restart: always
    network_mode: host
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - ./html:/srv:ro
      - selfsteal-data:/data

volumes:
  selfsteal-data:
    name: selfsteal-data
YML
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then ufw allow 80/tcp >/dev/null && echo "RP:UFW80"; fi
docker compose up -d 2>&1 | tail -3
sleep 3
docker exec selfsteal caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null 2>&1 && echo "RP:VALID" || echo "RP:INVALID"
for i in \$(seq 1 20); do
  curl -s -o /dev/null --max-time 4 --resolve "$1:$2:127.0.0.1" "https://$1:$2/" && { echo "RP:CERT"; break; }
  sleep 3
done
docker ps --filter name=^selfsteal\$ --format 'RP:STATUS {{.Status}}'
EOF
}

selfsteal_rm_script() { echo "cd $SS_DIR 2>/dev/null && docker compose down -v --rmi all >/dev/null 2>&1; rm -rf $SS_DIR /etc/letsencrypt/renewal-hooks/deploy/rp-selfsteal.sh; echo RP:REMOVED"; }

selfsteal_nginx_script() { # домен, порт — selfsteal на nginx: сертификат certbot (webroot), сайт только на 127.0.0.1:порт
  cat <<EOF
D="$1"; P="$2"; S=$SS_DIR; L="/etc/letsencrypt/live/\$D"
command -v docker >/dev/null 2>&1 || { echo "RP:NODOCKER"; exit 3; }
[ -f \$S/docker-compose.yml ] && (cd \$S && docker compose down >/dev/null 2>&1); rm -f \$S/Caddyfile
if ss -ltnH 'sport = :80' | grep -q .; then echo "RP:BUSY80 \$(ss -ltnpH 'sport = :80' | grep -o '"[^"]*"' | head -1)"; exit 4; fi
if ss -ltnH "sport = :\$P" | grep -q .; then echo "RP:BUSYPORT"; exit 4; fi
mkdir -p \$S/html \$S/acme \$S/ssl && cd \$S && echo "\$D" > domain && echo nginx > web
cat > nginx.conf <<NG
# Создано RemnaPilot: сайт для маскировки Reality (selfsteal) на nginx. Сайт слушает только 127.0.0.1:\$P.
user nginx;
worker_processes auto;
events { worker_connections 1024; }
http {
    include /etc/nginx/mime.types;
    sendfile on;
    server_tokens off;
    server {
        listen 80;
        server_name \$D;
        location /.well-known/acme-challenge/ { root /var/www/acme; }
        location / { return 301 https://\\\$host\\\$request_uri; }
    }
    server {
        listen 127.0.0.1:\$P ssl;
        http2 on;
        server_name \$D;
        ssl_certificate /etc/rp-ssl/fullchain.pem;
        ssl_certificate_key /etc/rp-ssl/privkey.pem;
        ssl_protocols TLSv1.2 TLSv1.3;
        root /usr/share/nginx/html;
        index index.html;
    }
}
NG
cat > docker-compose.yml <<'YML'
services:
  selfsteal:
    image: nginx:1.30
    container_name: selfsteal
    hostname: selfsteal
    restart: always
    network_mode: host
    volumes:
      - ./nginx.conf:/etc/nginx/nginx.conf:ro
      - ./html:/usr/share/nginx/html:ro
      - ./acme:/var/www/acme:ro
      - ./ssl:/etc/rp-ssl:ro
YML
[ -f html/index.html ] || echo "<!doctype html><title>\$D</title><h1>\$D</h1>" > html/index.html
# сертификат: уже есть — берём его, нет — временный самоподписанный, пока certbot не выпустит настоящий
if [ -s "\$L/fullchain.pem" ]; then cp -L "\$L/fullchain.pem" "\$L/privkey.pem" ssl/
else openssl req -x509 -nodes -newkey rsa:2048 -days 3 -subj "/CN=\$D" -keyout ssl/privkey.pem -out ssl/fullchain.pem >/dev/null 2>&1; fi
chmod 644 ssl/fullchain.pem; chmod 640 ssl/privkey.pem; chgrp 101 ssl/privkey.pem 2>/dev/null || chmod 644 ssl/privkey.pem
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then ufw allow 80/tcp >/dev/null && echo "RP:UFW80"; fi
docker compose up -d >/tmp/rp-ss.log 2>&1 || { echo "RP:UPFAIL"; tail -5 /tmp/rp-ss.log; exit 5; }
sleep 2
docker exec selfsteal nginx -t >/dev/null 2>&1 && echo "RP:VALID" || { echo "RP:INVALID"; docker exec selfsteal nginx -t 2>&1 | tail -3; exit 6; }
# продление: certbot кладёт новый сертификат, хук копирует его и перезагружает nginx
mkdir -p /etc/letsencrypt/renewal-hooks/deploy
printf '#!/bin/sh\n# RemnaPilot: новый сертификат selfsteal (nginx)\n[ "\$RENEWED_LINEAGE" = "%s" ] || exit 0\ncp -L "%s/fullchain.pem" "%s/privkey.pem" %s/ssl/ && chmod 644 %s/ssl/fullchain.pem && chgrp 101 %s/ssl/privkey.pem 2>/dev/null; chmod 640 %s/ssl/privkey.pem; docker exec selfsteal nginx -s reload\n' "\$L" "\$L" "\$L" "\$S" "\$S" "\$S" "\$S" > /etc/letsencrypt/renewal-hooks/deploy/rp-selfsteal.sh
chmod +x /etc/letsencrypt/renewal-hooks/deploy/rp-selfsteal.sh
if ! command -v certbot >/dev/null 2>&1; then
  if command -v apt-get >/dev/null 2>&1; then DEBIAN_FRONTEND=noninteractive apt-get install -y -qq certbot >/tmp/rp-certbot.log 2>&1
  elif command -v dnf >/dev/null 2>&1; then dnf install -y -q certbot >/tmp/rp-certbot.log 2>&1; else yum install -y -q certbot >/tmp/rp-certbot.log 2>&1; fi
fi
command -v certbot >/dev/null 2>&1 || { echo "RP:NOCERTBOT"; exit 0; }
R=/etc/letsencrypt/renewal/\$D.conf
if [ -f "\$R" ] && grep -q 'authenticator = standalone' "\$R"; then
  # сертификат выпускали с портом 80 (Hysteria2) — теперь 80 занят nginx, продлеваем через webroot
  sed -i "s|^authenticator = standalone|authenticator = webroot\nwebroot_path = \$S/acme,|" "\$R"
  grep -q '^\[\[webroot_map\]\]' "\$R" || printf '[[webroot_map]]\n%s = %s/acme\n' "\$D" "\$S" >> "\$R"
  echo "RP:RENEW_WEBROOT"
fi
if [ -s "\$L/fullchain.pem" ] && openssl x509 -checkend 86400 -noout -in "\$L/fullchain.pem" >/dev/null 2>&1; then echo "RP:CERT"; exit 0; fi
if certbot certonly --webroot -w \$S/acme -d "\$D" --non-interactive --agree-tos --register-unsafely-without-email >/tmp/rp-certbot.log 2>&1; then
  cp -L "\$L/fullchain.pem" "\$L/privkey.pem" ssl/ && chgrp 101 ssl/privkey.pem 2>/dev/null; chmod 640 ssl/privkey.pem
  docker exec selfsteal nginx -s reload >/dev/null 2>&1 && echo "RP:CERT"
else echo "RP:CERT_FAIL"; tail -5 /tmp/rp-certbot.log; fi
EOF
}

reality_snippet() { # домен, порт
  cat <<EOF
  "realitySettings": {
    "show": false,
    "xver": 0,
    "target": "127.0.0.1:$2",
    "serverNames": ["$1"],
    "privateKey": "…оставь свой…",
    "shortIds": ["…оставь свои…"]
  }
EOF
}

RL_PY='
import json,sys
mode=sys.argv[1]
j=json.load(sys.stdin)["response"]["configProfiles"]
if mode=="list":
    for p in j:
        for ib in (p.get("config") or {}).get("inbounds",[]):
            if (ib.get("streamSettings") or {}).get("security")=="reality":
                print(p["uuid"]+"\t"+ib.get("tag","")+"\t"+p["name"]+"\t"+str(ib.get("port","")))
else:
    pu,tag,dom,target=sys.argv[2:6]
    for p in j:
        if p["uuid"]!=pu: continue
        cfg=p["config"]
        for ib in cfg.get("inbounds",[]):
            if ib.get("tag")==tag:
                rs=ib["streamSettings"].setdefault("realitySettings",{})
                key="dest" if "dest" in rs and "target" not in rs else "target"
                rs[key]=target; rs["serverNames"]=[dom]; rs["xver"]=0
        print(json.dumps({"uuid":pu,"config":cfg},ensure_ascii=False))
'

reality_apply() { # SNI, target (127.0.0.1:порт для selfsteal или домен:443) — прописать в inbound Reality через API
  api_ready || return $?
  api GET /api/config-profiles || { fail "Не получил профили"; cause "$(api_msg)"; return 1; }
  local lines n pick pu tag pn pp body
  lines=$(python3 -c "$RL_PY" list <<< "$API_OUT")
  [[ -n "$lines" ]] || { yel "⚠ В профилях нет inbound с Reality — пропиши настройки вручную."; return 1; }
  n=$(wc -l <<< "$lines")
  section "INBOUND REALITY"
  local i=0; while IFS=$'\t' read -r _ tag pn pp; do i=$((i+1)); item $i "$tag" "профиль «$pn», порт $pp"; done <<< "$lines"
  hr; item 0 "Не менять"
  ask "Куда прописать [1]"; read -r pick; pick="${pick:-1}"
  [[ "$pick" =~ ^[0-9]+$ ]] && (( pick >= 1 && pick <= n )) || { echo "  Не меняю профиль."; return 0; }
  IFS=$'\t' read -r pu tag pn pp <<< "$(sed -n "${pick}p" <<< "$lines")"
  body=$(python3 -c "$RL_PY" set "$pu" "$tag" "$1" "$2" <<< "$API_OUT")
  api PATCH /api/config-profiles "$body" || { fail "Профиль не обновился"; cause "$(api_msg)"; return 1; }
  green "✔ Inbound «$tag»: target $2, serverNames $1 — панель перезапустит Xray на нодах"
  echo "  В хостах для клиентов SNI тоже должен быть $1."
}

selfsteal_install() {
  # SS_T, SS_WEB, SS_DOM — заранее выбранные нода, веб-сервер и домен (установка ноды); SS_RANDOM=1 — случайный сайт без вопросов
  local dom port out inst t web W
  if [[ -n "${SS_T:-}" ]]; then t="$SS_T"
  else
    PT_LOCAL=1 pick_targets "КУДА СТАВИТЬ SELFSTEAL (на сервер с нодой)" || { echo "  Отменено."; return $RP_CANCEL; }
    (( ${#TARGETS[@]} == 1 )) || { fail "Selfsteal ставится на одну ноду за раз"; return 1; }
    t="${TARGETS[0]}"
  fi
  web="${SS_WEB:-}"
  if [[ -z "$web" ]]; then
    section "ВЕБ-СЕРВЕР"
    item 1 "Caddy" "сам выпускает и продлевает сертификат"
    item 2 "Nginx" "сертификат через certbot, продление само"
    ask "Веб-сервер [1]"; read -r web
    case "${web:-1}" in 1) web=caddy ;; 2) web=nginx ;; *) echo "  Отменено."; return $RP_CANCEL ;; esac
  fi
  [[ "$web" == nginx ]] && W=Nginx || { web=caddy; W=Caddy; }
  [[ "$t" == local ]] && ss_panel_on && { fail "Сайт-заглушка уже стоит через веб-сервер панели ($(ss_panel_dom))"; todo "убрать его: Ноды → Selfsteal для Reality → Удалить"; return 1; }
  dom="${SS_DOM:-}"
  if [[ -z "$dom" ]]; then
    echo "Нужен домен ноды с A-записью на её IP и свободный порт 80 ($W получает по нему сертификат)."
    pi_ask_domain "Домен ноды (например de.example.com)" dom || { echo "  Отменено."; return $RP_CANCEL; }
  fi
  if [[ -n "${SS_RANDOM:-}" ]]; then port=9443; ss_random
  else
    ask "Внутренний порт сайта [9443]"; read -r port; port="${port:-9443}"
    [[ "$port" =~ ^[0-9]+$ ]] && (( port > 1024 && port < 65536 )) || { fail "Некорректный порт: $port"; return 1; }
    ss_pick_kind || { echo "  Отменено."; return $RP_CANCEL; }
  fi
  if [[ -z "${SS_RANDOM:-}" ]]; then   # при установке ноды домен уже проверен
    [[ "$t" == local ]] && node_domain_check "$dom" "$(curl -4 -s --max-time 5 https://ifconfig.me)" || node_domain_check "$dom" "$(ip_of "$(cut -d'|' -f2 <<< "$t" | cut -d@ -f2)")"
  fi

  steps 3
  local tn; tn=$(target_name "$t")
  step "Ставлю $W с сайтом на $tn"
  local try o80
  for try in 1 2; do
    if [[ "$web" == nginx ]]; then out=$(run_on "$t" "$(selfsteal_nginx_script "$dom" "$port")" 2>&1 </dev/null)
    else out=$(run_on "$t" "$(selfsteal_script "$dom" "$port")" 2>&1 </dev/null); fi
    [[ "$out" == *RP:BUSY80* && $try == 1 ]] || break
    yel "⚠ Порт 80 занят — $W нужен он, чтобы получить сертификат"
    o80=$(run_on "$t" "$(port80_owner_script)" 2>/dev/null </dev/null)
    port80_free "$t" "$o80" || break
  done
  inst="$out"
  case "$out" in
    *RP:NODOCKER*) fail "На сервере нет Docker"; todo "сначала поставь ноду: Установка → Установка и обновление нод"; steps_done; return 1 ;;
    *RP:BUSY80*)   fail "Порт 80 занят: ${out##*RP:BUSY80 }"; cause "$W нужен порт 80, чтобы получить сертификат"
                   todo "освободи порт 80 на ноде и запусти ещё раз: Ноды → Selfsteal для Reality → Установить"
                   [[ "$t" == local && -f "$RW_DIR/.env" ]] && todo "панель на этом же сервере — сайт может отдавать её веб-сервер: Установка → Панель + нода на одном сервере"
                   steps_done; return 1 ;;
    *RP:BUSYPORT*) fail "Порт $port занят"; todo "выбери другой внутренний порт"; steps_done; return 1 ;;
  esac
  [[ "$out" == *RP:VALID* ]] || { fail "$W не запустился" docker "$out"; steps_done; return 1; }
  [[ "$out" == *RP:UFW80* ]] && info "Открыл 80/tcp в ufw — нужен $W для продления сертификата"
  [[ "$out" == *RP:RENEW_WEBROOT* ]] && info "Сертификат домена уже был (Hysteria2) — продление переключил на nginx (webroot), порт 80 больше не нужен свободным"
  green "✔ $W работает: https://$dom → 127.0.0.1:$port"
  out=$(run_on "$t" "$(ss_site_script "$dom" "$SS_KIND")" 2>&1 </dev/null)
  local kn; kn=$(ss_label)
  [[ "$out" == *RP:SITE_OK* ]] && green "✔ Сайт-заглушка: $kn" || yel "⚠ Сайт-заглушка не записался — осталась простая страница"
  [[ -n "${SS_RANDOM:-}" ]] && echo "  Заменить на другой или свой сайт: Ноды → Selfsteal для Reality → Сменить сайт-заглушку"

  step "Проверяю сертификат"
  if [[ "$inst" == *RP:CERT* && "$inst" != *RP:CERT_FAIL* ]]; then green "✔ Сертификат Let's Encrypt выпущен"
  else yel "⚠ Сертификат пока не выпущен — обычно A-запись не указывает на ноду или порт 80 закрыт у хостера."
       if [[ "$web" == caddy ]]; then todo "Caddy будет пробовать сам; логи: docker logs --tail 30 selfsteal"
       else todo "сайт пока с временным сертификатом; когда A-запись заработает — запусти установку selfsteal ещё раз"; fi
  fi

  step "Настройки Reality"
  if [[ -n "${SS_NOREALITY:-}" ]]; then info "Reality настрою дальше: новый профиль под этот сайт"
  elif [[ -f "$RW_DIR/.env" ]] && docker ps --format '{{.Names}}' 2>/dev/null | grep -qx remnawave; then
    reality_apply "$dom" "127.0.0.1:$port" || { echo; bold "  Пропиши в inbound Reality (панель → Конфиг-профили):"; reality_snippet "$dom" "$port"; }
  else
    echo; bold "  Пропиши в inbound Reality (панель → Конфиг-профили):"; reality_snippet "$dom" "$port"
  fi
  steps_done "Selfsteal"
  [[ -n "${SS_NOCHECK:-}" ]] && return 0
  echo; ss_check_outside "$t" || echo "  Проверить ещё раз, когда поправишь: Ноды → Selfsteal для Reality → Проверить снаружи"
  echo "  Посмотреть сайт в браузере: Ноды → Selfsteal для Reality → Посмотреть сайт (порт только для тебя)"
  return 0
}

selfsteal_remove() {
  PT_LOCAL=1 pick_targets "ГДЕ УБРАТЬ SELFSTEAL" || { echo "  Отменено."; return $RP_CANCEL; }
  local t out
  for t in "${TARGETS[@]}"; do
    [[ "$t" == local ]] && ss_panel_on && { panel_selfsteal_rm; continue; }
    out=$(run_on "$t" "$(selfsteal_rm_script)" 2>&1)
    [[ "$out" == *RP:REMOVED* ]] && green "✔ $(target_name "$t"): selfsteal удалён" || { yel "⚠ $(target_name "$t"): не получилось"; why_first "$out" ssh; }
  done
  yel "  Не забудь вернуть в inbound Reality прежний target и serverNames."
}

selfsteal_menu() {
  local c st
  while true; do
    screen "Selfsteal для Reality"; echo
    st=$(docker ps -a --filter name=^selfsteal$ --format '{{.Status}}' 2>/dev/null)
    box_top
    if ss_panel_on; then
      local pw; pw=$(sed 's/panel-//' "$SS_DIR/web")
      box_line "$(dot ok) $(padr "Этот сервер" 12)$(ss_panel_dom) · веб-сервер панели ($pw)"
    elif [[ -n "$st" ]]; then
      local sd sw; sd=$(cat "$SS_DIR/domain" 2>/dev/null || grep -m1 -oE '^https://[^ ]+' "$SS_DIR/Caddyfile" 2>/dev/null | sed 's|https://||')
      sw=$(cat "$SS_DIR/web" 2>/dev/null || echo caddy)
      box_line "$(dot ok) $(padr "Этот сервер" 12)$sd · $sw · $st"
    else box_line "$(dot warn) $(padr "Этот сервер" 12)${C0}не установлен"; fi
    box_bottom
    echo "  Reality маскируется под твой собственный сайт на домене ноды, а не под чужой."
    echo "  Сайт с настоящим сертификатом, его не заблокировать «за компанию» с чужим SNI."
    section "ДЕЙСТВИЯ"
    item 1 "Установить selfsteal" "здесь или на ноде по SSH"
    item 2 "Сменить сайт-заглушку" "блог, кофейня, IT-студия…"
    item 3 "Проверить снаружи" "открывается ли https://домен, как в браузере"
    item 4 "Посмотреть сайт" "отдельный порт, открыт только для твоего IP"
    item 5 "Удалить selfsteal"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Selfsteal: установка" selfsteal_install; pause ;;
      2) run_action "Selfsteal: сайт-заглушка" selfsteal_site_change; pause ;;
      3) run_action "Selfsteal: проверка снаружи" ss_check_outside; pause ;;
      4) run_action "Selfsteal: просмотр сайта" ss_preview; pause ;;
      5) run_action "Selfsteal: удаление" selfsteal_remove; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- IPv6 ----------
IPV6_CONF="/etc/sysctl.d/99-remnapilot-ipv6.conf"

ipv6_script() { # off|on
  cat <<EOF
c="\${SSH_CONNECTION%% *}"
if [ "$1" = off ]; then
  case "\$c" in *:*) case "\$c" in ::ffff:*) ;; *) echo "RP:SSH6 \$c"; exit 3 ;; esac ;; esac
  printf 'net.ipv6.conf.all.disable_ipv6 = 1\nnet.ipv6.conf.default.disable_ipv6 = 1\nnet.ipv6.conf.lo.disable_ipv6 = 0\n' > $IPV6_CONF
  sysctl -q -p $IPV6_CONF >/dev/null 2>&1
else
  rm -f $IPV6_CONF
  sysctl -q -w net.ipv6.conf.all.disable_ipv6=0 net.ipv6.conf.default.disable_ipv6=0 >/dev/null 2>&1
  for i in /proc/sys/net/ipv6/conf/*/disable_ipv6; do echo 0 > "\$i" 2>/dev/null; done
fi
echo "RP:STATE \$(cat /proc/sys/net/ipv6/conf/all/disable_ipv6 2>/dev/null) \$(ip -6 addr show scope global 2>/dev/null | grep -c inet6)"
EOF
}

ipv6_line() { # 0/1 disable, число адресов
  if [[ "$1" == 1 ]]; then echo "${C_WARN}выключен${C0}"
  elif (( ${2:-0} > 0 )); then echo "${C_OK}включён${C0} · адресов: $2"
  else echo "включён · ${C_MUT}внешнего адреса IPv6 нет${C0}"; fi
}

ipv6_set() { # off|on
  local h="ГДЕ ВЫКЛЮЧИТЬ IPV6"; [[ "$1" == on ]] && h="ГДЕ ВКЛЮЧИТЬ IPV6"
  PT_LOCAL=1 pick_targets "$h" || { echo "  Отменено."; return $RP_CANCEL; }
  local t out bad=0 s
  for t in "${TARGETS[@]}"; do
    out=$(run_on "$t" "$(ipv6_script "$1")" 2>&1 </dev/null)
    case "$out" in
      *RP:SSH6*)  fail "$(target_name "$t"): ты подключён по IPv6 (${out##*RP:SSH6 }) — выключение оборвёт SSH"; todo "подключись по IPv4 и повтори"; bad=1 ;;
      *RP:STATE*) s=${out##*RP:STATE }; green "✔ $(target_name "$t"): IPv6 $(ipv6_line ${s% *} ${s#* })" ;;
      *)          fail "$(target_name "$t"): не получилось"; why_first "$out" ssh; bad=1 ;;
    esac
  done
  [[ "$1" == on ]] && echo "  Внешний адрес IPv6 вернётся сам через минуту-две (или после перезагрузки)."
  [[ "$1" == off ]] && echo "  Настройка сохраняется после перезагрузки ($IPV6_CONF)."
  return $bad
}

ipv6_menu() {
  local c d a
  while true; do
    screen "IPv6"; echo
    d=$(cat /proc/sys/net/ipv6/conf/all/disable_ipv6 2>/dev/null); a=$(ip -6 addr show scope global 2>/dev/null | grep -c inet6)
    box_top; box_line "$(dot "$([[ "$d" == 1 ]] && echo warn || echo ok)") $(padr "Этот сервер" 12)$(ipv6_line "$d" "$a")"; box_bottom
    echo "  Выключи IPv6, если у хостера он кривой: клиенты зависают, сайты определяют не ту страну."
    section "ДЕЙСТВИЯ"
    item 1 "Выключить IPv6" "здесь или на нодах по SSH"
    item 2 "Включить IPv6"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "IPv6: выключить" ipv6_set off; pause ;;
      2) run_action "IPv6: включить" ipv6_set on; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- добавить ноду в панель: установка по SSH + регистрация через API ----------
node_web_ask() { # → NODE_WEB: caddy | nginx | пусто (без веб-сервера)
  section "ВЕБ-СЕРВЕР НА НОДЕ (SELFSTEAL)"
  echo "  Свой сайт на домене ноды с настоящим сертификатом — Reality маскируется под него."
  echo "  Сайт-заглушка выбирается случайно; заменить на другой или свой можно потом."
  item 1 "Caddy" "сам выпускает и продлевает сертификат"
  item 2 "Nginx" "сертификат через certbot, продление само"
  item 3 "Без веб-сервера" "только нода"
  ask "Веб-сервер [1]"; read -r NODE_WEB
  case "${NODE_WEB:-1}" in 1) NODE_WEB=caddy ;; 2) NODE_WEB=nginx ;; 3) NODE_WEB="" ;; *) echo "  Отменено."; return $RP_CANCEL ;; esac
}

node_web_up() { # цель (local | имя|user@host|порт), домен ноды — Nginx/Caddy со случайным сайтом-заглушкой
  [[ -n "${NODE_WEB:-}" ]] || return 0
  if [[ "$1" == local ]] && [[ -f "$RW_DIR/.env" ]] && proxy_find; then   # панель здесь же: порты 80/443 у её веб-сервера
    local d="$2"
    [[ -n "$d" ]] || { pi_ask_domain "Домен ноды для сайта-заглушки (Enter — без сайта)" d 1 || return 0; [[ -n "$d" ]] || return 0; }
    info "Панель на этом же сервере — сайт-заглушку отдаст её веб-сервер на 127.0.0.1:$SS_PANEL_PORT"
    panel_selfsteal_up "$d"; return
  fi
  echo; bold "Ставлю $([[ $NODE_WEB == nginx ]] && echo Nginx || echo Caddy) с сайтом-заглушкой на ноду"
  SS_T="$1" SS_WEB="$NODE_WEB" SS_DOM="$2" SS_RANDOM=1 selfsteal_install
}


node_reweb_ask() { # цель → NODE_REWEB: keep | caddy | nginx | none; NODE_REWEB_DOM — домен сайта
  local out cw="" cd="" c
  out=$(run_on "$1" "$(ss_info_script)" 2>/dev/null </dev/null)
  [[ "$out" =~ RP:SS\ ([a-z-]+)\ ?([^[:space:]]*) ]] && { cw="${BASH_REMATCH[1]}"; cd="${BASH_REMATCH[2]}"; }
  NODE_REWEB_DOM="$cd"
  section "ВЕБ-СЕРВЕР НА НОДЕ (SELFSTEAL)"
  if [[ -n "$cw" ]]; then
    local cl=Caddy; [[ "$cw" == nginx ]] && cl=Nginx; [[ "$cw" == panel-* ]] && cl="веб-сервер панели"
    item 1 "Оставить как есть" "$cl${cd:+ · $cd}"
    item 2 "Caddy" "со случайным сайтом-заглушкой"; item 3 "Nginx" "со случайным сайтом-заглушкой"
    item 4 "Убрать веб-сервер" "сайт-заглушка удалится"
  else
    item 1 "Без веб-сервера" "как сейчас"
    item 2 "Caddy" "со случайным сайтом-заглушкой"; item 3 "Nginx" "со случайным сайтом-заглушкой"
  fi
  ask "Веб-сервер [1]"; read -r c
  case "${c:-1}" in
    1) NODE_REWEB=keep ;; 2) NODE_REWEB=caddy ;; 3) NODE_REWEB=nginx ;;
    4) [[ -n "$cw" ]] || { echo "  Отменено."; return $RP_CANCEL; }; NODE_REWEB=none ;;
    *) echo "  Отменено."; return $RP_CANCEL ;;
  esac
  [[ "$NODE_REWEB" == none ]] && yel "⚠ Если Reality смотрит на этот сайт (target 127.0.0.1:…), верни в inbound прежний target и serverNames."
  return 0
}

node_reweb_apply() { # цель, keep|caddy|nginx|none
  local out
  case "$2" in
    keep) return 0 ;;
    none) if [[ "$1" == local ]] && ss_panel_on; then panel_selfsteal_rm; return; fi
          out=$(run_on "$1" "$(selfsteal_rm_script)" 2>&1 </dev/null)
          [[ "$out" == *RP:REMOVED* ]] && green "✔ Веб-сервер с сайтом-заглушкой убран" || { yel "⚠ Веб-сервер убрать не получилось"; why_first "$out" ssh; return 1; } ;;
    *) if [[ "$1" == local ]] && ss_panel_on; then info "Сайт-заглушку уже отдаёт веб-сервер панели — оставляю"; return 0; fi
       run_on "$1" "$(selfsteal_rm_script)" >/dev/null 2>&1 </dev/null
       NODE_WEB="$2" node_web_up "$1" "$NODE_REWEB_DOM" ;;
  esac
}

pn_pick_profile() { # → PN_PUUID PN_PNAME PN_INB PN_PORTS; 0 — выбран
  local profs n pick i name
  api GET /api/config-profiles || { fail "Не получил профили конфигурации"; cause "$(api_msg)"; return 1; }
  profs=$(jget '"\n".join(p["uuid"]+"\t"+p["name"]+"\t"+",".join(i["uuid"] for i in p.get("inbounds",[]))+"\t"+" ".join(str(i.get("port")) for i in p.get("inbounds",[])) for p in j["response"]["configProfiles"])' <<< "$API_OUT")
  [[ -n "$profs" ]] || { fail "В панели нет профиля конфигурации"; todo "создай его: Ноды → Готовые профили Xray"; return 1; }
  n=$(wc -l <<< "$profs")
  if (( n > 1 )); then
    section "ПРОФИЛЬ КОНФИГУРАЦИИ"
    i=0; while IFS=$'\t' read -r _ name _ _; do i=$((i+1)); item $i "$name"; done <<< "$profs"
    ask "Профиль [1]"; read -r pick; pick="${pick:-1}"
    [[ "$pick" =~ ^[0-9]+$ ]] && (( pick >= 1 && pick <= n )) || { echo "  Отменено."; return $RP_CANCEL; }
  else pick=1; fi
  IFS=$'\t' read -r PN_PUUID PN_PNAME PN_INB PN_PORTS <<< "$(sed -n "${pick}p" <<< "$profs")"
}

pn_register() { # имя, адрес, порт → нода в панели, ждём подключения; PN_UUID
  local body i st
  body=$(N="$1" A="$2" P="$3" CC="${NODE_CC:-XX}" U="$PN_PUUID" I="$PN_INB" python3 -c 'import json,os
print(json.dumps({"name":os.environ["N"][:30],"address":os.environ["A"],"port":int(os.environ["P"]),"countryCode":os.environ.get("CC") or "XX",
 "configProfile":{"activeConfigProfileUuid":os.environ["U"],"activeInbounds":[x for x in os.environ["I"].split(",") if x]}}))')
  api POST /api/nodes "$body" || { fail "Нода не добавилась в панель"; cause "$(api_msg)"; todo "добавь вручную: панель → Ноды → + , адрес $2, порт $3"; return 1; }
  PN_UUID=$(jget 'j["response"]["uuid"]' <<< "$API_OUT")
  green "✔ В панели: «$1» ($2:$3), профиль «$PN_PNAME»"
  step "Жду, пока панель подключится к ноде"
  for i in $(seq 1 20); do
    api GET "/api/nodes/$PN_UUID" && st=$(jget 'j["response"]["isConnected"]' <<< "$API_OUT")
    [[ "$st" == true ]] && break; sleep 3
  done
  if [[ "$st" == true ]]; then green "✔ Нода онлайн"
  else st=$(jget 'j["response"].get("lastStatusMessage") or ""' <<< "$API_OUT"); yel "⚠ Панель пока не подключилась к ноде: $st"
       todo "проверь, что порт ноды открыт для IP панели" "логи ноды: docker logs --tail 30 remnanode"; fi
}

node_add_remote() {
  need_panel || return 1
  api_ready || return $?
  local host sport hh nport dom name key pip log rc addr a
  echo "Поставлю ноду на другой сервер по SSH и сразу добавлю её в панель — SECRET_KEY копировать не нужно."
  ask "Сервер ноды (user@IP или домен, по умолчанию root@)"; read -r host; [[ -n "$host" ]] || { echo "  Отменено."; return $RP_CANCEL; }
  [[ "$host" == *@* ]] || host="root@$host"; hh="${host#*@}"
  ask "SSH-порт [22]"; read -r sport; sport="${sport:-22}"
  [[ "$sport" =~ ^[0-9]+$ ]] || { fail "Некорректный порт: $sport"; return 1; }
  ask "Порт ноды (NODE_PORT) [2222]"; read -r nport; nport="${nport:-2222}"
  [[ "$nport" =~ ^[0-9]+$ ]] && (( nport > 0 && nport < 65536 )) || { fail "Некорректный порт: $nport"; return 1; }
  local defd=""; [[ "$hh" =~ ^[0-9.]+$ || "$hh" == *:* ]] || defd="$hh"
  ask "Домен ноды${defd:+ [$defd]} (Enter — ${defd:+этот, }без домена — по IP)"; read -r dom; dom=$(clean_domain "${dom:-$defd}")
  [[ -z "$dom" ]] || valid_domain "$dom" || { fail "«$dom» — не похоже на домен"; return 1; }
  name="${dom:-$hh}"; ask "Имя ноды в панели [$name]"; read -r a; name="${a:-$name}"
  ask_country "$(ip_of "$hh")"
  node_web_ask || return $?
  local auto=""
  if [[ -n "$NODE_WEB" ]]; then
    section "ПРОФИЛЬ ДЛЯ НОДЫ"
    item 1 "Новый Reality под сайт-заглушку" "порт 443, ключи, сквады и хост — сам (рекомендуется)"
    item 2 "Выбрать существующий профиль"
    ask "Профиль [1]"; read -r a
    case "${a:-1}" in 1) auto=1 ;; 2) ;; *) echo "  Отменено."; return $RP_CANCEL ;; esac
    if [[ -n "$auto" && -z "$dom" ]]; then
      pi_ask_domain "Домен ноды для сайта-заглушки (A-запись на ${hh})" dom || { echo "  Отменено."; return $RP_CANCEL; }
    fi
  fi
  [[ -n "$auto" ]] || pn_pick_profile || return $?
  node_warp_ask
  pip=$(curl -4 -s --max-time 5 https://ifconfig.me)

  steps 3
  step "Ставлю ноду на $hh"
  api GET /api/keygen; key=$(jget 'j["response"].get("secretKey") or j["response"].get("pubKey")' <<< "$API_OUT")
  [[ -n "$key" ]] || { fail "Панель не отдала SECRET_KEY"; cause "$(api_msg)"; steps_done; return 1; }
  log=$(mktemp)
  node_script "$nport" "$key" "$pip" | ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 -p "$sport" "$host" "$(ssh_target "$host")" >"$log" 2>&1
  rc=$?
  (( rc == 0 )) || { fail "Нода не установилась на $hh"; why_first "$(tail -c 8000 "$log")" ssh docker apt; rm -f "$log"; steps_done; return 1; }
  rm -f "$log"; green "✔ Нода установлена, порт $nport открыт только для панели (${pip:-?})"
  node_list_add "${name// /_}" "$host" "$sport" >/dev/null 2>&1

  local nt="${name// /_}|$host|$sport"
  if [[ -n "$auto" ]]; then
    [[ -n "$dom" ]] && node_domain_check "$dom" "$(ip_of "$hh")"
    if SS_NOREALITY=1 SS_NOCHECK=1 node_web_up "$nt" "$dom" && ra_profile "$dom" 9443 443; then
      PN_PUUID="$RA_PUUID" PN_INB="$RA_INB" PN_PNAME="$RA_NAME"
    else
      yel "⚠ Сайт-заглушка или профиль не получились — выбери профиль для ноды сам"; auto=""; NODE_WEB=""
      pn_pick_profile || { steps_done; return 1; }
    fi
  fi
  step "Добавляю ноду в панель"
  addr="${dom:-$(ip_of "$hh")}"; addr="${addr:-$hh}"
  [[ -n "$dom" && -z "$auto" ]] && node_domain_check "$dom" "$(ip_of "$hh")"
  pn_register "$name" "$addr" "$nport" || { steps_done; return 1; }
  steps_done "Нода в панели"
  if [[ -n "$auto" ]]; then
    ra_host "$dom" 443 "$PN_UUID" "$name Reality"
    open_port_on "$nt" 443/tcp
  else
    node_web_up "$nt" "$dom"
  fi
  node_warp_up "$nt"
  if [[ -n "$auto" ]]; then
    echo; local k; for k in 1 2 3; do ss_check_outside "$nt" >/dev/null 2>&1 && break; sleep 5; done
    ss_check_outside "$nt"
  fi
  return 0
}

panel_node_install() { # «Панель + нода на одном сервере»: нет панели — сначала ставим её
  if [[ ! -f "$RW_DIR/.env" ]]; then
    info "Панели на этом сервере ещё нет — сначала поставлю её, потом ноду."
    panel_install || return $?
    echo
  fi
  panel_node_local
}

panel_node_reinstall() { # «Переустановить панель + ноду»
  panel_reinstall || return $?
  node_dir >/dev/null 2>&1 || { yel "⚠ Ноды на этом сервере нет — переустановил только панель."; return 0; }
  echo; NR_YES=1 TARGETS_FORCE=local node_reinstall
}

# ---------- WARP при установке ноды ----------
node_warp_ask() { # → NODE_WARP: 1 | пусто
  local a
  ask "WARP на ноде — ChatGPT, Gemini, Netflix через Cloudflare? [y/N]"; read -r a
  [[ "$a" =~ ^[YyДд]$ ]] && NODE_WARP=1 || NODE_WARP=""
  return 0
}

node_warp_up() { # цель
  [[ -n "${NODE_WARP:-}" ]] || return 0
  local out r; echo; bold "Ставлю WARP на ноду"
  out=$(run_on "$1" "$(warp_script_install)" 2>&1 </dev/null)
  r=$(grep -m1 '^RESULT' <<< "$out")
  if [[ "$r" == "RESULT OK"* ]]; then green "✔ WARP: ${r#RESULT OK }"; echo; warp_snippet
  else yel "⚠ WARP не встал: ${r#RESULT FAIL }"; grep -v '^RESULT' <<< "$out" | tail -3 | sed 's/^/    /'
       todo "поставить позже: Ноды → WARP на ноде"; fi
  return 0
}

# ---------- сайт-заглушка на сервере панели (панель + нода на одном сервере) ----------
# Сайт отдаёт веб-сервер панели (Nginx или Caddy) на домене ноды, только на 127.0.0.1:8443; Reality ноды смотрит туда.
SS_PANEL_PORT=8443
# Файлы — в /opt/selfsteal (как у обычного selfsteal), поэтому «Сменить сайт-заглушку» работает так же.
ss_panel_on()  { [[ "$(cat "$SS_DIR/web" 2>/dev/null)" == panel-* ]]; }
ss_panel_dom() { ss_panel_on && cat "$SS_DIR/domain" 2>/dev/null; }

ss_mount() { # compose add|rm — каталог selfsteal в volumes и порт 127.0.0.1:8443 в ports веб-сервера панели
  local c="$1" v="$SS_DIR:$SS_DIR:ro" p="127.0.0.1:$SS_PANEL_PORT:$SS_PANEL_PORT"
  if [[ "$2" == add ]]; then
    grep -q "$SS_DIR:$SS_DIR" "$c" || L="      - $v" perl -0pi -e '$ok = s{^(    volumes:[ \t]*\n)}{$1$ENV{L}\n}m; END { exit !$ok }' "$c" || return 1
    grep -q "$p" "$c" || L="      - '$p'" perl -0pi -e '$ok = s{^(    ports:[ \t]*\n)}{$1$ENV{L}\n}m; END { exit !$ok }' "$c" || return 1
  else
    S="$SS_DIR" P="$p" perl -ni -e 'print unless /^\s*-\s*\Q$ENV{S}:$ENV{S}\E/ || /^\s*-\s*.?\Q$ENV{P}\E/' "$c"
  fi
}

ss_caddy_block() { # Caddyfile, домен — блок сайта между маркерами; пустой домен — убрать
  local f="$1" new; new=$(D="$2" R="$SS_DIR/html" P="$SS_PANEL_PORT" perl -0777 -e '
    my $t = <STDIN>; $t =~ s/\n?^# rp-selfsteal begin\n.*?^# rp-selfsteal end\n//gms;
    $t =~ s/\n*\z/\n/;
    $t .= "\n# rp-selfsteal begin\nhttps://$ENV{D}:$ENV{P} {\n    root * $ENV{R}\n    file_server\n}\n# rp-selfsteal end\n" if $ENV{D} ne "";
    print $t;' < "$f") || return 1
  printf '%s\n' "$new" > "$f"
}

ss_nginx_block() { # домен → server {} для сайта-заглушки
  printf '%s\n' "server {" "    server_name $1;" "    listen $SS_PANEL_PORT ssl;" "    http2 on;" \
    "    ssl_certificate \"$SS_DIR/ssl/fullchain.pem\";" "    ssl_certificate_key \"$SS_DIR/ssl/privkey.key\";" \
    "    root $SS_DIR/html;" "    index index.html;" '    location / { try_files $uri $uri/ /index.html; }' "}"
}

panel_selfsteal_up() { # домен ноды — сайт-заглушка через веб-сервер панели, Reality → 127.0.0.1:443
  local dom="$1" cdir comp out bk k W
  need_proxy || return 1
  cdir=$(dirname "$PROXY_FILE"); comp="$cdir/docker-compose.yml"; [[ -f "$comp" ]] || comp="$cdir/compose.yml"
  [[ -f "$comp" ]] || { fail "Не нашёл docker-compose веб-сервера панели"; cause "ожидал его рядом с $PROXY_FILE"; return 1; }
  docker ps -a --format '{{.Names}}' 2>/dev/null | grep -qx selfsteal && { fail "Selfsteal уже стоит отдельным контейнером"; todo "сначала удали его: Ноды → Selfsteal для Reality → Удалить"; return 1; }
  [[ "$PROXY_KIND" == nginx ]] && W=Nginx || W=Caddy
  port_busy "$SS_PANEL_PORT" && { fail "Порт $SS_PANEL_PORT занят: $(port_owner "$SS_PANEL_PORT")"; cause "сайт-заглушка слушает 127.0.0.1:$SS_PANEL_PORT"; todo "освободи порт и запусти ещё раз"; return 1; }
  echo; bold "Ставлю сайт-заглушку на $dom через веб-сервер панели ($W)"
  ss_random
  mkdir -p "$SS_DIR/html" "$SS_DIR/ssl"
  find "$SS_DIR/html" -mindepth 1 -delete 2>/dev/null; ss_site "$SS_KIND" "$dom" "$SS_DIR/html"; chmod -R a+rX "$SS_DIR/html"
  echo "$dom" > "$SS_DIR/domain"; echo "panel-$PROXY_KIND" > "$SS_DIR/web"
  bk=$(proxy_backup selfsteal); cp -a "$comp" "$comp.bak-selfsteal"
  if [[ "$PROXY_KIND" == nginx ]]; then
    if [[ ! -s "$SS_DIR/ssl/fullchain.pem" ]]; then
      openssl req -x509 -nodes -newkey rsa:2048 -days 7 -subj "/CN=$dom" \
        -keyout "$SS_DIR/ssl/privkey.key" -out "$SS_DIR/ssl/fullchain.pem" >/dev/null 2>&1
    fi
    chmod 644 "$SS_DIR/ssl/privkey.key" "$SS_DIR/ssl/fullchain.pem" 2>/dev/null
    http_edit "$PROXY_FILE" rp-selfsteal "$(ss_nginx_block "$dom")"
  else
    ss_caddy_block "$PROXY_FILE" "$dom"
  fi
  if ! ss_mount "$comp" add; then
    cat "$bk" > "$PROXY_FILE"; rm -f "$SS_DIR/web" "$SS_DIR/domain"
    fail "Не получилось добавить каталог сайта в docker-compose веб-сервера"; cause "нет строки «volumes:» в $comp"; return 1
  fi
  PROXY_LOG=""
  if ! { out=$(cd "$(dirname "$comp")" && docker compose up -d 2>&1) && sleep 2 && proxy_reload; }; then
    cat "$bk" > "$PROXY_FILE"; cp -a "$comp.bak-selfsteal" "$comp"; (cd "$(dirname "$comp")" && docker compose up -d >/dev/null 2>&1)
    rm -f "$SS_DIR/web" "$SS_DIR/domain"
    fail "Веб-сервер не принял сайт-заглушку — вернул как было"; log_tail "${PROXY_LOG:-$out}" 6; return 1
  fi
  green "✔ Сайт-заглушка: $(ss_label) — $dom на 127.0.0.1:$SS_PANEL_PORT (снаружи не виден)"
  if [[ "$PROXY_KIND" == nginx ]]; then
    if CERT_KEY="$SS_DIR/ssl/privkey.key" CERT_FULL="$SS_DIR/ssl/fullchain.pem" CERT_EXTRA="$dom" issue_cert "$dom"; then
      chmod 644 "$SS_DIR/ssl/privkey.key"; proxy_reload
    else yel "⚠ Сертификат для $dom пока не выпущен — сайт работает с временным"; todo "выпусти позже: Панель → Сертификаты"; fi
  else
    for k in $(seq 1 20); do curl -s -o /dev/null --max-time 5 --resolve "$dom:$SS_PANEL_PORT:127.0.0.1" "https://$dom:$SS_PANEL_PORT/" && break; sleep 2; done
    curl -s -o /dev/null --max-time 5 --resolve "$dom:$SS_PANEL_PORT:127.0.0.1" "https://$dom:$SS_PANEL_PORT/" && green "✔ Сертификат выпущен" \
      || yel "⚠ Caddy пока не выпустил сертификат для $dom — будет пробовать сам (A-запись должна указывать на этот сервер)"
  fi
  echo "  Заменить на другой или свой сайт: Ноды → Selfsteal для Reality → Сменить сайт-заглушку"
  if ! reality_apply "$dom" "127.0.0.1:$SS_PANEL_PORT"; then
    echo; bold "  Пропиши в inbound Reality (панель → Конфиг-профили):"
    echo "    target: 127.0.0.1:$SS_PANEL_PORT · serverNames: [\"$dom\"] · порт inbound — не 443 (его занимает веб-сервер панели)"
  fi
  return 0
}

panel_selfsteal_rm() {
  local dom comp cdir acme
  dom=$(ss_panel_dom); need_proxy || return 1
  cdir=$(dirname "$PROXY_FILE"); comp="$cdir/docker-compose.yml"; [[ -f "$comp" ]] || comp="$cdir/compose.yml"
  if [[ "$PROXY_KIND" == nginx ]]; then http_edit "$PROXY_FILE" rp-selfsteal ""; else ss_caddy_block "$PROXY_FILE" ""; fi
  if [[ -f "$comp" ]]; then ss_mount "$comp" rm; (cd "$(dirname "$comp")" && docker compose up -d >/dev/null 2>&1); fi
  proxy_reload >/dev/null 2>&1
  if [[ -n "$dom" ]] && acme=$(acme_bin); then
    "$acme" --remove -d "$dom" >/dev/null 2>&1; rm -rf "$HOME/.acme.sh/$dom" "$HOME/.acme.sh/${dom}_ecc"; rm -f "$HOOK_DIR/$dom"-*.sh
  fi
  rm -rf "$SS_DIR"
  green "✔ Сайт-заглушка ${dom:+$dom }убран из веб-сервера панели"
}

# ---------- кто занял порт 80 и как его освободить ----------
port80_owner_script() { # → «RP:OWNER docker ИМЯ» | «RP:OWNER systemd ЮНИТ» | «RP:OWNER proc ИМЯ» | «RP:FREE»
  cat <<'EOF'
l=$(ss -ltnpH 'sport = :80' 2>/dev/null | head -1)
[ -n "$l" ] || { echo RP:FREE; exit 0; }
pid=$(echo "$l" | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2)
name=$(echo "$l" | grep -o '"[^"]*"' | head -1 | tr -d '"')
if command -v docker >/dev/null 2>&1; then
  c=$(docker ps --format '{{.Names}} {{.Ports}}' 2>/dev/null | grep -E '(0\.0\.0\.0|\[::\]|:::):80->' | head -1 | cut -d' ' -f1)
  if [ -z "$c" ] && [ -n "$pid" ]; then
    id=$(grep -oE '[0-9a-f]{64}' /proc/$pid/cgroup 2>/dev/null | head -1)
    [ -n "$id" ] && c=$(docker ps --no-trunc --format '{{.ID}} {{.Names}}' | awk -v i="$id" '$1==i{print $2}')
  fi
  [ -n "$c" ] && { echo "RP:OWNER docker $c"; exit 0; }
fi
if [ -n "$pid" ]; then
  u=$(grep -oE '[A-Za-z0-9@._-]+\.service' /proc/$pid/cgroup 2>/dev/null | head -1)
  [ -n "$u" ] && { echo "RP:OWNER systemd $u"; exit 0; }
fi
echo "RP:OWNER proc ${name:-неизвестно}"
EOF
}

port80_free() { # цель, кем занят (вывод port80_owner_script) → 0, если освободили
  local t="$1" o="$2" kind nm a out
  read -r _ kind nm <<< "$(grep -m1 '^RP:OWNER' <<< "$o")"
  [[ -n "$kind" ]] || return 1
  case "$kind" in
    docker)  echo "  Порт 80 занимает docker-контейнер «$nm»." ;;
    systemd) echo "  Порт 80 занимает служба «$nm»." ;;
    *)       echo "  Порт 80 занимает процесс «$nm» — остановить его сам RemnaPilot не может."; return 1 ;;
  esac
  if [[ "$kind" == docker && "$nm" =~ ^(remnawave|caddy$|remnawave-nginx|remnanode) ]]; then
    echo "  Это веб-сервер или контейнер Remnawave — его не трогаю."; return 1
  fi
  ask "Остановить «$nm» и продолжить? Он не будет запускаться сам [y/N]"; read -r a
  [[ "$a" =~ ^[YyДд]$ ]] || return 1
  if [[ "$kind" == docker ]]; then out=$(run_on "$t" "docker update --restart=no '$nm' >/dev/null 2>&1; docker stop '$nm' >/dev/null && echo RP:STOPPED" 2>&1 </dev/null)
  else out=$(run_on "$t" "systemctl disable --now '$nm' >/dev/null 2>&1 && echo RP:STOPPED" 2>&1 </dev/null); fi
  [[ "$out" == *RP:STOPPED* ]] || { yel "⚠ Не получилось остановить «$nm»"; return 1; }
  local back="systemctl enable --now $nm"; [[ "$kind" == docker ]] && back="docker update --restart=unless-stopped $nm && docker start $nm"
  green "✔ «$nm» остановлен"; echo "  Вернуть: $back"
}
