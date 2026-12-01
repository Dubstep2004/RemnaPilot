# ---------- ноды ----------
NODES_FILE="/etc/rw/nodes.list"   # формат строки: имя user@host порт_ssh

node_script() { # $1 порт ноды, $2 SECRET_KEY, $3 IP панели (может быть пустым)
  cat <<EOF
set -e
echo "== Установка Remnawave Node =="
if ! command -v docker >/dev/null 2>&1; then
  echo "Устанавливаю Docker..."; curl -fsSL https://get.docker.com | sh
fi
mkdir -p /opt/remnanode && cd /opt/remnanode
[ -f docker-compose.yml ] && cp docker-compose.yml "docker-compose.yml.bak-\$(date +%s)"
cat > docker-compose.yml <<'YML'
services:
  remnanode:
    container_name: remnanode
    hostname: remnanode
    image: remnawave/node:latest
    network_mode: host
    restart: always
    cap_add:
      - NET_ADMIN
    ulimits:
      nofile:
        soft: 1048576
        hard: 1048576
    environment:
      - NODE_PORT=$1
      - SECRET_KEY="$2"
YML
docker compose pull -q
docker compose up -d
EOF
  if [[ -n "${3:-}" ]]; then cat <<EOF
if command -v ufw >/dev/null 2>&1; then
  ufw allow from $3 to any port $1 proto tcp >/dev/null && echo "ufw: порт $1 разрешён только с $3"
  ufw status | grep -q '^Status: active' || echo "ВНИМАНИЕ: ufw выключен — порт $1 открыт для всех. Включи ufw, предварительно разрешив SSH."
else
  echo "ufw не найден — ограничь доступ к порту $1 (только с $3) в firewall хостера."
fi
EOF
  fi
  cat <<'EOF'
sleep 5
docker ps --filter name=remnanode --format 'remnanode: {{.Status}}'
docker logs --tail 15 remnanode 2>&1
echo "== Готово. В панели нажми Next / проверь, что нода стала онлайн. =="
EOF
}

ask_node_params() { # заполняет NP_PORT NP_SECRET NP_PANEL
  local def_ip
  echo "SECRET_KEY берётся в панели: Ноды → Management → + → Copy docker-compose.yml"
  echo "(или на сервере панели: docker exec -it remnawave cli → Get SECRET_KEY)."
  read -rp "Порт ноды (NODE_PORT) [2222]: " NP_PORT; NP_PORT="${NP_PORT:-2222}"
  [[ "$NP_PORT" =~ ^[0-9]+$ ]] && (( NP_PORT > 0 && NP_PORT < 65536 )) || { err "некорректный порт"; return 1; }
  read -rp "SECRET_KEY: " NP_SECRET
  NP_SECRET=$(echo "$NP_SECRET" | sed -E 's/^[[:space:]]*(SECRET_KEY=)?["'"'"']?//; s/["'"'"']?[[:space:]]*$//')
  [[ "$NP_SECRET" =~ ^[A-Za-z0-9+/=_.-]{20,}$ ]] || { err "SECRET_KEY выглядит некорректно"; return 1; }
  [[ -f "$RW_DIR/.env" ]] && def_ip=$(curl -4 -s --max-time 5 https://ifconfig.me || true)
  read -rp "IP или домен панели (порт ноды откроется только для него; пусто — пропустить) [${def_ip:-}]: " NP_PANEL
  NP_PANEL=$(clean_domain "${NP_PANEL:-$def_ip}")
  if [[ -n "$NP_PANEL" && ! "$NP_PANEL" =~ ^[0-9.]+$ && ! "$NP_PANEL" =~ : ]]; then   # домен → IP
    valid_domain "$NP_PANEL" || { err "«$NP_PANEL» — не IP и не домен"; return 1; }
    local pip; pip=$(ip_of "$NP_PANEL")
    [[ -n "$pip" ]] || { err "домен $NP_PANEL не найден в DNS — укажи IP панели"; return 1; }
    info "Панель $NP_PANEL → $pip"; NP_PANEL="$pip"
  fi
  echo "Домен ноды — адрес, который ты укажешь в панели (Ноды → Адрес) и в хостах для клиентов."
  if [[ -n "${NP_DOMAIN_DEF:-}" ]]; then read -rp "Домен ноды [$NP_DOMAIN_DEF]: " NP_DOMAIN; NP_DOMAIN="${NP_DOMAIN:-$NP_DOMAIN_DEF}"
  else read -rp "Домен ноды (Enter — без домена, по IP): " NP_DOMAIN; fi
  NP_DOMAIN=$(clean_domain "$NP_DOMAIN")
  [[ -z "$NP_DOMAIN" ]] || valid_domain "$NP_DOMAIN" || { err "«$NP_DOMAIN» — не похоже на домен"; return 1; }
}

ip_of() { # домен или IP → первый IPv4
  [[ "$1" =~ ^[0-9]+(\.[0-9]+){3}$ ]] && { echo "$1"; return; }
  getent ahostsv4 "$1" 2>/dev/null | awk 'NR==1{print $1}'
}

node_domain_check() { # домен ноды, IP сервера ноды — указывает ли домен на ноду
  local d="$1" want="$2" got
  [[ -n "$d" ]] || return 0
  got=$(ip_of "$d")
  if [[ -z "$got" ]]; then yel "⚠ Домен ноды $d не найден в DNS — добавь A-запись на ${want:-IP ноды}"
  elif [[ -n "$want" && "$got" != "$want" ]]; then yel "⚠ Домен ноды $d указывает на $got, а нода на $want — поправь A-запись"
  else green "✔ Домен ноды $d указывает на ноду ($got)"; fi
  echo "  В панели: Ноды → нода → Адрес: $d (и в хостах для клиентов)."
  echo "  Поменять потом: Домены → Сменить домен ноды."
}

ssh_target() { # $1 user@host, $2 port → печатает sudo-префикс
  [[ "${1%%@*}" == root ]] && echo "bash -s" || echo "sudo -n bash -s"
}

node_install_local() {
  NP_DOMAIN_DEF=""; ask_node_params || return 1
  node_web_ask || return $?
  node_warp_ask
  node_script "$NP_PORT" "$NP_SECRET" "$NP_PANEL" | bash || return 1
  node_domain_check "$NP_DOMAIN" "$(curl -4 -s --max-time 5 https://ifconfig.me)"
  node_web_up local "$NP_DOMAIN"
  node_warp_up local
}

node_install_remote() {
  local host port name ans
  read -rp "Сервер (user@IP или домен, по умолчанию root@): " host
  [[ -n "$host" ]] || return 0; [[ "$host" == *@* ]] || host="root@$host"
  read -rp "SSH-порт [22]: " port; port="${port:-22}"
  local hh="${host#*@}"; NP_DOMAIN_DEF=""
  [[ "$hh" =~ ^[0-9.]+$ || "$hh" == *:* ]] || NP_DOMAIN_DEF="$hh"   # сервер указан доменом — он же домен ноды
  ask_node_params || return 1
  node_web_ask || return $?
  node_warp_ask
  echo "Подключаюсь к $host..."
  local log rc; log=$(mktemp)
  node_script "$NP_PORT" "$NP_SECRET" "$NP_PANEL" | \
    ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 -p "$port" "$host" "$(ssh_target "$host")" 2>&1 | tee "$log"
  rc=${PIPESTATUS[1]}
  if (( rc == 0 )); then
    green "✓ Нода установлена на $host"
    node_domain_check "$NP_DOMAIN" "$(ip_of "${host#*@}")"
    read -rp "Добавить в список для массового обновления? Имя [${host#*@}]: " name
    node_list_add "${name:-${host#*@}}" "$host" "$port"
    node_web_up "${name:-${host#*@}}|$host|$port" "$NP_DOMAIN"
    node_warp_up "${name:-${host#*@}}|$host|$port"
  else
    fail "Нода не установилась на $host"; why_first "$(tail -c 8000 "$log")" ssh docker apt
    [[ "${host%%@*}" != root ]] && todo "пользователь не root — ему нужен sudo без пароля"
  fi
  rm -f "$log"
}

node_oneliner() {
  NP_DOMAIN_DEF=""; ask_node_params || return 1
  echo; bold "Скопируй целиком и вставь на новом сервере (под root):"; echo
  echo "bash <<'RWNODE'"; node_script "$NP_PORT" "$NP_SECRET" "$NP_PANEL"; echo "RWNODE"
  [[ -n "$NP_DOMAIN" ]] && { echo; node_domain_check "$NP_DOMAIN" ""; }
}

node_list_add() { # имя host port
  mkdir -p "$(dirname "$NODES_FILE")"; touch "$NODES_FILE"; chmod 600 "$NODES_FILE"
  grep -qE "^[^ ]+ $2 $3$" "$NODES_FILE" && { yel "Уже в списке."; return; }
  echo "$1 $2 $3" >> "$NODES_FILE"; green "✓ Добавлена: $1 ($2:$3)"
}

node_list_show() {
  [[ -s "$NODES_FILE" ]] || { echo "  Список пуст ($NODES_FILE)."; return 1; }
  awk '{printf "  %2d) %-20s %s:%s\n", NR, $1, $2, $3}' "$NODES_FILE"
}

node_add_menu() {
  local name host port
  read -rp "Имя ноды: " name; [[ -n "$name" ]] || return
  read -rp "Сервер (user@IP или домен, по умолчанию root@): " host; [[ -n "$host" ]] || return
  [[ "$host" == *@* ]] || host="root@$host"
  read -rp "SSH-порт [22]: " port
  node_list_add "${name// /_}" "$host" "${port:-22}"
}

node_remove_menu() {
  local n; node_list_show || return
  read -rp "Номер для удаления: " n
  [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 1 && n <= $(wc -l < "$NODES_FILE") )) || { echo "  Отменено."; return; }
  sed -i "${n}d" "$NODES_FILE" && green "✓ Удалена"
}

node_ssh_key() {
  local key="$HOME/.ssh/id_ed25519" n lines=() i
  [[ -f "$key" ]] || { ssh-keygen -t ed25519 -N "" -f "$key" -q; green "✓ Создан ключ $key"; }
  node_list_show || return
  read -rp "Номер ноды (Enter — все): " n
  mapfile -t lines < "$NODES_FILE"
  for i in "${!lines[@]}"; do
    [[ -z "$n" || "$n" == $((i+1)) ]] || continue
    read -r nm h p <<< "${lines[$i]}"
    echo "→ $nm ($h) — введи пароль SSH один раз:"
    ssh-copy-id -i "$key.pub" -p "$p" -o StrictHostKeyChecking=accept-new "$h"
  done
}

nodes_update() {
  local lines=() i n sel ok=() failed=() out
  node_list_show || return
  if [[ -n "${NODES_ALL:-}" ]]; then sel=""; else ask "Какие обновить? (Enter — все, или номера через запятую)"; read -r sel; fi
  mapfile -t lines < "$NODES_FILE"
  for i in "${!lines[@]}"; do
    [[ -z "$sel" || ",$sel," == *",$((i+1)),"* ]] || continue
    read -r nm h p <<< "${lines[$i]}"
    echo; bold "→ $nm ($h)"
    out=$(ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 -p "$p" "$h" "$(ssh_target "$h")" <<EOS 2>&1
$RP_VER_FN
$(cat <<'EOS2'
d=""; for x in /opt/remnanode /opt/remnawave-node; do [ -d "$x" ] && d="$x" && break; done
[ -n "$d" ] || { echo "NO_NODE_DIR"; exit 3; }
cd "$d" && docker compose pull -q && docker compose up -d && docker image prune -f >/dev/null
sleep 3
st=$(docker ps --filter name=remnanode --format '{{.Status}}')
v=$(rp_ver remnanode)
echo "RESULT ${v:-?} | $st"
EOS2
)
EOS
    )
    if echo "$out" | grep -q '^RESULT'; then
      ok+=("$nm: $(echo "$out" | grep '^RESULT' | cut -d' ' -f2-)"); green "  ✓ $(echo "$out" | grep '^RESULT' | cut -d' ' -f2-)"
    else
      failed+=("$nm"); red "  ✗ не обновилась"
      if grep -q NO_NODE_DIR <<< "$out"; then cause "на сервере нет ноды в /opt/remnanode"; todo "установи её: Установка → Установка и обновление нод → 2"
      else why_first "$out" ssh docker; fi
    fi
  done
  section "ИТОГ"; printf '  ✓ %s\n' "${ok[@]:-}" | grep -v '✓ $'; printf '  ✗ %s\n' "${failed[@]:-}" | grep -v '✗ $'
  return 0
}

node_menu() {
  while true; do
    screen "Ноды"
    item 1 "Установить ноду на этот сервер"
    item 2 "Установить ноду на другой сервер по SSH"
    item 3 "Показать команду установки" "скопировать и вставить на сервере"
    item 4 "Список нод"
    item 5 "Добавить ноду в список"
    item 6 "Убрать ноду из списка" "сама нода не удаляется"
    item 7 "Настроить вход по SSH-ключу" "без паролей"
    item 8 "Обновить ноды по SSH"
    item 9 "Удалить ноду" "контейнер и файлы — здесь или по SSH"
    hr; item 0 "Назад"
    ask; read -r c
    case "$c" in
      1) run_action "Установка ноды здесь" node_install_local; pause ;;  2) run_action "Установка ноды по SSH" node_install_remote; pause ;;
      3) node_oneliner; pause ;;       4) node_list_show; pause ;;
      5) node_add_menu; pause ;;       6) node_remove_menu; pause ;;
      7) node_ssh_key; pause ;;        8) run_action "Обновление нод по SSH" nodes_update; pause ;;
      9) run_action "Удаление ноды" node_uninstall; pause ;;
      0|q) return ;;
    esac
  done
}


# ---------- удаление ноды ----------
node_rm_script() {
  cat <<'EOF'
d=""; for x in /opt/remnanode /opt/remnawave-node; do [ -d "$x" ] && d="$x"; done
[ -n "$d" ] || { echo NO_NODE_DIR; exit 3; }
cd "$d" || exit 1
c=docker-compose.yml; [ -f "$c" ] || c=compose.yml
docker compose -f "$c" down --rmi all --remove-orphans 2>&1 | tail -3
cd / && rm -rf "$d" && echo "REMOVED $d"
EOF
}

node_reinstall_script() {
  cat <<'EOF'
d=""; for x in /opt/remnanode /opt/remnawave-node /opt/remnawave; do
  for f in docker-compose.yml compose.yml; do [ -f "$x/$f" ] && grep -q 'remnawave/node' "$x/$f" && { d=$x; c=$f; break 2; }; done
done
[ -n "$d" ] || { echo "RP:NONODE"; exit 3; }
cd "$d" || exit 1
cp -a "$c" "$c.bak-reinstall"; [ -f .env ] && cp -a .env .env.bak-reinstall
docker compose -f "$c" pull >/tmp/rp-node-re.log 2>&1 || { echo "RP:PULLFAIL"; tail -5 /tmp/rp-node-re.log; exit 4; }
docker compose -f "$c" down --rmi all --remove-orphans >>/tmp/rp-node-re.log 2>&1
docker compose -f "$c" up -d >>/tmp/rp-node-re.log 2>&1 || { echo "RP:UPFAIL"; tail -5 /tmp/rp-node-re.log; exit 5; }
for i in $(seq 1 15); do [ "$(docker inspect -f '{{.State.Status}}' remnanode 2>/dev/null)" = running ] && { echo "RP:REINSTALLED $d"; exit 0; }; sleep 2; done
echo "RP:NOTRUNNING"; docker logs --tail 20 remnanode 2>&1; exit 6
EOF
}

node_reinstall() {
  local t nm out
  if [[ -n "${TARGETS_FORCE:-}" ]]; then TARGETS=("$TARGETS_FORCE")
  else pick_targets "КАКУЮ НОДУ ПЕРЕУСТАНОВИТЬ" || { echo "  Отменено."; return $RP_CANCEL; }; fi
  echo "Переустановка ноды: свежий образ и новый контейнер. docker-compose, SECRET_KEY и порт остаются —"
  echo "нода останется в панели, перенастраивать ничего не нужно. Клиенты отключатся примерно на минуту."
  local nw=keep
  if (( ${#TARGETS[@]} == 1 )); then node_reweb_ask "${TARGETS[0]}" || return $?; nw="$NODE_REWEB"; fi
  if [[ -z "${NR_YES:-}" ]]; then ask "Переустановить? [y/N]"; read -r out; [[ "$out" =~ ^[YyДд]$ ]] || { echo "  Отменено."; return $RP_CANCEL; }; fi
  local bad=0
  for t in "${TARGETS[@]}"; do
    nm=$(target_name "$t")
    out=$(run_on "$t" "$(node_reinstall_script)" 2>&1 </dev/null)
    case "$out" in
      *RP:REINSTALLED*) green "✔ $nm: нода переустановлена (${out##*RP:REINSTALLED })"; node_reweb_apply "$t" "$nw" || bad=1 ;;
      *RP:NONODE*)      yel "⚠ $nm: ноды нет"; bad=1 ;;
      *RP:PULLFAIL*)    fail "$nm: образ не скачался — нода не тронута" docker "${out#*RP:PULLFAIL}"; bad=1 ;;
      *RP:UPFAIL*|*RP:NOTRUNNING*) fail "$nm: нода не запустилась после переустановки" container "$out"; todo "логи: docker logs --tail 30 remnanode"; bad=1 ;;
      *)                fail "$nm: не получилось"; why_first "$out" ssh docker; bad=1 ;;
    esac
  done
  return $bad
}

node_uninstall() {
  local t nm h p out np
  pick_targets "КАКУЮ НОДУ УДАЛИТЬ" || { echo "  Отменено."; return $RP_CANCEL; }
  (( ${#TARGETS[@]} == 1 )) || { yel "Удаляю по одной ноде — выбери номер, а не «все»."; return $RP_CANCEL; }
  t="${TARGETS[0]}"; nm=$(target_name "$t")
  [[ "$t" == local ]] && np=$(local_node_port 2>/dev/null)
  red "Будет удалено на сервере «$nm»: контейнер remnanode, его образ и каталог /opt/remnanode."
  echo "  Клиенты, подключённые через эту ноду, потеряют связь."
  confirm_delete "Удалить ноду «$nm»" || { echo "  Отменено."; return $RP_CANCEL; }
  steps 2
  step "Удаляю контейнер и файлы ноды"
  out=$(run_on "$t" "$(node_rm_script)" 2>&1)
  if [[ "$out" == *NO_NODE_DIR* ]]; then yel "На сервере «$nm» ноды уже нет (/opt/remnanode не найден)."
  elif [[ "$out" != *REMOVED* ]]; then fail "Нода не удалилась" "" ""; why_first "$out" ssh docker; steps_done; return 1; fi
  step "Убираю из списка RemnaPilot"
  if [[ "$t" != local ]]; then
    IFS='|' read -r nm h p <<< "$t"
    NM="$nm" H="$h" P="$p" perl -ni -e 'print unless $_ eq "$ENV{NM} $ENV{H} $ENV{P}\n"' "$NODES_FILE"
  fi
  steps_done "Удаление ноды"
  green "✔ Нода «$nm» удалена."
  echo "  В панели удали её тоже: Ноды → нода → Удалить — иначе она будет висеть офлайн."
  [[ -n "$np" ]] && echo "  Правило firewall для порта $np осталось — закрыть: Защита → Firewall → Закрыть порт."
  return 0
}

# ---------- смена домена ноды ----------
# Адрес ноды хранится в базе панели в двух местах: nodes.address — по нему панель подключается к ноде,
# hosts.address / sni / host — эти адреса получают клиенты в подписке. Меняем всё в одной транзакции.
db_q() { docker exec "$DB_CT" psql -U "$DB_USER" -d "$DB_NAME" -tAF $'\t' -v ON_ERROR_STOP=1 -c "$1" 2>&1; }
sql_s() { local v="${1//\'/\'\'}"; printf "'%s'" "$v"; }   # строка для SQL

node_domain_change() {
  local rows=() i n sel name old new hosts out ans want got
  db_info >/dev/null 2>&1 || { fail "База панели не найдена"; cause "контейнер Postgres панели не запущен"; todo "запусти панель: cd $RW_DIR && docker compose up -d"; return 1; }
  out=$(db_q "SELECT name, address FROM nodes ORDER BY view_position") \
    || { fail "Не прочитал список нод из базы" db "$out"; return 1; }
  mapfile -t rows < <(grep . <<< "$out")
  (( ${#rows[@]} )) || { yel "В панели ещё нет нод — сначала добавь ноду в панели (Ноды → +)."; return 0; }
  section "НОДЫ В ПАНЕЛИ"
  for i in "${!rows[@]}"; do item $((i + 1)) "${rows[i]%%$'\t'*}" "${rows[i]#*$'\t'}"; done
  item 0 "Отмена"
  ask "Нода"; read -r sel
  [[ "$sel" =~ ^[0-9]+$ ]] && (( sel >= 1 && sel <= ${#rows[@]} )) || { echo "  Отменено."; return $RP_CANCEL; }
  name="${rows[sel-1]%%$'\t'*}"; old="${rows[sel-1]#*$'\t'}"
  hosts=$(db_q "SELECT count(*) FROM hosts WHERE address = $(sql_s "$old") OR sni = $(sql_s "$old") OR host = $(sql_s "$old")")
  echo "  Нода «$name»: адрес $old; хостов с этим адресом: ${hosts:-0}"
  ask "Новый домен (или IP) ноды"; read -r new; new=$(clean_domain "$new")
  [[ -n "$new" && "$new" != "$old" ]] || { echo "  Отменено."; return $RP_CANCEL; }
  valid_domain "$new" || [[ "$new" =~ ^[0-9]+(\.[0-9]+){3}$ ]] || { err "«$new» — не домен и не IP"; return 1; }
  [[ "$(db_q "SELECT count(*) FROM nodes WHERE address = $(sql_s "$new")")" == 0 ]] \
    || { fail "Адрес $new уже занят другой нодой"; todo "в панели у каждой ноды свой адрес"; return 1; }
  want=$(ip_of "$old"); got=$(ip_of "$new")
  if [[ -z "$got" ]] || [[ -n "$want" && "$got" != "$want" ]]; then
    if [[ -z "$got" ]]; then yel "⚠ $new не найден в DNS"; else yel "⚠ $new указывает на $got, а нода сейчас на $want"; fi
    yel "  Если не поправить DNS, панель потеряет связь с нодой, а клиенты — подключение."
    ask "Всё равно сменить? [y/N]"; read -r ans; [[ "$ans" =~ ^[Yy]$ ]] || { echo "  Отменено."; return $RP_CANCEL; }
  else green "✔ $new указывает на ноду ($got)"; fi

  steps 3
  step "Бэкап базы"
  backup_db node-domain || { steps_done; return 1; }
  step "Меняю адрес ноды и хостов"
  out=$(db_q "BEGIN;
    UPDATE nodes SET address = $(sql_s "$new"), updated_at = now() WHERE address = $(sql_s "$old");
    UPDATE hosts SET address = $(sql_s "$new") WHERE address = $(sql_s "$old");
    UPDATE hosts SET sni = $(sql_s "$new") WHERE sni = $(sql_s "$old");
    UPDATE hosts SET host = $(sql_s "$new") WHERE host = $(sql_s "$old");
    COMMIT;") || { fail "Адрес не изменён — база осталась прежней" db "$out"; steps_done; return 1; }
  step "Перезапускаю панель, чтобы она подхватила адрес"
  docker restart remnawave >/dev/null 2>&1; wait_healthy remnawave 120 || yel "⚠ Панель долго запускается — проверь: Панель → Логи"
  steps_done "Смена домена ноды"
  green "✔ Нода «$name»: $old → $new (хостов: ${hosts:-0})"
  echo "  Клиенты получат новый адрес при следующем обновлении подписки."
  echo "  Если у хоста свой TLS-сертификат на ноде (не Reality) — выпусти его для $new."
  echo "  Вернуть как было: Панель → Восстановить из дампа (бэкап *-node-domain.sql.gz)."
}
