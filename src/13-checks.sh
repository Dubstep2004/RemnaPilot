# ---------- проверка IP ----------
ch_api() { curl -fsS --max-time 15 -H 'Accept: application/json' "https://check-host.net/$1" 2>/dev/null; }

ip_check() {
  local ip port info rid res nodes=() n json
  ip=$(curl -4 -s --max-time 6 https://ifconfig.me)
  [[ -n "$ip" ]] || { fail "Не узнал внешний IP сервера" net "$(curl -4 -sS --max-time 6 -o /dev/null https://ifconfig.me 2>&1 || true)"; return 1; }
  ask "Порт для проверки [443]"; read -r port; port="${port:-443}"

  section "СЕРВЕР"
  info=$(curl -fsS --max-time 6 "https://ipinfo.io/$ip/json" 2>/dev/null)
  printf '   IP:       %s\n' "$ip"
  printf '   Страна:   %s, %s\n' "$(grep -oP '"country":\s*"\K[^"]+' <<< "$info")" "$(grep -oP '"city":\s*"\K[^"]+' <<< "$info")"
  printf '   Хостинг:  %s\n' "$(grep -oP '"org":\s*"\K[^"]+' <<< "$info")"

  # узлы check-host.net в России + пара зарубежных для сравнения
  json=$(ch_api "nodes/hosts")
  [[ -n "$json" ]] || { red "✖ check-host.net недоступен — проверка из РФ невозможна"; }
  if [[ -n "$json" ]]; then
    mapfile -t nodes < <(perl -0777 -ne 'while (/"([a-z0-9]+\.node\.check-host\.net)":\s*\{[^}]*?"location":\s*\[\s*"(\w\w)"/g) { print "$1 $2\n" }' <<< "$json")
    local ru=() other=() x
    for x in "${nodes[@]}"; do [[ "${x#* }" == ru ]] && ru+=("${x% *}") || other+=("${x% *}"); done
    ru=("${ru[@]:0:6}")
    local fx="" q=""
    for x in "${other[@]}"; do [[ "$x" =~ ^(de|nl|fi)[0-9] ]] && { fx="$x"; break; }; done
    local chk=("${ru[@]}"); [[ -n "$fx" ]] && chk+=("$fx")
    for x in "${chk[@]}"; do q+="&node=$x"; done

    section "ИЗ РОССИИ → ЭТОТ СЕРВЕР"
    if (( ${#ru[@]} == 0 )); then yel "  Сейчас у check-host.net нет узлов в РФ."; else
      local rid_tcp rid_ping
      rid_tcp=$(ch_api "check-tcp?host=$ip:$port$q" | grep -oP '"request_id":\s*"\K[^"]+')
      rid_ping=$(ch_api "check-ping?host=$ip$q" | grep -oP '"request_id":\s*"\K[^"]+')
      info "Жду ответы узлов (10 сек)..."; sleep 10; printf '\e[1A\e[2K'
      local rt rp ok_ru=0 total_ru=0
      rt=$(ch_api "check-result/$rid_tcp"); rp=$(ch_api "check-result/$rid_ping")
      printf '   %s%s %s %s%s\n' "$C_MUT" "$(padr "узел" 22)" "$(padr "TCP :$port" 12)" "пинг" "$C0"
      for x in "${chk[@]}"; do
        local tcp ping city
        tcp=$(perl -0777 -ne 'if (/"\Q'"$x"'\E":\s*(null|\[[^\]]*\])/) { my $v=$1; if ($v eq "null") {print "…"} elsif ($v =~ /"time":\s*([\d.]+)/) { printf "ok %.0fms", $1*1000 } else { print "✖ нет" } }' <<< "$rt")
        ping=$(perl -0777 -ne 'if (/"\Q'"$x"'\E":\s*\[\[(.*?)\]\]/s) { my @t = $1 =~ /"OK",\s*([\d.]+)/g; if (@t) { my $s=0; $s+=$_ for @t; printf "%.0fms (%d/4)", $s/@t*1000, scalar @t } else { print "✖ потери" } } elsif (/"\Q'"$x"'\E":\s*null/) { print "…" }' <<< "$rp")
        city=$(perl -0777 -ne 'if (/"\Q'"$x"'\E":\s*\{[^}]*?"location":\s*\[\s*"\w\w",\s*"[^"]*",\s*"([^"]+)"/) { print $1 }' <<< "$json")
        local lab="${city:-$x}"; [[ " ${ru[*]} " == *" $x "* ]] || lab="$lab (не РФ)"
        local cc="$C_OK"; [[ "$tcp" == ok* ]] || cc="$C_ERR"
        printf '   %s %s%s%s %s\n' "$(padr "${lab:0:22}" 22)" "$cc" "$(padr "$tcp" 12)" "$C0" "$ping"
        if [[ " ${ru[*]} " == *" $x "* ]]; then total_ru=$((total_ru+1)); [[ "$tcp" == ok* ]] && ok_ru=$((ok_ru+1)); fi
      done
      echo
      if (( total_ru && ok_ru == 0 )); then red "  ✖ Из РФ порт $port недоступен ни с одного узла — похоже на блокировку IP (или порт закрыт)."
      elif (( ok_ru < total_ru )); then yel "  ⚠ Доступен не со всех узлов РФ ($ok_ru из $total_ru) — возможна частичная блокировка."
      else green "  ✔ IP доступен из РФ по TCP ($ok_ru из $total_ru)."; fi
      echo "  ${C_MUT}TCP-проверка видит блокировку IP. Блокировку по SNI/DPI она не покажет — это проверяется реальным подключением.${C0}"
    fi
  fi

  section "СКОРОСТЬ (Cloudflare)"
  local dl ul
  info "Скачиваю 50 МБ..."
  dl=$(curl -o /dev/null -s --max-time 40 -w '%{speed_download}' 'https://speed.cloudflare.com/__down?bytes=50000000')
  printf '\e[1A\e[2K'; info "Отдаю 20 МБ..."
  ul=$(head -c 20000000 /dev/zero | curl -o /dev/null -s --max-time 40 -w '%{speed_upload}' --data-binary @- 'https://speed.cloudflare.com/__up')
  printf '\e[1A\e[2K'
  printf '   Загрузка:  %s Мбит/с\n   Отдача:    %s Мбит/с\n' "$(awk -v b="${dl:-0}" 'BEGIN{printf "%.0f", b*8/1e6}')" "$(awk -v b="${ul:-0}" 'BEGIN{printf "%.0f", b*8/1e6}')"

  section "ПИНГ С СЕРВЕРА"
  local tgt
  for tgt in "1.1.1.1|Cloudflare" "8.8.8.8|Google" "77.88.8.8|Яндекс DNS (Москва)" "95.217.0.1|Hetzner (Финляндия)"; do
    printf '   %s %s\n' "$(padr "${tgt#*|}" 24)" "$(ping -c 3 -W 2 -q "${tgt%%|*}" 2>/dev/null | awk -F/ '/rtt|round-trip/{printf "%.0f ms", $5}' || true)"
  done
  jlog INFO "Проверка IP $ip"
}

# ---------- подбор SNI для Reality ----------
# Проверка идёт там, где будет работать Reality: на этом сервере или на ноде по SSH.
# Скрипт на сервере печатает строки: I (IP), C (кандидаты), R (результат проверки домена).
SNI_PRESET="www.microsoft.com www.apple.com dl.google.com www.nvidia.com www.amd.com www.samsung.com www.asus.com www.oracle.com github.com www.lovelive-anime.jp www.tesla.com www.yahoo.com www.ubuntu.com www.debian.org www.bing.com update.microsoft.com"
SNI_JUNK='(^|[.-])(vpn|proxy|xray|v2ray|vless|vmess|trojan|reality|hysteria|hy2|tuic|shadowsocks|outline|wireguard|tunnel|panel|sub|node[0-9]*|connect[0-9]*|server[0-9]*|srv[0-9]*|vps[0-9]*|nip|sslip|xip|invalid|localhost|local|test|example)([.-]|$)|\.(ir|invalid|local|test|arpa|internal|lan)$|^[0-9a-f]{12,}(\.|$)|[0-9]+[.-][0-9]+[.-][0-9]+[.-][0-9]+|^[^.]+$'
SNI_RU_CACHE="/var/cache/remnapilot/ru-blocked.txt"

sni_probe_script() { # режим (neighbors|list), домены через пробел
  printf 'MODE=%q; LIST=%q; JUNK=%q\n' "$1" "${2:-}" "$SNI_JUNK"
  cat <<'EOF2'
command -v openssl >/dev/null 2>&1 && command -v curl >/dev/null 2>&1 || { printf 'E\ttools\n'; exit 3; }
chk() { # домен → R  домен  пинг_мс  жёсткие_проблемы  мягкие_проблемы
  d=$1; hard=""; soft=""
  out=$(timeout 8 openssl s_client -connect "$d:443" -servername "$d" -verify_hostname "$d" -tls1_3 -alpn h2 </dev/null 2>/dev/null)
  echo "$out" | grep -qE 'Protocol *: *TLSv1\.3|New, TLSv1\.3' || hard="$hard,notls13"
  echo "$out" | grep -q 'ALPN protocol: h2' || hard="$hard,noh2"
  timeout 8 openssl s_client -connect "$d:443" -servername "$d" -tls1_3 -groups X25519 </dev/null >/dev/null 2>&1 || hard="$hard,nox25519"
  echo "$out" | grep -q 'Verify return code: 0 ' || hard="$hard,badcert"
  r=$(curl -s -o /dev/null --max-time 8 -w '%{redirect_url}' "https://$d/" 2>/dev/null | sed -E 's#^[a-z]+://##; s#[/:?].*##')
  [ -n "$r" ] && [ "${r#www.}" != "${d#www.}" ] && soft="$soft,redirect:$r"
  tc=$(for i in 1 2 3; do curl -s -o /dev/null --max-time 5 -w '%{time_connect}\n' "https://$d/" 2>/dev/null; done | sort -n | awk '$1>0{print; exit}')
  tc=$(awk -v t="${tc:-0}" 'BEGIN{printf "%d", t*1000+0.5}')
  [ "$tc" -gt 80 ] && soft="$soft,far"
  curl -sI --max-time 6 "https://$d/" 2>/dev/null | grep -qiE '^server: *cloudflare|^cf-ray' && soft="$soft,cloudflare"
  printf 'R\t%s\t%s\t%s\t%s\n' "$d" "$tc" "${hard#,}" "${soft#,}"
}
export -f chk
if [ "$MODE" = neighbors ]; then
  ip=$(curl -4 -s --max-time 8 https://ifconfig.me 2>/dev/null)
  case "$ip" in *.*.*.*) ;; *) printf 'E\tnoip\n'; exit 4 ;; esac
  printf 'I\t%s\n' "$ip"
  export ip pfx="${ip%.*}" JUNK
  raw=$(seq 1 254 | xargs -P 64 -I{} bash -c '
    h="$pfx.{}"; [ "$h" = "$ip" ] && exit 0
    c=$(timeout 3 openssl s_client -connect "$h:443" -tls1_3 -alpn h2 </dev/null 2>/dev/null) || exit 0
    echo "$c" | grep -q "ALPN protocol: h2" || exit 0
    echo "$c" | openssl x509 -noout -ext subjectAltName 2>/dev/null | grep -oE "DNS:[^, ]+" | sed "s/DNS://" | grep -v "^\*" | sed "s|^|$h |"
  ' 2>/dev/null | sort -u)
  # мусор (служебные, чужие VPN, адреса из IP) отбрасываем; домен должен указывать в DNS именно на этот IP
  LIST=$(printf '%s\n' "$raw" | grep -vE " ($JUNK)" | xargs -P 32 -L1 bash -c '
    getent ahostsv4 "$1" 2>/dev/null | awk "{print \$1}" | grep -qx "$0" && echo "$1"' 2>/dev/null | sort -u | head -60 | tr '\n' ' ')
  printf 'C\t%s\t%s\n' "$(printf '%s\n' "$raw" | grep -c .)" "$(echo $LIST | wc -w)"
fi
[ -n "$LIST" ] && printf '%s\n' $LIST | xargs -P 8 -I{} bash -c 'chk {}' 2>/dev/null
exit 0
EOF2
}

sni_ru_list() { # кэш списка недоступных из РФ доменов (runetfreedom), раз в сутки → путь или пусто
  local f="$SNI_RU_CACHE" u
  if [[ ! -s "$f" || -n "$(find "$f" -mmin +1440 2>/dev/null)" ]]; then
    mkdir -p "$(dirname "$f")"
    for u in https://raw.githubusercontent.com/runetfreedom/russia-blocked-geosite/release/ru-blocked.txt \
             https://cdn.jsdelivr.net/gh/runetfreedom/russia-blocked-geosite@release/ru-blocked.txt; do
      curl -fsSL --max-time 40 -o "$f.tmp" "$u" 2>/dev/null && [[ $(wc -l < "$f.tmp") -gt 1000 ]] && { mv "$f.tmp" "$f"; break; }
    done
    rm -f "$f.tmp"
  fi
  [[ -s "$f" ]] && echo "$f"
}

sni_ru_blocked() { # файл_списка, домены… → домены из списка (сам домен или его родитель)
  local f="$1"; shift
  awk -v ds="$*" 'BEGIN{n=split(ds,a," ")}
    /^full:/ { sub(/^full:/, ""); e[$0]=1; next } { sub(/^domain:/, ""); s[$0]=1 }
    END{ for (i=1;i<=n;i++){ d=a[i]; if (d in e) { print d; continue }
         x=d; while (x ~ /\./) { if (x in s) { print d; break } sub(/^[^.]*\./, "", x) } } }' "$f"
}

sni_note() { # код проблемы → текст
  case "$1" in
    notls13) echo "нет TLS 1.3";; noh2) echo "нет H2";; nox25519) echo "нет X25519";; badcert) echo "сертификат не прошёл проверку";;
    redirect:*) echo "редирект на ${1#redirect:}";; far) echo "далеко";; cloudflare) echo "за Cloudflare";; ru) echo "недоступен из РФ";; *) echo "$1";;
  esac
}

sni_show() { # вывод скрипта → таблица, итог; SNI_GOOD — подходящие домены по порядку
  local out="$1" ru="" f rows d tc hard soft rank n=0 bad=0 cols nw w line notes x mark col
  f=$(sni_ru_list); [[ -n "$f" ]] && ru=" $(sni_ru_blocked "$f" $(awk -F'\t' '$1=="R"{print $2}' <<< "$out") | tr '\n' ' ')"
  [[ -z "$f" ]] && yel "  ⚠ Список недоступных из РФ сайтов не скачался — эту проверку пропускаю."
  rows=$(awk -F'\t' -v ru="$ru" '$1=="R"{ s=$5; if (index(ru," "$2" ")) s=(s==""?"ru":s",ru"); r=($4!="")?2:((s!="")?1:0); print r "|" $3 "|" $2 "|" $4 "|" s }' <<< "$out" | sort -t'|' -k1,1n -k2,2n)
  SNI_GOOD=()
  [[ -n "$rows" ]] || { yel "  Проверять нечего."; return 1; }
  cols=$(tput cols 2>/dev/null || echo 80); (( cols < 50 )) && cols=50
  nw=$(awk -F'|' '$1<2 && length($3)>m{m=length($3)} END{print m+0}' <<< "$rows"); (( nw > 30 )) && nw=30; (( nw < 10 )) && nw=10
  w=$(( cols - nw - 18 )); (( w < 12 )) && w=12
  printf '  %s     %s    %s  %s%s\n' "$C_MUT" "$(padr "$(T "домен")" "$nw")" "$(T "пинг")" "$(T "замечания")" "$C0"
  while IFS='|' read -r rank tc d hard soft; do
    if (( rank == 2 )); then bad=$((bad+1)); continue; fi
    n=$((n+1)); SNI_GOOD+=("$d")
    notes=""; for x in ${soft//,/ }; do notes+="$(sni_note "$x"), "; done; notes="${notes%, }"; [[ -z "$notes" ]] && notes="всё отлично"
    notes=$(T "$notes"); (( ${#notes} > w )) && notes="${notes:0:$((w-1))}…"
    if (( rank == 0 )); then mark="✔"; col="$C_OK"; else mark="⚠"; col="$C_WARN"; fi
    printf '  %s%2d %s %-*s%s %4s %s  %s%s%s\n' "$col" "$n" "$mark" "$nw" "${d:0:$nw}" "$C0" "$tc" "$(T "мс")" "$C_MUT" "$notes" "$C0"
  done <<< "$rows"
  if (( bad )); then
    local why; why=$(awk -F'|' '$1==2{n=split($4,a,","); for(i=1;i<=n;i++) c[a[i]]++} END{for(k in c) print c[k] "\t" k}' <<< "$rows" | sort -rn | head -3 | cut -f2)
    local wt=""; for x in $why; do wt+="$(sni_note "$x"), "; done
    wt=$(T "${wt%, }"); (( ${#wt} > cols - 26 )) && wt="${wt:0:$((cols-27))}…"
    echo "  ${C_MUT}$(T "Ещё не подходят"): $bad ($wt)${C0}"
  fi
  (( n )) || { yel "  Подходящих SNI нет."; return 1; }
  echo
  local best="${SNI_GOOD[0]}" btc; btc=$(awk -F'|' -v d="$best" '$3==d{print $2}' <<< "$rows")
  green "✔ Лучший SNI: $best ($btc мс)"
  local spare; spare=$(printf '%s, ' "${SNI_GOOD[@]:1:2}"); spare="${spare%, }"
  (( n > 1 )) && echo "  Запасные: $spare"
  return 0
}

sni_run() { # режим, [домены]
  local mode="$1" list="${2:-}" t out tn
  PT_LOCAL=1 pick_targets "ГДЕ ПРОВЕРЯТЬ (там, где будет Reality)" || { echo "  Отменено."; return $RP_CANCEL; }
  (( ${#TARGETS[@]} == 1 )) || { fail "Проверяю на одном сервере за раз"; return 1; }
  t="${TARGETS[0]}"; tn=$(target_name "$t")
  if [[ "$mode" == neighbors ]]; then info "Ищу сайты-соседей на $tn: подсеть /24, отсев мусора, проверка каждого (1–3 минуты)..."
  else local cnt; cnt=$(wc -w <<< "$list"); info "Проверяю доменов: $cnt ($tn)..."; fi
  out=$(run_on "$t" "$(sni_probe_script "$mode" "$list")" 2>&1 </dev/null)
  case "$out" in
    *$'E\ttools'*) fail "Нет openssl или curl: $tn"; todo "apt install -y openssl curl"; return 1 ;;
    *$'E\tnoip'*)  fail "Не узнал внешний IP: $tn"; cause "нет доступа к ifconfig.me"; return 1 ;;
  esac
  grep -q $'^[ICR]\t' <<< "$out" || { fail "Проверка на $tn не запустилась"; why_first "$out" ssh; return 1; }
  local ip c; ip=$(awk -F'\t' '$1=="I"{print $2}' <<< "$out"); c=$(awk -F'\t' '$1=="C"{print $2" "$3}' <<< "$out")
  [[ -n "$ip" ]] && info "IP: $ip ($tn), подсеть ${ip%.*}.0/24"
  if [[ -n "$c" ]]; then
    info "Сайтов с TLS 1.3 + H2 в подсети: ${c% *}, настоящих после отсева: ${c#* }"
    if [[ "${c#* }" == 0 ]]; then
      yel "  Настоящих соседей нет — проверю готовый список популярных сайтов."
      out=$(run_on "$t" "$(sni_probe_script list "$SNI_PRESET")" 2>&1 </dev/null)
    fi
  fi
  echo
  sni_show "$out" || return 0
  sni_offer_apply
}

sni_offer_apply() { # прописать выбранный SNI в inbound Reality панели
  [[ -f "$RW_DIR/.env" ]] && docker ps --format '{{.Names}}' 2>/dev/null | grep -qx remnawave || return 0
  local a d; echo
  ask "Прописать SNI в inbound Reality? Номер из списка [1], 0 — нет"; read -r a; a="${a:-1}"
  [[ "$a" =~ ^[0-9]+$ ]] && (( a >= 1 && a <= ${#SNI_GOOD[@]} )) || return 0
  d="${SNI_GOOD[$((a-1))]}"
  reality_apply "$d" "$d:443"
}

sni_menu() {
  local c doms d
  while true; do
    screen "Подбор SNI для Reality"; echo
    echo "  Хороший SNI: TLS 1.3, H2, X25519, настоящий сертификат, без редиректа на другой домен,"
    echo "  доступен из РФ, близко к ноде (в идеале — та же подсеть) и не за Cloudflare."
    echo "  Проверка идёт на той ноде, где будет Reality."
    section "ДЕЙСТВИЯ"
    item 1 "Найти соседей ноды" "настоящие сайты в той же подсети"
    item 2 "Проверить готовый список" "популярные сайты для Reality"
    item 3 "Проверить свои домены" "через пробел"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) sni_run neighbors; pause ;;
      2) sni_run list "$SNI_PRESET"; pause ;;
      3) ask "Домены"; read -r doms; echo
         d=""; for x in $doms; do x=$(clean_domain "$x"); valid_domain "$x" && d+="$x "; done
         [[ -n "$d" ]] && sni_run list "$d"; pause ;;
      0|q|"") return ;;
    esac
  done
}
