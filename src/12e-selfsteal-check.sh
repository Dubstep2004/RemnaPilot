
# ---------- selfsteal: проверка «снаружи» и просмотр сайта через отдельный порт ----------

ss_info_script() { # → «RP:SS веб домен порт_сайта» | «RP:NOSS»
  cat <<EOF
[ -d $SS_DIR ] || { echo RP:NOSS; exit 0; }
cd $SS_DIR
d=\$(cat domain 2>/dev/null || grep -m1 -oE '^https://[^ ]+' Caddyfile 2>/dev/null | sed 's|https://||; s| .*||')
w=\$(cat web 2>/dev/null || echo caddy)
p=\$(grep -m1 -oE 'https_port [0-9]+' Caddyfile 2>/dev/null | grep -oE '[0-9]+')
[ -n "\$p" ] || p=\$(grep -m1 -oE 'listen 127\.0\.0\.1:[0-9]+' nginx.conf 2>/dev/null | grep -oE '[0-9]+\$')
case "\$w" in panel-*) p=$SS_PANEL_PORT ;; esac
pv=\$(cat preview 2>/dev/null)
echo "RP:SS \$w \$d \${p:-9443} \$pv"
EOF
}

ss_info() { # цель → SI_WEB SI_DOM SI_PORT SI_PV (порт просмотра) SI_PVIP SI_PVEND; 1 — selfsteal нет
  local out; SI_WEB="" SI_DOM="" SI_PORT="" SI_PV="" SI_PVIP="" SI_PVEND=""
  out=$(run_on "$1" "$(ss_info_script)" 2>/dev/null </dev/null)
  [[ "$out" =~ RP:SS\ ([a-z-]+)\ ([^ ]*)\ ([0-9]+)\ ?([0-9]*)\ ?([^ ]*)\ ?([0-9]*) ]] || return 1
  SI_WEB="${BASH_REMATCH[1]}" SI_DOM="${BASH_REMATCH[2]}" SI_PORT="${BASH_REMATCH[3]}"
  SI_PV="${BASH_REMATCH[4]}" SI_PVIP="${BASH_REMATCH[5]}" SI_PVEND="${BASH_REMATCH[6]}"
  [[ -n "$SI_DOM" ]]
}

ss_pick_one() { # заголовок → SS_ONE (цель с selfsteal)
  PT_LOCAL=1 pick_targets "$1" || { echo "  Отменено."; return $RP_CANCEL; }
  (( ${#TARGETS[@]} == 1 )) || { fail "Выбери одну ноду"; return 1; }
  SS_ONE="${TARGETS[0]}"
  local tn; tn=$(target_name "$SS_ONE")
  ss_info "$SS_ONE" || { fail "На $tn нет selfsteal"; todo "поставить: Ноды → Selfsteal для Reality → Установить"; return 1; }
}

ss_target_ip() { # цель → внешний IPv4
  if [[ "$1" == local ]]; then curl -4 -s --max-time 5 https://ifconfig.me
  else local h; h=$(cut -d'|' -f2 <<< "$1"); h="${h#*@}"; [[ "$h" =~ ^[0-9.]+$ ]] && echo "$h" || ip_of "$h"; fi
}

# ---------- «сайт открывается снаружи» ----------
ss_check_outside() { # [цель] — зайти на https://домен так, как браузер: DNS → 443 → сертификат → та же страница
  local t="${1:-}" ip dip code body want got l443 bad=0 tn
  if [[ -z "$t" ]]; then ss_pick_one "КАКУЮ НОДУ ПРОВЕРИТЬ" || return $?; t="$SS_ONE"
  else ss_info "$t" || { fail "Selfsteal не найден"; return 1; }; fi
  tn=$(target_name "$t")
  ip=$(ss_target_ip "$t")
  echo "Захожу на https://$SI_DOM так же, как браузер: через DNS, порт 443 и проверку сертификата."
  [[ "$t" == local ]] && echo "  Проверяю с этого же сервера по внешнему IP — честнее проверить с другого сервера (через панель)."
  section "ПРОВЕРКА «СНАРУЖИ»"
  dip=$(ip_of "$SI_DOM")
  if [[ -z "$dip" ]]; then fail "DNS: у $SI_DOM нет A-записи"; todo "добавь A-запись $SI_DOM → ${ip:-IP ноды}"; return 1
  elif [[ -n "$ip" && "$dip" != "$ip" ]]; then yel "⚠ DNS: $SI_DOM → $dip, а нода — $ip"; todo "проверь A-запись (за Cloudflare-прокси Reality не работает — оранжевое облако выключи)"; bad=1
  else green "✔ DNS: $SI_DOM → $dip"; fi
  ip="${dip:-$ip}"
  # что отдаёт сам сайт на ноде — для сравнения
  want=$(run_on "$t" "curl -sk --max-time 6 --resolve '$SI_DOM:$SI_PORT:127.0.0.1' 'https://$SI_DOM:$SI_PORT/'" 2>/dev/null </dev/null | grep -m1 -oiE '<title>[^<]*' | sed 's/<title>//I')
  body=$(curl -s --max-time 10 -w '\nRP_CODE:%{http_code}' --resolve "$SI_DOM:443:$ip" "https://$SI_DOM/" 2>/dev/null); code=$?
  if (( code == 0 )); then
    green "✔ Порт 443 отвечает, сертификат настоящий (браузер не ругается)"
    got=$(grep -m1 -oiE '<title>[^<]*' <<< "$body" | sed 's/<title>//I')
    if [[ -n "$want" && "$got" == "$want" ]]; then green "✔ Открывается твой сайт-заглушка: «$got»"
    else yel "⚠ Открывается другая страница: «${got:-без заголовка}», а сайт-заглушка — «${want:-?}»"
         todo "проверь target в inbound Reality: 127.0.0.1:$SI_PORT"; bad=1; fi
  else
    l443=$(run_on "$t" "ss -ltnpH 'sport = :443' | grep -o '\"[^\"]*\"' | head -1" 2>/dev/null </dev/null)
    case "$code" in
      7|28) if [[ -z "$l443" ]]; then
              fail "Порт 443 на ноде никто не слушает"
              cause "Xray не поднял inbound Reality на 443: его нет в профиле ноды или нода не подключена к панели"
              todo "панель → Ноды: нода онлайн?" "профиль ноды: VLESS Reality, порт 443, target 127.0.0.1:$SI_PORT, serverNames [\"$SI_DOM\"]" \
                   "быстро: Ноды → Готовые профили Xray → Reality (SNI $SI_DOM, target 127.0.0.1:$SI_PORT)"
            else
              fail "Порт 443 занят ($l443), но снаружи не открывается"
              cause "его закрывает firewall на ноде или у хостера"; todo "ufw allow 443/tcp; проверь firewall в панели хостера"
            fi ;;
      35|60|51|58|59|90|91) fail "Порт 443 открыт, но сертификат не для $SI_DOM (ошибка TLS $code)"
            cause "на 443 не Reality с target 127.0.0.1:$SI_PORT — или в serverNames нет $SI_DOM"
            todo "профиль ноды: target 127.0.0.1:$SI_PORT, serverNames [\"$SI_DOM\"]" ;;
      *) fail "Сайт не открылся (curl $code)"; todo "проверь inbound Reality на 443 и что нода онлайн" ;;
    esac
    bad=1
  fi
  (( bad == 0 )) && { echo; green "✔ Всё как у браузера: https://$SI_DOM открывает сайт-заглушку"; }
  return $bad
}

# ---------- просмотр сайта через отдельный порт, только для своего IP ----------
ss_preview_script() { # open|close веб домен порт_сайта порт_просмотра ip минут
  local act="$1" web="$2" dom="$3" sp="$4" pv="$5" ip="$6" min="$7"
  cat <<EOF
S=$SS_DIR; cd \$S || { echo RP:NOSS; exit 1; }
cat > preview-close.sh <<'CL'
#!/bin/sh
# RemnaPilot: закрыть просмотр сайта-заглушки через отдельный порт
for t in iptables ip6tables; do
  command -v \$t >/dev/null 2>&1 || continue
  \$t -S INPUT 2>/dev/null | grep -- '--comment rp-preview' | sed 's/^-A /-D /' | while read -r r; do \$t \$r; done
done
cd $SS_DIR || exit 0
pv=\$(cut -d' ' -f1 preview 2>/dev/null)
if [ -f Caddyfile ]; then
  n=\$(awk '/^# rp-preview begin/{s=1} !s{print} /^# rp-preview end/{s=0}' Caddyfile); printf '%s\n' "\$n" > Caddyfile
  docker exec selfsteal caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null 2>&1
fi
if [ -f nginx.conf ]; then
  n=\$(grep -v '# rp-preview\$' nginx.conf); printf '%s\n' "\$n" > nginx.conf
  docker exec selfsteal nginx -s reload >/dev/null 2>&1
fi
# reload у nginx/Caddy асинхронный — ждём, пока порт просмотра закроется
[ -n "\$pv" ] && for i in 1 2 3 4 5 6 7 8 9 10; do ss -ltnH "sport = :\$pv" 2>/dev/null | grep -q . || break; sleep 1; done
rm -f $SS_DIR/preview
CL
chmod +x preview-close.sh
systemctl stop rp-preview-close.timer rp-preview-close.service >/dev/null 2>&1; systemctl reset-failed rp-preview-close.timer rp-preview-close.service >/dev/null 2>&1
sh preview-close.sh
[ "$act" = close ] && { echo RP:CLOSED; exit 0; }
if ss -ltnH 'sport = :$pv' | grep -q .; then echo "RP:PVBUSY \$(ss -ltnpH 'sport = :$pv' | grep -o '"[^"]*"' | head -1)"; exit 3; fi
case "$web" in
  caddy) printf '\n# rp-preview begin\nhttps://%s:%s {\n    bind 0.0.0.0\n    root * /srv\n    file_server\n    header -Server\n}\n# rp-preview end\n' "$dom" "$pv" >> Caddyfile
         docker exec selfsteal caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile >/tmp/rp-pv.log 2>&1 || { echo RP:RELOADFAIL; tail -3 /tmp/rp-pv.log; sh preview-close.sh; exit 4; } ;;
  nginx) n=\$(awk -v L="        listen 0.0.0.0:$pv ssl; # rp-preview" '{print} /listen 127\.0\.0\.1:$sp ssl;/{print L}' nginx.conf); printf '%s\n' "\$n" > nginx.conf
         docker exec selfsteal nginx -t >/tmp/rp-pv.log 2>&1 && docker exec selfsteal nginx -s reload >/dev/null 2>&1 || { echo RP:RELOADFAIL; tail -3 /tmp/rp-pv.log; sh preview-close.sh; exit 4; } ;;
esac
# порт открыт только для $ip: правила выше ufw, исчезают при перезагрузке
case "$ip" in *:*) fam=ip6tables; other=iptables ;; *) fam=iptables; other=ip6tables ;; esac
\$fam -I INPUT -p tcp --dport $pv -j DROP -m comment --comment rp-preview
\$fam -I INPUT -p tcp --dport $pv -s $ip -j ACCEPT -m comment --comment rp-preview
command -v \$other >/dev/null 2>&1 && \$other -I INPUT -p tcp --dport $pv -j DROP -m comment --comment rp-preview 2>/dev/null
end=0
if [ "$min" -gt 0 ] 2>/dev/null; then
  systemd-run --quiet --collect --unit=rp-preview-close --on-active=${min}m /bin/sh $SS_DIR/preview-close.sh >/dev/null 2>&1 && end=\$(( \$(date +%s) + $min * 60 ))
fi
echo "$pv $ip \$end" > preview
for i in \$(seq 1 10); do curl -sk -o /dev/null --max-time 3 --resolve "$dom:$pv:127.0.0.1" "https://$dom:$pv/" && { echo RP:PVOK; exit 0; }; sleep 1; done
echo RP:PVOK
EOF
}

ss_preview() {
  local t ip pv min out mine a
  ss_pick_one "НА КАКОЙ НОДЕ ОТКРЫТЬ ПРОСМОТР" || return $?; t="$SS_ONE"
  if [[ "$SI_WEB" == panel-* ]]; then
    fail "Сайт отдаёт веб-сервер панели — отдельный порт для него не открываю"
    todo "посмотри через SSH-туннель: ssh -L $SI_PORT:127.0.0.1:$SI_PORT root@сервер, затем в браузере https://$SI_DOM:$SI_PORT (в hosts: 127.0.0.1 $SI_DOM)"
    return 1
  fi
  if [[ -n "$SI_PV" ]]; then
    local till=""; [[ "${SI_PVEND:-0}" -gt 0 ]] && { till=$(date -d "@$SI_PVEND" '+%H:%M'); till=", закроется в $till"; }
    echo "Просмотр уже открыт: https://$SI_DOM:$SI_PV — только для $SI_PVIP$till"
    item 1 "Закрыть просмотр"; item 2 "Открыть заново (другой порт или IP)"; hr; item 0 "Назад"
    ask; read -r a
    case "$a" in
      1) out=$(run_on "$t" "$(ss_preview_script close "$SI_WEB" "$SI_DOM" "$SI_PORT" 0 - 0)" 2>&1 </dev/null)
         [[ "$out" == *RP:CLOSED* ]] && green "✔ Просмотр закрыт, порт $SI_PV больше не открыт" || { fail "Не получилось закрыть"; why_first "$out" ssh; return 1; }
         return 0 ;;
      2) ;;
      *) return $RP_CANCEL ;;
    esac
  fi
  mine="${SSH_CONNECTION%% *}"; mine="${mine#::ffff:}"
  echo "Сайт-заглушка слушает только 127.0.0.1:$SI_PORT — снаружи его видно лишь через Reality на 443."
  echo "Открою отдельный порт, чтобы посмотреть сайт в браузере. Порт будет доступен только с твоего IP."
  ask "Твой IP${mine:+ [$mine]}"; read -r ip; ip="${ip:-$mine}"
  [[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ || "$ip" =~ ^[0-9a-fA-F:]+$ && "$ip" == *:* ]] || { fail "Некорректный IP: ${ip:-пусто}"; todo "свой IP можно узнать на 2ip.ru"; return 1; }
  ask "Порт для просмотра [8444]"; read -r pv; pv="${pv:-8444}"
  [[ "$pv" =~ ^[0-9]+$ ]] && (( pv > 1024 && pv < 65536 && pv != SI_PORT )) || { fail "Некорректный порт: $pv"; return 1; }
  ask "Закрыть сам через, минут [60] (0 — пока не закрою)"; read -r min; min="${min:-60}"
  [[ "$min" =~ ^[0-9]+$ ]] || { fail "Некорректное число: $min"; return 1; }
  out=$(run_on "$t" "$(ss_preview_script open "$SI_WEB" "$SI_DOM" "$SI_PORT" "$pv" "$ip" "$min")" 2>&1 </dev/null)
  case "$out" in
    *RP:PVOK*) green "✔ Открыто: https://$SI_DOM:$pv"
               local auto=""; (( min > 0 )) && auto=", закроется само через $min мин"
               echo "  Доступно только с $ip$auto — для всех остальных порт закрыт."
               echo "  Закрыть раньше: Ноды → Selfsteal для Reality → Посмотреть сайт → Закрыть просмотр."
               [[ "$min" == 0 ]] && yel "⚠ После перезагрузки ноды ограничение по IP пропадёт — закрой просмотр, когда посмотришь." ;;
    *RP:PVBUSY*) fail "Порт $pv занят: ${out##*RP:PVBUSY }"; todo "выбери другой порт"; return 1 ;;
    *RP:RELOADFAIL*) fail "Веб-сервер не принял настройку — вернул как было"; log_tail "$out" 4; return 1 ;;
    *) fail "Не получилось открыть просмотр"; why_first "$out" ssh iptables; return 1 ;;
  esac
}
