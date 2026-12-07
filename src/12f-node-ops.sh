
# ---------- ноды: страна, Reality под сайт-заглушку, диагностика, блокировки из РФ, бэкап и перенос ----------

# ---------- страна и флаг по IP ----------
ip_country() { # IP → код страны (DE) или пусто
  local c
  c=$(curl -s --max-time 5 "https://ipinfo.io/$1/country" 2>/dev/null | tr -d '[:space:]')
  [[ "$c" =~ ^[A-Z]{2}$ ]] || c=$(curl -s --max-time 5 "http://ip-api.com/line/$1?fields=countryCode" 2>/dev/null | tr -d '[:space:]')
  [[ "$c" =~ ^[A-Z]{2}$ ]] && echo "$c"
}

flag_of() { # DE → 🇩🇪
  [[ "$1" =~ ^[A-Za-z]{2}$ ]] || return 0
  python3 -c 'import sys; print("".join(chr(0x1F1E6 + ord(x) - 65) for x in sys.argv[1].upper()))' "$1"
}

ask_country() { # IP → NODE_CC (код страны, по умолчанию — по IP)
  local def c fl=""; def=$(ip_country "$1"); [[ -n "$def" ]] && fl=" [$def $(flag_of "$def")]"
  ask "Страна ноды$fl (код из 2 букв)"; read -r c; c="${c:-$def}"; c="${c^^}"
  [[ "$c" =~ ^[A-Z]{2}$ ]] || c="XX"
  NODE_CC="$c"
}

node_flags() { # проставить страну всем нодам без неё (XX) — по IP адреса ноды
  need_panel || return 1; api_ready || return $?
  api GET /api/nodes || { fail "Не получил список нод"; cause "$(api_msg)"; return 1; }
  local lines u nm addr cc ip new="" n=0 a all
  lines=$(jget '"\n".join(n["uuid"]+"\t"+n["name"]+"\t"+n["address"]+"\t"+(n.get("countryCode") or "XX") for n in j["response"])' <<< "$API_OUT")
  [[ -n "$lines" ]] || { yel "В панели нет нод."; return 0; }
  ask "Определить заново страну всех нод, а не только без флага? [y/N]"; read -r all
  section "СТРАНЫ НОД"
  while IFS=$'\t' read -r u nm addr cc; do
    [[ "$cc" == XX || "$all" =~ ^[YyДд]$ ]] || { box_line "$(dot ok) $(padr "$nm" 18)$cc $(flag_of "$cc")"; continue; }
    ip=$(ip_of "$addr"); local det=""; [[ -n "$ip" ]] && det=$(ip_country "$ip")
    if [[ -n "$det" && "$det" != "$cc" ]]; then box_line "$(dot warn) $(padr "$nm" 18)$cc → $det $(flag_of "$det")"; new+="$u"$'\t'"$nm"$'\t'"$det"$'\n'; n=$((n+1))
    elif [[ -z "$det" ]]; then local pn; pn=$(padr "$nm" 18); box_line "$(dot warn) ${pn}не определил ($addr)"
    else box_line "$(dot ok) $(padr "$nm" 18)$cc $(flag_of "$cc")"; fi
  done <<< "$lines"
  (( n )) || { echo; green "✔ Менять нечего"; return 0; }
  ask "Записать страны в панель ($n)? [Y/n]"; read -r a; [[ "$a" =~ ^[NnНн]$ ]] && { echo "  Отменено."; return $RP_CANCEL; }
  while IFS=$'\t' read -r u nm cc; do
    [[ -n "$u" ]] || continue
    api PATCH /api/nodes "{\"uuid\":\"$u\",\"countryCode\":\"$cc\"}" && green "✔ $nm: $cc $(flag_of "$cc")" || yel "⚠ $nm: $(api_msg)"
  done <<< "$new"
}

# ---------- Reality под сайт-заглушку: профиль, сквады, хост — без ручной настройки ----------
ra_profile() { # домен, порт сайта, порт Reality → RA_PUUID RA_INB RA_NAME (профиль с одним inbound Reality)
  local dom="$1" sp="$2" pr="$3" body taken tags i
  XT_PK=""; xt_keys || { fail "Не получилось создать ключ Reality"; return 1; }
  api GET /api/config-profiles || { fail "Не получил профили"; cause "$(api_msg)"; return 1; }
  taken=$(jget '" ".join(p["name"] for p in j["response"]["configProfiles"])' <<< "$API_OUT")
  tags=$(jget '" ".join(i["tag"] for p in j["response"]["configProfiles"] for i in p.get("inbounds",[]))' <<< "$API_OUT")
  RA_NAME="RP-Reality-${dom%%.*}"
  [[ " $taken " == *" $RA_NAME "* ]] && for i in $(seq 2 99); do [[ " $taken " == *" $RA_NAME-$i "* ]] || { RA_NAME="$RA_NAME-$i"; break; }; done
  body=$(TAKEN="$tags" NAME="$RA_NAME" SNI="$dom" TARGET="127.0.0.1:$sp" PK="$XT_PK" SID="$(openssl rand -hex 8)" XPATH="/x" SSL="$NODE_SSL" \
         P_REALITY="$pr" P_XHTTP=8443 P_TROJAN=443 P_HY2=443 python3 -c "$XT_PY" reality) || { fail "Не собрал профиль"; return 1; }
  api POST /api/config-profiles "$body" || { fail "Панель не приняла профиль"; cause "$(api_msg)"; return 1; }
  RA_PUUID=$(jget 'j["response"]["uuid"]' <<< "$API_OUT")
  RA_INB=$(jget 'j["response"]["inbounds"][0]["uuid"]' <<< "$API_OUT")
  green "✔ Профиль «$RA_NAME»: VLESS Reality :$pr → сайт 127.0.0.1:$sp, SNI $dom"
  # inbound — во все сквады, иначе пользователи его не увидят
  if api GET /api/internal-squads; then
    local sq s add; sq=$(jget '"\n".join(s["uuid"] for s in j["response"]["internalSquads"])' <<< "$API_OUT"); local sj="$API_OUT"
    for s in $sq; do
      add=$(S="$s" N="$RA_INB" python3 -c 'import json,sys,os
j=json.load(sys.stdin)["response"]["internalSquads"]; q=next(x for x in j if x["uuid"]==os.environ["S"])
old=[i["uuid"] for i in q.get("inbounds",[])]; print(json.dumps({"uuid":q["uuid"],"inbounds":old+[os.environ["N"]]}))' <<< "$sj")
      api PATCH /api/internal-squads "$add" >/dev/null || yel "⚠ Сквад не обновился: $(api_msg)"
    done
    local nsq; nsq=$(wc -w <<< "$sq"); [[ -n "$sq" ]] && green "✔ Inbound добавлен в сквады ($nsq)"
  fi
}

ra_host() { # домен, порт Reality, uuid ноды, имя — хост для клиентов
  local body; body=$(PU="$RA_PUUID" IU="$RA_INB" R="$4" A="$1" P="$2" N="$3" python3 -c 'import json,os
print(json.dumps({"inbound":{"configProfileUuid":os.environ["PU"],"configProfileInboundUuid":os.environ["IU"]},"remark":os.environ["R"][:40],
 "address":os.environ["A"],"port":int(os.environ["P"]),"sni":os.environ["A"],"nodes":[os.environ["N"]]}))')
  api POST /api/hosts "$body" && green "✔ Хост для клиентов: $1:$2 (SNI $1)" || yel "⚠ Хост не создан: $(api_msg)"
}

open_port_on() { # цель, «443/tcp»
  local out; out=$(run_on "$1" "if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then ufw allow $2 >/dev/null && echo RP:OPEN; else echo RP:NOFW; fi" 2>&1 </dev/null)
  [[ "$out" == *RP:OPEN* ]] && green "✔ Порт $2 открыт в firewall ноды"
  return 0
}

# ---------- диагностика ноды ----------
diag_script() {
  cat <<'EOF'
p() { echo "RP:D $1|$2|$3"; }
if ! command -v docker >/dev/null 2>&1; then p docker bad "Docker не установлен"; exit 0; fi
d=""; for x in /opt/remnanode /opt/remnawave-node /opt/remnawave; do
  for f in docker-compose.yml compose.yml; do [ -f "$x/$f" ] && grep -q 'remnawave/node' "$x/$f" && { d=$x; break 2; }; done
done
st=$(docker inspect -f '{{.State.Status}} {{.RestartCount}}' remnanode 2>/dev/null)
if [ -z "$st" ]; then p node bad "контейнера remnanode нет${d:+ (каталог $d)}"
else set -- $st; [ "$1" = running ] && { [ "${2:-0}" -gt 3 ] && p node warn "работает, перезапусков: $2" || p node ok "работает"; } || p node bad "контейнер: $1"; fi
np=""; [ -n "$d" ] && np=$(grep -hoE '^(NODE_PORT|APP_PORT)=[0-9]+' "$d/.env" "$d"/docker-compose.yml 2>/dev/null | head -1 | cut -d= -f2)
[ -n "$np" ] && { ss -ltnH "sport = :$np" | grep -q . && p nodeport ok "порт ноды $np слушается" || p nodeport bad "порт ноды $np не слушается"; }
xp=$(ss -ltnpH 2>/dev/null | grep -E '"(xray|rw-core)"' | awk '{print $4}' | sed 's/.*://' | sort -un | tr '\n' ' ')
xu=$(ss -lunpH 2>/dev/null | grep -E '"(xray|rw-core)"' | awk '{print $4}' | sed 's/.*://' | sort -un | tr '\n' ' ')
[ -n "$xp$xu" ] && p xray ok "Xray слушает: ${xp:+TCP $xp}${xu:+UDP $xu}" || p xray bad "Xray не слушает ни одного порта"
case " $xp " in *" 443 "*) p x443 ok "443/tcp — Xray" ;; *) o=$(ss -ltnpH 'sport = :443' | grep -o '"[^"]*"' | head -1); [ -n "$o" ] && p x443 warn "443/tcp занят: $o" || p x443 warn "на 443/tcp никого" ;; esac
if [ -d /opt/selfsteal ]; then
  sd=$(cat /opt/selfsteal/domain 2>/dev/null); sw=$(cat /opt/selfsteal/web 2>/dev/null || echo caddy)
  sp=$(grep -m1 -oE 'https_port [0-9]+' /opt/selfsteal/Caddyfile 2>/dev/null | grep -oE '[0-9]+'); [ -n "$sp" ] || sp=$(grep -m1 -oE 'listen 127\.0\.0\.1:[0-9]+' /opt/selfsteal/nginx.conf 2>/dev/null | grep -oE '[0-9]+$')
  case "$sw" in panel-*) sp=8443 ;; esac
  end=$(echo | timeout 6 openssl s_client -connect "127.0.0.1:${sp:-9443}" -servername "$sd" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)
  iss=$(echo | timeout 6 openssl s_client -connect "127.0.0.1:${sp:-9443}" -servername "$sd" 2>/dev/null | openssl x509 -noout -issuer 2>/dev/null)
  if [ -n "$end" ]; then
    left=$(( ( $(date -d "$end" +%s) - $(date +%s) ) / 86400 ))
    case "$iss" in *"Let's Encrypt"*|*"ZeroSSL"*|*"R1"*|*"E5"*|*"E6"*|*"R10"*|*"R11"*) real=1 ;; *) real=0 ;; esac
    if [ "$real" = 0 ]; then p cert warn "сертификат сайта временный (самоподписанный)"
    elif [ "$left" -lt 7 ]; then p cert bad "сертификат сайта истекает через $left дн."
    else p cert ok "сертификат сайта ещё $left дн."; fi
  else p cert bad "сайт-заглушка не отвечает на 127.0.0.1:${sp:-9443}"; fi
  p ss ok "selfsteal: $sd · $sw · 127.0.0.1:${sp:-9443}"
fi
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then
  al=$(ufw status | awk '/ALLOW/ && $1 ~ /^[0-9]/ {print $1}' | sort -u | tr '\n' ' ')
  case " $al " in *" 443/tcp "*|*" 443 "*) p fw ok "ufw: открыты $al" ;; *) p fw warn "ufw включён, 443/tcp не открыт (открыты: ${al:-ничего})" ;; esac
else p fw ok "firewall выключен — порты открыты"; fi
ntp=$(timedatectl show -p NTPSynchronized --value 2>/dev/null)
[ "$ntp" = yes ] && p time ok "время синхронизировано" || p time warn "время не синхронизировано (Reality чувствителен к часам)"
du=$(df -P / | awk 'NR==2{gsub("%","",$5); print $5}')
[ "${du:-0}" -ge 90 ] && p disk bad "диск занят на $du%" || { [ "${du:-0}" -ge 80 ] && p disk warn "диск занят на $du%" || p disk ok "диск занят на $du%"; }
ma=$(free -m | awk '/^Mem:/{print $7}')
[ "${ma:-0}" -lt 100 ] && p mem warn "свободно памяти: ${ma} МБ" || p mem ok "свободно памяти: ${ma} МБ"
if command -v warp-cli >/dev/null 2>&1; then warp-cli --accept-tos status 2>/dev/null | grep -qi connected && p warp ok "WARP подключён" || p warp warn "WARP установлен, но не подключён"; fi
EOF
}

diag_hint() { # ключ → что сделать
  case "$1" in
    docker)   echo "поставь ноду: Установка → Нода на этом сервере" ;;
    node)     echo "логи: docker logs --tail 50 remnanode · переустановить: Установка → Переустановить ноду" ;;
    nodeport) echo "панель не достучится до ноды — перезапусти: cd /opt/remnanode && docker compose up -d" ;;
    xray)     echo "Xray стартует, когда панель пришлёт конфиг: нода должна быть онлайн и с профилем" ;;
    x443)     echo "нет inbound на 443: Ноды → Готовые профили Xray → Reality" ;;
    cert)     echo "сертификат выпускается через порт 80: проверь A-запись и порт 80, затем Selfsteal → Установить" ;;
    fw)       echo "ufw allow 443/tcp" ;;
    time)     echo "Сервер → Время (включит синхронизацию)" ;;
    disk)     echo "Сервер → Очистка" ;;
    mem)      echo "Сервер → Swap" ;;
    warp)     echo "Ноды → WARP на ноде" ;;
    panel)    echo "проверь, что порт ноды открыт для IP панели, и логи ноды" ;;
  esac
}

node_diag() {
  PT_LOCAL=1 pick_targets "КАКУЮ НОДУ ПРОВЕРИТЬ" || { echo "  Отменено."; return $RP_CANCEL; }
  local t out k s m bad=0 warn=0 host ip addr pl
  if [[ -f "$RW_DIR/.env" && -s "$API_CONF" ]] && api_ready >/dev/null 2>&1 </dev/null && api GET /api/nodes; then pl="$API_OUT"; fi
  for t in "${TARGETS[@]}"; do
    bad=0; warn=0
    echo; bold "▸ $(target_name "$t")"
    out=$(run_on "$t" "$(diag_script)" 2>&1 </dev/null)
    [[ "$out" == *RP:D* ]] || { fail "Не подключился"; why_first "$out" ssh; continue; }
    box_top
    while IFS='|' read -r k s m; do
      k="${k#RP:D }"
      case "$s" in ok) box_line "$(dot ok) $m" ;; warn) box_line "$(dot warn) $m"; warn=$((warn+1)) ;; *) box_line "$(dot bad) $m"; bad=$((bad+1)) ;; esac
      [[ "$s" != ok ]] && { local h; h=$(diag_hint "$k"); [[ -n "$h" ]] && box_line "     ${C_MUT}→ $h${C0}"; }
    done < <(grep '^RP:D ' <<< "$out")
    # что видит панель
    if [[ -n "${pl:-}" ]]; then
      local ips
      if [[ "$t" == local ]]; then ip=$(curl -4 -s --max-time 5 https://ifconfig.me); ips="$ip $(hostname -I 2>/dev/null) $(ip -4 -o addr show 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | tr '\n' ' ')"
      else host=$(cut -d'|' -f2 <<< "$t"); host="${host#*@}"; ip=$(ip_of "$host"); ips="$ip $host"; fi
      local nrow; nrow=$(IPS="$ips" python3 -c 'import json,sys,os,socket
ips=set(os.environ["IPS"].split())
for n in json.load(sys.stdin)["response"]:
    a=n["address"]
    try: r=socket.gethostbyname(a)
    except Exception: r=a
    if a in ips or r in ips:
        print("\t".join([n["name"], "1" if n.get("isConnected") else "0", (n.get("lastStatusMessage") or "").replace("\n"," ")[:80], str(n.get("xrayVersion") or ""), str(n.get("usersOnline") or 0)])); break' <<< "$pl" 2>/dev/null)
      if [[ -n "$nrow" ]]; then
        local pn pc pmsg pxv pu; IFS=$'\t' read -r pn pc pmsg pxv pu <<< "$nrow"
        if [[ "$pc" == 1 ]]; then box_line "$(dot ok) панель: «$pn» онлайн${pxv:+ · Xray $pxv} · онлайн: $pu"
        else box_line "$(dot bad) панель: «$pn» не подключена${pmsg:+ — $pmsg}"; box_line "     ${C_MUT}→ $(diag_hint panel)${C0}"; bad=$((bad+1)); fi
      else box_line "$(dot warn) в панели нет ноды с адресом ${ip:-?}"; warn=$((warn+1)); fi
    fi
    box_bottom
    if grep -q '^RP:D ss|' <<< "$out"; then ss_check_outside "$t" || bad=$((bad+1)); fi
    if (( bad )); then yel "  Итог: проблем — $bad, предупреждений — $warn"
    elif (( warn )); then yel "  Итог: работает, предупреждений — $warn"
    else green "  Итог: всё в порядке"; fi
  done
}

# ---------- доступность из РФ (check-host.net) ----------
CH_API="https://check-host.net"

ch_tcp() { # «хост:порт» список_узлов → строки «узел<TAB>ok|время или ошибка»
  local target="$1" nodes="$2" q="" n id res i
  for n in $nodes; do q+="&node=$n"; done
  res=$(curl -s --max-time 15 -H 'Accept: application/json' "$CH_API/check-tcp?host=$target$q") || return 1
  id=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["request_id"])' <<< "$res" 2>/dev/null) || return 1
  for i in $(seq 1 12); do
    sleep 2
    res=$(curl -s --max-time 10 -H 'Accept: application/json' "$CH_API/check-result/$id") || continue
    python3 -c 'import json,sys; j=json.load(sys.stdin); sys.exit(0 if j and all(v is not None for v in j.values()) else 1)' <<< "$res" 2>/dev/null && break
  done
  python3 -c 'import json,sys
for k,v in (json.load(sys.stdin) or {}).items():
    if v is None: print(k+"\tнет ответа")
    elif v and isinstance(v,list) and isinstance(v[0],dict) and "time" in v[0]: print(k+"\tok|%d мс" % round(v[0]["time"]*1000))
    else: print(k+"\t"+(str(v[0].get("error")) if v and isinstance(v[0],dict) else "ошибка"))' <<< "$res"
}

ru_check() {
  local t addr dom port hosts ru other nm city code line ok_ru=0 bad_ru=0 ok_o=0 a list=()
  echo "Проверю, открывается ли нода из России: TCP-подключение к порту с узлов check-host.net"
  echo "в нескольких городах РФ и для сравнения — из Европы."
  PT_LOCAL=1 pick_targets "КАКУЮ НОДУ ПРОВЕРИТЬ" || { echo "  Отменено."; return $RP_CANCEL; }
  (( ${#TARGETS[@]} == 1 )) || { fail "Выбери одну ноду"; return 1; }
  t="${TARGETS[0]}"
  addr=$(ss_target_ip "$t"); ss_info "$t" && dom="$SI_DOM"
  [[ -n "$addr" ]] || { fail "Не узнал IP ноды"; return 1; }
  ask "Порт [443]"; read -r port; port="${port:-443}"
  [[ "$port" =~ ^[0-9]+$ ]] || { fail "Некорректный порт: $port"; return 1; }
  hosts=$(curl -s --max-time 15 -H 'Accept: application/json' "$CH_API/nodes/hosts") || { fail "check-host.net недоступен"; return 1; }
  ru=$(python3 -c 'import json,sys
n=json.load(sys.stdin)["nodes"]; print(" ".join(sorted(k for k,v in n.items() if v["location"][0]=="ru")))' <<< "$hosts" 2>/dev/null)
  other=$(python3 -c 'import json,sys
n=json.load(sys.stdin)["nodes"]; out=[]
for c in ("de","nl","fi","fr"):
    for k,v in sorted(n.items()):
        if v["location"][0]==c: out.append(k); break
print(" ".join(out[:3]))' <<< "$hosts" 2>/dev/null)
  [[ -n "$ru" ]] || { fail "У check-host.net сейчас нет узлов в России"; return 1; }
  list=("$addr:$port"); [[ -n "$dom" ]] && list+=("$dom:$port")
  for a in "${list[@]}"; do
    echo; bold "▸ $a"; echo "  жду результаты (до 30 сек)…"
    box_top
    while IFS=$'\t' read -r nm code; do
      [[ -n "$nm" ]] || continue
      city=$(N="$nm" python3 -c 'import json,sys,os; v=json.load(sys.stdin)["nodes"][os.environ["N"]]["location"]; print(v[2]+", "+v[1])' <<< "$hosts" 2>/dev/null)
      if [[ " $ru " == *" $nm "* ]]; then
        if [[ "$code" == ok* ]]; then box_line "$(dot ok) $(padr "${city:-$nm}" 26)${code#ok|}"; ok_ru=$((ok_ru+1))
        else box_line "$(dot bad) $(padr "${city:-$nm}" 26)$code"; bad_ru=$((bad_ru+1)); fi
      else
        if [[ "$code" == ok* ]]; then box_line "$(dot ok) $(padr "${city:-$nm}" 26)${code#ok|}  ${C_MUT}(для сравнения)${C0}"; ok_o=$((ok_o+1))
        else box_line "$(dot bad) $(padr "${city:-$nm}" 26)$code  ${C_MUT}(для сравнения)${C0}"; fi
      fi
    done < <(ch_tcp "$a" "$ru $other" | sort)
    box_bottom
  done
  echo
  if (( bad_ru == 0 && ok_ru > 0 )); then green "✔ Из России порт $port открывается ($ok_ru проверок)"
    echo "  Это проверка TCP: блокировку по протоколу (DPI) она не видит — окончательно проверь клиентом из РФ."
  elif (( ok_ru == 0 && ok_o > 0 )); then fail "Из России не подключается, из Европы — да"
    cause "похоже, IP ноды заблокирован в РФ (ТСПУ)"; todo "смени IP у хостера или перенеси ноду: Ноды → Перенос ноды на другой сервер"
  elif (( ok_ru == 0 )); then fail "Не подключается ни из России, ни из Европы"
    cause "порт $port закрыт или Xray на нём не слушает"; todo "Ноды → Диагностика ноды"
  else yel "⚠ Из России — частично: $ok_ru открылось, $bad_ru нет"; echo "  Блокировка у части провайдеров или сеть нестабильна — проверь ещё раз через несколько минут."
  fi
}

# ---------- бэкап нод ----------
NB_DIR="/root/remnapilot-backups/nodes"

node_backup_script() {
  cat <<'EOF'
d=""; for x in /opt/remnanode /opt/remnawave-node /opt/remnawave; do
  for f in docker-compose.yml compose.yml; do [ -f "$x/$f" ] && grep -q 'remnawave/node' "$x/$f" && { d=$x; break 2; }; done
done
[ -n "$d" ] || { echo RP:NONODE; exit 3; }
W=/tmp/rp-nb; rm -rf $W; mkdir -p $W
items="${d#/} tmp/rp-nb"
[ -d /opt/selfsteal ] && items="$items opt/selfsteal"
[ -d /etc/letsencrypt ] && items="$items etc/letsencrypt"
if docker inspect -f '{{.Config.Image}}' selfsteal 2>/dev/null | grep -q '^caddy'; then docker cp selfsteal:/data $W/caddy-data >/dev/null 2>&1; fi
{
  echo "host=$(hostname)"; echo "date=$(date '+%Y-%m-%d %H:%M')"; echo "nodedir=$d"
  command -v warp-cli >/dev/null 2>&1 && warp-cli --accept-tos status 2>/dev/null | grep -qi connected && echo "warp=1"
} > $W/meta
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then ufw show added 2>/dev/null | grep -E '^ufw (allow|limit|deny|reject) ' > $W/ufw.rules; fi
tar -czf /tmp/rp-node-backup.tgz -C / $items 2>/tmp/rp-nb.err || { echo RP:TARFAIL; tail -3 /tmp/rp-nb.err; exit 4; }
rm -rf $W
echo "RP:NB_OK $(du -h /tmp/rp-node-backup.tgz | cut -f1)"
EOF
}

node_restore_script() { # файл бэкапа (локальный) → скрипт для нового сервера
  echo 'B=/tmp/rp-node-restore.tgz'
  echo "base64 -d > \$B <<'RPB64'"
  base64 -w 76 "$1"
  echo 'RPB64'
  cat <<'EOF'
if ! command -v docker >/dev/null 2>&1; then
  echo "Устанавливаю Docker..."; curl -fsSL https://get.docker.com | sh >/tmp/rp-docker.log 2>&1 || { echo RP:NODOCKER; tail -5 /tmp/rp-docker.log; exit 3; }
fi
tar -xzf $B -C / || { echo RP:TARFAIL; exit 4; }
W=/tmp/rp-nb; nd=$(grep '^nodedir=' $W/meta | cut -d= -f2)
cd "${nd:-/nonexistent}" 2>/dev/null || { echo RP:NODE_FAIL; echo "нет каталога ноды в бэкапе"; exit 5; }
docker compose pull -q >/dev/null 2>&1
docker compose up -d >/tmp/rp-nr.log 2>&1 && echo RP:NODE_UP || { echo RP:NODE_FAIL; tail -5 /tmp/rp-nr.log; }
if [ -f /opt/selfsteal/docker-compose.yml ]; then
  cd /opt/selfsteal && docker compose up -d >/dev/null 2>&1
  if [ -d $W/caddy-data ]; then docker cp $W/caddy-data/. selfsteal:/data/ >/dev/null 2>&1; docker restart selfsteal >/dev/null 2>&1; fi
  echo RP:SS_UP
fi
if [ -d /etc/letsencrypt/renewal ] && ! command -v certbot >/dev/null 2>&1; then
  if command -v apt-get >/dev/null 2>&1; then DEBIAN_FRONTEND=noninteractive apt-get install -y -qq certbot >/dev/null 2>&1; else dnf install -y -q certbot >/dev/null 2>&1 || yum install -y -q certbot >/dev/null 2>&1; fi
fi
if [ -s $W/ufw.rules ] && command -v ufw >/dev/null 2>&1; then
  n=0; while read -r l; do case "$l" in "ufw allow "*|"ufw limit "*) sh -c "$l" >/dev/null 2>&1 && n=$((n+1)) ;; esac; done < $W/ufw.rules
  echo "RP:UFW $n"
fi
grep -q '^warp=1' $W/meta && echo RP:WARP
rm -rf $W $B
EOF
}

target_fetch() { # цель, файл там, файл здесь
  local out; out=$(run_on "$1" "base64 -w0 '$2'; rm -f '$2'" 2>/dev/null </dev/null) || return 1
  [[ -n "$out" ]] && base64 -d <<< "$out" > "$3" 2>/dev/null && [[ -s "$3" ]]
}

node_backup_one() { # цель → NB_FILE
  local t="$1" out nm f
  nm=$(target_name "$t"); [[ "$t" == local ]] && nm=$(hostname)
  out=$(run_on "$t" "$(node_backup_script)" 2>&1 </dev/null)
  case "$out" in
    *RP:NB_OK*) ;;
    *RP:NONODE*) fail "$nm: ноды нет"; return 1 ;;
    *) fail "$nm: бэкап не получился"; why_first "$out" ssh; return 1 ;;
  esac
  mkdir -p "$NB_DIR"; chmod 700 "$NB_DIR"
  f="$NB_DIR/${nm// /_}-$(date +%Y%m%d-%H%M).tgz"
  target_fetch "$t" /tmp/rp-node-backup.tgz "$f" || { fail "$nm: не скачал бэкап"; return 1; }
  chmod 600 "$f"; NB_FILE="$f"
  green "✔ $nm: $(basename "$f") ($(du -h "$f" | cut -f1))"
}

node_restore_to() { # файл, цель → NR_WARP=1, если на старом был WARP
  local f="$1" t="$2" out
  out=$(run_on "$t" "$(node_restore_script "$f")" 2>&1 </dev/null)
  NR_WARP=""
  [[ "$out" == *RP:NODE_UP* ]] || { fail "Нода не запустилась на новом сервере"; why_first "$out" ssh docker; return 1; }
  green "✔ Нода запущена (те же compose, SECRET_KEY и порт)"
  [[ "$out" == *RP:SS_UP* ]] && green "✔ Selfsteal восстановлен вместе с сайтом и сертификатом"
  [[ "$out" =~ RP:UFW\ ([0-9]+) ]] && green "✔ Правила firewall: ${BASH_REMATCH[1]}"
  [[ "$out" == *RP:WARP* ]] && NR_WARP=1
  return 0
}

nb_list() { ls -1t "$NB_DIR"/*.tgz 2>/dev/null; }

node_backup_menu() {
  local c files f i n t host sport
  while true; do
    screen "Бэкап нод"; echo
    echo "  В бэкап входит: docker-compose и .env ноды (SECRET_KEY, порт), selfsteal с сайтом и сертификатом,"
    echo "  сертификаты Let's Encrypt (Hysteria2), правила firewall и отметка про WARP. Хранится здесь: $NB_DIR"
    section "БЭКАПЫ"
    files=$(nb_list); n=0
    if [[ -n "$files" ]]; then while read -r f; do n=$((n+1)); (( n <= 8 )) && echo "    $(basename "$f")  $(du -h "$f" | cut -f1)"; done <<< "$files"
    else echo "    бэкапов пока нет"; fi
    section "ДЕЙСТВИЯ"
    item 1 "Сделать бэкап" "одной ноды или всех"
    item 2 "Восстановить на сервер" "на этот или новый сервер по SSH"
    item 3 "Удалить старые" "оставить по 3 последних на ноду"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Бэкап нод" node_backup_run; pause ;;
      2) run_action "Восстановление ноды" node_restore_run; pause ;;
      3) local k=0 base; for base in $(nb_list | xargs -n1 basename 2>/dev/null | sed -E 's/-[0-9]{8}-[0-9]{4}\.tgz$//' | sort -u); do
           while read -r f; do rm -f "$f"; k=$((k+1)); done < <(ls -1t "$NB_DIR/$base"-*.tgz 2>/dev/null | tail -n +4)
         done; green "✔ Удалено: $k"; pause ;;
      0|q|"") return ;;
    esac
  done
}

node_backup_run() {
  PT_LOCAL=1 pick_targets "БЭКАП КАКОЙ НОДЫ" || { echo "  Отменено."; return $RP_CANCEL; }
  local t bad=0; for t in "${TARGETS[@]}"; do node_backup_one "$t" || bad=1; done
  return $bad
}

node_restore_run() {
  local files f n=0 i c host sport t
  files=$(nb_list); [[ -n "$files" ]] || { fail "Бэкапов нет"; todo "сначала: Сделать бэкап"; return 1; }
  section "КАКОЙ БЭКАП"
  while read -r f; do n=$((n+1)); item $n "$(basename "$f")" "$(du -h "$f" | cut -f1)"; done <<< "$files"
  ask "Номер [1]"; read -r i; i="${i:-1}"
  [[ "$i" =~ ^[0-9]+$ ]] && (( i >= 1 && i <= n )) || { echo "  Отменено."; return $RP_CANCEL; }
  f=$(sed -n "${i}p" <<< "$files")
  ask "Куда: user@IP или домен нового сервера (Enter — этот сервер)"; read -r host
  if [[ -z "$host" ]]; then t=local
  else [[ "$host" == *@* ]] || host="root@$host"; ask "SSH-порт [22]"; read -r sport; sport="${sport:-22}"; t="restore|$host|$sport"; fi
  steps 1; step "Восстанавливаю $(basename "$f") на $(target_name "$t")"
  node_restore_to "$f" "$t" || { steps_done; return 1; }
  steps_done "Нода восстановлена"
  [[ -n "$NR_WARP" ]] && { NODE_WARP=1 node_warp_up "$t"; }
  echo "  Если нода переехала на новый IP — поменяй адрес в панели или A-запись домена (Ноды → Перенос ноды сделает это сам)."
}

# ---------- перенос ноды на другой сервер ----------
node_move() {
  need_panel || return 1; api_ready || return $?
  local nl n i pick u nm addr nport old="" oh newh sport newt newip a key pip isdom cc
  api GET /api/nodes || { fail "Не получил список нод"; cause "$(api_msg)"; return 1; }
  nl=$(jget '"\n".join(n["uuid"]+"\t"+n["name"]+"\t"+n["address"]+"\t"+str(n.get("port") or 2222) for n in j["response"])' <<< "$API_OUT")
  [[ -n "$nl" ]] || { yel "В панели нет нод."; return 0; }
  echo "Перенесу ноду на новый сервер: те же настройки, selfsteal и сертификаты, адрес в панели поменяю сам."
  section "КАКУЮ НОДУ ПЕРЕНЕСТИ"
  n=0; while IFS=$'\t' read -r _ nm addr _; do n=$((n+1)); item $n "$nm" "$addr"; done <<< "$nl"
  ask; read -r pick; [[ "$pick" =~ ^[0-9]+$ ]] && (( pick >= 1 && pick <= n )) || { echo "  Отменено."; return $RP_CANCEL; }
  IFS=$'\t' read -r u nm addr nport <<< "$(sed -n "${pick}p" <<< "$nl")"
  # старый сервер: ищем в списке нод по адресу
  local oip; oip=$(ip_of "$addr")
  if [[ -s "$NODES_FILE" ]]; then
    local lnm lh lp; while read -r lnm lh lp; do
      local x="${lh#*@}"; [[ "$x" == "$addr" || "$(ip_of "$x")" == "$oip" ]] && { old="$lnm|$lh|$lp"; break; }
    done < "$NODES_FILE"
  fi
  if [[ -z "$old" ]]; then
    ask "SSH старого сервера (user@IP; Enter — старый недоступен, поставлю ноду заново)"; read -r oh
    if [[ -n "$oh" ]]; then [[ "$oh" == *@* ]] || oh="root@$oh"; ask "SSH-порт старого [22]"; read -r a; old="old|$oh|${a:-22}"; fi
  fi
  ask "Новый сервер (user@IP или домен)"; read -r newh; [[ -n "$newh" ]] || { echo "  Отменено."; return $RP_CANCEL; }
  [[ "$newh" == *@* ]] || newh="root@$newh"
  ask "SSH-порт нового [22]"; read -r sport; sport="${sport:-22}"
  newt="${nm// /_}|$newh|$sport"; newip=$(ip_of "${newh#*@}")
  [[ -n "$newip" ]] || { fail "Не узнал IP нового сервера"; return 1; }
  isdom=0; [[ "$addr" =~ ^[0-9.]+$ ]] || isdom=1
  echo; echo "  «$nm»: ${old:+$(cut -d'|' -f2 <<< "$old") → }${newh#*@} ($newip)"
  (( isdom )) && echo "  Адрес ноды — домен $addr: после переноса поменяй его A-запись на $newip."
  ask "Переносим? [y/N]"; read -r a; [[ "$a" =~ ^[YyДд]$ ]] || { echo "  Отменено."; return $RP_CANCEL; }

  steps 4
  if [[ -n "$old" ]]; then
    step "Бэкап со старого сервера"
    node_backup_one "$old" || { yel "⚠ Старый сервер не отдал бэкап — поставлю ноду заново"; old=""; }
  fi
  step "Нода на новом сервере"
  if [[ -n "$old" ]]; then node_restore_to "$NB_FILE" "$newt" || { steps_done; return 1; }
  else
    api GET /api/keygen; key=$(jget 'j["response"].get("secretKey") or j["response"].get("pubKey")' <<< "$API_OUT")
    [[ -n "$key" ]] || { fail "Панель не отдала SECRET_KEY"; steps_done; return 1; }
    pip=$(curl -4 -s --max-time 5 https://ifconfig.me)
    run_on "$newt" "$(node_script "$nport" "$key" "$pip")" >/tmp/rp-move.log 2>&1 </dev/null || { fail "Нода не установилась"; why_first "$(tail -c 6000 /tmp/rp-move.log)" ssh docker; steps_done; return 1; }
    green "✔ Нода установлена заново (порт $nport)"
  fi
  step "Адрес в панели"
  if (( isdom )); then info "Адрес — домен $addr, в панели не меняю. Поменяй A-запись: $addr → $newip"
  else api PATCH /api/nodes "{\"uuid\":\"$u\",\"address\":\"$newip\"}" && green "✔ В панели: $addr → $newip" || yel "⚠ Адрес не поменялся: $(api_msg)"
    # хосты с адресом старого IP
    if api GET /api/hosts; then
      local hs; hs=$(O="$addr" python3 -c 'import json,sys,os; print("\n".join(h["uuid"] for h in json.load(sys.stdin)["response"] if h.get("address")==os.environ["O"]))' <<< "$API_OUT" 2>/dev/null)
      local h; for h in $hs; do api PATCH /api/hosts "{\"uuid\":\"$h\",\"address\":\"$newip\"}" >/dev/null && green "✔ Хост $h: адрес $newip"; done
    fi
  fi
  cc=$(ip_country "$newip"); [[ -n "$cc" ]] && api PATCH /api/nodes "{\"uuid\":\"$u\",\"countryCode\":\"$cc\"}" >/dev/null
  step "Жду подключения"
  local st=""; for i in $(seq 1 20); do api GET "/api/nodes/$u" && st=$(jget 'j["response"]["isConnected"]' <<< "$API_OUT"); [[ "$st" == true ]] && break; sleep 3; done
  local hint=""; (( isdom )) && hint=" — проверь A-запись $addr"
  [[ "$st" == true ]] && green "✔ Нода онлайн на новом сервере" || yel "⚠ Пока не подключилась$hint"
  # список нод
  if [[ -s "$NODES_FILE" && -n "$old" ]]; then grep -v "^$(cut -d'|' -f1 <<< "$old") " "$NODES_FILE" > "$NODES_FILE.tmp"; mv "$NODES_FILE.tmp" "$NODES_FILE"; fi
  node_list_add "${nm// /_}" "$newh" "$sport" >/dev/null 2>&1
  steps_done "Нода перенесена"
  [[ -n "${NR_WARP:-}" ]] && NODE_WARP=1 node_warp_up "$newt"
  if [[ -n "$old" ]]; then
    ask "Остановить ноду и selfsteal на старом сервере? Файлы останутся [y/N]"; read -r a
    if [[ "$a" =~ ^[YyДд]$ ]]; then
      run_on "$old" 'for x in /opt/remnanode /opt/remnawave-node /opt/selfsteal; do [ -f $x/docker-compose.yml ] && (cd $x && docker compose down >/dev/null 2>&1); done; echo RP:STOPPED' 2>/dev/null </dev/null | grep -q RP:STOPPED \
        && green "✔ На старом сервере остановлено" || yel "⚠ Старый сервер не ответил"
    fi
  fi
}
