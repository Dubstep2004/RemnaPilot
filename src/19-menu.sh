# ---------- меню ----------
# Пункты меню: номер|название|подсказка. Номера внутренние, на экране — номера внутри раздела.
item_info() {
  case "$1" in
    1)  echo "Сменить домены|панель и/или подписка" ;;
    2)  echo "Удалить старые домены|алиасы и ненужные" ;;
    3)  echo "Предпросмотр смены|без изменений" ;;
    4)  echo "Откатить смену домена|" ;;
    5)  echo "Настройки и контейнеры|" ;;
    6)  echo "Обновления|панель · ноды · RemnaPilot" ;;
    7)  echo "Пересоздать контейнеры|" ;;
    8)  echo "Логи|" ;;
    9)  echo "Сертификаты|" ;;
    10) echo "Безопасность|секреты · БД · админ" ;;
    11) echo "Сделать бэкап|" ;;
    12) echo "Восстановить из дампа|" ;;
    13) echo "Установка и обновление нод|" ;;
    14) echo "Статус всех нод|CPU · RAM · диск · версия" ;;
    15) echo "Обновить geoip / geosite|" ;;
    16) echo "WARP на ноде|Cloudflare для ChatGPT и др." ;;
    17) echo "Firewall|ufw" ;;
    18) echo "Защита SSH|порт · fail2ban · ключи" ;;
    19) echo "Ускорение сети|BBR" ;;
    20) echo "Swap|если мало RAM" ;;
    21) echo "Время и часовой пояс|" ;;
    22) echo "Очистка диска|" ;;
    23) echo "Перенос панели на другой сервер|" ;;
    24) echo "Проверка IP сервера|РФ · пинг · скорость" ;;
    25) echo "Подбор SNI для Reality|" ;;
    26) echo "Журнал действий|" ;;
    27) echo "Language / Язык|$( [[ "$RP_LANG" == en ]] && echo English || echo Русский )" ;;
    28) echo "Установить команду rw|" ;;
    29) echo "Сменить каталог панели|$RW_DIR" ;;
    30) echo "О программе и версии|v$RP_VERSION" ;;
    31) echo "Вид меню|$( [[ "$(menu_mode)" == flat ]] && echo "полный список" || echo "папки" )" ;;
    32) echo "Автобэкап|$(bk_sched_name "$(bk_get SCHED off)")" ;;
    33) echo "Оформление|тема · номера · логотип" ;;
    34) echo "Уведомления в Telegram|$(tg_on && echo подключено || echo выключено)" ;;
    35) echo "Удалить RemnaPilot|панель и ноды не трогаются" ;;
    36) echo "Только панель|Remnawave + Nginx или Caddy + HTTPS" ;;
    37) echo "Сменить домен ноды|адрес в панели и у клиентов" ;;
    38) echo "Забыл пароль от панели|сброс через Rescue CLI" ;;
    39) echo "Удалить панель|контейнеры, база и каталог панели" ;;
    40) echo "Обновить RemnaPilot|$(lv=$(cat /etc/rw/.latest_version 2>/dev/null); ver_newer "$RP_VERSION" "$lv" && echo "доступна v$lv" || echo "сейчас v$RP_VERSION")" ;;
    41) echo "Панель + нода на одном сервере|нет панели — поставлю и её; нода сразу в панели" ;;
    42) echo "Страница подписки|$(sp_installed && echo "установлена" || echo "ссылки и QR для клиентов")" ;;
    43) echo "Переустановить панель|данные сохранятся" ;;
    44) echo "Мультипанель|другие серверы с панелью" ;;
    45) echo "Закрыть вход в панель|$(acc_name)" ;;
    46) echo "Защита от перебора пароля|fail2ban для входа в панель" ;;
    47) echo "Selfsteal для Reality|свой сайт для маскировки" ;;
    48) echo "Блокировка торрентов|" ;;
    49) echo "Блокировка рекламы и трекеров|" ;;
    51) echo "Готовые профили Xray|Reality · XHTTP · Trojan · Hysteria2" ;;
    54) echo "Переустановить ноду|свежий образ, настройки сохранятся" ;;
    55) echo "Панель + страница подписки|панель, HTTPS и страница подписки сразу" ;;
    56) echo "Нода на этом сервере|без панели, SECRET_KEY из панели" ;;
    57) echo "Добавить ноду в панель|ставлю по SSH и сразу добавляю в панель" ;;
    58) echo "Переустановить панель + ноду|обе на этом сервере, данные сохранятся" ;;
    59) echo "Переустановить страницу подписки|свежий образ и конфиг" ;;
    60) echo "Диагностика ноды|всё сразу: Xray, сайт, firewall, время" ;;
    61) echo "Доступна ли нода из РФ|любая нода · IP и домен · вывод" ;;
    62) echo "Бэкап нод|нода и selfsteal · восстановление" ;;
    63) echo "Перенос ноды на другой сервер|настройки, сайт, адрес в панели" ;;
    64) echo "Страны нод|флаги в панели по IP" ;;
    53) echo "Удалить ноду|контейнер, образ и каталог ноды" ;;
    52) echo "Hysteria2 на ноде|Let's Encrypt · NET_ADMIN · UDP-порт" ;;
    50) echo "IPv6|$( [[ "$(cat /proc/sys/net/ipv6/conf/all/disable_ipv6 2>/dev/null)" == 1 ]] && echo выключен || echo включён)" ;;
  esac
}

# Папки: название|подсказка|пункты. «@ГРУППА» — подзаголовок внутри папки («_» — пробел).
MENU_SECTIONS=(
  "Установка|панель, ноды, удаление|@УСТАНОВКА 41 55 36 56 57 42 13 @ПЕРЕУСТАНОВКА 58 43 54 59 @УДАЛЕНИЕ 53 39"
  "Домены|смена, домен ноды, откат|1 37 2 3 4"
  "Панель|обновления, база, логи|@УПРАВЛЕНИЕ 5 6 7 8 9 @БАЗА 11 32 12 @ПЕРЕНОС_И_СЕРВЕРЫ 23 44"
  "Защита|вход, пароль, firewall|@ПАНЕЛЬ 45 46 38 10 @СЕРВЕР 17 18"
  "Ноды|профили Xray, Hysteria2|@СОСТОЯНИЕ 14 60 24 61 @ПРОТОКОЛЫ 51 52 47 25 @БЛОКИРОВКИ 48 49 @ОБСЛУЖИВАНИЕ 62 63 64 @ИНСТРУМЕНТЫ 15 16"
  "Сервер|IPv6, BBR, swap|50 19 20 21 22"
  "Прочее|оформление, язык|@НАСТРОЙКИ 33 34 26 27 28 29 @О_ПРОГРАММЕ 30 40 @УДАЛЕНИЕ 35"
)
MENU_ICONS=("📦" "🌐" "🔧" "🔐" "📡" "💻" "🎨")

menu_mode() { local m; m=$(cat /etc/rw/menu_mode 2>/dev/null); [[ "$m" == flat ]] && echo flat || echo sections; }   # по умолчанию — папки

menu_mode_toggle() {
  mkdir -p /etc/rw
  if [[ "$(menu_mode)" == flat ]]; then echo sections > /etc/rw/menu_mode; else echo flat > /etc/rw/menu_mode; fi
}

print_item() { # номер_на_экране внутренний_номер
  local info hint; info=$(item_info "$2"); hint="${info#*|}"; [[ "${UI_HINTS:-on}" == off ]] && hint=""
  item "$1" "${info%%|*}" "$hint"
}

run_item() { # внутренний номер пункта → действие
  local ch="$1"
  case "$ch" in
    1|2|3|4|5|7|9|10|11|12|23|37|38|43|57|58|59|63|64) need_panel || { pause; return 1; } ;;
  esac
  case "$ch" in
    1|2|3|4|5|7|11|12|14|23|24|28|29|36|37|38|41|43|55|56|57|58|59|60|61|63|64) screen "$(case $ch in
        1) echo "Смена доменов";; 2) echo "Удаление доменов";; 3) echo "Предпросмотр смены доменов";; 4) echo "Откат смены домена";;
        5) echo "Настройки и контейнеры";; 7) echo "Пересоздание контейнеров";;
        11) echo "Бэкап базы";; 12) echo "Восстановление базы";; 14) echo "Статус всех нод";;
        23) echo "Перенос панели";; 24) echo "Проверка IP сервера";; 28) echo "Команда rw";; 29) echo "Каталог панели";;
        36) echo "Установка панели";; 37) echo "Смена домена ноды";; 38) echo "Забыл пароль от панели";;
        41) echo "Панель и нода на одном сервере";; 43) echo "Переустановка панели";;
        55) echo "Панель и страница подписки";; 56) echo "Установка ноды";; 57) echo "Добавление ноды в панель";;
        58) echo "Переустановка панели и ноды";; 59) echo "Переустановка страницы подписки";;
        60) echo "Диагностика ноды";; 61) echo "Доступна ли нода из РФ";; 63) echo "Перенос ноды";; 64) echo "Страны нод";;
      esac)"; echo ;;
  esac
  case "$ch" in
    1)  run_action "Смена доменов" change_domains 0; pause ;;
    2)  run_action "Удаление доменов" remove_domains; pause ;;
    3)  change_domains 1; pause ;;
    4)  run_action "Откат смены домена" rollback; pause ;;
    5)  show_current; pause ;;
    6)  update_menu ;;
    7)  run_action "Пересоздание контейнеров" restart_all; pause ;;
    8)  logs_menu ;;
    9)  cert_menu ;;
    10)  security_menu ;;
    11) run_action "Бэкап базы" backup_db; pause ;;
    12) run_action "Восстановление базы" restore_db; pause ;;
    13) node_menu ;;
    14) nodes_status; pause ;;
    15) run_action "geoip/geosite" geo_update; pause ;;
    16) warp_menu ;;
    17) firewall_menu ;;
    18) ssh_menu ;;
    19) net_menu ;;
    20) swap_menu ;;
    21) time_menu ;;
    22) cleanup_menu ;;
    23) run_action "Перенос панели" migrate_panel; pause ;;
    24) run_action "Проверка IP" ip_check; pause ;;
    25) sni_menu ;;
    26) journal_menu ;;
    27) lang_toggle ;;
    31) menu_mode_toggle ;;
    32) bk_menu ;;
    33) ui_menu ;;
    34) tg_menu ;;
    35) with_lock "Удаление RemnaPilot" rp_uninstall ;;
    36) run_action "Установка панели" panel_install; pause ;;
    37) run_action "Смена домена ноды" node_domain_change; pause ;;
    38) run_action "Сброс пароля панели" reset_admin; pause ;;
    39) screen "Удаление панели"; echo; run_action "Удаление панели" panel_uninstall; pause ;;
    40) screen "Обновление RemnaPilot"; echo; self_update_menu; pause ;;
    41) run_action "Панель и нода на одном сервере" panel_node_install; pause ;;
    42) subpage_menu ;;
    43) run_action "Переустановка панели" panel_reinstall; pause ;;
    44) multi_menu ;;
    45) access_menu ;;
    46) bf_menu ;;
    47) selfsteal_menu ;;
    48) torrent_menu ;;
    49) ads_menu ;;
    50) ipv6_menu ;;
    51) xt_menu ;;
    54) screen "Переустановка ноды"; echo; run_action "Переустановка ноды" node_reinstall; pause ;;
    55) run_action "Установка панели и страницы подписки" panel_install sub; pause ;;
    56) run_action "Установка ноды" node_install_local; pause ;;
    57) run_action "Добавление ноды в панель" node_add_remote; pause ;;
    58) run_action "Переустановка панели и ноды" panel_node_reinstall; pause ;;
    59) run_action "Переустановка страницы подписки" subpage_install; pause ;;
    60) run_action "Диагностика ноды" node_diag; pause ;;
    61) run_action "Доступность из РФ" ru_check; pause ;;
    62) node_backup_menu ;;
    63) run_action "Перенос ноды" node_move; pause ;;
    64) run_action "Страны нод" node_flags; pause ;;
    53) screen "Удаление ноды"; echo; run_action "Удаление ноды" node_uninstall; pause ;;
    52) screen "Hysteria2 на ноде"; echo; run_action "Hysteria2 на ноде" hy2_menu; pause ;;
    28) install_cmd; pause ;;
    29) change_dir; pause ;;
    30) about_screen; pause ;;
    *) ;;
  esac
}

# ----- поиск по слову -----
MENU_PICK=""

lc_utf8() { perl -CSA -e 'print lc $ARGV[0]' -- "$1" 2>/dev/null || printf '%s' "${1,,}"; }   # нижний регистр для кириллицы без UTF-8-локали

all_items() { local x n; for x in "${MENU_SECTIONS[@]}"; do for n in ${x##*|}; do [[ "$n" == @* ]] || echo "$n"; done; done; }
sec_count() { local n c=0; for n in $1; do [[ "$n" == @* ]] || c=$((c+1)); done; echo "$c"; }

menu_lookup() { # слово → MENU_PICK = внутренний номер пункта
  local q id name hint hits=() i c hay
  q=$(lc_utf8 "$1")
  MENU_PICK=""
  q="${q#"${q%%[![:space:]]*}"}"; q="${q%"${q##*[![:space:]]}"}"
  (( ${#q} >= 2 )) || return 1
  while read -r id; do
    IFS='|' read -r name hint <<< "$(item_info "$id")"
    hay=$(lc_utf8 "$name $hint $(T "$name") $(T "$hint")")
    [[ "$hay" == *"$q"* ]] && hits+=("$id")
  done < <(all_items)
  case ${#hits[@]} in
    0) yel "  Ничего не найдено: «$1»"; sleep 1; return 1 ;;
    1) MENU_PICK="${hits[0]}"; return 0 ;;
  esac
  section "НАЙДЕНО"
  for i in "${!hits[@]}"; do print_item $((i+1)) "${hits[$i]}"; done
  item 0 "Назад"
  ask; read -r c
  [[ "$c" =~ ^[0-9]+$ ]] && (( c >= 1 && c <= ${#hits[@]} )) && MENU_PICK="${hits[$((c-1))]}"
  [[ -n "$MENU_PICK" ]]
}

# ---------- живой статус ----------
# Пока меню открыто и ничего не вводится, раз в несколько секунд проверяем, изменилось ли то,
# что показывает рамка статуса; изменилось — перерисовываем экран. Без изменений экран не трогаем.
RP_STTY=""
tty_restore() { [[ -n "$RP_STTY" ]] && { stty "$RP_STTY" 2>/dev/null; RP_STTY=""; }; return 0; }
trap tty_restore EXIT

live_sig() { # отпечаток состояния: контейнеры (без «3 minutes ago»), файлы настроек, дата
  docker ps -a --format '{{.Names}}|{{.Status}}|{{.Image}}' 2>/dev/null \
    | sed -E 's/(About )?(an?|[0-9]+|Less than a) (second|minute|hour|day|week|month|year)s?( ago)?//g'
  stat -c '%n %Y %s' "$RW_DIR/.env" "$RW_DIR/nginx/fullchain.pem" "${NODES_FILE:-/etc/rw/nodes.list}" \
    /etc/rw/.latest_version /etc/rw/.latest_panel /etc/rw/.latest_node \
    /etc/rw/.autoupdate_last /etc/rw/.backup_last 2>/dev/null
  date +%F
}

buf_chop() { # убрать последний символ из buf (и в UTF-8, и в байтовой локали)
  local LC_ALL=C last
  while [[ -n "$buf" ]]; do last="${buf: -1}"; buf="${buf%?}"; [[ "$last" == [$'\x80'-$'\xbf'] ]] || break; done
}

tty_wait() { # секунд → 0, если в терминале есть ввод; 1 — тишина. Ничего не читает
  if command -v perl >/dev/null; then
    perl -e 'my $r = ""; vec($r, 0, 1) = 1; exit(select($r, undef, undef, $ARGV[0]) > 0 ? 0 : 1)' "$1" <&0
  else
    local i n; n=$(awk -v s="$1" 'BEGIN { n = int(s * 10 + 0.5); print (n < 1 ? 1 : n) }')   # десятые доли секунды: bash не считает дроби
    for ((i = 0; i < n; i++)); do read -t 0 2>/dev/null && return 0; sleep 0.1; done; read -t 0 2>/dev/null
  fi
}

menu_read() { # имя_переменной → 0: ввод готов; 2: статус изменился, экран надо перерисовать
  local -n _out="$1"; local iv="${UI_LIVE:-5}" buf="" k rc sig
  _out=""
  if [[ ! -t 0 || "$iv" == off || "${UI_STATUS:-full}" == off ]] || ! RP_STTY=$(stty -g 2>/dev/null) || [[ -z "$RP_STTY" ]]; then
    RP_STTY=""; read -r _out; return 0
  fi
  stty -echo -icanon min 1 time 0 2>/dev/null
  sig=$(live_sig)
  while true; do
    # Ждём ввода, ничего не забирая из терминала, и только потом читаем символ. У «read -t» есть гонка:
    # если клавиша приходит ровно в момент таймаута, bash её считывает и теряет.
    if read -t 0 2>/dev/null || tty_wait "$iv"; then IFS= read -rs -n1 k; rc=$?; else rc=142; fi
    if (( rc > 128 )); then                      # тишина: проверяем, не изменилось ли что-то
      [[ -n "$buf" ]] && continue                # человек печатает — не мешаем
      [[ "$(live_sig)" == "$sig" ]] && continue
      tty_restore; return 2
    fi
    if (( rc != 0 )); then tty_restore; echo; _out=0; return 0; fi   # терминал закрыт
    case "$k" in
      "")            # ввод «с запасом» (вставили несколько строк разом) отбрасываем: иначе он попал бы не в тот вопрос
                     while IFS= read -rs -n1 -t 0.001 k; do :; done
                     tty_restore; echo; _out="$buf"; return 0 ;;
      $'\x7f'|$'\b') [[ -n "$buf" ]] && { buf_chop; printf '\b \b'; } ;;
      $'\x15')       while [[ -n "$buf" ]]; do buf_chop; printf '\b \b'; done ;;
      $'\e')         # стрелки и F-клавиши — пропустить ровно одну последовательность
                     if tty_wait 0.05 && IFS= read -rs -n1 k && [[ "$k" == '[' || "$k" == O ]]; then
                       while tty_wait 0.05 && IFS= read -rs -n1 k; do [[ "$k" == [@-~] ]] && break; done
                     fi ;;
      [[:cntrl:]])   ;;
      *)             buf+="$k"; printf '%s' "$k" ;;
    esac
  done
}

menu_handle() { # ввод, массив номеров на экране (имя) → выполнить; 1 — выход/назад
  local ch="$1"; local -n _ids="$2"
  case "$ch" in 0|q|Q|й|Й) return 1 ;; "") return 0 ;; esac
  if [[ "$ch" =~ ^[0-9]+$ ]]; then
    (( ch >= 1 && ch <= ${#_ids[@]} )) || return 0
    case "${_ids[$((ch-1))]}" in s:*) section_menu "${_ids[$((ch-1))]#s:}" ;; *) run_item "${_ids[$((ch-1))]}" ;; esac
  elif menu_lookup "$ch"; then
    run_item "$MENU_PICK"
  fi
  return 0
}

section_menu() { # $1 = индекс папки
  local name hint nums c n ids head
  IFS='|' read -r name hint nums <<< "${MENU_SECTIONS[$1]}"
  while true; do
    apply_ui
    screen "$name"
    printf '  %s%s › %s%s\n' "$C_MUT" "$(T "Главное меню")" "$(T "$name")" "$C0"
    ids=(); head=0
    for n in $nums; do
      if [[ "$n" == @* ]]; then n="${n#@}"; section "${n//_/ }"; head=1; continue; fi
      (( head )) || { section "${name^^}"; head=1; }
      ids+=("$n"); print_item "${#ids[@]}" "$n"
    done
    hr; item 0 "Назад в папки"
    ask; menu_read c; (( $? == 2 )) && continue
    menu_handle "$c" ids || return
    [[ "$(menu_mode)" == flat ]] && return      # сменили вид меню — сразу показать
  done
}

menu() {
  local ch i n name hint nums ids
  while true; do
    apply_ui
    clear
    banner
    echo
    status_box
    ids=()
    if [[ "$(menu_mode)" == flat ]]; then
      # полный список: все пункты со сквозной нумерацией
      for i in "${!MENU_SECTIONS[@]}"; do
        IFS='|' read -r name hint nums <<< "${MENU_SECTIONS[$i]}"
        section "${name^^}"
        for n in $nums; do [[ "$n" == @* ]] && continue; ids+=("$n"); print_item "${#ids[@]}" "$n"; done
      done
    else
      # папки: на главном экране только они, пункты — внутри
      section "ПАПКИ"
      for i in "${!MENU_SECTIONS[@]}"; do
        IFS='|' read -r name hint nums <<< "${MENU_SECTIONS[$i]}"
        ids+=("s:$i")
        item "${#ids[@]}" "${MENU_ICONS[$i]} $(padr "$name" 11)" "$(printf "%2s" "$(sec_count "$nums")")$( [[ "${UI_HINTS:-on}" == off ]] || echo " · $hint")"
      done
    fi
    item 0 "Выход"; hr
    ask; menu_read ch; (( $? == 2 )) && continue
    menu_handle "$ch" ids || exit 0
  done
}

