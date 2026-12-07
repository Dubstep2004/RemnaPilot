#!/usr/bin/env bash
#  ╦═╗┌─┐┌┬┐┌┐┌┌─┐╔═╗┬┬  ┌─┐┌┬┐
#  ╠╦╝├┤ │││││││├─┤╠═╝││  │ │ │
#  ╩╚═└─┘┴ ┴┘└┘┴ ┴╩  ┴┴─┘└─┘ ┴   — пульт управления Remnawave
#
# Copyright (c) 2026 Dubstep2004. Все права защищены. / All rights reserved.
# Условия использования — файл LICENSE: https://github.com/Dubstep2004/RemnaPilot/blob/main/LICENSE
# Копировать, выкладывать и продавать изменённые версии без разрешения автора запрещено.
#
# Репозиторий:    https://github.com/Dubstep2004/RemnaPilot
# Установка:      bash <(curl -sSL https://raw.githubusercontent.com/Dubstep2004/RemnaPilot/main/remnapilot.sh)
#                 или скопируй файл на сервер и запусти  sudo bash remnapilot.sh
# Запуск с меню:  rw   (или sudo bash remnapilot.sh)
# Без меню:       sudo bash remnapilot.sh new.domain.com [--old old.domain.com] [--dir /opt/remnawave] [--dry-run] [--skip-cert]
#                 --cert-method http|alpn|dns|manual  (dns = Cloudflare, токен в CF_Token; manual = TXT вручную)
#                 --sub sub.domain.com [--dry-run] сменить домен подписки
#                 --update                       обновить панель    --update-all   панель + ноды
#                 --self-update [файл]           обновить RemnaPilot с GitHub (с проверкой подлинности) или из файла
#                 --verify                       проверить, что этот файл совпадает с официальным релизом
#                 --whats-new / --changelog      что нового в этой версии / вся история изменений
#                 --uninstall                    удалить RemnaPilot (панель и ноды не трогаются)
#                 --selftest                     самопроверка сервера: всё ли готово (ничего не меняет)
#                 --lang en|ru                   язык интерфейса (меню: «Language / Язык»)
#                 --cert-status                  статус сертификатов
#                 --check-updates                проверить обновления RemnaPilot, панели, ноды
#                 --auto-update                  то, что делает автообновление (для cron)
#                 --backup                       бэкап по расписанию: архив + Telegram (для cron)
#                 --decrypt файл.tar.gz.enc       расшифровать архив бэкапа из Telegram

RP_DEFAULT_SOURCE="Dubstep2004/RemnaPilot"   # официальный репозиторий: отсюда установка и обновления

# Запуск через «curl … | bash»: stdin занят текстом скрипта, меню не сможет читать ввод.
# Скачиваем себя в /usr/local/bin/rw и перезапускаемся уже с клавиатурой.
if [[ -z "${BASH_SOURCE[0]:-}" || "${BASH_SOURCE[0]}" == bash || "${BASH_SOURCE[0]}" == /dev/stdin ]] && [[ ! -t 0 ]]; then
  [[ $EUID -eq 0 ]] || { echo "Запусти от root (sudo -i)"; exit 1; }
  _t=$(mktemp); _b="https://github.com/$RP_DEFAULT_SOURCE/releases/latest/download"
  if curl -fsSL "$_b/remnapilot.sh" -o "$_t" 2>/dev/null; then
    _s=$(curl -fsSL "$_b/remnapilot.sh.sha256" 2>/dev/null | awk '{print $1}')
    if [[ -n "$_s" && "$(sha256sum "$_t" | awk '{print $1}')" != "$_s" ]]; then
      rm -f "$_t"; echo "Контрольная сумма не совпала с релизом — файл подменён или повреждён. Установка отменена."; exit 1
    fi
  else
    curl -fsSL "https://raw.githubusercontent.com/$RP_DEFAULT_SOURCE/main/remnapilot.sh" -o "$_t" 2>/dev/null
  fi
  if bash -n "$_t" 2>/dev/null && grep -q 'RP_NAME="RemnaPilot"' "$_t" && install -m 755 "$_t" /usr/local/bin/rw; then
    rm -f "$_t"; echo "RemnaPilot установлен. Дальше запускай командой:  rw"
    if (exec </dev/tty) 2>/dev/null; then exec /usr/local/bin/rw "$@" </dev/tty; fi
    exit 0
  fi
  rm -f "$_t"; echo "Не удалось скачать RemnaPilot. Сохрани скрипт в файл и запусти:  sudo bash remnapilot.sh"; exit 1
fi

set -o pipefail
export PATH="$PATH:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"   # cron даёт урезанный PATH
RP_NAME="RemnaPilot"
RP_CANCEL=10        # код «отменено пользователем»: не успех и не ошибка (журнал пишет «отменено»)
RP_VERSION="2.19"
CERT_METHOD="${CERT_METHOD:-}"
STOPPED_CT=(); STOPPED_SVC=(); FW_OPENED=()

RW_DIR="/opt/remnawave"
NEW=""; OLD=""; DRY=0; SKIP_CERT=0

# ---------- оформление ----------
# UTF-8 нужен для рамок и правильного выравнивания
if [[ "${LANG:-}${LC_ALL:-}" != *[Uu][Tt][Ff]* ]]; then
  for l in C.UTF-8 C.utf8 en_US.UTF-8; do grep -qix "${l/UTF-8/utf8}\|$l" < <(locale -a 2>/dev/null) && { export LC_ALL="$l"; break; }; done
fi

if [[ -t 1 && -z "${NO_COLOR:-}" ]] && (( $(tput colors 2>/dev/null || echo 0) >= 256 )); then
  C0=$'\e[0m'; CB=$'\e[1m'; CD=$'\e[2m'
  C_ACC=$'\e[38;5;45m'   # бирюзовый — акцент
  C_ACC2=$'\e[38;5;141m' # сиреневый
  C_OK=$'\e[38;5;114m'; C_WARN=$'\e[38;5;221m'; C_ERR=$'\e[38;5;203m'
  C_MUT=$'\e[38;5;245m'; C_LINE=$'\e[38;5;239m'
  GRAD=($'\e[38;5;51m' $'\e[38;5;45m' $'\e[38;5;39m' $'\e[38;5;63m' $'\e[38;5;99m' $'\e[38;5;141m')
elif [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C0=$'\e[0m'; CB=$'\e[1m'; CD=$'\e[2m'
  C_ACC=$'\e[36m'; C_ACC2=$'\e[35m'; C_OK=$'\e[32m'; C_WARN=$'\e[33m'; C_ERR=$'\e[31m'
  C_MUT=$'\e[90m'; C_LINE=$'\e[90m'; GRAD=($'\e[36m' $'\e[36m' $'\e[34m' $'\e[34m' $'\e[35m' $'\e[35m')
else
  C0=""; CB=""; CD=""; C_ACC=""; C_ACC2=""; C_OK=""; C_WARN=""; C_ERR=""; C_MUT=""; C_LINE=""; GRAD=("" "" "" "" "" "")
fi
W=54   # ширина интерфейса

# ---------- настройки оформления (/etc/rw/ui.conf) ----------
UI_CONF="/etc/rw/ui.conf"
ui_get() { local v; v=$(grep -m1 "^$1=" "$UI_CONF" 2>/dev/null | cut -d= -f2-); echo "${v:-$2}"; }
ui_set() {
  mkdir -p "$(dirname "$UI_CONF")"; touch "$UI_CONF"
  if grep -q "^$1=" "$UI_CONF"; then sed -i "s|^$1=.*|$1=$2|" "$UI_CONF"; else echo "$1=$2" >> "$UI_CONF"; fi
}

RP_THEMES=(ocean sunset forest neon ice mono)
apply_ui() { # тема → цвета акцентов и градиент логотипа
  UI_THEME=$(ui_get THEME ocean); UI_NUMS=$(ui_get NUMS plain); UI_LOGO=$(ui_get LOGO big)
  UI_HINTS=$(ui_get HINTS on);    UI_STATUS=$(ui_get STATUS full)
  UI_COMPACT=$(ui_get COMPACT off)
  UI_LIVE=$(ui_get LIVE 5); [[ "$UI_LIVE" =~ ^(off|3|5|10|30)$ ]] || UI_LIVE=5
  [[ -n "${RP_NO_LIVE:-}" ]] && UI_LIVE=off          # для автоматических прогонов с готовым вводом
  [[ -z "$C0" ]] && return 0                       # без цветов — только стиль
  if (( $(tput colors 2>/dev/null || echo 0) < 256 )); then
    [[ "$UI_THEME" == mono ]] && { C_ACC="$CB"; C_ACC2="$CB"; GRAD=("$CB" "$CB" "$CB" "$CB" "$CB" "$CB"); }
    return 0
  fi
  local g
  case "$UI_THEME" in
    sunset) C_ACC=$'\e[38;5;214m'; C_ACC2=$'\e[38;5;205m'; g="226 220 214 208 203 198" ;;
    forest) C_ACC=$'\e[38;5;114m'; C_ACC2=$'\e[38;5;149m'; g="48 41 35 71 107 143" ;;
    neon)   C_ACC=$'\e[38;5;201m'; C_ACC2=$'\e[38;5;51m';  g="201 165 129 93 57 51" ;;
    ice)    C_ACC=$'\e[38;5;153m'; C_ACC2=$'\e[38;5;189m'; g="195 159 153 117 111 147" ;;
    mono)   C_ACC=$'\e[1;38;5;255m'; C_ACC2=$'\e[38;5;250m'; g="255 253 251 249 247 245" ;;
    *)      C_ACC=$'\e[38;5;45m';  C_ACC2=$'\e[38;5;141m'; g="51 45 39 63 99 141" ;;
  esac
  GRAD=(); local c; for c in $g; do GRAD+=($'\e[38;5;'"${c}m"); done
}

theme_name() { case "$1" in ocean) echo "Океан";; sunset) echo "Закат";; forest) echo "Лес";; neon) echo "Неон";; ice) echo "Лёд";; mono) echo "Моно";; esac; }

num_fmt() { # номер пункта в выбранном стиле (ширина 4)
  local n="$1" circ=(⓪ ① ② ③ ④ ⑤ ⑥ ⑦ ⑧ ⑨ ⑩ ⑪ ⑫ ⑬ ⑭ ⑮ ⑯ ⑰ ⑱ ⑲ ⑳)
  [[ "$n" =~ ^[0-9]+$ ]] || { printf '%4s' "$n"; return; }
  case "${UI_NUMS:-plain}" in
    paren)   printf '%4s' "$n)" ;;
    bracket) printf '%4s' "[$n]" ;;
    dot)     printf '%4s' "$n." ;;
    circle)  if (( n <= 20 )); then printf '%3s%s' "" "${circ[$n]}"; else printf '%4s' "($n)"; fi ;;
    *)       printf '%4s' "$n" ;;
  esac
}

# ---------- язык ----------
RP_SELF=$(readlink -f "${BASH_SOURCE[0]:-$0}" 2>/dev/null)
RP_LANG="${RP_LANG:-$(cat /etc/rw/lang 2>/dev/null)}"; [[ "$RP_LANG" == en ]] || RP_LANG=ru

rp_translate() { # фильтр вывода RU→EN по словарю в конце этого файла (без буферизации — подсказки видны сразу)
  perl -e '
    my %d; my $on = 0;
    open(my $f, "<", $ARGV[0]) or die;
    while (<$f>) { chomp; if ($_ eq "__RP_EN__") { $on = 1; next } next unless $on;
      last if $_ eq "__RP_EN_END__";
      my ($r, $e) = split /\t/, $_, 2; $d{$r} = $e if defined $e && length $r }
    my $alt = join "|", map { quotemeta } sort { length($b) <=> length($a) } keys %d;
    my $re = qr/(?<![\xD0\xD1][\x80-\xBF])($alt)(?![\xD0\xD1][\x80-\xBF])/;
    $| = 1; my $buf;
    while (sysread(STDIN, $buf, 65536)) {
      # не резать UTF-8 символ на границе чтения
      while ($buf =~ /[\xC0-\xFF]$/ || $buf =~ /[\xE0-\xFF][\x80-\xBF]$/) { my $more; last unless sysread(STDIN, $more, 1); $buf .= $more }
      $buf =~ s/$re/$d{$1}/g; syswrite(STDOUT, $buf);
    }' "$RP_SELF"
}

# перевод строки целиком внутри скрипта — нужен там, где важна ширина (рамки, заголовки)
declare -A RP_D=(); RP_KEYS=()
rp_load_dict() {
  local r e
  while IFS=$'\t' read -r r e; do
    [[ -n "$e" && ${#r} -ge 3 ]] || continue
    RP_D["$r"]="$e"; RP_KEYS+=("$r")
  done < <(awk '/^__RP_EN__$/{on=1;next} /^__RP_EN_END__$/{exit} on' "$RP_SELF" \
           | awk -F'\t' '{print length($1) "\t" $0}' | sort -t$'\t' -k1,1nr | cut -f2-)
}
T() {
  local s="$1" k
  if [[ "$RP_LANG" == en && ${#RP_KEYS[@]} -gt 0 && "$s" == *[А-Яа-яЁё]* ]]; then
    for k in "${RP_KEYS[@]}"; do [[ "$s" == *"$k"* ]] && s="${s//"$k"/"${RP_D[$k]}"}"; [[ "$s" == *[А-Яа-яЁё]* ]] || break; done
  fi
  printf '%s' "$s"
}

rp_reexec() { # перезапустить скрипт с чистым stdout/stderr
  [[ -n "${RP_TR_PID:-}" ]] && { exec 1>&3 2>&4; trap - EXIT; }
  tty_restore
  if [[ -n "${RP_LOCKED:-}" ]]; then rm -f "$RP_LOCK.who"; flock -u 8 2>/dev/null; RP_LOCKED=""; fi   # не уносить блокировку в новый процесс
  { exec 8>&-; } 2>/dev/null
  exec "$@"
}

lang_toggle() {
  local n; [[ "$RP_LANG" == en ]] && n=ru || n=en
  mkdir -p /etc/rw && echo "$n" > /etc/rw/lang
  jlog INFO "Язык: $n"
  rp_reexec env RP_LANG="$n" bash "$RP_SELF"
}

red()   { printf '%s%s%s\n' "$C_ERR"  "$*" "$C0"; }
green() { printf '%s%s%s\n' "$C_OK"   "$*" "$C0"; }
yel()   { printf '%s%s%s\n' "$C_WARN" "$*" "$C0"; }
bold()  { printf '%s%s%s\n' "$CB"     "$*" "$C0"; }
info()  { printf '%s›%s %s\n' "$C_ACC" "$C0" "$*"; }
err()   { red "✖ $*"; return 1; }
pause() { echo; read -rp "  ${C_MUT}↵ Enter — назад${C0} " _; }
ask()   { printf '\n  %s❯%s %s' "$C_ACC" "$C0" "${1:-Выбор}: "; }   # usage: ask "Текст"; read -r var

repeat() { local s="" i; for ((i=0; i<$2; i++)); do s+="$1"; done; printf '%s' "$s"; }

# ---------- прогресс долгих операций ----------
#   steps 4; step "Бэкап базы"; …; step "Проверка"; steps_done
# Вложенная операция (обновить всё → панель) показывает свои шаги подпунктами.
STEP_N=0; STEP_T=0; STEP_T0=0; STEP_DEPTH=0
dur() { local s=$1; (( s >= 60 )) && printf '%d мин %d сек' $((s / 60)) $((s % 60)) || printf '%d сек' "$s"; }
steps() { STEP_DEPTH=$((STEP_DEPTH + 1)); (( STEP_DEPTH == 1 )) && { STEP_T=$1; STEP_N=0; STEP_T0=$SECONDS; }; return 0; }
step() {
  if (( STEP_DEPTH != 1 )); then info "$1"; return 0; fi
  STEP_N=$((STEP_N + 1)); (( STEP_N > STEP_T )) && STEP_T=$STEP_N
  local w=12 f; f=$(( STEP_N * w / STEP_T ))
  printf '\n  %s%s%s%s%s  %s%d/%d%s  %s%s%s\n' "$C_ACC" "$(repeat ━ "$f")" "$C_LINE" "$(repeat ─ $((w - f)))" "$C0" \
    "$C_MUT" "$STEP_N" "$STEP_T" "$C0" "$CB" "$1" "$C0"
}
steps_done() { # [итог] — показать время; без аргумента — молча
  (( STEP_DEPTH > 0 )) || return 0
  STEP_DEPTH=$((STEP_DEPTH - 1)); (( STEP_DEPTH == 0 )) || return 0
  [[ -n "${1:-}" ]] && green "✔ $1 за $(dur $((SECONDS - STEP_T0)))"
  STEP_T=0; return 0
}
vislen() { local s; s=$(printf '%s' "$1" | sed -E 's/\x1b\[[0-9;]*m//g'); echo "${#s}"; }

hr() { printf '  %s%s%s\n' "$C_LINE" "$(repeat ─ $((W-2)))" "$C0"; }

section() { # заголовок группы в меню:  ДОМЕН ─────────
  local t=" $(T "$1") " n; n=$(( W - 2 - $(vislen "$t") ))
  [[ "${UI_COMPACT:-off}" == on ]] || echo
  printf '  %s%s%s%s%s%s\n' "$C_ACC2$CB" "$t" "$C0" "$C_LINE" "$(repeat ─ $n)" "$C0"
}

item() { # пункт меню: номер, текст, [подсказка]
  printf '  %s%s%s  %s' "$C_ACC$CB" "$(num_fmt "$1")" "$C0" "$2"
  [[ -n "${3:-}" ]] && printf '  %s%s%s' "$C_MUT" "$3" "$C0"
  echo
}

box_top()    { printf '  %s╭%s╮%s\n' "$C_LINE" "$(repeat ─ $((W-4)))" "$C0"; }
box_bottom() { printf '  %s╰%s╯%s\n' "$C_LINE" "$(repeat ─ $((W-4)))" "$C0"; }
box_line()   { # строка внутри рамки с выравниванием по видимой ширине
  local s; s=$(T "$1"); local pad; pad=$(( W - 6 - $(vislen "$s") )); (( pad < 0 )) && pad=0
  printf '  %s│%s %s%s %s│%s\n' "$C_LINE" "$C0" "$s" "$(repeat ' ' $pad)" "$C_LINE" "$C0"
}

banner() {
  local rows=(
    "╦═╗┌─┐┌┬┐┌┐┌┌─┐╔═╗┬┬  ┌─┐┌┬┐"
    "╠╦╝├┤ │││││││├─┤╠═╝││  │ │ │ "
    "╩╚═└─┘┴ ┴┘└┘┴ ┴╩  ┴┴─┘└─┘ ┴ "
  )
  local r i ch out col n=${#GRAD[@]} u="─"
  echo
  if [[ "${UI_LOGO:-big}" == none ]]; then return 0; fi
  if [[ "${UI_LOGO:-big}" == small ]]; then
    printf '   %s◆ %s%sRemnaPilot%s  %sv%s%s\n' "${GRAD[0]}" "$C0" "$CB" "$C0" "$C_LINE" "$RP_VERSION" "$C0"; return 0
  fi
  if (( ${#u} != 1 )); then for r in "${rows[@]}"; do printf '   %s%s%s\n' "$C_ACC" "$r" "$C0"; done
  else for r in "${rows[@]}"; do
    out="   "
    for ((i=0; i<${#r}; i++)); do
      ch="${r:i:1}"; col=$(( i * n / ${#r} ))
      out+="${GRAD[$col]}$ch"
    done
    printf '%s%s\n' "$out" "$C0"
  done; fi
  printf '   %sпульт управления Remnawave%s  %sv%s%s\n' "$C_MUT" "$C0" "$C_LINE" "$RP_VERSION" "$C0"
}

screen() { # экран подменю: заголовок-плашка
  clear 2>/dev/null
  local t; t=$(T "$1"); local n; n=$(( W - 6 - $(vislen "$t") ))
  echo
  printf '  %s◆%s %s%s%s %s%s%s\n' "$C_ACC" "$C0" "$CB" "$t" "$C0" "$C_LINE" "$(repeat ─ $n)" "$C0"
  printf '  %s%s%s\n' "$C_MUT" "$RP_NAME" "$C0"
}

dot() { # цветная точка статуса: ok|warn|err|off
  case "$1" in ok) printf '%s●%s' "$C_OK" "$C0" ;; warn) printf '%s●%s' "$C_WARN" "$C0" ;;
               err) printf '%s●%s' "$C_ERR" "$C0" ;; *) printf '%s○%s' "$C_MUT" "$C0" ;; esac
}

status_box() {
  local DPS; dps_refresh          # снимок живёт только на время отрисовки (видят вложенные функции)
  case "${UI_STATUS:-full}" in off) return 0 ;; compact) status_line; return 0 ;; esac
  status_box_full
}

status_line() { # одна строка вместо рамки
  local app st d=ok dom; app=$(cut -d'|' -f2- <<< "$DPS" | awk -F'|' '$3 ~ /remnawave\/backend/ {print; exit}')
  if [[ ! -f "$RW_DIR/.env" ]]; then st="$(T "панели нет")"; d=off
  elif [[ "$app" == *"|Up"*unhealthy* || "$app" == *Restarting* ]]; then st="$(T "проблемы")"; d=warn
  elif [[ "$app" == *"|Up"* ]]; then st="$(T "работает")"
  else st="$(T "остановлена")"; d=err; fi
  dom=$(detect_old 2>/dev/null)
  printf '   %s %s%s%s  %s%s%s\n' "$(dot $d)" "$CB" "${dom:-RemnaPilot}" "$C0" "$C_MUT" "$st" "$C0"
  update_hints
}

# Снимок контейнеров: один вызов docker на отрисовку экрана вместо нескольких
DPS=""
dps_refresh() { DPS=$(docker ps -a --no-trunc --format '{{.ID}}|{{.Names}}|{{.Status}}|{{.Image}}' 2>/dev/null); }
dps_id() { awk -F'|' -v n="$1" '$2==n {print $1; exit}' <<< "$DPS"; }

status_box_full() {
  local panel_st panel_ver dom days ssl nodes db_st lbl
  lbl() { local l; l=$(T "$1"); local w=9; [[ "$RP_LANG" == en ]] && w=13; local pad=$(( w - ${#l} )); (( pad < 1 )) && pad=1; printf '%s%s%s%s' "$C_MUT" "$l" "$C0" "$(repeat ' ' $pad)"; }

  if [[ -f "$RW_DIR/.env" ]]; then
    local ps; ps=$(cut -d'|' -f2- <<< "$DPS")
    local app; app=$(echo "$ps" | awk -F'|' '$3 ~ /remnawave\/backend|remnawave\/panel/ {print; exit}')
    [[ -z "$app" ]] && app=$(echo "$ps" | grep -E '^remnawave\|' | head -1)
    if   [[ "$app" == *"|Up"*"unhealthy"* || "$app" == *Restarting* ]]; then panel_st="$(dot warn) ${C_WARN}проблемы${C0}"
    elif [[ "$app" == *"|Up"* ]]; then panel_st="$(dot ok) ${C_OK}работает${C0}"
    elif [[ -n "$app" ]];        then panel_st="$(dot err) ${C_ERR}остановлена${C0}"
    else                              panel_st="$(dot off) ${C_MUT}не найдена${C0}"; fi
    panel_ver=$(local_ver "${app%%|*}")
    [[ -n "$panel_ver" ]] && panel_st+="  ${C_MUT}v${panel_ver}${C0}"

    if echo "$ps" | grep -E 'remnawave-db\||postgres' | grep -q '|Up'; then db_st="$(dot ok) ${C_OK}ok${C0}"
    else db_st="$(dot err) ${C_ERR}недоступна${C0}"; fi

    dom=$(detect_old); dom="${dom:-—}"

    local f cp; cp=$(cert_paths_for "$dom" 2>/dev/null); f="${cp%%$'\t'*}"; f="${f:-$RW_DIR/nginx/fullchain.pem}"
    local endd; endd=$(openssl x509 -noout -enddate -in "$f" 2>/dev/null | cut -d= -f2)
    if [[ -f "$f" && -n "$endd" ]]; then
      days=$(( ( $(date -d "$endd" +%s) - $(date +%s) ) / 86400 ))
      if   (( days < 0 ));  then ssl="$(dot err) ${C_ERR}истёк${C0}"
      elif (( days < 15 )); then ssl="$(dot warn) ${C_WARN}${days} дн.${C0}"
      else                       ssl="$(dot ok) ${C_OK}${days} дн.${C0}"; fi
    else ssl="$(dot off) ${C_MUT}через Caddy/Traefik${C0}"; fi

    box_top
    box_line "$(lbl Панель)$panel_st"
    box_line "$(lbl Домен)${CB}${dom}${C0}"
    local sd; sd=$(env_get SUB_PUBLIC_DOMAIN)
    [[ -n "$sd" ]] && box_line "$(lbl Подписка)${sd}"
    box_line "$(lbl SSL)$ssl"
    box_line "$(lbl База)$db_st"
  else
    box_top
    box_line "$(lbl Панель)$(dot off) ${C_MUT}на этом сервере нет${C0}"
  fi
  if [[ -s "${NODES_FILE:-/etc/rw/nodes.list}" ]]; then
    nodes="$(wc -l < "${NODES_FILE:-/etc/rw/nodes.list}") в списке"
  else nodes="список пуст"; fi
  local local_node=""
  grep -q '^[^|]*|remnanode|Up' <<< "$DPS" && local_node="  $(dot ok) ${C_MUT}+ нода здесь${C0}"
  box_line "$(lbl Ноды)${nodes}${local_node}"
  box_bottom
  update_hints
}

ver_newer() { [[ -n "$1" && -n "$2" && "$1" != "$2" && "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" == "$2" ]]; } # $2 новее $1

update_hints() { # строки под рамкой: что можно обновить, последние автодействия (только из кэша, без сети)
  local lv pv lp nv ln app f
  lv=$(cat /etc/rw/.latest_version 2>/dev/null)
  ver_newer "$RP_VERSION" "$lv" && printf '   %s %sДоступен RemnaPilot v%s%s\n' "$(dot warn)" "$C_WARN" "$lv" "$C0"
  if [[ -f "$RW_DIR/.env" ]]; then
    lp=$(cat /etc/rw/.latest_panel 2>/dev/null)
    local DPS="$DPS"; [[ -n "$DPS" ]] || dps_refresh
    app=$(awk -F'|' '$3 ~ /^Up/ && $4 ~ /remnawave\/backend/ {print $2; exit}' <<< "$DPS")
    [[ -n "$app" && -n "$lp" ]] && { pv=$(local_ver "$app"); ver_newer "$pv" "$lp" && printf '   %s %sДоступна панель v%s%s  %s(сейчас v%s)%s\n' "$(dot warn)" "$C_WARN" "$lp" "$C0" "$C_MUT" "$pv" "$C0"; }
  fi
  ln=$(cat /etc/rw/.latest_node 2>/dev/null)
  if [[ -n "$ln" ]] && { [[ -n "$DPS" ]] || local DPS; [[ -n "$DPS" ]] || dps_refresh; grep -q '^[^|]*|remnanode|Up' <<< "$DPS"; }; then
    nv=$(local_ver remnanode); ver_newer "$nv" "$ln" && printf '   %s %sДоступна нода v%s%s\n' "$(dot warn)" "$C_WARN" "$ln" "$C0"
  fi
  for f in /etc/rw/.autoupdate_last /etc/rw/.backup_last; do
    [[ -f "$f" ]] && grep -q '|FAIL|' "$f" && printf '   %s %s%s%s\n' "$(dot err)" "$C_ERR" "$(cut -d'|' -f3- "$f")" "$C0"
  done
  return 0
}

# ---------- утилиты ----------
env_get() { grep -E "^$1=" "$RW_DIR/.env" 2>/dev/null | head -1 | cut -d= -f2- | tr -d '"'"'"' \r'; }

env_set() { # key value
  local k="$1" v="$2" f="$RW_DIR/.env"
  if grep -qE "^$k=" "$f"; then
    K="$k" V="$v" perl -pi -e 's/^\Q$ENV{K}\E=.*/$ENV{K}=$ENV{V}/' "$f"
  else
    echo "$k=$v" >> "$f"
  fi
}

clean_domain() { local d="${1//[[:space:]]/}"; d="${d,,}"; d="${d#http://}"; d="${d#https://}"; echo "${d%%/*}"; }

wrap() { # перенос по словам с учётом UTF-8: текст, ширина
  local w cur=""
  for w in $1; do
    if [[ -z "$cur" ]]; then cur="$w"
    elif (( ${#cur} + 1 + ${#w} <= $2 )); then cur+=" $w"
    else echo "$cur"; cur="$w"; fi
  done
  [[ -n "$cur" ]] && echo "$cur"
}

padr() { set -- "$(T "$1")" "$2"; local pad=$(( $2 - ${#1} )); (( pad < 1 )) && pad=1; printf '%s%s' "$1" "$(repeat ' ' $pad)"; }

valid_domain() { [[ "$1" =~ ^([A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\.)+([A-Za-z]{2,}|xn--[A-Za-z0-9-]{2,})$ ]]; }

detect_old() {
  local d; d=$(env_get FRONT_END_DOMAIN)
  [[ -z "$d" || "$d" == "*" ]] && d=$(env_get PANEL_DOMAIN)
  [[ "$d" == "*" ]] && d=""
  echo "$d"
}

find_files() { # $1 = old domain
  find "$RW_DIR" -maxdepth 3 \
    \( -path '*/data' -o -path '*/db' -o -path '*/postgres*' -o -path '*/backup-*' -o -path '*/backups' \) -prune -o \
    -type f \( -name '.env' -o -name '*.env' -o -name '*.yml' -o -name '*.yaml' \
               -o -name '*.conf' -o -name 'Caddyfile' -o -name '*.toml' \) -print0 2>/dev/null |
  xargs -0 -r grep -lF -- "$1" 2>/dev/null || true
}

find_composes() {
  find "$RW_DIR" -maxdepth 2 \( -path '*/backup-*' -prune \) -o -type f \
    \( -name 'docker-compose.yml' -o -name 'docker-compose.yaml' -o -name 'compose.yml' -o -name 'compose.yaml' \) -print
}

check_dns() { # $1 = domain
  local sip dip
  sip=$(curl -4 -s --max-time 5 https://ifconfig.me || true)
  dip=$(getent ahostsv4 "$1" | awk 'NR==1{print $1}' || true)
  if [[ -z "$dip" ]]; then
    yel "⚠ $1 не найден в DNS — сертификат не выпустится, панель по этому адресу не откроется."
    DNS_WARN=1; return 1
  elif [[ -n "$sip" && "$dip" != "$sip" ]]; then
    yel "⚠ $1 -> $dip, а IP этого сервера $sip — домен смотрит на другой сервер или за прокси Cloudflare."
    DNS_WARN=1; return 1
  else
    green "✓ DNS: $1 -> $dip"
  fi
}

stack_down() {
  local c all; mapfile -t all < <(find_composes)
  for c in "${all[@]}"; do [[ "$(dirname "$c")" != "$RW_DIR" ]] && (cd "$(dirname "$c")" && docker compose -f "$c" down </dev/null); done
  for c in "${all[@]}"; do [[ "$(dirname "$c")" == "$RW_DIR" ]] && (cd "$RW_DIR" && docker compose -f "$c" down </dev/null); done
  return 0
}

stack_up() {
  local c all; mapfile -t all < <(find_composes)
  for c in "${all[@]}"; do [[ "$(dirname "$c")" == "$RW_DIR" ]] && (cd "$RW_DIR" && docker compose -f "$c" up -d); done
  for c in "${all[@]}"; do [[ "$(dirname "$c")" != "$RW_DIR" ]] && (cd "$(dirname "$c")" && docker compose -f "$c" up -d); done
  return 0
}

issue_cert() { # $1 = домен; доп. домены в CERT_EXTRA, пути в CERT_KEY/CERT_FULL; при остановленном nginx
  local ngx="$RW_DIR/nginx" acme="${ACME:-$HOME/.acme.sh/acme.sh}"
  local key="${CERT_KEY:-}" full="${CERT_FULL:-}" x cp
  if [[ -z "$full" ]] && cp=$(cert_paths_for "$1") && [[ -n "$cp" ]]; then
    full="${cp%%$'\t'*}"; key="${cp#*$'\t'}"
  fi
  full="${full:-$ngx/fullchain.pem}"; key="${key:-$ngx/privkey.key}"
  local extra="${CERT_EXTRA:-}"; [[ -z "$extra" ]] && extra=$(names_sharing_cert "$1" 2>/dev/null)
  local dargs=(-d "$1"); for x in $extra; do [[ "$x" != "$1" ]] && dargs+=(-d "$x"); done
  if ! nginx_has_ssl; then
    echo "Nginx с ssl не найден — сертификат выпустит Caddy/Traefik."; return 0
  fi
  acme=$(acme_bin) || acme=""
  if [[ -z "$acme" ]]; then
    info "Устанавливаю acme.sh — он выпускает и продлевает сертификаты Let's Encrypt..."
    local alog; alog=$( { curl -fsSL https://get.acme.sh | sh; } 2>&1)
    acme=$(acme_bin) || { fail "acme.sh не установился" net "$alog"; yel "⚠ Сертификат для $1 не выпущен."; return 1; }
    green "✔ acme.sh установлен"
  fi
  "$acme" --set-default-ca --server letsencrypt >/dev/null 2>&1

  CERT_DOMAIN="$1"; CERT_ARGS=("${dargs[@]}"); CERT_K="$key"; CERT_F="$full"; ACME_BIN="$acme"
  local method="${CERT_METHOD:-}" tried=" " ch
  [[ -z "$method" ]] && method=$(auto_cert_method)

  while true; do
    [[ "$method" == cancel ]] && { yel "Сертификат не выпущен — сделай это позже в разделе «Сертификаты»."; return 1; }
    if try_cert_method "$method"; then
      green "✔ Сертификат: $full"
      acme_forget_others "$full" "$1"
      ensure_acme_cron "$acme"
      [[ "$method" == manual ]] && yel "⚠ Ручной DNS не продлевается сам — через ~60 дней повтори выпуск (раздел «Сертификаты»)." \
                                || green "✔ Автопродление настроено (acme.sh cron, способ: $(method_name "$method"))"
      return 0
    fi
    tried+="$method "
    echo
    yel "Попробовать другой способ?"
    local opts=() o n=0
    for o in http alpn dns manual; do [[ "$tried" == *" $o "* ]] || opts+=("$o"); done
    for o in "${opts[@]}"; do n=$((n+1)); item $n "$(method_name "$o")" "$(method_hint "$o")"; done
    item 0 "Отмена"
    ask; read -r ch
    if [[ "$ch" =~ ^[0-9]+$ ]] && (( ch >= 1 && ch <= ${#opts[@]} )); then method="${opts[$((ch-1))]}"; else method=cancel; fi
  done
}

method_name() { case "$1" in http) echo "Порт 80 (HTTP)";; alpn) echo "Порт 443 (TLS-ALPN)";; dns) echo "DNS Cloudflare";; manual) echo "DNS вручную";; esac; }

method_hint() {
  case "$1" in
    http)   port_busy 80  && echo "занят: $(port_owner 80) — остановлю на время" || echo "свободен" ;;
    alpn)   port_busy 443 && echo "занят: $(port_owner 443) — остановлю на время" || echo "свободен" ;;
    dns)    echo "порты не нужны, нужен API-токен" ;;
    manual) echo "любой DNS-провайдер, без автопродления" ;;
  esac
}

auto_cert_method() { # выбирает способ; при занятых портах спрашивает
  if   ! port_busy 80;  then echo http
  elif ! port_busy 443; then echo alpn
  else
    {
      yel "Заняты оба порта: 80 — $(port_owner 80), 443 — $(port_owner 443)"
      item 1 "Порт 80" "временно остановлю $(port_owner 80) и верну обратно"
      item 2 "DNS Cloudflare" "порты не нужны"
      item 3 "DNS вручную" "добавишь TXT-запись у регистратора"
      item 0 "Отмена"
      ask
    } >&2
    local ch; read -r ch
    case "$ch" in 1) echo http ;; 2) echo dns ;; 3) echo manual ;; *) echo cancel ;; esac
  fi
}

try_cert_method() { # $1 = http|alpn|dns|manual -> 0 при успехе
  local m="$1" port="" rc=0 log; log=$(mktemp)
  STOPPED_CT=(); STOPPED_SVC=(); FW_OPENED=()
  case "$m" in http) port=80 ;; alpn) port=443 ;; esac

  if [[ -n "$port" ]]; then
    if port_busy "$port"; then free_port "$port" || { restore_after_cert; return 1; }; fi
    if ! command -v socat >/dev/null; then       # acme.sh standalone/alpn без socat не работает
      info "Устанавливаю socat..."
      pkg_install socat || { fail "socat не установился — без него выпуск через порт не работает" apt "$PKG_LOG"
                             todo "или выбери DNS Cloudflare — socat для него не нужен"; restore_after_cert; return 1; }
    fi
    fw_open "$port"
    if [[ "$m" == alpn ]] && behind_proxy "$CERT_DOMAIN"; then
      yel "⚠ $CERT_DOMAIN смотрит не на этот сервер (похоже на прокси Cloudflare) — TLS-ALPN через прокси не работает."
    fi
  fi

  write_renew_hooks "$CERT_DOMAIN" "$port"
  local common=("${CERT_ARGS[@]}" --force --server letsencrypt
    --key-file "$CERT_K" --fullchain-file "$CERT_F" --reloadcmd "$HOOK_DIR/$CERT_DOMAIN-reload.sh")
  local hooks=(--pre-hook "$HOOK_DIR/$CERT_DOMAIN-pre.sh" --post-hook "$HOOK_DIR/$CERT_DOMAIN-post.sh")

  local names="" x; for x in "${CERT_ARGS[@]}"; do [[ "$x" != -d ]] && names+="${names:+, }$x"; done
  info "Выпускаю сертификат для $names — $(method_name "$m")"
  case "$m" in
    http) "$ACME_BIN" --issue --standalone "${common[@]}" "${hooks[@]}" 2>&1 | tee "$log"; rc=${PIPESTATUS[0]} ;;
    alpn) "$ACME_BIN" --issue --alpn       "${common[@]}" "${hooks[@]}" 2>&1 | tee "$log"; rc=${PIPESTATUS[0]} ;;
    dns)
      if [[ -z "${CF_Token:-}" ]] && ! grep -q '^SAVED_CF_Token=' "$HOME/.acme.sh/account.conf" 2>/dev/null; then
        echo "  Нужен API-токен Cloudflare: dash.cloudflare.com → My Profile → API Tokens → «Edit zone DNS»."
        read -rsp "  CF_Token: " CF_Token; echo
        [[ -n "$CF_Token" ]] || { restore_after_cert; return 1; }
        export CF_Token
      fi
      "$ACME_BIN" --issue --dns dns_cf "${common[@]}" 2>&1 | tee "$log"; rc=${PIPESTATUS[0]} ;;
    manual) manual_dns_issue "$log"; rc=$? ;;
  esac
  restore_after_cert

  (( rc == 0 )) && { rm -f "$log"; return 0; }
  red "✖ Сертификат не выпущен ($(method_name "$m"))"
  explain_acme_error "$log" "$m"
  rm -f "$log"; return 1
}

behind_proxy() { # домен резолвится не в IP сервера
  local sip dip; sip=$(curl -4 -s --max-time 5 https://ifconfig.me); dip=$(getent ahostsv4 "$1" | awk 'NR==1{print $1}')
  [[ -n "$sip" && -n "$dip" && "$sip" != "$dip" ]]
}

manual_dns_issue() { # $1 = лог; ручной DNS-01: показать TXT, дождаться, выпустить
  local log="$1" d rec ok ans
  local flag=--yes-I-know-dns-manual-mode-enough-go-ahead-please
  "$ACME_BIN" --issue --dns "${CERT_ARGS[@]}" --force --server letsencrypt "$flag" >"$log" 2>&1
  mapfile -t rec < <(grep -oE "Domain: '[^']+'|TXT value: '[^']+'" "$log" | sed -E "s/^[^']*'//; s/'$//")
  (( ${#rec[@]} >= 2 )) || { cat "$log"; return 1; }
  section "ДОБАВЬ TXT-ЗАПИСИ У РЕГИСТРАТОРА"
  for ((i=0; i<${#rec[@]}; i+=2)); do
    printf '   Имя:      %s%s%s\n   Значение: %s%s%s\n\n' "$CB" "${rec[i]}" "$C0" "$C_ACC" "${rec[i+1]}" "$C0"
  done
  echo "  TTL — минимальный. Если у домена несколько имён, записей будет несколько с одним именем — добавь все."
  while true; do
    ask "Добавил? Enter — проверить, q — отмена"; read -r ans; [[ "$ans" == q ]] && return 1
    ok=1
    for ((i=0; i<${#rec[@]}; i+=2)); do
      if command -v dig >/dev/null; then
        grep -qxF "${rec[i+1]}" < <(dig +short TXT "${rec[i]}" @1.1.1.1 | tr -d '"') || ok=0
      else
        grep -qF "${rec[i+1]}" < <(curl -fsS "https://dns.google/resolve?name=${rec[i]}&type=TXT") || ok=0
      fi
    done
    (( ok )) && { green "✔ TXT-записи видны"; break; }
    yel "  Пока не видно — DNS обновляется от минуты до получаса. Подожди и нажми Enter ещё раз."
  done
  "$ACME_BIN" --renew "${CERT_ARGS[@]}" --force "$flag" >>"$log" 2>&1 || { tail -15 "$log"; return 1; }
  "$ACME_BIN" --install-cert "${CERT_ARGS[@]}" --key-file "$CERT_K" --fullchain-file "$CERT_F" \
    --reloadcmd "$HOOK_DIR/$CERT_DOMAIN-reload.sh" >>"$log" 2>&1
}

explain_acme_error() { # $1 лог acme.sh, $2 способ — причина и что делать
  local l="$1" m="$2" p; p=$( [[ $m == alpn ]] && echo 443 || echo 80 )
  if   grep -qiE 'rateLimited|too many (certificates|failed)' "$l"; then
    cause "лимит Let's Encrypt — слишком много попыток для этого домена"
    todo "подожди час (при лимите на число сертификатов — до недели)"
  elif grep -qiE 'NXDOMAIN|no valid A records|DNS problem' "$l"; then
    cause "домена нет в DNS или он указывает не на этот сервер"
    todo "добавь у регистратора A-запись на IP сервера: $(curl -4 -s --max-time 5 https://ifconfig.me 2>/dev/null)" "и подожди 5–10 минут"
  elif grep -qiE 'already used|Address already in use|Cannot listen|is not free' "$l"; then
    cause "порт $p занят: $(port_owner "$p")"
    if [[ $m == alpn ]]; then todo "выбери другой способ: порт 80 или DNS Cloudflare"
    else todo "выбери другой способ: порт 443 или DNS Cloudflare"; fi
  elif grep -qiE 'Timeout|Connection refused|connection reset|Fetching .* Timeout' "$l"; then
    cause "Let's Encrypt не достучался до сервера — порт $p закрыт снаружи"
    todo "открой этот порт у хостера (firewall / security group)" "или выбери DNS Cloudflare — порты не нужны"
  elif grep -qiE 'Invalid response|unauthorized|403|404' "$l"; then
    cause "проверку получил не этот сервер — домен смотрит на другой IP или включён прокси Cloudflare"
    if [[ "$m" == alpn ]]; then todo "через прокси Cloudflare работают только порт 80 и DNS"
    else todo "проверь A-запись домена" "или выбери DNS Cloudflare"; fi
  elif grep -qiE 'CF_Token|Invalid (api|request headers)|Authentication error|9109|10000' "$l"; then
    cause "неверный токен Cloudflare или у него нет прав Zone → DNS → Edit"
    todo "создай токен: dash.cloudflare.com → My Profile → API Tokens → «Edit zone DNS»" "при следующей попытке спрошу его заново"
    sed -i '/^SAVED_CF_/d' "$HOME/.acme.sh/account.conf" 2>/dev/null; unset CF_Token
  else
    log_tail "$(cat "$l")" 6
  fi
}

# ---------- понятные ошибки ----------
# Вместо «не удалось» — причина и что делать. why ВИД ЛОГ разбирает вывод упавшей команды.
#   fail "Панель не обновилась" docker "$log"
#     ✖ Панель не обновилась
#        Причина:    Docker Hub не отвечает с этого сервера
#        Что делать: …
cause() { TODO_SHOWN=""; printf '   %s%s%s %s\n' "$C_WARN" "$(padr "Причина:" 12)" "$C0" "$1"; }
todo()  { local l; for l in "$@"; do        # метка «Что делать:» — один раз на блок ошибки
            if [[ -z "${TODO_SHOWN:-}" ]]; then printf '   %s%s%s %s\n' "$C_ACC" "$(padr "Что делать:" 12)" "$C0" "$l"; TODO_SHOWN=1
            else printf '   %12s %s\n' "" "$l"; fi; done; }
fail()  { TODO_SHOWN=""; red "✖ $1"; [[ -n "${2:-}" ]] && why "$2" "${3:-}"; return 1; }

log_tail() { # последние значимые строки, если причину не узнали
  [[ -n "$1" ]] || return 0
  printf '   %s%s%s\n' "$C_MUT" "Последние строки:" "$C0"
  grep -v '^[[:space:]]*$' <<< "$1" | tail -"${2:-5}" | cut -c1-160 | sed 's/^/     /'
}

why() { # вид (docker|container|apt|ssh|net|telegram|db), текст лога → 0 если причина узнана
  local k="$1" t="$2" p
  case "$k" in
    docker|container|db)
      if grep -qiE 'no space left on device' <<< "$t"; then
        cause "на диске кончилось место"; todo "освободи место: Сервер → Очистка диска, потом повтори"; return 0
      fi ;;
  esac
  case "$k" in
    docker)
      if grep -qiE 'toomanyrequests|rate limit' <<< "$t"; then
        cause "Docker Hub ограничил скачивание (лимит на число загрузок с одного IP)"
        todo "подожди 1–6 часов и повтори" "или войди в Docker Hub: docker login"
      elif grep -qiE 'manifest (for .* )?(unknown|not found)|not found: manifest|repository does not exist|failed to resolve reference .*: not found' <<< "$t"; then
        cause "такой версии образа нет"
        todo "проверь тег image: в docker-compose.yml" "или выбери версию: Панель → Обновления → Закрепить версию панели"
      elif grep -qiE 'registry-1\.docker\.io|docker\.io|production\.cloudflare\.docker\.com|auth\.docker\.io' <<< "$t" \
           && grep -qiE 'timeout|i/o timeout|connection (refused|reset)|no such host|EOF|handshake' <<< "$t"; then
        cause "Docker Hub не отвечает с этого сервера (блокировка или сбой сети)"
        todo "добавь зеркало в /etc/docker/daemon.json:" \
             '  { "registry-mirrors": ["https://mirror.gcr.io"] }' \
             "затем: systemctl restart docker — и повтори"
      elif p=$(grep -oiE '(0\.0\.0\.0|127\.0\.0\.1|\[::\]):[0-9]+' <<< "$t" | head -1) \
           && grep -qiE 'address already in use|port is already allocated' <<< "$t"; then
        p="${p##*:}"
        cause "порт $p уже занят: $(port_owner "$p")"
        todo "освободи порт или смени его в docker-compose.yml" "кто занял: ss -ltnp 'sport = :$p'"
      elif grep -qiE 'Cannot connect to the Docker daemon|docker\.sock.*(no such file|connection refused)' <<< "$t"; then
        cause "Docker не запущен"; todo "systemctl start docker"
      elif grep -qiE 'permission denied.*docker\.sock' <<< "$t"; then
        cause "нет прав на Docker"; todo "запусти RemnaPilot под root: sudo rw"
      elif grep -qiE 'yaml:|services\.[^ ]+ (must|additional)|Additional property|invalid compose' <<< "$t"; then
        cause "ошибка в docker-compose.yml"; todo "покажет строку с ошибкой: docker compose config" "бэкап конфига — файлы *.bak-* рядом"
      else log_tail "$t"; return 1; fi ;;
    container)
      if grep -qiE 'password authentication failed|Authentication failed against database server|credentials for .* are not valid|P1000' <<< "$t"; then
        cause "пароль базы в .env не совпадает с паролем в Postgres"
        todo "Защита → Безопасность → 1 — сверит и предложит исправить"
      elif grep -qiE 'ECONNREFUSED ?[^ ]*:6379|Redis.*(ECONNREFUSED|connection|getaddrinfo)|getaddrinfo .*(redis|valkey)' <<< "$t"; then
        cause "панель не достучалась до Redis (Valkey) — он хранит кэш и очереди"
        todo "проверь контейнер: docker ps -a | grep redis" "его логи: docker logs --tail 30 remnawave-redis"
      elif grep -qiE "ECONNREFUSED ?[^ ]*:5432|Can't reach database|getaddrinfo .*(db|postgres)" <<< "$t"; then
        cause "панель не достучалась до базы данных"
        todo "проверь контейнер базы: docker ps -a | grep db" "его логи: docker logs --tail 30 remnawave-db"
      elif grep -qiE 'EADDRINUSE|address already in use' <<< "$t"; then
        p=$(grep -oiE 'EADDRINUSE[^0-9]*[0-9.:]*:([0-9]+)' <<< "$t" | grep -oE '[0-9]+$' | head -1)
        if [[ -n "$p" ]]; then cause "порт $p занят: $(port_owner "$p")"; else cause "нужный порт занят другой программой"; fi
        todo "освободи порт или смени его в .env (APP_PORT, METRICS_PORT)"
      elif grep -qiE 'out of memory|OOMKilled|JavaScript heap|Killed' <<< "$t"; then
        cause "не хватило памяти"; todo "добавь swap: Сервер → Swap" "или возьми сервер с 2 ГБ памяти и больше"
      # строки про миграции есть в каждом запуске («No pending migrations») — нужен именно сбой миграции
      elif grep -qiE 'P30(0[5-9]|1[0-9])|migrations? .*failed|failed to apply .*migration|migrate found failed' <<< "$t"; then
        cause "не прошла миграция базы на новую версию"
        todo "верни прошлую версию: Панель → Обновления → Откатить последнее обновление" "(бэкап базы сделан перед обновлением)"
      elif grep -qiE 'invalid environment|environment variable|must be (a|an|defined)|is required|ZodError|validation' <<< "$t"; then
        cause "в .env не хватает настройки или она неверная — новая версия могла добавить переменные"
        todo "сравни .env с .env.sample из документации новой версии: docs.rw"
      else log_tail "$t" 8; return 1; fi ;;
    db)
      if grep -qiE 'password authentication failed|Authentication failed against database server|role .* does not exist' <<< "$t"; then
        cause "логин или пароль базы в .env не подходят"; todo "Защита → Безопасность → 1"
      elif grep -qiE 'database .* does not exist' <<< "$t"; then
        cause "в .env указана база, которой нет"; todo "проверь DATABASE_URL в $RW_DIR/.env"
      elif grep -qiE 'is not running|No such container|cannot exec' <<< "$t"; then
        cause "контейнер базы не запущен"; todo "запусти панель: cd $RW_DIR && docker compose up -d"
      else log_tail "$t"; return 1; fi ;;
    apt)
      if grep -qiE 'Could not get lock|Unable to acquire the dpkg|is held by process' <<< "$t"; then
        cause "установщик пакетов занят — обычно это автообновление системы"
        todo "подожди 2–5 минут и повтори"
      elif grep -qiE 'dpkg was interrupted' <<< "$t"; then
        cause "прошлая установка пакетов прервалась"; todo "dpkg --configure -a — и повтори"
      elif grep -qiE 'Temporary failure resolving|Could not resolve|Failed to fetch|Network is unreachable' <<< "$t"; then
        cause "нет связи с репозиторием пакетов"; todo "проверь интернет и DNS: ping -c1 deb.debian.org"
      elif grep -qiE 'Unable to locate package|has no installation candidate' <<< "$t"; then
        cause "пакета нет в списках системы"; todo "apt update — и повтори"
      elif grep -qiE 'no space left' <<< "$t"; then
        cause "на диске кончилось место"; todo "Сервер → Очистка диска"
      else log_tail "$t"; return 1; fi ;;
    ssh)
      if grep -qiE 'Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED' <<< "$t"; then
        cause "сменился ключ сервера — его переустановили или это другой сервер с тем же адресом"
        todo "если сервер переустанавливал ты: ssh-keygen -R <адрес> — и повтори"
      elif grep -qiE 'ssh: Could not resolve hostname' <<< "$t"; then
        cause "адрес сервера не найден"; todo "проверь IP или домен"
      elif grep -qiE 'ssh: connect to host .*Connection refused' <<< "$t"; then
        cause "на этом порту не работает SSH"; todo "проверь порт SSH (по умолчанию 22)"
      elif grep -qiE 'ssh: connect to host .*(timed out|No route to host|Network is unreachable)|Connection timed out during banner' <<< "$t"; then
        cause "сервер не отвечает — выключен или порт SSH закрыт firewall"
        todo "проверь, что сервер включён и порт SSH открыт у хостера"
      elif grep -qiE 'Permission denied \((publickey|password|keyboard)|Too many authentication failures' <<< "$t"; then
        cause "сервер не принял ключ или пароль"
        todo "добавь ключ: ssh-copy-id -p <порт> root@<адрес>" "проверь, что вход под root разрешён"
      else log_tail "$t"; return 1; fi ;;
    net)
      if grep -qE 'curl: \(6\)|Could not resolve host' <<< "$t"; then
        cause "сервер не может найти адрес — не работает DNS"; todo "проверь /etc/resolv.conf или поставь DNS 1.1.1.1"
      elif grep -qE 'curl: \((7|28|35|56)\)' <<< "$t"; then
        cause "нет связи с GitHub (блокировка или сбой сети)"
        todo "скачай remnapilot.sh из релиза на компьютер:" "  github.com/Dubstep2004/RemnaPilot/releases/latest" "скопируй на сервер и запусти: sudo bash remnapilot.sh"
      elif grep -qE 'curl: \(22\)|404' <<< "$t"; then
        cause "файла нет по этому адресу"; todo "проверь адрес или попробуй позже"
      else log_tail "$t"; return 1; fi ;;
    telegram)
      if grep -qiE '"error_code":401|Unauthorized' <<< "$t"; then
        cause "неверный токен бота"; todo "возьми токен у @BotFather → /mybots → API Token"
      elif grep -qiE 'chat not found' <<< "$t"; then
        cause "бот не знает этот чат"; todo "открой бота в Telegram и нажми Start (/start)"
      elif grep -qiE 'bot was blocked|user is deactivated' <<< "$t"; then
        cause "бот заблокирован в Telegram"; todo "открой бота и разблокируй его"
      elif grep -qiE 'Too Many Requests|"error_code":429' <<< "$t"; then
        cause "Telegram ограничил частоту сообщений"; todo "подожди минуту"
      elif [[ -z "$t" ]] || grep -qE 'curl: \(' <<< "$t"; then
        cause "нет связи с api.telegram.org — в РФ он часто заблокирован"
        todo "отправка работает с серверов за границей" "или пропиши прокси: export https_proxy=… в /etc/environment"
      else log_tail "$t" 3; return 1; fi ;;
  esac
  return 0
}

why_short() { # вид, лог → одна строка причины без цвета (для журнала и Telegram); пусто, если не узнали
  ( RP_LANG=ru C_WARN="" C_ACC="" C0="" C_MUT=""; why "$1" "$2" 2>/dev/null ) | sed -n 's/^ *Причина: *//p' | head -1
}

why_first() { # лог, виды… — первая узнанная причина; иначе последние строки лога
  local t="$1" k o; shift
  for k; do o=$(why "$k" "$t") && { printf '%s\n' "$o"; return 0; }; done
  log_tail "$t"; return 1
}
# ---------- автообновление сертификата ----------
HOOK_DIR="/usr/local/lib/rw-cert"

nginx_ct() {
  local n
  n=$(docker ps -a --format '{{.Names}}\t{{.Image}}' 2>/dev/null | awk -F'\t' '$2 ~ /nginx|angie/ && $1 ~ /remna/ {print $1; exit}')
  [[ -z "$n" ]] && n=$(find_composes | xargs -r grep -hoE 'container_name:[[:space:]]*["'"'"']?[A-Za-z0-9_.-]*(nginx|angie)[A-Za-z0-9_.-]*' 2>/dev/null \
                        | head -1 | sed -E 's/.*:[[:space:]]*["'"'"']?//')
  echo "${n:-remnawave-nginx}"
}

write_renew_hooks() { # $1 = домен, $2 = порт для standalone (пусто для dns)
  # Хуки автопродления (их запускает acme.sh из cron). pre: если порт занят — останавливает то, что его держит,
  # и открывает порт в firewall; post: закрывает порт и запускает остановленное обратно. Что сделано — в .state.
  # nginx останавливается, только если он действительно на этом порту: при DNS и при «порт 80» панель не падает.
  local d="$1" p="${2:-}" ng x st="$HOOK_DIR/$1.state"
  ng=$(nginx_ct)
  mkdir -p "$HOOK_DIR"
  {
    echo '#!/bin/sh'
    echo "# rp-hooks-v2 · сгенерировано RemnaPilot · домен $d · порт ${p:-нет (DNS)}"
    echo ": > $st"
    if [[ -n "$p" ]]; then
      echo "busy() { ss -ltnH 'sport = :$p' 2>/dev/null | grep -q .; }"
      for x in "$ng" "${STOPPED_CT[@]:-}"; do
        [[ -n "$x" ]] && echo "busy && docker stop $x >/dev/null 2>&1 && echo 'ct $x' >> $st"
      done
      for x in "${STOPPED_SVC[@]:-}"; do [[ -n "$x" ]] && echo "busy && systemctl stop $x && echo 'svc $x' >> $st"; done
      cat <<EOF
if command -v ufw >/dev/null && ufw status | grep -q '^Status: active'; then
  ufw status | grep -qE '^($p|$p/tcp)[[:space:]]+ALLOW' || { ufw allow $p/tcp >/dev/null && echo 'fw ufw' >> $st; }
elif command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then
  firewall-cmd --query-port=$p/tcp >/dev/null 2>&1 || { firewall-cmd --add-port=$p/tcp >/dev/null && echo 'fw fwd' >> $st; }
elif command -v iptables >/dev/null && iptables -S INPUT 2>/dev/null | grep -qE '^-P INPUT (DROP|REJECT)'; then
  iptables -C INPUT -p tcp --dport $p -j ACCEPT 2>/dev/null || { iptables -I INPUT -p tcp --dport $p -j ACCEPT && echo 'fw ipt' >> $st; }
fi
EOF
    fi
    echo "exit 0"
  } > "$HOOK_DIR/$d-pre.sh"

  {
    echo '#!/bin/sh'
    echo "# rp-hooks-v2 · закрыть порт и запустить остановленное обратно"
    echo "[ -f $st ] || exit 0"
    if [[ -n "$p" ]]; then cat <<EOF
case "\$(grep '^fw ' $st | cut -d' ' -f2)" in
  ufw) ufw delete allow $p/tcp >/dev/null ;;
  fwd) firewall-cmd --remove-port=$p/tcp >/dev/null ;;
  ipt) iptables -D INPUT -p tcp --dport $p -j ACCEPT ;;
esac
EOF
    fi
    echo "grep '^svc ' $st | cut -d' ' -f2 | while read -r x; do systemctl start \"\$x\"; done"
    echo "grep '^ct ' $st | cut -d' ' -f2 | while read -r x; do docker start \"\$x\" >/dev/null 2>&1; done"
    echo "rm -f $st"
    echo "exit 0"
  } > "$HOOK_DIR/$d-post.sh"

  # перезагрузка nginx с новым сертификатом: без остановки, а если не вышло — перезапуск
  printf '#!/bin/sh\ndocker exec %s nginx -s reload >/dev/null 2>&1 || docker restart %s >/dev/null 2>&1\nexit 0\n' "$ng" "$ng" > "$HOOK_DIR/$d-reload.sh"
  chmod +x "$HOOK_DIR/$d"-*.sh
}

upgrade_renew_hooks() { # хуки старых версий (останавливали nginx всегда, без iptables) → v2, с теми же настройками
  local f d p cts svcs ng
  [[ -d "$HOOK_DIR" ]] || return 0
  for f in "$HOOK_DIR"/*-pre.sh; do
    [[ -f "$f" ]] || continue
    grep -q 'rp-hooks-v2' "$f" && continue
    d=$(basename "$f" -pre.sh); ng=$(nginx_ct)
    p=$(grep -oE 'ufw allow [0-9]+' "$f" | grep -oE '[0-9]+$' | head -1)
    mapfile -t cts  < <(grep -oE '^docker stop [^ >]+' "$f" | awk '{print $3}' | grep -vxF "$ng")
    mapfile -t svcs < <(grep -oE '^systemctl stop [^ >]+' "$f" | awk '{print $3}')
    STOPPED_CT=("${cts[@]}"); STOPPED_SVC=("${svcs[@]}")
    write_renew_hooks "$d" "$p"
    STOPPED_CT=(); STOPPED_SVC=()
  done
}

ensure_acme_cron() { # $1 = путь к acme.sh
  crontab -l 2>/dev/null | grep -q 'acme.sh.*--cron' || "$1" --install-cronjob >/dev/null 2>&1
}

acme_bin() {
  local a="${ACME:-$HOME/.acme.sh/acme.sh}"
  command -v acme.sh >/dev/null && a="$(command -v acme.sh)"
  [[ -x "$a" ]] && echo "$a"
}

cert_file_for() { # путь к fullchain сертификата домена (по конфигу nginx, иначе стандартный)
  local cp; cp=$(cert_paths_for "$1" 2>/dev/null)
  [[ -n "$cp" ]] && echo "${cp%%$'\t'*}" || echo "$RW_DIR/nginx/fullchain.pem"
}

cert_domain() { # CN из текущего сертификата панели
  local f; f=$(cert_file_for "$(detect_old)")
  [[ -f "$f" ]] && openssl x509 -noout -subject -in "$f" 2>/dev/null | sed -E 's/.*CN ?= ?//; s/[,/].*//'
}

cert_status() {
  local f days end cn a
  section "СЕРТИФИКАТЫ"
  local found=0
  local certs=() c
  while IFS=$'\t' read -r c _ _; do [[ -n "$c" ]] && c=$(host_path "$c") && certs+=("$c"); done < <(nginx_blocks)
  certs+=("$RW_DIR"/nginx/*.pem "$RW_DIR"/nginx/*.crt)
  local seen=" "
  for f in "${certs[@]}"; do
    [[ -f "$f" && "$seen" != *" $f "* ]] || continue; seen+="$f "
    openssl x509 -noout -in "$f" >/dev/null 2>&1 || continue
    found=1
    cn=$(openssl x509 -noout -subject -in "$f" | sed -E 's/.*CN ?= ?//; s/[,/].*//')
    end=$(openssl x509 -noout -enddate -in "$f" | cut -d= -f2)
    days=$(( ( $(date -d "$end" +%s) - $(date +%s) ) / 86400 ))
    if   (( days < 0 ));  then red   "  ✗ $cn — ИСТЁК $((-days)) дн. назад ($(basename "$f"))"
    elif (( days < 15 )); then yel   "  ⚠ $cn — осталось $days дн. ($(basename "$f"))"
    else                       green "  ✓ $cn — осталось $days дн. ($(basename "$f"))"; fi
  done
  (( found )) || echo "  Сертификатов Nginx не найдено (Caddy/Traefik обновляют их сами)."

  section "АВТООБНОВЛЕНИЕ"
  a=$(acme_bin)
  if [[ -z "$a" ]]; then red "  acme.sh не установлен"
  else
    crontab -l 2>/dev/null | grep -q 'acme.sh.*--cron' && green "  ✓ cron acme.sh есть" || red "  ✗ cron acme.sh не найден"
    local hk; hk=$(ls "$HOOK_DIR"/*-pre.sh 2>/dev/null | xargs -r -n1 basename | sed 's/-pre\.sh$//' | tr '\n' ' ')
    [[ -n "$hk" ]] && green "  ✓ хуки продления настроены: $hk" \
      || yel "  ⚠ хуков нет — при standalone-выпуске продление упрётся в занятый порт (исправит пункт 2)"
    "$a" --list 2>/dev/null | sed 's/^/  /'
  fi
}

renew_now() {
  local d ng m in
  d=$(cert_domain); [[ -z "$d" ]] && d=$(detect_old)
  local sd; sd=$(sub_current); sd="${sd%%/*}"
  [[ -n "$sd" && "$sd" != "$d" ]] && info "Домен подписки: $sd"
  ask "Домен [$d]"; read -r in; d=$(clean_domain "${in:-$d}")
  valid_domain "$d" || { err "некорректный домен"; return 1; }
  section "СПОСОБ"; item 1 "Авто"; item 2 "Порт 80" "$(method_hint http)"; item 3 "Порт 443" "$(method_hint alpn)"; item 4 "DNS Cloudflare" "порты не нужны"; item 5 "DNS вручную" "TXT у регистратора"
  ask "Выбор [1]"; read -r m
  case "$m" in 2) CERT_METHOD=http ;; 3) CERT_METHOD=alpn ;; 4) CERT_METHOD=dns ;; 5) CERT_METHOD=manual ;; *) CERT_METHOD="" ;; esac
  ng=$(nginx_ct)
  docker stop "$ng" >/dev/null 2>&1 && echo "Остановил $ng на время выпуска"
  issue_cert "$d"
  docker start "$ng" >/dev/null 2>&1 && echo "Запустил $ng"
  CERT_METHOD=""
}

test_renew() {
  local a d in; a=$(acme_bin); d=$(cert_domain); [[ -z "$d" ]] && d=$(detect_old)
  ask "Домен [$d]"; read -r in; d=$(clean_domain "${in:-$d}")
  [[ -n "$a" && -n "$d" ]] || { red "Нет acme.sh или сертификата."; return 1; }
  echo "Пробное продление на тестовом сервере Let's Encrypt (боевой сертификат не трогается)..."
  local tmp; tmp=$(mktemp -d)
  local conf wr mode=(--standalone)
  conf=$(ls "$HOME/.acme.sh/${d}_ecc/${d}.conf" "$HOME/.acme.sh/${d}/${d}.conf" 2>/dev/null | head -1)
  wr=$(grep -oP "^Le_Webroot='\K[^']*" "$conf" 2>/dev/null)
  case "$wr" in
    dns_*) mode=(--dns "$wr") ;;
    alpn)  mode=(--alpn) ;;
  esac
  echo "Способ: ${mode[*]}"
  [[ "${mode[0]}" != --dns ]] && sh "$HOOK_DIR/$d-pre.sh" 2>/dev/null
  "$a" --issue "${mode[@]}" -d "$d" --server letsencrypt_test \
       --cert-home "$tmp" --force >/dev/null 2>&1 \
    && green "✓ Продление пройдёт успешно" || red "✗ Продление не проходит — проверь порт/DNS"
  [[ "${mode[0]}" != --dns ]] && sh "$HOOK_DIR/$d-post.sh" 2>/dev/null
  rm -rf "$tmp"
}

cert_menu() {
  while true; do
    screen "Сертификаты"; echo
    cert_status
    echo
    item 1 "Обновить статус"
    item 2 "Обновить / перевыпустить сейчас" "и настроить автообновление"
    item 3 "Проверить, что автопродление сработает" "тест"
    hr; item 0 "Назад"
    ask; read -r c
    case "$c" in
      2) run_action "Сертификат: выпуск" renew_now; pause ;;
      3) run_action "Сертификат: тест продления" test_renew; pause ;;
      0|q) return ;;
    esac
  done
}

# ---------- порты и firewall ----------
port_busy()  { ss -ltnH "sport = :$1" 2>/dev/null | grep -q .; }
port_pid()   { ss -ltnpH "sport = :$1" 2>/dev/null | grep -oP 'pid=\K[0-9]+' | head -1; }
port_owner() {
  local ct pid
  ct=$(docker ps --filter "publish=$1" --format '{{.Names}}' 2>/dev/null | head -1)
  [[ -n "$ct" ]] && { echo "контейнер $ct"; return; }
  pid=$(port_pid "$1")
  [[ -n "$pid" ]] && echo "$(ps -o comm= -p "$pid") (pid $pid)" || echo "неизвестно"
}

free_port() { # временно освобождает порт
  local p="$1" ct pid unit ans
  ct=$(docker ps --filter "publish=$p" --format '{{.Names}}' 2>/dev/null | head -1)
  if [[ -z "$ct" ]]; then
    pid=$(port_pid "$p")
    # контейнер с network_mode: host
    [[ -n "$pid" ]] && ct=$(docker ps -q 2>/dev/null | xargs -r docker inspect --format '{{.State.Pid}} {{.Name}}' 2>/dev/null |
      while read -r cpid name; do pstree -p "$cpid" 2>/dev/null | grep -q "($pid)" && { echo "${name#/}"; break; }; done)
  fi

  if [[ -n "$ct" ]]; then
    info "Порт $p занят контейнером $ct — останавливаю на время выпуска, потом запущу обратно"
    docker stop "$ct" >/dev/null && STOPPED_CT+=("$ct")
  elif [[ -n "$pid" ]]; then
    unit=$(ps -o unit= -p "$pid" 2>/dev/null | tr -d ' ')
    if [[ "$unit" == *.service ]]; then
      info "Порт $p занят сервисом $unit — останавливаю на время выпуска, потом запущу обратно"
      systemctl stop "$unit" && STOPPED_SVC+=("$unit")
    else
      fail "Порт $p занят: $(ps -o comm= -p "$pid") (pid $pid)"
      cause "это не контейнер и не сервис — остановить его сам я не могу"
      if [[ $p == 80 ]]; then todo "выбери порт 443 или DNS Cloudflare — порт 80 для них не нужен"
      else todo "выбери порт 80 или DNS Cloudflare — порт 443 для них не нужен"; fi
      todo "или останови программу сам: kill $pid"
      return 1
    fi
  fi
  sleep 1
  port_busy "$p" && { red "Порт $p всё ещё занят."; return 1; }
  green "✓ Порт $p свободен"
}

fw_open() { # открывает порт в ufw/firewalld, если закрыт
  local p="$1"
  if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q '^Status: active'; then
    if ! grep -qE "^($p|$p/tcp)[[:space:]]+ALLOW" < <(ufw status); then
      ufw allow "$p/tcp" >/dev/null && FW_OPENED+=("ufw:$p") && yel "Временно открыл $p/tcp в ufw"
    fi
  elif command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then
    if ! firewall-cmd --query-port="$p/tcp" >/dev/null 2>&1; then
      firewall-cmd --add-port="$p/tcp" >/dev/null && FW_OPENED+=("fwd:$p") && yel "Временно открыл $p/tcp в firewalld"
    fi
  elif command -v iptables >/dev/null && grep -qE '^-P INPUT (DROP|REJECT)' < <(iptables -S INPUT 2>/dev/null); then
    iptables -I INPUT -p tcp --dport "$p" -j ACCEPT && FW_OPENED+=("ipt:$p") && yel "Временно открыл $p/tcp в iptables"
  fi
}

restore_after_cert() {
  local x
  for x in "${FW_OPENED[@]:-}"; do
    case "$x" in
      ufw:*) ufw delete allow "${x#ufw:}/tcp" >/dev/null ;;
      fwd:*) firewall-cmd --remove-port="${x#fwd:}/tcp" >/dev/null ;;
      ipt:*) iptables -D INPUT -p tcp --dport "${x#ipt:}" -j ACCEPT ;;
    esac
  done
  for x in "${STOPPED_CT[@]:-}";  do [[ -n "$x" ]] && docker start "$x" >/dev/null && echo "Запустил обратно контейнер $x"; done
  for x in "${STOPPED_SVC[@]:-}"; do [[ -n "$x" ]] && systemctl start "$x" && echo "Запустил обратно сервис $x"; done
  FW_OPENED=(); STOPPED_CT=(); STOPPED_SVC=()
}

dns_confirm() { # подтверждение нужно, только если новый домен не указывает на этот сервер
  [[ -n "${DNS_WARN:-}" ]] || return 0
  echo; yel "  Если домен за прокси Cloudflare — всё в порядке, применяй."
  yel "  Если нет — панель по новому адресу не откроется, пока не поправишь DNS (откатить: Домены → Откатить смену домена)."
  local ans; ask "Всё равно применить? [y/N]"; read -r ans; [[ "$ans" =~ ^[Yy]$ ]]
}

# ---------- действия ----------
show_current() {
  section "НАСТРОЙКИ  $RW_DIR/.env"
  for k in FRONT_END_DOMAIN PANEL_DOMAIN SUB_PUBLIC_DOMAIN; do
    printf '  %-18s %s\n' "$k" "$(env_get "$k")"
  done
  section "КОНТЕЙНЕРЫ"
  docker ps --format '  {{.Names}}\t{{.Status}}' | grep -iE 'remna|nginx|caddy|traefik|angie' || echo "  (не найдены)"
}

backup_files() { # $1 суффикс, остальное — файлы; в пакетном режиме всё в один BK_DIR
  local sfx="$1" f rel; shift
  [[ -n "${BK_DIR:-}" ]] || BK_DIR="$RW_DIR/backup-domain-$(date +%Y%m%d-%H%M%S)$sfx"
  mkdir -p "$BK_DIR"
  for f in "$@" "$RW_DIR/.env"; do
    rel="${f#"$RW_DIR"/}"; [[ -e "$BK_DIR/$rel" ]] && continue
    mkdir -p "$BK_DIR/$(dirname "$rel")"; cp -a "$f" "$BK_DIR/$rel"
  done
}

change_domain() { # $1 new, $2 old (может быть пустым), $3 dry
  local new old dry="$3" files f bk rel sub ans
  new=$(clean_domain "$1"); old="${2:-$(detect_old)}"
  valid_domain "$new" || { err "некорректный домен: $new"; return 1; }
  [[ -n "$old" ]] || { fail "Не нашёл текущий домен панели"; cause "FRONT_END_DOMAIN и PANEL_DOMAIN в .env панели пустые (или там *)"
                       todo "укажи старый домен сам: rw --old старый.домен $new"; return 1; }
  [[ "$old" != "$new" ]] || { err "старый и новый домены совпадают"; return 1; }

  echo "Старый домен: $old"; echo "Новый домен:  $new"
  [[ -z "${DOM_BATCH:-}" ]] && (( ! ${dry:-0} )) && DNS_WARN=""
  check_dns "$new"

  mapfile -t files < <(find_files "$old")
  if [[ ${#files[@]} -eq 0 ]]; then yel "Старый домен в конфигах не найден."
  else echo "Файлы:"; printf '  %s\n' "${files[@]}"; fi

  if (( dry )); then
    echo; yel "Предпросмотр — изменятся строки:"
    for f in "${files[@]}"; do grep -nF -- "$old" "$f" | sed "s|^|  $f:|"; done
    return 0
  fi

  if [[ -z "${DOM_BATCH:-}" ]]; then
    dns_confirm || { echo "  Отменено."; return $RP_CANCEL; }
    BK_DIR=""
  fi
  backup_files "" "${files[@]}"
  [[ -z "${DOM_BATCH:-}" ]] && green "✔ Бэкап: $BK_DIR"

  for f in "${files[@]}"; do
    OLD="$old" NEW="$new" perl -pi -e 's/(?<![A-Za-z0-9.-])\Q$ENV{OLD}\E(?![A-Za-z0-9-])/$ENV{NEW}/g' "$f"
  done
  env_set FRONT_END_DOMAIN "$new"
  env_set PANEL_DOMAIN "$new"
  sub=$(env_get SUB_PUBLIC_DOMAIN)
  [[ -z "$sub" ]] && env_set SUB_PUBLIC_DOMAIN "$new/api/sub"
  green "✔ Домен панели: $old → $new"
  [[ -n "${DOM_BATCH:-}" ]] && return 0

  echo "Останавливаю контейнеры..."; stack_down
  (( SKIP_CERT )) || issue_cert "$new"
  echo "Запускаю контейнеры..."; stack_up

  echo; green "Готово: https://$new"
  sub=$(env_get SUB_PUBLIC_DOMAIN); sub="${sub#http*://}"
  if [[ "${sub%%/*}" == "$new" ]]; then
    yel "Подписка отдаётся с домена панели — старые ссылки на $old перестанут работать, при необходимости оставь редирект."
  else
    info "Подписка на отдельном домене (${sub%%/*}) — ссылки клиентов не изменились."
  fi
}

# ---------- домен подписки ----------
proxy_confs() { # конфиги reverse proxy
  find "$RW_DIR" -maxdepth 3 \( -path '*/backup-*' -prune \) -o -type f \
    \( -name '*.conf' -o -name 'Caddyfile' -o -name '*.yml' -o -name '*.yaml' -o -name '*.toml' \) -print 2>/dev/null \
    | grep -vE '/docker-compose\.ya?ml$|/compose\.ya?ml$'
}

nginx_blocks() { # печатает: ssl_certificate<TAB>ssl_certificate_key<TAB>server_names — для каждого server {}
  local f
  find "$RW_DIR" -maxdepth 3 \( -path '*/backup-*' -prune \) -o -type f -name '*.conf' -print 2>/dev/null | while read -r f; do
    perl -0777 -ne '
      while (/server\s*(\{(?:[^{}]++|(?1))*\})/g) {
        my $b = $1; my ($c) = $b =~ /(?:^|[;{])\s*ssl_certificate\s+([^;\s]+)\s*;/m; my ($k) = $b =~ /(?:^|[;{])\s*ssl_certificate_key\s+([^;\s]+)\s*;/m;
        my @n; while ($b =~ /(?:^|[;{])\s*server_name\s+([^;]+);/mg) { push @n, split(/\s+/, $1) }
        @n = grep { $_ ne "_" && $_ ne "" } @n; s/["\x27]//g for grep defined, $c, $k;
        print join("\t", $c // "", $k // "", join(" ", @n)), "\n" if @n;
      }' "$f"
  done
}

host_path() { # путь внутри контейнера nginx -> путь на хосте (по volumes в compose)
  local p="$1" c line hp
  while read -r c; do
    line=$(grep -E "^[[:space:]]*-[[:space:]]*[\"']?[^:\"' ]+:$p(:ro|:rw)?[\"']?[[:space:]]*$" "$c" | head -1)
    [[ -n "$line" ]] || continue
    hp=$(echo "$line" | sed -E "s/^[[:space:]]*-[[:space:]]*[\"']?//; s/:.*//")
    [[ "$hp" != /* ]] && hp="$(dirname "$c")/${hp#./}"
    echo "$hp"; return 0
  done < <(find_composes)
  [[ -f "$p" ]] && { echo "$p"; return 0; }
  [[ -f "$RW_DIR/nginx/$(basename "$p")" ]] && { echo "$RW_DIR/nginx/$(basename "$p")"; return 0; }
  return 1
}

sub_current() { env_get SUB_PUBLIC_DOMAIN; }

names_sharing_cert() { # все server_name, у которых тот же сертификат, что у домена $1
  local c; c=$(nginx_blocks | awk -F'\t' -v d="$1" '{n=" "$3" "; if (index(n," "d" ")) {print $1; exit}}')
  [[ -n "$c" ]] && nginx_blocks | awk -F'\t' -v c="$c" '$1==c {print $3}' | tr ' ' '\n' | grep -v '^\*' | awk 'NF && !s[$0]++' | tr '\n' ' '
}

nginx_has_ssl() { nginx_blocks | awk -F'\t' '$1!=""{f=1} END{exit !f}'; }

cert_paths_for() { # $1 домен -> "host_fullchain<TAB>host_key" из конфига nginx
  local line c k hc hk
  line=$(nginx_blocks | awk -F'\t' -v d="$1" '{n=" "$3" "; if (index(n," "d" ")) {print; exit}}')
  c=$(echo "$line" | cut -f1); k=$(echo "$line" | cut -f2)
  [[ -n "$c" && -n "$k" ]] && hc=$(host_path "$c") && hk=$(host_path "$k") && printf '%s\t%s\n' "$hc" "$hk"
}

change_sub_domain() { # $1 new, $2 dry
  local cur old_host path panel new dry="${2:-0}" files=() proxy=() f ans keep=0 bk rel
  cur=$(sub_current); cur="${cur#http://}"; cur="${cur#https://}"; old_host="${cur%%/*}"; path=""
  [[ "$cur" == */* ]] && path="/${cur#*/}"
  panel=$(detect_old)
  [[ -n "$old_host" ]] || { err "SUB_PUBLIC_DOMAIN не задан в .env"; return 1; }

  if [[ "$old_host" == "$panel" ]]; then
    yel "⚠ Подписка сейчас отдаётся самой панелью: $cur"
    echo "  Отдельного домена подписки нет — он меняется вместе с доменом панели."
    echo "  Чтобы вынести подписку на свой домен, нужна страница подписки (remnawave/subscription-page)."
    return 0
  fi

  new=$(clean_domain "$1")
  valid_domain "$new" || { err "некорректный домен: $new"; return 1; }
  [[ "$new" != "$old_host" ]] || { err "домен не изменился"; return 1; }
  [[ "$new" != "$panel" ]] || { err "это домен панели — для подписки на домене панели укажи $panel/api/sub через смену в .env"; return 1; }

  info "Текущая подписка: ${CB}https://$cur${C0}"
  info "Новая подписка:   ${CB}https://$new$path${C0}"
  [[ -z "${DOM_BATCH:-}" ]] && (( ! ${dry:-0} )) && DNS_WARN=""
  check_dns "$new"

  mapfile -t files < <(find_files "$old_host")
  for f in "${files[@]}"; do [[ "$f" != *.env ]] && proxy+=("$f"); done

  section "ФАЙЛЫ"
  printf '   %s\n' "${files[@]:-$RW_DIR/.env}"
  if (( ${#proxy[@]} == 0 )); then
    yel "⚠ Домен подписки не найден в конфигах прокси на этом сервере —"
    yel "  похоже, страница подписки стоит на другом сервере. Здесь поменяется только .env панели,"
    yel "  а домен и сертификат на сервере подписки нужно сменить там (этим же скриптом: Домены → Сменить домены)."
  fi

  if (( dry )); then
    section "ИЗМЕНЯТСЯ СТРОКИ"
    for f in "${files[@]}"; do grep -nF -- "$old_host" "$f" | sed "s|^|   $f:|"; done
    return 0
  fi

  if [[ -n "${DOM_BATCH:-}" ]]; then
    keep="${SUB_KEEP:-0}"
  else
    if (( ${#proxy[@]} )); then
      echo
      keep=1; info "Старый домен $old_host останется рабочим — ссылки в приложениях клиентов не сломаются."
      echo "    Убрать его потом: Домены → Удалить старые домены."
    fi
    dns_confirm || { echo "  Отменено."; return $RP_CANCEL; }
    BK_DIR=""
  fi
  backup_files "-sub" "${files[@]}"
  [[ -z "${DOM_BATCH:-}" ]] && green "✔ Бэкап: $BK_DIR"

  for f in "${files[@]}"; do
    OLD="$old_host" NEW="$new" perl -pi -e 's/(?<![A-Za-z0-9.-])\Q$ENV{OLD}\E(?![A-Za-z0-9-])/$ENV{NEW}/g' "$f"
  done
  env_set SUB_PUBLIC_DOMAIN "$new$path"

  if (( keep )); then
    for f in "${proxy[@]}"; do
      OLD="$old_host" NEW="$new" perl -pi -e '
        s/((?:^|[;{])\s*server_name\s+[^;]*(?<![A-Za-z0-9.-])\Q$ENV{NEW}\E(?![A-Za-z0-9-])[^;]*);/$1 $ENV{OLD};/;
        s/^(\s*(?:https?:\/\/)?\Q$ENV{NEW}\E(?::\d+)?)(\s*\{)/$1, $ENV{OLD}$2/;
        s/Host\(`\Q$ENV{NEW}\E`\)/(Host(`$ENV{NEW}`) || Host(`$ENV{OLD}`))/g;
      ' "$f"
    done
    green "✔ Старый домен $old_host оставлен как алиас"
  fi
  green "✔ Домен подписки: $old_host → $new"
  [[ -n "${DOM_BATCH:-}" ]] && return 0

  info "Останавливаю контейнеры..."; stack_down

  # сертификат для Nginx: все домены, которые используют тот же файл сертификата
  if (( ${#proxy[@]} )) && nginx_has_ssl; then
    local line c k names hc hk doms="" first
    line=$(nginx_blocks | awk -F'\t' -v d="$new" '{n=" "$3" "; if (index(n," "d" ")) {print; exit}}')
    c=$(echo "$line" | cut -f1); k=$(echo "$line" | cut -f2)
    if [[ -n "$c" && -n "$k" ]] && hc=$(host_path "$c") && hk=$(host_path "$k"); then
      doms=$(nginx_blocks | awk -F'\t' -v c="$c" '$1==c {print $3}' | tr ' ' '\n' | grep -v '^\*' | awk 'NF && !s[$0]++' | tr '\n' ' ')
      first=$(echo "$doms" | awk '{print $1}')
      [[ "$doms" == *"$new"* ]] && first="$new"
      CERT_FULL="$hc" CERT_KEY="$hk" CERT_EXTRA="$doms" issue_cert "$first"
    else
      yel "⚠ Не нашёл файлы сертификата для $new в конфиге Nginx — выпусти его в разделе «Сертификаты»."
    fi
  fi

  info "Запускаю контейнеры..."; stack_up
  echo
  green "✔ Готово. Подписка: https://$new$path/<shortUuid>"
  (( keep )) && echo "  Старые ссылки https://$old_host$path/… продолжат работать." \
             || yel "  Старые ссылки на $old_host перестанут работать — пользователям нужно обновить подписку."
}

sub_host() { local c; c=$(sub_current); c="${c#http://}"; c="${c#https://}"; echo "${c%%/*}"; }

change_domains() { # $1 = 1 — только предпросмотр
  local dry="${1:-0}" op os np ns sep=0 ans keep=0 any_proxy f
  op=$(detect_old); os=$(sub_host)
  [[ -n "$os" && "$os" != "$op" ]] && sep=1

  box_top
  box_line "${C_MUT}$(padr "Панель" 10)${C0}${CB}${op:-—}${C0}"
  if (( sep )); then box_line "${C_MUT}$(padr "Подписка" 10)${C0}${CB}${os}${C0}"
  else box_line "${C_MUT}$(padr "Подписка" 10)${C0}${C_MUT}на домене панели — сменится вместе с ним${C0}"; fi
  box_bottom
  echo "  Enter — оставить домен как есть."

  ask "Новый домен панели"; read -r np; np=$(clean_domain "$np")
  if (( sep )); then ask "Новый домен подписки"; read -r ns; ns=$(clean_domain "$ns"); fi
  [[ "$np" == "$op" ]] && np=""; [[ "$ns" == "$os" ]] && ns=""
  [[ -n "$np" || -n "$ns" ]] || { echo "  Ничего не меняем."; return 0; }
  [[ -n "$np" ]] && { valid_domain "$np" || { err "некорректный домен панели: $np"; return 1; }; }
  [[ -n "$ns" ]] && { valid_domain "$ns" || { err "некорректный домен подписки: $ns"; return 1; }; }
  if [[ -n "$ns" && ( "$ns" == "$np" || ( -z "$np" && "$ns" == "$op" ) ) ]]; then
    err "домен подписки совпадает с доменом панели"; return 1
  fi

  DNS_WARN=""
  # предпросмотр обеих частей
  [[ -n "$np" ]] && { section "ПАНЕЛЬ  $op → $np"; change_domain "$np" "$op" 1; }
  [[ -n "$ns" ]] && { section "ПОДПИСКА  $os → $ns"; change_sub_domain "$ns" 1; }
  (( dry )) && return 0

  if [[ -n "$ns" ]]; then
    for f in $(find_files "$os"); do [[ "$f" != *.env ]] && any_proxy=1; done
    if [[ -n "$any_proxy" ]]; then
      keep=1
    fi
  fi

  section "ИТОГ"
  [[ -n "$np" ]] && echo "   Панель:   $op → $np"
  [[ -n "$ns" ]] && echo "   Подписка: $os → $ns$( (( keep )) && echo "  (+ старый как алиас)")"
  (( keep )) && echo "   Старый домен подписки останется рабочим — ссылки клиентов не сломаются. Убрать: Домены → Удалить старые домены."
  dns_confirm || { echo "  Отменено."; return $RP_CANCEL; }

  BK_DIR=""; export DOM_BATCH=1 SUB_KEEP="$keep"
  [[ -n "$np" ]] && { change_domain "$np" "$op" 0 >/dev/null || { unset DOM_BATCH; return 1; }; green "✔ Панель: $op → $np"; }
  [[ -n "$ns" ]] && { change_sub_domain "$ns" 0 >/dev/null || { unset DOM_BATCH; return 1; }; green "✔ Подписка: $os → $ns"; }
  unset DOM_BATCH SUB_KEEP
  green "✔ Бэкап: $BK_DIR"

  info "Останавливаю контейнеры..."; stack_down
  if (( ! SKIP_CERT )); then
    local done_certs=" " d cf
    for d in $np $ns; do
      cf=$(cert_file_for "$d")
      [[ "$done_certs" == *" $cf "* ]] && continue      # общий сертификат уже выпущен
      issue_cert "$d"; done_certs+="$cf "
    done
  fi
  info "Запускаю контейнеры..."; stack_up

  echo
  [[ -n "$np" ]] && green "✔ Панель: https://$np"
  if [[ -n "$ns" ]]; then
    local pth; pth=$(sub_current); pth="${pth#*://}"; [[ "$pth" == */* ]] && pth="/${pth#*/}" || pth=""
    green "✔ Подписка: https://$ns$pth/<shortUuid>"
    (( keep )) && echo "  Старые ссылки на $os продолжат работать." || yel "  Старые ссылки на $os перестанут работать."
  elif (( ! sep )); then
    yel "  Подписка была на домене панели — старые ссылки на $op перестанут работать."
  else
    info "Подписка не менялась — ссылки клиентов прежние."
  fi
}

# ---------- удаление старых доменов ----------
acme_forget_others() { # $1 = путь fullchain, $2 = основной домен, который оставить
  # Старые заказы acme.sh, которые пишут сертификат в тот же файл, при продлении затёрли бы новый
  local acme conf dom path dir
  acme=$(acme_bin) || return 0
  for conf in "$HOME"/.acme.sh/*/*.conf; do
    [[ -f "$conf" && "$(basename "$conf")" != account.conf ]] || continue
    dom=$(sed -n "s/^Le_Domain='\{0,1\}\([^']*\)'\{0,1\}$/\1/p" "$conf" | head -1)
    path=$(sed -n "s/^Le_RealFullChainPath='\{0,1\}\([^']*\)'\{0,1\}$/\1/p" "$conf" | head -1)
    [[ -n "$dom" && "$path" == "$1" && "$dom" != "$2" ]] || continue
    dir=$(dirname "$conf")
    if [[ "$dir" == *_ecc ]]; then "$acme" --remove -d "$dom" --ecc >/dev/null 2>&1; else "$acme" --remove -d "$dom" >/dev/null 2>&1; fi
    rm -f "$HOOK_DIR/$dom"-*.sh
    info "Старое автопродление для $dom отключено"
  done
}

all_proxy_domains() { # все домены из конфигов прокси (nginx, Caddy, Traefik)
  {
    nginx_blocks | cut -f3 | tr ' ' '\n'
    find "$RW_DIR" -maxdepth 3 \( -path '*/backup-*' -prune \) -o -type f -name 'Caddyfile' -print 2>/dev/null \
      | xargs -r grep -hE '^[[:space:]]*[^#[:space:]][^{]*\{[[:space:]]*$' 2>/dev/null \
      | sed -E 's/\{.*//; s#https?://##g; s/:[0-9]+//g' | tr ',' '\n'
    find "$RW_DIR" -maxdepth 3 \( -path '*/backup-*' -prune \) -o -type f \( -name '*.yml' -o -name '*.yaml' -o -name '*.toml' \) -print 2>/dev/null \
      | xargs -r grep -hoE 'Host\(`[^`]+`\)' 2>/dev/null | sed -E 's/Host\(`([^`]+)`\)/\1/'
  } | tr -d ' \t' | grep -E '^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$|^[A-Za-z0-9.-]+\.xn--' | grep -v '^\*' | sort -u
}

remove_domain_from_files() { # $1 = домен; правит конфиги прокси, возвращает 0 если что-то изменилось
  local d="$1" f changed=1 before
  while read -r f; do
    [[ -f "$f" ]] || continue
    grep -qF -- "$d" "$f" || continue
    before=$(md5sum < "$f")
    DOM="$d" perl -0777 -pi -e '
      my $d = $ENV{DOM};
      # nginx: блок server, где это единственное имя, — удалить целиком
      s{[ \t]*server\s*(\{(?:[^{}]++|(?1))*\})[ \t]*\n?}{
        my $all = $&; my $b = $1; my @n;
        while ($b =~ /(?:^|[;\x7b])\s*server_name\s+([^;]+);/mg) { push @n, split /\s+/, $1 }
        @n = grep { length } @n;
        (@n == 1 && $n[0] eq $d) ? "" : $all
      }ge;
      # nginx: убрать имя из списка server_name
      s~((?:^|[;\x7b])\s*server_name\b[^;]*?)\s+\Q$d\E(?=[\s;])~$1~g;
      # Caddy: «a, b {» → убрать имя из адресов сайта
      s~^([ \t]*(?:https?://)?\S[^\n{]*?),\s*(?:https?://)?\Q$d\E(?::\d+)?(\s*[,{])~$1$2~mg;
      s~^([ \t]*)(?:https?://)?\Q$d\E(?::\d+)?\s*,\s*~$1~mg;
      # Caddy: сайт только с этим доменом — удалить блок целиком
      s~^[ \t]*(?:https?://)?\Q$d\E(?::\d+)?\s*(\{(?:[^{}]++|(?1))*\})[ \t]*\n?~~mg;
      # Traefik: убрать Host(`домен`) из правил
      s~\s*\|\|\s*Host\(`\Q$d\E`\)~~g;
      s~Host\(`\Q$d\E`\)\s*\|\|\s*~~g;
      s~\((Host\(`[^`]+`\))\)~$1~g;
    ' "$f"
    [[ "$(md5sum < "$f")" != "$before" ]] && changed=0
  done < <(proxy_confs)
  return $changed
}

remove_domains() {
  local panel sub all=() cand=() i c sel=() d ans f certs=() cf names first left
  panel=$(detect_old); sub=$(sub_host)
  mapfile -t all < <(all_proxy_domains)
  local ssd; ssd=$(ss_panel_dom)
  for d in "${all[@]}"; do [[ "$d" == "$panel" || "$d" == "$sub" || "$d" == "$ssd" ]] || cand+=("$d"); done

  box_top
  box_line "${C_MUT}$(padr "Панель" 10)${C0}${CB}${panel:-—}${C0}  ${C_MUT}(не удаляется)${C0}"
  [[ -n "$sub" && "$sub" != "$panel" ]] && box_line "${C_MUT}$(padr "Подписка" 10)${C0}${CB}${sub}${C0}  ${C_MUT}(не удаляется)${C0}"
  box_bottom

  if (( ${#cand[@]} == 0 )); then
    echo; green "Лишних доменов нет — в конфигах только домены панели и подписки."
    return 0
  fi
  section "СТАРЫЕ ДОМЕНЫ И АЛИАСЫ"
  for i in "${!cand[@]}"; do item $((i+1)) "${cand[$i]}"; done
  item a "Все сразу"
  hr; item 0 "Отмена"
  ask "Что удалить (номера через пробел)"; read -r c
  [[ -z "$c" || "$c" == 0 ]] && return 0
  if [[ "$c" == a || "$c" == а ]]; then sel=("${cand[@]}")
  else for i in $c; do [[ "$i" =~ ^[0-9]+$ ]] && (( i >= 1 && i <= ${#cand[@]} )) && sel+=("${cand[$((i-1))]}"); done; fi
  (( ${#sel[@]} )) || { err "ничего не выбрано"; return 1; }

  section "БУДЕТ УДАЛЕНО"
  printf '   ✖ %s\n' "${sel[@]}"
  yel "Ссылки подписки и адреса на этих доменах перестанут открываться."
  ask "Удалить? [y/N]"; read -r ans; [[ "$ans" =~ ^[Yy]$ ]] || { echo "  Отменено."; return $RP_CANCEL; }

  # какие сертификаты затронуты (запомнить до правки)
  for d in "${sel[@]}"; do cf=$(cert_paths_for "$d" 2>/dev/null); [[ -n "$cf" ]] && certs+=("$cf"); done

  BK_DIR=""; local files=(); mapfile -t files < <(proxy_confs); backup_files "-remove" "${files[@]}"
  for d in "${sel[@]}"; do
    if remove_domain_from_files "$d"; then green "✔ $d удалён из конфигов"; else yel "⚠ $d не найден в конфигах"; fi
  done
  green "✔ Бэкап: $BK_DIR"

  info "Останавливаю контейнеры..."; stack_down
  # перевыпустить сертификаты, в которых были удалённые домены, — уже без них
  local done_c=" "
  for cf in "${certs[@]}"; do
    f="${cf%%$'\t'*}"; [[ "$done_c" == *" $f "* ]] && continue; done_c+="$f "
    names=$(nginx_blocks | while IFS=$'\t' read -r c k n; do [[ -n "$c" ]] && [[ "$(host_path "$c")" == "$f" ]] && echo "$n"; done \
            | tr ' ' '\n' | grep -v '^\*' | awk 'NF && !s[$0]++' | tr '\n' ' ')
    first=""; for d in $names; do [[ "$d" == "$panel" || "$d" == "$sub" ]] && { first="$d"; break; }; done
    first="${first:-${names%% *}}"
    if [[ -n "$first" ]]; then
      CERT_FULL="$f" CERT_KEY="${cf#*$'\t'}" CERT_EXTRA="$names" issue_cert "$first"
    else
      info "Сертификат $(basename "$f") больше не используется"
    fi
  done
  # отключить продление удалённых доменов
  local acme; acme=$(acme_bin)
  for d in "${sel[@]}"; do
    [[ -n "$acme" ]] && { "$acme" --remove -d "$d" --ecc >/dev/null 2>&1; "$acme" --remove -d "$d" >/dev/null 2>&1; }
    rm -f "$HOOK_DIR/$d"-*.sh
  done
  info "Запускаю контейнеры..."; stack_up

  echo; green "✔ Готово. Удалено доменов: ${#sel[@]}"
  echo "  A-записи этих доменов у регистратора теперь можно удалить (или не продлевать домен)."
  jlog INFO "Удалены домены: ${sel[*]}"
}

rollback() {
  local bks i n
  mapfile -t bks < <(ls -1dt "$RW_DIR"/backup-domain-* 2>/dev/null)
  [[ ${#bks[@]} -gt 0 ]] || { yel "Бэкапов нет."; return 0; }
  section "БЭКАПЫ"
  for i in "${!bks[@]}"; do item $((i+1)) "$(basename "${bks[$i]}")" "$(date -r "${bks[$i]}" '+%d.%m %H:%M')"; done
  hr; item 0 "Отмена"
  ask "Номер"; read -r n
  [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 1 && n <= ${#bks[@]} )) || { echo "Отменено."; return $RP_CANCEL; }
  cp -a "${bks[$((n-1))]}/." "$RW_DIR/"
  green "✓ Файлы восстановлены из $(basename "${bks[$((n-1))]}")"
  echo "Пересоздаю контейнеры..."; stack_down; stack_up
  green "Готово. Сертификат для старого домена, если он в Nginx, перевыпусти: Панель → Сертификаты."
}

restart_all() { echo "Пересоздаю контейнеры..."; stack_down; stack_up; green "✓ Готово"; }

rw_versions() {
  docker ps --format '{{.Names}}\t{{.Image}}' | grep -iE 'remna' | while IFS=$'\t' read -r n img; do
    local v
    v=$(local_ver "$n")
    printf '  %-28s %s %s\n' "$n" "$img" "${v:+($v)}"
  done
}

# ---------- база данных ----------
DB_USER=""; DB_PASS=""; DB_HOST=""; DB_NAME=""; DB_CT=""

db_info() { # разбирает DATABASE_URL и находит контейнер БД
  local url; url=$(grep -E '^DATABASE_URL=' "$RW_DIR/.env" | head -1 | cut -d= -f2- | sed -E 's/^["'"'"']|["'"'"']$//g')
  if [[ "$url" =~ ^postgres(ql)?://([^:]+):([^@]*)@([^:/]+)(:([0-9]+))?/([^?]+) ]]; then
    DB_USER="${BASH_REMATCH[2]}"; DB_PASS="${BASH_REMATCH[3]}"
    DB_HOST="${BASH_REMATCH[4]}"; DB_NAME="${BASH_REMATCH[7]}"
  else
    DB_USER=$(env_get POSTGRES_USER); DB_USER="${DB_USER:-postgres}"
    DB_PASS=$(env_get POSTGRES_PASSWORD); DB_HOST="remnawave-db"; DB_NAME=$(env_get POSTGRES_DB); DB_NAME="${DB_NAME:-postgres}"
  fi
  DB_CT=$(docker ps --format '{{.Names}}' | grep -xF "$DB_HOST" | head -1)
  [[ -z "$DB_CT" ]] && DB_CT=$(docker ps --format '{{.Names}}' | grep -x 'remnawave-db' | head -1)
  [[ -z "$DB_CT" ]] && DB_CT=$(docker ps --format '{{.Names}}\t{{.Image}}' | awk -F'\t' '/postgres/ && /remna/ {print $1; exit}')
  [[ -n "$DB_CT" ]]
}

app_containers() { # контейнеры, которые пишут в БД
  local l; l=$(docker ps --format '{{.Names}}\t{{.Image}}' | awk -F'\t' '$2 ~ /remnawave\/backend|remnawave\/panel/ {print $1}')
  echo "${l:-remnawave}"
}

backup_db() { # $1 — необязательная метка
  db_info || { yel "⚠ Контейнер БД не найден, дамп пропущен."; return 1; }
  mkdir -p "$RW_DIR/backups"
  local f="$RW_DIR/backups/db-$(date +%Y%m%d-%H%M%S)${1:+-$1}.sql.gz"
  local e; e=$(mktemp); BK_ERR=""
  echo "Дамп базы $DB_NAME ($DB_CT)..."
  if docker exec "$DB_CT" pg_dump -U "$DB_USER" -d "$DB_NAME" --clean --if-exists 2>"$e" | gzip > "$f" \
     && [[ $(gzip -cd "$f" | head -c 100000 | wc -l) -gt 10 ]]; then
    rm -f "$e"; cp -a "$RW_DIR/.env" "${f%.sql.gz}.env"
    green "✓ Бэкап БД: $f ($(du -h "$f" | cut -f1))"
  else
    BK_ERR=$(cat "$e"); rm -f "$e" "$f"
    (( $(disk_free_mb 2>/dev/null || echo 999) < 50 )) && BK_ERR+=$'\nno space left on device'
    fail "Бэкап базы не сделан" db "${BK_ERR:-пустой дамп}"; return 1
  fi
}

restore_db() {
  local files=() i n f ans kind cts c env_bk
  if [[ -n "${RESTORE_FILE:-}" ]]; then f="$RESTORE_FILE"; else
  mapfile -t files < <(ls -1t "$RW_DIR"/backups/*.sql.gz "$RW_DIR"/backups/*.sql 2>/dev/null)
  bold "Дампы в $RW_DIR/backups (новые сверху):"
  for i in "${!files[@]}"; do
    printf '  %2d) %-45s %6s  %s\n' $((i+1)) "$(basename "${files[$i]}")" \
      "$(du -h "${files[$i]}" | cut -f1)" "$(date -r "${files[$i]}" '+%d.%m %H:%M')"
  done
  (( ${#files[@]} )) || echo "  (пусто)"
  echo "   п) указать путь к файлу вручную"
  read -rp "Выбор (0 — отмена): " n
  if [[ "$n" == "п" || "$n" == "p" ]]; then
    read -rep "Путь к дампу (.sql или .sql.gz): " f
  elif [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 1 && n <= ${#files[@]} )); then
    f="${files[$((n-1))]}"
  else echo "Отменено."; return $RP_CANCEL; fi
  fi
  [[ -f "$f" ]] || { err "файл не найден: $f"; return 1; }

  local cat=(cat); [[ "$f" == *.gz ]] && cat=(gzip -cd)
  # целостность: у .gz — полная проверка архива; начало файла читаем без pipefail (head обрывает канал, это не ошибка)
  if [[ "$f" == *.gz ]] && ! gzip -t "$f" 2>/dev/null; then
    fail "Дамп повреждён: $(basename "$f")"; cause "архив обрезан или испорчен — например, скачался не до конца"; todo "возьми другой дамп из $RW_DIR/backups"; return 1
  fi
  local top; top=$( set +o pipefail; "${cat[@]}" "$f" 2>/dev/null | head -c 4000 )
  [[ -n "$top" ]] || { fail "Дамп пустой: $(basename "$f")"; todo "возьми другой дамп из $RW_DIR/backups"; return 1; }
  if grep -q 'database cluster dump' <<< "$top"; then kind=cluster; else kind=db; fi

  db_info || { err "контейнер БД не запущен"; return 1; }
  red "ВНИМАНИЕ: текущие данные базы $DB_NAME будут заменены содержимым $(basename "$f")."
  if [[ -z "${RESTORE_YES:-}" ]]; then
    read -rp "Для подтверждения введи YES: " ans
    [[ "$ans" == "YES" ]] || { echo "Отменено."; return $RP_CANCEL; }
  fi

  echo "Страховочный бэкап текущей базы..."
  backup_db before-restore || { [[ -n "${RESTORE_YES:-}" ]] && ans=y || read -rp "Бэкап не удался. Всё равно продолжить? [y/N] " ans; [[ "$ans" =~ ^[Yy]$ ]] || return 0; }

  mapfile -t cts < <(app_containers)
  echo "Останавливаю панель: ${cts[*]}"
  for c in "${cts[@]}"; do docker stop "$c" >/dev/null 2>&1; done

  echo "Восстанавливаю ($kind)..."
  local rc=0
  if [[ "$kind" == db ]]; then
    local perr; perr=$( { "${cat[@]}" "$f" | docker exec -i "$DB_CT" psql -q -U "$DB_USER" -d "$DB_NAME" \
      -v ON_ERROR_STOP=1 --single-transaction >/dev/null; } 2>&1 ) || rc=$?
  else
    # старый формат (pg_dumpall): очищаем схему и заливаем, ошибки «уже существует» не критичны
    docker exec "$DB_CT" psql -q -U "$DB_USER" -d "$DB_NAME" \
      -c 'DROP SCHEMA IF EXISTS public CASCADE; CREATE SCHEMA public;' >/dev/null || rc=$?
    (( rc )) || "${cat[@]}" "$f" | docker exec -i "$DB_CT" psql -q -U "$DB_USER" -d "$DB_NAME" 2>&1 \
      | grep -vE 'already exists|does not exist|^$' | head -20
  fi

  env_bk="${f%.sql.gz}"; env_bk="${env_bk%.sql}.env"
  if (( rc == 0 )) && [[ -z "${RESTORE_YES:-}" ]] && [[ -f "$env_bk" ]] && ! cmp -s "$env_bk" "$RW_DIR/.env"; then
    read -rp "Рядом есть .env из того же бэкапа. Восстановить и его? (нужно, если менялись JWT-секреты) [y/N] " ans
    if [[ "$ans" =~ ^[Yy]$ ]]; then
      cp -a "$RW_DIR/.env" "$RW_DIR/.env.before-restore"; cp -a "$env_bk" "$RW_DIR/.env"
      green "✓ .env восстановлен (старый — .env.before-restore)"
      echo "Пересоздаю контейнеры..."; stack_down; stack_up; cts=()
    fi
  fi

  for c in "${cts[@]}"; do docker start "$c" >/dev/null 2>&1; done
  if (( rc )); then
    fail "База не восстановлена — ничего не изменилось (всё в одной транзакции), панель работает со старыми данными"
    if ! why db "${perr:-}" >/dev/null 2>&1; then
      if grep -qiE 'syntax error|invalid input|unexpected' <<< "${perr:-}"; then
        cause "дамп повреждён или сделан не для PostgreSQL"; todo "возьми другой дамп из $RW_DIR/backups"
      elif grep -qiE 'version|unrecognized configuration parameter' <<< "${perr:-}"; then
        cause "дамп сделан более новой версией PostgreSQL"; todo "обнови панель до той версии, с которой делался бэкап, и повтори"
      else log_tail "${perr:-}" 6; fi
    else why db "$perr"; fi
    return 1
  fi
  sleep 5
  green "✓ База восстановлена из $(basename "$f")"
  docker ps --format '  {{.Names}}\t{{.Status}}' | grep -E "$(IFS='|'; echo "${cts[*]:-remnawave}")" || true
}

# ---------- безопасность ----------
weak() { local v="$1" min="${2:-32}"; [[ -z "$v" || "$v" == change_me || "$v" == changeme || "$v" == postgres || "$v" == password || ${#v} -lt $min ]]; }
rnd()  { openssl rand -hex "${1:-32}"; }

security_check() {
  local issues=0 changed=0 ans v ports p
  section "ПРОВЕРКА"
  cp -a "$RW_DIR/.env" "$RW_DIR/.env.bak-$(date +%Y%m%d-%H%M%S)"

  # JWT_AUTH_SECRET
  if weak "$(env_get JWT_AUTH_SECRET)" 32; then
    issues=1; red "  ✗ JWT_AUTH_SECRET слабый или дефолтный"
    read -rp "    Сгенерировать новый? Все админы будут разлогинены. [Y/n] " ans
    [[ "$ans" =~ ^[Nn]$ ]] || { env_set JWT_AUTH_SECRET "$(rnd 64)"; changed=1; green "    ✓ заменён"; }
  else green "  ✓ JWT_AUTH_SECRET"; fi

  # JWT_API_TOKENS_SECRET
  if weak "$(env_get JWT_API_TOKENS_SECRET)" 32; then
    issues=1; red "  ✗ JWT_API_TOKENS_SECRET слабый или дефолтный"
    yel "    После замены ВСЕ API-токены перестанут работать: страница подписки, боты, интеграции."
    yel "    Их нужно будет создать заново в панели и прописать (REMNAWAVE_API_TOKEN и т.п.)."
    read -rp "    Сгенерировать новый? [y/N] " ans
    [[ "$ans" =~ ^[Yy]$ ]] && { env_set JWT_API_TOKENS_SECRET "$(rnd 64)"; changed=1; green "    ✓ заменён"; }
  else green "  ✓ JWT_API_TOKENS_SECRET"; fi

  # METRICS_PASS
  v=$(env_get METRICS_PASS)
  if [[ -n "$v" ]] && weak "$v" 16; then
    issues=1; red "  ✗ METRICS_PASS дефолтный"
    read -rp "    Сгенерировать новый? (обнови его в Prometheus, если используешь) [Y/n] " ans
    [[ "$ans" =~ ^[Nn]$ ]] || { env_set METRICS_PASS "$(rnd 16)"; changed=1; green "    ✓ заменён"; }
  elif [[ -n "$v" ]]; then green "  ✓ METRICS_PASS"; fi

  # WEBHOOK_SECRET_HEADER
  if [[ "$(env_get WEBHOOK_ENABLED)" == true ]] && weak "$(env_get WEBHOOK_SECRET_HEADER)" 32; then
    issues=1; red "  ✗ WEBHOOK_SECRET_HEADER слабый"
    read -rp "    Сгенерировать новый? (обнови его у получателя вебхуков) [y/N] " ans
    [[ "$ans" =~ ^[Yy]$ ]] && { env_set WEBHOOK_SECRET_HEADER "$(rnd 32)"; changed=1; green "    ✓ заменён"; }
  fi

  # Пароль Postgres
  if db_info; then
    if weak "$DB_PASS" 16; then
      issues=1; red "  ✗ Пароль Postgres дефолтный/слабый ($DB_USER)"
      read -rp "    Сменить? [Y/n] " ans
      if [[ ! "$ans" =~ ^[Nn]$ ]]; then
        local np; np=$(rnd 24)
        if docker exec "$DB_CT" psql -q -U "$DB_USER" -d "$DB_NAME" \
             -c "ALTER USER \"$DB_USER\" WITH PASSWORD '$np';" >/dev/null; then
          OLDP="$DB_PASS" NEWP="$np" USR="$DB_USER" perl -pi -e \
            's/^(DATABASE_URL=["\x27]?postgres(?:ql)?:\/\/\Q$ENV{USR}\E:)\Q$ENV{OLDP}\E@/${1}$ENV{NEWP}@/' "$RW_DIR/.env"
          grep -qE '^POSTGRES_PASSWORD=' "$RW_DIR/.env" && env_set POSTGRES_PASSWORD "$np"
          changed=1; green "    ✓ пароль изменён в БД и в .env"
        else red "    не удалось изменить пароль в БД"; fi
      fi
    else green "  ✓ Пароль Postgres"; fi
  else yel "  ? БД не запущена — пароль Postgres не проверен"; fi

  # Открытые наружу порты (кроме 80/443)
  ports=$(docker ps --format '{{.Names}}\t{{.Ports}}' | grep -iE 'remna' | tr ',' '\n' \
          | grep -oE '(0\.0\.0\.0|\[::\]|:::):[0-9]+' | grep -oE '[0-9]+$' | sort -u | grep -vxE '80|443' || true)
  if [[ -n "$ports" ]]; then
    issues=1; red "  ✗ Наружу открыты порты: $(echo $ports | tr ' ' ',') (БД/панель доступны из интернета)"
    read -rp "    Привязать их к 127.0.0.1 в docker-compose? [Y/n] " ans
    if [[ ! "$ans" =~ ^[Nn]$ ]]; then
      local c before fixed=""
      while read -r c; do
        for p in $ports; do
          before=$(md5sum < "$c")
          P="$p" perl -pi -e 's/^(\s*-\s*["\x27]?)(\Q$ENV{P}\E:\d+)/${1}127.0.0.1:$2/' "$c"
          [[ "$(md5sum < "$c")" != "$before" ]] && fixed+=" $p"
        done
      done < <(find_composes)
      for p in $ports; do [[ " $fixed " == *" $p "* ]] || yel "    ⚠ порт $p не нашёл в docker-compose — поправь вручную"; done
      [[ -n "$fixed" ]] && { changed=1; green "    ✓ привязаны к 127.0.0.1:$fixed"; }
    fi
  else green "  ✓ Наружу открыты только 80/443"; fi

  echo
  if (( changed )); then
    info "Пересоздаю контейнеры, чтобы применить изменения..."; stack_down; stack_up; green "✓ Применено"
  elif (( ! issues )); then green "Всё в порядке."; fi
  echo "Бэкап старого .env лежит рядом: .env.bak-*"
}

reset_admin() { # «забыл пароль от панели»: сброс суперадмина через официальный Rescue CLI
  local ct a dom; ct=$(app_containers | head -1)
  [[ -n "$ct" ]] || { fail "Панель не запущена"; todo "запусти: cd $RW_DIR && docker compose up -d"; return 1; }
  [[ -t 0 ]] || { fail "Нужен терминал"; cause "Rescue CLI панели работает только в интерактивном окне SSH"; return 1; }
  dom=$(detect_old)
  echo "Пароль администратора панель хранит только в виде хеша — узнать его нельзя, можно только сбросить."
  echo "Сброс удаляет учётную запись суперадмина. Пользователи, ноды, хосты и настройки остаются."
  echo
  bold "Что будет:"
  echo "  1. Откроется Rescue CLI панели — выбери в нём сброс суперадмина (Reset superadmin) и подтверди."
  echo "     Если вход по паролю был выключен (только Telegram или OAuth) — там же можно включить его снова."
  echo "  2. Закрой Rescue CLI."
  echo "  3. Сразу открой ${dom:+https://$dom}${dom:-панель} в браузере и зарегистрируй нового администратора."
  yel "  Первый, кто откроет панель после сброса, станет администратором — не откладывай шаг 3."
  echo
  ask "Сбросить суперадмина? Это нельзя отменить [y/N]"; read -r a; [[ "$a" =~ ^[Yy]$ ]] || { echo "  Отменено."; return $RP_CANCEL; }
  docker exec -it "$ct" cli
  echo
  green "Готово. Теперь открой ${dom:+https://$dom}${dom:-панель} и зарегистрируй администратора."
}

security_menu() {
  while true; do
    screen "Безопасность"
    item 1 "Проверить и исправить секреты, пароль БД, открытые порты"
    item 2 "Забыл пароль от панели" "сброс суперадмина · Rescue CLI"
    hr; item 0 "Назад"
    ask; read -r c
    case "$c" in 1) run_action "Безопасность: проверка" security_check; pause ;; 2) run_action "Сброс пароля панели" reset_admin; pause ;; 0|q) return ;; esac
  done
}

# ---------- логи ----------
ERR_RE='error|fatal|exception|panic|fail(ed)?|refused|denied|timeout|unhealthy|warn|critical|crash'

show_paged() {
  local tr=(cat); [[ "$RP_LANG" == en ]] && tr=(rp_translate)
  if command -v less >/dev/null && { : >/dev/tty; } 2>/dev/null; then "${tr[@]}" | less -R $( [[ -n "${RP_PAGER_TOP:-}" ]] || echo +G ) >/dev/tty; else "${tr[@]}"; fi
}

logs_menu() {
  local list=() i n src mode since word
  while true; do
    screen "Логи"; echo
    mapfile -t list < <(
      docker ps -a --format '{{.Names}}' | grep -iE 'remna|nginx|caddy|traefik|angie|xray|sub' | sed 's/^/ct:/'
      ls -1 /var/log/remnanode/*.log 2>/dev/null | sed 's/^/file:/'
    )
    (( ${#list[@]} )) || { yel "Контейнеры не найдены."; return; }
    section "ИСТОЧНИК"
    for i in "${!list[@]}"; do
      src="${list[$i]}"
      if [[ "$src" == ct:* ]]; then
        local st d; st=$(docker ps -a --filter "name=^${src#ct:}$" --format '{{.Status}}')
        case "$st" in *unhealthy*|*Restarting*) d=warn ;; Up*) d=ok ;; *) d=err ;; esac
        printf '   %s%3d%s  %s %-24s %s%s%s\n' "$C_ACC$CB" $((i+1)) "$C0" "$(dot $d)" "${src#ct:}" "$C_MUT" "$st" "$C0"
      else
        printf '   %s%3d%s  %s %s\n' "$C_ACC$CB" $((i+1)) "$C0" "$(dot off)" "${src#file:}"
      fi
    done
    hr; item 0 "Назад"
    ask "Источник"; read -r n
    [[ "$n" == 0 || -z "$n" ]] && return
    [[ "$n" =~ ^[0-9]+$ ]] && (( n <= ${#list[@]} )) || continue
    src="${list[$((n-1))]}"

    section "РЕЖИМ"
    item 1 "Последние 300 строк"
    item 2 "В реальном времени" "Ctrl+C — выход"
    item 3 "Ошибки за 1 час"
    item 4 "Ошибки за 24 часа"
    item 5 "Ошибки за всё время"
    item 6 "Поиск по слову"
    ask "Режим"; read -r mode
    case "$mode" in 6) ask "Слово или regex"; read -r word ;; esac
    echo

    if [[ "$src" == ct:* ]]; then
      local ct="${src#ct:}"
      case "$mode" in
        1) docker logs -t --tail 300 "$ct" 2>&1 | show_paged ;;
        2) trap ':' INT; docker logs -t -f --tail 50 "$ct" 2>&1; trap - INT ;;
        3) since=1h ;; 4) since=24h ;; 5) since="" ;;
        6) docker logs -t "$ct" 2>&1 | grep -iE --color=always -- "$word" | show_paged ;;
      esac
      if [[ "$mode" =~ ^[345]$ ]]; then
        local out; out=$(docker logs -t ${since:+--since "$since"} "$ct" 2>&1 | grep -iE --color=always -- "$ERR_RE")
        [[ -n "$out" ]] && echo "$out" | show_paged || green "Ошибок не найдено."
      fi
    else
      local fl="${src#file:}"
      case "$mode" in
        1) tail -n 300 "$fl" | show_paged ;;
        2) trap ':' INT; tail -n 50 -F "$fl"; trap - INT ;;
        3|4|5) grep -iE --color=always -- "$ERR_RE" "$fl" | tail -n 500 | show_paged ;;
        6) grep -iE --color=always -- "$word" "$fl" | tail -n 500 | show_paged ;;
      esac
    fi
    pause
  done
}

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
# ---------- установка панели ----------
# По официальной инструкции docs.rw: /opt/remnawave — docker-compose.yml и .env панели,
# /opt/remnawave/nginx — nginx (reverse proxy) с сертификатом Let's Encrypt.
# Раскладка та же, что у ручной установки, поэтому смена домена, продление и удаление доменов
# в RemnaPilot сразу работают с установленной панелью.
RW_SRC="https://raw.githubusercontent.com/remnawave/backend/refs/heads/main"

pi_nginx_conf() { # домен панели, домен подписки (пусто — подписка на домене панели)
  cat <<'EOF'
# Создано RemnaPilot по docs.rw. Домены меняй через RemnaPilot: Домены → Сменить домены.
upstream remnawave {
    server remnawave:3000;
}

map $http_upgrade $connection_upgrade {
    default upgrade;
    ""      close;
}

ssl_protocols TLSv1.2 TLSv1.3;
ssl_ecdh_curve X25519:prime256v1:secp384r1;
ssl_ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305;
ssl_prefer_server_ciphers on;
ssl_session_timeout 1d;
ssl_session_cache shared:MozSSL:10m;
ssl_session_tickets off;

EOF
  pi_server "$1" "http://remnawave"
  [[ -n "$2" ]] && pi_server "$2" "http://remnawave/api/sub/"
  cat <<'EOF'
server {
    listen 443 ssl default_server;
    listen [::]:443 ssl default_server;
    server_name _;
    ssl_reject_handshake on;
}
EOF
}

pi_server() { # домен, куда проксировать
  cat <<EOF
server {
    server_name $1;
    listen 443 ssl;
    listen [::]:443 ssl;
    http2 on;

    ssl_certificate "/etc/nginx/ssl/fullchain.pem";
    ssl_certificate_key "/etc/nginx/ssl/privkey.key";

    location / {
        proxy_http_version 1.1;
        proxy_pass $2;
        proxy_set_header Host \$host;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$connection_upgrade;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header X-Forwarded-Host \$host;
        proxy_set_header X-Forwarded-Port \$server_port;
        proxy_send_timeout 60s;
        proxy_read_timeout 60s;
    }
}

EOF
}

pi_nginx_compose() {
  cat <<'EOF'
services:
  remnawave-nginx:
    image: nginx:1.30
    container_name: remnawave-nginx
    hostname: remnawave-nginx
    volumes:
      - ./nginx.conf:/etc/nginx/conf.d/default.conf:ro
      - ./fullchain.pem:/etc/nginx/ssl/fullchain.pem:ro
      - ./privkey.key:/etc/nginx/ssl/privkey.key:ro
    restart: always
    ports:
      - '0.0.0.0:443:443'
    networks:
      - remnawave-network

networks:
  remnawave-network:
    name: remnawave-network
    driver: bridge
    external: true
EOF
}

pi_caddyfile() { # домен панели, домен подписки (пусто — подписка на домене панели)
  echo "# Создано RemnaPilot по docs.rw. Сертификаты Caddy выпускает и продлевает сам."
  echo "# Домены меняй через RemnaPilot: Домены → Сменить домены."
  printf 'https://%s {\n    encode gzip zstd\n    reverse_proxy * http://remnawave:3000\n}\n\n' "$1"
  [[ -n "$2" ]] && printf 'https://%s {\n    encode gzip zstd\n    rewrite * /api/sub{uri}\n    reverse_proxy * http://remnawave:3000\n}\n\n' "$2"
  printf ':443 {\n    tls internal\n    respond 204\n}\n'
}

pi_caddy_compose() {
  cat <<'EOF'
services:
  caddy:
    image: caddy:2.9
    container_name: caddy
    hostname: caddy
    restart: always
    ports:
      - '0.0.0.0:443:443'
      - '0.0.0.0:80:80'
    networks:
      - remnawave-network
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile
      - caddy-ssl-data:/data

networks:
  remnawave-network:
    name: remnawave-network
    driver: bridge
    external: true

volumes:
  caddy-ssl-data:
    driver: local
    external: false
    name: caddy-ssl-data
EOF
}

fw_allow_perm() { # порт — открыть насовсем, если firewall включён (fw_open открывает только на время)
  if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q '^Status: active'; then ufw allow "$1/tcp" >/dev/null && info "Открыл $1/tcp в ufw"
  elif command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then
    firewall-cmd --permanent --add-port="$1/tcp" >/dev/null && firewall-cmd --reload >/dev/null && info "Открыл $1/tcp в firewalld"; fi
  return 0
}

pi_ask_domain() { # подсказка, переменная; пустой ввод допустим, если $3=1
  local -n _d="$2"; local v
  while true; do
    ask "$1"; read -r v; v=$(clean_domain "$v")
    [[ -z "$v" && "${3:-0}" == 1 ]] && { _d=""; return 0; }
    [[ -z "$v" ]] && return 1
    valid_domain "$v" && { _d="$v"; return 0; }
    red "  «$v» — не похоже на домен (пример: panel.example.com)"
  done
}

pi_web_up() { # nginx|caddy, домен панели, домен подписки (пусто — на домене панели), каталог панели — веб-сервер с сертификатом
  local web="$1" panel="$2" sub="$3" dir="$4" out k; PI_LE=1
  mkdir -p "$dir/$web"
  if [[ "$web" == caddy ]]; then
    step "Запускаю Caddy"
    pi_caddyfile "$panel" "$sub" > "$dir/caddy/Caddyfile"
    pi_caddy_compose > "$dir/caddy/docker-compose.yml"
    fw_allow_perm 80; fw_allow_perm 443                       # Caddy продлевает сертификат сам, через 80/443
    out=$(cd "$dir/caddy" && docker compose up -d 2>&1) || { fail "Caddy не запустился" docker "$out"; return 1; }
    wait_healthy caddy 30 || { fail "Caddy не запустился" container "$(docker logs --tail 30 caddy 2>&1)"; return 1; }

    step "Жду, пока Caddy выпустит сертификат"
    for k in $(seq 1 30); do
      curl -s -o /dev/null --max-time 5 --resolve "$panel:443:127.0.0.1" "https://$panel/" && break
      sleep 2
    done
    if curl -s -o /dev/null --max-time 5 --resolve "$panel:443:127.0.0.1" "https://$panel/"; then green "✔ Сертификат выпущен"
    else
      PI_LE=0
      yel "⚠ Caddy пока не выпустил сертификат — обычно домен не указывает на сервер или закрыт порт 80/443."
      todo "проверь A-запись домена и порты у хостера" "логи Caddy: docker logs --tail 30 caddy" "Caddy будет пробовать сам — перезапускать ничего не нужно"
    fi
  else
    step "Запускаю nginx (пока с временным сертификатом)"
    pi_nginx_conf "$panel" "$sub" > "$dir/nginx/nginx.conf"
    pi_nginx_compose > "$dir/nginx/docker-compose.yml"
    # временный самоподписанный сертификат: nginx нужен запущенным, чтобы acme.sh мог его перезагрузить
    out=$(openssl req -x509 -nodes -newkey rsa:2048 -days 7 -subj "/CN=$panel" \
            -keyout "$dir/nginx/privkey.key" -out "$dir/nginx/fullchain.pem" 2>&1) \
      || { fail "Временный сертификат не создался" "" ""; log_tail "$out"; return 1; }
    chmod 600 "$dir/nginx/privkey.key"
    out=$(cd "$dir/nginx" && docker compose up -d 2>&1) || { fail "nginx не запустился" docker "$out"; return 1; }
    wait_healthy remnawave-nginx 30 || { fail "nginx не запустился" container "$(docker logs --tail 30 remnawave-nginx 2>&1)"; return 1; }
    fw_allow_perm 443                                         # порт 80 для продления откроется сам, на время

    step "Выпускаю сертификат Let's Encrypt"
    if ! CERT_EXTRA="$sub" issue_cert "$panel"; then
      PI_LE=0
      yel "⚠ Сертификат Let's Encrypt не выпущен — панель открывается, но браузер предупредит о небезопасном сертификате."
      todo "выпусти его позже: Панель → Сертификаты → 2"
    fi

  fi

  return 0
}

PI_ADMIN_FILE="/root/remnawave-admin.txt"

pi_admin_create() { # домен панели → суперадмин со случайным логином и паролем, API-токен для RemnaPilot
  local u p jwt t
  need_py || return 1
  u="admin$(openssl rand -hex 3)"
  p="$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | head -c 26)Rp7"
  API_TOKEN="" api POST /api/auth/register "{\"username\":\"$u\",\"password\":\"$p\"}" || { PI_ADMIN_ERR=$(api_msg); return 1; }
  jwt=$(jget 'j["response"]["accessToken"]' <<< "$API_OUT")
  ( umask 077; printf 'Панель Remnawave: https://%s\nЛогин: %s\nПароль: %s\n' "$1" "$u" "$p" > "$PI_ADMIN_FILE" )
  PI_ADMIN_U="$u"; PI_ADMIN_P="$p"
  if API_TOKEN="$jwt" api POST /api/tokens '{"name":"RemnaPilot","expiresInDays":3650}' \
     || API_TOKEN="$jwt" api POST /api/tokens '{"tokenName":"RemnaPilot","tokenDescription":"RemnaPilot"}'; then
    t=$(jget 'j["response"]["token"]' <<< "$API_OUT")
    [[ -n "$t" ]] && { mkdir -p /etc/rw; ( umask 077; printf '%s\n' "$t" > "$API_CONF" ); }
  fi
  return 0
}

panel_install() { # [sub] — со страницей подписки на своём домене
  local with_sp=0; [[ "${1:-}" == sub ]] && with_sp=1
  local panel sub sub_env out pw k ok=1 code web dir="$RW_DIR"
  if [[ -f "$dir/.env" ]] || docker ps -a --format '{{.Names}}' 2>/dev/null | grep -qx remnawave; then
    fail "Панель уже установлена"; cause "уже есть .env или контейнер remnawave ($dir)"
    todo "сменить домены: Домены → Сменить домены" "обновить: Панель → Обновления"; return 1
  fi
  echo "Поставлю Remnawave по официальной инструкции docs.rw: панель, базу, nginx и сертификат Let's Encrypt."
  echo "Нужно: домен с A-записью на этот сервер и свободные порты 80 и 443."
  echo
  pi_ask_domain "Домен панели (например panel.example.com)" panel || { echo "  Отменено."; return $RP_CANCEL; }
  echo "  Ссылки подписки можно отдавать с домена панели или с отдельного домена."
  if (( with_sp )); then
    pi_ask_domain "Домен страницы подписки (например sub.example.com)" sub || { echo "  Отменено."; return $RP_CANCEL; }
    [[ "$sub" == "$panel" ]] && { fail "Странице подписки нужен свой домен, не домен панели"; return 1; }
  else
    pi_ask_domain "Домен подписки (Enter — тот же, что у панели: $panel/api/sub)" sub 1 || return $RP_CANCEL
    [[ "$sub" == "$panel" ]] && sub=""
  fi
  DNS_WARN=""; check_dns "$panel"; [[ -n "$sub" ]] && check_dns "$sub"
  dns_confirm || { echo "  Отменено."; return $RP_CANCEL; }
  echo
  section "ВЕБ-СЕРВЕР"
  item 1 "Nginx" "сертификат через acme.sh, как в docs.rw"
  item 2 "Caddy" "сам выпускает и продлевает сертификат"
  ask "Выберите веб-сервер [1]"; read -r web
  case "${web:-1}" in 1) web=nginx ;; 2) web=caddy ;; *) echo "  Отменено."; return $RP_CANCEL ;; esac

  steps $(( 7 + with_sp ))
  step "Проверяю сервер: Docker, порты"
  if ! command -v docker >/dev/null; then
    info "Устанавливаю Docker (get.docker.com)..."
    out=$(curl -fsSL https://get.docker.com | sh 2>&1) || { fail "Docker не установился" apt "$out"; steps_done; return 1; }
    green "✔ Docker установлен"
  fi
  need_compose || { steps_done; return 1; }
  command -v openssl >/dev/null || pkg_install openssl || { fail "Не установлен openssl" apt "$PKG_LOG"; steps_done; return 1; }
  for k in 80 443; do
    port_busy "$k" && { yel "⚠ Порт $k занят: $(port_owner "$k") — для сертификата и nginx он нужен свободным"; ok=0; }
  done
  (( ok )) || { ask "Продолжить всё равно? [y/N]"; read -r k; [[ "$k" =~ ^[Yy]$ ]] || { echo "  Отменено."; steps_done; return $RP_CANCEL; }; }

  step "Скачиваю Remnawave и создаю секреты"
  mkdir -p "$dir/$web" "$dir/backups" && chmod 700 "$dir"
  out=$( { curl -fsSL -o "$dir/docker-compose.yml" "$RW_SRC/docker-compose-prod.yml" \
           && curl -fsSL -o "$dir/.env" "$RW_SRC/.env.sample"; } 2>&1 ) \
    || { fail "Файлы Remnawave не скачались" net "$out"; rm -f "$dir/.env"; steps_done; return 1; }
  chmod 600 "$dir/.env"
  for k in APP_SECRET JWT_AUTH_SECRET JWT_API_TOKENS_SECRET METRICS_PASS WEBHOOK_SECRET_HEADER; do
    grep -q "^$k=" "$dir/.env" && env_set "$k" "$(openssl rand -hex 64)"
  done
  pw=$(openssl rand -hex 24)
  env_set POSTGRES_PASSWORD "$pw"
  PW="$pw" perl -pi -e 's|^(DATABASE_URL="?postgresql://[^:]+:)[^@]*(@)|$1$ENV{PW}$2|' "$dir/.env"
  env_set FRONT_END_DOMAIN "$panel"
  grep -q '^PANEL_DOMAIN=' "$dir/.env" && env_set PANEL_DOMAIN "$panel"
  sub_env="${sub:-$panel/api/sub}"; env_set SUB_PUBLIC_DOMAIN "$sub_env"
  green "✔ Секреты и пароль базы созданы случайно (они в $dir/.env, файл доступен только root)"

  step "Запускаю панель и базу"
  out=$(cd "$dir" && docker compose pull 2>&1 && docker compose up -d 2>&1) \
    || { fail "Панель не запустилась" docker "$out"; steps_done; return 1; }
  wait_healthy remnawave 180 || { fail "Панель не запустилась" container "$(docker logs --tail 60 remnawave 2>&1)"; steps_done; return 1; }
  green "✔ Панель и база работают"

  step "Создаю администратора панели"
  PI_ADMIN_U=""
  if pi_admin_create "$panel"; then green "✔ Администратор создан, логин и пароль — в конце установки и в $PI_ADMIN_FILE"
  else yel "⚠ Администратора создать не удалось (${PI_ADMIN_ERR:-нет ответа}) — создашь при первом входе в панель"; fi

  pi_web_up "$web" "$panel" "$sub" "$dir" || { steps_done; return 1; }

  step "Проверяю, что панель открывается"
  code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$panel:443:127.0.0.1" "https://$panel/")
  if [[ "$code" =~ ^[23] ]]; then green "✔ https://$panel отвечает (HTTP $code)"
  else yel "⚠ https://$panel ответил HTTP ${code:-нет ответа} — проверь логи: Панель → Логи"; fi
  if (( with_sp )); then
    step "Ставлю страницу подписки"
    printf '\n' | subpage_install >/dev/null 2>&1 && green "✔ Страница подписки: https://$sub" \
      || yel "⚠ Страница подписки не встала — поставь потом: Установка → Страница подписки"
  fi
  steps_done "Установка панели"
  echo
  green "Панель:   https://$panel"
  green "Подписка: https://$sub_env/…"
  if [[ -n "$PI_ADMIN_U" ]]; then
    bold "  Логин:  $PI_ADMIN_U"
    bold "  Пароль: $PI_ADMIN_P"
    echo "  Сохранено в $PI_ADMIN_FILE (только root). Пароль можно сменить в панели."
  else echo "  Открой панель в браузере и создай администратора — первый вход регистрирует его."; fi
  echo "  Дальше: Установка → Установка и обновление нод — поставить ноду; Защита → Firewall — закрыть лишние порты."
  (( PI_LE )) || return 1
}

# ---------- удаление панели ----------
confirm_delete() { # подсказка → 0, если человек ввёл УДАЛИТЬ (или DELETE)
  local a; ask "$1 — введи УДАЛИТЬ"; read -r a
  [[ "$a" == "УДАЛИТЬ" || "$a" == "удалить" || "$a" == "DELETE" || "$a" == "delete" ]]
}

panel_uninstall() {
  local dir="$RW_DIR" c cs=() doms=() d acme bk tmp out
  case "${dir%/}" in ""|/|/root|/opt|/home|/etc|/var|/usr) fail "Каталог панели «$dir» удалять опасно"; todo "Прочее → Сменить каталог панели"; return 1 ;; esac
  [[ -f "$dir/.env" || -n "$(find_composes 2>/dev/null)" ]] || { fail "Панель не найдена в $dir"; todo "если она в другом месте: Прочее → Сменить каталог панели"; return 1; }
  mapfile -t cs < <(find_composes | awk -v r="$dir/docker-compose.yml" '$0 != r' ; [[ -f "$dir/docker-compose.yml" ]] && echo "$dir/docker-compose.yml")
  mapfile -t doms < <({ detect_old; all_proxy_domains 2>/dev/null; sub_host; } | grep -E '^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$' | sort -u)
  local names; names=$(for c in "${cs[@]}"; do (cd "$(dirname "$c")" && docker compose -f "$c" ps -a --format '{{.Name}}' 2>/dev/null); done | sort -u | tr '\n' ' ')
  red "Будет удалено навсегда:"
  echo "  • контейнеры панели, базы, Redis и веб-сервера: ${names:-—}"
  echo "  • база данных: пользователи, ноды, хосты, настройки панели"
  echo "  • каталог $dir"
  (( ${#doms[@]} )) && echo "  • сертификаты: ${doms[*]}"
  green "Останется: ноды на других серверах, RemnaPilot, firewall и SSH."
  echo "  Перед удалением сделаю последний бэкап — его можно будет развернуть на новой панели."
  echo
  confirm_delete "Удалить панель" || { echo "  Отменено."; return $RP_CANCEL; }

  steps 4
  step "Последний бэкап базы и настроек"
  bk="${RP_REMOVED_DIR:-/root}/remnawave-removed-$(date +%Y%m%d-%H%M%S).tar.gz"; tmp=$(mktemp -d)
  if backup_db removed >/dev/null 2>&1; then cp -a "$(ls -1t "$dir"/backups/db-*-removed.sql.gz | head -1)" "$tmp/"
  else
    local why; why=$(why_short db "$BK_ERR"); yel "⚠ Бэкап базы не получился${why:+: $why}."
    confirm_delete "Удалить без бэкапа базы? Данные пропадут" || { rm -rf "$tmp"; echo "  Отменено."; steps_done; return $RP_CANCEL; }
  fi
  for c in .env docker-compose.yml nginx/nginx.conf caddy/Caddyfile; do [[ -f "$dir/$c" ]] && cp -a "$dir/$c" "$tmp/${c//\//-}"; done
  [[ -s "$NODES_FILE" ]] && cp -a "$NODES_FILE" "$tmp/"
  tar -C "$tmp" -czf "$bk" . && chmod 600 "$bk" && green "✔ Бэкап: $bk ($(du -h "$bk" | cut -f1))"
  rm -rf "$tmp"

  step "Останавливаю и удаляю контейнеры и данные"
  for c in "${cs[@]}"; do
    out=$(cd "$(dirname "$c")" && docker compose -f "$c" down -v --rmi all --remove-orphans 2>&1) || log_tail "$out" 3
  done

  step "Удаляю сертификаты и их автопродление"
  acme=$(acme_bin 2>/dev/null)
  for d in "${doms[@]}"; do
    [[ -n "$acme" ]] && "$acme" --remove -d "$d" >/dev/null 2>&1
    rm -rf "$HOME/.acme.sh/$d" "$HOME/.acme.sh/${d}_ecc"
    rm -f "$HOOK_DIR/$d"-*.sh "$HOOK_DIR/$d.state" "$HOOK_DIR/$d.fw"
  done

  step "Удаляю каталог панели"
  rm -rf "${dir:?}"
  rm -f "$API_CONF" "$PI_ADMIN_FILE"   # токен и пароль админа от удалённой панели больше не нужны
  if [[ "$(bk_get SCHED off)" != off ]]; then bk_set SCHED off; bk_install_cron; info "Автобэкап выключен — бэкапить больше нечего"; fi
  steps_done "Удаление панели"
  green "✔ Панель удалена."
  echo "  Бэкап: $bk"
  echo "  Вернуть на этом или другом сервере: Установка → Только панель,"
  echo "  затем распакуй архив в $dir/backups и выбери дамп: Панель → Восстановить из дампа."
}
# ---------- API панели ----------
# RemnaPilot ходит в API панели напрямую (127.0.0.1:3000) с заголовками, как от reverse proxy.
# Токен хранится в /etc/rw/api.token (только root). Его можно вставить из панели
# (Настройки → API-токены) или RemnaPilot создаст его сам по логину и паролю админа.
API_CONF="/etc/rw/api.token"

api_url() {
  local p; p=$(grep -oE '127\.0\.0\.1:[0-9]+:' "$RW_DIR/docker-compose.yml" 2>/dev/null | head -1 | cut -d: -f2)
  echo "${RP_API_URL:-http://127.0.0.1:${p:-3000}}"
}

api() { # метод путь [json] → API_OUT (тело), API_CODE; 0 при 2xx. Токен — из API_TOKEN (если задан) или из файла
  local tok out m="$1" p="$2" d="${3:-}"
  if [[ -n "${API_TOKEN+x}" ]]; then tok="$API_TOKEN"; else tok=$(cat "$API_CONF" 2>/dev/null); fi
  local a=(-s -m 25 -X "$m" -H "X-Forwarded-For: 127.0.0.1" -H "X-Forwarded-Proto: https" -H "X-Remnawave-Client-Type: browser" -H "Content-Type: application/json" -w $'\n%{http_code}')
  [[ -n "$d" ]] && a+=(--data-binary @-)
  # токен — заголовком из файла-канала: в списке процессов (ps) его не видно
  out=$(printf '%s' "$d" | curl "${a[@]}" -H @<([[ -n "$tok" ]] && printf 'Authorization: Bearer %s\n' "$tok") "$(api_url)$p" 2>&1)
  API_CODE="${out##*$'\n'}"; API_OUT="${out%$'\n'*}"
  [[ "$API_CODE" =~ ^2 ]]
}

need_py() { command -v python3 >/dev/null || pkg_install python3 || { fail "Не установлен python3" apt "$PKG_LOG"; return 1; }; }

jget() { # выражение над j (разобранный JSON из stdin) → строка или JSON
  python3 -c 'import json,sys
j=json.load(sys.stdin); r=eval(sys.argv[1])
print(r if isinstance(r,str) else ("" if r is None else json.dumps(r, ensure_ascii=False)))' "$1" 2>/dev/null
}

api_msg() { # понятная строка ошибки API
  local m; m=$(jget 'j.get("message") or j.get("error") or ""' <<< "$API_OUT")
  case "$API_CODE" in
    000) echo "панель не отвечает на $(api_url) — она запущена?" ;;
    401) echo "API-токен не подходит или истёк${m:+ ($m)}" ;;
    403) echo "доступ запрещён${m:+ ($m)}" ;;
    404) echo "в этой версии панели нет нужного API — обнови панель${m:+ ($m)}" ;;
    *)   echo "HTTP $API_CODE${m:+: $m}" ;;
  esac
}

api_ready() { # проверить или получить доступ к API; 0 — можно работать
  need_py || return 1
  if [[ -s "$API_CONF" ]] && api GET /api/keygen; then return 0; fi
  if [[ "$API_CODE" == 000 ]]; then fail "Панель не отвечает"; cause "$(api_msg)"; todo "проверь: Панель → Настройки и контейнеры"; return 1; fi
  [[ -s "$API_CONF" ]] && yel "⚠ Сохранённый API-токен не подходит ($(api_msg)) — нужен новый."
  echo "RemnaPilot нужен доступ к API панели. Два способа:"
  echo "  • вставь API-токен (в панели: Настройки → API-токены → Создать)"
  echo "  • или нажми Enter — войду логином и паролем админа и создам токен сам (пароль нигде не сохраняется)"
  local t u pw body jwt
  ask "API-токен"; read -rs t; echo
  if [[ -z "$t" ]]; then
    ask "Логин админа панели"; read -r u; [[ -n "$u" ]] || { echo "  Отменено."; return $RP_CANCEL; }
    ask "Пароль"; read -rs pw; echo
    body=$(U="$u" P="$pw" python3 -c 'import json,os; print(json.dumps({"username":os.environ["U"],"password":os.environ["P"]}))')
    API_TOKEN="" api POST /api/auth/login "$body" || { fail "Не вошёл в панель"; cause "$( [[ "$API_CODE" =~ ^(400|401|403)$ ]] && echo "неверный логин или пароль" || api_msg)"; return 1; }
    jwt=$(jget 'j["response"]["accessToken"]' <<< "$API_OUT")
    API_TOKEN="$jwt" api POST /api/tokens '{"name":"RemnaPilot","expiresInDays":3650}' \
      || API_TOKEN="$jwt" api POST /api/tokens '{"tokenName":"RemnaPilot","tokenDescription":"RemnaPilot"}' \
      || { fail "Токен не создался"; cause "$(api_msg)"; todo "создай его в панели: Настройки → API-токены и вставь сюда"; return 1; }
    t=$(jget 'j["response"]["token"]' <<< "$API_OUT")
  fi
  API_TOKEN="$t" api GET /api/keygen || { fail "Токен не подошёл"; cause "$(api_msg)"; return 1; }
  mkdir -p /etc/rw; ( umask 077; printf '%s\n' "$t" > "$API_CONF" ); chmod 600 "$API_CONF"
  green "✔ Доступ к API сохранён ($API_CONF, читает только root)"
}

# ---------- правка конфигов nginx / Caddy панели ----------
caddy_ct() { docker ps -a --format '{{.Names}}\t{{.Image}}' 2>/dev/null | awk -F'\t' '$2 ~ /caddy/ && $1 !~ /selfsteal/ {print $1; exit}'; }

proxy_find() { # PROXY_KIND (nginx|caddy) и PROXY_FILE — конфиг, где описан домен панели
  local f panel; panel=$(detect_old); PROXY_KIND=""; PROXY_FILE=""
  [[ -n "$panel" ]] || return 1
  while IFS= read -r f; do
    case "$f" in
      *Caddyfile) D="$panel" perl -ne 'BEGIN{$d=quotemeta $ENV{D}} $h=1 if /^[^#{]*(?<![\w.-])$d(?![\w-])[^#]*\{/; END{exit !$h}' "$f" && { PROXY_KIND=caddy; PROXY_FILE="$f"; return 0; } ;;
      *.conf)     D="$panel" perl -ne 'BEGIN{$d=quotemeta $ENV{D}} $h=1 if /^\s*server_name[^;#]*(?<![\w.-])$d(?![\w-])/; END{exit !$h}' "$f" && { PROXY_KIND=nginx; PROXY_FILE="$f"; return 0; } ;;
    esac
  done < <(proxy_confs)
  return 1
}

need_proxy() {
  proxy_find && return 0
  fail "Не нашёл конфиг nginx или Caddy панели"; cause "в $RW_DIR нет конфига с доменом $(detect_old)"
  todo "эта функция работает с nginx или Caddy, которые стоят по инструкции docs.rw (или установлены RemnaPilot)"; return 1
}

block_edit() { # файл домен 'perl-код над $_' — правит блок сервера/сайта домена, inode файла сохраняется
  local f="$1" new; new=$(D="$2" P="$3" perl -e '
    my $d = quotemeta $ENV{D}; my ($depth, $buf, $out) = (0, "", "");
    sub flush { my $hit = $buf =~ /\A[^\n{]*(?<![\w.-])$d(?![\w-])[^\n]*\{/ || $buf =~ /^\s*server_name[^;]*(?<![\w.-])$d(?![\w-])/m;
                if ($hit) { local $_ = $buf; eval $ENV{P}; die $@ if $@; $buf = $_ } $out .= $buf; $buf = "" }
    while (my $l = <STDIN>) {
      (my $s = $l) =~ s/#.*//; my $o = () = $s =~ /\{/g; my $c = () = $s =~ /\}/g;
      if ($depth == 0 && !$o) { $out .= $l; next }
      $buf .= $l; $depth += $o - $c;
      if ($depth <= 0) { $depth = 0; flush() }
    }
    $out .= $buf; print $out;' < "$f") || return 1
  [[ "$new" == "$(cat "$f")" ]] && return 1
  printf '%s\n' "$new" > "$f"
}

http_edit() { # файл маркер текст — блок верхнего уровня (http) между «# маркер begin/end»; пустой текст — убрать
  local f="$1" new; new=$(M="$2" X="$3" perl -0777 -e '
    my $t = <STDIN>; my $m = quotemeta $ENV{M};
    $t =~ s/^[ \t]*# $m begin\n.*?^[ \t]*# $m end\n//gms;
    if ($ENV{X} ne "") {
      my $b = "# $ENV{M} begin\n$ENV{X}\n# $ENV{M} end\n";
      if ($t =~ /^\s*http\s*\{[^\n]*\n/m) { $t =~ s/^(\s*http\s*\{[^\n]*\n)/$1$b/m }
      elsif ($t =~ /\A((?:#[^\n]*\n)+)/) { my $h = $1; substr($t, 0, length $h) = "$h$b" }
      else { $t = $b . $t }
    }
    print $t;' < "$f") || return 1
  [[ "$new" == "$(cat "$f")" ]] && return 1
  printf '%s\n' "$new" > "$f"
}

proxy_reload() { # проверить конфиг и применить без перезапуска; 1 — ошибка в конфиге (текст в PROXY_LOG)
  local c
  if [[ "$PROXY_KIND" == nginx ]]; then c=$(nginx_ct)
    PROXY_LOG=$(docker exec "$c" nginx -t 2>&1) || return 1
    docker exec "$c" nginx -s reload >/dev/null 2>&1 || docker restart "$c" >/dev/null 2>&1
  else c=$(caddy_ct); c="${c:-caddy}"
    PROXY_LOG=$(docker exec "$c" caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile 2>&1) || return 1
    docker exec "$c" caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null 2>&1 || docker restart "$c" >/dev/null 2>&1
  fi
  sleep 1; return 0
}

proxy_apply() { # копия_до_правки — применить; при ошибке вернуть как было
  if proxy_reload; then return 0; fi
  cat "$1" > "$PROXY_FILE"; proxy_reload >/dev/null 2>&1
  fail "Веб-сервер не принял новый конфиг — вернул как было"; log_tail "$PROXY_LOG" 6; return 1
}

proxy_backup() { local b; b="$RW_DIR/backups/$(basename "$PROXY_FILE").$1-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$RW_DIR/backups"; cp -a "$PROXY_FILE" "$b"; echo "$b"; }

panel_code() { # [куки] → HTTP-код главной страницы панели (запрос с этого сервера)
  local p; p=$(detect_old)
  curl -sk -o /dev/null -w '%{http_code}' --max-time 10 ${1:+-H "Cookie: $1"} --resolve "$p:443:127.0.0.1" "https://$p/" 2>/dev/null
}

# ---------- страница подписки ----------
SP_CT="remnawave-subscription-page"
sp_dir() { echo "$RW_DIR/subscription"; }

sp_compose() {
  cat <<EOF
# Создано RemnaPilot по docs.rw (Subscription page → bundled)
services:
  $SP_CT:
    image: remnawave/subscription-page:latest
    container_name: $SP_CT
    hostname: $SP_CT
    restart: always
    env_file:
      - .env
    ports:
      - '127.0.0.1:3010:3010'
    networks:
      - remnawave-network

networks:
  remnawave-network:
    name: remnawave-network
    driver: bridge
    external: true
EOF
}

sp_installed() { [[ -f "$(sp_dir)/docker-compose.yml" ]]; }

sp_status() {
  local st; st=$(docker inspect -f '{{.State.Status}}' "$SP_CT" 2>/dev/null)
  box_top
  if sp_installed; then
    box_line "$(dot "$([[ "$st" == running ]] && echo ok || echo err)") $(padr "Страница" 10)${C0}${CB}https://$(sub_host)${C0}"
    box_line "  $(padr "Контейнер" 10)${C0}${st:-не найден}"
  else
    box_line "$(dot warn) $(padr "Страница" 10)${C0}не установлена"
    box_line "  $(padr "Подписка" 10)https://$(sub_current)"
  fi
  box_bottom
}

sp_retarget() { # домен подписки → направить его блок в nginx/Caddy на страницу подписки
  if [[ "$PROXY_KIND" == nginx ]]; then
    block_edit "$PROXY_FILE" "$1" 's{proxy_pass\s+[^;]+;}{proxy_pass http://'"$SP_CT"':3010;}g; s{^\s*rewrite\s+[^\n]*api/sub[^\n]*\n}{}mg'
  else
    block_edit "$PROXY_FILE" "$1" 's{^\s*rewrite\s+\*\s+/api/sub\{uri\}\s*\n}{}mg; s{reverse_proxy\s+(\*\s+)?\S+}{reverse_proxy * http://'"$SP_CT"':3010}g'
  fi
}

subpage_install() {
  need_panel || return 1; need_proxy || return 1
  local panel cur dom new_block=0 d tok out bk c k host_c host_k doms
  panel=$(detect_old); cur=$(sub_host)
  echo "Страница подписки — красивая страница для клиентов: ссылки для приложений, QR-код, инструкции."
  echo "Ставлю по docs.rw рядом с панелью; ссылки подписки клиентов остаются прежними."
  if [[ -n "$cur" && "$cur" != "$panel" ]]; then
    pi_ask_domain "Домен страницы подписки [$cur]" dom 1 || return $RP_CANCEL
    dom="${dom:-$cur}"
  else
    echo "  Сейчас подписка отдаётся с домена панели ($panel/api/sub). Странице нужен свой домен."
    pi_ask_domain "Домен страницы подписки (например sub.example.com)" dom || { echo "  Отменено."; return $RP_CANCEL; }
  fi
  [[ "$dom" == "$panel" ]] && { fail "Это домен панели"; todo "страница подписки работает только на своём домене или поддомене"; return 1; }
  [[ "$dom" != "$cur" ]] && new_block=1
  if (( new_block )); then
    D="$dom" perl -ne 'BEGIN{$d=quotemeta $ENV{D}} $h=1 if /(?<![\w.-])$d(?![\w-])/; END{exit !$h}' "$PROXY_FILE" && new_block=0
    DNS_WARN=""; check_dns "$dom"; dns_confirm || { echo "  Отменено."; return $RP_CANCEL; }
  fi
  api_ready || return $?
  tok=$(cat "$API_CONF")

  steps 4
  step "Создаю $(sp_dir)"
  mkdir -p "$(sp_dir)"; sp_compose > "$(sp_dir)/docker-compose.yml"
  ( umask 077; printf 'APP_PORT=3010\nREMNAWAVE_PANEL_URL=http://remnawave:3000\nREMNAWAVE_API_TOKEN=%s\nCUSTOM_SUB_PREFIX=\nMARZBAN_LEGACY_LINK_ENABLED=false\nTRUST_PROXY=1\n' "$tok" > "$(sp_dir)/.env" )

  step "Запускаю страницу подписки"
  out=$(cd "$(sp_dir)" && docker compose pull -q 2>&1 && docker compose up -d 2>&1) || { fail "Страница подписки не запустилась" docker "$out"; steps_done; return 1; }
  # у образа есть healthcheck (/internal/health) — ждём «healthy»
  wait_healthy "$SP_CT" 90 && [[ "$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{end}}' "$SP_CT" 2>/dev/null)" =~ ^(healthy|)$ ]] \
    || { fail "Страница подписки не запустилась" container "$(docker logs --tail 40 "$SP_CT" 2>&1)"; steps_done; return 1; }
  green "✔ Контейнер $SP_CT работает"

  step "Направляю домен $dom на страницу"
  bk=$(proxy_backup subpage)
  if [[ "$PROXY_KIND" == nginx ]]; then
    if (( new_block )); then
      IFS=$'\t' read -r c k _ < <(nginx_blocks | awk -F'\t' -v d="$panel" '{n=" "$3" "; if (index(n," "d" ")) {print; exit}}')
      local blk; blk=$(echo; pi_server "$dom" "http://$SP_CT:3010" | sed "s|/etc/nginx/ssl/fullchain.pem|${c:-/etc/nginx/ssl/fullchain.pem}|; s|/etc/nginx/ssl/privkey.key|${k:-/etc/nginx/ssl/privkey.key}|")
      # новый server перед «server_name _» (default), иначе в конец
      out=$(B="$blk" perl -0777 -pe 's/(\nserver\s*\{\s*\n\s*listen 443 ssl default_server)/$ENV{B}$1/ or $_ .= $ENV{B}' "$PROXY_FILE"); printf '%s\n' "$out" > "$PROXY_FILE"
    else
      ! nginx_blocks | awk -F'\t' -v d="$dom" -v p="$panel" '{n=" "$3" "; if (index(n," "d" ") && index(n," "p" ")) f=1} END{exit !f}' \
        || { fail "Домен подписки в одном блоке nginx с панелью"; todo "раздели их: Домены → Сменить домены"; steps_done; return 1; }
      sp_retarget "$dom"
    fi
  else
    if (( new_block )); then
      printf '\nhttps://%s {\n    encode gzip zstd\n    reverse_proxy * http://%s:3010\n}\n' "$dom" "$SP_CT" >> "$PROXY_FILE"
    else
      sp_retarget "$dom"
    fi
  fi
  proxy_apply "$bk" || { steps_done; return 1; }
  green "✔ $dom → страница подписки (копия конфига: $bk)"

  step "Сертификат и адрес подписки в панели"
  if (( new_block )) && [[ "$PROXY_KIND" == nginx ]]; then
    if host_c=$(host_path "$c") && host_k=$(host_path "$k"); then
      doms=$(nginx_blocks | awk -F'\t' -v c="$c" '$1==c {print $3}' | tr ' ' '\n' | grep -v '^\*\|^_$' | awk 'NF && !s[$0]++' | tr '\n' ' ')
      CERT_FULL="$host_c" CERT_KEY="$host_k" CERT_EXTRA="$doms" issue_cert "$panel" \
        || { yel "⚠ Сертификат для $dom не выпущен — страница откроется с предупреждением браузера."; todo "выпусти позже: Панель → Сертификаты"; }
    fi
  fi
  if [[ "$(sub_current)" != "$dom" ]]; then
    env_set SUB_PUBLIC_DOMAIN "$dom"
    out=$(cd "$RW_DIR" && docker compose up -d 2>&1) || log_tail "$out" 3
    wait_healthy remnawave 120 >/dev/null
    info "Адрес подписки в панели: $dom (старые ссылки $panel/api/sub/… продолжают работать)"
  fi
  steps_done "Страница подписки"
  echo; green "Страница подписки: https://$dom/<shortUuid>"
  echo "  Оформление (приложения, тексты): в панели → Страница подписки."
}

subpage_remove() {
  sp_installed || { echo "  Страница подписки не установлена."; return 0; }
  need_proxy || return 1
  local dom bk out; dom=$(sub_host)
  echo "Уберу страницу подписки. Домен $dom останется и будет отдавать подписку напрямую из панели — ссылки клиентов не сломаются."
  ask "Убрать страницу подписки? [y/N]"; read -r out; [[ "$out" =~ ^[YyДд]$ ]] || { echo "  Отменено."; return $RP_CANCEL; }
  bk=$(proxy_backup subpage-off)
  if [[ "$PROXY_KIND" == nginx ]]; then
    block_edit "$PROXY_FILE" "$dom" 's{proxy_pass\s+http://'"$SP_CT"':3010;}{proxy_pass http://remnawave/api/sub/;}g'
  else
    block_edit "$PROXY_FILE" "$dom" 's{(\n\s*)reverse_proxy\s+\*\s+http://'"$SP_CT"':3010}{$1rewrite * /api/sub{uri}$1reverse_proxy * http://remnawave:3000}g'
  fi
  proxy_apply "$bk" || return 1
  out=$(cd "$(sp_dir)" && docker compose down --rmi all 2>&1) || log_tail "$out" 3
  rm -rf "$(sp_dir)"
  green "✔ Страница подписки убрана; https://$dom/<shortUuid> отдаёт подписку из панели"
}

subpage_menu() {
  local c
  while true; do
    screen "Страница подписки"; echo; sp_status
    section "ДЕЙСТВИЯ"
    item 1 "$(sp_installed && echo "Переустановить или сменить домен" || echo "Установить страницу подписки")" "remnawave/subscription-page"
    sp_installed && item 2 "Убрать страницу подписки" "подписка снова отдаётся панелью"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Страница подписки" subpage_install; pause ;;
      2) sp_installed && { run_action "Страница подписки: убрать" subpage_remove; pause; } ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- переустановка панели с сохранением данных ----------
panel_reinstall() {
  need_panel || return 1
  local dir="$RW_DIR" f out keep main="$RW_DIR/docker-compose.yml" a
  [[ -f "$main" ]] || main=$(compose_of "$dir") || { fail "Нет docker-compose.yml панели в $dir"; return 1; }
  echo "Переустановка: свежие образы и контейнеры, база создаётся заново и заполняется из бэкапа."
  echo "Помогает, когда панель сломалась после обновления, ручных правок или сбоя диска."
  green "Сохранится: пользователи, ноды, хосты, настройки (из бэкапа), .env, домены, сертификаты, nginx/Caddy."
  local cur="" new="" panel sub
  if proxy_find && [[ "$PROXY_FILE" == "$dir/nginx/"* || "$PROXY_FILE" == "$dir/caddy/"* ]]; then
    cur="$PROXY_KIND"; local other; [[ "$cur" == nginx ]] && other=caddy || other=nginx
    section "ВЕБ-СЕРВЕР"
    item 1 "Оставить $( [[ $cur == nginx ]] && echo Nginx || echo Caddy)" "как сейчас"
    item 2 "Поставить $( [[ $other == nginx ]] && echo Nginx || echo Caddy)" "$( [[ $other == nginx ]] && echo "сертификат через acme.sh" || echo "сам выпускает и продлевает сертификат")"
    ask "Веб-сервер [1]"; read -r a
    case "${a:-1}" in 1) ;; 2) new="$other" ;; *) echo "  Отменено."; return $RP_CANCEL ;; esac
  elif [[ -n "$PROXY_KIND" ]]; then
    info "Веб-сервер панели установлен не по схеме RemnaPilot — оставляю его как есть."
  fi
  ask "Переустановить панель? [y/N]"; read -r a; [[ "$a" =~ ^[YyДд]$ ]] || { echo "  Отменено."; return $RP_CANCEL; }
  local acc_was=0 bf_was=0 sp_was=0
  if [[ -n "$new" ]]; then
    acc_on && acc_was=1; bf_on && bf_was=1; sp_installed && sp_was=1
    panel=$(detect_old); sub=$(sub_host); [[ "$sub" == "$panel" ]] && sub=""
  fi

  steps $( [[ -n "$new" ]] && echo 6 || echo 5 )
  step "Бэкап базы и настроек"
  backup_db reinstall >/dev/null 2>&1 || { fail "Бэкап базы не получился — без него переустанавливать нельзя" db "$BK_ERR"; steps_done; return 1; }
  f=$(ls -1t "$dir"/backups/db-*-reinstall.sql.gz 2>/dev/null | head -1)
  [[ -s "$f" ]] || { fail "Бэкап базы пустой"; steps_done; return 1; }
  keep="$dir/backups/reinstall-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$keep"
  cp -a "$dir/.env" "$main" "$keep/"
  green "✔ Бэкап: $f"

  step "Удаляю контейнеры, образы и старую базу"
  stack_down >/dev/null 2>&1
  out=$(cd "$dir" && docker compose -f "$main" down -v --rmi all --remove-orphans 2>&1) || log_tail "$out" 3

  step "Ставлю свежие образы и запускаю"
  out=$(cd "$dir" && docker compose -f "$main" pull 2>&1 && docker compose -f "$main" up -d 2>&1) \
    || { fail "Панель не запустилась" docker "$out"; todo "бэкап на месте: $f" "восстановить: Панель → Восстановить из дампа"; steps_done; return 1; }
  wait_healthy remnawave 180 || { fail "Панель не запустилась" container "$(docker logs --tail 60 remnawave 2>&1)"; todo "бэкап на месте: $f"; steps_done; return 1; }

  step "Возвращаю данные из бэкапа"
  RESTORE_FILE="$f" RESTORE_YES=1 restore_db >/dev/null 2>&1 \
    || { fail "Данные не вернулись из бэкапа"; todo "повтори вручную: Панель → Восстановить из дампа → ${f##*/}"; steps_done; return 1; }

  if [[ -n "$new" ]]; then
    step "Меняю веб-сервер: $cur → $new"
    if (( bf_was )); then rm -f "$F2B_JAIL" "$F2B_FILTER"; command -v fail2ban-client >/dev/null && fail2ban-client reload >/dev/null 2>&1; fi
    out=$(cd "$dir/$cur" && docker compose down --rmi all --remove-orphans 2>&1) || log_tail "$out" 3
    mv "$dir/$cur" "$keep/$cur"
    info "Старый $cur сохранён: $keep/$cur"
  fi

  step "Запускаю веб-сервер и проверяю"
  stack_up >/dev/null 2>&1
  if [[ -n "$new" ]]; then
    pi_web_up "$new" "$panel" "$sub" "$dir" || { todo "вернуть прежний: перенеси $keep/$cur обратно в $dir и запусти docker compose up -d"; steps_done; return 1; }
    proxy_find
    if (( sp_was )) && [[ -n "$sub" ]]; then
      local bk; bk=$(proxy_backup subpage); sp_retarget "$(sub_host)"; proxy_apply "$bk" && green "✔ Страница подписки подключена к $new"
    fi
    (( acc_was )) && { acc_apply >/dev/null && green "✔ Закрытый вход в панель перенесён в $new"; }
    (( bf_was )) && { bf_enable >/dev/null 2>&1 && green "✔ Защита от перебора пароля перенесена в $new" || yel "⚠ Защиту от перебора включи заново: Защита → Защита от перебора пароля"; }
  fi
  wait_healthy remnawave 120 || { fail "Панель не запустилась после восстановления" container "$(docker logs --tail 60 remnawave 2>&1)"; steps_done; return 1; }
  local code; code=$(panel_code)
  steps_done "Переустановка панели"
  green "✔ Панель переустановлена, данные на месте"
  [[ "$code" =~ ^[234] ]] && echo "  https://$(detect_old) отвечает (HTTP $code)"
  echo "  Копия .env и compose до переустановки: $keep"
}

# ---------- закрыть вход в панель ----------
ACCESS_CONF="/etc/rw/access.conf"
acc_get() { grep -m1 "^$1=" "$ACCESS_CONF" 2>/dev/null | cut -d= -f2-; }
acc_set() { mkdir -p /etc/rw; touch "$ACCESS_CONF"; chmod 600 "$ACCESS_CONF"; perl -i -ne "print unless /^\Q$1\E=/" "$ACCESS_CONF"; [[ -n "$2" ]] && echo "$1=$2" >> "$ACCESS_CONF"; return 0; }
acc_on() { [[ -n "$(acc_get IPS)$(acc_get KEY)" ]]; }

acc_name() {
  local i k; i=$(acc_get IPS); k=$(acc_get KEY)
  if [[ -n "$i" && -n "$k" ]]; then echo "только мои IP и секретная ссылка"
  elif [[ -n "$i" ]]; then echo "только IP: $i"
  elif [[ -n "$k" ]]; then echo "по секретной ссылке"
  else echo "открыт для всех"; fi
}

valid_ip() { [[ "$1" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}(/[0-9]{1,2})?$ || "$1" =~ ^[0-9A-Fa-f:]*:[0-9A-Fa-f:]+(/[0-9]{1,3})?$ ]]; }

acc_nginx_http() { # $1 IP, $2 ключ
  local ip
  printf 'geo $rp_ip_ok {\n    default 0;\n'; for ip in $1; do printf '    %s 1;\n' "$ip"; done; printf '}\n'
  printf 'map $cookie_rp_key $rp_key_ok {\n    default 0;\n'; [[ -n "$2" ]] && printf '    "%s" 1;\n' "$2"; printf '}'
}

acc_nginx_srv() { # $1 ключ
  printf '    # rp-access begin\n    set $rp_pass "$rp_ip_ok$rp_key_ok";\n    if ($uri ~ "^/api/sub/") { set $rp_pass "1"; }\n'
  [[ -n "$1" ]] && printf '    if ($uri = "/%s") { set $rp_pass "1"; }\n' "$1"
  printf '    if ($rp_pass !~ "1") { return 404; }\n'
  [[ -n "$1" ]] && printf '    location = /%s {\n        add_header Set-Cookie "rp_key=%s; Path=/; Max-Age=31536000; Secure; HttpOnly; SameSite=Lax" always;\n        return 302 /;\n    }\n' "$1" "$1"
  printf '    # rp-access end\n'
}

acc_caddy_srv() { # $1 IP, $2 ключ
  printf '    # rp-access begin\n'
  [[ -n "$2" ]] && printf '    @rp_key path /%s\n    handle @rp_key {\n        header Set-Cookie "rp_key=%s; Path=/; Max-Age=31536000; Secure; HttpOnly; SameSite=Lax"\n        redir / 302\n    }\n' "$2" "$2"
  printf '    @rp_deny {\n'
  [[ -n "$1" ]] && printf '        not remote_ip %s\n' "$1"
  [[ -n "$2" ]] && printf '        not header_regexp Cookie (^|;\\s*)rp_key=%s(;|$)\n        not path /%s\n' "$2" "$2"
  printf '        not path /api/sub/*\n    }\n    respond @rp_deny 404\n    # rp-access end\n'
}

acc_apply() { # записать текущие настройки в конфиг веб-сервера
  need_proxy || return 1
  local ips key bk panel; ips=$(acc_get IPS); key=$(acc_get KEY); panel=$(detect_old)
  bk=$(proxy_backup access)
  if [[ "$PROXY_KIND" == nginx ]]; then
    if acc_on; then http_edit "$PROXY_FILE" rp-access-http "$(acc_nginx_http "$ips" "$key")"; else http_edit "$PROXY_FILE" rp-access-http ""; fi
    S="$(acc_on && acc_nginx_srv "$key")" block_edit "$PROXY_FILE" "$panel" \
      's/^[ \t]*# rp-access begin\n.*?^[ \t]*# rp-access end\n//gms; s/^(\s*server_name[^;]*;[^\n]*\n)/$1$ENV{S}\n/m if $ENV{S} ne ""'
  else
    S="$(acc_on && acc_caddy_srv "$ips" "$key")" block_edit "$PROXY_FILE" "$panel" \
      's/^[ \t]*# rp-access begin\n.*?^[ \t]*# rp-access end\n//gms; s/\A([^\n]*\{[^\n]*\n)/$1$ENV{S}\n/ if $ENV{S} ne ""'
  fi
  proxy_apply "$bk" || return 1
  local c0 c1; c0=$(panel_code)
  if acc_on; then
    if [[ "$c0" == 404 ]]; then green "✔ Вход в панель закрыт: $(acc_name)"
    else yel "⚠ Панель всё ещё открывается с этого сервера (HTTP ${c0:-нет ответа}) — проверь конфиг: $PROXY_FILE"; fi
    if [[ -n "$key" ]]; then
      c1=$(panel_code "rp_key=$key")
      [[ "$c1" != 404 ]] && green "✔ По секретной ссылке пускает (HTTP $c1)"
      echo; bold "  Секретная ссылка: https://$panel/$key"
      echo "  Открой её один раз в браузере — дальше панель открывается как обычно (запомнится на год)."
      echo "  Сохрани ссылку в надёжном месте: без неё и без своих IP войти в панель нельзя."
    fi
    echo "  Подписка клиентов работает как раньше. Остальные видят «404 Not Found»."
  else green "✔ Вход в панель открыт для всех (HTTP $c0)"; fi
  echo "  Копия конфига до изменения: $bk"
}

acc_ips_ask() {
  local me ips ip; me="${SSH_CLIENT%% *}"
  echo "Панель будет открываться только с этих IP (через пробел; можно подсеть, например 203.0.113.0/24)."
  [[ -n "$me" ]] && echo "  Твой IP сейчас: $me"
  echo "  Если IP домашнего интернета меняется — включи ещё и секретную ссылку, чтобы не потерять вход."
  ask "IP${me:+ [$me]}"; read -r ips; ips="${ips:-$me}"; ips=$(echo "$ips" | tr ',;' '  ' | xargs)
  [[ -n "$ips" ]] || { echo "  Отменено."; return $RP_CANCEL; }
  for ip in $ips; do valid_ip "$ip" || { fail "«$ip» — не похоже на IP"; return 1; }; done
  acc_set IPS "$ips"; acc_apply
}

acc_key_new() {
  local k; k=$(openssl rand -hex 16)
  [[ -n "$(acc_get KEY)" ]] && yel "Старая секретная ссылка перестанет работать (у кого она уже открыта — тоже)."
  acc_set KEY "$k"; acc_apply
}

acc_off() { acc_set IPS ""; acc_set KEY ""; acc_apply; }

access_menu() {
  local c
  need_panel || { pause; return; }
  while true; do
    screen "Закрыть вход в панель"; echo
    box_top; box_line "$(dot "$(acc_on && echo ok || echo warn)") $(padr "Вход" 10)${C0}$(acc_name)"; box_bottom
    echo "  Посторонние увидят «404 Not Found» вместо страницы входа. Подписка клиентов не трогается."
    section "ДЕЙСТВИЯ"
    item 1 "Только мои IP" "$( [[ -n "$(acc_get IPS)" ]] && echo "сейчас: $(acc_get IPS)")"
    item 2 "$( [[ -n "$(acc_get KEY)" ]] && echo "Новая секретная ссылка" || echo "Секретная ссылка")" "вход только после её открытия"
    [[ -n "$(acc_get KEY)" ]] && item 3 "Показать секретную ссылку"
    acc_on && item 4 "Открыть вход для всех" "выключить защиту"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Вход в панель: только IP" acc_ips_ask; pause ;;
      2) run_action "Вход в панель: секретная ссылка" acc_key_new; pause ;;
      3) [[ -n "$(acc_get KEY)" ]] && { bold "  https://$(detect_old)/$(acc_get KEY)"; pause; } ;;
      4) acc_on && { run_action "Вход в панель: открыть" acc_off; pause; } ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- защита от перебора пароля панели ----------
BF_LOG_DIR="/var/log/remnawave-panel"
F2B_JAIL="/etc/fail2ban/jail.d/remnawave-panel.local"
F2B_FILTER="/etc/fail2ban/filter.d/remnawave-panel.conf"
bf_on() { [[ -f "$F2B_JAIL" ]] || grep -qs 'rp-bf begin' "$PROXY_FILE" 2>/dev/null; }

bf_logpath() { # путь лога входов на хосте
  if [[ "$PROXY_KIND" == nginx ]]; then echo "$BF_LOG_DIR/auth.log"
  else local m; m=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/data"}}{{.Source}}{{end}}{{end}}' "$(caddy_ct)" 2>/dev/null); [[ -n "$m" ]] && echo "$m/rp-access.log"; fi
}

bf_nginx_mount() { # подключить каталог логов в compose nginx → 0, если подключён
  local ng cf out; ng=$(nginx_ct)
  docker inspect -f '{{range .Mounts}}{{.Destination}} {{end}}' "$ng" 2>/dev/null | grep -qw /var/log/rp && return 0
  cf=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.config_files"}}' "$ng" 2>/dev/null | cut -d, -f1)
  [[ -f "$cf" ]] || return 1
  grep -q "$BF_LOG_DIR:/var/log/rp" "$cf" || {
    cp -a "$cf" "$cf.bak-bf"
    L="$BF_LOG_DIR:/var/log/rp" perl -0777 -i -pe '$ok = s/^([ \t]*)(- [^\n]*:\/etc\/nginx\/[^\n]*\n)/$1$2$1- $ENV{L}\n/m; END { exit !$ok }' "$cf" \
      || { cp -a "$cf.bak-bf" "$cf"; return 1; }
  }
  mkdir -p "$BF_LOG_DIR"
  out=$(cd "$(dirname "$cf")" && docker compose -f "$cf" up -d 2>&1) || { cp -a "$cf.bak-bf" "$cf"; log_tail "$out" 3; return 1; }
  wait_healthy "$ng" 30
}

bf_enable() {
  need_panel || return 1; need_proxy || return 1
  local bk panel tgt lp f2b=1 out; panel=$(detect_old)
  steps 3
  step "Ограничение попыток входа в $PROXY_KIND"
  bk=$(proxy_backup bruteforce)
  if [[ "$PROXY_KIND" == nginx ]]; then
    bf_nginx_mount || { f2b=0; yel "⚠ Не смог подключить каталог логов к nginx — будет только ограничение частоты, без бана"; }
    tgt=$(D="$panel" perl -0777 -ne 'BEGIN{$d=quotemeta $ENV{D}} while (/server\s*\{(.*?)\n\}/gs) { my $b=$1; if ($b =~ /server_name[^;]*(?<![\w.-])$d(?![\w-])/ && $b =~ /location\s+\/\s*\{[^}]*?proxy_pass\s+([^;]+);/s) { print $1; last } }' "$PROXY_FILE")
    tgt="${tgt:-http://remnawave}"
    http_edit "$PROXY_FILE" rp-bf-http "$(printf 'limit_req_zone $binary_remote_addr zone=rp_login:10m rate=10r/m;\nlog_format rp_auth '"'"'$remote_addr [$time_local] "$request" $status'"'"';')"
    S="$(printf '    # rp-bf begin\n    location = /api/auth/login {\n        limit_req zone=rp_login burst=10 nodelay;\n        limit_req_status 429;\n%s        proxy_http_version 1.1;\n        proxy_pass %s;\n        proxy_set_header Host $host;\n        proxy_set_header X-Real-IP $remote_addr;\n        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;\n        proxy_set_header X-Forwarded-Proto $scheme;\n        proxy_set_header X-Forwarded-Host $host;\n        proxy_set_header X-Forwarded-Port $server_port;\n    }\n    # rp-bf end\n' "$( (( f2b )) && printf '        access_log /var/log/rp/auth.log rp_auth;\n')" "${tgt%/}")" \
      block_edit "$PROXY_FILE" "$panel" 's/^[ \t]*# rp-bf begin\n.*?^[ \t]*# rp-bf end\n//gms; s/^(\s*server_name[^;]*;[^\n]*\n)/$1$ENV{S}\n/m'
  else
    S="$(printf '    # rp-bf begin\n    log {\n        output file /data/rp-access.log {\n            roll_size 10MiB\n            roll_keep 3\n        }\n    }\n    # rp-bf end\n')" \
      block_edit "$PROXY_FILE" "$panel" 's/^[ \t]*# rp-bf begin\n.*?^[ \t]*# rp-bf end\n//gms; s/\A([^\n]*\{[^\n]*\n)/$1$ENV{S}\n/'
  fi
  proxy_apply "$bk" || { steps_done; return 1; }
  [[ "$PROXY_KIND" == nginx ]] && green "✔ Не больше 10 попыток входа в минуту с одного IP (лишние получают 429)"

  step "fail2ban: бан за перебор"
  lp=$(bf_logpath)
  if (( f2b )) && [[ -n "$lp" ]]; then
    command -v fail2ban-client >/dev/null || { pkg_install fail2ban || { fail "fail2ban не установился" apt "$PKG_LOG"; steps_done; return 1; }; }
    mkdir -p "$(dirname "$lp")"; touch "$lp"
    if [[ "$PROXY_KIND" == nginx ]]; then
      printf '[Definition]\nfailregex = ^<HOST> [^"]*"POST /api/auth/login[^"]*" (400|401|403|429)\nignoreregex =\n' > "$F2B_FILTER"
    else
      printf '[Definition]\nfailregex = "client_ip":"<HOST>".*"method":"POST".*"uri":"/api/auth/login[^"]*".*"status":(400|401|403|429)\\b\nignoreregex =\ndatepattern = "ts":{EPOCH}\n' > "$F2B_FILTER"
    fi
    cat > "$F2B_JAIL" <<EOF
# RemnaPilot: перебор пароля панели Remnawave. Бан в цепочке DOCKER-USER — панель работает в Docker.
[remnawave-panel]
enabled  = true
filter   = remnawave-panel
logpath  = $lp
backend  = auto
maxretry = 5
findtime = 10m
bantime  = 1h
bantime.increment = true
ignoreip = 127.0.0.1/8 ::1 172.16.0.0/12
action   = iptables-allports[name=remnawave-panel, chain=DOCKER-USER]
EOF
    systemctl enable fail2ban >/dev/null 2>&1; systemctl restart fail2ban 2>/dev/null || service fail2ban restart >/dev/null 2>&1
    local i; for i in 1 2 3 4 5; do fail2ban-client status remnawave-panel >/dev/null 2>&1 && break; sleep 2; done
    if fail2ban-client status remnawave-panel >/dev/null 2>&1; then green "✔ 5 неверных паролей за 10 минут → бан IP на час (повторно — дольше)"
    else fail "fail2ban не запустил защиту панели"; log_tail "$(journalctl -u fail2ban -n 15 --no-pager 2>/dev/null; fail2ban-client -t 2>&1)" 6; steps_done; return 1; fi
  fi

  step "Проверяю"
  steps_done "Защита от перебора"
  echo "  Разбанить IP: fail2ban-client set remnawave-panel unbanip 1.2.3.4"
}

bf_disable() {
  need_proxy || return 1
  local bk panel; panel=$(detect_old); bk=$(proxy_backup bruteforce-off)
  if [[ "$PROXY_KIND" == nginx ]]; then http_edit "$PROXY_FILE" rp-bf-http ""; fi
  block_edit "$PROXY_FILE" "$panel" 's/^[ \t]*# rp-bf begin\n.*?^[ \t]*# rp-bf end\n//gms'
  proxy_apply "$bk" || return 1
  rm -f "$F2B_JAIL" "$F2B_FILTER"
  command -v fail2ban-client >/dev/null && fail2ban-client reload >/dev/null 2>&1
  green "✔ Защита от перебора выключена (забаненные IP разбанены)"
}

bf_status() {
  local b f
  box_top
  if bf_on; then
    b=$(fail2ban-client status remnawave-panel 2>/dev/null | awk -F: '/Currently banned/ {gsub(/ /,"",$2); print $2}')
    f=$(fail2ban-client status remnawave-panel 2>/dev/null | awk -F: '/Total failed/ {gsub(/ /,"",$2); print $2}')
    box_line "$(dot ok) $(padr "Защита" 10)${C0}включена"
    [[ -n "$b" ]] && box_line "  $(padr "Забанено" 10)${C0}${b} IP сейчас · ошибок входа: ${f:-0}"
  else box_line "$(dot warn) $(padr "Защита" 10)${C0}выключена"; fi
  box_bottom
}

bf_menu() {
  local c
  need_panel || { pause; return; }
  while true; do
    proxy_find >/dev/null 2>&1
    screen "Защита от перебора пароля"; echo; bf_status
    echo "  Бан IP после 5 неверных паролей к панели (fail2ban) и не больше 10 попыток в минуту (nginx)."
    section "ДЕЙСТВИЯ"
    item 1 "$(bf_on && echo "Включить заново" || echo "Включить")"
    bf_on && item 2 "Выключить"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Защита от перебора: включить" bf_enable; pause ;;
      2) bf_on && { run_action "Защита от перебора: выключить" bf_disable; pause; } ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- мультипанель: другие серверы с панелью ----------
PANELS_FILE="/etc/rw/panels.list"   # имя user@host порт_ssh

mp_ssh() { # цель «имя|user@host|порт», команда → по SSH (без вопросов пароля)
  local nm h p; IFS='|' read -r nm h p <<< "$1"
  ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 -p "$p" "$h" "$2"
}

mp_sudo() { [[ "$(cut -d'|' -f2 <<< "$1" | cut -d@ -f1)" == root ]] && echo "" || echo "sudo -n "; }

mp_list() {
  [[ -s "$PANELS_FILE" ]] || { echo "  Список пуст — добавь сервер панели (пункт 2)."; return 1; }
  local nm h p st i=0
  while read -r nm h p; do
    [[ -n "$nm" ]] || continue; i=$((i+1))
    st=$(mp_ssh "$nm|$h|$p" "$(mp_sudo "$nm|$h|$p")sh -c 'docker inspect -f \"{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{end}}\" remnawave 2>/dev/null || echo none; grep -m1 ^FRONT_END_DOMAIN= /opt/remnawave/.env 2>/dev/null | cut -d= -f2; command -v rw >/dev/null && rw --version 2>/dev/null | head -1'" 2>/dev/null </dev/null)
    local s1 dom rv; s1=$(sed -n 1p <<< "$st"); dom=$(sed -n 2p <<< "$st" | tr -d '"'); rv=$(sed -n 3p <<< "$st" | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1)
    case "$s1" in
      "running healthy"|"running ") printf '  %2d) %s %-16s %-22s %s\n' "$i" "$(dot ok)" "$nm" "${dom:-$h}" "${rv:+RemnaPilot v$rv}" ;;
      none) printf '  %2d) %s %-16s %-22s %s\n' "$i" "$(dot warn)" "$nm" "$h" "$(T "панели нет")" ;;
      "")   printf '  %2d) %s %-16s %-22s %s\n' "$i" "$(dot err)" "$nm" "$h" "$(T "нет связи по SSH")" ;;
      *)    printf '  %2d) %s %-16s %-22s %s\n' "$i" "$(dot err)" "$nm" "${dom:-$h}" "$s1" ;;
    esac
  done < "$PANELS_FILE"
}

mp_add() {
  local name host port out
  ask "Сервер панели (user@IP или домен, по умолчанию root@)"; read -r host; [[ -n "$host" ]] || { echo "  Отменено."; return $RP_CANCEL; }
  [[ "$host" == *@* ]] || host="root@$host"
  ask "SSH-порт [22]"; read -r port; port="${port:-22}"
  [[ "$port" =~ ^[0-9]+$ ]] || { fail "Некорректный порт: $port"; return 1; }
  ask "Имя [${host#*@}]"; read -r name; name="${name:-${host#*@}}"; name="${name// /_}"
  mkdir -p /etc/rw; touch "$PANELS_FILE"; chmod 600 "$PANELS_FILE"
  grep -qE "^[^ ]+ $host $port$" "$PANELS_FILE" && { yel "Уже в списке."; return 0; }
  echo "$name $host $port" >> "$PANELS_FILE"; green "✔ Добавлен: $name ($host:$port)"
  if ! out=$(mp_ssh "$name|$host|$port" true 2>&1 </dev/null); then
    yel "⚠ Без пароля по SSH не пускает — RemnaPilot нужен вход по ключу."
    local key="$HOME/.ssh/id_ed25519"
    [[ -f "$key" ]] || ssh-keygen -t ed25519 -N "" -f "$key" -q
    ask "Скопировать ключ на сервер сейчас (спросит пароль SSH один раз)? [Y/n]"; read -r out
    [[ "$out" =~ ^[NnНн]$ ]] || ssh-copy-id -i "$key.pub" -p "$port" -o StrictHostKeyChecking=accept-new "$host"
  fi
}

mp_remove() {
  mp_pick "Убрать из списка" || return $RP_CANCEL
  local nm h p; IFS='|' read -r nm h p <<< "$MP_T"
  H="$h" P="$p" perl -i -ne 'print unless /^\S+ \Q$ENV{H}\E \Q$ENV{P}\E$/' "$PANELS_FILE"
  green "✔ $nm убран из списка (на самом сервере ничего не менялось)"
}

mp_pick() { # заголовок → MP_T
  [[ -s "$PANELS_FILE" ]] || { echo "  Список пуст."; return 1; }
  local lines=() i c; mapfile -t lines < <(grep -v '^\s*$' "$PANELS_FILE")
  section "$1"
  for i in "${!lines[@]}"; do read -r nm h p <<< "${lines[$i]}"; item $((i+1)) "$nm" "$h"; done
  hr; item 0 "Отмена"; ask; read -r c
  [[ "$c" =~ ^[0-9]+$ ]] && (( c >= 1 && c <= ${#lines[@]} )) || return 1
  read -r nm h p <<< "${lines[$((c-1))]}"; MP_T="$nm|$h|$p"
}

mp_ensure_rw() { # поставить RemnaPilot на сервер, если его там нет или он старее
  local v sudo; sudo=$(mp_sudo "$1")
  v=$(mp_ssh "$1" "command -v rw >/dev/null && rw --version 2>/dev/null | head -1" </dev/null 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1)
  if [[ -z "$v" ]] || ver_newer "$v" "$RP_VERSION"; then
    info "Ставлю RemnaPilot v$RP_VERSION на ${1%%|*}..."
    mp_ssh "$1" "${sudo}sh -c 'cat > /usr/local/bin/rw.new && chmod 755 /usr/local/bin/rw.new && mv /usr/local/bin/rw.new /usr/local/bin/rw'" < "$RP_SELF" \
      || { fail "Не получилось поставить RemnaPilot на ${1%%|*}" ssh ""; return 1; }
  fi
}

mp_open() {
  mp_pick "Открыть RemnaPilot на сервере" || return $RP_CANCEL
  mp_ensure_rw "$MP_T" || return 1
  local nm h p; IFS='|' read -r nm h p <<< "$MP_T"
  info "Открываю меню на $nm — выход из него вернёт сюда."
  ssh -t -o StrictHostKeyChecking=accept-new -p "$p" "$h" "$(mp_sudo "$MP_T")rw${RP_LANG:+ --lang $RP_LANG}"
  return 0
}

mp_all() { # заголовок, аргументы rw — выполнить на всех серверах из списка
  [[ -s "$PANELS_FILE" ]] || { echo "  Список пуст."; return 1; }
  local nm h p t rc bad=0 out
  while read -r nm h p; do
    [[ -n "$nm" ]] || continue; t="$nm|$h|$p"
    section "$nm"
    mp_ensure_rw "$t" </dev/null || { bad=$((bad+1)); continue; }
    out=$(mp_ssh "$t" "$(mp_sudo "$t")rw $2" </dev/null 2>&1); rc=$?
    printf '%s\n' "$out" | sed -E 's/\x1b\[[0-9;]*[A-Za-z]//g' | grep -v '^\s*$' | tail -8 | sed 's/^/   /'
    if (( rc == 0 )); then green "✔ $nm"; else red "✖ $nm"; why_first "$out" ssh; bad=$((bad+1)); fi
  done < <(grep -v '^\s*$' "$PANELS_FILE")
  echo; (( bad )) && { yel "⚠ $1: не получилось на $bad сервер(ах)"; return 1; }
  green "✔ $1: готово на всех серверах"
}

multi_menu() {
  local c
  while true; do
    screen "Мультипанель"; echo
    echo "  Другие серверы с панелью Remnawave — управление отсюда по SSH."
    echo; mp_list
    section "ДЕЙСТВИЯ"
    item 1 "Обновить статус"
    item 2 "Добавить сервер панели"
    item 3 "Убрать из списка"
    item 4 "Открыть RemnaPilot на сервере" "его меню по SSH"
    item 5 "Бэкап всех панелей" "rw --backup на каждом"
    item 6 "Обновить все панели" "с бэкапом перед обновлением"
    item 7 "Проверить обновления на всех"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) ;;
      2) mp_add; pause ;;
      3) mp_remove; pause ;;
      4) mp_open; pause ;;
      5) run_action "Мультипанель: бэкап" mp_all "Бэкап" "--backup"; pause ;;
      6) run_action "Мультипанель: обновление" mp_all "Обновление" "--update"; pause ;;
      7) mp_all "Проверка обновлений" "--check-updates"; pause ;;
      0|q|"") return ;;
    esac
  done
}
# ---------- журнал ----------
JOURNAL="/var/log/remnapilot.log"

jlog() { # уровень (OK|FAIL|INFO|START), текст
  printf '%s | %-5s | %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" "$2" >> "$JOURNAL" 2>/dev/null
}

# ---------- блокировка: одно изменяющее действие за раз ----------
RP_LOCK="/run/remnapilot.lock"
RP_LOCKED=""

with_lock() { # название, команда… — выполнить, пока никто другой (меню, cron) ничего не меняет
  local name="$1" rc who; shift
  if [[ -n "$RP_LOCKED" ]] || ! command -v flock >/dev/null; then "$@"; return; fi
  { exec 8>"$RP_LOCK"; } 2>/dev/null || { "$@"; return; }     # 2>/dev/null именно снаружи: иначе exec навсегда отключит вывод ошибок
  if ! flock -n 8; then
    who=$(cat "$RP_LOCK.who" 2>/dev/null)
    if [[ -n "${RP_AUTO:-}" ]]; then
      flock -w 1800 8 || { exec 8>&-; return 75; }          # задача по расписанию ждёт до 30 минут
    else
      yel "⏳ Сейчас выполняется: ${who:-другая копия RemnaPilot}. Жду, пока закончится…"
      flock -w 900 8 || { exec 8>&-; red "✖ Не дождался — попробуй позже"; return 75; }
    fi
  fi
  printf '%s · pid %s · запущено %s\n' "$name" "$$" "$(date +%H:%M)" > "$RP_LOCK.who" 2>/dev/null
  RP_LOCKED=1; "$@"; rc=$?; RP_LOCKED=""
  rm -f "$RP_LOCK.who"; flock -u 8; exec 8>&-
  return $rc
}

lock_timeout() { # название, файл результата — задача по расписанию не дождалась очереди: не молчим
  local who; who=$(cat "$RP_LOCK.who" 2>/dev/null)
  mkdir -p /etc/rw
  printf '%s|FAIL|%s не выполнен: 30 минут было занято (%s)\n' "$(date '+%d.%m %H:%M')" "$1" "${who:-другое действие RemnaPilot}" > "$2"
  jlog FAIL "$1: не дождался очереди (${who:-другое действие})"
  tg_text "⚠️ $(hostname): $1 не выполнен — 30 минут было занято: ${who:-другое действие RemnaPilot}"
  return 0
}

run_action() { # название, команда… — журнал + блокировка
  local name="$1" rc; shift
  jlog START "$name"
  with_lock "$name" "$@"; rc=$?
  if (( rc == RP_CANCEL )); then jlog INFO "$name (отменено)"
  elif (( rc )); then jlog FAIL "$name (код $rc)"; else jlog OK "$name"; fi
  return $rc
}

journal_fmt() { # режим (all|fail|today), слово для поиска, сколько последних записей (0 — все) → по дням
  local mode="$1" word="$2" lim="${3:-0}" today yest
  today=$(date +%F); yest=$(date -d yesterday +%F 2>/dev/null || echo -)
  [[ -s "$JOURNAL" ]] || return 0
  perl -CSDA -ne 'BEGIN { $w = lc(shift // "") } chomp; print((($w eq "" || index(lc $_, $w) >= 0) ? 1 : 0), "\t", $_, "\n")' -- "$word" < "$JOURNAL" \
  | awk -F'\t' -v mode="$mode" -v lim="$lim" -v today="$today" -v yest="$yest" \
        -v cok="$C_OK" -v cerr="$C_ERR" -v cmut="$C_MUT" -v cacc="$C_ACC2$CB" -v cline="$C_LINE" -v c0="$C0" '
    function secs(t,  a) { split(t, a, ":"); return a[1] * 3600 + a[2] * 60 + a[3] }
    function trim(x) { sub(/^ +/, "", x); sub(/ +$/, "", x); return x }
    {
      m = $1; line = $2; n = split(line, f, "|"); if (n < 3) next
      ts = trim(f[1]); lvl = trim(f[2]); txt = f[3]; for (k = 4; k <= n; k++) txt = txt "|" f[k]; txt = trim(txt)
      d = substr(ts, 1, 10); t = substr(ts, 12, 8)
      if (lvl == "START") { open[txt] = NR; sd[NR] = d; st[NR] = t; R[NR] = 0; D[NR] = d; T[NR] = t; L[NR] = "START"; X[NR] = txt; Mt[NR] = m; next }
      # результат действия закрывает его START: «Имя» или «Имя (код N)»
      base = txt; sub(/ \((код [0-9]+|отменено)\)$/, "", base)
      dur = ""
      if (base in open) { s0 = open[base]; delete open[base]; done[s0] = 1
        if (sd[s0] == d) { x = secs(t) - secs(st[s0]); if (x >= 60) dur = int(x / 60) " мин"; else if (x >= 10) dur = x " сек" } }
      D[NR] = d; T[NR] = t; L[NR] = lvl; X[NR] = txt; U[NR] = dur; Mt[NR] = m
    }
    END {
      cnt = 0
      for (i = 1; i <= NR; i++) {
        if (!(i in L)) continue
        if (L[i] == "START" && (i in done)) continue          # начато и закончено — показываем только итог
        if (!Mt[i]) continue
        if (mode == "fail" && L[i] != "FAIL" && L[i] != "START") continue
        if (mode == "today" && D[i] != today) continue
        keep[++cnt] = i
      }
      from = (lim > 0 && cnt > lim) ? cnt - lim + 1 : 1
      if (cnt == 0) { print "  " cmut "Записей нет." c0; exit }
      last = ""
      for (k = from; k <= cnt; k++) {
        i = keep[k]
        if (D[i] != last) {
          last = D[i]; split(D[i], q, "-")
          lab = (D[i] == today) ? "Сегодня, " q[3] "." q[2] : (D[i] == yest) ? "Вчера, " q[3] "." q[2] : q[3] "." q[2] "." q[1]
          printf "\n  %s%s%s\n", cacc, lab, c0
        }
        ic = "•"; col = ""; tail = ""
        if (L[i] == "OK")    { ic = "✔"; col = cok }
        if (L[i] == "FAIL")  { ic = "✖"; col = cerr }
        if (L[i] == "START") { ic = "⏸"; col = cmut; tail = " — прервано" }
        if (L[i] == "INFO" && X[i] ~ / \(отменено\)$/) { ic = "–"; col = cmut }
        if (U[i] != "") tail = tail cmut " · " U[i] c0
        printf "   %s%s%s  %s%s %s%s%s\n", cmut, substr(T[i], 1, 5), c0, col, ic, X[i], c0, tail
      }
    }'
}

journal_menu() {
  local c n mode=all word="" all fails
  while true; do
    screen "Журнал действий"
    if [[ -s "$JOURNAL" ]]; then
      all=$(grep -cvE '\| START ' "$JOURNAL"); fails=$(grep -c '| FAIL' "$JOURNAL")
      printf '  %sВсего записей: %s · ошибок: %s%s\n' "$C_MUT" "$all" "$fails" "$C0"
      local f="все записи"; [[ $mode == fail ]] && f="только ошибки"; [[ $mode == today ]] && f="за сегодня"
      printf '  %sПоказано: %s%s · последние 20%s\n' "$C_MUT" "$f" "${word:+ · поиск «$word»}" "$C0"
      journal_fmt "$mode" "$word" 20
    else echo; echo "  Журнал пуст — сюда пишется каждое действие RemnaPilot."; fi
    echo; printf '  %sФайл: %s%s\n' "$C_MUT" "$JOURNAL" "$C0"
    section "ДЕЙСТВИЯ"
    item 1 "Листать весь журнал" "с текущим фильтром"
    item 2 "Только ошибки"
    item 3 "За сегодня"
    item 4 "Поиск по слову"
    [[ $mode != all || -n "$word" ]] && item 5 "Сбросить фильтр"
    item 6 "Очистить журнал"
    hr; item 0 "Назад"
    ask; read -r c
    case "$c" in
      1) journal_fmt "$mode" "$word" 0 | RP_PAGER_TOP= show_paged ;;
      2) mode=fail ;;
      3) mode=today ;;
      4) ask "Слово (например: сертификат, бэкап, ошибка)"; read -r word ;;
      5) mode=all; word="" ;;
      6) ask "Удалить все записи? Это нельзя отменить [y/N]"; read -r n; [[ "$n" =~ ^[Yy]$ ]] && : > "$JOURNAL" && green "✔ Журнал очищен"; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- общие для сервера ----------
pkg_install() { # пакеты… — тихая установка через apt/dnf/yum; вывод при ошибке — в PKG_LOG
  local log rc; log=$(mktemp); PKG_LOG=""
  if command -v apt-get >/dev/null; then DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" >"$log" 2>&1 \
       || { apt-get update >>"$log" 2>&1; DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" >>"$log" 2>&1; }
  elif command -v dnf >/dev/null; then dnf install -y "$@" >"$log" 2>&1
  elif command -v yum >/dev/null; then yum install -y "$@" >"$log" 2>&1
  else echo "нет apt, dnf или yum" > "$log"; false; fi
  rc=$?; (( rc )) && PKG_LOG=$(tail -c 8000 "$log"); rm -f "$log"; return "$rc"
}

ssh_ports() { # порты, на которых сейчас слушает sshd
  local p
  p=$(sshd -T 2>/dev/null | awk '$1=="port"{print $2}' | sort -un | tr '\n' ' ')
  [[ -z "$p" ]] && p=$(ss -ltnpH 2>/dev/null | grep -E '"sshd"|"systemd".*ssh' | awk '{print $4}' | grep -oE '[0-9]+$' | sort -un | tr '\n' ' ')
  echo "${p:-22}"
}

local_node_port() { # NODE_PORT ноды на этом сервере
  local d c; d=$(node_dir) || return 1; c=$(compose_of "$d") || return 1
  grep -oE '(NODE_PORT|APP_PORT)[=:][[:space:]]*"?[0-9]+' "$c" | grep -oE '[0-9]+$' | head -1
}

public_listeners() { # «порт/протокол процесс» для всего, что слушает не на localhost
  ss -ltnupH 2>/dev/null | awk '{
      proto=$1; addr=$5; proc=$7
      if (addr ~ /^127\.|^\[::1\]|^::1:/) next
      n=split(addr,a,":"); port=a[n]
      match(proc, /\("[^"]+"/); p=substr(proc, RSTART+2, RLENGTH-3)
      print port "/" proto, (p==""?"?":p)
    }' | sort -V -u
}

port_purpose() { # порт → для чего он (по известным портам и тому, кто слушает)
  local p="$1" who
  [[ " $(ssh_ports) " == *" $p "* ]] && { echo "SSH — вход на сервер"; return; }
  [[ -n "${FW_NODE_PORT:-}" && "$p" == "$FW_NODE_PORT" ]] && { echo "нода — связь с панелью"; return; }
  case "$p" in
    80)   echo "HTTP — выпуск сертификатов"; return ;;
    443)  echo "HTTPS — панель или Xray"; return ;;
    8443) echo "сертификаты (TLS-ALPN)"; return ;;
    3000) echo "⚠ панель напрямую — лучше закрыть, она работает через nginx"; return ;;
    5432) echo "⚠ база данных — закрой, снаружи она не нужна"; return ;;
    6379) echo "⚠ Redis — закрой, снаружи он не нужен"; return ;;
  esac
  who=$(public_listeners | awk -v p="$p" '{split($1, a, "/")} a[1] == p {print $2; exit}')
  [[ -n "$who" ]] && echo "слушает $who" || echo "—"
}

fw_rules() { # понятный список правил ufw: порт, откуда, для чего
  local st line to act from p proto c=0 warn=0
  FW_NODE_PORT=$(local_node_port 2>/dev/null)
  if ! command -v ufw >/dev/null; then
    yel "ufw не установлен — правил нет, все порты открыты. Включить: пункт 1 «Настроить одной кнопкой»."
    return 0
  fi
  st=$(ufw status 2>/dev/null)
  if ! grep -q '^Status: active' <<< "$st"; then
    yel "Firewall выключен — открыты все порты. Сейчас снаружи слушают:"
    public_listeners | while read -r p who; do
      printf '   %s%s%s%s\n' "$CB" "$(padr "$p" 11)" "$C0" "$(port_purpose "${p%/*}")"
    done
    echo; info "Включить и оставить нужное: пункт 1 «Настроить одной кнопкой»."
    return 0
  fi
  printf '   %s%s%s%s%s\n' "$C_MUT" "$(padr Порт 12)" "$(padr Откуда 18)" "$(T "Для чего")" "$C0"
  while IFS= read -r line; do
    [[ "$line" =~ ^[0-9A-Za-z] ]] || continue
    [[ "$line" == To* || "$line" == Status* || "$line" == --* ]] && continue
    [[ "$line" == *"(v6)"* ]] && continue                     # то же правило для IPv6
    IFS=$'\t' read -r to act from _ < <(sed -E 's/ {2,}/\t/g' <<< "$line")   # 4-е поле — комментарий ufw
    [[ "$from" == Anywhere ]] && from="$(T "отовсюду")"
    p="${to%%/*}"; proto="${to#"$p"}"
    [[ "$act" == ALLOW* ]] || { printf '   %s%s%s%s%s\n' "$C_ERR" "$(padr "$to" 12)" "$(padr "$from" 18)" "$(T "запрещено")" "$C0"; continue; }
    c=$((c + 1))
    local why; why=$(port_purpose "${p%%:*}")
    [[ "$why" == ⚠* ]] && { warn=1; why="${C_WARN}$why${C0}"; }
    printf '   %s%s%s%s%s\n' "$CB" "$(padr "$to" 12)" "$C0" "$(padr "$from" 18)" "$why"
  done <<< "$st"
  (( c )) || echo "   $(T "Нет разрешающих правил — снаружи закрыто всё.")"
  (( warn )) && { echo; yel "Закрыть лишнее: пункт 3 «Закрыть порт»."; }
  return 0
}

# ---------- firewall ----------
fw_status_box() {
  local st rules
  if ! command -v ufw >/dev/null; then st="$(dot off) ${C_MUT}ufw не установлен${C0}"
  elif ufw status 2>/dev/null | grep -q '^Status: active'; then st="$(dot ok) ${C_OK}включён${C0}"
  else st="$(dot warn) ${C_WARN}выключен${C0}"; fi
  box_top
  box_line "${C_MUT}$(padr "ufw" 11)${C0}$st"
  box_line "${C_MUT}$(padr "SSH" 11)${C0}$(ssh_ports)"
  local np; np=$(local_node_port 2>/dev/null) && box_line "${C_MUT}$(padr "Нода" 11)${C0}порт $np"
  box_bottom
  if command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q '^Status: active'; then
    section "ПРАВИЛА"; fw_rules
  fi
}

fw_setup() {
  local sshp np panel_ip ans l port proto proc keep=() extra x
  sshp=$(ssh_ports); np=$(local_node_port 2>/dev/null)

  section "СЕЙЧАС СЛУШАЮТ СНАРУЖИ"
  while read -r port proc; do
    [[ -z "$port" ]] && continue
    printf '   %-12s %s\n' "$port" "$proc"
  done < <(public_listeners)

  # что оставим открытым
  for x in $sshp; do keep+=("$x/tcp|SSH"); done
  keep+=("80/tcp|HTTP" "443/tcp|HTTPS")
  # порты Xray на ноде (кроме порта управления ноды) — без них клиенты не подключатся
  while read -r port proc; do
    [[ "$proc" =~ ^(xray|rw-core|remnanode|node)$ ]] || continue
    [[ "${port%/*}" == "$np" ]] && continue
    [[ " ${keep[*]} " == *" ${port}|"* ]] || keep+=("$port|Xray")
  done < <(public_listeners)

  section "ПЛАН"
  echo "   Входящие по умолчанию: ${C_ERR}запрещены${C0}, исходящие: разрешены"
  for x in "${keep[@]}"; do printf '   %s✔%s %-12s %s\n' "$C_OK" "$C0" "${x%%|*}" "${x#*|}"; done

  if [[ -n "$np" ]]; then
    echo
    info "На этом сервере нода, порт управления ${CB}$np${C0}."
    [[ -f "$RW_DIR/.env" ]] && echo "   Панель на этом же сервере — разрешу порт $np для Docker-сетей." \
                            || { ask "IP панели, с которого разрешить порт $np (Enter — для всех)"; read -r panel_ip
                                 [[ -z "$panel_ip" ]] && panel_ip=any; }
  fi
  echo
  ask "Дополнительные порты через пробел (например 8443/tcp 2053/udp) или Enter"; read -r extra

  echo; yel "SSH-порт(ы) $sshp останутся открытыми — доступ к серверу не потеряешь."
  ask "Включить firewall? [y/N]"; read -r ans; [[ "$ans" =~ ^[Yy]$ ]] || { echo "  Отменено."; return $RP_CANCEL; }

  command -v ufw >/dev/null || { info "Устанавливаю ufw..."; pkg_install ufw || { fail "ufw не установился" apt "$PKG_LOG"; return 1; }; }
  sed -i 's/^IPV6=.*/IPV6=yes/' /etc/default/ufw 2>/dev/null

  # сначала SSH — на случай, если что-то пойдёт не так
  for x in $sshp; do ufw allow "$x/tcp" comment 'SSH' >/dev/null; done
  ufw default deny incoming >/dev/null; ufw default allow outgoing >/dev/null
  for x in "${keep[@]}"; do ufw allow "${x%%|*}" comment "${x#*|}" >/dev/null; done
  for x in $extra; do [[ "$x" =~ ^[0-9]+(:[0-9]+)?(/(tcp|udp))?$ ]] && ufw allow "$x" comment 'RemnaPilot' >/dev/null; done
  if [[ -n "$np" ]]; then
    if [[ "$panel_ip" == any ]]; then ufw allow "$np/tcp" comment 'Remnawave node' >/dev/null
    elif [[ -n "$panel_ip" ]]; then ufw allow from "$panel_ip" to any port "$np" proto tcp comment 'Remnawave panel' >/dev/null
    elif [[ -f "$RW_DIR/.env" ]]; then
      ufw allow from 172.16.0.0/12 to any port "$np" proto tcp comment 'Remnawave panel (docker)' >/dev/null
      ufw allow from 127.0.0.1 to any port "$np" proto tcp >/dev/null
    fi
  fi
  ufw --force enable >/dev/null && green "✔ Firewall включён"
  jlog INFO "Firewall: открыто ${keep[*]%%|*} $extra; нода ${np:-—} ${panel_ip:+только с $panel_ip}"

  if docker ps --format '{{.Ports}}' 2>/dev/null | grep -qE '0\.0\.0\.0:[0-9]+'; then
    yel "⚠ Порты, опубликованные Docker (ports: в compose), ufw НЕ закрывает — Docker обходит его."
    yel "  Проверь их в «Безопасность» → там же можно привязать их к 127.0.0.1."
  fi
}

fw_port() { # allow|deny
  local p from
  ask "Порт (например 8443 или 2053/udp)"; read -r p
  [[ "$p" =~ ^[0-9]+(:[0-9]+)?(/(tcp|udp))?$ ]] || { err "некорректный порт"; return 1; }
  if [[ "$1" == allow ]]; then
    ask "Только с IP (Enter — для всех)"; read -r from
    local pt="${p%/*}" pr=""; [[ "$p" == */* ]] && pr="${p#*/}"
    if [[ -n "$from" ]]; then ufw allow from "$from" to any port "$pt" ${pr:+proto "$pr"} >/dev/null
    else ufw allow "$p" >/dev/null; fi
    green "✔ Открыт $p${from:+ для $from}"; jlog INFO "Firewall: открыт $p${from:+ для $from}"
  else
    if [[ " $(ssh_ports) " == *" ${p%/*} "* ]]; then yel "Это порт SSH — не закрываю, иначе потеряешь доступ."; return 1; fi
    ufw delete allow "$p" >/dev/null 2>&1 || ufw delete allow "${p%/*}" >/dev/null 2>&1
    green "✔ Закрыт $p"; jlog INFO "Firewall: закрыт $p"
  fi
}

firewall_menu() {
  local c a
  while true; do
    screen "Firewall"; echo
    fw_status_box
    section "ДЕЙСТВИЯ"
    item 1 "Настроить одной кнопкой" "SSH · 80 · 443 · нода"
    item 2 "Открыть порт"
    item 3 "Закрыть порт"
    item 4 "Выключить firewall"
    item 5 "Список правил" "порт · откуда · для чего"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Firewall: настройка" fw_setup; pause ;;
      2) command -v ufw >/dev/null && run_action "Firewall: открыть порт" fw_port allow; pause ;;
      3) command -v ufw >/dev/null && run_action "Firewall: закрыть порт" fw_port deny; pause ;;
      4) ufw disable >/dev/null && { yel "Firewall выключен. Включить снова: пункт 1"; jlog INFO "Firewall выключен"; }; pause ;;
      5) section "ПРАВИЛА FIREWALL"; fw_rules; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- защита SSH ----------
SSHD_DROPIN="/etc/ssh/sshd_config.d/00-remnapilot.conf"

sshd_set() { # ключ значение — в свой drop-in (или в основной конфиг, если Include нет)
  local k="$1" v="$2" f="$SSHD_DROPIN"
  if ! grep -qiE '^\s*Include\s+/etc/ssh/sshd_config\.d/' /etc/ssh/sshd_config 2>/dev/null; then f=/etc/ssh/sshd_config; fi
  mkdir -p "$(dirname "$f")"; touch "$f"
  if grep -qiE "^\s*$k\s" "$f"; then K="$k" V="$v" perl -pi -e 's/^\s*\Q$ENV{K}\E\s.*/$ENV{K} $ENV{V}/i' "$f"
  elif [[ "$f" == /etc/ssh/sshd_config ]]; then
    K="$k" perl -pi -e 's/^(\s*\Q$ENV{K}\E\s)/#$1/i' "$f"; printf '%s %s\n' "$k" "$v" >> "$f"
  else printf '%s %s\n' "$k" "$v" >> "$f"; fi
}

sshd_reload() {
  sshd -t 2>/tmp/rp-sshd.err || { red "✖ Ошибка в конфиге SSH:"; sed 's/^/    /' /tmp/rp-sshd.err; return 1; }
  systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || systemctl restart ssh 2>/dev/null || systemctl restart sshd
}

ssh_has_keys() { # есть ли ключи у root и у пользователя sudo
  local f
  for f in /root/.ssh/authorized_keys ${SUDO_USER:+/home/$SUDO_USER/.ssh/authorized_keys}; do
    [[ -s "$f" ]] && grep -qE '^(ssh-|ecdsa-|sk-)' "$f" && return 0
  done
  return 1
}

ssh_status_box() {
  local pa rl f2b
  pa=$(sshd -T 2>/dev/null | awk '$1=="passwordauthentication"{print $2}')
  rl=$(sshd -T 2>/dev/null | awk '$1=="permitrootlogin"{print $2}')
  if systemctl is-active fail2ban >/dev/null 2>&1; then
    f2b="$(dot ok) ${C_OK}работает${C0}  ${C_MUT}забанено: $(fail2ban-client status sshd 2>/dev/null | awk -F: '/Currently banned/{gsub(/ /,"",$2); print $2}')${C0}"
  else f2b="$(dot off) ${C_MUT}не установлен${C0}"; fi
  box_top
  box_line "${C_MUT}$(padr "Порт" 11)${C0}$(ssh_ports)"
  box_line "${C_MUT}$(padr "Пароль" 11)${C0}$( [[ "$pa" == no ]] && echo "$(dot ok) ${C_OK}вход по паролю выключен${C0}" || echo "$(dot warn) ${C_WARN}вход по паролю включён${C0}")"
  box_line "${C_MUT}$(padr "root" 11)${C0}${rl:-?}"
  box_line "${C_MUT}$(padr "Ключи" 11)${C0}$(ssh_has_keys && echo "$(dot ok) есть" || echo "$(dot warn) ${C_WARN}нет authorized_keys${C0}")"
  box_line "${C_MUT}$(padr "fail2ban" 11)${C0}$f2b"
  box_bottom
}

ssh_change_port() {
  local old new ans
  old=$(ssh_ports); old="${old%% *}"
  new=$(( (RANDOM % 40000) + 20000 ))
  ask "Новый порт SSH [$new]"; read -r ans; new="${ans:-$new}"
  [[ "$new" =~ ^[0-9]+$ ]] && (( new >= 1024 && new <= 65535 )) || { err "порт должен быть 1024–65535"; return 1; }
  port_busy "$new" && { err "порт $new уже занят"; return 1; }

  # firewall: открыть новый порт ДО перезапуска SSH
  if command -v ufw >/dev/null && ufw status | grep -q '^Status: active'; then ufw allow "$new/tcp" comment 'SSH' >/dev/null; fi
  if command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then firewall-cmd --permanent --add-port="$new/tcp" >/dev/null; firewall-cmd --reload >/dev/null; fi
  command -v semanage >/dev/null && semanage port -a -t ssh_port_t -p tcp "$new" 2>/dev/null

  sshd_set Port "$new"
  # Ubuntu 22.10+: SSH запускается через ssh.socket, порт задаётся там
  if systemctl is-active ssh.socket >/dev/null 2>&1; then
    mkdir -p /etc/systemd/system/ssh.socket.d
    printf '[Socket]\nListenStream=\nListenStream=0.0.0.0:%s\nListenStream=[::]:%s\n' "$new" "$new" > /etc/systemd/system/ssh.socket.d/00-remnapilot.conf
    systemctl daemon-reload; sshd -t || { red "✖ Ошибка конфига SSH"; return 1; }
    systemctl restart ssh.socket
  else
    sshd_reload || return 1
    systemctl restart ssh 2>/dev/null || systemctl restart sshd
  fi
  sleep 1
  if ! port_busy "$new"; then
    red "✖ SSH не слушает порт $new — возвращаю $old"; ssh_revert_port "$old"
    command -v ufw >/dev/null && ufw delete allow "$new/tcp" >/dev/null 2>&1
    return 1
  fi

  green "✔ SSH теперь на порту $new (старый $old пока тоже открыт в firewall)"
  yel "Не закрывай это окно! Открой НОВОЕ подключение:  ssh -p $new root@$(curl -4 -s --max-time 5 https://ifconfig.me)"
  ask "Получилось подключиться на новом порту? [y/N]"; read -r ans
  if [[ "$ans" =~ ^[Yy]$ ]]; then
    command -v ufw >/dev/null && ufw delete allow "$old/tcp" >/dev/null 2>&1
    green "✔ Готово. Старый порт $old закрыт."; jlog INFO "SSH: порт $old → $new"
  else
    ssh_revert_port "$old"
    command -v ufw >/dev/null && ufw delete allow "$new/tcp" >/dev/null 2>&1
    yel "Вернул порт $old."
  fi
}

ssh_revert_port() {
  sshd_set Port "$1"
  rm -f /etc/systemd/system/ssh.socket.d/00-remnapilot.conf
  if systemctl is-active ssh.socket >/dev/null 2>&1; then systemctl daemon-reload; systemctl restart ssh.socket
  else sshd_reload; systemctl restart ssh 2>/dev/null || systemctl restart sshd; fi
}

ssh_fail2ban() {
  local ports; ports=$(ssh_ports | tr ' ' ',' | sed 's/,$//')
  command -v fail2ban-client >/dev/null || { info "Устанавливаю fail2ban..."; pkg_install fail2ban || { fail "fail2ban не установился" apt "$PKG_LOG"; return 1; }; }
  local backend=auto; command -v journalctl >/dev/null && [[ ! -f /var/log/auth.log ]] && backend=systemd
  cat > /etc/fail2ban/jail.d/remnapilot.local <<EOF
# RemnaPilot
[sshd]
enabled  = true
port     = $ports
backend  = $backend
maxretry = 5
findtime = 10m
bantime  = 1h
bantime.increment = true
bantime.maxtime   = 1w
ignoreip = 127.0.0.1/8 ::1
EOF
  systemctl enable --now fail2ban >/dev/null 2>&1; systemctl restart fail2ban
  sleep 2
  if fail2ban-client status sshd >/dev/null 2>&1; then
    green "✔ fail2ban защищает SSH (порт $ports): 5 ошибок за 10 минут → бан на 1 час, повторно — дольше."
    jlog INFO "fail2ban включён для SSH ($ports)"
  else red "✖ fail2ban не запустился:"; journalctl -u fail2ban -n 10 --no-pager 2>/dev/null | sed 's/^/    /'; return 1; fi
}

ssh_disable_password() {
  local ans
  if ! ssh_has_keys; then
    red "✖ На сервере нет ни одного SSH-ключа (authorized_keys)."
    echo "  Если выключить пароль сейчас — ты потеряешь доступ. Сначала добавь свой ключ:"
    echo "  на своём компьютере:  ssh-copy-id -p $(ssh_ports | awk '{print $1}') root@$(curl -4 -s --max-time 5 https://ifconfig.me)"
    return 1
  fi
  yel "Убедись, что ТЫ СЕЙЧАС вошёл по ключу, а не по паролю."
  ask "Выключить вход по паролю? [y/N]"; read -r ans; [[ "$ans" =~ ^[Yy]$ ]] || return 0
  sshd_set PasswordAuthentication no
  sshd_set KbdInteractiveAuthentication no
  sshd_set PermitRootLogin prohibit-password
  sshd_reload || return 1
  green "✔ Вход по паролю выключен, root — только по ключу."
  yel "Проверь в новом окне, что вход по ключу работает, прежде чем закрывать это."
  jlog INFO "SSH: вход по паролю выключен"
}

ssh_enable_password() {
  sshd_set PasswordAuthentication yes; sshd_set KbdInteractiveAuthentication yes
  sshd_reload && { yel "Вход по паролю снова включён."; jlog INFO "SSH: вход по паролю включён"; }
}

ssh_menu() {
  local c
  while true; do
    screen "Защита SSH"; echo
    ssh_status_box
    section "ДЕЙСТВИЯ"
    item 1 "Сменить порт SSH" "с проверкой, без риска потерять доступ"
    item 2 "Установить fail2ban" "бан за перебор паролей"
    item 3 "Выключить вход по паролю" "только по ключу"
    item 4 "Включить вход по паролю обратно"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "SSH: смена порта" ssh_change_port; pause ;;
      2) run_action "SSH: fail2ban" ssh_fail2ban; pause ;;
      3) run_action "SSH: выключить пароль" ssh_disable_password; pause ;;
      4) run_action "SSH: включить пароль" ssh_enable_password; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- BBR и тюнинг сети ----------
SYSCTL_FILE="/etc/sysctl.d/99-remnapilot.conf"

net_status_box() {
  local cc qd kv
  cc=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null); qd=$(sysctl -n net.core.default_qdisc 2>/dev/null)
  kv=$(uname -r)
  box_top
  box_line "${C_MUT}$(padr "Алгоритм" 11)${C0}$( [[ "$cc" == bbr* ]] && echo "$(dot ok) ${C_OK}$cc${C0}" || echo "$(dot warn) ${C_WARN}$cc${C0}  ${C_MUT}(BBR выключен)${C0}")"
  box_line "${C_MUT}$(padr "Очередь" 11)${C0}$qd"
  box_line "${C_MUT}$(padr "Ядро" 11)${C0}$kv"
  box_line "${C_MUT}$(padr "Тюнинг" 11)${C0}$( [[ -f "$SYSCTL_FILE" ]] && echo "$(dot ok) применён" || echo "$(dot off) ${C_MUT}нет${C0}")"
  box_bottom
}

net_enable() {
  local major minor ans
  IFS=. read -r major minor _ <<< "$(uname -r)"
  if (( major < 4 || (major == 4 && minor < 9) )); then red "✖ BBR нужен Linux 4.9+, а здесь $(uname -r)"; return 1; fi
  modprobe tcp_bbr 2>/dev/null
  section "ЧТО ВКЛЮЧУ"
  cat <<'EOF'
   • BBR + fq — быстрее на каналах с потерями и большим пингом
   • большие TCP-буферы — скорость на дальних маршрутах
   • TCP Fast Open, MTU probing, без «медленного старта» после простоя
   • больше соединений и открытых файлов — для множества клиентов
EOF
  cat > "$SYSCTL_FILE" <<'EOF'
# RemnaPilot — тюнинг сети для VPN
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.core.rmem_max = 67108864
net.core.wmem_max = 67108864
net.core.rmem_default = 1048576
net.core.wmem_default = 1048576
net.ipv4.tcp_rmem = 4096 87380 67108864
net.ipv4.tcp_wmem = 4096 65536 67108864
net.ipv4.tcp_fastopen = 3
net.ipv4.tcp_mtu_probing = 1
net.ipv4.tcp_slow_start_after_idle = 0
net.ipv4.tcp_notsent_lowat = 16384
net.ipv4.tcp_fin_timeout = 15
net.ipv4.tcp_keepalive_time = 600
net.ipv4.tcp_max_syn_backlog = 8192
net.ipv4.tcp_max_tw_buckets = 262144
net.ipv4.ip_local_port_range = 10240 65535
net.core.somaxconn = 65535
net.core.netdev_max_backlog = 16384
fs.file-max = 2097152
EOF
  echo tcp_bbr > /etc/modules-load.d/remnapilot-bbr.conf 2>/dev/null
  if ! grep -q 'RemnaPilot' /etc/security/limits.conf 2>/dev/null; then
    printf '# RemnaPilot\n* soft nofile 1048576\n* hard nofile 1048576\nroot soft nofile 1048576\nroot hard nofile 1048576\n' >> /etc/security/limits.conf
  fi
  sysctl --system >/dev/null 2>&1
  if [[ "$(sysctl -n net.ipv4.tcp_congestion_control)" == bbr ]]; then
    green "✔ BBR включён, тюнинг применён. Перезагрузка не нужна."; jlog INFO "Сеть: BBR и тюнинг включены"
  else
    red "✖ BBR не включился (ядро без модуля tcp_bbr?)"; return 1
  fi
}

net_disable() {
  rm -f "$SYSCTL_FILE" /etc/modules-load.d/remnapilot-bbr.conf
  sysctl -w net.ipv4.tcp_congestion_control=cubic >/dev/null 2>&1
  sysctl -w net.core.default_qdisc=fq_codel >/dev/null 2>&1
  sysctl --system >/dev/null 2>&1
  yel "Тюнинг убран, алгоритм — cubic. Остальные параметры вернутся к умолчаниям после перезагрузки."
  jlog INFO "Сеть: тюнинг выключен"
}

net_menu() {
  local c
  while true; do
    screen "Ускорение сети"; echo
    net_status_box
    section "ДЕЙСТВИЯ"
    item 1 "Включить BBR и тюнинг"
    item 2 "Вернуть как было"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Сеть: BBR" net_enable; pause ;;
      2) run_action "Сеть: откат тюнинга" net_disable; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- очистка ----------
disk_free_mb() { df -Pm / | awk 'NR==2{print $4}'; }

cleanup_status() {
  local used total pct
  read -r total used pct < <(df -Ph / | awk 'NR==2{print $2, $3, $5}')
  box_top
  box_line "${C_MUT}$(padr "Диск /" 11)${C0}занято $used из $total ($pct)"
  if command -v docker >/dev/null; then
    box_line "${C_MUT}$(padr "Образы" 11)${C0}$(docker system df --format '{{.Type}} {{.Size}} {{.Reclaimable}}' 2>/dev/null | awk '$1=="Images"{print $2", можно освободить "$3}')"
    local lg="" ids lps; ids=$(docker ps -aq 2>/dev/null)
    [[ -n "$ids" ]] && lps=$(docker inspect --format '{{.LogPath}}' $ids 2>/dev/null | grep -v '^$')
    [[ -n "$lps" ]] && lg=$(du -ch $lps 2>/dev/null | tail -1 | cut -f1)
    box_line "${C_MUT}$(padr "Логи Docker" 11)${C0}${lg:-0}"
  fi
  box_line "${C_MUT}$(padr "Журнал ОС" 11)${C0}$(journalctl --disk-usage 2>/dev/null | grep -oE '[0-9.]+[KMGT]' | tail -1)"
  [[ -d /var/log/remnanode ]] && box_line "${C_MUT}$(padr "Логи ноды" 11)${C0}$(du -sh /var/log/remnanode 2>/dev/null | cut -f1)"
  [[ -d "$RW_DIR/backups" ]] && box_line "${C_MUT}$(padr "Бэкапы" 11)${C0}$(du -sh "$RW_DIR/backups" 2>/dev/null | cut -f1)  ${C_MUT}($(ls "$RW_DIR"/backups/*.sql.gz 2>/dev/null | wc -l) дампов)${C0}"
  box_bottom
}

cleanup_run() {
  local before after ans keep=10 f c lp
  before=$(disk_free_mb)
  section "ЧТО ОЧИЩУ"
  cat <<'EOF'
   • неиспользуемые Docker-образы без тега и кэш сборки
     (образы для отката обновления сохраняются)
   • логи контейнеров больше 50 МБ — обрежу
   • журнал ОС (journald) — до 200 МБ
   • кэш пакетов apt
   • логи ноды старше 7 дней
   • старые бэкапы — оставлю последние N
EOF
  ask "Сколько последних бэкапов базы оставить? [$keep]"; read -r ans; [[ "$ans" =~ ^[0-9]+$ ]] && keep="$ans"
  ask "Начать? [y/N]"; read -r ans; [[ "$ans" =~ ^[Yy]$ ]] || return 0

  if command -v docker >/dev/null; then
    docker image prune -f >/dev/null 2>&1; docker builder prune -f >/dev/null 2>&1
    for c in $(docker ps -aq 2>/dev/null); do
      lp=$(docker inspect --format '{{.LogPath}}' "$c" 2>/dev/null)
      [[ -f "$lp" ]] && (( $(stat -c %s "$lp") > 52428800 )) && truncate -s 0 "$lp"
    done
    green "✔ Docker почищен"
  fi
  command -v journalctl >/dev/null && journalctl --vacuum-size=200M >/dev/null 2>&1 && green "✔ Журнал ОС ужат до 200 МБ"
  command -v apt-get >/dev/null && apt-get clean >/dev/null 2>&1 && green "✔ Кэш apt очищен"
  if [[ -d /var/log/remnanode ]]; then
    find /var/log/remnanode -type f -mtime +7 -delete 2>/dev/null
    for f in /var/log/remnanode/*.log; do [[ -f "$f" ]] && (( $(stat -c %s "$f") > 104857600 )) && truncate -s 0 "$f"; done
    green "✔ Логи ноды почищены"
  fi
  if [[ -d "$RW_DIR/backups" ]]; then
    ls -1t "$RW_DIR"/backups/db-*.sql.gz 2>/dev/null | tail -n +$((keep + 1)) | while read -r f; do rm -f "$f" "${f%.sql.gz}.env"; done
    ls -1t "$RW_DIR"/backups/update-*.log 2>/dev/null | tail -n +21 | xargs -r rm -f
    ls -1t "$RW_DIR"/.env.bak-* 2>/dev/null | tail -n +6 | xargs -r rm -f
    ls -1dt "$RW_DIR"/backup-domain-* 2>/dev/null | tail -n +$((keep + 1)) | xargs -r rm -rf
    green "✔ Оставлено последних бэкапов: $keep"
  fi
  after=$(disk_free_mb)
  green "✔ Освобождено: $(( after - before )) МБ"
  jlog INFO "Очистка: освобождено $(( after - before )) МБ"
}

cleanup_autolimits() { # ограничить рост логов навсегда
  local ans
  section "ЧТО НАСТРОЮ"
  echo "   • Docker: логи каждого контейнера не больше 3 × 50 МБ"
  echo "   • logrotate для /var/log/remnanode: каждый день, хранить 7 дней, сжимать"
  echo "   • journald: не больше 300 МБ"
  yel "Для лимита логов Docker нужен перезапуск Docker — VPN прервётся на ~10 секунд."
  ask "Применить? [y/N]"; read -r ans; [[ "$ans" =~ ^[Yy]$ ]] || return 0

  cat > /etc/logrotate.d/remnanode <<'EOF'
/var/log/remnanode/*.log {
    daily
    rotate 7
    maxsize 100M
    missingok
    notifempty
    compress
    delaycompress
    copytruncate
}
EOF
  mkdir -p /etc/systemd/journald.conf.d
  printf '[Journal]\nSystemMaxUse=300M\n' > /etc/systemd/journald.conf.d/remnapilot.conf
  systemctl restart systemd-journald 2>/dev/null

  if command -v docker >/dev/null; then
    local dj=/etc/docker/daemon.json
    mkdir -p /etc/docker; [[ -s "$dj" ]] && cp -a "$dj" "$dj.bak-$(date +%s)" || echo '{}' > "$dj"
    if command -v python3 >/dev/null; then
      python3 - "$dj" <<'PY'
import json,sys
p=sys.argv[1]
try: d=json.load(open(p))
except Exception: d={}
d["log-driver"]="json-file"; d.setdefault("log-opts",{}).update({"max-size":"50m","max-file":"3"})
json.dump(d,open(p,"w"),indent=2)
PY
    elif [[ "$(tr -d ' \n\t' < "$dj")" == "{}" ]]; then
      printf '{\n  "log-driver": "json-file",\n  "log-opts": { "max-size": "50m", "max-file": "3" }\n}\n' > "$dj"
    elif ! grep -q '"log-opts"' "$dj"; then
      yel "⚠ $dj: там уже есть настройки, а python3 нет — добавь вручную: \"log-opts\": {\"max-size\": \"50m\", \"max-file\": \"3\"}"
    fi
    systemctl restart docker && green "✔ Лимит логов Docker применён (для контейнеров, созданных заново — «Пересоздать контейнеры»)"
  fi
  green "✔ logrotate и лимит journald настроены"
  jlog INFO "Очистка: лимиты логов настроены"
}

cleanup_menu() {
  local c
  while true; do
    screen "Очистка диска"; echo
    cleanup_status
    section "ДЕЙСТВИЯ"
    item 1 "Очистить сейчас"
    item 2 "Ограничить рост логов навсегда" "logrotate · Docker · journald"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Очистка диска" cleanup_run; pause ;;
      2) run_action "Лимиты логов" cleanup_autolimits; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- перенос панели ----------
mig_back() { # перенос не удался — снова запустить панель здесь
  local c; for c in "$@"; do docker start "$c" >/dev/null 2>&1; done
  yel "  Панель здесь запущена обратно — всё работает как до переноса."
}

migrate_panel() {
  local host port ans dump newip oldip stop_old=1 sshc
  need_panel || return 1
  section "КАК ЭТО РАБОТАЕТ"
  cat <<'EOF'
   1. Проверю новый сервер, при необходимости поставлю Docker
   2. Остановлю панель здесь и сделаю свежий бэкап базы
   3. Скопирую /opt/remnawave (конфиги, сертификаты, .env) и дамп
   4. На новом сервере: подниму базу, восстановлю дамп, запущу панель
   5. Разрешу IP новой панели на нодах (если они в списке)
   6. Подскажу, какие DNS-записи поменять
   Старая панель останется (остановленной) — можно вернуться.
EOF
  ask "Новый сервер (user@IP или домен, по умолчанию root@)"; read -r host
  [[ -n "$host" ]] || return 0; [[ "$host" == *@* ]] || host="root@$host"
  ask "SSH-порт [22]"; read -r port; port="${port:-22}"
  sshc=(ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 -p "$port" "$host")

  [[ "${host%%@*}" == root ]] || { fail "Нужен вход под root на новом сервере"; todo "укажи адрес как root@IP"; return 1; }
  info "Проверяю подключение..."
  local out; out=$("${sshc[@]}" -o BatchMode=yes 'echo ok' 2>&1 </dev/null)
  if [[ "$out" != *ok* ]]; then
    if grep -qiE 'Permission denied \(' <<< "$out"; then
      yel "Ключа на новом сервере ещё нет. Сейчас попрошу пароль root один раз и добавлю ключ."
      [[ -f "$HOME/.ssh/id_ed25519" ]] || ssh-keygen -t ed25519 -N "" -f "$HOME/.ssh/id_ed25519" -q
      out=$(ssh-copy-id -i "$HOME/.ssh/id_ed25519.pub" -p "$port" -o StrictHostKeyChecking=accept-new "$host" 2>&1 | tee /dev/stderr) \
        || { fail "Нет доступа к $host" ssh "$out"; return 1; }
    else fail "Нет связи с $host" ssh "$out"; return 1; fi
  fi
  if "${sshc[@]}" "test -f /opt/remnawave/.env"; then
    yel "⚠ На новом сервере уже есть /opt/remnawave — он будет перезаписан."
  fi
  newip=$("${sshc[@]}" 'curl -4 -s --max-time 5 https://ifconfig.me' 2>/dev/null); newip="${newip:-${host#*@}}"
  oldip=$(curl -4 -s --max-time 5 https://ifconfig.me)

  section "ИТОГ"
  echo "   Откуда: $oldip ($RW_DIR)"
  echo "   Куда:   $newip ($host)"
  yel "   Панель здесь будет остановлена на время переноса (подписки и ноды продолжат работать)."
  ask "Начать перенос? [y/N]"; read -r ans; [[ "$ans" =~ ^[Yy]$ ]] || return 0
  jlog INFO "Перенос панели: $oldip → $newip"

  steps 5
  step "Готовлю новый сервер (Docker)"
  out=$("${sshc[@]}" 'command -v docker >/dev/null || curl -fsSL https://get.docker.com | sh 2>&1 | tail -20; docker compose version' 2>&1) \
    || { fail "Docker не установился на новом сервере" docker "$out"; todo "поставь вручную: curl -fsSL https://get.docker.com | sh"; steps_done; return 1; }

  step "Останавливаю панель здесь и делаю бэкап"
  local cts=(); mapfile -t cts < <(app_containers)
  for c in "${cts[@]}"; do docker stop "$c" >/dev/null 2>&1; done
  backup_db migrate || { for c in "${cts[@]}"; do docker start "$c" >/dev/null; done; red "✖ Перенос отменён — без свежего бэкапа переносить нельзя, панель запущена обратно"; steps_done; return 1; }
  dump=$(ls -1t "$RW_DIR"/backups/db-*-migrate.sql.gz | head -1)

  step "Копирую файлы ($(du -sh --exclude='backup-domain-*' --exclude='backups' "$RW_DIR" 2>/dev/null | cut -f1)) и дамп"
  tar -C "$RW_DIR" --exclude='./backup-domain-*' --exclude='./backups' --exclude='./data' --exclude='./db' \
      --exclude='./db-data' --exclude='./pgdata' --exclude='./postgres*' -czf - . \
    | "${sshc[@]}" "mkdir -p /opt/remnawave/backups && tar -xzf - -C /opt/remnawave" 2>"$RW_DIR/.migrate.err" \
    || { fail "Файлы не скопировались" ssh "$(cat "$RW_DIR/.migrate.err")"; mig_back "${cts[@]}"; steps_done; return 1; }
  scp -q -P "$port" -o StrictHostKeyChecking=accept-new "$dump" "$host:/opt/remnawave/backups/" 2>"$RW_DIR/.migrate.err" \
    || { fail "Дамп не скопировался" ssh "$(cat "$RW_DIR/.migrate.err")"; mig_back "${cts[@]}"; steps_done; return 1; }
  rm -f "$RW_DIR/.migrate.err"
  [[ -s "$NODES_FILE" ]] && "${sshc[@]}" "mkdir -p /etc/rw" && scp -q -P "$port" "$NODES_FILE" "$host:$NODES_FILE"
  local me; me=$(readlink -f "$0"); [[ -f "$me" ]] && scp -q -P "$port" "$me" "$host:/usr/local/bin/rw"

  step "Запускаю базу и восстанавливаю данные на новом сервере"
  db_info >/dev/null 2>&1
  out=$("${sshc[@]}" "DUMP='/opt/remnawave/backups/$(basename "$dump")' DBU='$DB_USER' DBN='$DB_NAME' DBH='$DB_HOST' bash -s" 2>&1 <<'EOS'

set -e
cd /opt/remnawave
svc=$(docker compose config --services | grep -iE 'db|postgres' | head -1)
docker compose up -d "$svc" >/dev/null 2>&1
ct=$(docker compose ps -q "$svc")
for i in $(seq 1 30); do docker exec "$ct" pg_isready -U "$DBU" >/dev/null 2>&1 && break; sleep 2; done
gzip -cd "$DUMP" | docker exec -i "$ct" psql -q -U "$DBU" -d "$DBN" -v ON_ERROR_STOP=1 --single-transaction >/dev/null
docker compose up -d >/dev/null 2>&1
for f in $(find /opt/remnawave -mindepth 2 -maxdepth 2 \( -name docker-compose.yml -o -name compose.yml \)); do (cd "$(dirname "$f")" && docker compose up -d >/dev/null 2>&1); done
sleep 10
docker ps --format '  {{.Names}}\t{{.Status}}' | grep -i remna
EOS
) || { fail "Панель не запустилась на новом сервере"; why_first "$out" docker db container
       mig_back "${cts[@]}"; steps_done; return 1; }
  printf '%s\n' "$out"
  green "✔ Панель запущена на $newip"
  # старая панель не должна сама подняться после перезагрузки и спорить с новой за ноды
  for c in "${cts[@]}"; do docker update --restart=no "$c" >/dev/null 2>&1; done

  step "Разрешаю новый IP панели на нодах"
  if [[ -s "$NODES_FILE" ]]; then
    local lines=() nm h p np
    mapfile -t lines < "$NODES_FILE"
    for l in "${lines[@]}"; do
      read -r nm h p <<< "$l"
      if ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10 -p "$p" "$h" \
          "command -v ufw >/dev/null || exit 0; np=\$(grep -oE 'NODE_PORT[=:][[:space:]]*\"?[0-9]+' /opt/remnanode/docker-compose.yml 2>/dev/null | grep -oE '[0-9]+\$'); [ -n \"\$np\" ] && ufw allow from $newip to any port \$np proto tcp comment 'Remnawave panel' >/dev/null" </dev/null 2>/dev/null
      then green "  ✔ $nm: доступ для $newip открыт"; else yel "  ⚠ $nm: не удалось — разреши $newip к порту ноды вручную"; fi
    done
  else
    echo "  Список нод пуст. Если на нодах firewall пускает только старый IP панели — разреши $newip к порту ноды."
  fi

  section "ОСТАЛОСЬ СДЕЛАТЬ ТЕБЕ"
  echo "   1. У регистратора домена поменяй A-записи на $newip:"
  printf '      %s\n' "$(detect_old)" $( s=$(sub_host); [[ -n "$s" && "$s" != "$(detect_old)" ]] && echo "$s" )
  echo "   2. Подожди обновления DNS и открой панель — данные должны быть на месте."
  echo "   3. На новом сервере запусти  rw  → «Сертификаты» → перевыпусти, чтобы заработало автопродление."
  echo "   4. Если всё хорошо — старую панель можно удалить. Если нет — запусти её здесь: Панель → Пересоздать контейнеры."
  jlog OK "Перенос панели на $newip завершён"
  steps_done "Перенос"
}

# ---------- выполнение на нодах: этот сервер / одна нода / все ----------
TARGETS=()

pick_targets() { # $1 = заголовок; заполняет TARGETS: "local" или "имя|user@host|порт"
  local lines=() i n c have_local=0
  node_dir >/dev/null 2>&1 && have_local=1
  [[ -n "${PT_LOCAL:-}" ]] && have_local=1               # для настроек сервера (IPv6, selfsteal) нода здесь не обязательна
  [[ -s "$NODES_FILE" ]] && mapfile -t lines < "$NODES_FILE"
  TARGETS=()
  if (( ! have_local && ${#lines[@]} == 0 )); then
    yel "Нод нет: ни на этом сервере, ни в списке (Установка → Установка и обновление нод → Добавить ноду в список)."; return 1
  fi
  section "${1:-ГДЕ}"
  n=0
  (( have_local )) && { n=$((n+1)); item $n "Этот сервер" "$(hostname)"; }
  for i in "${!lines[@]}"; do n=$((n+1)); read -r nm h p <<< "${lines[$i]}"; item $n "$nm" "$h"; done
  (( ${#lines[@]} )) && item a "Все ноды из списка"
  hr; item 0 "Отмена"
  ask; read -r c
  [[ "$c" == 0 || -z "$c" ]] && return 1
  if [[ "$c" == a || "$c" == а ]]; then
    for i in "${lines[@]}"; do read -r nm h p <<< "$i"; TARGETS+=("$nm|$h|$p"); done
  elif [[ "$c" =~ ^[0-9]+$ ]] && (( c >= 1 && c <= n )); then
    if (( have_local )) && (( c == 1 )); then TARGETS=(local)
    else i=$(( c - 1 - have_local )); read -r nm h p <<< "${lines[$i]}"; TARGETS=("$nm|$h|$p"); fi
  else return 1; fi
}

run_on() { # цель, скрипт (текст) — выполнить локально или по SSH под root
  local t="$1" script="$2" nm h p
  if [[ "$t" == local ]]; then bash -s <<< "$script"; return; fi
  IFS='|' read -r nm h p <<< "$t"
  ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=12 -p "$p" "$h" "$(ssh_target "$h")" <<< "$script"
}

target_name() { [[ "$1" == local ]] && echo "этот сервер" || echo "${1%%|*}"; }

# ---------- geoip / geosite ----------
geo_script() { # $1 = источник (loyal|runet)
  local base
  case "$1" in
    runet) base="https://github.com/runetfreedom/russia-v2ray-rules-dat/releases/latest/download" ;;
    *)     base="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download" ;;
  esac
  cat <<EOF
set -e
d=""; for x in /opt/remnanode /opt/remnawave-node; do [ -d "\$x" ] && d="\$x" && break; done
[ -n "\$d" ] || { echo "RESULT FAIL нет ноды"; exit 1; }
mkdir -p "\$d/geo" && cd "\$d/geo"
for f in geoip.dat geosite.dat; do
  curl -fsSL --max-time 120 -o "\$f.new" "$base/\$f" || { echo "RESULT FAIL не скачался \$f"; exit 1; }
  if curl -fsSL --max-time 20 -o "\$f.sha" "$base/\$f.sha256sum" 2>/dev/null; then
    [ "\$(sha256sum "\$f.new" | cut -d' ' -f1)" = "\$(cut -d' ' -f1 "\$f.sha")" ] || { echo "RESULT FAIL контрольная сумма \$f"; exit 1; }
  fi
  [ "\$(stat -c %s "\$f.new")" -gt 100000 ] || { echo "RESULT FAIL слишком маленький \$f"; exit 1; }
  mv -f "\$f.new" "\$f"; rm -f "\$f.sha"
done
c=\$(ls "\$d"/docker-compose.yml "\$d"/docker-compose.yaml "\$d"/compose.yml "\$d"/compose.yaml 2>/dev/null | head -1)
[ -n "\$c" ] || { echo "RESULT FAIL нет docker-compose ноды"; exit 1; }
if ! grep -q '/usr/local/share/xray/geoip.dat' "\$c"; then
  cp -a "\$c" "\$c.bak-\$(date +%s)"
  # добавить volumes к сервису remnanode
  if grep -qE '^[[:space:]]+volumes:' "\$c"; then
    sed -i -E '0,/^([[:space:]]+)volumes:[[:space:]]*\$/s##&\n\1  - ./geo/geoip.dat:/usr/local/share/xray/geoip.dat:ro\n\1  - ./geo/geosite.dat:/usr/local/share/xray/geosite.dat:ro#' "\$c"
  else
    ind=\$(grep -m1 -E '^[[:space:]]+image:' "\$c" | sed -E 's/image:.*//')
    sed -i -E "0,/^[[:space:]]+image:.*\$/s##&\n\${ind}volumes:\n\${ind}  - ./geo/geoip.dat:/usr/local/share/xray/geoip.dat:ro\n\${ind}  - ./geo/geosite.dat:/usr/local/share/xray/geosite.dat:ro#" "\$c"
  fi
  (cd "\$d" && docker compose up -d >/dev/null 2>&1) || true
else
  docker restart remnanode >/dev/null 2>&1 || true
fi
sleep 3
st=\$(docker ps --filter name=remnanode --format '{{.Status}}')
echo "RESULT OK \$(du -h geoip.dat | cut -f1) / \$(du -h geosite.dat | cut -f1) · \$st"
EOF
}

geo_cron_line() { echo "17 4 * * 1 root bash $RP_SELF --geo-update-local $1 >/var/log/remnapilot-geo.log 2>&1"; }

geo_update() {
  local src c t out
  section "ИСТОЧНИК"
  item 1 "Loyalsoldier" "v2ray-rules-dat — мировой, самый популярный"
  item 2 "runetfreedom" "russia-v2ray-rules-dat — с ru-blocked для РФ"
  hr; item 0 "Отмена"
  ask; read -r c
  case "$c" in 1) src=loyal ;; 2) src=runet ;; *) return 0 ;; esac
  pick_targets "КУДА" || return 0
  echo
  for t in "${TARGETS[@]}"; do
    info "$(target_name "$t")..."
    out=$(run_on "$t" "$(geo_script "$src")" 2>&1)
    if grep -q '^RESULT OK' <<< "$out"; then green "  ✔ $(grep '^RESULT OK' <<< "$out" | cut -d' ' -f3-)"
    else red "  ✖ $(grep '^RESULT' <<< "$out" | cut -d' ' -f3- || true)"; tail -3 <<< "$out" | sed 's/^/    /'; fi
  done
  jlog INFO "geo ($src): ${TARGETS[*]%%|*}"
  echo
  if [[ " ${TARGETS[*]} " == *" local "* ]]; then
    ask "Обновлять автоматически раз в неделю на этом сервере? [y/N]"; read -r c
    if [[ "$c" =~ ^[Yy]$ ]]; then
      ensure_cron; geo_cron_line "$src" > /etc/cron.d/remnapilot-geo; green "✔ Каждый понедельник в 04:17"
    fi
  fi
  echo "  Новые теги (например geosite:ru-blocked) используй в правилах маршрутизации профиля в панели."
}

# ---------- swap ----------
swap_status_box() {
  local mt mu st su
  read -r mt mu < <(free -m | awk '/^Mem:/{print $2, $3}')
  read -r st su < <(free -m | awk '/^Swap:/{print $2, $3}')
  box_top
  box_line "${C_MUT}$(padr "RAM" 11)${C0}${mu} / ${mt} МБ"
  if (( st > 0 )); then box_line "${C_MUT}$(padr "Swap" 11)${C0}$(dot ok) ${su} / ${st} МБ"
  else box_line "${C_MUT}$(padr "Swap" 11)${C0}$( (( mt < 2048 )) && echo "$(dot warn) ${C_WARN}нет — при 1–2 ГБ RAM рекомендуется${C0}" || echo "$(dot off) нет")"; fi
  box_line "${C_MUT}$(padr "swappiness" 11)${C0}$(cat /proc/sys/vm/swappiness 2>/dev/null)"
  box_bottom
}

swap_create() {
  local mt sz free_mb ans virt
  virt=$(systemd-detect-virt 2>/dev/null)
  if [[ "$virt" =~ ^(openvz|lxc|lxc-libvirt)$ ]]; then red "✖ Это контейнер ($virt) — своп здесь создать нельзя, его выдаёт хостер."; return 1; fi
  mt=$(free -m | awk '/^Mem:/{print $2}')
  if   (( mt <= 1024 )); then sz=2048
  elif (( mt <= 2048 )); then sz=2048
  elif (( mt <= 4096 )); then sz=1024
  else sz=1024; fi
  ask "Размер swap в МБ [$sz]"; read -r ans; [[ "$ans" =~ ^[0-9]+$ ]] && sz="$ans"
  free_mb=$(df -Pm / | awk 'NR==2{print $4}')
  (( free_mb > sz + 1024 )) || { red "✖ Мало места на диске: свободно ${free_mb} МБ"; return 1; }
  if swapon --show=NAME --noheadings 2>/dev/null | grep -qx /swapfile; then
    swapoff /swapfile && rm -f /swapfile
  fi
  info "Создаю /swapfile на $sz МБ..."
  fallocate -l "${sz}M" /swapfile 2>/dev/null || dd if=/dev/zero of=/swapfile bs=1M count="$sz" status=none
  chmod 600 /swapfile && mkswap /swapfile >/dev/null
  if ! swapon /swapfile 2>/dev/null; then
    rm -f /swapfile; dd if=/dev/zero of=/swapfile bs=1M count="$sz" status=none
    chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile || { fail "Swap не включился"; cause "файловая система или виртуализация не разрешают swap-файл (так бывает на btrfs и у части хостеров)"
                              todo "попроси swap у хостера или возьми тариф с большим объёмом памяти"; rm -f /swapfile; return 1; }
  fi
  grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
  printf 'vm.swappiness = 10\nvm.vfs_cache_pressure = 50\n' > /etc/sysctl.d/98-remnapilot-swap.conf
  sysctl -p /etc/sysctl.d/98-remnapilot-swap.conf >/dev/null 2>&1
  green "✔ Swap $sz МБ включён и переживёт перезагрузку (swappiness 10 — используется только при нехватке RAM)"
  jlog INFO "Swap: $sz МБ"
}

swap_remove() {
  swapoff /swapfile 2>/dev/null; rm -f /swapfile /etc/sysctl.d/98-remnapilot-swap.conf
  sed -i '\#^/swapfile #d' /etc/fstab
  yel "Swap удалён."; jlog INFO "Swap удалён"
}

swap_menu() {
  local c
  while true; do
    screen "Swap"; echo
    swap_status_box
    section "ДЕЙСТВИЯ"
    item 1 "Создать / изменить swap"
    item 2 "Удалить swap"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Swap: создание" swap_create; pause ;;
      2) run_action "Swap: удаление" swap_remove; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- статус всех нод ----------
NODE_STAT_SCRIPT="$RP_VER_FN"'
st=$(docker ps -a --filter name=^remnanode$ --format "{{.Status}}" 2>/dev/null)
v=$(rp_ver remnanode)
echo "ST=$st"; echo "VER=$v"
echo "LOAD=$(cut -d" " -f1 /proc/loadavg)"; echo "CPUS=$(nproc)"
free -m | awk "/^Mem:/{print \"MEM=\" \$3 \"/\" \$2}"
df -P / | awk "NR==2{print \"DISK=\" \$5}"
echo "UP=$(awk "{d=int(\$1/86400); h=int(\$1%86400/3600); print (d? d \"d \" : \"\") h \"h\"}" /proc/uptime)"
'

nodes_status() {
  local lines=() tmp i nm h p f st ver load cpus mem disk up d col
  [[ -s "$NODES_FILE" ]] && mapfile -t lines < "$NODES_FILE"
  node_dir >/dev/null 2>&1 && lines=("$(hostname)|local|-" "${lines[@]}")
  (( ${#lines[@]} )) || { yel "Нод нет (Установка → Установка и обновление нод → Добавить ноду в список)."; return 0; }
  tmp=$(mktemp -d)
  info "Опрашиваю ${#lines[@]} нод..."
  local pids=()
  for i in "${!lines[@]}"; do
    if [[ "${lines[$i]}" == *"|local|"* ]]; then bash -c "$NODE_STAT_SCRIPT" > "$tmp/$i" 2>/dev/null </dev/null &
    else
      read -r nm h p <<< "${lines[$i]}"
      timeout 25 ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=8 -p "$p" "$h" "$NODE_STAT_SCRIPT" > "$tmp/$i" 2>"$tmp/$i.err" </dev/null &
    fi
    pids+=($!)
  done
  wait "${pids[@]}" 2>/dev/null
  printf '\e[1A\e[2K'
  for i in "${!lines[@]}"; do
    if [[ "${lines[$i]}" == *"|local|"* ]]; then nm="${lines[$i]%%|*} (здесь)"; h=""
    else read -r nm h p <<< "${lines[$i]}"; fi
    f="$tmp/$i"; st=""; ver=""; load=""; cpus=""; mem=""; disk=""; up=""
    if [[ -s "$f" ]]; then
      local k v
      while IFS='=' read -r k v; do
        case "$k" in ST) st="$v" ;; VER) ver="$v" ;; LOAD) load="$v" ;; CPUS) cpus="$v" ;; MEM) mem="$v" ;; DISK) disk="$v" ;; UP) up="$v" ;; esac
      done < "$f"
      [[ "$disk" =~ ^[0-9]+%$ ]] || disk=""
      ver="${ver//[^0-9A-Za-z.-]/}"; load="${load//[^0-9.]/}"; cpus="${cpus//[^0-9]/}"; mem="${mem//[^0-9\/]/}"
      st="${st//[^[:print:]]/}"; up="${up//[^0-9dh ]/}"
    fi
    echo
    if [[ ! -s "$f" ]]; then
      if grep -qiE 'denied|permission' "$tmp/$i.err" 2>/dev/null; then printf '  %s %s%s%s  %sнет SSH-ключа — Установка → Установка и обновление нод → 7%s\n' "$(dot err)" "$CB" "$nm" "$C0" "$C_ERR" "$C0"
      else printf '  %s %s%s%s  %sнедоступна%s\n' "$(dot err)" "$CB" "$nm" "$C0" "$C_ERR" "$C0"; fi
      continue
    fi
    case "$st" in Up*unhealthy*|Restarting*) d=warn ;; Up*) d=ok ;; "") d=err; st="нода не установлена" ;; *) d=err ;; esac
    printf '  %s %s%s%s  %sv%s%s  %s%s%s\n' "$(dot $d)" "$CB" "$nm" "$C0" "$C_ACC" "${ver:-?}" "$C0" "$C_MUT" "$st" "$C0"
    col="$C0"; [[ -n "$disk" ]] && (( ${disk%\%} >= 85 )) && col="$C_WARN"
    printf '     %sCPU%s %s/%s  %sRAM%s %s МБ  %sДиск%s %s%s%s  %sаптайм%s %s\n' \
      "$C_MUT" "$C0" "$load" "$cpus" "$C_MUT" "$C0" "$mem" "$C_MUT" "$C0" "$col" "$disk" "$C0" "$C_MUT" "$C0" "$up"
  done
  rm -rf "$tmp"
}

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
# ---------- Hysteria2 на ноде: сертификат, NET_ADMIN, /dev/shm, 443/udp ----------
# Как в ручной инструкции: сертификат Let's Encrypt (certbot) монтируется в контейнер ноды,
# после продления нода перезапускается сама, UDP-порт открывается в firewall.
NODE_SSL="/var/lib/remnawave/configs/xray/ssl"

hy2_node_script() { # домен, UDP-порт
  cat <<EOF
D="$1"; U="$2"; L="/etc/letsencrypt/live/\$D"
d=""; for x in /opt/remnanode /opt/remnawave-node /opt/remnawave; do
  for f in docker-compose.yml compose.yml; do [ -f "\$x/\$f" ] && grep -q 'remnawave/node' "\$x/\$f" && { d=\$x; cf=\$x/\$f; break 2; }; done
done
[ -n "\$d" ] || { echo "RP:NONODE"; exit 3; }
echo "RP:DIR \$d"
# 1. сертификат
if [ -s "\$L/fullchain.pem" ] && [ -s "\$L/privkey.pem" ] && openssl x509 -checkend 86400 -noout -in "\$L/fullchain.pem" >/dev/null 2>&1; then
  echo "RP:CERT_HAVE"
else
  if ! command -v certbot >/dev/null 2>&1; then
    if command -v apt-get >/dev/null 2>&1; then DEBIAN_FRONTEND=noninteractive apt-get install -y -qq certbot >/tmp/rp-certbot.log 2>&1
    elif command -v dnf >/dev/null 2>&1; then dnf install -y -q certbot >/tmp/rp-certbot.log 2>&1
    else yum install -y -q certbot >/tmp/rp-certbot.log 2>&1; fi
    command -v certbot >/dev/null 2>&1 || { echo "RP:NOCERTBOT"; tail -5 /tmp/rp-certbot.log; exit 4; }
  fi
  if ss -ltnH 'sport = :80' | grep -q .; then echo "RP:BUSY80 \$(ss -ltnpH 'sport = :80' | grep -o '"[^"]*"' | head -1)"; exit 5; fi
  hooks=""
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active' && ! ufw status | grep -qE '^80(/tcp)?[[:space:]]+ALLOW'; then
    hooks="--pre-hook 'ufw allow 80/tcp' --post-hook 'ufw delete allow 80/tcp'"   # порт 80 открыт только на время выпуска и продления
  fi
  if eval certbot certonly --standalone -d "\$D" --non-interactive --agree-tos --register-unsafely-without-email \$hooks >/tmp/rp-certbot.log 2>&1; then echo "RP:CERT_NEW"
  else echo "RP:CERT_FAIL"; tail -8 /tmp/rp-certbot.log; exit 6; fi
fi
# 2. после продления — перезапуск ноды (новый сертификат подхватывается при запуске контейнера)
mkdir -p /etc/letsencrypt/renewal-hooks/deploy
printf '#!/bin/bash\n# RemnaPilot: после продления сертификата перезапустить ноду\ncd %s && docker compose restart remnanode\n' "\$d" > /etc/letsencrypt/renewal-hooks/deploy/restart-remnanode.sh
chmod +x /etc/letsencrypt/renewal-hooks/deploy/restart-remnanode.sh
# 3. docker-compose ноды: NET_ADMIN, /dev/shm, сертификат
cp "\$cf" "\$cf.bak-hy2"
L="\$L" S="$NODE_SSL" perl -0777 -i -pe '
  s/^[ \t]*- [^\n]*:\Q\$ENV{S}\E\/cert\.(pem|key)[^\n]*\n//mg;
  s/^[ \t]*- \/dev\/shm:\/dev\/shm[^\n]*\n//mg;
  s/^([ \t]*)volumes:[ \t]*\n(?=\1[^ \t-]|\s*\z)//mg;
  \$ok = /^([ \t]*)image:[ \t]*\S*remnawave\/node/m; my \$i = \$1;
  my \$items = "\$i  - /dev/shm:/dev/shm:rw\n\$i  - \$ENV{L}/fullchain.pem:\$ENV{S}/cert.pem:ro\n\$i  - \$ENV{L}/privkey.pem:\$ENV{S}/cert.key:ro\n";
  unless (/NET_ADMIN/) { s/^(\Q\$i\Eimage:[ \t]*\S*remnawave\/node[^\n]*\n)/\$1\$i\Ecap_add:\n\$i  - NET_ADMIN\n/m }
  if (/^\Q\$i\Evolumes:[ \t]*\n/m) { s/^(\Q\$i\Evolumes:[ \t]*\n)/\$1\$items/m }
  else { s/^(\Q\$i\Eimage:[ \t]*\S*remnawave\/node[^\n]*\n)/\$1\$i\Evolumes:\n\$items/m }
  END { exit !\$ok }' "\$cf" || { cp "\$cf.bak-hy2" "\$cf"; echo "RP:NOIMAGE"; exit 7; }
cd "\$d" && docker compose up -d >/tmp/rp-node-up.log 2>&1 || { cp "\$cf.bak-hy2" "\$cf"; docker compose up -d >/dev/null 2>&1; echo "RP:UPFAIL"; tail -5 /tmp/rp-node-up.log; exit 8; }
sleep 5
docker exec remnanode sh -c 'test -s $NODE_SSL/cert.pem && test -s $NODE_SSL/cert.key' && echo "RP:MOUNT_OK" || echo "RP:MOUNT_FAIL"
# 4. UDP-порт
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then ufw allow "\$U/udp" >/dev/null && echo "RP:FW ufw"
elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then firewall-cmd --permanent --add-port="\$U/udp" >/dev/null && firewall-cmd --reload >/dev/null && echo "RP:FW firewalld"
else echo "RP:FW none"; fi
EOF
}

hy2_node_setup() { # [домен] [порт] → HY_DOMAIN; 0 — нода готова
  local dom="${1:-}" port="${2:-443}" t out tn
  PT_LOCAL=1 pick_targets "КАКУЮ НОДУ ГОТОВИТЬ" || { echo "  Отменено."; return $RP_CANCEL; }
  (( ${#TARGETS[@]} == 1 )) || { fail "Ноду готовлю по одной"; return 1; }
  t="${TARGETS[0]}"; tn=$(target_name "$t")
  echo "Нужен домен ноды с A-записью на её IP и свободный порт 80 на время выпуска сертификата."
  [[ -n "$dom" ]] || { pi_ask_domain "Домен ноды (например node1.example.com)" dom || { echo "  Отменено."; return $RP_CANCEL; }; }
  if [[ "$t" == local ]]; then node_domain_check "$dom" "$(curl -4 -s --max-time 5 https://ifconfig.me)"
  else node_domain_check "$dom" "$(ip_of "$(cut -d'|' -f2 <<< "$t" | cut -d@ -f2)")"; fi

  steps 4
  step "Сертификат, NET_ADMIN и порт на $tn"
  out=$(run_on "$t" "$(hy2_node_script "$dom" "$port")" 2>&1 </dev/null)
  case "$out" in
    *RP:NONODE*)     fail "Нет ноды Remnawave: $tn"; todo "сначала поставь ноду: Установка → Установка и обновление нод"; steps_done; return 1 ;;
    *RP:NOCERTBOT*)  fail "certbot не установился" apt "$out"; steps_done; return 1 ;;
    *RP:BUSY80*)     fail "Порт 80 занят: ${out##*RP:BUSY80 }"; cause "certbot нужен порт 80, чтобы получить сертификат"; todo "освободи порт 80 на ноде на минуту и повтори"; steps_done; return 1 ;;
    *RP:CERT_FAIL*)  fail "Сертификат не выпущен"; explain_acme_error "${out#*RP:CERT_FAIL}" http; steps_done; return 1 ;;
    *RP:NOIMAGE*)    fail "Не нашёл образ remnawave/node в docker-compose"; todo "проверь файл: ${out#*RP:DIR }"; steps_done; return 1 ;;
    *RP:UPFAIL*)     fail "Нода не запустилась с новыми настройками — вернул как было" docker "${out#*RP:UPFAIL}"; steps_done; return 1 ;;
    *RP:MOUNT_OK*)   ;;
    *)               fail "Не получилось подготовить ноду"; why_first "$out" ssh docker; steps_done; return 1 ;;
  esac
  [[ "$out" == *RP:CERT_HAVE* ]] && green "✔ Сертификат для $dom уже есть" || green "✔ Сертификат Let's Encrypt выпущен: $dom"
  step "Продление сертификата"
  green "✔ После продления нода перезапустится сама (certbot, /etc/letsencrypt/renewal-hooks/deploy)"
  step "docker-compose ноды"
  green "✔ NET_ADMIN, /dev/shm и сертификат подключены: $NODE_SSL/cert.pem, cert.key"
  step "Firewall"
  case "$out" in
    *"RP:FW ufw"*|*"RP:FW firewalld"*) green "✔ Открыт $port/udp" ;;
    *) yel "⚠ Firewall на ноде выключен — $port/udp и так открыт. Проверь ещё firewall у хостера." ;;
  esac
  steps_done "Нода для Hysteria2"
  HY_DOMAIN="$dom"
}

hy2_menu() {
  hy2_node_setup || return $?
  [[ -f "$RW_DIR/.env" ]] || { echo; echo "  Дальше: в панели создай профиль с inbound Hysteria2 — путь к сертификату $NODE_SSL/cert.pem и cert.key."; return 0; }
  local a; ask "Создать в панели готовый профиль Hysteria2 для этой ноды? [Y/n]"; read -r a
  [[ "$a" =~ ^[NnНн]$ ]] && return 0
  XT_DOMAIN="$HY_DOMAIN" xt_create hy2
}

# ---------- готовые профили Xray ----------
XT_PY='
import json,sys,os
kind=sys.argv[1]; E=os.environ
sniff={"enabled":True,"destOverride":["http","tls","quic"]}
def reality(net,extra):
    s={"network":net,"security":"reality","realitySettings":{"show":False,"xver":0,"target":E.get("TARGET") or E["SNI"]+":443",
       "serverNames":[E["SNI"]],"privateKey":E["PK"],"shortIds":["",E["SID"]]}}
    s.update(extra); return s
certs=[{"certificateFile":E["SSL"]+"/cert.pem","keyFile":E["SSL"]+"/cert.key"}]
taken=set(E.get("TAKEN","").split())
def uniq(t):   # тег inbound должен быть уникальным во всей панели
    n,i=t,2
    while n in taken: n="%s_%d"%(t,i); i+=1
    taken.add(n); return n
def ib(tag,port,proto,settings,stream,sn=True):
    d={"tag":uniq(tag),"listen":"0.0.0.0","port":int(port),"protocol":proto,"settings":settings,"streamSettings":stream}
    if sn: d["sniffing"]=sniff
    return d
I={
 "reality": lambda: ib("RP_REALITY",E["P_REALITY"],"vless",{"clients":[],"decryption":"none"},reality("raw",{})),
 "xhttp":   lambda: ib("RP_XHTTP",E["P_XHTTP"],"vless",{"clients":[],"decryption":"none"},reality("xhttp",{"xhttpSettings":{"path":E["XPATH"],"mode":"auto"}})),
 "trojan":  lambda: ib("RP_TROJAN",E["P_TROJAN"],"trojan",{"clients":[]},{"network":"raw","security":"tls","tlsSettings":{"alpn":["h2","http/1.1"],"certificates":certs}}),
 "hy2":     lambda: ib("RP_HYSTERIA2",E["P_HY2"],"hysteria",{"version":2,"clients":[]},{"network":"hysteria","security":"tls",
               "tlsSettings":{"alpn":["h3"],"certificates":certs},"hysteriaSettings":{"version":2,"udpIdleTimeout":60}},False),
}
parts={"reality":["reality"],"xhttp":["xhttp"],"trojan":["trojan"],"hy2":["hy2"],"combo":["reality","xhttp","hy2"]}[kind]
cfg={"log":{"loglevel":"warning"},"inbounds":[I[p]() for p in parts],
     "outbounds":[{"protocol":"freedom","tag":"DIRECT"},{"protocol":"blackhole","tag":"BLOCK"}],
     "routing":{"rules":[{"ip":["geoip:private"],"outboundTag":"BLOCK"}]}}
print(json.dumps({"name":E["NAME"],"config":cfg},ensure_ascii=False))
'

xt_title() { case "$1" in reality) echo "VLESS + Reality";; xhttp) echo "VLESS + XHTTP";; trojan) echo "Trojan";; hy2) echo "Hysteria2";; combo) echo "Всё в одном: Reality + XHTTP + Hysteria2";; esac; }
xt_needs_cert() { [[ "$1" == trojan || "$1" == hy2 || "$1" == combo ]]; }

xt_ask_port() { # подсказка, по умолчанию, переменная
  local -n _p="$3"; local v
  ask "$1 [$2]"; read -r v; v="${v:-$2}"
  [[ "$v" =~ ^[0-9]+$ ]] && (( v > 0 && v < 65536 )) || { fail "Некорректный порт: $v"; return 1; }
  _p="$v"
}

xt_keys() { # → XT_PK (privateKey Reality)
  if api GET /api/system/tools/x25519/generate; then XT_PK=$(jget 'j["response"]["keypairs"][0]["privateKey"]' <<< "$API_OUT"); fi
  if [[ -z "${XT_PK:-}" ]]; then   # старая панель — ключ через openssl
    XT_PK=$(openssl genpkey -algorithm X25519 -outform DER 2>/dev/null | tail -c 32 | base64 | tr '+/' '-_' | tr -d '=\n')
  fi
  [[ ${#XT_PK} -ge 40 ]]
}

xt_pick_list() { # заголовок, строки «uuid<TAB>имя<TAB>подсказка» → XT_PICK (uuid через пробел); Enter — значение по умолчанию $2
  local title="$1" def="$2" lines="$3" i=0 c n name hint
  section "$title"
  while IFS=$'\t' read -r _ name hint; do i=$((i+1)); item "$i" "$name" "$hint"; done <<< "$lines"
  item a "Все"; item 0 "Ни одной"
  ask "Номера через пробел [$def]"; read -r c; c="${c:-$def}"
  XT_PICK=""
  [[ "$c" == 0 ]] && return 0
  if [[ "$c" == a || "$c" == а ]]; then
    XT_PICK=$(cut -f1 <<< "$lines" | tr '\n' ' '); return 0
  fi
  for n in $(tr ',' ' ' <<< "$c"); do
    [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 1 && n <= i )) && XT_PICK+="$(sed -n "${n}p" <<< "$lines" | cut -f1) "
  done
}

xt_create() { # вид: reality|xhttp|trojan|hy2|combo
  local kind="$1" title sni="" dom="${XT_DOMAIN:-}" pr=443 px=8443 pt=443 ph=443 name body puuid inb i n
  need_panel || return 1; api_ready || return $?
  title=$(xt_title "$kind")
  echo "Создам в панели профиль «$title» с правильными настройками: ключи, порты, sniffing, правила."
  case "$kind" in reality|xhttp|combo)
    echo "  SNI — чужой сайт, под который маскируется Reality (подобрать: Ноды → Подбор SNI для Reality),"
    echo "  или домен твоего selfsteal (Ноды → Selfsteal для Reality)."
    ask "SNI [www.google.com]"; read -r sni; sni=$(clean_domain "${sni:-www.google.com}")
    valid_domain "$sni" || { fail "«$sni» — не похоже на домен"; return 1; } ;;
  esac
  if xt_needs_cert "$kind"; then
    echo "  Нужен сертификат на ноде (Ноды → Hysteria2 на ноде — выпустит и подключит его)."
    [[ -n "$dom" ]] || { pi_ask_domain "Домен ноды, на который выпущен сертификат" dom || { echo "  Отменено."; return $RP_CANCEL; }; }
  fi
  case "$kind" in
    reality) xt_ask_port "Порт Reality (TCP)" 443 pr || return 1 ;;
    xhttp)   xt_ask_port "Порт XHTTP (TCP)" 443 px || return 1 ;;
    trojan)  xt_ask_port "Порт Trojan (TCP)" 443 pt || return 1 ;;
    hy2)     xt_ask_port "Порт Hysteria2 (UDP)" 443 ph || return 1 ;;
    combo)   xt_ask_port "Порт Reality (TCP)" 443 pr || return 1
             xt_ask_port "Порт XHTTP (TCP)" 8443 px || return 1
             xt_ask_port "Порт Hysteria2 (UDP)" 443 ph || return 1
             [[ "$pr" == "$px" ]] && { fail "Reality и XHTTP не могут быть на одном TCP-порту"; return 1; } ;;
  esac

  steps 4
  step "Ключи и профиль"
  XT_PK=""; case "$kind" in reality|xhttp|combo) xt_keys || { fail "Не получилось создать ключ Reality"; steps_done; return 1; } ;; esac
  name="RP-$(case $kind in reality) echo Reality;; xhttp) echo XHTTP;; trojan) echo Trojan;; hy2) echo Hysteria2;; combo) echo Combo;; esac)"
  api GET /api/config-profiles || { fail "Не получил профили конфигурации"; cause "$(api_msg)"; steps_done; return 1; }
  local taken tags_taken; taken=$(jget '" ".join(p["name"] for p in j["response"]["configProfiles"])' <<< "$API_OUT")
  tags_taken=$(jget '" ".join(i["tag"] for p in j["response"]["configProfiles"] for i in p.get("inbounds",[]))' <<< "$API_OUT")
  if [[ " $taken " == *" $name "* ]]; then for i in $(seq 2 99); do [[ " $taken " == *" $name-$i "* ]] || { name="$name-$i"; break; }; done; fi
  body=$(TAKEN="$tags_taken" NAME="$name" SNI="$sni" PK="$XT_PK" SID="$(openssl rand -hex 8)" XPATH="/$(openssl rand -hex 6)" SSL="$NODE_SSL" \
         P_REALITY="$pr" P_XHTTP="$px" P_TROJAN="$pt" P_HY2="$ph" python3 -c "$XT_PY" "$kind") || { fail "Не собрал конфиг профиля"; steps_done; return 1; }
  api POST /api/config-profiles "$body" || { fail "Панель не приняла профиль"; cause "$(api_msg)"; steps_done; return 1; }
  puuid=$(jget 'j["response"]["uuid"]' <<< "$API_OUT")
  inb=$(jget '"\n".join(i["uuid"]+"\t"+i["tag"]+"\t"+i["type"]+" · порт "+str(i.get("port")) for i in j["response"]["inbounds"])' <<< "$API_OUT")
  local tags; tags=$(cut -f2 <<< "$inb" | tr '\n' ' ')
  green "✔ Профиль «$name» создан: $tags"

  step "Доступ пользователей (сквады)"
  api GET /api/internal-squads || { fail "Не получил сквады"; cause "$(api_msg)"; steps_done; return 1; }
  local sq; sq=$(jget '"\n".join(s["uuid"]+"\t"+s["name"]+"\t"+str(s.get("info",{}).get("membersCount","?")) for s in j["response"]["internalSquads"])' <<< "$API_OUT" | sed -E 's/\t([0-9?]+)$/\tпользователей: \1/')
  local squads_json="$API_OUT"
  if [[ -n "$sq" ]]; then
    if (( $(wc -l <<< "$sq") == 1 )); then XT_PICK=$(cut -f1 <<< "$sq")
    else echo "  Пользователи видят inbound, только если он есть в их скваде."; xt_pick_list "В КАКИЕ СКВАДЫ ДОБАВИТЬ" a "$sq"; fi
    local s add sname
    for s in $XT_PICK; do
      sname=$(awk -F'\t' -v u="$s" '$1==u{print $2}' <<< "$sq")
      add=$(S="$s" N="$(cut -f1 <<< "$inb" | tr '\n' ',')" python3 -c 'import json,sys,os
j=json.load(sys.stdin)["response"]["internalSquads"]; sq=next(x for x in j if x["uuid"]==os.environ["S"])
old=[i["uuid"] for i in sq.get("inbounds",[])]; new=[x for x in os.environ["N"].split(",") if x and x not in old]
print(json.dumps({"uuid":sq["uuid"],"inbounds":old+new}))' <<< "$squads_json")
      api PATCH /api/internal-squads "$add" && green "✔ Сквад «$sname»: inbound добавлены" \
        || yel "⚠ Сквад не обновился: $(api_msg)"
    done
  fi

  step "Ноды"
  api GET /api/nodes || { fail "Не получил список нод"; cause "$(api_msg)"; steps_done; return 1; }
  local nl; nl=$(jget '"\n".join(n["uuid"]+"\t"+n["name"]+"\t"+n["address"] for n in j["response"])' <<< "$API_OUT")
  local nodes=""
  if [[ -n "$nl" ]]; then
    yel "  Нода переключится на новый профиль — её прежние подключения перестанут работать."
    xt_pick_list "КАКИЕ НОДЫ ПЕРЕКЛЮЧИТЬ НА ПРОФИЛЬ" 0 "$nl"; nodes="$XT_PICK"
    local u nn ins; ins=$(cut -f1 <<< "$inb" | python3 -c 'import json,sys; print(json.dumps([l.strip() for l in sys.stdin if l.strip()]))')
    for u in $nodes; do
      nn=$(awk -F'\t' -v x="$u" '$1==x{print $2}' <<< "$nl")
      api PATCH /api/nodes "{\"uuid\":\"$u\",\"configProfile\":{\"activeConfigProfileUuid\":\"$puuid\",\"activeInbounds\":$ins}}" \
        && green "✔ Нода «$nn» на профиле «$name»" || yel "⚠ Нода не переключилась: $(api_msg)"
    done
  fi

  step "Хосты для клиентов"
  local addr def_addr; def_addr="$dom"
  [[ -z "$def_addr" && -n "$nodes" ]] && def_addr=$(awk -F'\t' -v x="${nodes%% *}" '$1==x{print $3}' <<< "$nl")
  echo "  Хост — адрес, который получат клиенты в подписке (домен или IP ноды)."
  ask "Адрес для клиентов${def_addr:+ [$def_addr]} (0 — не создавать хосты)"; read -r addr; addr="${addr:-$def_addr}"
  if [[ -n "$addr" && "$addr" != 0 ]]; then
    local iu itag ity hs hp nj; nj=$(printf '%s' "$nodes" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read().split()))')
    while IFS=$'\t' read -r iu itag ity; do
      case "$itag" in RP_REALITY*) hp=$pr; hs="$sni";; RP_XHTTP*) hp=$px; hs="$sni";; RP_TROJAN*) hp=$pt; hs="$dom";; RP_HYSTERIA2*) hp=$ph; hs="$dom";; *) continue;; esac
      body=$(PU="$puuid" IU="$iu" R="$name ${itag#RP_}" A="$addr" P="$hp" S="$hs" NJ="$nj" python3 -c 'import json,os
b={"inbound":{"configProfileUuid":os.environ["PU"],"configProfileInboundUuid":os.environ["IU"]},"remark":os.environ["R"],
   "address":os.environ["A"],"port":int(os.environ["P"]),"sni":os.environ["S"] or None}
n=json.loads(os.environ["NJ"])
if n: b["nodes"]=n
print(json.dumps(b))')
      api POST /api/hosts "$body" && green "✔ Хост «$name ${itag#RP_}»: $addr:$hp" || yel "⚠ Хост ${itag#RP_} не создан: $(api_msg)"
    done <<< "$inb"
  fi
  steps_done "Профиль $title"
  echo
  section "ПОРТЫ НА НОДАХ"
  local need=""; case "$kind" in
    reality) need="$pr/tcp";; xhttp) need="$px/tcp";; trojan) need="$pt/tcp";; hy2) need="$ph/udp";; combo) need="$pr/tcp $px/tcp $ph/udp";; esac
  echo "  Должны быть открыты: $need (и в firewall у хостера)."
  local fa; ask "Открыть их в firewall нод по SSH? [y/N]"; read -r fa
  [[ "$fa" =~ ^[YyДд]$ ]] && xt_open_ports "$need"
  return 0
}

xt_open_ports() { # «443/tcp 8443/tcp 443/udp»
  PT_LOCAL=1 pick_targets "ГДЕ ОТКРЫТЬ ПОРТЫ" || return 0
  local t out p sc
  sc='for p in '"$1"'; do
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "^Status: active"; then ufw allow "$p" >/dev/null && echo "RP:OPEN $p"
  elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then firewall-cmd --permanent --add-port="$p" >/dev/null && echo "RP:OPEN $p"
  else echo "RP:NOFW"; break; fi
done; command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --reload >/dev/null 2>&1; true'
  for t in "${TARGETS[@]}"; do
    out=$(run_on "$t" "$sc" 2>&1 </dev/null)
    if [[ "$out" == *RP:OPEN* ]]; then green "✔ $(target_name "$t"): открыто $(grep -o 'RP:OPEN [^ ]*' <<< "$out" | cut -d' ' -f2 | tr '\n' ' ')"
    elif [[ "$out" == *RP:NOFW* ]]; then echo "  $(target_name "$t"): firewall выключен — порты и так открыты"
    else yel "⚠ $(target_name "$t"): не получилось"; why_first "$out" ssh; fi
  done
}

xt_menu() {
  local c
  need_panel || { pause; return; }
  while true; do
    screen "Готовые профили Xray"; echo
    echo "  Профиль создаётся в панели с правильными настройками: ключи Reality, порты, sniffing,"
    echo "  правила. Потом можно сразу переключить на него ноды и создать хосты для клиентов."
    section "ШАБЛОНЫ"
    item 1 "VLESS + Reality" "основной, самый быстрый"
    item 2 "VLESS + XHTTP" "запасной, если режут Reality"
    item 3 "Trojan" "TLS с сертификатом на домене ноды"
    item 4 "Hysteria2" "UDP, быстрый на плохих сетях"
    item 5 "Всё в одном" "Reality + XHTTP + Hysteria2"
    section "НОДА"
    item 6 "Подготовить ноду для Hysteria2 и Trojan" "сертификат · NET_ADMIN · порт UDP"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Профиль: VLESS + Reality" xt_create reality; pause ;;
      2) run_action "Профиль: VLESS + XHTTP" xt_create xhttp; pause ;;
      3) run_action "Профиль: Trojan" xt_create trojan; pause ;;
      4) run_action "Профиль: Hysteria2" xt_create hy2; pause ;;
      5) run_action "Профиль: всё в одном" xt_create combo; pause ;;
      6) run_action "Нода для Hysteria2" hy2_node_setup; pause ;;
      0|q|"") return ;;
    esac
  done
}
# ---------- сайты-заглушки для selfsteal ----------
# Выдуманные сайты без форм входа и чужих брендов, на русском или английском.
# Название и тексты выбираются случайно из небольших наборов, чтобы у разных нод сайты не совпадали.
# Порядок в списке — по типу сайта (SS_GROUPS).
SS_GROUPS=("ЛИЧНЫЕ САЙТЫ|blog portfolio photo podcast recipes books music garden running"
           "ЕДА И ОТДЫХ|cafe bakery restaurant hotel"
           "УСЛУГИ|flowers barber repair autoservice lawyer realty tutor"
           "ЗДОРОВЬЕ И СПОРТ|yoga fitness dental vet"
           "СТУДИИ И ОБУЧЕНИЕ|studio architect school"
           "ПРОДУКТЫ|app docs saas game shop newsletter conference charity"
           "ПРОСТЫЕ|soon nginx")
SS_LANG="${SS_LANG:-en}"

ss_kind_name() {
  case "$1" in
    blog) echo "Блог о путешествиях";; portfolio) echo "Портфолио дизайнера";; photo) echo "Фотограф";; podcast) echo "Подкаст";;
    cafe) echo "Кофейня";; flowers) echo "Цветочная мастерская";; studio) echo "IT-студия";; school) echo "Онлайн-школа";;
    app) echo "Лендинг приложения";; docs) echo "Документация проекта";; soon) echo "«Скоро открытие»";; nginx) echo "Стандартная страница nginx";;
    recipes) echo "Кулинарный блог";; books) echo "Книжный блог";; music) echo "Музыкант";; garden) echo "Блог о саде";; running) echo "Беговой блог";;
    bakery) echo "Пекарня";; restaurant) echo "Ресторан";; hotel) echo "Гостевой дом";;
    barber) echo "Барбершоп";; repair) echo "Ремонт техники";; autoservice) echo "Автосервис";; lawyer) echo "Юридическое бюро";;
    realty) echo "Агентство недвижимости";; tutor) echo "Репетитор";;
    yoga) echo "Студия йоги";; fitness) echo "Фитнес-клуб";; dental) echo "Стоматология";; vet) echo "Ветклиника";;
    architect) echo "Архитектурное бюро";; saas) echo "Онлайн-сервис для бизнеса";; game) echo "Инди-игра";; shop) echo "Магазин керамики";;
    newsletter) echo "Email-рассылка";; conference) echo "Конференция";; charity) echo "Благотворительный фонд";;
    custom) echo "Свой сайт";;
  esac
}

ss_pick_kind() { # → SS_KIND и SS_LANG; список отсортирован по типу сайта
  local c i=0 g k ks=() real=()
  section "САЙТ-ЗАГЛУШКА"
  echo "  Посетители (и проверяющие) увидят этот сайт. Название и тексты выбираются случайно."
  for g in "${SS_GROUPS[@]}"; do
    section "${g%%|*}"
    for k in ${g#*|}; do ks+=("$k"); i=$((i+1)); item "$i" "$(ss_kind_name "$k")"; [[ "$k" == soon || "$k" == nginx ]] || real+=("$k"); done
  done
  section "СВОЙ САЙТ"
  i=$((i+1)); ks+=(custom); item "$i" "Свой сайт" "файл .html, папка или архив .zip / .tar.gz на этом сервере"
  hr; item r "Случайный"; item 0 "Отмена"
  ask "Сайт [r]"; read -r c; c="${c:-r}"
  [[ "$c" == 0 ]] && return 1
  if [[ "$c" == "$i" ]]; then SS_KIND=custom; ss_custom_ask; return; fi
  if [[ "$c" == r || "$c" == к ]]; then SS_KIND="${real[RANDOM % ${#real[@]}]}"   # случайный — из «настоящих» сайтов
  elif [[ "$c" =~ ^[0-9]+$ ]] && (( c >= 1 && c <= ${#ks[@]} )); then SS_KIND="${ks[$((c-1))]}"
  else return 1; fi
  [[ "$SS_KIND" == nginx ]] && { SS_LANG=en; return 0; }
  section "ЯЗЫК САЙТА"
  item 1 "Английский" "лучше для ноды за границей"; item 2 "Русский"
  ask "Язык [1]"; read -r c
  case "${c:-1}" in 1) SS_LANG=en ;; 2) SS_LANG=ru ;; *) return 1 ;; esac
}

ss_random() { # случайный сайт-заглушка из «настоящих» (без «скоро открытие» и nginx), английский
  local g k real=()
  for g in "${SS_GROUPS[@]}"; do for k in ${g#*|}; do [[ "$k" == soon || "$k" == nginx ]] || real+=("$k"); done; done
  SS_KIND="${real[RANDOM % ${#real[@]}]}"; SS_LANG=en
}

ss_lang_name() { [[ "$SS_LANG" == ru ]] && echo "русский" || echo "английский"; }
ss_label() { # «Кофейня, русский» или «Свой сайт»
  case "$SS_KIND" in custom|nginx) ss_kind_name "$SS_KIND" ;; *) echo "$(ss_kind_name "$SS_KIND"), $(ss_lang_name)" ;; esac
}

ss_custom_ask() { # путь к своему сайту → SS_CUSTOM (каталог с index.html)
  local p tmp top
  echo "  Свой сайт: один файл .html, папка с index.html или архив .zip / .tar.gz с ним (до 20 МБ)."
  echo "  Только статические файлы: HTML, CSS, JS, картинки — Caddy отдаёт их как есть."
  ask "Путь на этом сервере"; read -r p; p="${p/#\~/$HOME}"
  [[ -e "$p" ]] || { fail "Нет такого файла или папки: $p"; return 1; }
  (( $(du -sk "$p" | cut -f1) <= 20480 )) || { fail "Сайт больше 20 МБ"; todo "убери из него лишнее (видео, исходники)"; return 1; }
  tmp=$(mktemp -d)
  case "$p" in
    *.html|*.htm) cp "$p" "$tmp/index.html" ;;
    *.zip)        python3 -c 'import sys,zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$p" "$tmp" 2>/dev/null \
                    || { fail "Архив .zip не распаковался"; rm -rf "$tmp"; return 1; } ;;
    *.tar.gz|*.tgz) tar -xzf "$p" -C "$tmp" 2>/dev/null || { fail "Архив .tar.gz не распаковался"; rm -rf "$tmp"; return 1; } ;;
    *) if [[ -d "$p" ]]; then cp -a "$p/." "$tmp/"; else fail "Нужен .html, папка или архив .zip / .tar.gz"; rm -rf "$tmp"; return 1; fi ;;
  esac
  if [[ ! -f "$tmp/index.html" ]]; then   # архив с одной папкой внутри
    top=$(find "$tmp" -mindepth 1 -maxdepth 1); [[ $(wc -l <<< "$top") == 1 && -f "$top/index.html" ]] && tmp="$top"
  fi
  [[ -f "$tmp/index.html" ]] || { fail "В сайте нет index.html"; todo "главная страница должна называться index.html"; return 1; }
  SS_CUSTOM="$tmp"; green "✔ Свой сайт: $(find "$tmp" -type f | wc -l) файл(ов)"
}

ss_site_script() { # домен, вид → записать сайт selfsteal (Caddy отдаёт файлы сразу, без перезапуска)
  local b t src
  if [[ "$2" == custom ]]; then src="$SS_CUSTOM"
  else src=$(mktemp -d); ss_site "$2" "$1" "$src"; fi
  b=$(tar -czf - -C "$src" . | base64 -w0)
  [[ "$2" == custom ]] || rm -rf "$src"
  t="printf '%s' '$b' | base64 -d | tar -xzf - -C $SS_DIR/html --no-same-owner"
  cat <<EOF
mkdir -p $SS_DIR/html && find $SS_DIR/html -mindepth 1 -delete && $t && [ -f $SS_DIR/html/index.html ] && chmod -R a+rX $SS_DIR/html && echo "RP:SITE_OK"
EOF
}

selfsteal_site_change() {
  PT_LOCAL=1 pick_targets "ГДЕ СМЕНИТЬ САЙТ" || { echo "  Отменено."; return $RP_CANCEL; }
  local t dom out tn kn ln
  ss_pick_kind || { echo "  Отменено."; return $RP_CANCEL; }
  kn=$(ss_label)
  for t in "${TARGETS[@]}"; do
    tn=$(target_name "$t")
    dom=$(run_on "$t" "cat $SS_DIR/domain 2>/dev/null || grep -m1 -oE '^https://[^ ]+' $SS_DIR/Caddyfile 2>/dev/null | sed 's|https://||'" 2>/dev/null </dev/null)
    [[ -n "$dom" ]] || { yel "⚠ $tn: selfsteal не установлен"; continue; }
    out=$(run_on "$t" "$(ss_site_script "$dom" "$SS_KIND")" 2>&1 </dev/null)
    [[ "$out" == *RP:SITE_OK* ]] && green "✔ $tn: https://$dom — $kn" || { yel "⚠ $tn: не получилось"; why_first "$out" ssh; }
  done
}
# ---------- содержимое сайтов-заглушек (то, что видят посетители сайта, а не интерфейс RemnaPilot) ----------
# Не переводится словарём: русская версия сайта пишется в L "русский" "english".
# Сайт — несколько настоящих страниц: главная, три раздела (/раздел/) и «О нас»/контакты.
# Все ссылки и кнопки ведут на страницы сайта или на почту — форм нет (данные посетителей сайт не собирает).
ss_pick() { local a=("$@"); echo "${a[RANDOM % ${#a[@]}]}"; }
L() { [[ "$SS_LANG" == ru ]] && printf '%s' "$1" || printf '%s' "$2"; }   # текст сайта: русский | английский

ss_page() { # заголовок, акцентный цвет, тело → HTML-страница
  cat <<EOF
<!doctype html>
<html lang="$SS_LANG"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>$1</title>
<link rel="icon" href="/favicon.svg" type="image/svg+xml">
<style>
*{box-sizing:border-box}body{margin:0;font:16px/1.65 -apple-system,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;color:#24292f;background:#fbfaf8}
a{color:$2;text-decoration:none}a:hover{text-decoration:underline}header,main,footer{max-width:960px;margin:0 auto;padding:0 24px}
header{display:flex;flex-wrap:wrap;gap:12px;justify-content:space-between;align-items:center;padding-top:28px;padding-bottom:28px}
header .logo{font-size:20px;font-weight:700;color:#24292f;display:flex;align-items:center;gap:10px}header .logo:hover{text-decoration:none}
.ico{position:relative;display:inline-grid;place-items:center;width:36px;height:36px;border-radius:10px;background:$2;font-size:20px;line-height:1;animation:bob 3.2s ease-in-out infinite}
.ico::after{content:"";position:absolute;inset:0;border-radius:10px;box-shadow:0 0 0 0 $2;opacity:.55;animation:ring 3.2s ease-out infinite}
header .logo:hover .ico{animation:wiggle .6s ease-in-out}
@keyframes bob{0%,100%{transform:translateY(0) rotate(0)}25%{transform:translateY(-3px) rotate(-6deg)}50%{transform:translateY(0) rotate(0)}75%{transform:translateY(-2px) rotate(5deg)}}
@keyframes ring{0%{box-shadow:0 0 0 0 $2;opacity:.5}70%{box-shadow:0 0 0 10px $2;opacity:0}100%{opacity:0}}
@keyframes wiggle{0%,100%{transform:rotate(0) scale(1)}30%{transform:rotate(-14deg) scale(1.12)}60%{transform:rotate(10deg) scale(1.08)}}
@media(prefers-reduced-motion:reduce){.ico,.ico::after{animation:none}}nav a{margin-left:22px;color:#57606a}nav a.on{color:$2;font-weight:600}
.hero{padding:56px 0 40px}.hero h1{font-size:44px;line-height:1.15;margin:0 0 14px}.hero p{font-size:19px;color:#57606a;max-width:620px;margin:0}
.page{padding:36px 0 8px}.page h1{font-size:34px;margin:0 0 10px}.page>p{font-size:18px;color:#57606a;max-width:680px;margin:0}
.btn{display:inline-block;margin-top:26px;padding:12px 22px;border-radius:8px;background:$2;color:#fff}.btn:hover{text-decoration:none;opacity:.9}
.btn.ghost{background:transparent;color:$2;border:1px solid $2;margin-left:10px}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:22px;padding:20px 0 56px}
.card{display:block;background:#fff;border:1px solid #e6e2dc;border-radius:12px;padding:22px;color:inherit}
a.card:hover{text-decoration:none;border-color:$2;transform:translateY(-2px)}.card{transition:.15s}.card h3{margin:0 0 8px}.card p{margin:0;color:#57606a}
.ph{height:150px;border-radius:8px;margin-bottom:14px}.muted{color:#8c959f;font-size:14px}
.text{max-width:680px;padding:10px 0 48px}.text h2{margin:28px 0 8px}.text p{color:#3d444d}
.rows{padding:10px 0 48px}.row{display:flex;justify-content:space-between;gap:16px;padding:14px 0;border-bottom:1px solid #e6e2dc}.row span:last-child{color:#57606a;text-align:right}
pre{background:#f1efea;border-radius:8px;padding:14px 16px;overflow:auto;font:14px/1.5 ui-monospace,Menlo,Consolas,monospace}
footer{border-top:1px solid #e6e2dc;padding-top:22px;padding-bottom:40px;color:#8c959f;font-size:14px;display:flex;flex-wrap:wrap;gap:8px 22px}
footer a{color:#8c959f}
@media(max-width:640px){.hero h1{font-size:32px}nav a{margin:0 16px 0 0}}
</style></head><body>
$3
</body></html>
EOF
}

ss_kind_emoji() { # вид сайта → значок (логотип в шапке и иконка вкладки)
  case "$1" in
    blog) echo "🧭";; portfolio) echo "🎨";; photo) echo "📷";; podcast) echo "🎧";; recipes) echo "🍲";; books) echo "📚";;
    music) echo "🎵";; garden) echo "🌱";; running) echo "🏃";; cafe) echo "☕";; bakery) echo "🥐";; restaurant) echo "🍷";;
    hotel) echo "🏡";; flowers) echo "🌿";; barber) echo "💈";; repair) echo "🔧";; autoservice) echo "🚗";; lawyer) echo "🏛";;
    realty) echo "🔑";; tutor) echo "📝";; yoga) echo "🧘";; fitness) echo "💪";; dental) echo "🦷";; vet) echo "🐾";;
    studio) echo "💻";; architect) echo "📐";; school) echo "🎓";; app) echo "📱";; docs) echo "📘";; saas) echo "📊";;
    game) echo "🎮";; shop) echo "🏺";; newsletter) echo "📧";; conference) echo "🎤";; charity) echo "🤝";; soon) echo "⏳";; *) echo "✦";;
  esac
}
ss_favicon() { # значок, цвет → favicon.svg: цветной квадрат со значком, значок покачивается (где браузер умеет анимировать иконку)
  printf '%s\n' "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 64 64\"><rect width=\"64\" height=\"64\" rx=\"16\" fill=\"$2\"/><g><text x=\"32\" y=\"45\" font-size=\"36\" text-anchor=\"middle\" font-family=\"Apple Color Emoji,Segoe UI Emoji,Noto Color Emoji,sans-serif\">$1</text><animateTransform attributeName=\"transform\" type=\"rotate\" values=\"0 32 32;-10 32 32;0 32 32;8 32 32;0 32 32\" dur=\"3.2s\" repeatCount=\"indefinite\"/></g></svg>"
}

ss_card() { # заголовок, текст, [градиент], [подпись], [ссылка]
  local tag=div attr=""; [[ -n "${5:-}" ]] && { tag=a; attr=" href=\"$5\""; }
  echo "<$tag class=\"card\"$attr>${3:+<div class=\"ph\" style=\"background:linear-gradient(135deg,$3)\"></div>}<h3>$1</h3><p>$2</p>${4:+<p class=\"muted\">$4</p>}</$tag>"
}
ss_row() { echo "<div class=\"row\"><span>$1</span><span>$2</span></div>"; }   # строка «название — значение»

# ---------- сборка сайта ----------
# ss_def_<вид> задаёт: SN (название), SC (цвет), ST (подпись к <title>), SH1/SH2 (главный экран), SBTN/SBTNTO (кнопка),
# SHOME (карточки главной), SP_S/SP_N/SP_I/SP_B (разделы: адрес, название, вступление, содержимое), SFOOT
ss_header() { # текущий раздел
  local o="<header><a class=\"logo\" href=\"/\">$SL</a><nav>" i on
  for i in 0 1 2; do on=""; [[ "$1" == "${SP_S[$i]}" ]] && on=' class="on"'; o+="<a$on href=\"/${SP_S[$i]}/\">${SP_N[$i]}</a>"; done
  echo "$o</nav></header>"
}
ss_footer() {
  local i o="<footer><span>© $(date +%Y) ${SFOOT:-$SN}</span>"
  for i in 0 1 2; do o+="<a href=\"/${SP_S[$i]}/\">${SP_N[$i]}</a>"; done
  echo "$o<a href=\"mailto:hello@$SD\">hello@$SD</a></footer>"
}
ss_contact_block() { # адрес/часы (необязательно) → блок «написать нам»
  echo "<section class=\"text\"><h2>$(L "Связаться с нами" "Get in touch")</h2>
<p>$(L "Пишите на почту — отвечаем в течение рабочего дня." "Drop us an email — we reply within one business day.")</p>
<p><a href=\"mailto:hello@$SD\">hello@$SD</a></p>${1:+<p class=\"muted\">$1</p>}
<a class=\"btn\" href=\"mailto:hello@$SD\">$(L "Написать письмо" "Send an email")</a></section>"
}

ss_site() { # вид, домен, каталог → страницы сайта (язык — SS_LANG: ru | en)
  local k="$1" dir="$3" i
  SD="$2"; mkdir -p "$dir"
  case "$k" in
    soon)
      SE=$(ss_kind_emoji soon); ss_favicon "$SE" "#111827" > "$dir/favicon.svg"
      ss_page "$SD" "#111" "<main style=\"min-height:100vh;display:grid;place-items:center;text-align:center\"><div><h1 style=\"font-weight:600\">$SD</h1><p class=\"muted\" style=\"font-size:17px\">$(L "Мы готовим что-то новое. Загляните чуть позже." "We are working on something new. Please check back soon.")</p><p><a href=\"mailto:hello@$SD\">hello@$SD</a></p></div></main>" > "$dir/index.html"
      return 0 ;;
    nginx) ss_nginx_page > "$dir/index.html"; return 0 ;;
  esac
  SFOOT=""; SBTN=""; SBTNTO=""; SL=""
  "ss_def_$k" || return 1
  SL="${SL:-$SN}"; SE=$(ss_kind_emoji "$k")
  SL="<span class=\"ico\">$SE</span>$SL"
  ss_favicon "$SE" "$SC" > "$dir/favicon.svg"
  ss_page "$SN${ST:+ — $ST}" "$SC" "$(ss_header "")
<main><section class=\"hero\"><h1>$SH1</h1><p>$SH2</p>${SBTN:+<a class=\"btn\" href=\"/$SBTNTO/\">$SBTN</a><a class=\"btn ghost\" href=\"/${SP_S[2]}/\">${SP_N[2]}</a>}</section>
<section class=\"grid\">
$SHOME
</section></main>
$(ss_footer)" > "$dir/index.html"
  for i in 0 1 2; do
    mkdir -p "$dir/${SP_S[$i]}"
    ss_page "${SP_N[$i]} — $SN" "$SC" "$(ss_header "${SP_S[$i]}")
<main><section class=\"page\"><h1>${SP_N[$i]}</h1><p>${SP_I[$i]}</p></section>
${SP_B[$i]}
</main>
$(ss_footer)" > "$dir/${SP_S[$i]}/index.html"
  done
}

ss_html() { # вид, домен → главная страница (для совместимости: весь сайт — ss_site)
  local t; t=$(mktemp -d); ss_site "$1" "$2" "$t"; cat "$t/index.html"; rm -rf "$t"
}

ss_nginx_page() {
  cat <<'EOF'
<!DOCTYPE html>
<html>
<head>
<title>Welcome to nginx!</title>
<style>
html { color-scheme: light dark; }
body { width: 35em; margin: 0 auto;
font-family: Tahoma, Verdana, Arial, sans-serif; }
</style>
</head>
<body>
<h1>Welcome to nginx!</h1>
<p>If you see this page, the nginx web server is successfully installed and
working. Further configuration is required.</p>

<p>For online documentation and support please refer to
<a href="http://nginx.org/">nginx.org</a>.<br/>
Commercial support is available at
<a href="http://nginx.com/">nginx.com</a>.</p>

<p><em>Thank you for using nginx.</em></p>
</body>
</html>
EOF
}

# ---------- сайты ----------
ss_def_blog() {
  SN=$(L "$(ss_pick "Медленные километры" "Заметки с дороги" "Дальше и ближе" "У окна в поезде" "Просёлки")" "$(ss_pick "Slow Miles" "Notes from the Road" "Far & Near" "Window Seat Diaries" "Backroads Journal")")
  SC=$(ss_pick "#b4562e" "#2f6f62" "#6d4c9f"); ST=""
  SP_S=(stories maps about); SP_N=("$(L Истории Stories)" "$(L Карты Maps)" "$(L "Об авторе" About)")
  SH1=$(L "Маленькие города, долгие поезда и хороший кофе." "Small towns, long trains and good coffee.")
  SH2=$(L "Личный дневник путешествий: честные заметки, неспешные маршруты и места, куда хочется вернуться." "A personal travel journal: honest notes, slow routes and the places that are worth a second visit.")
  SBTN=$(L "Читать истории" "Read the stories"); SBTNTO=stories
  local a b c
  a=$(ss_card "$(L "Три дня в горах" "Three days in the mountains")" "$(L "Что взять, где ночевать и какую тропу пройти ещё раз." "What to pack, where to sleep and the trail we would walk again.")" "#f3d9b1,#c98b5a" "$(L "8 минут" "8 min read")" "/stories/")
  b=$(ss_card "$(L "Ночной поезд: как это устроено" "The night train, explained")" "$(L "Билеты, купе и почему это лучше самолёта на коротких поездках." "Booking, cabins and why it beats flying on short trips.")" "#b9d8e8,#5f8fae" "$(L "6 минут" "6 min read")" "/stories/")
  c=$(ss_card "$(L "Неделя у моря в октябре" "A week by the sea in October")" "$(L "Тихие пляжи, закрытые кафе и лучшие закаты года." "Quiet beaches, closed cafés and the best sunsets of the year.")" "#d9e6c3,#7f9d5a" "$(L "5 минут" "5 min read")" "/stories/")
  SHOME="$a
$b
$c"
  SP_I=("$(L "Все заметки — от свежих к старым." "All notes, newest first.")" "$(L "Маршруты, которые мы прошли сами, с точками ночёвок и кафе." "Routes we have walked ourselves, with places to sleep and eat.")" "$(L "Кто пишет этот блог и почему." "Who writes this blog, and why.")")
  SP_B=("<section class=\"text\"><h2>$(L "Три дня в горах" "Three days in the mountains")</h2><p>$(L "Мы вышли рано утром, пока туман ещё лежал в долине. Первый день — двенадцать километров вдоль реки, ночёвка в гостевом доме с печкой. Второй — подъём к перевалу и самый красивый обед в жизни: хлеб, сыр и вид на три страны." "We left early, while the fog still sat in the valley. Day one was twelve kilometres along the river and a night in a guesthouse with a wood stove. Day two was the climb to the pass and the best lunch of our lives: bread, cheese and a view of three countries.")</p>
<h2>$(L "Ночной поезд: как это устроено" "The night train, explained")</h2><p>$(L "Билеты лучше брать за месяц, купе на двоих стоит почти как гостиница, а утром вы уже в центре города. Берите с собой воду, беруши и хорошую книгу." "Book about a month ahead; a two-berth cabin costs about the same as a hotel, and you wake up in the city centre. Bring water, earplugs and a good book.")</p>
<h2>$(L "Неделя у моря в октябре" "A week by the sea in October")</h2><p>$(L "Сезон закончился, а море ещё тёплое. Половина кафе закрыта, зато на пляже только мы и чайки." "The season is over but the water is still warm. Half the cafés are closed, and the beach belongs to us and the gulls.")</p></section>"
  "<section class=\"grid\">$(ss_card "$(L "Вдоль реки" "Along the river")" "$(L "42 км · 3 дня · лёгкий" "42 km · 3 days · easy")" "#cfe3d4,#5a8f6a")
$(ss_card "$(L "Через перевал" "Over the pass")" "$(L "28 км · 2 дня · средний" "28 km · 2 days · moderate")" "#e9d8c4,#a06d3b")
$(ss_card "$(L "Побережье" "The coast path")" "$(L "65 км · 5 дней · лёгкий" "65 km · 5 days · easy")" "#c9dcec,#4f7ca3")</section>"
  "<section class=\"text\"><p>$(L "Привет! Я пишу о путешествиях без спешки: поездами, пешком и на автобусах. Здесь нет рекламы и спонсорских постов — только места, которые понравились мне самому." "Hi! I write about travelling slowly: by train, on foot and by bus. No ads and no sponsored posts — only places I genuinely liked.")</p></section>
$(ss_contact_block)")
}

ss_def_portfolio() {
  SN=$(ss_pick "Atelier North" "Studio Fold" "Paper Lantern" "Kestrel Studio" "Linework")
  SC=$(ss_pick "#1f6feb" "#c2410c" "#0f766e"); ST="design"
  SP_S=(work process contact); SP_N=("$(L Работы Work)" "$(L Процесс Process)" "$(L Контакты Contact)")
  SH1=$(L "Дизайн продуктов и брендов для небольших команд." "Product and brand design for small teams.")
  SH2=$(L "Интерфейсы, айдентика и дизайн-системы — от первого эскиза до готового продукта." "Interfaces, identities and design systems — from the first sketch to the shipped product.")
  SBTN=$(L "Смотреть работы" "See the work"); SBTNTO=work; SFOOT="$SN · $(L "Открыты для новых проектов" "Available for new projects")"
  local a b c
  a=$(ss_card "$(L "Редизайн банковского приложения" "Banking app redesign")" "$(L "Меньше экранов, понятнее цифры, спокойнее цвета." "Fewer screens, clearer numbers, calmer colours.")" "#e0e7ff,#818cf8" "" "/work/")
  b=$(ss_card "$(L "Айдентика пекарни" "Bakery identity")" "$(L "Логотип, упаковка и рисованный шрифт." "Logo, packaging and a hand-drawn type set.")" "#fde68a,#f59e0b" "" "/work/")
  c=$(ss_card "$(L "Дизайн-система" "Design system")" "$(L "Компоненты и правила для растущей команды." "Components and guidelines for a growing SaaS team.")" "#ccfbf1,#14b8a6" "" "/work/")
  SHOME="$a
$b
$c"
  SP_I=("$(L "Избранные проекты последних лет." "Selected projects from recent years.")" "$(L "Как мы работаем — от первого звонка до запуска." "How we work — from the first call to launch.")" "$(L "Расскажите о задаче — пришлём оценку и сроки." "Tell us about your project — we will send an estimate and a timeline.")")
  SP_B=("<section class=\"grid\">$a
$b
$c
$(ss_card "$(L "Сайт для архитектурного бюро" "Architecture studio website")" "$(L "Сетка, фотографии и спокойная типографика." "A grid, photography and quiet typography.")" "#e5e7eb,#6b7280")</section>"
  "<section class=\"rows\">$(ss_row "1. $(L Знакомство Discovery)" "$(L "интервью, цели, ограничения" "interviews, goals, constraints")")
$(ss_row "2. $(L Эскизы Sketches)" "$(L "2–3 направления на выбор" "2–3 directions to choose from")")
$(ss_row "3. $(L Дизайн Design)" "$(L "макеты, прототип, тесты" "mock-ups, prototype, testing")")
$(ss_row "4. $(L Передача Handoff)" "$(L "файлы, гайд и поддержка" "files, guide and support")")</section>"
  "$(ss_contact_block "$(L "Работаем удалённо по всему миру." "We work remotely, worldwide.")")")
}

ss_def_photo() {
  SN=$(L "$(ss_pick "Мягкий свет" "Серебряный час" "Кадр и поле" "Северный свет" "Тихие кадры")" "$(ss_pick "Lumen Photography" "Silver Hour" "Frame & Field" "Northlight Photo" "Quiet Frames")")
  SC=$(ss_pick "#111827" "#7c2d12" "#1e3a8a"); ST=""
  SP_S=(portraits weddings landscapes); SP_N=("$(L Портреты Portraits)" "$(L Свадьбы Weddings)" "$(L Пейзажи Landscapes)")
  SH1=$(L "Свет, люди и места." "Light, people and places.")
  SH2=$(L "Портретная, свадебная и пейзажная съёмка. Естественный свет, без тяжёлой ретуши." "Portrait, wedding and landscape photography. Natural light, no heavy retouching.")
  SBTN=$(L "Портфолио" "Portfolio"); SBTNTO=portraits
  SHOME="$(ss_card "$(L Портреты Portraits)" "$(L "В студии и на улице." "Studio and outdoor sessions.")" "#fcd5ce,#9d6b53" "" "/portraits/")
$(ss_card "$(L Свадьбы Weddings)" "$(L "Весь день — спокойно и незаметно." "The whole day, quietly documented.")" "#e5e5e5,#6b7280" "" "/weddings/")
$(ss_card "$(L Пейзажи Landscapes)" "$(L "Печать и лицензии." "Prints and licensing.")" "#bfdbfe,#1e40af" "" "/landscapes/")"
  SP_I=("$(L "Съёмка длится около часа, в студии или там, где вам спокойно." "A session takes about an hour, in the studio or wherever you feel at ease.")" "$(L "Снимаю весь день — от сборов до последнего танца." "I cover the whole day — from getting ready to the last dance.")" "$(L "Печать на хлопковой бумаге, ограниченные тиражи." "Prints on cotton paper, limited editions.")")
  SP_B=("<section class=\"grid\">$(ss_card "$(L Студия Studio)" "$(L "Однотонный фон, мягкий свет." "Plain backdrop, soft light.")" "#f5e6e0,#b07a66")
$(ss_card "$(L "На улице" Outdoor)" "$(L "Парк, набережная, ваш район." "A park, the waterfront, your neighbourhood.")" "#e2ead9,#6f8f5a")
$(ss_card "$(L "Семейная" Family)" "$(L "Дома, без постановки." "At home, unstaged.")" "#f3e8d2,#a7865a")</section>
$(ss_contact_block)"
  "<section class=\"rows\">$(ss_row "$(L "Полдня" "Half day")" "$(L "до 5 часов съёмки" "up to 5 hours")")
$(ss_row "$(L "Весь день" "Full day")" "$(L "до 10 часов съёмки" "up to 10 hours")")
$(ss_row "$(L "Фотографии" "Photos")" "$(L "через 3–4 недели" "in 3–4 weeks")")</section>
$(ss_contact_block)"
  "<section class=\"grid\">$(ss_card "$(L "Северное море" "North Sea")" "30×40 · 50×70" "#c7d6e6,#3c5f86")
$(ss_card "$(L "Туман в долине" "Valley fog")" "30×40 · 50×70" "#dfe3e6,#7b8790")
$(ss_card "$(L "Сосны" "Pines")" "30×40 · 50×70" "#d4e2cf,#4b6b47")</section>
$(ss_contact_block)")
}

ss_def_podcast() {
  SN=$(L "$(ss_pick "Разговоры на кухне" "Вечерний эфир" "Длинные мысли" "Два стула")" "$(ss_pick "Kitchen Talks" "Late Signal" "Long Thoughts" "Two Chairs")")
  SC=$(ss_pick "#be123c" "#7e22ce" "#0e7490"); ST="podcast"
  SP_S=(episodes guests about); SP_N=("$(L Выпуски Episodes)" "$(L Гости Guests)" "$(L "О подкасте" About)")
  SH1=$(L "Неспешные разговоры о работе, книгах и городах." "Slow conversations about work, books and cities.")
  SH2=$(L "Новый выпуск каждую неделю. Слушайте в любом подкаст-приложении." "A new episode every week. Listen in any podcast app.")
  SBTN=$(L "Слушать выпуски" "Listen now"); SBTNTO=episodes
  local e1 e2 e3
  e1=$(ss_card "$(L "Выпуск 42. Как уйти в отпуск по-настоящему" "Episode 42. Taking a real holiday")" "$(L "О выгорании, планах и праве ничего не делать." "On burnout, plans and the right to do nothing.")" "" "$(L "58 минут" "58 min")" "/episodes/")
  e2=$(ss_card "$(L "Выпуск 41. Книги, которые мы перечитываем" "Episode 41. Books we reread")" "$(L "Пять книг и почему к ним возвращаешься." "Five books and why we keep coming back.")" "" "$(L "1 час 4 минуты" "1 h 4 min")" "/episodes/")
  e3=$(ss_card "$(L "Выпуск 40. Город без машины" "Episode 40. A city without a car")" "$(L "Велосипед, трамвай и пешком." "Bikes, trams and walking.")" "" "$(L "47 минут" "47 min")" "/episodes/")
  SHOME="$e1
$e2
$e3"
  SP_I=("$(L "Все выпуски — свежие сверху." "All episodes, newest first.")" "$(L "Люди, с которыми мы разговаривали." "People we have talked to.")" "$(L "Двое ведущих, кухонный стол и микрофоны." "Two hosts, a kitchen table and a pair of microphones.")")
  SP_B=("<section class=\"grid\">$e1
$e2
$e3
$(ss_card "$(L "Выпуск 39. Почему мы переезжаем" "Episode 39. Why we move")" "$(L "Истории слушателей." "Listener stories.")" "" "$(L "52 минуты" "52 min")")</section>"
  "<section class=\"rows\">$(ss_row "$(L "Анна, архитектор" "Anna, architect")" "$(L "выпуск 40" "episode 40")")
$(ss_row "$(L "Марк, книжный магазин" "Mark, bookseller")" "$(L "выпуск 41" "episode 41")")
$(ss_row "$(L "Ольга, психолог" "Olga, therapist")" "$(L "выпуск 42" "episode 42")")</section>"
  "<section class=\"text\"><p>$(L "Мы записываем подкаст с 2021 года. Без сценария и рекламы — просто разговоры, которые нам самим интересно слушать." "We have been recording since 2021. No script and no ads — just conversations we enjoy listening to ourselves.")</p></section>
$(ss_contact_block "$(L "Хотите прийти гостем — напишите." "Want to be a guest? Drop us a line.")")")
}

ss_def_cafe() {
  SN=$(L "$(ss_pick "Медный чайник" "Маленькая обжарка" "Утреннее зерно" "Кофе на углу" "Тёплый хлеб")" "$(ss_pick "Copper Kettle" "The Little Roastery" "Brew & Bloom" "Morning Grain" "Corner Cup")")
  SC=$(ss_pick "#8b4513" "#9a3412" "#3f6212"); ST=""
  SP_S=(menu hours find-us); SP_N=("$(L Меню Menu)" "$(L "Часы работы" Hours)" "$(L "Как найти" "Find us")")
  SH1=$(L "Свежеобжаренный кофе и хлеб из печи каждое утро." "Freshly roasted coffee and bread baked every morning.")
  SH2=$(L "Небольшое кафе по соседству. Приходите на завтрак, оставайтесь на вторую чашку." "A small neighbourhood café. Come for breakfast, stay for the second cup.")
  SBTN=$(L "Посмотреть меню" "See the menu"); SBTNTO=menu
  SHOME="$(ss_card "$(L Кофе Coffee)" "$(L "Эспрессо · Флэт уайт · Фильтр дня · Колд брю" "Espresso · Flat white · Filter of the day · Cold brew")" "" "" "/menu/")
$(ss_card "$(L Выпечка Bakery)" "$(L "Хлеб на закваске · Круассаны · Булочки с кардамоном · Сезонные тарты" "Sourdough · Croissants · Cardamom buns · Seasonal tarts")" "" "" "/menu/")
$(ss_card "$(L "Часы работы" Hours)" "$(L "Пн–Пт 7:30–19:00<br>Сб–Вс 9:00–18:00" "Mon–Fri 7:30–19:00<br>Sat–Sun 9:00–18:00")" "" "" "/hours/")"
  SP_I=("$(L "Обжариваем зерно сами, хлеб печём каждое утро." "We roast our own beans and bake bread every morning.")" "$(L "Открыты каждый день, кроме больших праздников." "Open every day except major holidays.")" "$(L "Мы в двух минутах от трамвайной остановки." "We are two minutes from the tram stop.")")
  SP_B=("<section class=\"rows\"><h2>$(L Кофе Coffee)</h2>$(ss_row "$(L Эспрессо Espresso)" "2.5")
$(ss_row "$(L "Флэт уайт" "Flat white")" "3.8")
$(ss_row "$(L "Фильтр дня" "Filter of the day")" "3.5")
$(ss_row "$(L "Колд брю" "Cold brew")" "4.0")
<h2>$(L Выпечка Bakery)</h2>$(ss_row "$(L "Хлеб на закваске" Sourdough)" "5.5")
$(ss_row "$(L Круассан Croissant)" "2.9")
$(ss_row "$(L "Булочка с кардамоном" "Cardamom bun")" "3.2")</section>"
  "<section class=\"rows\">$(ss_row "$(L "Понедельник — пятница" "Monday — Friday")" "7:30–19:00")
$(ss_row "$(L "Суббота — воскресенье" "Saturday — Sunday")" "9:00–18:00")
$(ss_row "$(L "Завтраки" Breakfast)" "$(L "до 12:00" "until 12:00")")</section>"
  "$(ss_contact_block "$(L "Заказы на торты и большие компании — по почте, за день." "Cakes and group bookings — by email, one day ahead.")")")
}

ss_def_flowers() {
  SN=$(L "$(ss_pick "Полевые цветы" "Пион и мята" "Зелёная комната" "Букет недели")" "$(ss_pick "Wild Stems" "Peony & Mint" "The Green Room" "Bloom Weekly")")
  SC=$(ss_pick "#be185d" "#15803d" "#a16207"); ST=""
  SP_S=(bouquets events contact); SP_N=("$(L Букеты Bouquets)" "$(L Мероприятия Events)" "$(L Контакты Contact)")
  SH1=$(L "Сезонные букеты и живые растения." "Seasonal bouquets and living plants.")
  SH2=$(L "Небольшая цветочная мастерская: собираем букеты из того, что цветёт прямо сейчас." "A small flower studio: we arrange bouquets from whatever is in bloom right now.")
  SBTN=$(L "Выбрать букет" "Choose a bouquet"); SBTNTO=bouquets
  SHOME="$(ss_card "$(L "Букет недели" "Bouquet of the week")" "$(L "Каждую пятницу — новый состав." "A new mix every Friday.")" "#fbcfe8,#db2777" "" "/bouquets/")
$(ss_card "$(L "Свадьбы и праздники" "Weddings and events")" "$(L "Оформление залов и столов." "Venue and table decoration.")" "#dcfce7,#16a34a" "" "/events/")
$(ss_card "$(L "Растения в горшках" "Potted plants")" "$(L "Для дома и офиса, с советами по уходу." "For home and office, with care tips.")" "#fef3c7,#ca8a04" "" "/bouquets/")"
  SP_I=("$(L "Собираем из сезонных цветов, доставка в день заказа." "Made from seasonal flowers, same-day delivery.")" "$(L "Оформим свадьбу, ужин или открытие." "We decorate weddings, dinners and openings.")" "$(L "Заказы принимаем по почте." "We take orders by email.")")
  SP_B=("<section class=\"grid\">$(ss_card "$(L "Маленький" Small)" "$(L "7–9 стеблей" "7–9 stems")" "#fce7f3,#ec4899" "$(L "от 35" "from 35")")
$(ss_card "$(L "Средний" Medium)" "$(L "15–19 стеблей" "15–19 stems")" "#ffe4e6,#e11d48" "$(L "от 55" "from 55")")
$(ss_card "$(L "Большой" Large)" "$(L "25 и больше" "25 and more")" "#fef9c3,#ca8a04" "$(L "от 85" "from 85")")</section>"
  "<section class=\"text\"><p>$(L "Приезжаем заранее, работаем с площадкой и забираем всё после праздника. Расскажите о дате и месте — пришлём идеи и смету." "We arrive early, work with the venue and clear up afterwards. Tell us the date and place — we will send ideas and a quote.")</p></section>"
  "$(ss_contact_block "$(L "Мастерская открыта Вт–Сб, 10:00–19:00." "The studio is open Tue–Sat, 10:00–19:00.")")")
}

ss_def_studio() {
  SN=$(ss_pick "Brightline Labs" "Northwind Dev" "Pixel Harbor" "Cobalt Works" "Softgrain")
  SC=$(ss_pick "#6d28d9" "#0369a1" "#047857"); ST=$(L "разработка" "software development")
  SP_S=(services cases team); SP_N=("$(L Услуги Services)" "$(L Проекты Cases)" "$(L Команда Team)")
  SH1=$(L "Делаем веб- и мобильные продукты." "We build web and mobile products.")
  SH2=$(L "Небольшая команда инженеров: исследование, дизайн, разработка и поддержка. Надёжные релизы без сюрпризов." "A small engineering team: discovery, design, development and support. Reliable releases, no surprises.")
  SBTN=$(L "Наши услуги" "Our services"); SBTNTO=services
  local a b c
  a=$(ss_card "$(L "Веб-приложения" "Web applications")" "$(L "Личные кабинеты, панели и внутренние сервисы." "Dashboards, portals and internal tools.")" "" "" "/services/")
  b=$(ss_card "$(L "Мобильные приложения" "Mobile apps")" "$(L "iOS и Android из одного кода." "iOS and Android, one codebase.")" "" "" "/services/")
  c=$(ss_card "$(L Поддержка Support)" "$(L "Мониторинг, обновления и доработки после запуска." "Monitoring, updates and improvements after launch.")" "" "" "/services/")
  SHOME="$a
$b
$c"
  SP_I=("$(L "Берём проекты целиком или усиливаем вашу команду." "We take on whole projects or extend your team.")" "$(L "Несколько проектов, о которых можно рассказать." "A few projects we can talk about.")" "$(L "Двенадцать человек в трёх часовых поясах." "Twelve people across three time zones.")")
  SP_B=("<section class=\"grid\">$a
$b
$c
$(ss_card "$(L "Аудит кода" "Code audit")" "$(L "Найдём узкие места и составим план." "We find bottlenecks and write a plan.")")</section>"
  "<section class=\"grid\">$(ss_card "$(L "Логистика" Logistics)" "$(L "Трекинг доставок для 40 складов." "Delivery tracking for 40 warehouses.")" "#ede9fe,#7c3aed")
$(ss_card "$(L "Медицина" Healthcare)" "$(L "Запись к врачу и напоминания." "Appointments and reminders.")" "#e0f2fe,#0284c7")
$(ss_card "$(L "Образование" Education)" "$(L "Платформа курсов на 20 тысяч учеников." "A course platform for 20,000 students.")" "#d1fae5,#059669")</section>"
  "<section class=\"rows\">$(ss_row "$(L "Разработка" Engineering)" "7")
$(ss_row "$(L "Дизайн" Design)" "2")
$(ss_row "$(L "Тестирование" QA)" "2")
$(ss_row "$(L "Менеджмент" "Project management")" "1")</section>
$(ss_contact_block)")
}

ss_def_school() {
  SN=$(L "$(ss_pick "Школа «Шаг»" "Курсы «Основа»" "Учебная мастерская" "Открытый класс")" "$(ss_pick "Stepwise School" "Groundwork Courses" "Open Class" "The Study Room")")
  SC=$(ss_pick "#4338ca" "#0f766e" "#b45309"); ST=""
  SP_S=(courses teachers schedule); SP_N=("$(L Курсы Courses)" "$(L Преподаватели Teachers)" "$(L Расписание Schedule)")
  SH1=$(L "Онлайн-курсы для тех, кто учится после работы." "Online courses for people who study after work.")
  SH2=$(L "Короткие уроки, практика каждую неделю и живые разборы с преподавателем." "Short lessons, weekly practice and live reviews with a teacher.")
  SBTN=$(L "Выбрать курс" "Choose a course"); SBTNTO=courses; SFOOT="$SN · $(L "Набор на весну открыт" "Spring enrolment is open")"
  local a b c
  a=$(ss_card "$(L "Английский для работы" "English for work")" "$(L "Письма, созвоны и презентации." "Emails, calls and presentations.")" "#e0e7ff,#6366f1" "$(L "8 недель" "8 weeks")" "/courses/")
  b=$(ss_card "$(L "Основы программирования" "Programming basics")" "$(L "Python с нуля до первого проекта." "Python from zero to a first project.")" "#ccfbf1,#0d9488" "$(L "10 недель" "10 weeks")" "/courses/")
  c=$(ss_card "$(L "Рисунок и композиция" "Drawing and composition")" "$(L "Скетчинг и цвет для начинающих." "Sketching and colour for beginners.")" "#fef3c7,#d97706" "$(L "6 недель" "6 weeks")" "/courses/")
  SHOME="$a
$b
$c"
  SP_I=("$(L "Все курсы — онлайн, в небольших группах." "All courses are online, in small groups.")" "$(L "Практики, которые любят объяснять." "Practitioners who enjoy explaining.")" "$(L "Занятия по вечерам и в выходные." "Classes in the evenings and at weekends.")")
  SP_B=("<section class=\"grid\">$a
$b
$c</section>
$(ss_contact_block "$(L "Запись на курс — по почте." "Enrol by email.")")"
  "<section class=\"grid\">$(ss_card "$(L "Елена" Helen)" "$(L "английский, 12 лет преподавания" "English, 12 years of teaching")")
$(ss_card "$(L "Дмитрий" David)" "$(L "Python, разработчик" "Python, software engineer")")
$(ss_card "$(L "Мария" Maria)" "$(L "рисунок, иллюстратор" "drawing, illustrator")")</section>"
  "<section class=\"rows\">$(ss_row "$(L "Английский для работы" "English for work")" "$(L "Вт, Чт · 19:30" "Tue, Thu · 19:30")")
$(ss_row "$(L "Основы программирования" "Programming basics")" "$(L "Пн, Ср · 20:00" "Mon, Wed · 20:00")")
$(ss_row "$(L "Рисунок и композиция" "Drawing and composition")" "$(L "Сб · 11:00" "Sat · 11:00")")</section>")
}

ss_def_app() {
  SN=$(ss_pick "Tasko" "Calmly" "Notebloom" "Habitly" "Focusly")
  SC=$(ss_pick "#2563eb" "#db2777" "#16a34a"); ST=$(L "спокойное планирование дня" "a calm way to plan your day")
  SP_S=(features pricing faq); SP_N=("$(L Возможности Features)" "$(L Цены Pricing)" "$(L Вопросы FAQ)")
  SH1=$(L "Планируй меньше. Успевай больше." "Plan less. Do more.")
  SH2=$(L "$SN хранит задачи, заметки и привычки в одном тихом месте. Без рекламы и шума." "$SN keeps your tasks, notes and habits in one quiet place. No ads, no noise.")
  SBTN=$(L "Возможности" "Features"); SBTNTO=features; SFOOT="$SN · $(L "Скоро в iOS и Android" "Coming soon to iOS and Android")"
  local a b c
  a=$(ss_card "$(L "Только сегодня" "Today view")" "$(L "Только то, что важно сегодня." "Only what matters for today.")" "" "" "/features/")
  b=$(ss_card "$(L "Работает без интернета" "Works offline")" "$(L "Данные остаются на твоём устройстве." "Your data stays on your device.")" "" "" "/features/")
  c=$(ss_card "$(L "Мягкие напоминания" "Gentle reminders")" "$(L "Подсказки, а не будильники." "Nudges, not alarms.")" "" "" "/features/")
  SHOME="$a
$b
$c"
  SP_I=("$(L "Всё, что нужно, и ничего лишнего." "Everything you need, nothing you don't.")" "$(L "Бесплатно для одного устройства." "Free on one device.")" "$(L "Ответы на частые вопросы." "Answers to common questions.")")
  SP_B=("<section class=\"grid\">$a
$b
$c
$(ss_card "$(L "Привычки" Habits)" "$(L "Отмечай дни, без рейтингов и соревнований." "Track your days, no streak pressure.")")</section>"
  "<section class=\"grid\">$(ss_card "$(L Бесплатно Free)" "$(L "Одно устройство, все основные функции." "One device, all the essentials.")" "" "0")
$(ss_card Plus "$(L "Синхронизация, темы, экспорт." "Sync, themes and export.")" "" "$(L "3 в месяц" "3 / month")")
$(ss_card "$(L Семья Family)" "$(L "До 5 человек, общие списки." "Up to 5 people, shared lists.")" "" "$(L "6 в месяц" "6 / month")")</section>"
  "<section class=\"text\"><h2>$(L "Когда выйдет приложение?" "When will the app be out?")</h2><p>$(L "Мы заканчиваем тестирование. Напишите нам — сообщим о запуске." "We are finishing testing. Email us and we will let you know at launch.")</p>
<h2>$(L "Где хранятся данные?" "Where is my data stored?")</h2><p>$(L "На вашем устройстве. Синхронизация шифруется." "On your device. Sync is end-to-end encrypted.")</p></section>
$(ss_contact_block)")
}

ss_def_docs() {
  SN=$(ss_pick "Fluxkit" "Tinyqueue" "Gridwork" "Lumen CLI" "Parcel Lite")
  SC=$(ss_pick "#0969da" "#8250df" "#1a7f37"); ST=$(L "документация" "documentation"); SL="$SN <span class=\"muted\">docs</span>"
  local pkg; pkg=$(echo "$SN" | tr 'A-Z ' 'a-z-')
  SP_S=(guide api changelog); SP_N=("$(L Руководство Guide)" "API" "$(L "Что нового" Changelog)")
  SH1=$(L "Быстрый старт" "Getting started")
  SH2=$(L "$SN — небольшой набор инструментов с открытым кодом. Здесь — установка, настройка и первые шаги." "$SN is a small open-source toolkit. This guide covers installation, configuration and the first steps.")
  SBTN=$(L "Открыть руководство" "Read the guide"); SBTNTO=guide; SFOOT="$SN contributors · MIT License"
  SHOME="$(ss_card "$(L "1. Установка" "1. Install")" "<code>npm install $pkg</code>" "" "" "/guide/")
$(ss_card "$(L "2. Настройка" "2. Configure")" "$(L "Создай файл настроек и задай значения по умолчанию." "Create a config file and set your defaults.")" "" "" "/guide/")
$(ss_card "$(L "3. Запуск" "3. Run")" "$(L "Запусти сервер разработки и открой панель." "Start the dev server and open the dashboard.")" "" "" "/guide/")"
  SP_I=("$(L "От установки до первого запуска — за пять минут." "From install to the first run in five minutes.")" "$(L "Основные функции и параметры." "Core functions and options.")" "$(L "Изменения по версиям." "Changes by version.")")
  SP_B=("<section class=\"text\"><h2>$(L Установка Installation)</h2><pre>npm install $pkg</pre>
<h2>$(L Настройка Configuration)</h2><pre>// $pkg.config.js
export default {
  port: 3000,
  logLevel: \"info\"
}</pre>
<h2>$(L Запуск Run)</h2><pre>npx $pkg dev</pre></section>"
  "<section class=\"text\"><h2>create(options)</h2><p>$(L "Создаёт экземпляр с настройками." "Creates an instance with the given options.")</p><pre>import { create } from \"$pkg\"
const app = create({ port: 3000 })</pre>
<h2>app.start()</h2><p>$(L "Запускает сервер и возвращает Promise." "Starts the server and returns a Promise.")</p></section>"
  "<section class=\"rows\">$(ss_row "2.4.0" "$(L "кэширование, ускорение сборки" "caching, faster builds")")
$(ss_row "2.3.2" "$(L "исправления для Windows" "Windows fixes")")
$(ss_row "2.3.0" "$(L "новая команда init" "new init command")")
$(ss_row "2.2.0" "$(L "поддержка плагинов" "plugin support")")</section>")
}
# ---------- ещё сайты-заглушки: описаны коротко, страницы собирает ss_spec ----------
# Не переводится словарём. Строки описания: «КЛЮЧ: значения через |», русский и английский текст — парами.
#   NR/NE: названия через ;      C: цвета        E: значок      T: подпись к <title> (ru|en)
#   NAV: адрес|ru|en (3 раза)    H1/H2: главный экран (ru|en)   BTN: ru|en|адрес раздела
#   HOME: заголовок ru|en|текст ru|en|градиент|адрес          I1..I3: вступление раздела (ru|en)
#   C1..C3: карточка ru|en|текст ru|en|градиент|подпись ru|en  R1..R3: строка ru|en|значение ru|en
#   X1..X3: абзац ru|en           CN: подпись к контактам (ru|en)   F: подвал (ru|en)
# {N} в текстах — название сайта.

ss_spec() {
  local line key val i f=() nr=() ne=() cs=() em="" note="" cards=("" "" "") rows=("" "" "") text=("" "" "") b
  SP_S=(); SP_N=(); SP_I=("" "" ""); SP_B=("" "" ""); SHOME=""; ST=""; SFOOT=""
  while IFS= read -r line; do
    [[ -n "$line" && "$line" == *": "* ]] || continue
    key="${line%%: *}"; val="${line#*: }"
    IFS='|' read -r -a f <<< "$val"
    case "$key" in
      NR) IFS=';' read -r -a nr <<< "$val" ;;
      NE) IFS=';' read -r -a ne <<< "$val" ;;
      C)  read -r -a cs <<< "$val" ;;
      E)  em="$val" ;;
      T)  ST=$(L "${f[0]}" "${f[1]}") ;;
      F)  SFOOT=$(L "${f[0]}" "${f[1]}") ;;
      NAV) SP_S+=("${f[0]}"); SP_N+=("$(L "${f[1]}" "${f[2]}")") ;;
      H1) SH1=$(L "${f[0]}" "${f[1]}") ;;
      H2) SH2=$(L "${f[0]}" "${f[1]}") ;;
      BTN) SBTN=$(L "${f[0]}" "${f[1]}"); SBTNTO="${f[2]}" ;;
      HOME) SHOME+="$(ss_card "$(L "${f[0]}" "${f[1]}")" "$(L "${f[2]}" "${f[3]}")" "${f[4]}" "" "/${f[5]}/")"$'\n' ;;
      I[123]) i=$(( ${key#I} - 1 )); SP_I[i]=$(L "${f[0]}" "${f[1]}") ;;
      C[123]) i=$(( ${key#C} - 1 )); cards[i]+="$(ss_card "$(L "${f[0]}" "${f[1]}")" "$(L "${f[2]}" "${f[3]}")" "${f[4]:-}" "$( [[ -n "${f[5]:-}" ]] && L "${f[5]}" "${f[6]:-${f[5]}}")")"$'\n' ;;
      R[123]) i=$(( ${key#R} - 1 )); rows[i]+="$(ss_row "$(L "${f[0]}" "${f[1]}")" "$(L "${f[2]}" "${f[3]:-${f[2]}}")")"$'\n' ;;
      X[123]) i=$(( ${key#X} - 1 )); text[i]+="<p>$(L "${f[0]}" "${f[1]}")</p>" ;;
      CN) note=$(L "${f[0]}" "${f[1]}") ;;
    esac
  done
  if [[ "$SS_LANG" == ru ]]; then SN="${nr[RANDOM % ${#nr[@]}]}"; else SN="${ne[RANDOM % ${#ne[@]}]}"; fi
  SC="${cs[RANDOM % ${#cs[@]}]}"   # значок — ss_kind_emoji
  SH1="${SH1//\{N\}/$SN}"; SH2="${SH2//\{N\}/$SN}"; SFOOT="${SFOOT//\{N\}/$SN}"
  for i in 0 1 2; do
    b=""
    [[ -n "${text[i]}" ]] && b+="<section class=\"text\">${text[i]//\{N\}/$SN}</section>"$'\n'
    [[ -n "${cards[i]}" ]] && b+="<section class=\"grid\">${cards[i]}</section>"$'\n'
    [[ -n "${rows[i]}" ]] && b+="<section class=\"rows\">${rows[i]}</section>"$'\n'
    (( i == 2 )) && b+="$(ss_contact_block "$note")"
    SP_B[i]="$b"
  done
}

# ---------- личные сайты ----------
ss_def_recipes() { ss_spec <<'S'
NR: Домашняя кухня;Тёплый стол;Суп и хлеб;Кухня по выходным
NE: Home Kitchen Notes;The Warm Table;Soup & Bread;Weekend Kitchen
C: #c2410c #b45309 #15803d
E: 🍲
NAV: recipes|Рецепты|Recipes
NAV: seasonal|Сезонное|Seasonal
NAV: about|Об авторе|About
H1: Простые рецепты на каждый день.|Simple recipes for every day.
H2: Готовлю дома, пробую по три раза и пишу только то, что получилось.|I cook at home, test everything three times and only post what works.
BTN: Все рецепты|All recipes|recipes
HOME: Сырники как у бабушки|Grandma's cottage cheese pancakes|Пять ингредиентов и двадцать минут.|Five ingredients, twenty minutes.|#fde68a,#f59e0b|recipes
HOME: Тыквенный суп|Pumpkin soup|С имбирём и поджаренными семечками.|With ginger and toasted seeds.|#fed7aa,#ea580c|seasonal
HOME: Хлеб без замеса|No-knead bread|Тесто вечером, хлеб к завтраку.|Mix at night, bake for breakfast.|#e7e5e4,#a8a29e|recipes
I1: Всё, что я готовлю чаще всего.|Everything I cook most often.
I2: Что готовить из того, что сейчас на рынке.|What to cook with what is at the market now.
I3: Кто пишет этот блог.|Who writes this blog.
C1: Сырники|Cottage cheese pancakes|Пять ингредиентов, сковорода и двадцать минут.|Five ingredients, one pan, twenty minutes.|#fde68a,#f59e0b|20 минут|20 min
C1: Хлеб без замеса|No-knead bread|Минимум усилий, хрустящая корка.|Minimal effort, a crackling crust.|#e7e5e4,#a8a29e|12 часов|12 hours
C1: Паста с томатами|Tomato pasta|Ужин из того, что есть в шкафу.|Dinner from the cupboard.|#fecaca,#dc2626|15 минут|15 min
C1: Овсяное печенье|Oat cookies|Без миксера и сложных продуктов.|No mixer, no fancy ingredients.|#f5f5dc,#d4a373|30 минут|30 min
R2: Осень|Autumn|тыква, яблоки, грибы|pumpkin, apples, mushrooms
R2: Зима|Winter|цитрусы, капуста, корнеплоды|citrus, cabbage, root vegetables
R2: Весна|Spring|зелень, редис, щавель|greens, radishes, sorrel
R2: Лето|Summer|ягоды, томаты, кабачки|berries, tomatoes, courgettes
X3: Привет! Я готовлю для семьи из четырёх человек и не люблю сложные рецепты. Здесь только то, что можно повторить после работы.|Hi! I cook for a family of four and dislike complicated recipes. Everything here can be made after a working day.
S
}

ss_def_books() { ss_spec <<'S'
NR: Полка у окна;Прочитано;Книжный дневник;Страница сорок два
NE: The Window Shelf;Finished Reading;Book Diary;Page Forty-Two
C: #7c2d12 #1e3a8a #365314
E: 📚
NAV: reviews|Рецензии|Reviews
NAV: lists|Подборки|Lists
NAV: about|О блоге|About
H1: Книги, которые стоит дочитать.|Books worth finishing.
H2: Короткие честные рецензии и подборки для тех, кто читает в дороге.|Short honest reviews and reading lists for people who read on the go.
BTN: Читать рецензии|Read the reviews|reviews
HOME: Новое за месяц|New this month|Четыре книги, о которых хочется рассказать.|Four books worth talking about.|#fde68a,#b45309|reviews
HOME: Для отпуска|For the holidays|Лёгкие, но не глупые.|Light, but not silly.|#bae6fd,#0369a1|lists
HOME: Нон-фикшн|Non-fiction|Наука, история и люди.|Science, history and people.|#d9f99d,#4d7c0f|lists
I1: Свежие рецензии сверху.|Latest reviews first.
I2: Подборки по настроению и поводу.|Lists for every mood and occasion.
I3: Как появился этот блог.|How this blog started.
C1: Тихий город|The Quiet Town|Роман о маленьком городе и большой семье.|A novel about a small town and a big family.||★★★★☆|★★★★☆
C1: Как устроены реки|How Rivers Work|Научпоп, который читается как детектив.|Popular science that reads like a thriller.||★★★★★|★★★★★
C1: Северный дневник|The Northern Diary|Путевые заметки с полярной станции.|Travel notes from a polar station.||★★★☆☆|★★★☆☆
R2: В дорогу|For the road|5 книг|5 books
R2: Для вечера|For the evening|7 книг|7 books
R2: Для подростков|For teenagers|6 книг|6 books
R2: О работе|About work|4 книги|4 books
X3: Я веду этот блог с 2019 года и прочитала с тех пор больше трёхсот книг. Рецензии пишу коротко — чтобы было понятно, стоит ли браться.|I started this blog in 2019 and have read over three hundred books since. Reviews are short — just enough to tell whether a book is worth picking up.
S
}

ss_def_music() { ss_spec <<'S'
NR: Анна Северова;Тихий берег;Квартет «Вечер»;Ден Морозов
NE: Anna North;Quiet Shore;The Evening Quartet;Dan Frost
C: #7e22ce #be123c #0f766e
E: 🎵
NAV: music|Музыка|Music
NAV: concerts|Концерты|Concerts
NAV: contact|Контакты|Contact
H1: Акустическая музыка для долгих вечеров.|Acoustic music for long evenings.
H2: Новый альбом уже на всех площадках. Весной — небольшой тур по камерным залам.|The new album is out everywhere. A small tour of intimate venues this spring.
BTN: Слушать|Listen|music
HOME: Новый альбом|New album|Десять песен, записанных за одну неделю.|Ten songs recorded in a single week.|#e9d5ff,#7e22ce|music
HOME: Весенний тур|Spring tour|Шесть городов, маленькие залы.|Six cities, small rooms.|#fecdd3,#be123c|concerts
HOME: Сессии|Sessions|Живые записи из студии.|Live recordings from the studio.|#ccfbf1,#0f766e|music
I1: Альбомы и синглы.|Albums and singles.
I2: Ближайшие выступления.|Upcoming shows.
I3: Концерты, интервью и совместные проекты.|Bookings, interviews and collaborations.
C1: Тихая вода|Still Water|Альбом · 10 песен|Album · 10 songs|#e9d5ff,#7e22ce|2026|2026
C1: Окна|Windows|Сингл|Single|#fecdd3,#be123c|2025|2025
C1: Дом у моря|House by the Sea|Альбом · 9 песен|Album · 9 songs|#bae6fd,#0369a1|2024|2024
R2: 14 марта|14 March|Камерный зал|Chamber hall
R2: 21 марта|21 March|Клуб «Платформа»|Platform Club
R2: 4 апреля|4 April|Летний театр|Summer Theatre
CN: Агентам и организаторам — по почте.|Agents and promoters — please email.
S
}

ss_def_garden() { ss_spec <<'S'
NR: Шесть соток;Грядка и лейка;Сад у реки;Зелёный дневник
NE: The Allotment Diary;Seed & Soil;Riverside Garden;Green Notes
C: #15803d #4d7c0f #a16207
E: 🌱
NAV: calendar|Календарь|Calendar
NAV: plants|Растения|Plants
NAV: about|О саде|About
H1: Огород без лишних хлопот.|Growing food without the fuss.
H2: Что сажать, когда поливать и как пережить первую зиму — по опыту нашего сада.|What to plant, when to water and how to get through the first winter — from our own garden.
BTN: Календарь посадок|Planting calendar|calendar
HOME: Март|March|Рассада томатов и перцев.|Tomato and pepper seedlings.|#dcfce7,#16a34a|calendar
HOME: Компост|Compost|Как сделать за одно лето.|How to make it in one summer.|#fef3c7,#a16207|plants
HOME: Теплица|Greenhouse|Плёнка, поликарбонат или стекло.|Film, polycarbonate or glass.|#e0f2fe,#0284c7|plants
I1: Работы по месяцам.|Jobs month by month.
I2: Что растёт у нас и как.|What we grow and how.
I3: Наш сад и мы.|Our garden and us.
R1: Март|March|рассада, обрезка|seedlings, pruning
R1: Апрель|April|ранняя зелень, картофель|early greens, potatoes
R1: Май|May|высадка рассады|planting out
R1: Июнь|June|полив, мульча|watering, mulching
C2: Томаты|Tomatoes|Шесть сортов, два из них — свои семена.|Six varieties, two from saved seed.|#fecaca,#dc2626
C2: Кабачки|Courgettes|Три куста на семью — более чем достаточно.|Three plants feed a family — more than enough.|#d9f99d,#65a30d
C2: Клубника|Strawberries|Обновляем грядку раз в три года.|We renew the bed every three years.|#fecdd3,#e11d48
X3: Сад достался нам заросшим, и первые два года мы просто учились. Теперь делимся тем, что работает.|The garden came to us overgrown, and the first two years were all learning. Now we share what works.
S
}

ss_def_running() { ss_spec <<'S'
NR: Каждое утро пять;Длинная дистанция;Бег без спешки;Беговой дневник
NE: Five Every Morning;The Long Run;Easy Miles;Running Log
C: #ea580c #0284c7 #16a34a
E: 🏃
NAV: plans|Планы|Plans
NAV: races|Старты|Races
NAV: about|Обо мне|About
H1: От первой пробежки до марафона.|From the first jog to a marathon.
H2: Планы тренировок для занятых людей и честные отчёты со стартов.|Training plans for busy people and honest race reports.
BTN: Выбрать план|Choose a plan|plans
HOME: Первые 5 км|First 5K|Восемь недель, три пробежки в неделю.|Eight weeks, three runs a week.|#fed7aa,#ea580c|plans
HOME: Полумарафон|Half marathon|План на 12 недель.|A 12-week plan.|#bae6fd,#0284c7|plans
HOME: Отчёты|Race reports|Как прошли старты этого года.|How this year's races went.|#bbf7d0,#16a34a|races
I1: Планы для разных уровней.|Plans for every level.
I2: Старты этого сезона.|This season's races.
I3: Кто пишет этот блог.|Who writes this blog.
C1: 5 км|5K|Для тех, кто начинает с нуля.|For complete beginners.|#fed7aa,#ea580c|8 недель|8 weeks
C1: 10 км|10K|Добавляем темповые пробежки.|Adding tempo runs.|#fde68a,#ca8a04|10 недель|10 weeks
C1: Полумарафон|Half marathon|Длинные выходные и восстановление.|Long weekend runs and recovery.|#bae6fd,#0284c7|12 недель|12 weeks
R2: Весенний забег|Spring 10K|10 км · 48:12|10 km · 48:12
R2: Городской полумарафон|City half marathon|21,1 км · 1:47:30|21.1 km · 1:47:30
R2: Трейл в лесу|Forest trail|15 км · 1:31:05|15 km · 1:31:05
X3: Я начал бегать в тридцать пять, чтобы просто выходить из дома. Через три года пробежал первый марафон. Пишу для тех, кто тоже начинает поздно.|I started running at thirty-five, just to get out of the house. Three years later I finished my first marathon. I write for others who start late.
S
}

# ---------- еда и отдых ----------
ss_def_bakery() { ss_spec <<'S'
NR: Хлебная лавка;Пекарня у моста;Тёплая корка;Утренняя пекарня
NE: Bread Corner;Bridge Street Bakery;Warm Crust;Early Bird Bakery
C: #a16207 #9a3412 #7c2d12
E: 🥐
NAV: bread|Хлеб|Bread
NAV: cakes|Торты|Cakes
NAV: visit|Как найти|Visit us
H1: Хлеб на закваске и выпечка с утра.|Sourdough bread and fresh pastries every morning.
H2: Печём маленькими партиями из муки местной мельницы. Открываемся в семь.|Baked in small batches with flour from a local mill. Open from seven.
BTN: Что сегодня в печи|What's baking today|bread
HOME: Хлеб|Bread|Пшеничный, ржаной, с семечками.|Wheat, rye and seeded loaves.|#fde68a,#ca8a04|bread
HOME: Выпечка|Pastries|Круассаны, улитки, булочки.|Croissants, swirls and buns.|#fed7aa,#ea580c|bread
HOME: Торты на заказ|Cakes to order|За два дня до праздника.|Two days ahead of the party.|#fbcfe8,#db2777|cakes
I1: Ассортимент меняется по дням недели.|The range changes through the week.
I2: Торты на день рождения, свадьбу или просто так.|Cakes for birthdays, weddings or no reason at all.
I3: Мы на углу у моста, вход со двора.|We are on the corner by the bridge, entrance from the courtyard.
R1: Пшеничный на закваске|Wheat sourdough|4.5
R1: Ржаной с тмином|Rye with caraway|4.2
R1: С семечками|Seeded loaf|4.8
R1: Круассан|Croissant|2.6
C2: Шоколадный|Chocolate|Бисквит, ганаш, ягоды.|Sponge, ganache, berries.|#e7d4c0,#7c2d12|от 1 кг|from 1 kg
C2: Медовик|Honey cake|Десять коржей и сметанный крем.|Ten layers and sour cream frosting.|#fde68a,#ca8a04|от 1 кг|from 1 kg
C2: Ягодный|Berry|Лёгкий крем и сезонные ягоды.|Light cream and seasonal berries.|#fecdd3,#e11d48|от 1 кг|from 1 kg
CN: Открыты каждый день с 7:00 до 19:00.|Open daily from 7:00 to 19:00.
S
}

ss_def_restaurant() { ss_spec <<'S'
NR: Северный стол;Дом на набережной;Огонь и соль;Ужин у Марты
NE: The Northern Table;Riverside House;Fire & Salt;Martha's Kitchen
C: #991b1b #1e3a8a #3f6212
E: 🍽
NAV: menu|Меню|Menu
NAV: wine|Вино|Wine
NAV: booking|Бронь|Booking
H1: Сезонная кухня и открытый огонь.|Seasonal cooking over an open fire.
H2: Небольшой ресторан на двадцать столов. Меню меняется вместе с рынком.|A small restaurant with twenty tables. The menu follows the market.
BTN: Посмотреть меню|See the menu|menu
HOME: Ужин|Dinner|Со вторника по субботу, с 18:00.|Tuesday to Saturday, from 18:00.|#fecaca,#991b1b|menu
HOME: Дегустационный сет|Tasting menu|Семь блюд от шефа.|Seven courses from the chef.|#e0e7ff,#3730a3|menu
HOME: Винная карта|Wine list|Небольшие хозяйства и натуральные вина.|Small producers and natural wines.|#ede9fe,#6d28d9|wine
I1: Меню этой недели.|This week's menu.
I2: Около восьмидесяти позиций, половина — по бокалам.|About eighty wines, half of them by the glass.
I3: Столы бронируем по почте.|Tables are booked by email.
R1: Свекла, козий сыр, орехи|Beetroot, goat's cheese, walnuts|9
R1: Тыквенный суп|Pumpkin soup|8
R1: Форель на углях|Charcoal trout|19
R1: Утка, вишня, пастернак|Duck, cherry, parsnip|24
R1: Яблочный тарт|Apple tart|8
R2: Белое по бокалам|White by the glass|от 7|from 7
R2: Красное по бокалам|Red by the glass|от 8|from 8
R2: Игристое|Sparkling|от 9|from 9
CN: Вт–Сб, 18:00–23:00. Группы больше 8 человек — по договорённости.|Tue–Sat, 18:00–23:00. Groups over 8 by arrangement.
S
}

ss_def_hotel() { ss_spec <<'S'
NR: Дом у озера;Гостевой дом «Сосны»;Старая пристань;Тихая гавань
NE: Lakeside House;The Pines Guesthouse;Old Pier Inn;Quiet Harbour
C: #0f766e #1e40af #92400e
E: 🏡
NAV: rooms|Номера|Rooms
NAV: around|Что рядом|Around
NAV: contact|Бронирование|Booking
H1: Восемь номеров у воды.|Eight rooms by the water.
H2: Небольшой гостевой дом с завтраками, лодками и тишиной.|A small guesthouse with breakfasts, boats and quiet.
BTN: Посмотреть номера|See the rooms|rooms
HOME: Номера|Rooms|С видом на озеро или сад.|Lake or garden view.|#ccfbf1,#0f766e|rooms
HOME: Завтраки|Breakfast|Домашние, с местными продуктами.|Homemade, with local produce.|#fef3c7,#d97706|rooms
HOME: Прогулки|Walks|Тропы вокруг озера и лодки напрокат.|Lake trails and boats to hire.|#dbeafe,#2563eb|around
I1: Во всех номерах — своя ванная и тёплый пол.|Every room has its own bathroom and underfloor heating.
I2: Чем заняться в округе.|Things to do nearby.
I3: Бронирование по почте — подтверждаем в течение дня.|Book by email — we confirm within a day.
C1: Двухместный|Double|Вид на сад, 18 м².|Garden view, 18 m².|#dcfce7,#16a34a|от 70 за ночь|from 70 a night
C1: С видом на озеро|Lake view|Балкон, 22 м².|Balcony, 22 m².|#dbeafe,#2563eb|от 95 за ночь|from 95 a night
C1: Семейный|Family|Две комнаты, до 4 гостей.|Two rooms, up to 4 guests.|#fef3c7,#d97706|от 120 за ночь|from 120 a night
R2: Тропа вокруг озера|Lake trail|7 км|7 km
R2: Прокат лодок|Boat hire|у пристани|at the pier
R2: Старая церковь|Old church|15 минут пешком|15 min walk
CN: Заезд с 14:00, выезд до 12:00.|Check-in from 14:00, check-out by 12:00.
S
}

# ---------- услуги ----------
ss_def_barber() { ss_spec <<'S'
NR: Бритва и ножницы;Барбершоп «Угол»;Мастерская стрижки;Старая школа
NE: Blade & Comb;Corner Barbers;The Cutting Room;Old School Barbers
C: #111827 #7c2d12 #1e3a8a
E: ✂
NAV: services|Услуги|Services
NAV: team|Мастера|Barbers
NAV: visit|Запись|Book
H1: Классические стрижки без суеты.|Classic haircuts, no fuss.
H2: Стрижка, борода и горячее полотенце. Работаем по записи и без неё.|Haircuts, beard trims and hot towels. Appointments and walk-ins welcome.
BTN: Цены|Prices|services
HOME: Стрижка|Haircut|Машинка и ножницы.|Clippers and scissors.|#e5e7eb,#374151|services
HOME: Борода|Beard|Форма, контур, масло.|Shape, line-up and oil.|#fde68a,#92400e|services
HOME: Мастера|Barbers|Пять человек, у каждого свой стиль.|Five barbers, five styles.|#dbeafe,#1e40af|team
I1: Цены без скрытых доплат.|Prices with no surprises.
I2: Команда.|The team.
I3: Записаться можно по почте или просто прийти.|Book by email or just walk in.
R1: Мужская стрижка|Men's haircut|25
R1: Стрижка машинкой|Clipper cut|18
R1: Борода|Beard trim|15
R1: Стрижка и борода|Haircut and beard|35
C2: Алексей|Alex|Классика и фейды.|Classic cuts and fades.||12 лет у кресла|12 years in the chair
C2: Игорь|Igor|Бороды и бритьё.|Beards and shaves.||8 лет|8 years
C2: Сергей|Sam|Длинные стрижки.|Longer styles.||6 лет|6 years
CN: Пн–Сб, 10:00–21:00.|Mon–Sat, 10:00–21:00.
S
}

ss_def_repair() { ss_spec <<'S'
NR: Сервис «Отвёртка»;Ремонт за углом;Мастерская гаджетов;Починим
NE: Screwdriver Repair;Fix It Corner;Gadget Workshop;Mend & Go
C: #0369a1 #4338ca #15803d
E: 🔧
NAV: services|Услуги|Services
NAV: prices|Цены|Prices
NAV: contact|Контакты|Contact
H1: Чиним телефоны, ноутбуки и технику.|We fix phones, laptops and appliances.
H2: Диагностика бесплатно, большинство ремонтов — в тот же день. Гарантия на работу.|Free diagnostics, most repairs done the same day. Every repair is guaranteed.
BTN: Что мы чиним|What we fix|services
HOME: Телефоны|Phones|Экраны, батареи, разъёмы.|Screens, batteries, ports.|#dbeafe,#2563eb|services
HOME: Ноутбуки|Laptops|Чистка, клавиатуры, SSD.|Cleaning, keyboards, SSD upgrades.|#e0e7ff,#4f46e5|services
HOME: Цены|Prices|Скажем точную цену до ремонта.|Exact price before we start.|#dcfce7,#16a34a|prices
I1: Работаем с большинством марок.|We work with most brands.
I2: Окончательная цена — после бесплатной диагностики.|Final price after free diagnostics.
I3: Приносите технику или пишите на почту.|Bring your device in or email us.
C1: Замена экрана|Screen replacement|От 40 минут.|From 40 minutes.|#dbeafe,#2563eb
C1: Замена батареи|Battery replacement|За 30 минут.|In 30 minutes.|#fef3c7,#d97706
C1: Чистка ноутбука|Laptop cleaning|Тихо и прохладно снова.|Quiet and cool again.|#e0e7ff,#4f46e5
C1: Восстановление данных|Data recovery|С разбитых и залитых устройств.|From broken or water-damaged devices.|#fce7f3,#db2777
R2: Диагностика|Diagnostics|бесплатно|free
R2: Экран телефона|Phone screen|от 45|from 45
R2: Батарея|Battery|от 30|from 30
R2: Чистка ноутбука|Laptop cleaning|35
CN: Пн–Пт 10:00–20:00, Сб 11:00–17:00.|Mon–Fri 10:00–20:00, Sat 11:00–17:00.
S
}

ss_def_autoservice() { ss_spec <<'S'
NR: Автосервис «Гараж 12»;Масло и ключ;Мастерская на объездной;Шиномонтаж и сервис
NE: Garage 12;Oil & Wrench;Ringroad Motors;Tyre & Service Co.
C: #b91c1c #1e3a8a #374151
E: 🚗
NAV: services|Услуги|Services
NAV: prices|Цены|Prices
NAV: contact|Запись|Booking
H1: Обслуживание и ремонт без сюрпризов.|Servicing and repairs, no surprises.
H2: Согласуем каждую работу заранее и показываем старые детали.|Every job is agreed in advance, and we show you the old parts.
BTN: Услуги|Services|services
HOME: ТО|Servicing|Масло, фильтры, проверка.|Oil, filters, inspection.|#fee2e2,#b91c1c|services
HOME: Шины|Tyres|Сезонная замена и хранение.|Seasonal swaps and storage.|#e5e7eb,#374151|services
HOME: Диагностика|Diagnostics|Компьютерная и на подъёмнике.|Computer and on the lift.|#dbeafe,#1e40af|prices
I1: Легковые и небольшие фургоны.|Cars and small vans.
I2: Цены за работу, без запчастей.|Labour prices, parts not included.
I3: Записывайтесь заранее — в сезон очередь.|Book ahead — it gets busy in season.
C1: Замена масла|Oil change|С фильтром, 30 минут.|With filter, 30 minutes.|#fee2e2,#b91c1c
C1: Тормоза|Brakes|Колодки и диски.|Pads and discs.|#e5e7eb,#374151
C1: Подвеска|Suspension|Диагностика и ремонт.|Diagnostics and repair.|#dbeafe,#1e40af
R2: Замена масла|Oil change|25
R2: Шиномонтаж (4 колеса)|Tyre change (4 wheels)|40
R2: Компьютерная диагностика|Computer diagnostics|20
R2: Хранение шин, сезон|Tyre storage, season|30
CN: Пн–Сб, 9:00–19:00.|Mon–Sat, 9:00–19:00.
S
}

ss_def_lawyer() { ss_spec <<'S'
NR: Юридическое бюро «Параграф»;Право и дело;Бюро Котова;Консультант
NE: Paragraph Legal;Hart & Lane;Clearway Law;Northbridge Legal
C: #1e3a8a #374151 #14532d
E: ⚖
NAV: practice|Практика|Practice
NAV: team|Команда|Team
NAV: contact|Консультация|Consultation
H1: Понятная юридическая помощь бизнесу и людям.|Clear legal help for businesses and individuals.
H2: Договоры, споры, недвижимость и семейные вопросы. Первая консультация — 30 минут.|Contracts, disputes, property and family matters. The first consultation is 30 minutes.
BTN: Направления|Practice areas|practice
HOME: Договоры|Contracts|Составим и проверим.|Drafting and review.|#dbeafe,#1e3a8a|practice
HOME: Споры|Disputes|Переговоры и суд.|Negotiation and court.|#e5e7eb,#374151|practice
HOME: Недвижимость|Property|Сделки и проверка.|Transactions and due diligence.|#dcfce7,#14532d|practice
I1: Чем мы занимаемся.|What we do.
I2: Юристы бюро.|Our lawyers.
I3: Опишите вопрос по почте — ответим, сможем ли помочь.|Describe your question by email — we will tell you if we can help.
C1: Корпоративное право|Corporate law|Регистрация, уставы, сделки.|Formation, charters, transactions.|#dbeafe,#1e3a8a
C1: Трудовые вопросы|Employment|Договоры и увольнения.|Contracts and dismissals.|#fef3c7,#a16207
C1: Семейное право|Family law|Брачные договоры, раздел имущества.|Prenuptials, division of property.|#fce7f3,#be185d
R2: Ирина Котова|Irene Hart|партнёр, договоры|partner, contracts
R2: Павел Лебедев|Paul Lane|споры|disputes
R2: Ольга Смирнова|Olga Reed|недвижимость|property
CN: Пн–Пт, 9:00–18:00.|Mon–Fri, 9:00–18:00.
S
}

ss_def_realty() { ss_spec <<'S'
NR: Агентство «Ключ»;Дом и город;Квартал;Новый адрес
NE: Keystone Homes;Town & Home;The Block Realty;New Address
C: #0f766e #1d4ed8 #b45309
E: 🔑
NAV: listings|Объекты|Listings
NAV: services|Услуги|Services
NAV: contact|Контакты|Contact
H1: Помогаем купить, продать и снять жильё.|Helping you buy, sell and rent homes.
H2: Работаем в одном районе и знаем каждый дом. Проверяем документы до сделки.|We work in one neighbourhood and know every building. Paperwork checked before you sign.
BTN: Смотреть объекты|View listings|listings
HOME: Квартиры|Flats|Студии и семейные квартиры.|Studios and family flats.|#ccfbf1,#0f766e|listings
HOME: Дома|Houses|За городом и в черте.|In town and out.|#dbeafe,#1d4ed8|listings
HOME: Аренда|Rentals|Долгосрочно, без посредников.|Long-term, no middlemen.|#fef3c7,#b45309|services
I1: Актуальные предложения.|Current listings.
I2: Что мы делаем для покупателей и продавцов.|What we do for buyers and sellers.
I3: Напишите, что ищете — подберём варианты.|Tell us what you need — we will find options.
C1: 2 комнаты, 54 м²|2 rooms, 54 m²|Тихий двор, 5 минут до парка.|Quiet courtyard, 5 minutes to the park.|#ccfbf1,#0f766e|7 этаж из 9|7th floor of 9
C1: Студия, 28 м²|Studio, 28 m²|Новый дом, отделка.|New building, finished.|#dbeafe,#1d4ed8|3 этаж|3rd floor
C1: Дом, 120 м²|House, 120 m²|Участок 8 соток, гараж.|Garden plot, garage.|#fef3c7,#b45309|20 минут от центра|20 min from centre
R2: Подбор квартиры|Home search|под ваш бюджет|to your budget
R2: Проверка документов|Document checks|до сделки|before signing
R2: Продажа|Selling|оценка и показы|valuation and viewings
CN: Показы — каждый день по договорённости.|Viewings daily by appointment.
S
}

ss_def_tutor() { ss_spec <<'S'
NR: Математика с Анной;Репетитор по физике;Уроки английского;Подготовка к экзаменам
NE: Maths with Anna;Physics Tutor;English Lessons;Exam Prep Studio
C: #4338ca #0f766e #b45309
E: ✏
NAV: subjects|Предметы|Subjects
NAV: prices|Стоимость|Prices
NAV: contact|Записаться|Contact
H1: Спокойно разберёмся с трудными темами.|We will work through the hard topics calmly.
H2: Индивидуальные занятия онлайн для школьников и студентов. Первое — пробное.|One-to-one online lessons for school and university students. The first one is a trial.
BTN: Предметы|Subjects|subjects
HOME: Школьная программа|School curriculum|5–11 класс.|Years 5–11.|#e0e7ff,#4338ca|subjects
HOME: Экзамены|Exams|План подготовки на год.|A one-year prep plan.|#ccfbf1,#0f766e|subjects
HOME: Стоимость|Prices|Пакеты по 4 и 8 занятий.|Packs of 4 and 8 lessons.|#fef3c7,#b45309|prices
I1: С чем помогаю.|What I help with.
I2: Занятие — 60 минут.|A lesson is 60 minutes.
I3: Напишите класс и тему — договоримся о пробном занятии.|Tell me the year and topic — we will arrange a trial lesson.
C1: Алгебра|Algebra|Уравнения, функции, графики.|Equations, functions, graphs.|#e0e7ff,#4338ca
C1: Геометрия|Geometry|От треугольников до стереометрии.|From triangles to solid geometry.|#ccfbf1,#0f766e
C1: Подготовка к экзамену|Exam preparation|Разбор заданий и пробные тесты.|Past papers and mock tests.|#fef3c7,#b45309
R2: Пробное занятие|Trial lesson|бесплатно|free
R2: Одно занятие|Single lesson|30
R2: 4 занятия|4 lessons|110
R2: 8 занятий|8 lessons|200
CN: Занятия по будням с 15:00 до 21:00.|Lessons on weekdays, 15:00–21:00.
S
}

# ---------- здоровье и спорт ----------
ss_def_yoga() { ss_spec <<'S'
NR: Студия «Дыхание»;Йога у парка;Тихая практика;Зал на втором этаже
NE: Breathe Studio;Parkside Yoga;Quiet Practice;Second Floor Yoga
C: #7c3aed #0f766e #be185d
E: 🧘
NAV: classes|Занятия|Classes
NAV: schedule|Расписание|Schedule
NAV: contact|Контакты|Contact
H1: Йога для обычных людей.|Yoga for everyday people.
H2: Небольшие группы, внимательные преподаватели и никакой гонки за позами.|Small groups, attentive teachers and no pressure to perform.
BTN: Расписание|Schedule|schedule
HOME: Для начинающих|Beginners|Основы за четыре недели.|The basics in four weeks.|#ede9fe,#7c3aed|classes
HOME: Мягкая практика|Gentle practice|Для спины и сна.|For your back and better sleep.|#ccfbf1,#0f766e|classes
HOME: Расписание|Schedule|Утром и вечером, каждый день.|Mornings and evenings, every day.|#fce7f3,#be185d|schedule
I1: Направления.|Classes.
I2: Занятия на этой неделе.|Classes this week.
I3: Первое занятие — бесплатно, коврики есть в студии.|Your first class is free; mats provided.
C1: Хатха|Hatha|Спокойный темп, базовые позы.|Steady pace, foundational poses.|#ede9fe,#7c3aed
C1: Виньяса|Vinyasa|Движение с дыханием.|Movement with breath.|#ccfbf1,#0f766e
C1: Растяжка|Stretching|Для тех, кто много сидит.|For people who sit a lot.|#fce7f3,#be185d
R2: Пн, Ср, Пт · 8:00|Mon, Wed, Fri · 8:00|Хатха|Hatha
R2: Вт, Чт · 19:00|Tue, Thu · 19:00|Виньяса|Vinyasa
R2: Сб · 11:00|Sat · 11:00|Растяжка|Stretching
CN: Абонементы на 4, 8 и 12 занятий.|Passes for 4, 8 and 12 classes.
S
}

ss_def_fitness() { ss_spec <<'S'
NR: Фитнес-клуб «Пульс»;Зал «Железо»;Сила и движение;Клуб на районе
NE: Pulse Fitness;Iron Room Gym;Move & Lift;Neighbourhood Gym
C: #dc2626 #1d4ed8 #111827
E: 🏋
NAV: gym|Зал|Gym
NAV: memberships|Абонементы|Memberships
NAV: contact|Контакты|Contact
H1: Зал рядом с домом, открыт с шести утра.|A gym near home, open from six in the morning.
H2: Свободные веса, тренажёры, групповые занятия и тренеры, которые помнят ваше имя.|Free weights, machines, group classes and trainers who remember your name.
BTN: Абонементы|Memberships|memberships
HOME: Тренажёрный зал|Gym floor|400 м² оборудования.|400 m² of equipment.|#fee2e2,#dc2626|gym
HOME: Групповые|Group classes|Силовые, кардио, пилатес.|Strength, cardio, pilates.|#dbeafe,#1d4ed8|gym
HOME: Абонементы|Memberships|Без вступительного взноса.|No joining fee.|#e5e7eb,#111827|memberships
I1: Что есть в клубе.|What the club offers.
I2: Цены в месяц.|Monthly prices.
I3: Пробная тренировка — бесплатно.|Your first workout is free.
C1: Свободные веса|Free weights|Стойки, платформы, гантели до 50 кг.|Racks, platforms, dumbbells up to 50 kg.|#fee2e2,#dc2626
C1: Кардиозона|Cardio|Дорожки, велосипеды, гребля.|Treadmills, bikes, rowers.|#dbeafe,#1d4ed8
C1: Раздевалки|Changing rooms|Сауна и полотенца.|Sauna and towels.|#e5e7eb,#111827
R2: Дневной (до 16:00)|Off-peak (until 16:00)|25
R2: Безлимит|Unlimited|39
R2: Студенческий|Student|22
R2: Персональная тренировка|Personal training|30
CN: Ежедневно, 6:00–23:00.|Daily, 6:00–23:00.
S
}

ss_def_dental() { ss_spec <<'S'
NR: Стоматология «Улыбка»;Клиника доктора Белова;Зубной кабинет на Садовой;Дента
NE: Bright Smile Dental;Dr Bell's Clinic;Garden Street Dental;Denta Care
C: #0284c7 #0d9488 #4f46e5
E: 🦷
NAV: services|Услуги|Services
NAV: doctors|Врачи|Dentists
NAV: contact|Запись|Appointments
H1: Спокойное лечение зубов для всей семьи.|Calm dental care for the whole family.
H2: Осмотр, лечение, гигиена и детский приём. Объясняем каждый шаг заранее.|Check-ups, treatment, hygiene and children's dentistry. Every step explained in advance.
BTN: Услуги|Services|services
HOME: Осмотр|Check-up|С планом лечения.|With a treatment plan.|#e0f2fe,#0284c7|services
HOME: Гигиена|Hygiene|Чистка и полировка.|Cleaning and polishing.|#ccfbf1,#0d9488|services
HOME: Детский приём|Children|Без страха и спешки.|No fear, no rush.|#e0e7ff,#4f46e5|doctors
I1: Что мы лечим.|What we treat.
I2: Наши врачи.|Our dentists.
I3: Запишитесь по почте — подберём удобное время.|Book by email — we will find a convenient time.
C1: Лечение кариеса|Fillings|Современные материалы.|Modern materials.|#e0f2fe,#0284c7
C1: Профгигиена|Professional cleaning|Раз в полгода.|Every six months.|#ccfbf1,#0d9488
C1: Отбеливание|Whitening|Бережно, в клинике.|Gentle, in clinic.|#f1f5f9,#64748b
R2: Анна Белова|Anna Bell|терапевт|general dentist
R2: Михаил Орлов|Michael Orr|хирург|oral surgeon
R2: Елена Ким|Helen Kim|детский стоматолог|children's dentist
CN: Пн–Сб, 9:00–20:00.|Mon–Sat, 9:00–20:00.
S
}

ss_def_vet() { ss_spec <<'S'
NR: Ветклиника «Лапа»;Доктор Айболит;Ветеринарный кабинет;Друзья с хвостом
NE: Paws Vet Clinic;Happy Tails Vets;Village Vet;Furry Friends Clinic
C: #16a34a #0369a1 #c2410c
E: 🐾
NAV: services|Услуги|Services
NAV: team|Врачи|Our vets
NAV: contact|Запись|Appointments
H1: Заботимся о кошках, собаках и их людях.|Caring for cats, dogs and their people.
H2: Приём, прививки, анализы и небольшие операции. Без очередей по записи.|Consultations, vaccinations, lab tests and minor surgery. No queues when you book.
BTN: Услуги|Services|services
HOME: Приём|Consultations|Осмотр и рекомендации.|Exam and advice.|#dcfce7,#16a34a|services
HOME: Прививки|Vaccinations|По графику, с напоминаниями.|On schedule, with reminders.|#dbeafe,#0369a1|services
HOME: Врачи|Our vets|Четыре врача и два ассистента.|Four vets and two nurses.|#ffedd5,#c2410c|team
I1: Что мы делаем.|What we do.
I2: Команда клиники.|The clinic team.
I3: Запишитесь по почте, в экстренных случаях — приезжайте сразу.|Book by email; in an emergency just come in.
C1: Первичный приём|First visit|Осмотр и карта питомца.|Exam and a pet record.|#dcfce7,#16a34a
C1: Вакцинация|Vaccination|Комплексные прививки.|Core vaccines.|#dbeafe,#0369a1
C1: Стерилизация|Neutering|С наркозом и наблюдением.|With anaesthesia and monitoring.|#ffedd5,#c2410c
R2: Мария Лебедева|Maria Swan|терапевт|general practice
R2: Олег Петров|Oliver Stone|хирург|surgeon
R2: Дарья Ким|Daria Kim|дерматолог|dermatology
CN: Ежедневно, 9:00–21:00.|Daily, 9:00–21:00.
S
}

# ---------- студии ----------
ss_def_architect() { ss_spec <<'S'
NR: Архитектурное бюро «Линия»;Мастерская Ковалёва;Бюро «Пропорция»;Свет и форма
NE: Line Architects;Kovalev Studio;Proportion Office;Light & Form
C: #111827 #57534e #0f766e
NAV: projects|Проекты|Projects
NAV: approach|Подход|Approach
NAV: contact|Контакты|Contact
H1: Дома и интерьеры, в которых спокойно жить.|Homes and interiors that are calm to live in.
H2: Проектируем частные дома, квартиры и небольшие общественные пространства.|We design private houses, apartments and small public spaces.
BTN: Проекты|Projects|projects
HOME: Дом в лесу|House in the woods|180 м², дерево и бетон.|180 m², timber and concrete.|#e7e5e4,#57534e|projects
HOME: Квартира у реки|Riverside apartment|Перепланировка 90 м².|A 90 m² remodel.|#e2e8f0,#334155|projects
HOME: Библиотека|Library|Реконструкция читального зала.|Reading room renovation.|#ccfbf1,#0f766e|projects
I1: Избранные работы.|Selected work.
I2: Как мы работаем.|How we work.
I3: Расскажите о участке или помещении — назначим встречу.|Tell us about your site or space — we will arrange a meeting.
C1: Дом в лесу|House in the woods|Частный дом, 2025.|Private house, 2025.|#e7e5e4,#57534e
C1: Квартира у реки|Riverside apartment|Интерьер, 2024.|Interior, 2024.|#e2e8f0,#334155
C1: Библиотека|Library|Общественное пространство, 2023.|Public space, 2023.|#ccfbf1,#0f766e
R2: Концепция|Concept|4–6 недель|4–6 weeks
R2: Рабочий проект|Working drawings|2–3 месяца|2–3 months
R2: Авторский надзор|Site supervision|на время стройки|during construction
S
}

# ---------- продукты ----------
ss_def_saas() { ss_spec <<'S'
NR: Ledgerly;Clientbase;Shiftly;Orderdesk
NE: Ledgerly;Clientbase;Shiftly;Orderdesk
C: #4f46e5 #0891b2 #16a34a
T: учёт для малого бизнеса|bookkeeping for small business
NAV: features|Возможности|Features
NAV: pricing|Тарифы|Pricing
NAV: contact|Поддержка|Support
H1: {N} — учёт и счета без бухгалтера.|{N} — bookkeeping and invoices without an accountant.
H2: Выставляйте счета, следите за оплатами и готовьте отчёты в одном окне.|Send invoices, track payments and prepare reports in one place.
BTN: Возможности|Features|features
HOME: Счета|Invoices|Шаблоны и напоминания клиентам.|Templates and client reminders.|#e0e7ff,#4f46e5|features
HOME: Отчёты|Reports|Доходы и расходы по месяцам.|Income and expenses by month.|#cffafe,#0891b2|features
HOME: Тарифы|Pricing|Первые 30 дней — бесплатно.|The first 30 days are free.|#dcfce7,#16a34a|pricing
I1: Всё для учёта маленькой компании.|Everything a small company needs to keep the books.
I2: Цена за компанию в месяц.|Price per company per month.
I3: Отвечаем на вопросы по почте, обычно в течение часа.|We answer email questions, usually within an hour.
C1: Счета и акты|Invoices and receipts|Отправка клиенту в два клика.|Send to a client in two clicks.|#e0e7ff,#4f46e5
C1: Банковские выписки|Bank statements|Загрузка и автоматическая разметка.|Import and automatic categorisation.|#cffafe,#0891b2
C1: Отчёты|Reports|Прибыль, расходы, налоги.|Profit, expenses, taxes.|#dcfce7,#16a34a
C1: Команда|Team|Доступ для бухгалтера и партнёров.|Access for your accountant and partners.|#fef3c7,#d97706
R2: Старт|Starter|9 в месяц|9 / month
R2: Бизнес|Business|19 в месяц|19 / month
R2: Команда|Team|39 в месяц|39 / month
F: {N} · Все данные шифруются|{N} · All data is encrypted
S
}

ss_def_game() { ss_spec <<'S'
NR: Lanternfall;Tiny Harbor;Moss & Stone;Starfield Postman
NE: Lanternfall;Tiny Harbor;Moss & Stone;Starfield Postman
C: #7c3aed #0f766e #c2410c
E: 🎮
T: инди-игра|an indie game
NAV: about|Об игре|About
NAV: devlog|Дневник|Devlog
NAV: press|Пресса|Press
H1: Уютная головоломка о маяке на краю света.|A cosy puzzle game about a lighthouse at the edge of the world.
H2: Чините механизмы, разносите письма и узнавайте историю острова. Выход — в этом году.|Fix the machinery, deliver letters and uncover the island's story. Coming this year.
BTN: Об игре|About the game|about
HOME: 40 головоломок|40 puzzles|Без таймеров и спешки.|No timers, no rush.|#ede9fe,#7c3aed|about
HOME: Дневник разработки|Devlog|Как мы делаем игру вдвоём.|How two of us make a game.|#ccfbf1,#0f766e|devlog
HOME: Для прессы|Press kit|Скриншоты и описание.|Screenshots and a fact sheet.|#ffedd5,#c2410c|press
I1: О чём игра.|What the game is about.
I2: Новости разработки.|Development news.
I3: Ключи для обзоров — по почте.|Review keys available by email.
X1: Остров накрыло туманом, и маяк погас. Вы — новый смотритель: нужно починить фонарь, наладить почту и понять, куда исчезли жители.|Fog has covered the island and the lighthouse has gone dark. You are the new keeper: repair the lamp, get the post running and find out where everyone went.
C1: Платформы|Platforms|ПК и Mac, позже — консоли.|PC and Mac, consoles later.|#ede9fe,#7c3aed
C1: Длительность|Length|6–8 часов.|6–8 hours.|#ccfbf1,#0f766e
R2: Ноябрь|November|новый остров и музыка|a new island and music
R2: Октябрь|October|система писем|the letter system
R2: Сентябрь|September|первые тесты|first playtests
S
}

ss_def_shop() { ss_spec <<'S'
NR: Глина и огонь;Керамика на Лесной;Чашка дня;Мастерская посуды
NE: Clay & Kiln;Forest Lane Ceramics;Cup of the Day;The Pottery Shed
C: #9a3412 #0f766e #57534e
E: 🏺
NAV: catalog|Каталог|Shop
NAV: delivery|Доставка|Delivery
NAV: about|О мастерской|About
H1: Посуда ручной работы для каждого дня.|Handmade tableware for every day.
H2: Чашки, тарелки и вазы из небольшой мастерской. Каждая вещь немного особенная.|Cups, plates and vases from a small studio. Every piece is a little different.
BTN: Смотреть каталог|Browse the shop|catalog
HOME: Чашки|Cups|Глазурь цвета моря и песка.|Sea and sand glazes.|#ccfbf1,#0f766e|catalog
HOME: Тарелки|Plates|Наборы на двоих и четверых.|Sets for two and four.|#fed7aa,#9a3412|catalog
HOME: Доставка|Delivery|Упаковываем так, чтобы доехало.|Packed to arrive in one piece.|#e7e5e4,#57534e|delivery
I1: Всё, что сейчас есть в наличии.|Everything currently in stock.
I2: Отправляем по всей стране.|We ship nationwide.
I3: Нас двое: гончар и человек, который всё упаковывает.|There are two of us: a potter and someone who packs everything.
C1: Чашка «Море»|Sea cup|300 мл.|300 ml.|#ccfbf1,#0f766e|24|24
C1: Тарелка «Песок»|Sand plate|24 см.|24 cm.|#fde68a,#a16207|28|28
C1: Ваза «Лес»|Forest vase|Высота 20 см.|20 cm tall.|#d9f99d,#4d7c0f|45|45
C1: Набор на двоих|Set for two|Две чашки и две тарелки.|Two cups and two plates.|#fed7aa,#9a3412|95|95
R2: Почта|Post|5–7 дней|5–7 days
R2: Курьер|Courier|2–3 дня|2–3 days
R2: Бесплатно|Free|от 100|over 100
X3: Мастерская работает с 2018 года. Мы делаем посуду маленькими партиями и обжигаем её в собственной печи.|The studio has been running since 2018. We make tableware in small batches and fire it in our own kiln.
S
}

ss_def_newsletter() { ss_spec <<'S'
NR: Пятничное письмо;Короче;Пять ссылок;Неделя за пять минут
NE: The Friday Letter;Briefly;Five Links;The Week in Five
C: #b45309 #1d4ed8 #be123c
E: ✉
NAV: archive|Архив|Archive
NAV: about|О рассылке|About
NAV: contact|Контакты|Contact
H1: Одно письмо в неделю. Только главное.|One email a week. Only what matters.
H2: Пять ссылок о технологиях, книгах и городах, которые стоит открыть в выходные.|Five links about technology, books and cities worth opening at the weekend.
BTN: Читать архив|Read the archive|archive
HOME: Выпуск 128|Issue 128|Как устроены ночные поезда.|How night trains work.|#fef3c7,#b45309|archive
HOME: Выпуск 127|Issue 127|Лучшие книги осени.|The best books of autumn.|#dbeafe,#1d4ed8|archive
HOME: О рассылке|About|Кто пишет и как выбирает.|Who writes it and how links are chosen.|#ffe4e6,#be123c|about
I1: Все выпуски.|Every issue.
I2: Как появилась рассылка.|How it started.
I3: Предложить ссылку или стать спонсором — по почте.|Suggest a link or sponsor an issue — by email.
R1: Выпуск 128|Issue 128|Ночные поезда|Night trains
R1: Выпуск 127|Issue 127|Книги осени|Autumn books
R1: Выпуск 126|Issue 126|Города для пешеходов|Walkable cities
R1: Выпуск 125|Issue 125|Тихие приложения|Calm apps
X2: Рассылку пишет один человек с 2020 года. Никаких алгоритмов — только то, что самому было интересно прочитать за неделю.|One person has written it since 2020. No algorithms — just what I found worth reading that week.
S
}

ss_def_conference() { ss_spec <<'S'
NR: Конференция «Сборка»;Фронтенд-день;DevMeet;Северный митап
NE: Assemble Conf;Frontend Day;DevMeet North;Build Summit
C: #7c3aed #0369a1 #db2777
E: 🎤
T: конференция разработчиков|a developer conference
NAV: program|Программа|Programme
NAV: speakers|Спикеры|Speakers
NAV: venue|Место|Venue
H1: Один день о том, как делать продукты.|One day about building products.
H2: Доклады инженеров и дизайнеров, мастер-классы и много времени на общение.|Talks from engineers and designers, workshops and plenty of time to talk.
BTN: Программа|Programme|program
HOME: 12 докладов|12 talks|От архитектуры до доступности.|From architecture to accessibility.|#ede9fe,#7c3aed|program
HOME: Спикеры|Speakers|Практики из небольших команд.|Practitioners from small teams.|#e0f2fe,#0369a1|speakers
HOME: Место|Venue|Старый завод в центре города.|An old factory in the city centre.|#fce7f3,#db2777|venue
I1: Расписание дня.|The day's schedule.
I2: Кто выступает.|Who is speaking.
I3: Как добраться.|How to get there.
R1: 10:00|10:00|Открытие|Opening
R1: 10:30|10:30|Архитектура без героизма|Architecture without heroics
R1: 12:00|12:00|Доступность с первого дня|Accessibility from day one
R1: 14:00|14:00|Мастер-классы|Workshops
R1: 18:00|18:00|Афтепати|After-party
C2: Анна Смирнова|Anna Smith|Ведущий инженер.|Staff engineer.|#ede9fe,#7c3aed
C2: Илья Орлов|Ilya Orr|Дизайнер интерфейсов.|Interface designer.|#e0f2fe,#0369a1
C2: Мария Ким|Maria Kim|Руководитель разработки.|Engineering manager.|#fce7f3,#db2777
X3: Площадка — бывший завод, пять минут пешком от метро. Есть парковка для велосипедов и гардероб.|The venue is a former factory, five minutes' walk from the metro. Bike parking and a cloakroom are available.
S
}

ss_def_charity() { ss_spec <<'S'
NR: Фонд «Тёплый дом»;Помощь рядом;Открытые руки;Добрый сосед
NE: Warm Home Fund;Help Next Door;Open Hands;Good Neighbour Trust
C: #15803d #c2410c #1d4ed8
E: 🤝
NAV: projects|Проекты|Projects
NAV: reports|Отчёты|Reports
NAV: contact|Контакты|Contact
H1: Помогаем пожилым людям не оставаться одним.|Helping older people never feel alone.
H2: Волонтёры навещают, привозят продукты и помогают с делами по дому.|Volunteers visit, bring groceries and help around the house.
BTN: Наши проекты|Our projects|projects
HOME: Визиты|Visits|Каждую неделю — к 120 подопечным.|Weekly visits to 120 people.|#dcfce7,#15803d|projects
HOME: Продукты|Groceries|Доставка по пятницам.|Deliveries every Friday.|#ffedd5,#c2410c|projects
HOME: Отчёты|Reports|Куда идут деньги.|Where the money goes.|#dbeafe,#1d4ed8|reports
I1: Чем мы занимаемся.|What we do.
I2: Отчитываемся раз в квартал.|We report every quarter.
I3: Стать волонтёром или партнёром — напишите нам.|To volunteer or partner with us — get in touch.
C1: Навещаем|Visiting|Разговор, прогулка, чай.|A chat, a walk, a cup of tea.|#dcfce7,#15803d
C1: Привозим продукты|Grocery runs|И лекарства по списку.|And prescriptions on request.|#ffedd5,#c2410c
C1: Помогаем по дому|Odd jobs|Лампочки, краны, полки.|Light bulbs, taps, shelves.|#dbeafe,#1d4ed8
R2: III квартал|Q3|подопечных: 120|people supported: 120
R2: II квартал|Q2|подопечных: 104|people supported: 104
R2: I квартал|Q1|подопечных: 96|people supported: 96
S
}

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
# ---------- WARP ----------
warp_script_install() {
  cat <<'EOF'
set -e
. /etc/os-release
command -v apt-get >/dev/null || { echo "RESULT FAIL нужен Debian/Ubuntu"; exit 1; }
if ! command -v warp-cli >/dev/null; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get install -y gnupg curl >/dev/null 2>&1 || true
  curl -fsSL https://pkg.cloudflareclient.com/pubkey.gpg | gpg --yes --dearmor -o /usr/share/keyrings/cloudflare-warp-archive-keyring.gpg
  echo "deb [signed-by=/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg] https://pkg.cloudflareclient.com/ ${VERSION_CODENAME} main" > /etc/apt/sources.list.d/cloudflare-client.list
  apt-get update >/dev/null 2>&1 && apt-get install -y cloudflare-warp >/dev/null 2>&1 || { echo "RESULT FAIL не установился cloudflare-warp (нет пакета для ${VERSION_CODENAME}?)"; exit 1; }
fi
systemctl enable --now warp-svc >/dev/null 2>&1 || true; sleep 2
w() { warp-cli --accept-tos "$@" >/dev/null 2>&1; }
w registration new || w register || true
w mode proxy || w set-mode proxy || true
w proxy port 40000 || w set-proxy-port 40000 || true
w connect || true
sleep 5
r=$(curl -s --max-time 10 --socks5-hostname 127.0.0.1:40000 https://www.cloudflare.com/cdn-cgi/trace | grep -E '^warp=' | cut -d= -f2)
[ "$r" = on ] || [ "$r" = plus ] && echo "RESULT OK warp=$r, SOCKS5 127.0.0.1:40000" || echo "RESULT FAIL WARP не подключился (warp=$r)"
EOF
}

warp_script_status() {
  cat <<'EOF'
if ! command -v warp-cli >/dev/null; then echo "RESULT OFF не установлен"; exit 0; fi
r=$(curl -s --max-time 8 --socks5-hostname 127.0.0.1:40000 https://www.cloudflare.com/cdn-cgi/trace | grep -E '^(warp|ip|colo)=' | tr '\n' ' ')
case "$r" in *warp=on*|*warp=plus*) echo "RESULT OK $r" ;; *) echo "RESULT FAIL установлен, но не работает" ;; esac
EOF
}

warp_script_remove() {
  cat <<'EOF'
warp-cli --accept-tos disconnect >/dev/null 2>&1
apt-get remove -y cloudflare-warp >/dev/null 2>&1
rm -f /etc/apt/sources.list.d/cloudflare-client.list
echo "RESULT OK удалён"
EOF
}

warp_snippet() {
  section "ДОБАВЬ В ПРОФИЛЬ КОНФИГА В ПАНЕЛИ"
  echo "  Панель → Config Profiles → профиль ноды → в \"outbounds\":"
  printf '%s\n' '    { "tag": "WARP", "protocol": "socks",' \
                '      "settings": { "servers": [ { "address": "127.0.0.1", "port": 40000 } ] } }'
  echo "  и в \"routing\" → \"rules\" (выше остальных):"
  printf '%s\n' '    { "type": "field", "outboundTag": "WARP",' \
                '      "domain": [ "geosite:openai", "geosite:google-gemini", "geosite:netflix",' \
                '                  "geosite:spotify", "domain:chatgpt.com", "domain:claude.ai" ] }'
  echo "  Список доменов меняй под себя. Остальной трафик пойдёт как раньше — напрямую."
}

warp_run() { # install|status|remove
  local t out
  pick_targets "НА КАКОЙ НОДЕ" || return 0
  echo
  for t in "${TARGETS[@]}"; do
    info "$(target_name "$t")..."
    out=$(run_on "$t" "$("warp_script_$1")" 2>&1)
    case "$(grep -m1 '^RESULT' <<< "$out" | cut -d' ' -f2)" in
      OK)  green "  ✔ $(grep -m1 '^RESULT' <<< "$out" | cut -d' ' -f3-)" ;;
      OFF) echo "  ○ $(grep -m1 '^RESULT' <<< "$out" | cut -d' ' -f3-)" ;;
      *)   red "  ✖ $(grep -m1 '^RESULT' <<< "$out" | cut -d' ' -f3-)"; grep -v '^RESULT' <<< "$out" | tail -3 | sed 's/^/    /' ;;
    esac
  done
  jlog INFO "WARP $1: ${TARGETS[*]%%|*}"
  [[ "$1" == install ]] && { echo; warp_snippet; }
}

warp_menu() {
  local c
  while true; do
    screen "WARP на ноде"; echo
    echo "  WARP — выход в интернет через Cloudflare. Сайты, которые блокируют IP"
    echo "  хостеров (ChatGPT, Gemini, Netflix…), откроются. Ставится как SOCKS5-прокси"
    echo "  127.0.0.1:40000, трафик туда направляют правила маршрутизации в панели."
    section "ДЕЙСТВИЯ"
    item 1 "Установить WARP"
    item 2 "Проверить WARP"
    item 3 "Показать настройки для панели"
    item 4 "Удалить WARP"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "WARP: установка" warp_run install; pause ;;
      2) warp_run status; pause ;;
      3) warp_snippet; pause ;;
      4) run_action "WARP: удаление" warp_run remove; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- время и часовой пояс ----------
time_offset() { # расхождение часов сервера с эталоном (сек)
  local hd
  hd=$(curl -sI --max-time 6 https://www.cloudflare.com | awk -F': ' 'tolower($1)=="date"{print $2}' | tr -d '\r')
  [[ -n "$hd" ]] && echo $(( $(date +%s) - $(date -d "$hd" +%s) ))
}

time_status_box() {
  local tz sync off
  tz=$(timedatectl show -p Timezone --value 2>/dev/null || cat /etc/timezone 2>/dev/null)
  sync=$(timedatectl show -p NTPSynchronized --value 2>/dev/null)
  off=$(time_offset)
  box_top
  box_line "${C_MUT}$(padr "Время" 11)${C0}$(date '+%d.%m.%Y %H:%M:%S')"
  box_line "${C_MUT}$(padr "Пояс" 11)${C0}${tz:-?}"
  box_line "${C_MUT}$(padr "NTP" 11)${C0}$( [[ "$sync" == yes ]] && echo "$(dot ok) синхронизировано" || echo "$(dot warn) ${C_WARN}не синхронизировано${C0}")"
  if [[ -n "$off" ]]; then
    local a=${off#-}
    box_line "${C_MUT}$(padr "Расхождение" 11)${C0}$( (( a <= 2 )) && echo "$(dot ok) ${off} с" || echo "$(dot err) ${C_ERR}${off} с — Xray/Reality может не работать${C0}")"
  fi
  box_bottom
}

time_sync_script() {
  cat <<'EOF'
if command -v timedatectl >/dev/null; then
  timedatectl set-ntp true 2>/dev/null
  if ! systemctl is-active systemd-timesyncd >/dev/null 2>&1 && ! systemctl is-active chronyd >/dev/null 2>&1 && ! systemctl is-active chrony >/dev/null 2>&1; then
    (apt-get install -y systemd-timesyncd || apt-get install -y chrony || dnf install -y chrony) >/dev/null 2>&1
    systemctl enable --now systemd-timesyncd >/dev/null 2>&1 || systemctl enable --now chronyd >/dev/null 2>&1 || systemctl enable --now chrony >/dev/null 2>&1
    timedatectl set-ntp true 2>/dev/null
  fi
fi
[ -n "$TZ_SET" ] && timedatectl set-timezone "$TZ_SET" 2>/dev/null
sleep 3
echo "RESULT OK $(timedatectl show -p Timezone --value 2>/dev/null), NTP: $(timedatectl show -p NTPSynchronized --value 2>/dev/null)"
EOF
}

time_set_tz() {
  local c tz
  section "ЧАСОВОЙ ПОЯС"
  item 1 "UTC" "рекомендуется для серверов"
  item 2 "Europe/Moscow"
  item 3 "Asia/Yekaterinburg"
  item 4 "Europe/Berlin"
  item 5 "Ввести вручную" "например Asia/Novosibirsk"
  hr; item 0 "Отмена"
  ask; read -r c
  case "$c" in 1) tz=UTC ;; 2) tz=Europe/Moscow ;; 3) tz=Asia/Yekaterinburg ;; 4) tz=Europe/Berlin ;;
    5) ask "Часовой пояс"; read -r tz ;; *) return 0 ;; esac
  grep -qx "$tz" < <(timedatectl list-timezones 2>/dev/null) || [[ "$tz" == UTC ]] || { err "нет такого пояса: $tz"; return 1; }
  timedatectl set-timezone "$tz" && green "✔ Часовой пояс: $tz" && jlog INFO "Часовой пояс: $tz"
}

time_sync_local() {
  local out; out=$(TZ_SET="" bash -c "$(time_sync_script)" 2>&1)
  green "✔ ${out#RESULT OK }"
  jlog INFO "Синхронизация времени включена"
}

time_sync_nodes() {
  local lines=() l nm h p out
  [[ -s "$NODES_FILE" ]] || { yel "Список нод пуст."; return 0; }
  mapfile -t lines < "$NODES_FILE"
  for l in "${lines[@]}"; do
    read -r nm h p <<< "$l"
    out=$(run_on "$nm|$h|$p" "$(time_sync_script)" 2>&1 </dev/null)
    grep -q '^RESULT OK' <<< "$out" && green "  ✔ $nm: $(grep '^RESULT OK' <<< "$out" | cut -d' ' -f3-)" || red "  ✖ $nm: недоступна"
  done
}

time_menu() {
  local c
  while true; do
    screen "Время и часовой пояс"; echo
    time_status_box
    section "ДЕЙСТВИЯ"
    item 1 "Включить синхронизацию времени" "NTP"
    item 2 "Сменить часовой пояс"
    item 3 "Синхронизировать время на всех нодах"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Время: NTP" time_sync_local; pause ;;
      2) run_action "Время: часовой пояс" time_set_tz; pause ;;
      3) run_action "Время: ноды" time_sync_nodes; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- Telegram ----------
TG_CONF="/etc/rw/telegram.conf"
tg_get() { grep -m1 "^$1=" "$TG_CONF" 2>/dev/null | cut -d= -f2-; }
tg_on()  { [[ -n "$(tg_get TOKEN)" && -n "$(tg_get CHAT)" ]]; }
tg_curl() { # токен, метод, аргументы curl… — адрес с токеном идёт через stdin, а не в командной строке (её видно в ps)
  local tok="$1" m="$2"; shift 2
  local out rc
  out=$(printf 'url = "https://api.telegram.org/bot%s/%s"\n' "$tok" "$m" | curl -sS --max-time 60 -K - "$@" 2>&1); rc=$?
  printf '%s' "$out"
  if (( rc == 0 )) && [[ "$out" == *'"ok":true'* ]]; then TG_ERR=""; return 0; fi
  TG_ERR="${out:-нет ответа}"; return 1    # ответ Telegram или ошибка curl — для why telegram
}
tg_api() { tg_curl "$(tg_get TOKEN)" "$@"; }
tg_text() { tg_on || return 0; tg_api sendMessage -d chat_id="$(tg_get CHAT)" --data-urlencode text="$(T "$1")" >/dev/null; }
tg_why() { local w; w=$(why_short telegram "$TG_ERR"); [[ -n "$w" ]] && printf ': %s' "$w"; }
tg_file() { # файл, подпись
  tg_on || return 0
  (( $(stat -c %s "$1") < 49000000 )) || { tg_text "$2 (файл больше 49 МБ — не отправлен)"; return 1; }
  tg_api sendDocument -F chat_id="$(tg_get CHAT)" -F document=@"$1" -F caption="$(T "$2")" >/dev/null
}

tg_setup() {
  local tok chat ans name
  echo "  1. В Telegram открой @BotFather → /newbot → получи токен."
  echo "  2. Напиши своему боту любое сообщение (например /start)."
  ask "Токен бота"; read -r tok; tok="${tok// /}"
  [[ "$tok" =~ ^[0-9]+:[A-Za-z0-9_-]{30,}$ ]] || { err "непохоже на токен бота"; return 1; }
  local r; r=$(tg_curl "$tok" getMe); name=$(grep -oP '"username":"\K[^"]+' <<< "$r")
  [[ -n "$name" ]] || { fail "Бот не подключился" telegram "$r"; return 1; }
  info "Бот: @$name. Ищу твой чат..."
  chat=$(tg_curl "$tok" getUpdates 2>/dev/null | grep -oP '"chat":\{"id":\K-?[0-9]+' | tail -1)
  if [[ -z "$chat" ]]; then ask "Не нашёл сообщений боту. Напиши ему и нажми Enter (или введи chat_id)"; read -r ans
    chat="${ans:-$(tg_curl "$tok" getUpdates 2>/dev/null | grep -oP '"chat":\{"id":\K-?[0-9]+' | tail -1)}"; fi
  [[ "$chat" =~ ^-?[0-9]+$ ]] || { fail "Не нашёл чат с ботом"; cause "боту ещё никто не написал"; todo "открой бота в Telegram, нажми Start и повтори"; return 1; }
  mkdir -p /etc/rw; printf 'TOKEN=%s\nCHAT=%s\n' "$tok" "$chat" > "$TG_CONF"; chmod 600 "$TG_CONF"
  if tg_text "✅ RemnaPilot подключён к этому чату ($(hostname))"; then green "✔ Готово — проверь сообщение в Telegram"
  else fail "Сообщение не отправилось" telegram "$TG_ERR"; return 1; fi
  jlog INFO "Telegram подключён"
}

tg_menu() {
  local c
  while true; do
    screen "Уведомления в Telegram"; echo
    box_top
    if tg_on; then box_line "$(dot ok) подключено  ${C_MUT}chat $(tg_get CHAT)${C0}"; else box_line "$(dot off) ${C_MUT}не подключено${C0}"; fi
    box_bottom
    echo "  Сюда приходят: автобэкапы базы, результаты автообновления, ошибки."
    section "ДЕЙСТВИЯ"
    item 1 "Подключить бота"
    item 2 "Отправить тестовое сообщение"
    item 3 "Отключить"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Telegram: подключение" tg_setup; pause ;;
      2) if ! tg_on; then yel "Сначала подключи бота."
         elif tg_text "🔔 Тест RemnaPilot ($(hostname))"; then green "✔ Отправлено"
         else fail "Не отправилось" telegram "$TG_ERR"; fi; pause ;;
      3) rm -f "$TG_CONF"; yel "Telegram отключён."; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- автообновление ----------
AU_CONF="/etc/rw/autoupdate.conf"
au_mode() { local m; m=$(cat "$AU_CONF" 2>/dev/null); echo "${m:-check}"; }
au_mode_name() { case "$1" in off) echo "выключено";; check) echo "только проверять";; self) echo "RemnaPilot сам";; all) echo "всё сам (ночью, с бэкапом)";; esac; }

rp_bin() { [[ -x /usr/local/bin/rw ]] && echo /usr/local/bin/rw || echo "$RP_SELF"; }

ensure_cron() { # без демона cron файлы в /etc/cron.d ничего не делают
  if systemctl is-active cron >/dev/null 2>&1 || systemctl is-active crond >/dev/null 2>&1; then return 0; fi
  command -v cron >/dev/null || command -v crond >/dev/null || pkg_install cron || pkg_install cronie || { yel "⚠ cron не установлен — расписание работать не будет (apt install cron)"; return 1; }
  systemctl enable --now cron >/dev/null 2>&1 || systemctl enable --now crond >/dev/null 2>&1
  return 0
}

cron_log_cap() { # журнал cron-задач не больше 5 МБ
  local f=/var/log/remnapilot-cron.log
  [[ -f "$f" ]] && (( $(stat -c %s "$f") > 5242880 )) && tail -c 1048576 "$f" > "$f.tmp" && mv -f "$f.tmp" "$f"
  return 0
}

au_install_cron() { # раз в сутки, в случайную минуту 4-го часа — чтобы не было пика на GitHub
  local m=$(( RANDOM % 50 + 5 ))
  if [[ "$(au_mode)" == off ]]; then rm -f /etc/cron.d/remnapilot-update; return; fi
  ensure_cron
  echo "$m 4 * * * root RP_AUTO=1 bash $(rp_bin) --auto-update >> /var/log/remnapilot-cron.log 2>&1" > /etc/cron.d/remnapilot-update
  chmod 644 /etc/cron.d/remnapilot-update
}

au_check_all() { # обновить кэш последних версий (RemnaPilot, панель, нода)
  mkdir -p /etc/rw
  rm -f /etc/rw/.latest_version; rp_remote_version >/dev/null 2>&1
  local v
  v=$(gh_latest remnawave/backend); [[ -n "$v" ]] && echo "$v" > /etc/rw/.latest_panel
  v=$(gh_latest remnawave/node);    [[ -n "$v" ]] && echo "$v" > /etc/rw/.latest_node
  return 0
}

au_run() { # то, что делает cron
  local mode msg="" rc=0 lv lp ln app pv nv t
  mode=$(au_mode); [[ "$mode" == off ]] && return 0
  cron_log_cap
  au_check_all
  lv=$(cat /etc/rw/.latest_version 2>/dev/null); lp=$(cat /etc/rw/.latest_panel 2>/dev/null); ln=$(cat /etc/rw/.latest_node 2>/dev/null)
  if [[ "$mode" == self || "$mode" == all ]] && ver_newer "$RP_VERSION" "$lv"; then
    t=$(mktemp)
    if rp_fetch_latest "$t" && (( RP_FETCH_VERIFIED )) && RP_AUTO=1 self_update "$t" >/dev/null 2>&1; then msg+="RemnaPilot → v$lv. "
    elif (( RP_FETCH_BAD )); then msg+="RemnaPilot: контрольная сумма не совпала — обновление отменено. "; rc=1
    elif [[ -s "$t" ]] && (( ! RP_FETCH_VERIFIED )); then msg+="RemnaPilot v$lv: без контрольной суммы — обнови вручную. "
    else msg+="RemnaPilot: ошибка обновления. "; rc=1; fi
    rm -f "$t"
  fi
  if [[ "$mode" == all ]]; then
    if [[ -f "$RW_DIR/.env" ]]; then
      app=$(app_containers | head -1); pv=$(local_ver "$app")
      if ver_newer "$pv" "$lp"; then
        UPD_LOG=""; if update_panel 1 >/dev/null 2>&1; then msg+="Панель v$pv → v$lp. "; else msg+="Панель: ошибка обновления — откати: Панель → Обновления → 6. "; rc=1; fi
      fi
    fi
    if node_dir >/dev/null 2>&1; then
      nv=$(local_ver remnanode)
      if ver_newer "$nv" "$ln"; then UPD_LOG=""; update_local_node >/dev/null 2>&1 && msg+="Нода v$nv → v$ln. " || { msg+="Нода: ошибка обновления. "; rc=1; }; fi
    fi
  elif [[ "$mode" == check ]]; then
    ver_newer "$RP_VERSION" "$lv" && msg+="Доступен RemnaPilot v$lv. "
    [[ -f "$RW_DIR/.env" ]] && { app=$(app_containers | head -1); pv=$(local_ver "$app"); ver_newer "$pv" "$lp" && msg+="Доступна панель v$lp. "; }
  fi
  printf '%s|%s|%s\n' "$(date '+%d.%m %H:%M')" "$( ((rc)) && echo FAIL || echo OK)" "${msg:-Всё актуально}" > /etc/rw/.autoupdate_last
  jlog "$( ((rc)) && echo FAIL || echo INFO)" "Автообновление: ${msg:-всё актуально}"
  [[ -n "$msg" ]] && tg_text "$( ((rc)) && echo "⚠️" || echo "🔄") $(hostname): $msg"
  return $rc
}

au_menu() {
  local c last
  while true; do
    screen "Автообновление"; echo
    last=$(cat /etc/rw/.autoupdate_last 2>/dev/null)
    box_top
    box_line "${C_MUT}$(padr "Режим" 11)${C0}${CB}$(au_mode_name "$(au_mode)")${C0}"
    box_line "${C_MUT}$(padr "Когда" 11)${C0}$( [[ -f /etc/cron.d/remnapilot-update ]] && echo "каждую ночь в $(awk '{printf "04:%02d", $1}' /etc/cron.d/remnapilot-update)" || echo "—")"
    [[ -n "$last" ]] && box_line "${C_MUT}$(padr "Последний" 11)${C0}$(cut -d'|' -f1 <<< "$last")  $(cut -d'|' -f3 <<< "$last")"
    box_line "${C_MUT}$(padr "Telegram" 11)${C0}$(tg_on && echo "$(dot ok) отчёты приходят" || echo "$(dot off) ${C_MUT}не подключён${C0}")"
    box_bottom
    section "РЕЖИМ"
    item 1 "Выключено"
    item 2 "Только проверять" "подсказка в меню и в Telegram"
    item 3 "Обновлять RemnaPilot сам"
    item 4 "Обновлять всё сам" "панель и ноду — с бэкапом базы"
    section "ДЕЙСТВИЯ"
    item 5 "Проверить сейчас"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1|2|3|4) local m; m=$(case $c in 1) echo off;; 2) echo check;; 3) echo self;; 4) echo all;; esac)
         if [[ "$m" == all ]]; then
           yel "Панель будет обновляться без тебя. Перед каждым обновлением — бэкап базы, при сбое — уведомление и откат вручную."
         fi
         mkdir -p /etc/rw; echo "$m" > "$AU_CONF"; au_install_cron
         green "✔ Автообновление: $(au_mode_name "$m")"; jlog INFO "Автообновление: $m"; pause ;;
      5) info "Проверяю..."; au_check_all; printf '\e[1A\e[2K'; update_hints; [[ -z "$(update_hints)" ]] && green "✔ Всё актуально"; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- автобэкап ----------
BK_CONF="/etc/rw/backup.conf"
bk_get() { local v; v=$(grep -m1 "^$1=" "$BK_CONF" 2>/dev/null | cut -d= -f2-); echo "${v:-$2}"; }
bk_set() { mkdir -p /etc/rw; touch "$BK_CONF"; if grep -q "^$1=" "$BK_CONF"; then sed -i "s|^$1=.*|$1=$2|" "$BK_CONF"; else echo "$1=$2" >> "$BK_CONF"; fi; }
bk_sched_name() { case "$1" in daily) echo "каждый день в 03:30";; 12h) echo "каждые 12 часов";; weekly) echo "раз в неделю (вс 03:30)";; *) echo "выключен";; esac; }

bk_install_cron() {
  local when
  case "$(bk_get SCHED off)" in
    daily)  when="30 3 * * *" ;; 12h) when="30 3,15 * * *" ;; weekly) when="30 3 * * 0" ;;
    *) rm -f /etc/cron.d/remnapilot-backup; return ;;
  esac
  ensure_cron
  echo "$when root RP_AUTO=1 bash $(rp_bin) --backup >> /var/log/remnapilot-cron.log 2>&1" > /etc/cron.d/remnapilot-backup
  chmod 644 /etc/cron.d/remnapilot-backup
}

bk_run() { # бэкап по расписанию: дамп + .env + список нод → один архив, хранение N, отправка в Telegram
  local keep dump arc tmp rc=0 sz
  keep=$(bk_get KEEP 7)
  cron_log_cap
  need_panel >/dev/null 2>&1 || { echo "$(date '+%d.%m %H:%M')|FAIL|Автобэкап: панель не найдена" > /etc/rw/.backup_last; return 1; }
  steps 3
  step "Дамп базы"
  if ! backup_db auto >/dev/null 2>&1; then
    local why; why=$(why_short db "$BK_ERR"); why="${why:+: $why}"
    printf '%s|FAIL|Автобэкап базы не удался%s\n' "$(date '+%d.%m %H:%M')" "$why" > /etc/rw/.backup_last
    jlog FAIL "Автобэкап базы не удался$why"; tg_text "⚠️ $(hostname): автобэкап базы не удался$why"; steps_done; return 1
  fi
  step "Собираю архив: база, .env, список нод"
  dump=$(ls -1t "$RW_DIR"/backups/db-*-auto.sql.gz | head -1)
  tmp=$(mktemp -d); cp "$dump" "$tmp/"; cp "$RW_DIR/.env" "$tmp/remnawave.env"
  [[ -s "$NODES_FILE" ]] && cp "$NODES_FILE" "$tmp/nodes.list"
  arc="$RW_DIR/backups/remnawave-$(hostname)-$(date +%Y%m%d-%H%M%S).tar.gz"
  if ! tar -C "$tmp" -czf "$arc" . 2>/dev/null; then
    rm -rf "$tmp"; rm -f "$arc"
    printf '%s|FAIL|Автобэкап: не удалось собрать архив (нет места на диске?)\n' "$(date '+%d.%m %H:%M')" > /etc/rw/.backup_last
    jlog FAIL "Автобэкап: не удалось собрать архив"; tg_text "⚠️ $(hostname): автобэкап не удался — не собрался архив (проверь место на диске)"; steps_done; return 1
  fi
  chmod 600 "$arc"; rm -rf "$tmp"
  # хранить последние N архивов и автодампов
  ls -1t "$RW_DIR"/backups/remnawave-*.tar.gz 2>/dev/null | tail -n +$((keep + 1)) | xargs -r rm -f
  ls -1t "$RW_DIR"/backups/db-*-auto.sql.gz 2>/dev/null | tail -n +$((keep + 1)) | while read -r f; do rm -f "$f" "${f%.sql.gz}.env"; done
  sz=$(du -h "$arc" | cut -f1)
  local tgst=""
  step "$(tg_on && echo "Отправляю в Telegram" || echo "Храню последние $keep архивов")"
  if tg_on; then
    case "$(bk_get ENC "")" in
      on)  local enc="$arc.enc"
           if bk_encrypt "$arc" "$enc"; then
             tg_file "$enc" "💾🔒 $(hostname): бэкап Remnawave $(date '+%d.%m %H:%M'), $sz — зашифрован" && tgst=", 🔒 отправлен в Telegram" || { rc=1; tgst=", в Telegram не отправился$(tg_why)"; }
           else rc=1; tgst=", не удалось зашифровать"; fi
           rm -f "$enc" ;;
      off) tg_file "$arc" "💾 $(hostname): бэкап Remnawave $(date '+%d.%m %H:%M'), $sz" && tgst=", отправлен в Telegram" || { rc=1; tgst=", в Telegram не отправился$(tg_why)"; } ;;
      *)   # пароль не задан — архив с секретами в открытом виде не отправляем
           tg_text "💾 $(hostname): бэкап сделан ($sz), но в Telegram не отправлен — задай пароль шифрования: rw → Панель → Автобэкап → Шифрование"
           tgst=", в Telegram не отправлен — задай пароль шифрования" ;;
    esac
  fi
  printf '%s|%s|Бэкап %s%s\n' "$(date '+%d.%m %H:%M')" "$( ((rc)) && echo FAIL || echo OK)" "$sz" "$tgst" > /etc/rw/.backup_last
  jlog "$( ((rc)) && echo FAIL || echo OK)" "Автобэкап: $(basename "$arc") ($sz)"
  steps_done "$( ((rc)) || echo "Бэкап $sz")"
  return $rc
}

# ----- шифрование архивов для Telegram -----
BK_PASS="/etc/rw/backup.pass"
bk_encrypt() { openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass "file:$BK_PASS" -in "$1" -out "$2" 2>/dev/null; }

bk_enc_setup() {
  local a p1 p2
  echo "  Архив для Telegram будет зашифрован паролем (AES-256). Без пароля его не открыть —"
  echo "  даже если чат или аккаунт Telegram взломают."
  yel "  ⚠ Сохрани пароль в менеджере паролей: если сервер сгорит, без пароля бэкап бесполезен."
  echo
  item 1 "Придумать пароль самому"
  item 2 "Сгенерировать надёжный"
  item 3 "Не шифровать" "архив уйдёт в Telegram как есть"
  item 0 "Отмена"
  ask; read -r a; echo
  case "$a" in
    1) read -rsp "  Пароль (от 10 символов): " p1; echo; read -rsp "  Ещё раз: " p2; echo
       [[ "$p1" == "$p2" ]] || { err "пароли не совпали"; return 1; }
       (( ${#p1} >= 10 )) || { err "пароль короче 10 символов"; return 1; }
       mkdir -p /etc/rw; ( umask 077; printf '%s' "$p1" > "$BK_PASS" ); bk_set ENC on
       green "✔ Шифрование включено" ;;
    2) p1=$(openssl rand -base64 24 | tr -d '/+=' | cut -c1-24)
       mkdir -p /etc/rw; ( umask 077; printf '%s' "$p1" > "$BK_PASS" ); bk_set ENC on
       green "✔ Шифрование включено. Пароль (запиши его сейчас):"; echo; printf '      %s%s%s\n\n' "$CB" "$p1" "$C0" ;;
    3) bk_set ENC off; rm -f "$BK_PASS"; yel "Шифрование выключено — в архиве секреты панели." ;;
    *) return 0 ;;
  esac
  echo "  Расшифровать архив:  rw --decrypt файл.tar.gz.enc"
  jlog INFO "Шифрование бэкапов: $(bk_get ENC "")"
}

bk_enc_name() { case "$(bk_get ENC "")" in on) echo "$(dot ok) включено";; off) echo "$(dot warn) ${C_WARN}выключено${C0}";; *) echo "$(dot err) ${C_ERR}не настроено${C0}";; esac; }

bk_decrypt() { # файл .enc → рядом без .enc
  local f="$1" out="${1%.enc}" p
  [[ -f "$f" ]] || { err "файл не найден: $f"; return 1; }
  [[ "$out" == "$f" ]] && out="$f.dec"
  if [[ -s "$BK_PASS" ]]; then
    openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass "file:$BK_PASS" -in "$f" -out "$out" 2>/dev/null && { green "✔ Расшифровано: $out"; echo "  Распаковать:  tar -xzf $out"; return 0; }
  fi
  read -rsp "Пароль бэкапа: " p; echo
  if printf '%s' "$p" | openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass stdin -in "$f" -out "$out" 2>/dev/null; then
    green "✔ Расшифровано: $out"; echo "  Распаковать:  tar -xzf $out"
  else rm -f "$out"; red "✖ Неверный пароль или файл повреждён"; return 1; fi
}

bk_menu() {
  local c last n
  while true; do
    screen "Автобэкап"; echo
    last=$(cat /etc/rw/.backup_last 2>/dev/null)
    box_top
    box_line "${C_MUT}$(padr "Расписание" 11)${C0}${CB}$(bk_sched_name "$(bk_get SCHED off)")${C0}"
    box_line "${C_MUT}$(padr "Хранить" 11)${C0}последние $(bk_get KEEP 7)"
    [[ -n "$last" ]] && box_line "${C_MUT}$(padr "Последний" 11)${C0}$(cut -d'|' -f1 <<< "$last")  $(cut -d'|' -f3 <<< "$last")"
    box_line "${C_MUT}$(padr "Telegram" 11)${C0}$(tg_on && echo "$(dot ok) архив приходит в чат" || echo "$(dot off) ${C_MUT}не подключён${C0}")"
    tg_on && box_line "${C_MUT}$(padr "Шифрование" 11)${C0}$(bk_enc_name)"
    box_bottom
    echo "  В архиве: дамп базы, .env панели и список нод."
    if tg_on && [[ -z "$(bk_get ENC "")" ]]; then
      yel "  ⚠ В Telegram архив не уходит, пока не задан пароль шифрования — пункт 8."
    fi
    section "РАСПИСАНИЕ"
    item 1 "Выключить"
    item 2 "Каждый день"
    item 3 "Каждые 12 часов"
    item 4 "Раз в неделю"
    section "ДЕЙСТВИЯ"
    item 5 "Сколько хранить"
    item 6 "Telegram" "отправка архива в чат"
    item 7 "Сделать бэкап сейчас" "как по расписанию"
    item 8 "Шифрование для Telegram" "$(bk_enc_name)"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1|2|3|4) bk_set SCHED "$(case $c in 1) echo off;; 2) echo daily;; 3) echo 12h;; 4) echo weekly;; esac)"; bk_install_cron
         green "✔ Автобэкап: $(bk_sched_name "$(bk_get SCHED off)")"; jlog INFO "Автобэкап: $(bk_get SCHED off)"; pause ;;
      5) ask "Сколько последних бэкапов хранить [$(bk_get KEEP 7)]"; read -r n
         [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 1 && n <= 365 )) && { bk_set KEEP "$n"; green "✔ Хранить: $n"; }; pause ;;
      6) tg_menu ;;
      8) run_action "Шифрование бэкапов" bk_enc_setup; pause ;;
      7) info "Делаю бэкап..."; if run_action "Автобэкап вручную" bk_run; then green "✔ $(cut -d'|' -f3 /etc/rw/.backup_last)"; else red "✖ $(cut -d'|' -f3 /etc/rw/.backup_last)"; fi; pause ;;
      0|q|"") return ;;
    esac
  done
}

# ---------- самопроверка на реальном сервере (только чтение) ----------
rp_selftest() {
  local ok=0 warn=0 bad=0 v d
  st() { case "$1" in
    ok)   printf '   %s %s\n' "$(dot ok)" "$2"; ok=$((ok+1)) ;;
    warn) printf '   %s %s%s%s\n' "$(dot warn)" "$C_WARN" "$2" "$C0"; warn=$((warn+1)) ;;
    *)    printf '   %s %s%s%s\n' "$(dot err)" "$C_ERR" "$2" "$C0"; bad=$((bad+1)) ;;
  esac; }
  screen "Самопроверка"; echo
  echo "  Только проверяет — ничего не меняет."
  section "СИСТЕМА"
  [[ -r /etc/os-release ]] && st ok "$(. /etc/os-release; echo "$PRETTY_NAME")"
  (( BASH_VERSINFO[0] >= 5 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 4) )) && st ok "bash $BASH_VERSION" || st bad "bash $BASH_VERSION — нужен 4.4+"
  for v in perl openssl curl flock awk sed tar gzip; do command -v "$v" >/dev/null && st ok "$v" || st bad "нет $v"; done
  command -v python3 >/dev/null && st ok "python3" || st warn "нет python3 — лимиты логов Docker настроятся упрощённо"
  if systemctl is-active cron >/dev/null 2>&1 || systemctl is-active crond >/dev/null 2>&1; then st ok "cron работает"; else st warn "cron не запущен — расписания включат его сами"; fi
  d=$(df -Pm / | awk 'NR==2{print $4}'); (( d > 2048 )) && st ok "свободно на диске: $d МБ" || st warn "мало места на диске: $d МБ"
  section "DOCKER"
  if command -v docker >/dev/null; then st ok "docker $(docker version --format '{{.Server.Version}}' 2>/dev/null)"; else st bad "docker не установлен"; fi
  if docker compose version >/dev/null 2>&1; then st ok "docker compose $(docker compose version --short 2>/dev/null)"; else st bad "нет Docker Compose v2"; fi
  if [[ -f "$RW_DIR/.env" ]]; then
    st ok "панель: $RW_DIR"
    local DPS; dps_refresh
    while IFS='|' read -r n s; do      # не через конвейер — иначе счётчики итога не обновятся
      case "$s" in Up*unhealthy*|Restarting*) st warn "$n: $s" ;; Up*) st ok "$n: $s" ;; *) st bad "$n: $s" ;; esac
    done < <(awk -F'|' '$2 ~ /remna/ {print $2"|"$3}' <<< "$DPS")
  else st warn "панели нет в $RW_DIR (для сервера-ноды это нормально)"; fi
  node_dir >/dev/null 2>&1 && st ok "нода: $(node_dir)"
  section "СЕТЬ"
  for v in github.com api.telegram.org acme-v02.api.letsencrypt.org; do
    curl -fsS --max-time 8 -o /dev/null "https://$v" 2>/dev/null || curl -sS --max-time 8 -o /dev/null -w '%{http_code}' "https://$v" 2>/dev/null | grep -q '^[1-5]' \
      && st ok "доступен $v" || st warn "нет связи с $v"
  done
  for v in 80 443; do
    if port_busy "$v"; then st ok "порт $v занят: $(port_owner "$v")"; else st warn "порт $v свободен (сертификат через него выпустится без остановки сервисов)"; fi
  done
  if [[ -f "$RW_DIR/.env" ]]; then
    local dom ip sip; dom=$(detect_old); sip=$(curl -4 -s --max-time 6 https://ifconfig.me)
    [[ -n "$dom" ]] && { ip=$(getent ahostsv4 "$dom" | awk 'NR==1{print $1}')
      if [[ -z "$ip" ]]; then st bad "$dom не резолвится"
      elif [[ "$ip" == "$sip" ]]; then st ok "$dom → $ip (этот сервер)"
      else st warn "$dom → $ip, а сервер $sip (норм, если за Cloudflare)"; fi; }
  fi
  section "ВРЕМЯ И СЕРТИФИКАТЫ"
  v=$(time_offset 2>/dev/null); [[ -n "$v" ]] && { (( ${v#-} <= 2 )) && st ok "часы точные (${v} сек)" || st bad "часы спешат/отстают на ${v} сек — Reality может не работать"; }
  acme_bin >/dev/null && st ok "acme.sh установлен" || st warn "acme.sh не установлен — поставится при первом выпуске"
  command -v socat >/dev/null && st ok "socat" || st warn "нет socat — поставится при выпуске через порт 80/443"
  section "ИТОГ"
  printf '   %s%d ок%s · %s%d предупреждений%s · %s%d ошибок%s\n' "$C_OK" "$ok" "$C0" "$C_WARN" "$warn" "$C0" "$C_ERR" "$bad" "$C0"
  (( bad )) && echo "   Исправь ошибки — иначе часть функций не сработает. Вывод можно прислать автору в Issue."
  return 0
}

# ---------- удаление RemnaPilot ----------
rp_uninstall() {
  local self ans dst arc
  self=$(readlink -f "$RP_SELF" 2>/dev/null)
  screen "Удаление RemnaPilot"; echo
  section "БУДЕТ УДАЛЕНО"
  echo "   ✖ команда rw (/usr/local/bin/rw)"
  [[ -f "$self" && "$self" != /usr/local/bin/rw ]] && echo "   ✖ файл скрипта $self"
  echo "   ✖ настройки RemnaPilot (/etc/rw): оформление, язык, список нод, Telegram"
  [[ -s "$BK_PASS" ]] && yel "   ⚠ пароль шифрования бэкапов (/etc/rw/backup.pass) — без него архивы из Telegram не открыть; проверь, что он у тебя записан"
  echo "   ✖ задачи по расписанию: автообновление, автобэкап, geo"
  echo "   ✖ журнал действий"
  section "ОСТАНЕТСЯ"
  echo "   ✔ панель Remnawave, ноды, база — работают как прежде"
  echo "   ✔ сертификаты и их автопродление"
  echo "   ✔ бэкапы базы в $RW_DIR/backups"
  echo "   ✔ настройки сервера: firewall, SSH, BBR, swap"
  echo
  dst="$RW_DIR/backups"; [[ -d "$dst" ]] || dst=/root
  if [[ -d /etc/rw ]]; then
    ask "Сохранить настройки и список нод в $dst, чтобы вернуть после переустановки? [Y/n]"; read -r ans
    if [[ ! "$ans" =~ ^[Nn]$ ]]; then
      arc="$dst/remnapilot-settings-$(date +%Y%m%d-%H%M%S).tar.gz"
      tar -C /etc -czf "$arc" rw 2>/dev/null && chmod 600 "$arc" && green "✔ Сохранено: $arc"
    fi
  fi
  red "Для подтверждения введи YES"; ask; read -r ans
  [[ "$ans" == YES ]] || { echo "  Отменено."; return 0; }

  rm -f /etc/cron.d/remnapilot-update /etc/cron.d/remnapilot-backup /etc/cron.d/remnapilot-geo
  rm -rf /etc/rw /run/remnapilot; rm -f "$RP_LOCK" "$RP_LOCK.who"
  rm -f /var/log/remnapilot.log /var/log/remnapilot-cron.log /var/log/remnapilot-geo.log
  rm -f "$HOME/.rw-nocmd" /root/.rw-nocmd /usr/local/bin/rw
  if [[ -f "$self" && "$self" != /usr/local/bin/rw ]]; then
    ask "Удалить и файл $self? [y/N]"; read -r ans; [[ "$ans" =~ ^[Yy]$ ]] && rm -f "$self"
  fi
  echo; green "✔ RemnaPilot удалён. Спасибо, что пользовался!"
  echo "  Вернуть:  bash <(curl -sSL https://raw.githubusercontent.com/$RP_DEFAULT_SOURCE/main/remnapilot.sh)"
  [[ -n "$arc" && -f "$arc" ]] && echo "  Настройки после переустановки:  tar -C /etc -xzf $arc"
  exit 0
}

# ---------- оформление ----------
ui_preview() {
  section "ПРИМЕР"
  item 1 "Сменить домены" "панель и/или подписка"
  item 2 "Обновления" "панель · ноды"
}

ui_menu() {
  local c i t
  while true; do
    apply_ui
    screen "Оформление"; echo
    banner
    ui_preview
    section "НАСТРОЙКИ"
    item 1 "Тема" "$(theme_name "$UI_THEME")"
    item 2 "Номера пунктов" "$(num_fmt 1 | tr -d ' ')"
    item 3 "Логотип" "$(case $UI_LOGO in big) echo большой;; small) echo маленький;; none) echo без логотипа;; esac)"
    item 4 "Подсказки у пунктов" "$( [[ $UI_HINTS == off ]] && echo скрыты || echo показаны)"
    item 5 "Статус сервера" "$(case $UI_STATUS in full) echo рамка;; compact) echo одна строка;; off) echo скрыт;; esac)"
    item 6 "Вид меню" "$( [[ "$(menu_mode)" == flat ]] && echo "полный список" || echo "папки" )"
    item 7 "Компактный режим" "$( [[ "$UI_COMPACT" == on ]] && echo "включён" || echo "выключен")"
    item 8 "Живой статус" "$( [[ "$UI_LIVE" == off ]] && echo "выключен" || echo "каждые $UI_LIVE с")"
    item 9 "Сбросить по умолчанию"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) section "ТЕМА"
         for i in "${!RP_THEMES[@]}"; do
           t="${RP_THEMES[$i]}"
           printf '  %s%s%s  %s  %s\n' "$C_ACC$CB" "$(num_fmt $((i+1)))" "$C0" "$(padr "$(theme_name "$t")" 8)" "$(theme_swatch "$t")"
         done
         ask; read -r c; [[ "$c" =~ ^[0-9]+$ ]] && (( c >= 1 && c <= ${#RP_THEMES[@]} )) && ui_set THEME "${RP_THEMES[$((c-1))]}" ;;
      2) section "НОМЕРА"
         local st=(plain paren bracket dot circle) ex=("1  2  3" "1)  2)  3)" "[1] [2] [3]" "1.  2.  3." "①  ②  ③")
         for i in "${!st[@]}"; do item $((i+1)) "${ex[$i]}"; done
         ask; read -r c; [[ "$c" =~ ^[1-5]$ ]] && ui_set NUMS "${st[$((c-1))]}" ;;
      3) section "ЛОГОТИП"; item 1 "Большой"; item 2 "Маленький" "одна строка"; item 3 "Без логотипа"
         ask; read -r c; case "$c" in 1) ui_set LOGO big;; 2) ui_set LOGO small;; 3) ui_set LOGO none;; esac ;;
      4) [[ "$UI_HINTS" == off ]] && ui_set HINTS on || ui_set HINTS off ;;
      5) section "СТАТУС"; item 1 "Рамка"; item 2 "Одна строка"; item 3 "Скрыть"
         ask; read -r c; case "$c" in 1) ui_set STATUS full;; 2) ui_set STATUS compact;; 3) ui_set STATUS off;; esac ;;
      6) menu_mode_toggle ;;
      7) [[ "$UI_COMPACT" == on ]] && ui_set COMPACT off || ui_set COMPACT on ;;
      8) section "ЖИВОЙ СТАТУС"; info "Рамка статуса сама обновляется, пока меню открыто"
         item 1 "Каждые 3 с"; item 2 "Каждые 5 с"; item 3 "Каждые 10 с"; item 4 "Каждые 30 с"; item 5 "Выключить"
         ask; read -r c; case "$c" in 1) ui_set LIVE 3;; 2) ui_set LIVE 5;; 3) ui_set LIVE 10;; 4) ui_set LIVE 30;; 5) ui_set LIVE off;; esac ;;
      9) rm -f "$UI_CONF"; rm -f /etc/rw/menu_mode ;;
      0|q|"") return ;;
    esac
  done
}

theme_swatch() { # цветные блоки темы
  local saved=("${GRAD[@]}") sa="$C_ACC" sb="$C_ACC2" out="" g
  local f; f=$(mktemp); printf 'THEME=%s\n' "$1" > "$f"
  UI_CONF="$f" apply_ui; for g in "${GRAD[@]}"; do out+="${g}██"; done; out+="$C0"
  rm -f "$f"; GRAD=("${saved[@]}"); C_ACC="$sa"; C_ACC2="$sb"
  printf '%s' "$out"
}

# ---------- версия ----------
RP_CHANGELOG=(
  "2.19|new|У всех сайтов-заглушек живая иконка рядом с названием: значок в цвете сайта покачивается и мягко пульсирует, при наведении — подмигивает; во вкладке браузера — такой же значок (favicon). Свой для каждого вида сайта"
  "2.19|new|Ещё 25 сайтов-заглушек — теперь их 37: кулинарный, книжный и беговой блоги, музыкант, сад, пекарня, ресторан, гостевой дом, барбершоп, ремонт техники, автосервис, юрист, недвижимость, репетитор, йога, фитнес, стоматология, ветклиника, архитекторы, онлайн-сервис, инди-игра, магазин керамики, рассылка, конференция, фонд. Список разбит на 7 групп"
  "2.19|new|Сайты-заглушки стали «живыми»: у каждого 4 страницы (главная и три раздела с настоящими адресами вроде /menu/), меню, кнопки и карточки ведут на страницы сайта, «Написать письмо» — на почту домена ноды"
  "2.18|new|Добавить ноду в панель с сайтом-заглушкой: сам создаёт профиль VLESS Reality на 443 (target — сайт, SNI — домен ноды), добавляет его в сквады, создаёт хост для клиентов и открывает 443 — настраивать в панели ничего не нужно"
  "2.18|new|Диагностика ноды: Xray и порты, сайт-заглушка и сертификат, firewall, время, диск, память, WARP, что видит панель и проверка «снаружи» — с подсказкой, что поправить"
  "2.18|new|Доступна ли нода из РФ: TCP-проверка IP и домена из городов России и для сравнения из Европы, с выводом — заблокирован IP или закрыт порт"
  "2.18|new|Страна ноды по IP: флаг при добавлении ноды и «Страны нод» — проставить флаги всем нодам"
  "2.18|new|Бэкап нод: compose и .env ноды, selfsteal с сайтом и сертификатом, Let's Encrypt, правила firewall, WARP — и восстановление на этот или новый сервер"
  "2.18|new|Перенос ноды на другой сервер: бэкап со старого, восстановление на новом, адрес ноды и хостов в панели меняется сам, старый можно остановить"
  "2.17|new|Selfsteal: проверка «сайт открывается снаружи» — как браузер: DNS, порт 443, сертификат и та же страница; при ошибке — что именно поправить. Запускается и сама после установки selfsteal"
  "2.17|new|Selfsteal: «Посмотреть сайт» — отдельный порт только для твоего IP, закрывается сам через заданное время"
  "2.16|new|Порт 80 занят — показываю, кем, и предлагаю остановить его (docker-контейнер или службу) прямо из установки"
  "2.16|fix|Установка ноды на сервере с панелью: сайт-заглушку отдаёт веб-сервер панели на 127.0.0.1:8443, а не отдельный Caddy или Nginx на порту 80"
  "2.16|fix|Проверка домена ноды при установке показывалась дважды"
  "2.15|new|Панель + нода на одном сервере: сайт-заглушка на домене ноды через веб-сервер панели (Nginx или Caddy) на 127.0.0.1:8443, случайный, Reality смотрит на него"
  "2.15|new|Установка ноды: WARP одним вопросом (да/нет) — ChatGPT, Gemini, Netflix через Cloudflare"
  "2.15|new|Переустановка ноды: веб-сервер — оставить, сменить на Nginx или Caddy со случайным сайтом-заглушкой или убрать"
  "2.15|new|Установка ноды: веб-сервер Nginx или Caddy на выбор (selfsteal). Сайт-заглушка ставится случайный — заменить на другой или свой: Ноды → Selfsteal для Reality → Сменить сайт-заглушку"
  "2.14|new|Новые типы установки: Панель + нода на одном сервере (нет панели — поставит и её) · Панель + страница подписки · Только панель · Нода на этом сервере · Добавить ноду в панель · Страница подписки"
  "2.14|new|Добавить ноду в панель: ставит ноду на другой сервер по SSH (IP или домен), сама берёт SECRET_KEY, добавляет ноду в панель с выбранным профилем и ждёт подключения"
  "2.14|new|Администратор панели создаётся при установке сам: случайный логин и пароль показываются в конце и сохраняются в /root/remnawave-admin.txt (только root); API-токен для RemnaPilot — тоже сразу"
  "2.14|new|Переустановка: Панель + нода · Панель · Нода · Страница подписки — в группе «Переустановка»"
  "2.14|new|Переустановить панель: можно сменить веб-сервер — оставить текущий или поставить другой (Nginx ↔ Caddy). Домены, подписка, страница подписки, закрытый вход и защита от перебора переносятся; старый веб-сервер сохраняется в копии"
  "2.14|new|Selfsteal на Nginx или Caddy на выбор. Nginx: сертификат через certbot, продление и перезагрузка сами, сайт только на 127.0.0.1"
  "2.14|fix|Подсказки «куда нажать» вели на старые названия пунктов (Установить панель, Установка и обновление нод → Удалить ноду)"
  "2.14|fix|Удалить панель: оставались API-токен RemnaPilot и файл с паролем админа от удалённой панели"
  "2.14|fix|Selfsteal: после установки сайта-заглушки проверка сертификата всегда показывала «не выпущен»"
  "2.13|new|Переустановить ноду: Установка → Переустановить ноду. Свежий образ и новый контейнер, docker-compose, SECRET_KEY и порт сохраняются — нода остаётся в панели. Здесь или на нодах по SSH, сразу на нескольких"
  "2.13|change|Папка «Установка» разложена по группам: Установка, Переустановка (панель и нода), Удаление (нода и панель). Номера в полном списке после «Установки» сдвинулись на 1"
  "2.12|new|Сайты-заглушки для selfsteal: 12 готовых (блог, портфолио, фотограф, подкаст, кофейня, цветочная мастерская, IT-студия, онлайн-школа, лендинг приложения, документация, «скоро открытие», страница nginx) на русском или английском, список по типам, или свой сайт (.html, папка, .zip / .tar.gz). Название и тексты случайные — сайты на разных нодах не совпадают. Сменить — Ноды → Selfsteal → Сменить сайт-заглушку, без перезапуска"
  "2.12|change|Обновить RemnaPilot: только с GitHub — пункт сразу проверяет и обновляет, без выбора «из файла» (обновление из файла осталось в команде rw --self-update файл)"
  "2.12|improve|Установка ноды через домен: вместо IP панели можно ввести её домен (RemnaPilot сам найдёт IP для firewall), сервер ноды — доменом, и тогда он же предлагается доменом ноды"
  "2.12|change|Папка «Установка»: внизу новая группа «Удаление» — «Удалить ноду» и «Удалить панель» рядом с установкой. «Удалить ноду» больше не спрятано в подменю нод"
  "2.12|change|В папке «Прочее» в группе «Удаление» остался только «Удалить RemnaPilot». Номера в полном списке после «Установки» сдвинулись на 2"
  "2.11.1|fix|Меню на английском: в главном экране длинное название папки (Protection) больше не сдвигает колонку с числом пунктов"
  "2.11.1|change|README: новые скриншоты — меню папками, папка «Ноды», подбор SNI, темы и «Что нового»"
  "2.11|improve|Подбор SNI: проверка идёт на самой ноде по SSH — там, где будет Reality, а не на сервере панели"
  "2.11|improve|Подбор SNI: мусор отсеивается — служебные имена, хеши, адреса из IP (nip.io), домены чужих VPN; домен соседа должен указывать в DNS на его IP и иметь настоящий сертификат"
  "2.11|improve|Подбор SNI: проверяются все кандидаты параллельно, сначала ✔ по пингу, потом ⚠ с причиной; неподходящие — одной строкой. Строки не вылезают за край окна"
  "2.11|new|Подбор SNI: итог «лучший SNI и запасные», проверка по списку недоступных из РФ сайтов и готовый список популярных сайтов, если соседей нет"
  "2.11|new|Подбор SNI: выбранный SNI одной кнопкой прописывается в inbound Reality в панели (serverNames и target)"
  "2.10|new|Меню по папкам: на главном экране 7 папок со значками и числом пунктов, внутри — пункты по группам (например, в «Нодах»: состояние, протоколы, блокировки, инструменты). «0» возвращает к папкам"
  "2.10|change|Папки — вид меню по умолчанию. Полный список одним экраном остался: Прочее → Оформление → Вид меню. Поиск по слову работает в любом виде"
  "2.9|new|Готовые профили Xray: Ноды → Готовые профили Xray. VLESS + Reality, VLESS + XHTTP, Trojan, Hysteria2 и «всё в одном» (Reality + XHTTP + Hysteria2) — ключи, порты и sniffing правильные сразу; RemnaPilot добавит inbound в сквады, переключит ноды и создаст хосты для клиентов"
  "2.9|new|Hysteria2 на ноде: Ноды → Hysteria2 на ноде. Сертификат Let's Encrypt (certbot), NET_ADMIN, /dev/shm и сертификат в docker-compose ноды, перезапуск ноды после продления, UDP-порт в firewall — то, что раньше делалось руками по инструкции"
  "2.9|change|Меню: в разделе «Ноды» два новых пункта, номера разделов «Сервер» и «Прочее» сдвинулись на 2"
  "2.8|new|Панель и нода на одном сервере: Установка → Панель и нода на одном сервере. Нода ставится рядом с панелью и сразу добавляется в неё, порт ноды наружу не открывается"
  "2.8|new|Страница подписки: Установка → Страница подписки. remnawave/subscription-page на своём домене, с сертификатом; ссылки клиентов прежние"
  "2.8|new|Переустановить панель: свежие образы и контейнеры, база заново из бэкапа — пользователи, ноды и настройки сохраняются"
  "2.8|new|Закрыть вход в панель: Защита → Закрыть вход в панель. Только свои IP или секретная ссылка, остальным — 404. Подписка клиентов работает"
  "2.8|new|Защита от перебора пароля панели: fail2ban банит IP после 5 неверных паролей, nginx пускает не больше 10 попыток в минуту"
  "2.8|new|Selfsteal для Reality: Ноды → Selfsteal. Свой сайт с сертификатом на домене ноды, RemnaPilot сам пропишет его в inbound Reality"
  "2.8|new|Блокировка торрентов: правило Xray во всех профилях или плагин Torrent Blocker (бан IP на час) с NET_ADMIN для нод"
  "2.8|new|Блокировка рекламы и трекеров: Xray на нодах не пускает к рекламным доменам (geosite:category-ads-all)"
  "2.8|new|IPv6: Сервер → IPv6 — выключить или включить здесь и на нодах по SSH, с защитой от обрыва SSH по IPv6"
  "2.8|new|Мультипанель: Панель → Мультипанель. Статус других серверов с панелью, их меню по SSH, бэкап и обновление всех сразу"
  "2.8|change|Меню разложено по новым разделам: Установка, Домены, Панель, Защита, Ноды, Сервер, Прочее. Номера в полном списке поменялись — поиск по слову работает как раньше"
  "2.8|improve|Новые ноды ставятся с правом NET_ADMIN — нужно плагинам нод (Torrent Blocker и др.)"
  "2.7|new|Удалить панель: Прочее → Удалить панель. Контейнеры, база, сертификаты и каталог панели — с последним бэкапом вне панели и подтверждением словом УДАЛИТЬ"
  "2.7|new|Удалить ноду: Ноды → Установка и обновление нод → Удалить ноду. На этом сервере или по SSH, с подтверждением словом УДАЛИТЬ"
  "2.7|new|Обновить RemnaPilot — пункт прямо в главном меню (раздел «Прочее»), рядом видно, вышла ли новая версия"
  "2.7|change|«Удалить ноду из списка» переименован в «Убрать ноду из списка» — чтобы не путать с удалением самой ноды"
  "2.6|new|Установка панели: Панель → Установить панель. Remnawave по docs.rw, секреты и пароль базы создаются сами, домены панели и подписки, на выбор Nginx или Caddy, сертификат Let's Encrypt"
  "2.6|new|Смена домена ноды: Домены → Сменить домен ноды. Меняет адрес ноды в панели и у клиентов (хосты, SNI) одной транзакцией, с бэкапом базы"
  "2.6|new|Домен при установке ноды: RemnaPilot спросит его и проверит, что он указывает на ноду"
  "2.6|new|Список правил firewall: порт, откуда разрешён и для чего; предупреждает об открытых портах панели, базы и Redis"
  "2.6|new|Забыл пароль от панели: пункт в разделе «Панель» с пошаговой подсказкой для Rescue CLI"
  "2.6|improve|Автопродление сертификатов открывает порт в firewall только на время продления (теперь и iptables) и останавливает nginx, только если он занимает этот порт — панель не падает при продлении. Старые правила продления обновляются сами"
  "2.6|change|Нумерация полного списка меню сдвинулась: добавлены «Сменить домен ноды», «Установить панель» и «Забыл пароль от панели». Поиск по слову работает как раньше"
  "2.5.1|fix|Новые версии Docker пишут про несуществующую версию образа иначе («failed to resolve reference … not found») — RemnaPilot снова называет причину"
  "2.5.1|fix|Почти любой сбой запуска панели объяснялся как «не прошла миграция» с советом откатиться — строки про миграции есть в каждом запуске. Теперь это только при настоящем сбое миграции"
  "2.5.1|fix|Недоступный Redis (Valkey) больше не выдаётся за недоступную базу данных"
  "2.5.1|fix|Отменённое действие записывалось в журнал как успешное, а команда завершалась с кодом 0 — теперь «отменено» и отдельный код 10"
  "2.5.1|fix|Справка rw --help на английском снова цветная; сообщение про домен за Cloudflare больше не противоречит вопросу"
  "2.5.1|fix|Ожидание ввода в меню работает и без perl"
  "2.5|new|Справка rw --help: все команды по разделам с примерами, на русском и английском"
  "2.5|new|Тесты на настоящей Remnawave в GitHub Actions: установка по docs.rw, смена домена и откат, бэкап и восстановление, обновление и настоящие ошибки Docker. Без них релиз не выходит"
  "2.5|improve|Понятные ошибки: вместо «не удалось» — причина и что делать. Docker Hub недоступен или упёрся в лимит, нет места, нет такой версии, порт занят, пароль базы не совпадает, apt занят, SSH не пускает, нет связи с GitHub или Telegram"
  "2.5|improve|Журнал по дням: «Сегодня», «Вчера», значки и длительность действий; фильтры «только ошибки», «за сегодня» и поиск по слову"
  "2.5|improve|Прогресс у долгих операций: обновление, автобэкап и перенос панели показывают шаг 2/4 и сколько всё заняло"
  "2.5|improve|Полный английский перевод, включая объяснения ошибок и сообщения в Telegram; тесты проверяют, что в EN-режиме не осталось русского"
  "2.5|fix|Восстановление базы из настоящего сжатого дампа ошибочно отвечало «файл повреждён» — теперь архив проверяется целиком, а обрезанный дамп честно называется обрезанным"
  "2.5|fix|Команды без меню (rw --update, rw домен и другие) всегда завершались с кодом 0 — теперь cron и скрипты видят, что действие не удалось"
  "2.5|fix|Неверный пароль базы распознаётся по сообщению самой панели (Prisma), а не принимается за сбой миграции"
  "2.5|fix|Часовой пояс мог ошибочно считаться несуществующим, а UTF-8 — не включаться на системах с большим числом локалей"
  "2.5|change|Меньше вопросов «да/нет»: подтверждение только перед необратимым или опасным — удаление, восстановление базы, firewall, SSH, перенос. Смена домена спрашивает, только если домен не указывает на сервер; старый домен подписки остаётся рабочим сам"
  "2.5|change|Перед обновлением панели бэкап базы делается всегда; если он не удался, автообновление не обновляет, а в меню спросит"
  "2.4|new|Живой статус: рамка статуса сама обновляется, пока меню открыто — упала панель или вышло обновление, и это видно сразу. Интервал и выключение — Прочее → Оформление → Живой статус"
  "2.4|fix|После первого действия в меню пропадали сообщения об ошибках и часть подсказок (например «Пароль:» при настройке шифрования) — вывод ошибок больше не отключается"
  "2.4|fix|После обновления RemnaPilot из меню блокировка оставалась занятой, и автобэкап с автообновлением ждали впустую — теперь освобождается"
  "2.4|fix|Автобэкап: если архив не собрался (нет места на диске), это ошибка с уведомлением, а не «успех»"
  "2.4|fix|Задача по расписанию, не дождавшаяся очереди за 30 минут, пишет об этом в журнал и в Telegram, а не пропускается молча"
  "2.4|improve|Удаление RemnaPilot предупреждает о пароле шифрования бэкапов и убирает за собой файлы блокировки"
  "2.3|security|Бэкапы в Telegram шифруются паролем (AES-256); пока пароль не задан, архив с секретами в Telegram не уходит. Расшифровать — rw --decrypt"
  "2.3|security|Токен Telegram-бота больше не виден в списке процессов (ps)"
  "2.3|fix|Защита от одновременного запуска: автобэкап, автообновление и действия в меню больше не меняют сервер одновременно — второе ждёт первое"
  "2.3|fix|Понятная ошибка, если нет Docker Compose v2 (вместо «unknown command»)"
  "2.3|fix|Проверка подлинности не пугает зря: у старых релизов сверяется сам файл, сообщение спокойнее"
  "2.3|fix|Поиск по меню находит «Сертификаты» по «серт» и на серверах без UTF-8-локали"
  "2.3|new|Самопроверка сервера rw --selftest: Docker, Compose, cron, сеть, порты, DNS, часы, acme.sh — только проверяет, ничего не меняет"
  "2.3|improve|Меню открывается вдвое быстрее: один вызов Docker на экран вместо семи"
  "2.3|improve|Исходники разбиты на модули в src/, remnapilot.sh собирается из них; CI не даст выпустить изменённый скрипт без новой версии"
  "2.2.1|change|Убраны избранное, скрытые пункты и быстрые клавиши — меню снова простым списком; поиск по слову и компактный режим остались"
  "2.2|new|Экран «Что нового» после обновления — изменения новой версии по категориям, с цветными значками; вся история — rw --changelog"
  "2.2|improve|История изменений разложена по категориям: новое, улучшено, исправлено, безопасность, изменено — в скрипте, README, CHANGELOG и релизах"
  "2.2|improve|Красивое описание каждого релиза на GitHub: значки, установка, обновление, проверка подлинности, English"
  "2.2|improve|«О программе» показывает изменения последних версий, а не всю историю"
  "2.2|fix|Просмотр длинных списков (логи, журнал) больше не падает без терминала — например, при запуске по SSH без tty"
  "2.1|change|Лицензия: «Все права защищены» — пользоваться можно, распространять и продавать копии — только с разрешения автора"
  "2.1|security|Защита обновлений: каждый релиз с контрольной суммой SHA-256; подменённый файл не установится ни вручную, ни автоматически"
  "2.1|security|Проверка подлинности: «О программе» и rw --verify показывают, совпадает ли файл с официальным релизом"
  "2.1|new|Удаление RemnaPilot: Прочее → Удалить RemnaPilot или rw --uninstall; панель, ноды и бэкапы остаются"
  "2.1|new|Меню: избранное наверху, скрытие ненужных пунктов, быстрые клавиши (d, u, c…) и поиск по слову, компактный режим"
  "2.0.2|fix|Панель, подписка и нода показывались «не установлено», когда в образе нет метки версии — теперь версия берётся из тега, package.json или окружения"
  "2.0.2|fix|Из-за этого автообновление не видело новую версию панели"
  "2.0.2|improve|Если версию определить нельзя — пишется «установлено, версия не определяется», а не «не установлено»"
  "2.0.1|fix|Задачи cron не видели ufw/sshd/iptables (урезанный PATH)"
  "2.0.1|fix|Если cron не установлен, расписания молча не работали — теперь ставится сам"
  "2.0.1|fix|Самообновление перезаписывало работающий файл на месте — теперь через замену файла"
  "2.0.1|improve|Журнал cron-задач ограничен 5 МБ"
  "2.0.1|fix|Скрытие подсказок больше не прячет текущие значения в настройках"
  "2.0|new|Оформление: 6 тем, стиль номеров (1, 1), [1], 1., ①), большой/маленький логотип, скрытие подсказок, статус рамкой или строкой"
  "2.0|new|Автопроверка обновлений каждую ночь: подсказка в меню, режимы «только проверять», «RemnaPilot сам», «всё сам с бэкапом»"
  "2.0|new|Автобэкап по расписанию: архив с базой, .env и списком нод, хранение N копий, отправка в Telegram"
  "2.0|new|Уведомления в Telegram: бэкапы, результаты автообновления, ошибки"
  "2.0|change|Меню снова полным списком, как раньше; разделы — по желанию в «Оформлении»"
  "2.0|change|Убран пункт «Указать репозиторий» — обновления всегда из официального репозитория"
  "2.0|fix|Запуск через bash <(curl …) — теперь ставится в /usr/local/bin/rw, работают перевод и cron"
  "2.0|fix|Тесты отказываются запускаться на сервере с живой панелью"
  "2.0|improve|Очистка удаляет старые копии .env.bak-*"
  "1.9|new|Сворачиваемое меню: на главном экране только разделы, пункты — внутри. Полный список — в «Прочее → Вид меню»"
  "1.9|improve|Автотесты в GitHub Actions: релиз не выходит, если тесты упали"
  "1.8.1|new|Официальный репозиторий github.com/Dubstep2004/RemnaPilot — установка одной командой и обновления из коробки"
  "1.8|new|Обновление RemnaPilot с GitHub: репозиторий указывается в меню, в файл не вшит"
  "1.8|new|Подсказка в главном меню, когда вышла новая версия RemnaPilot"
  "1.7.1|change|Без привязки к ссылке: запуск из файла, обновление RemnaPilot из загруженного файла"
  "1.7|new|Удаление старых доменов и алиасов: из конфигов, сертификатов и автопродления"
  "1.7|fix|Старый заказ acme.sh после смены домена мог при продлении затереть новый сертификат"
  "1.6.1|fix|Английский режим: «Статус всех нод» больше не зависает навсегда"
  "1.6.1|fix|Смена языка и самообновление больше не теряют цвета и не переводят вывод дважды"
  "1.6.1|fix|Флаги без значения (--dir, --old…) больше не вешают скрипт"
  "1.6.1|security|Статус нод: данные с ноды не выполняются как код (безопасность)"
  "1.6.1|fix|Firewall: пустой IP панели больше не закрывает порт ноды для всех"
  "1.6.1|fix|SSH: при отмене смены порта новый порт закрывается в firewall"
  "1.6.1|fix|Перенос: живые файлы БД не копируются, старая панель не оживает после перезагрузки"
  "1.6.1|fix|Swap на xfs/btrfs, geo при compose.yaml, WARP без обрыва установки, cron geo без команды rw"
  "1.6.1|fix|Очистка: верный размер логов Docker, daemon.json не перезаписывается"
  "1.6.1|fix|Английский: «О программе» переводится полностью, исправлен символ & в переводах"
  "1.6|new|Статус всех нод на одном экране: CPU, RAM, диск, версия, аптайм"
  "1.6|new|Обновление geoip/geosite на нодах (Loyalsoldier или runetfreedom), автообновление раз в неделю"
  "1.6|new|WARP на ноде: SOCKS5 через Cloudflare + готовые настройки для профиля в панели"
  "1.6|new|Swap для VPS с маленькой памятью"
  "1.6|new|Время: синхронизация NTP, часовой пояс, проверка расхождения часов"
  "1.6|new|Проверка IP: доступность из РФ (check-host.net), пинг, скорость"
  "1.6|new|Подбор SNI для Reality: проверка TLS 1.3, H2, X25519, пинга и поиск соседей в подсети"
  "1.5|security|Firewall одной кнопкой: SSH, 80, 443, порты Xray, порт ноды только с IP панели"
  "1.5|security|Защита SSH: смена порта с проверкой, fail2ban, вход только по ключу"
  "1.5|new|Ускорение сети: BBR и тюнинг TCP"
  "1.5|new|Очистка диска и ограничение роста логов (Docker, journald, logrotate для ноды)"
  "1.5|new|Перенос панели на другой сервер одним сценарием"
  "1.5|new|Журнал действий: что, когда и с каким результатом"
  "1.5|new|Английский язык интерфейса"
  "1.4|improve|Смена доменов панели и подписки в одном пункте: один бэкап, один перезапуск, сертификаты сразу на оба"
  "1.3|improve|Сертификаты: если способ не сработал — сразу предлагает другой (порт 80, 443, DNS Cloudflare, DNS вручную)"
  "1.3|improve|Сертификаты: понятная причина ошибки — порт закрыт у хостера, прокси Cloudflare, DNS, лимит Let's Encrypt"
  "1.3|new|Сертификаты: выпуск через DNS вручную (TXT-запись у любого регистратора) с проверкой записи"
  "1.2.1|fix|Смена домена панели не пугает «старые ссылки подписки перестанут работать», если подписка на своём домене"
  "1.2|new|Установка одной командой: curl -sSL …/remnapilot.sh | bash"
  "1.2|new|Раздел «Обновления»: панель, страница подписки, нода здесь и ноды по SSH — с версиями «было → стало»"
  "1.2|new|«Обновить всё» одной кнопкой: бэкап базы → панель → ноды"
  "1.2|new|Откат последнего обновления: старые образы + база из бэкапа"
  "1.2|new|Закрепление версии панели (или возврат на latest)"
  "1.2|new|Самообновление RemnaPilot с GitHub"
  "1.1|fix|Вылет на необъявленных переменных (set -u)"
  "1.1|improve|Скрипт запускается на чистом сервере без docker — для установки ноды"
  "1.1|fix|Сертификаты: Let's Encrypt по умолчанию (ZeroSSL просил e-mail и не работал с .ru/.рф)"
  "1.1|improve|Сертификаты: автоустановка acme.sh и socat"
  "1.1|fix|Сертификаты: хуки продления свои для каждого домена — второй сертификат больше не ломает первый"
  "1.1|fix|Смена домена панели больше не сбрасывает свой путь подписки на /api/sub"
  "1.1|fix|Смена домена не трогает копии .env в папке backups"
  "1.1|fix|Traefik: алиас старого домена подписки с правильными скобками"
  "1.1|improve|Поддержка доменов в зоне .рф (punycode) и доменов с заглавными буквами"
  "1.1|fix|Остановка контейнеров в правильном порядке: сначала прокси, потом панель"
  "1.1|improve|Проверка открытых портов сообщает, если строку в compose не удалось исправить"
  "1.1|fix|Мелочи: --help, проверка номера при удалении ноды, статус SSL без ложного «истёк»"
  "1.1|new|Новый раздел «О программе и версии»"
  "1.0|new|Меню, смена домена панели и подписки, сертификаты, бэкап/восстановление БД"
  "1.0|new|Безопасность, логи, установка и массовое обновление нод, команда rw"
)

gh_latest() { # $1 = docker-образ (remnawave/backend) -> последняя версия: GitHub, затем Docker Hub
  local v r
  case "$1" in remnawave/backend) r="remnawave/panel remnawave/backend" ;; *) r="$1" ;; esac
  for x in $r; do
    v=$(curl -fsS --max-time 6 "https://api.github.com/repos/$x/releases/latest" 2>/dev/null \
        | grep -m1 '"tag_name"' | sed -E 's/.*"tag_name"[^"]*"v?([^"]+)".*/\1/')
    [[ -n "$v" ]] && { echo "$v"; return; }
  done
  curl -fsS --max-time 6 "https://hub.docker.com/v2/repositories/$1/tags?page_size=50&ordering=last_updated" 2>/dev/null \
    | grep -oE '"name": ?"v?[0-9]+\.[0-9]+\.[0-9]+"' | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | sort -V | tail -1
}

ver_line() { # метка, установленная, последняя
  local cur="${2:-}" last="${3:-}" st
  if   [[ "$cur" == - ]]; then st="$(dot off) ${C_MUT}не установлено${C0}"
  elif [[ -z "$cur" ]];  then st="$(dot ok) ${C_MUT}установлено, версия не определяется${last:+ · последняя v$last}${C0}"
  elif [[ -z "$last" ]]; then st="$(dot off) ${C_MUT}v$cur · нет связи с GitHub${C0}"
  elif [[ "$cur" == "$last" ]]; then st="$(dot ok) v$cur ${C_OK}актуальная${C0}"
  elif [[ "$(printf '%s\n%s\n' "$cur" "$last" | sort -V | tail -1)" == "$last" ]]; then
       st="$(dot warn) v$cur ${C_WARN}→ доступна v$last${C0}"
  else st="$(dot ok) v$cur ${C_MUT}(новее релиза v$last)${C0}"; fi
  box_line "${C_MUT}$(padr "$1" 11)${C0}$st"
}

about_screen() {
  local pv nv dv cv app last_v
  info "Проверяю версии..."
  app=$(docker ps -a --format '{{.Names}}\t{{.Image}}' 2>/dev/null | awk -F'\t' '$2 ~ /remnawave\/backend|remnawave\/panel/ {print $1; exit}')
  if [[ -n "$app" ]]; then pv=$(local_ver "$app"); else pv="-"; fi
  if docker ps -a --format '{{.Names}}' 2>/dev/null | grep -qx remnanode; then nv=$(local_ver remnanode); else nv="-"; fi
  dv=$(docker version --format '{{.Server.Version}}' 2>/dev/null)
  cv=$(docker compose version --short 2>/dev/null)

  screen "О программе и версии"; echo
  box_top
  box_line "${CB}${RP_NAME}${C0} ${C_ACC}v${RP_VERSION}${C0}  ${C_MUT}пульт управления Remnawave${C0}"
  box_line "${C_MUT}© 2026 Dubstep2004 · Все права защищены${C0}"
  box_line "${C_MUT}github.com/Dubstep2004/RemnaPilot${C0}"
  box_line ""
  box_line "${C_MUT}$(padr "Подлинность" 11)${C0}$(verify_line)"
  ver_line "Панель" "$pv" "$( [[ "$pv" != - ]] && gh_latest remnawave/backend )"
  ver_line "Нода"   "$nv" "$( [[ "$nv" != - ]] && gh_latest remnawave/node )"
  box_line "${C_MUT}$(padr "Docker" 11)${C0}${dv:-—}${cv:+  ${C_MUT}compose $cv${C0}}"
  box_line "${C_MUT}$(padr "Bash" 11)${C0}${BASH_VERSION%%(*}"
  local fp; fp=$(readlink -f "$0" 2>/dev/null); (( ${#fp} > W - 17 )) && fp="…${fp: -$((W-18))}"
  box_line "${C_MUT}$(padr "Файл" 11)${C0}$fp"
  box_bottom

  show_changes 2
  echo
  echo "  Вся история изменений: rw --changelog"
  echo "  Проверить, всё ли готово на сервере: rw --selftest"
  echo "  Обновить панель, ноды и сам RemnaPilot — Панель → Обновления."
}

# ---------- что нового ----------
CL_CATS="new improve fix security change"
cl_style() { # категория → «цвет|значок|название»
  case "$1" in
    new)      echo "$C_OK|✦|Новое" ;;
    improve)  echo "$C_ACC|▲|Улучшено" ;;
    fix)      echo "$C_WARN|✔|Исправлено" ;;
    security) echo "$C_ERR|◆|Безопасность" ;;
    change)   echo "$C_ACC2|↻|Изменено" ;;
  esac
}

cl_versions() { local l v="" ; for l in "${RP_CHANGELOG[@]}"; do [[ "${l%%|*}" != "$v" ]] && { v="${l%%|*}"; echo "$v"; }; done; }

show_version() { # одна версия: заголовок и изменения по категориям
  local ver="$1" cat line rest col ico name first
  printf '\n  %s%s✿ v%s %s%s%s\n' "$C_ACC2" "$CB" "$ver" "$C_LINE" "$(repeat ─ $((W - 9 - ${#ver})))" "$C0"
  for cat in $CL_CATS; do
    first=1
    for line in "${RP_CHANGELOG[@]}"; do
      [[ "${line%%|*}" == "$ver" ]] || continue
      rest="${line#*|}"; [[ "${rest%%|*}" == "$cat" ]] || continue
      IFS='|' read -r col ico name <<< "$(cl_style "$cat")"
      (( first )) && { printf '   %s%s %s%s\n' "$col$CB" "$ico" "$(T "$name")" "$C0"; first=0; }
      wrap "$(T "${rest#*|}")" $((W - 8)) | {
        read -r l1; printf '     %s•%s %s\n' "$col" "$C0" "$l1"
        while read -r l; do printf '       %s\n' "$l"; done; }
    done
  done
}

show_changes() { # $1 = сколько последних версий (по умолчанию все)
  local n=0 v
  while read -r v; do
    n=$((n+1)); [[ -n "${1:-}" ]] && (( n > $1 )) && break
    show_version "$v"
  done < <(cl_versions)
}

whats_new() { # экран после обновления: версии новее $1
  local from="$1" v list=()
  while read -r v; do
    [[ -n "$from" ]] && ! ver_newer "$from" "$v" && break
    list+=("$v")
  done < <(cl_versions)
  (( ${#list[@]} )) || return 0
  clear; echo
  printf '  %s%s✿ ❀ ✿  Что нового в RemnaPilot v%s  ✿ ❀ ✿%s\n' "$C_ACC2" "$CB" "$RP_VERSION" "$C0"
  [[ -n "$from" ]] && printf '  %sТы обновился до v%s · было v%s%s\n' "$C_MUT" "$RP_VERSION" "$from" "$C0"
  for v in "${list[@]:0:5}"; do show_version "$v"; done
  echo; echo "  Вся история изменений: rw --changelog"
  pause
}

check_whats_new() { # один раз после обновления версии
  local seen f=/etc/rw/.seen_version
  seen=$(cat "$f" 2>/dev/null)
  mkdir -p /etc/rw 2>/dev/null; echo "$RP_VERSION" > "$f" 2>/dev/null
  [[ -n "$seen" && "$seen" != "$RP_VERSION" ]] && ver_newer "$seen" "$RP_VERSION" && whats_new "$seen"
  return 0
}

# ---------- команда rw ----------
install_cmd() {
  local src; src=$(readlink -f "$0")
  if [[ ! -f "$src" || "$src" == /proc/* || "$src" == /dev/* ]]; then
    local t; t=$(mktemp)
    if rp_fetch_latest "$t" && install -m 755 "$t" /usr/local/bin/rw; then rm -f "$t"; green "✔ Готово: теперь можно просто набрать  rw"; return 0; fi
    rm -f "$t"; red "Не удалось скачать RemnaPilot — сохрани скрипт в файл и запусти его оттуда."; return 1
  fi
  [[ "$src" == /usr/local/bin/rw ]] && { green "Команда rw уже установлена."; return 0; }
  install -m 755 "$src" /usr/local/bin/rw && green "✓ Готово: теперь можно просто набрать  rw"
}

offer_cmd() {
  local src; src=$(readlink -f "$0")
  [[ "$src" == /usr/local/bin/rw || -f "$HOME/.rw-nocmd" ]] && return
  if [[ ! -f /usr/local/bin/rw ]]; then
    install_cmd >/dev/null 2>&1 && info "Установил короткую команду ${CB}rw${C0} — дальше запускай просто  rw"
  elif ! cmp -s "$src" /usr/local/bin/rw; then
    local other; other=$(grep -m1 '^RP_VERSION=' /usr/local/bin/rw 2>/dev/null | cut -d'"' -f2)
    read -rp "Команда rw — другая версия (${other:-?}, а эта $RP_VERSION). Заменить её этой? [Y/n] " a
    [[ "$a" =~ ^[Nn]$ ]] || install_cmd
  fi
}

need_compose() { # все действия используют «docker compose» (v2)
  docker compose version >/dev/null 2>&1 && return 0
  fail "Нет Docker Compose v2 (команда «docker compose»)"
  command -v docker-compose >/dev/null && cause "стоит старый docker-compose v1 — RemnaPilot с ним не работает" \
                                       || cause "плагин compose не установлен"
  todo "apt install docker-compose-plugin" "или: curl -fsSL https://get.docker.com | sh"
  return 1
}

need_panel() {
  [[ -f "$RW_DIR/.env" ]] || { fail "Панель не найдена в $RW_DIR"; cause "нет файла $RW_DIR/.env"
                               todo "если панель в другом месте: Прочее → Сменить каталог панели" "если её нет — установи: Установка → Только панель"; return 1; }
  command -v docker >/dev/null || { fail "Не установлен Docker"; todo "установи: curl -fsSL https://get.docker.com | sh"; return 1; }
  need_compose || return 1
  command -v perl   >/dev/null || { fail "Не установлен perl"; todo "apt install perl"; return 1; }
}

UPD_LOG="" # файл с записью последнего обновления (для отката)

# Функция для sh: версия приложения в контейнере. Выполняется и здесь, и на нодах по SSH.
RP_VER_FN=$(cat <<'VERFN'
rp_ver() {
  c="$1"; v=""
  for k in org.opencontainers.image.version version org.label-schema.version; do
    v=$(docker inspect -f "{{index .Config.Labels \"$k\"}}" "$c" 2>/dev/null)
    case "$v" in ""|"<no value>") v="" ;; *) break ;; esac
  done
  if [ -z "$v" ]; then
    t=$(docker inspect -f '{{.Config.Image}}' "$c" 2>/dev/null); t="${t##*/}"; t="${t#*:}"
    case "$t" in [0-9]*.*|v[0-9]*.*) v="$t" ;; esac
  fi
  if [ -z "$v" ]; then
    v=$(docker exec "$c" sh -c 'for f in /opt/app/package.json /app/package.json /usr/src/app/package.json ./package.json; do [ -f "$f" ] && { sed -n "s/.*\"version\"[^\"]*\"\([^\"]*\)\".*/\1/p" "$f" | head -1; exit 0; }; done' 2>/dev/null)
  fi
  if [ -z "$v" ]; then
    v=$(docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$c" 2>/dev/null | sed -n 's/^[A-Z_]*VERSION=v\{0,1\}\([0-9][0-9.]*\).*/\1/p' | head -1)
  fi
  v="${v#v}"; case "$v" in [0-9]*) echo "$v" ;; esac
}
VERFN
)

local_ver() { # контейнер -> версия (кэш по ID контейнера: после пересоздания — заново)
  local id f v
  [[ -n "$DPS" ]] && id=$(dps_id "$1")
  [[ -n "$id" ]] || id=$(docker inspect -f '{{.Id}}' "$1" 2>/dev/null) || return 0
  [[ -n "$id" ]] || return 0
  f="/run/remnapilot/ver-${id:0:16}"
  [[ -s "$f" ]] && { cat "$f"; return 0; }
  v=$(sh -c "$RP_VER_FN"'
rp_ver "$1"' _ "$1" 2>/dev/null)
  [[ -n "$v" ]] && { mkdir -p /run/remnapilot 2>/dev/null; echo "$v" > "$f" 2>/dev/null; }
  echo "$v"
}

compose_of() { # каталог -> путь к compose-файлу
  local c; for c in "$1"/docker-compose.yml "$1"/docker-compose.yaml "$1"/compose.yml "$1"/compose.yaml; do
    [[ -f "$c" ]] && { echo "$c"; return 0; }; done; return 1
}

node_dir() { local d; for d in /opt/remnanode /opt/remnawave-node; do [[ -d "$d" ]] && compose_of "$d" >/dev/null && { echo "$d"; return 0; }; done; return 1; }

snapshot_images() { # каталог: запомнить текущие образы как <repo>:rp-prev, чтобы можно было откатиться
  local c id ref img repo; c=$(compose_of "$1") || return 0
  for id in $(cd "$1" && docker compose -f "$c" ps -q 2>/dev/null); do
    ref=$(docker inspect -f '{{.Config.Image}}' "$id"); img=$(docker inspect -f '{{.Image}}' "$id")
    [[ "$ref" == *remnawave* ]] || continue          # откатываем только образы Remnawave
    repo="${ref%:*}"; [[ "$ref" == *:* && "${ref##*:}" != */* ]] || repo="$ref"
    docker tag "$img" "$repo:rp-prev" && echo "IMG $1|$ref|$repo:rp-prev|$(local_ver "$id")" >> "$UPD_LOG"
  done
}

pull_up() { # каталог: скачать образы и пересоздать; вывод упавшей команды — в PULL_LOG
  local c log rc; PULL_LOG=""
  c=$(compose_of "$1") || { PULL_LOG="docker-compose не найден в $1"; return 1; }
  info "Обновляю $1"; log=$(mktemp)
  (cd "$1" && docker compose -f "$c" pull && docker compose -f "$c" up -d --remove-orphans) 2>&1 | tee "$log"; rc=${PIPESTATUS[0]}
  PULL_LOG=$(tail -c 20000 "$log"); rm -f "$log"; return "$rc"
}

wait_healthy() { # контейнер, секунд -> 0 если запущен и не unhealthy
  local i st
  for ((i=0; i<$2; i+=3)); do
    st=$(docker inspect -f '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{end}}' "$1" 2>/dev/null)
    case "$st" in "running healthy") return 0 ;; "running ") (( i >= 6 )) && return 0 ;; *unhealthy*|exited*|dead*) return 1 ;; esac
    sleep 3
  done
  [[ "$st" == running* ]]
}

new_upd_log() {
  local d="/opt/remnanode/backups"; [[ -f "$RW_DIR/.env" ]] && d="$RW_DIR/backups"
  mkdir -p "$d"; UPD_LOG="$d/update-$(date +%Y%m%d-%H%M%S).log"; : > "$UPD_LOG"
}

update_panel() { # без вопросов; спросит, только если бэкап базы не удался (и есть терминал)
  local ans c d dirs=() app before after
  need_panel || return 1
  local img_before img_after
  app=$(app_containers | head -1); before=$(local_ver "$app"); img_before=$(docker inspect -f '{{.Image}}' "$app" 2>/dev/null)
  [[ -n "$UPD_LOG" ]] || new_upd_log
  steps 4

  step "Бэкап базы"
  if backup_db pre-update; then echo "DUMP $(ls -1t "$RW_DIR"/backups/db-*-pre-update.sql.gz | head -1)" >> "$UPD_LOG"
  elif [[ -t 0 ]]; then
    yel "  Без бэкапа откатить базу после неудачного обновления не получится."
    ask "Продолжить без бэкапа? [y/N]"; read -r ans; [[ "$ans" =~ ^[Yy]$ ]] || { echo "  Отменено."; steps_done; return $RP_CANCEL; }
  else red "✖ Бэкап базы не сделан — без него не обновляю"; steps_done; return 1; fi

  step "Скачиваю образы и пересоздаю контейнеры"
  dirs+=("$RW_DIR")
  while read -r c; do d=$(dirname "$c"); [[ "$d" != "$RW_DIR" ]] && dirs+=("$d"); done < <(find_composes)
  for d in "${dirs[@]}"; do snapshot_images "$d"; done
  for d in "${dirs[@]}"; do
    pull_up "$d" || { fail "Не обновилось: $d" docker "$PULL_LOG"
                      todo "старые образы сохранены: Панель → Обновления → Откатить последнее обновление"; steps_done; return 1; }
  done
  docker image prune -f >/dev/null

  step "Жду запуска панели"
  if ! wait_healthy "$app" 90; then
    fail "Панель не запустилась после обновления" container "$(docker logs --tail 60 "$app" 2>&1)"
    todo "вернуть прошлую версию: Панель → Обновления → Откатить последнее обновление"
    steps_done; return 1
  fi

  step "Проверяю версию"
  after=$(local_ver "$app"); img_after=$(docker inspect -f '{{.Image}}' "$app" 2>/dev/null)
  if [[ "$img_before" == "$img_after" ]]; then green "✔ Панель уже на последней версии${after:+ v$after}"
  else green "✔ Панель обновлена${before:+: v$before}${after:+ → v$after}"; fi
  steps_done "Обновление панели"
}

update_local_node() {
  local d before after
  d=$(node_dir) || { echo "  Ноды на этом сервере нет."; return 0; }
  command -v docker >/dev/null || { fail "Не установлен Docker"; todo "установи: curl -fsSL https://get.docker.com | sh"; return 1; }
  need_compose || return 1
  [[ -n "$UPD_LOG" ]] || new_upd_log
  before=$(local_ver remnanode)
  steps 2
  step "Скачиваю образ ноды"
  snapshot_images "$d"
  pull_up "$d" || { fail "Нода не обновилась" docker "$PULL_LOG"; steps_done; return 1; }
  docker image prune -f >/dev/null
  step "Жду запуска ноды"
  if wait_healthy remnanode 45; then
    after=$(local_ver remnanode)
    [[ "$before" == "$after" ]] && green "✔ Нода уже на последней версии v${after:-?}" || green "✔ Нода обновлена: v${before:-?} → v${after:-?}"
    steps_done "Обновление ноды"
  else
    fail "Нода не запустилась" container "$(docker logs --tail 60 remnanode 2>&1)"; steps_done; return 1
  fi
}

update_all() {
  local n=0 has_panel="" has_node="" has_ssh=""
  [[ -f "$RW_DIR/.env" ]] && { has_panel=1; n=$((n + 1)); }
  node_dir >/dev/null && { has_node=1; n=$((n + 1)); }
  [[ -s "$NODES_FILE" ]] && { has_ssh=1; n=$((n + 1)); }
  (( n )) || { yel "Нечего обновлять: панели и нод на этом сервере нет, список нод пуст."; return 0; }
  new_upd_log
  steps "$n"
  [[ -n "$has_panel" ]] && { step "Панель (с бэкапом базы)"; update_panel 1 || { yel "Панель не обновилась — ноды не трогаю."; steps_done; return 1; }; }
  [[ -n "$has_node" ]] && { step "Нода на этом сервере"; update_local_node; }
  [[ -n "$has_ssh" ]] && { step "Ноды по SSH: $(wc -l < "$NODES_FILE")"; NODES_ALL=1 nodes_update; }
  steps_done "Всё обновлено"
}

rollback_update() {
  local logs=() i n f line dump ans d dirs=""
  mapfile -t logs < <(ls -1t "$RW_DIR"/backups/update-*.log /opt/remnanode/backups/update-*.log 2>/dev/null)
  (( ${#logs[@]} )) || { yel "Записей об обновлениях нет — откатывать нечего."; return 0; }
  f="${logs[0]}"
  section "ПОСЛЕДНЕЕ ОБНОВЛЕНИЕ  $(date -r "$f" '+%d.%m %H:%M')"
  while IFS='|' read -r d ref prev ver; do
    printf '   %s → вернуть %s%s%s\n' "$ref" "$C_ACC" "${ver:+v$ver}" "$C0"
  done < <(sed -n 's/^IMG //p' "$f")
  dump=$(sed -n 's/^DUMP //p' "$f" | head -1)
  [[ -n "$dump" ]] && echo "   база: $(basename "$dump")"
  ask "Откатить образы? [y/N]"; read -r ans; [[ "$ans" =~ ^[Yy]$ ]] || return 0

  while IFS='|' read -r d ref prev ver; do
    docker image inspect "$prev" >/dev/null 2>&1 || { yel "  ⚠ нет образа $prev — пропускаю"; continue; }
    docker tag "$prev" "$ref" && [[ " $dirs " != *" $d "* ]] && dirs+=" $d"
  done < <(sed -n 's/^IMG //p' "$f")
  for d in $dirs; do (cd "$d" && docker compose -f "$(compose_of "$d")" up -d); done
  green "✔ Образы возвращены"

  if [[ -n "$dump" && -f "$dump" ]]; then
    yel "Если новая версия успела изменить базу, старая панель может не запуститься без отката базы."
    ask "Восстановить и базу из $(basename "$dump")? [y/N]"; read -r ans
    [[ "$ans" =~ ^[Yy]$ ]] && RESTORE_FILE="$dump" restore_db
  fi
}

pin_panel_version() {
  local c last v cur ans
  need_panel || return 1
  c=$(compose_of "$RW_DIR") || { red "✖ docker-compose не найден"; return 1; }
  cur=$(grep -oE 'image:[[:space:]]*["'"'"']?remnawave/backend:[^"'"'"'[:space:]]+' "$c" | head -1 | sed -E 's/.*://')
  last=$(gh_latest remnawave/backend)
  info "Сейчас в compose: remnawave/backend:${cur:-?}   последняя: ${last:-?}"
  echo "   Введи версию (например ${last:-2.2.4}), «latest» — всегда последняя, «2» — последняя 2.x"
  ask "Версия"; read -r v; v="${v#v}"
  [[ "$v" =~ ^(latest|dev|[0-9]+(\.[0-9]+){0,2})$ ]] || { err "некорректная версия"; return 1; }
  cp -a "$c" "$c.bak-$(date +%Y%m%d-%H%M%S)"
  V="$v" perl -pi -e 's/(image:\s*["\x27]?remnawave\/backend:)[^"\x27\s]+/${1}$ENV{V}/' "$c"
  green "✔ В compose: remnawave/backend:$v"
  update_panel
}

# ----- обновление с GitHub (репозиторий задаётся в меню, в файл не вшит) -----
RP_SRC_FILE="/etc/rw/update_source"

rp_source() { local v; v=$(head -1 "$RP_SRC_FILE" 2>/dev/null | tr -d ' \r'); echo "${v:-$RP_DEFAULT_SOURCE}"; }

rp_source_urls() { # owner/repo → ссылки на последний релиз и на ветку main; полная ссылка → как есть
  local v; v=$(rp_source)
  [[ -n "$v" ]] || return 1
  if [[ "$v" == https://* ]]; then echo "$v"; return 0; fi
  v="${v#github.com/}"; v="${v%.git}"; v="${v%/}"
  echo "https://github.com/$v/releases/latest/download/remnapilot.sh"
  echo "https://raw.githubusercontent.com/$v/main/remnapilot.sh"
}

RP_FETCH_VERIFIED=0; RP_FETCH_BAD=0
rp_is_script() { bash -n "$1" 2>/dev/null && grep -q 'RP_NAME="RemnaPilot"' "$1"; }
rp_repo() { local v; v=$(rp_source); v="${v#github.com/}"; v="${v%.git}"; echo "${v%/}"; }

rp_fetch_latest() { # $1 = куда сохранить → 0, если скачан настоящий RemnaPilot
  # RP_FETCH_VERIFIED=1 — файл сверен с контрольной суммой релиза; RP_FETCH_BAD=1 — сумма НЕ совпала (подмена)
  local repo base sum got
  RP_FETCH_VERIFIED=0; RP_FETCH_BAD=0; repo=$(rp_repo)
  if [[ "$repo" == https://* ]]; then
    curl -fsSL --max-time 30 -o "$1" "$repo" 2>/dev/null && rp_is_script "$1"; return
  fi
  base="https://github.com/$repo/releases/latest/download"
  if curl -fsSL --max-time 30 -o "$1" "$base/remnapilot.sh" 2>/dev/null && rp_is_script "$1"; then
    sum=$(curl -fsSL --max-time 15 "$base/remnapilot.sh.sha256" 2>/dev/null | awk '{print $1}')
    if [[ "$sum" =~ ^[0-9a-f]{64}$ ]]; then
      got=$(sha256sum "$1" | awk '{print $1}')
      if [[ "$got" == "$sum" ]]; then RP_FETCH_VERIFIED=1; return 0; fi
      RP_FETCH_BAD=1; : > "$1"; return 1          # подменённый файл не используем вообще
    fi
    return 0                                        # старый релиз без контрольной суммы
  fi
  curl -fsSL --max-time 30 -o "$1" "https://raw.githubusercontent.com/$repo/main/remnapilot.sh" 2>/dev/null && rp_is_script "$1"
}

rp_verify_self() { # совпадает ли этот файл с официальным релизом → ok | modified | unknown
  local repo sum got t
  repo=$(rp_repo); [[ "$repo" == https://* ]] && { echo unknown; return; }
  [[ -f "$RP_SELF" ]] || { echo unknown; return; }
  got=$(sha256sum "$RP_SELF" | awk '{print $1}')
  sum=$(curl -fsSL --max-time 10 "https://github.com/$repo/releases/download/v$RP_VERSION/remnapilot.sh.sha256" 2>/dev/null | awk '{print $1}')
  if [[ "$sum" =~ ^[0-9a-f]{64}$ ]]; then [[ "$got" == "$sum" ]] && { echo ok; return; }
  else
    # у старых релизов нет .sha256 — сравниваем с самим файлом релиза
    t=$(mktemp)
    if curl -fsSL --max-time 15 -o "$t" "https://github.com/$repo/releases/download/v$RP_VERSION/remnapilot.sh" 2>/dev/null; then
      [[ "$(sha256sum "$t" | awk '{print $1}')" == "$got" ]] && { rm -f "$t"; echo ok; return; }
    else rm -f "$t"; echo unknown; return; fi
    rm -f "$t"
  fi
  echo modified
}

verify_line() {
  case "$(rp_verify_self)" in
    ok)       echo "$(dot ok) ${C_OK}официальный релиз${C0}" ;;
    modified) echo "$(dot warn) ${C_WARN}не совпадает с релизом v$RP_VERSION — изменён или не из релиза${C0}" ;;
    *)        echo "$(dot off) ${C_MUT}не проверить (нет связи или релиз без суммы)${C0}" ;;
  esac
}

rp_remote_version() { # версия на GitHub (кэш на 6 часов, чтобы меню не тормозило)
  local cache=/etc/rw/.latest_version t
  [[ -n "$(rp_source)" ]] || return 1
  if [[ -f "$cache" ]] && (( $(date +%s) - $(stat -c %Y "$cache") < 21600 )); then cat "$cache"; return 0; fi
  mkdir -p /etc/rw 2>/dev/null
  t=$(mktemp); rp_fetch_latest "$t" && grep -m1 '^RP_VERSION=' "$t" | cut -d'"' -f2 | tee "$cache" 2>/dev/null; rm -f "$t"
}

self_update_online() {
  local t nv
  info "Скачиваю с GitHub..."
  t=$(mktemp); rm -f /etc/rw/.latest_version
  if ! rp_fetch_latest "$t"; then
    rm -f "$t"
    if (( RP_FETCH_BAD )); then
      red "✖ Контрольная сумма не совпала с релизом — файл подменён или повреждён. Обновление отменено."
      jlog FAIL "Обновление RemnaPilot отменено: контрольная сумма не совпала"
      tg_text "⚠️ $(hostname): RemnaPilot — контрольная сумма обновления не совпала, обновление отменено"
    else fail "remnapilot.sh не скачался ($(rp_source))" net "$(curl -fsS --max-time 10 -o /dev/null https://github.com 2>&1 || true)"; fi
    return 1
  fi
  nv=$(grep -m1 '^RP_VERSION=' "$t" | cut -d'"' -f2)
  if [[ "$nv" == "$RP_VERSION" ]]; then green "✔ У тебя последняя версия (v$RP_VERSION)"; rm -f "$t"; return 0; fi
  if (( RP_FETCH_VERIFIED )); then
    green "✔ Подлинность подтверждена: контрольная сумма совпадает с релизом v$nv"
  else
    yel "⚠ У релиза нет контрольной суммы — подлинность не проверить."
    [[ -n "${RP_AUTO:-}" ]] && { rm -f "$t"; return 1; }
    ask "Всё равно установить? [y/N]"; read -r a; [[ "$a" =~ ^[Yy]$ ]] || { rm -f "$t"; return 0; }
  fi
  self_update "$t"; local rc=$?; rm -f "$t"; return $rc
}

self_update_menu() { # только GitHub: сразу проверить и обновить
  local rv; rv=$(rp_remote_version)
  echo "   Сейчас v$RP_VERSION, на GitHub ${rv:+v$rv}${rv:-—}"; echo
  run_action "Обновление RemnaPilot (GitHub)" self_update_online
}

# ----- самообновление из файла -----
self_update() { # $1 = путь к новому файлу (необязательно — спросит)
  local f="${1:-}" nv src
  if [[ -z "$f" ]]; then
    echo "  Загрузи новую версию на сервер (scp или SFTP) и укажи путь к файлу."
    ask "Путь к новому remnapilot.sh"; read -re f
  fi
  [[ -f "$f" ]] || { err "файл не найден: $f"; return 1; }
  bash -n "$f" 2>/dev/null && grep -q 'RP_NAME="RemnaPilot"' "$f" || { red "✖ Это не RemnaPilot или файл повреждён"; return 1; }
  nv=$(grep -m1 '^RP_VERSION=' "$f" | cut -d'"' -f2)
  if [[ "$nv" == "$RP_VERSION" ]]; then green "✔ Это та же версия (v$RP_VERSION)"; return 0; fi
  if [[ "$(printf '%s\n%s\n' "$RP_VERSION" "$nv" | sort -V | tail -1)" != "$nv" ]]; then
    yel "В файле версия v$nv — она старее текущей v$RP_VERSION."
    [[ -n "${RP_AUTO:-}" ]] && return 0
    ask "Всё равно заменить? [y/N]"; read -r a; [[ "$a" =~ ^[Yy]$ ]] || return 0
  fi
  install -m 755 "$f" /usr/local/bin/rw || return 1
  src=$(readlink -f "$0" 2>/dev/null)
  [[ -f "$src" && "$src" != /usr/local/bin/rw && "$src" != "$(readlink -f "$f")" ]] && cp -f /usr/local/bin/rw "$src.new" && mv -f "$src.new" "$src"
  jlog INFO "RemnaPilot обновлён до v$nv"
  [[ -n "${RP_AUTO:-}" ]] && { green "✔ RemnaPilot v$RP_VERSION → v$nv"; return 0; }
  green "✔ RemnaPilot v$RP_VERSION → v$nv — перезапускаю"; sleep 1
  rp_reexec /usr/local/bin/rw
}

update_menu() {
  local c pv pl nv nl sv sl app sub_ct
  while true; do
    screen "Обновления"; echo
    info "Проверяю версии..."
    app=""; pv=""; nv=""; sv=""
    if [[ -f "$RW_DIR/.env" ]] && command -v docker >/dev/null; then
      app=$(app_containers | head -1); pv=$(local_ver "$app"); pl=$(gh_latest remnawave/backend)
      sub_ct=$(docker ps --format '{{.Names}}\t{{.Image}}' | awk -F'\t' '$2 ~ /subscription-page/ {print $1; exit}')
      [[ -n "$sub_ct" ]] && { sv=$(local_ver "$sub_ct"); sl=$(gh_latest remnawave/subscription-page); }
    fi
    if node_dir >/dev/null && command -v docker >/dev/null; then nv=$(local_ver remnanode); nl=$(gh_latest remnawave/node); fi
    printf '\e[1A\e[2K'   # убрать «Проверяю версии...»
    box_top
    [[ -n "$app" ]]    && ver_line "Панель"   "$pv" "$pl"
    [[ -n "$sub_ct" ]] && ver_line "Подписка" "$sv" "$sl"
    node_dir >/dev/null && ver_line "Нода"    "$nv" "$nl"
    [[ -s "$NODES_FILE" ]] && box_line "${C_MUT}$(padr "Ноды SSH" 11)${C0}$(wc -l < "$NODES_FILE") в списке"
    if [[ -n "$(rp_source)" ]]; then ver_line "RemnaPilot" "$RP_VERSION" "$(rp_remote_version)"
    else box_line "${C_MUT}$(padr "RemnaPilot" 11)${C0}v$RP_VERSION  ${C_MUT}(источник обновлений не задан)${C0}"; fi
    box_bottom

    section "ОБНОВИТЬ"
    item 1 "Всё сразу" "панель + ноды"
    item 2 "Панель" "с бэкапом базы"
    item 3 "Ноду на этом сервере"
    item 4 "Ноды по SSH"
    item 5 "RemnaPilot" "GitHub или файл"
    section "ВЕРСИИ"
    item 6 "Откатить последнее обновление"
    item 7 "Закрепить версию панели" "или вернуть latest"
    item 8 "Автообновление" "$(au_mode_name "$(au_mode)")"
    hr; item 0 "Назад"
    ask; read -r c; echo
    case "$c" in
      1) run_action "Обновление: всё" update_all; pause ;;
      2) UPD_LOG=""; run_action "Обновление панели" update_panel; pause ;;
      3) UPD_LOG=""; run_action "Обновление ноды" update_local_node; pause ;;
      4) run_action "Обновление нод по SSH" nodes_update; pause ;;
      5) self_update_menu; pause ;;
      6) run_action "Откат обновления" rollback_update; pause ;;
      7) run_action "Закрепление версии панели" pin_panel_version; pause ;;
      8) au_menu ;;
      0|q) return ;;
    esac
  done
}

change_dir() {
  read -rp "Путь к Remnawave [$RW_DIR]: " in
  in="${in:-$RW_DIR}"
  [[ -f "$in/.env" ]] && { RW_DIR="$in"; green "✓ Каталог: $RW_DIR"; } || red "Там нет .env"
}


# ---------- справка rw --help ----------
show_help() {
  local A="" B="" M="" Z=""
  [[ -t 1 || -n "${RP_HELP_TTY:-}" ]] && { A="$C_ACC"; B="$CB"; M="$C_MUT"; Z="$C0"; }   # в EN справка идёт через фильтр перевода
  h_sec() { printf '\n%s%s%s\n' "$B" "$(T "$1")" "$Z"; }
  h_cmd() { printf '  %s%s%s\n      %s\n' "$A" "$1" "$Z" "$(T "$2")"; }
  h_ex()  { printf '  %s%s%s\n' "$M" "$(T "$1")" "$Z"; }
  printf '%s%s v%s%s — %s\n' "$B" "$RP_NAME" "$RP_VERSION" "$Z" "$(T "пульт управления Remnawave")"
  h_ex "Все команды работают на сервере под root. Без аргументов открывается меню."

  h_sec "ЗАПУСК"
  h_cmd "rw" "открыть меню"
  h_cmd "rw --lang en" "интерфейс на английском (rw --lang ru — обратно)"
  h_cmd "rw --dir /opt/remnawave" "каталог панели, если он не стандартный"

  h_sec "ДОМЕНЫ"
  h_cmd "rw panel.example.com" "сменить домен панели"
  h_cmd "rw --dry-run panel.example.com" "показать, что изменится, ничего не меняя"
  h_cmd "rw --sub sub.example.com" "сменить домен подписки"
  h_cmd "rw --old old.example.com panel.example.com" "если старый домен не нашёлся сам"
  h_cmd "rw --skip-cert panel.example.com" "сменить домен без выпуска сертификата"
  h_cmd "rw --cert-method http|alpn|dns|manual …" "способ выпуска: порт 80, порт 443, DNS Cloudflare, TXT вручную"
  h_ex  "Пример:  CF_Token=токен rw --cert-method dns panel.example.com"

  h_sec "СЕРТИФИКАТЫ"
  h_cmd "rw --cert-status" "сколько дней осталось у каждого сертификата"

  h_sec "ОБНОВЛЕНИЯ"
  h_cmd "rw --check-updates" "что можно обновить: RemnaPilot, панель, ноду"
  h_cmd "rw --update" "обновить панель — с бэкапом базы перед обновлением"
  h_cmd "rw --update-all" "панель, ноду на этом сервере и ноды по SSH"
  h_cmd "rw --self-update" "обновить RemnaPilot с GitHub (с проверкой подлинности)"
  h_cmd "rw --self-update ./remnapilot.sh" "обновить RemnaPilot из скачанного файла"

  h_sec "БЭКАПЫ"
  h_cmd "rw --backup" "бэкап сейчас: база + .env + список нод, отправка в Telegram"
  h_cmd "rw --decrypt backup.tar.gz.enc" "расшифровать архив из Telegram паролем"
  h_ex  "Пример:  rw --decrypt backup.tar.gz.enc && tar -xzf backup.tar.gz"

  h_sec "ПРОВЕРКИ"
  h_cmd "rw --selftest" "готов ли сервер: Docker, порты, DNS, время, связь (ничего не меняет)"
  h_cmd "rw --verify" "совпадает ли этот файл с официальным релизом"

  h_sec "ПРОЧЕЕ"
  h_cmd "rw --whats-new" "что нового в этой версии"
  h_cmd "rw --changelog" "вся история изменений"
  h_cmd "rw --uninstall" "удалить RemnaPilot (панель и ноды не трогаются)"
  h_cmd "rw --version" "версия"
  echo
  h_ex "Журнал действий: /var/log/remnapilot.log · Документация: github.com/Dubstep2004/RemnaPilot"
}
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

# ---------- старт ----------
RP_ARGS=("$@")
need_val() { [[ -n "${2:-}" && "$2" != -* ]] || { echo "Флаг $1 требует значение (см. --help)"; exit 1; }; }
while [[ $# -gt 0 ]]; do
  case "$1" in
    --old|--dir|--cert-method|--sub|--lang) need_val "$1" "${2:-}" ;;
  esac
  case "$1" in
    --old)       OLD="$2"; shift 2 ;;
    --dir)       RW_DIR="$2"; shift 2 ;;
    --dry-run)   DRY=1; shift ;;
    --skip-cert) SKIP_CERT=1; shift ;;
    --cert-method) CERT_METHOD="$2"; [[ "$CERT_METHOD" =~ ^(http|alpn|dns|manual)$ ]] || { echo "--cert-method: http|alpn|dns|manual"; exit 1; }; shift 2 ;;
    --update)    DO_UPDATE=1; shift ;;
    --update-all) DO_UPDATE_ALL=1; shift ;;
    --auto-update) DO_AU=1; shift ;;
    --backup)    DO_BACKUP=1; shift ;;
    --check-updates) DO_CHECK=1; shift ;;
    --verify)    DO_VERIFY=1; shift ;;
    --selftest)  DO_SELFTEST=1; shift ;;
    --changelog) DO_CHANGELOG=1; shift ;;
    --decrypt)   [[ -n "${2:-}" ]] || { echo "Укажи файл: rw --decrypt архив.tar.gz.enc"; exit 1; }; DO_DECRYPT="$2"; shift 2 ;;
    --whats-new) DO_WHATSNEW=1; shift ;;
    --uninstall) DO_UNINSTALL=1; shift ;;
    --geo-update-local) DO_GEO="${2:-loyal}"; [[ "$DO_GEO" == -* ]] && DO_GEO=loyal || shift; shift ;;
    --self-update) [[ $EUID -eq 0 ]] || { echo "Нужен root"; exit 1; }
                   if [[ -n "${2:-}" && "$2" != -* ]]; then self_update "$2"; else self_update_online; fi; exit $? ;;
    --sub)       SUB_NEW="$2"; shift 2 ;;
    --cert-status) DO_CERT_STATUS=1; shift ;;
    -h|--help)   DO_HELP=1; shift ;;
    -v|--version) echo "$RP_NAME $RP_VERSION"; exit 0 ;;
    --lang)      RP_LANG="$2"; [[ "$RP_LANG" == en ]] || RP_LANG=ru; shift 2 ;;
    -*)          red "Неизвестный флаг $1"; exit 1 ;;
    *)           NEW="$1"; shift ;;
  esac
done

if [[ -n "${DO_HELP:-}" ]]; then        # справка не требует root и идёт до остальной инициализации
  apply_ui
  if [[ "$RP_LANG" == en && -f "$RP_SELF" ]] && command -v perl >/dev/null; then rp_load_dict; [[ -t 1 ]] && RP_HELP_TTY=1; show_help | rp_translate
  else show_help; fi
  exit 0
fi

[[ $EUID -eq 0 ]] || { red "Запусти от root (sudo)"; exit 1; }
upgrade_renew_hooks 2>/dev/null      # правила автопродления старых версий → новые (порт открывается только на время продления)

# Запуск через «bash <(curl …)»: файла скрипта нет — ставим его в /usr/local/bin/rw и перезапускаемся оттуда,
# иначе не работают перевод, cron-задачи и смена языка
if [[ ! -f "$RP_SELF" ]]; then
  _t=$(mktemp)
  if rp_fetch_latest "$_t" && install -m 755 "$_t" /usr/local/bin/rw; then
    rm -f "$_t"; echo "RemnaPilot установлен в /usr/local/bin/rw — дальше запускай командой: rw"
    exec /usr/local/bin/rw "${RP_ARGS[@]}"
  fi
  rm -f "$_t"
fi

apply_ui

if [[ "$RP_LANG" == en && -f "$RP_SELF" ]] && command -v perl >/dev/null; then
  rp_load_dict
  exec 3>&1 4>&2
  exec > >(rp_translate) 2>&1
  RP_TR_PID=$!
  trap 'tty_restore; exec >&- 2>&-; wait "$RP_TR_PID" 2>/dev/null' EXIT
fi
if [[ -n "$NEW" || -n "${SUB_NEW:-}" || ${DO_UPDATE:-0} == 1 || ${DO_CERT_STATUS:-0} == 1 ]]; then
  need_panel || exit 1
fi

if (( ${DO_SELFTEST:-0} )); then
  rp_selftest; exit 0
elif [[ -n "${DO_DECRYPT:-}" ]]; then
  bk_decrypt "$DO_DECRYPT"; exit $?
elif (( ${DO_CHANGELOG:-0} )); then
  { printf '\n  %s%sИстория изменений RemnaPilot%s\n' "$C_ACC2" "$CB" "$C0"; show_changes; echo; } | RP_PAGER_TOP=1 show_paged; exit 0
elif (( ${DO_WHATSNEW:-0} )); then
  whats_new ""; exit 0
elif (( ${DO_UNINSTALL:-0} )); then
  rp_uninstall; exit 0
elif (( ${DO_VERIFY:-0} )); then
  case "$(rp_verify_self)" in
    ok)       green "✔ Подлинный RemnaPilot v$RP_VERSION — файл совпадает с официальным релизом"; exit 0 ;;
    modified) yel "⚠ Файл не совпадает с официальным релизом v$RP_VERSION: он изменён или скачан не из релиза."
              echo "  Поставить официальный: Панель → Обновления → RemnaPilot → 1"; exit 2 ;;
    *)        yel "Не удалось проверить: нет связи с GitHub или у релиза нет контрольной суммы"; exit 3 ;;
  esac
elif (( ${DO_AU:-0} )); then
  with_lock "Автообновление" au_run; rc=$?; (( rc == 75 )) && lock_timeout "Автообновление" /etc/rw/.autoupdate_last; exit $rc
elif (( ${DO_BACKUP:-0} )); then
  with_lock "Автобэкап" bk_run; rc=$?; (( rc == 75 )) && lock_timeout "Автобэкап" /etc/rw/.backup_last; [[ -f /etc/rw/.backup_last ]] && cut -d'|' -f3 /etc/rw/.backup_last; exit $rc
elif (( ${DO_CHECK:-0} )); then
  au_check_all; update_hints | sed -E 's/\x1b\[[0-9;]*m//g'; exit 0
elif [[ -n "${DO_GEO:-}" ]]; then
  with_lock "Обновление geo" bash -c "$(geo_script "$DO_GEO")"
elif (( ${DO_CERT_STATUS:-0} )); then
  cert_status
elif [[ -n "${SUB_NEW:-}" ]]; then
  run_action "$( (( ${DRY:-0} )) && echo "Предпросмотр смены домена подписки" || echo "Смена домена подписки")" change_sub_domain "$SUB_NEW" "$DRY"
elif (( ${DO_UPDATE_ALL:-0} )); then
  run_action "Обновление: всё" update_all
elif (( ${DO_UPDATE:-0} )); then
  run_action "Обновление панели" update_panel
elif [[ -n "$NEW" ]]; then
  run_action "$( (( ${DRY:-0} )) && echo "Предпросмотр смены домена" || echo "Смена домена")" change_domain "$NEW" "$OLD" "$DRY"
else
  offer_cmd
  check_whats_new
  # автопроверка обновлений включена по умолчанию (раз в сутки ночью); выключается в Панель → Обновления → Автообновление
  [[ -f "$AU_CONF" || -f /etc/cron.d/remnapilot-update ]] || au_install_cron 2>/dev/null
  # раз в сутки при запуске — тихо обновить кэш версий в фоне
  if [[ ! -f /etc/rw/.latest_version ]] || (( $(date +%s) - $(stat -c %Y /etc/rw/.latest_version 2>/dev/null || echo 0) > 86400 )); then
    ( au_check_all >/dev/null 2>&1 & ) 2>/dev/null
  fi
  menu
fi
exit $?          # код действия: cron и скрипты видят, если обновление или смена домена не удались

# Словарь интерфейса RU → EN (используется при RP_LANG=en)
: <<'__RP_EN_END__'
__RP_EN__
Если всё хорошо — старую панель можно удалить. Если нет — запусти её здесь: Панель → Пересоздать контейнеры.	If all is fine, you can delete the old panel. If not, start it here: Panel → Recreate containers.
Сертификаты: если способ не сработал — сразу предлагает другой (порт 80, 443, DNS Cloudflare, DNS вручную)	Certificates: if a method fails, another one is offered right away (port 80, 443, DNS Cloudflare, manual DNS)
Смена домена панели не пугает «старые ссылки подписки перестанут работать», если подписка на своём домене	Panel domain change no longer warns "old subscription links will stop working" when the subscription has its own domain
Готово. Сертификат для старого домена, если он в Nginx, перевыпусти: Панель → Сертификаты.	Done. If the old domain's certificate is in Nginx, reissue it: Panel → Certificates.
Восстановление не удалось — изменения откачены (одна транзакция). Панель запущена со старыми данными.	Restore failed — changes were rolled back (single transaction). The panel is running with the old data.
Смена доменов панели и подписки в одном пункте: один бэкап, один перезапуск, сертификаты сразу на оба	Panel and subscription domain change in one item: one backup, one restart, certificates for both at once
Причина: проверку получил не этот сервер — домен смотрит на другой IP или включён прокси Cloudflare.	Reason: the challenge reached another server — the domain points to another IP or the Cloudflare proxy is on.
Раздел «Обновления»: панель, страница подписки, нода здесь и ноды по SSH — с версиями «было → стало»	"Updates" section: panel, subscription page, local node and SSH nodes — with "was → now" versions
Сертификаты: понятная причина ошибки — порт закрыт у хостера, прокси Cloudflare, DNS, лимит Let	Certificates: clear error reasons — port closed at the hoster, Cloudflare proxy, DNS, Let
Сертификаты: хуки продления свои для каждого домена — второй сертификат больше не ломает первый	Certificates: separate renewal hooks per domain — a second certificate no longer breaks the first
минимальный. Если у домена несколько имён, записей будет несколько с одним именем — добавь все.	minimal. If the domain has several names, there will be several records with the same name — add them all.
Тюнинг убран, алгоритм — cubic. Остальные параметры вернутся к умолчаниям после перезагрузки.	Tuning removed, algorithm is cubic. Other parameters return to defaults after a reboot.
На новом сервере запусти  rw  → «Сертификаты» → перевыпусти, чтобы заработало автопродление.	On the new server run  rw  → "Certificates" → reissue so auto-renewal works.
Нужен API-токен Cloudflare: dash.cloudflare.com → My Profile → API Tokens → «Edit zone DNS».	A Cloudflare API token is needed: dash.cloudflare.com → My Profile → API Tokens → "Edit zone DNS".
Откатить: «Обновления» → «Откатить последнее обновление» (вернёт образы и при желании базу).	Roll back: "Updates" → "Roll back last update" (restores images and, optionally, the database).
Чтобы вынести подписку на свой домен, нужна страница подписки (remnawave/subscription-page).	To move the subscription to its own domain you need the subscription page (remnawave/subscription-page).
смотрит не на этот сервер (похоже на прокси Cloudflare) — TLS-ALPN через прокси не работает.	does not point to this server (looks like the Cloudflare proxy) — TLS-ALPN does not work through a proxy.
Если новая версия успела изменить базу, старая панель может не запуститься без отката базы.	If the new version already changed the database, the old panel may not start without a database rollback.
Сертификаты: выпуск через DNS вручную (TXT-запись у любого регистратора) с проверкой записи	Certificates: manual DNS issuance (TXT record at any registrar) with record check
Лимит логов Docker применён (для контейнеров, созданных заново — «Пересоздать контейнеры»)	Docker log limit applied (for newly created containers — "Recreate containers")
Рядом есть .env из того же бэкапа. Восстановить и его? (нужно, если менялись JWT-секреты)	There is a .env from the same backup. Restore it too? (needed if JWT secrets changed)
Открой его в панели хостера (firewall / security group) или выбери DNS — порты не нужны.	Open it in your hoster's panel (firewall / security group) or choose DNS — no ports needed.
Порты, опубликованные Docker (ports: в compose), ufw НЕ закрывает — Docker обходит его.	Ports published by Docker (ports: in compose) are NOT blocked by ufw — Docker bypasses it.
а домен и сертификат на сервере подписки нужно сменить там (этим же скриптом: Домены → Сменить домены).	and the domain and certificate on the subscription server must be changed there (with this script: Domains → Change domains).
Панель здесь будет остановлена на время переноса (подписки и ноды продолжат работать).	The panel here will be stopped during the move (subscriptions and nodes keep working).
похоже, страница подписки стоит на другом сервере. Здесь поменяется только .env панели	looks like the subscription page is on another server. Only the panel .env will change here
хуков нет — при standalone-выпуске продление упрётся в занятый порт (исправит пункт 2)	no hooks — with standalone issuance renewal will hit a busy port (item 2 fixes it)
Пока не видно — DNS обновляется от минуты до получаса. Подожди и нажми Enter ещё раз.	Not visible yet — DNS updates take from a minute to half an hour. Wait and press Enter again.
После замены ВСЕ API-токены перестанут работать: страница подписки, боты, интеграции.	After replacing it ALL API tokens stop working: subscription page, bots, integrations.
Мелочи: --help, проверка номера при удалении ноды, статус SSL без ложного «истёк»	Minor: --help, number check when removing a node, SSL status without false "expired"
Список нод пуст. Если на нодах firewall пускает только старый IP панели — разреши	Node list is empty. If the node firewall only allows the old panel IP — allow
Проверка открытых портов сообщает, если строку в compose не удалось исправить	Open ports check reports when a compose line could not be fixed
Если выключить пароль сейчас — ты потеряешь доступ. Сначала добавь свой ключ	If you disable the password now you will lose access. Add your key first
Причина: домен не найден в DNS или не указывает на сервер. Проверь A-запись.	Reason: the domain is not in DNS or does not point to the server. Check the A record.
Не удалось войти без пароля. Сейчас попрошу пароль один раз и добавлю ключ.	Could not log in without a password. I will ask for the password once and add a key.
Откроется Rescue CLI панели. «Reset superadmin» удалит текущего суперадмина	The panel Rescue CLI will open. "Reset superadmin" deletes the current superadmin
Проверь в новом окне, что вход по ключу работает, прежде чем закрывать это.	Check in a new window that key login works before closing this one.
Меню, смена домена панели и подписки, сертификаты, бэкап/восстановление БД	Menu, panel and subscription domain change, certificates, DB backup/restore
Причина: неверный токен Cloudflare или у него нет прав Zone → DNS → Edit.	Reason: wrong Cloudflare token or it lacks Zone → DNS → Edit permission.
Установка не удалась (если пользователь не root — нужен sudo без пароля).	Installation failed (if the user is not root, passwordless sudo is required).
слишком много попыток). Подожди час (или неделю при лимите сертификатов).	too many attempts). Wait an hour (or a week for the certificate limit).
Дополнительные порты через пробел (например 8443/tcp 2053/udp) или Enter	Extra ports separated by spaces (e.g. 8443/tcp 2053/udp) or Enter
Остановка контейнеров в правильном порядке: сначала прокси, потом панель	Containers stop in the right order: proxy first, then panel
Смена домена панели больше не сбрасывает свой путь подписки на /api/sub	Panel domain change no longer resets a custom subscription path to /api/sub
Поддержка доменов в зоне .рф (punycode) и доменов с заглавными буквами	Support for IDN domains (punycode) and domains with capital letters
Отдельного домена подписки нет — он меняется вместе с доменом панели.	There is no separate subscription domain — it changes together with the panel domain.
Подожди обновления DNS и открой панель — данные должны быть на месте.	Wait for DNS to update and open the panel — the data should be there.
Проверь их в «Безопасность» → там же можно привязать их к 127.0.0.1.	Check them in "Security" → you can bind them to 127.0.0.1 there.
Скрипт запускается на чистом сервере без docker — для установки ноды	The script runs on a clean server without docker — for node installation
Безопасность, логи, установка и массовое обновление нод, команда rw	Security, logs, node installation and bulk update, rw command
Для лимита логов Docker нужен перезапуск Docker — VPN прервётся на	The Docker log limit needs a Docker restart — VPN will drop for
Команда rw установлена из другой версии скрипта. Обновить её этой?	The rw command is from another script version. Replace it with this one?
Сертификат не выпущен — сделай это позже в разделе «Сертификаты».	Certificate not issued — do it later in "Certificates".
берётся в панели: Ноды → Management → + → Copy docker-compose.yml	is taken from the panel: Nodes → Management → + → Copy docker-compose.yml
или на сервере панели: docker exec -it remnawave cli → Get SECRET	or on the panel server: docker exec -it remnawave cli → Get SECRET
На новом сервере уже есть /opt/remnawave — он будет перезаписан.	The new server already has /opt/remnawave — it will be overwritten.
Сгенерировать новый? (обнови его в Prometheus, если используешь)	Generate a new one? (update it in Prometheus if you use it)
Сертификатов Nginx не найдено (Caddy/Traefik обновляют их сами).	No Nginx certificates found (Caddy/Traefik renew them themselves).
панели (порт ноды откроется только для него; пусто — пропустить)	panel IP (the node port will be opened only for it; empty — skip)
На новом сервере: подниму базу, восстановлю дамп, запущу панель	On the new server: start the database, restore the dump, start the panel
Обновить панель, ноды и сам RemnaPilot — Панель → Обновления.	Update the panel, nodes and RemnaPilot itself — Panel → Updates.
Готово. В панели нажми Next / проверь, что нода стала онлайн.	Done. Press Next in the panel / check that the node is online.
Оставить старый домен рабочим, чтобы подписки не отвалились?	Keep the old domain working so subscriptions don't break?
Откат: раздел «Обновления» → «Откатить последнее обновление»	Rollback: "Updates" → "Roll back last update"
У клиентов в приложениях сохранены ссылки со старым доменом.	Clients' apps have links with the old domain saved.
больше соединений и открытых файлов — для множества клиентов	more connections and open files — for many clients
для /var/log/remnanode: каждый день, хранить 7 дней, сжимать	for /var/log/remnanode: daily, keep 7 days, compress
перестанут работать — пользователям нужно обновить подписку.	will stop working — users need to update their subscription.
после этого открой панель в браузере и зарегистрируй нового.	then open the panel in a browser and register a new one.
Откат последнего обновления: старые образы + база из бэкапа	Roll back the last update: old images + database from backup
Скопирую /opt/remnawave (конфиги, сертификаты, .env) и дамп	Copy /opt/remnawave (configs, certificates, .env) and the dump
по умолчанию (ZeroSSL просил e-mail и не работал с .ru/.рф)	by default (ZeroSSL required e-mail and did not work with .ru/.рф)
Домен подписки не найден в конфигах прокси на этом сервере	Subscription domain not found in proxy configs on this server
Старая панель останется (остановленной) — можно вернуться.	The old panel stays (stopped) — you can go back.
Запускаю базу и восстанавливаю данные на новом сервере...	Starting the database and restoring data on the new server...
открыт для всех. Включи ufw, предварительно разрешив SSH.	is open to everyone. Enable ufw after allowing SSH.
Проверить и исправить секреты, пароль БД, открытые порты	Check and fix secrets, DB password, open ports
Через прокси Cloudflare работает только порт 80 или DNS.	Only port 80 or DNS works through the Cloudflare proxy.
Какие обновить? (Enter — все, или номера через запятую)	Which to update? (Enter — all, or numbers separated by commas)
Не закрывай это окно! Открой НОВОЕ подключение:  ssh -p	Do not close this window! Open a NEW connection:  ssh -p
Обновить всё» одной кнопкой: бэкап базы → панель → ноды	Update all" with one button: DB backup → panel → nodes
Проверю новый сервер, при необходимости поставлю Docker	Check the new server, install Docker if needed
Сгенерировать новый? (обнови его у получателя вебхуков)	Generate a new one? (update it at the webhook receiver)
перестанут работать, при необходимости оставь редирект.	will stop working, keep a redirect if needed.
Убедись, что ТЫ СЕЙЧАС вошёл по ключу, а не по паролю.	Make sure YOU ARE NOW logged in with a key, not a password.
в конфиге Nginx — выпусти его в разделе «Сертификаты».	in the Nginx config — issue it in "Certificates".
это домен панели — для подписки на домене панели укажи	this is the panel domain — for a subscription on the panel domain set
Скопируй целиком и вставь на новом сервере (под root)	Copy it all and paste on the new server (as root)
Установить короткую команду  rw  для запуска скрипта?	Install the short command  rw  to launch the script?
ошибок за 10 минут → бан на 1 час, повторно — дольше.	failures in 10 minutes → 1 hour ban, longer on repeat.
Исправлен вылет на необъявленных переменных (set -u)	Fixed crash on undeclared variables (set -u)
Панель не поднялась после обновления. Последние логи	The panel did not start after the update. Last logs
Подписка отдаётся с домена панели — старые ссылки на	The subscription is served from the panel domain — old links to
Разрешу IP новой панели на нодах (если они в списке)	Allow the new panel IP on nodes (if they are in the list)
алиас старого домена подписки с правильными скобками	old subscription domain alias with correct brackets
останутся открытыми — доступ к серверу не потеряешь.	will stay open — you won't lose access to the server.
с ssl не найден — сертификат выпустит Caddy/Traefik.	with ssl not found — Caddy/Traefik will issue the certificate.
Это порт SSH — не закрываю, иначе потеряешь доступ.	This is the SSH port — not closing it, or you'd lose access.
Их нужно будет создать заново в панели и прописать	You will need to create them again in the panel and set
Пересоздать контейнеры, чтобы применить изменения?	Recreate containers to apply the changes?
Сгенерировать новый? Все админы будут разлогинены.	Generate a new one? All admins will be logged out.
Смена домена не трогает копии .env в папке backups	Domain change no longer touches .env copies in the backups folder
большие TCP-буферы — скорость на дальних маршрутах	large TCP buffers — speed on long routes
неиспользуемые Docker-образы без тега и кэш сборки	unused untagged Docker images and build cache
Закрепление версии панели (или возврат на latest)	Pin the panel version (or return to latest)
Остановлю панель здесь и сделаю свежий бэкап базы	Stop the panel here and make a fresh DB backup
Подписка была на домене панели — старые ссылки на	The subscription was on the panel domain — old links to
Вход по паролю выключен, root — только по ключу.	Password login disabled, root — key only.
включён, тюнинг применён. Перезагрузка не нужна.	enabled, tuning applied. No reboot needed.
не резолвится — сертификат может не выпуститься.	does not resolve — the certificate may fail to issue.
Добавить в список для массового обновления? Имя	Add to the list for bulk updates? Name
Записей об обновлениях нет — откатывать нечего.	No update records — nothing to roll back.
Подписка не менялась — ссылки клиентов прежние.	Subscription not changed — client links stay the same.
Сбросить суперадмина / включить вход по паролю	Reset superadmin / enable password login
быстрее на каналах с потерями и большим пингом	faster on lossy, high-latency links
не удалось определить старый домен, укажи его	could not detect the old domain, specify it
БД не запущена — пароль Postgres не проверен	DB is not running — Postgres password not checked
Не удалось поставить Docker на новом сервере	Could not install Docker on the new server
У клиентов в приложениях сохранены ссылки на	Clients' apps have links saved to
восстановлен (старый — .env.before-restore)	restored (old one — .env.before-restore)
дней повтори выпуск (раздел «Сертификаты»).	days repeat the issuance ("Certificates").
логи каждого контейнера не больше 3 × 50 МБ	each container's logs no more than 3 × 50 MB
не нашёл в docker-compose — поправь вручную	not found in docker-compose — fix it manually
Привязать их к 127.0.0.1 в docker-compose?	Bind them to 127.0.0.1 in docker-compose?
Сертификаты: автоустановка acme.sh и socat	Certificates: auto-install acme.sh and socat
Пробное продление на тестовом сервере Let	Test renewal on the staging server of Let
У регистратора домена поменяй A-записи на	At your domain registrar change the A records to
домен подписки совпадает с доменом панели	subscription domain equals the panel domain
образы для отката обновления сохраняются)	images for update rollback are kept)
установлен. Дальше запускай командой:  rw	installed. From now on run:  rw
Бэкап старого .env лежит рядом: .env.bak	Backup of the old .env is next to it: .env.bak
Панель на этом же сервере — разрешу порт	The panel is on this server — I will allow port
Продление не проходит — проверь порт/DNS	Renewal fails — check port/DNS
Сколько последних бэкапов базы оставить?	How many recent DB backups to keep?
на домене панели — сменится вместе с ним	on the panel domain — will change with it
Готово: теперь можно просто набрать  rw	Done: now you can just type  rw
Оставить старый домен подписки рабочим?	Keep the old subscription domain working?
Получилось подключиться на новом порту?	Were you able to connect on the new port?
Установить ноду на другой сервер по SSH	Install a node on another server via SSH
панель (+ бэкап базы перед обновлением)	panel (+ DB backup before updating)
Бэкап не удался. Всё равно продолжить?	Backup failed. Continue anyway?
Добавил? Enter — проверить, q — отмена	Added? Enter — check, q — cancel
Контейнер БД не найден, дамп пропущен.	DB container not found, dump skipped.
Панель не обновилась — ноды не трогаю.	Panel was not updated — leaving nodes alone.
Подписка сейчас отдаётся самой панелью	The subscription is currently served by the panel itself
Причина: порт занят другой программой.	Reason: the port is used by another program.
Проверить, что автопродление сработает	Check that auto-renewal will work
Ручной DNS не продлевается сам — через	Manual DNS does not auto-renew — in about
Скачать и перезапустить панель сейчас?	Pull and restart the panel now?
логи контейнеров больше 50 МБ — обрежу	container logs over 50 MB — truncate
любой DNS-провайдер, без автопродления	any DNS provider, no auto-renewal
с проверкой, без риска потерять доступ	with a check, no risk of losing access
Бэкап не удался. Продолжить без него?	Backup failed. Continue without it?
На этом сервере нода, порт управления	This server has a node, control port
Не установлен perl (apt install perl)	perl is not installed (apt install perl)
Сделать бэкап базы перед обновлением?	Back up the database before updating?
без «медленного старта» после простоя	no "slow start" after idle
всегда последняя, «2» — последняя 2.x	always the latest, "2" — latest 2.x
Нужен вход под root на новом сервере	Root login on the new server is required
Останавливаю панель и делаю бэкап...	Stopping the panel and making a backup...
на своём компьютере:  ssh-copy-id -p	on your computer:  ssh-copy-id -p
Новый раздел «О программе и версии»	New "About & version" section
Подскажу, какие DNS-записи поменять	Tell you which DNS records to change
Сейчас в compose: remnawave/backend	Currently in compose: remnawave/backend
Установка одной командой: curl -sSL	One-command install: curl -sSL
не найден — ограничь доступ к порту	not found — restrict access to port
старые бэкапы — оставлю последние N	old backups — keep the last N
На сервере нет ни одного SSH-ключа	There are no SSH keys on the server
Прочее → Сменить каталог панели.	Other → Change panel directory.
Самообновление RemnaPilot с GitHub	RemnaPilot self-update from GitHub
Старый домен в конфигах не найден.	Old domain not found in configs.
Страховочный бэкап текущей базы...	Safety backup of the current database...
боевой сертификат не трогается)...	the production certificate is not touched)...
добавишь TXT-запись у регистратора	you add a TXT record at your registrar
Бэкап не удался — перенос отменён	Backup failed — move cancelled
Порт (например 8443 или 2053/udp)	Port (e.g. 8443 or 2053/udp)
панели, с которого разрешить порт	panel IP to allow the port from
скопировать и вставить на сервере	copy and paste on the server
БД/панель доступны из интернета)	DB/panel reachable from the internet)
Готовлю новый сервер (Docker)...	Preparing the new server (Docker)...
ДОБАВЬ TXT-ЗАПИСИ У РЕГИСТРАТОРА	ADD TXT RECORDS AT YOUR REGISTRAR
Панель уже на последней версии v	The panel is already on the latest version v
Пароль Postgres дефолтный/слабый	Postgres password is default/weak
журнал ОС (journald) — до 200 МБ	OS journal (journald) — down to 200 MB
Включить вход по паролю обратно	Re-enable password login
Обновить / перевыпустить сейчас	Renew / reissue now
Очистка: лимиты логов настроены	Cleanup: log limits configured
Перенос панели на другой сервер	Move the panel to another server
Предпросмотр — изменятся строки	Preview — these lines will change
Путь к дампу (.sql или .sql.gz)	Path to the dump (.sql or .sql.gz)
не достучался до сервера — порт	could not reach the server — port
не удалось изменить пароль в БД	could not change the password in the DB
п) указать путь к файлу вручную	p) enter the file path manually
порты не нужны, нужен API-токен	no ports needed, API token required
старый и новый домены совпадают	old and new domains are the same
Не нашёл файлы сертификата для	Certificate files not found for
Не удалось установить fail2ban	Could not install fail2ban
Нода уже на последней версии v	The node is already on the latest version v
Нужен socat: apt install socat	socat is required: apt install socat
Ограничить рост логов навсегда	Limit log growth permanently
Только с IP (Enter — для всех)	Only from IP (Enter — for everyone)
Установить ноду на этот сервер	Install a node on this server
ок, если домен за Cloudflare).	OK if the domain is behind Cloudflare).
ссылки клиентов не изменились.	client links did not change.
ВНИМАНИЕ: ufw выключен — порт	WARNING: ufw is disabled — port
ВНИМАНИЕ: текущие данные базы	WARNING: the current data of database
Вход по паролю снова включён.	Password login enabled again.
Откатить последнее обновление	Roll back last update
В compose: remnawave/backend	In compose: remnawave/backend
Наружу открыты только 80/443	Only 80/443 are open to the outside
Не удалось получить версию с	Could not get the version from
Нет acme.sh или сертификата.	No acme.sh or certificate.
Остановить на время выпуска?	Stop it during issuance?
Подписка на отдельном домене	Subscription is on a separate domain
автоматически не остановить.	cannot be stopped automatically.
пароль изменён в БД и в .env	password changed in the DB and in .env
пока тоже открыт в firewall)	is still open in the firewall too)
Для подтверждения введи YES	Type YES to confirm
Запусти от root:  curl -sSL	Run as root:  curl -sSL
Команда rw уже установлена.	The rw command is already installed.
Настроить вход по SSH-ключу	Set up SSH key login
Оставлено последних бэкапов	Recent backups kept
Сеть: BBR и тюнинг включены	Network: BBR and tuning enabled
некорректный домен подписки	invalid subscription domain
порт должен быть 1024–65535	port must be 1024–65535
Готово. Подписка: https://	Done. Subscription: https://
Запустил обратно контейнер	Started container back
Останавливаю контейнеры...	Stopping containers...
Показать команду установки	Show the install command
Попробовать другой способ?	Try another method?
Предпросмотр смены доменов	Domain change preview
Сертификат: тест продления	Certificate: renewal test
Установка и обновление нод	Node install and update
и лимит journald настроены	and journald limit configured
и настроить автообновление	and set up auto-renewal
не установлен. Установить?	is not installed. Install?
панель · ноды · RemnaPilot	panel · nodes · RemnaPilot
пульт управления Remnawave	Remnawave control panel
Выключить вход по паролю?	Disable password login?
Закрепление версии панели	Pin panel version
Не удалось установить ufw	Could not install ufw
Ноды на этом сервере нет.	There is no node on this server.
Продление пройдёт успешно	Renewal will succeed
будут заменены содержимым	will be replaced with the contents of
введи пароль SSH один раз	enter the SSH password once
некорректный домен панели	invalid panel domain
нужен Linux 4.9+, а здесь	requires Linux 4.9+, but here
Выключить вход по паролю	Disable password login
Журнал ОС ужат до 200 МБ	OS journal shrunk to 200 MB
Номер ноды (Enter — все)	Node number (Enter — all)
Пересоздание контейнеров	Recreating containers
Пересоздаю контейнеры...	Recreating containers...
Скачанный файл повреждён	Downloaded file is corrupted
Устанавливаю fail2ban...	Installing fail2ban...
Установка Remnawave Node	Installing Remnawave Node
оставить домен как есть.	keep the domain as is.
хуки продления настроены	renewal hooks configured
Автопродление настроено	Auto-renewal configured
Выпускаю сертификат для	Issuing certificate for
Закрепить версию панели	Pin panel version
Запустил обратно сервис	Started service back
Настроить одной кнопкой	One-click setup
Ошибка на новом сервере	Error on the new server
Проверяю подключение...	Checking connection...
вход по паролю выключен	password login disabled
контейнер БД не запущен	DB container is not running
логи ноды старше 7 дней	node logs older than 7 days
порт · fail2ban · ключи	port · fail2ban · keys
Безопасность: проверка	Security: check
Восстановить и базу из	Restore the database too from
Добавить ноду в список	Add a node to the list
Запускаю контейнеры...	Starting containers...
Запусти от root (sudo)	Run as root (sudo)
Контейнеры не найдены.	No containers found.
Настройки и контейнеры	Settings and containers
Ошибка обновления ноды	Node update error
Пересоздать контейнеры	Recreate containers
СЕЙЧАС СЛУШАЮТ СНАРУЖИ	LISTENING EXTERNALLY NOW
Сменить каталог панели	Change panel directory
Старые ссылки https://	Old links https://
Удалить ноду из списка	Remove a node from the list
Устанавливаю Docker...	Installing Docker...
Файлы восстановлены из	Files restored from
бан за перебор паролей	ban for password brute-force
вход по паролю включён	password login enabled
База восстановлена из	Database restored from
Включить BBR и тюнинг	Enable BBR and tuning
Восстановить из дампа	Restore from dump
Входящие по умолчанию	Incoming by default
Жду запуска панели...	Waiting for the panel to start...
ОСТАЛОСЬ СДЕЛАТЬ ТЕБЕ	LEFT FOR YOU TO DO
Обновление RemnaPilot	RemnaPilot update
Обновление нод по SSH	Node update via SSH
Обновляю RemnaPilot v	Updating RemnaPilot v
Откатить смену домена	Roll back domain change
Ошибка при обновлении	Update error
Последние строки лога	Last log lines
Сеть: тюнинг выключен	Network: tuning disabled
Устанавливаю socat...	Installing socat...
Установить команду rw	Install the rw command
Установка ноды по SSH	Node install via SSH
без socat не работает	does not work without socat
панель и/или подписка	panel and/or subscription
привязаны к 127.0.0.1	bound to 127.0.0.1
Заняты оба порта: 80	Both ports are busy: 80
Наружу открыты порты	Ports open to the outside
Не скопировался дамп	Dump was not copied
Не установлен docker	docker is not installed
Новый домен подписки	New subscription domain
Ноду на этом сервере	Node on this server
О программе и версии	About & version
Обновить ноды по SSH	Update nodes via SSH
Очистка: освобождено	Cleanup: freed
Ошибка в конфиге SSH	Error in SSH config
ПОСЛЕДНЕЕ ОБНОВЛЕНИЕ	LAST UPDATE
Сгенерировать новый?	Generate a new one?
Установка ноды здесь	Local node install
выглядит некорректно	looks invalid
исходящие: разрешены	outgoing: allowed
к порту ноды вручную	to the node port manually
не удалось — разреши	failed — allow
нода на этом сервере	node on this server
ноды на этом сервере	nodes on this server
перестанут работать.	will stop working.
секреты · БД · админ	secrets · DB · admin
слабый или дефолтный	weak or default
Восстановление базы	Database restore
Всё равно заменить?	Replace anyway?
Выключить firewall?	Disable the firewall?
Готово. Старый порт	Done. Old port
Нода не запустилась	The node did not start
Нода установлена на	Node installed on
Останавливаю панель	Stopping the panel
Ошибки за всё время	Errors for all time
Панель обновлена: v	Panel updated: v
Порт 443 (TLS-ALPN)	Port 443 (TLS-ALPN)
Последние 300 строк	Last 300 lines
Сеть: откат тюнинга	Network: tuning rollback
Удалить все записи?	Delete all records?
Устанавливаю ufw...	Installing ufw...
Установить fail2ban	Install fail2ban
в firewall хостера.	in the hoster's firewall.
на этом сервере нет	not on this server
некорректная версия	invalid version
продолжат работать.	will keep working.
через Caddy/Traefik	via Caddy/Traefik
В реальном времени	Live
Включить firewall?	Enable the firewall?
Выбор (0 — отмена)	Choice (0 — cancel)
Выключить firewall	Disable firewall
Логи ноды почищены	Node logs cleaned
Локальная версия v	Local version v
Не удалось скачать	Could not download
Новый домен панели	New panel domain
Номер для удаления	Number to remove
Откат смены домена	Domain change rollback
Ошибка конфига SSH	SSH config error
Ошибка копирования	Copy error
Ошибок не найдено.	No errors found.
Панель запущена на	Panel started on
Подписка: https://	Subscription: https://
Предпросмотр смены	Change preview
Причина: лимит Let	Reason: rate limit of Let
Проверяю версии...	Checking versions...
Сертификат: выпуск	Certificate: issue
временно остановлю	will stop temporarily
домен не изменился	the domain did not change
или вернуть latest	or return to latest
некорректный домен	invalid domain
нет связи с GitHub	no connection to GitHub
оставлен как алиас	kept as an alias
остановлю на время	will stop for a while
через смену в .env	via a change in .env
Ничего не меняем.	Nothing to change.
Нода обновлена: v	Node updated: v
Обновление панели	Panel update
Образы возвращены	Images restored
Ошибки за 24 часа	Errors in 24 hours
Панель не найдена	Panel not found
Перенос панели на	Moving the panel to
Сброс суперадмина	Superadmin reset
для Docker-сетей.	for Docker networks.
занят контейнером	is used by container
некорректный порт	invalid port
по умолчанию root	default root
разрешён только с	allowed only from
старый как алиас)	old one as alias)
Вернуть как было	Revert
Готово: https://	Done: https://
ИЗМЕНЯТСЯ СТРОКИ	LINES TO CHANGE
КАК ЭТО РАБОТАЕТ	HOW IT WORKS
Неизвестный флаг	Unknown flag
Откат обновления	Update rollback
Откатить образы?	Roll back images?
Панель: https://	Panel: https://
Путь к Remnawave	Path to Remnawave
Сертификаты: Let	Certificates: Let
Сменить порт SSH	Change SSH port
Старые ссылки на	Old links to
Текущая подписка	Current subscription
выключить пароль	disable password
можно освободить	can be freed
на время выпуска	during issuance
не больше 300 МБ	no more than 300 MB
Временно открыл	Temporarily opened
Дамп не удался.	Dump failed.
Журнал действий	Action log
Начать перенос?	Start the move?
Обновить статус	Refresh status
Обновление ноды	Node update
Обновление: всё	Update: all
Очистить журнал	Clear the log
Очистить сейчас	Clean up now
Ошибки за 1 час	Errors in 1 hour
Пароль Postgres	Postgres password
Слово или regex	Word or regex
включить пароль	enable password
включён для SSH	enabled for SSH
закрыт снаружи.	closed from the outside.
занят процессом	is used by process
и верну обратно	and bring it back
кэш пакетов apt	apt package cache
не задан в .env	is not set in .env
не слушает порт	is not listening on port
некорректный IP	invalid IP
теперь на порту	now on port
только по ключу	key only
АВТООБНОВЛЕНИЕ	AUTO-RENEWAL
Восстанавливаю	Restoring
Всё в порядке.	All good.
Домен подписки	Subscription domain
Каталог панели	Panel directory
Кэш apt очищен	apt cache cleared
Новая подписка	New subscription
Новый порт SSH	New SSH port
Обновлено до v	Updated to v
Перенос панели	Panel move
Поиск по слову	Search by word
Порт 80 (HTTP)	Port 80 (HTTP)
Сертификат для	Certificate for
Сменить домены	Change domains
Ускорение сети	Network boost
ЧТО НОВОГО В v	WHAT'S NEW IN v
вернуть %s%s%s	restore %s%s%s
всё ещё занят.	is still busy.
занят сервисом	is used by service
не установился	failed to install
не установлено	not installed
нет authorized	no authorized
новее релиза v	newer than release v
порты не нужны	no ports needed
с бэкапом базы	with DB backup
у регистратора	at the registrar
файл не найден	file not found
файл повреждён	file is corrupted
Журнал очищен	Log cleared
Копирую файлы	Copying files
Не получилось	Failed
Нет доступа к	No access to
Очистка диска	Disk cleanup
Подключаюсь к	Connecting to
Сделать бэкап	Make a backup
Смена доменов	Domain change
Только ошибки	Errors only
Уже в списке.	Already in the list.
без изменений	no changes
к порту ноды.	to the node port.
не запустился	did not start
не установлен	not installed
новые сверху)	newest first)
панель + ноды	panel + nodes
Безопасность	Security
Бэкапов нет.	No backups.
Введи версию	Enter a version
Домен панели	Panel domain
Журнал пуст.	Log is empty.
Закрыть порт	Close a port
Лимиты логов	Log limits
Новый сервер	New server
Открыть порт	Open a port
Причина: Let	Reason: Let
Старый домен	Old domain
Там нет .env	No .env there
закрыть порт	close port
записи видны	records are visible
защищает SSH	protects SSH
не включился	was not enabled
открыть порт	open port
перезапускаю	restarting
сертификаты)	certificates)
Вернул порт	Restored port
Весь журнал	Full log
Логи Docker	Docker logs
НОДЫ ПО SSH	NODES VIA SSH
Новый домен	New domain
Ноды по SSH	Nodes via SSH
Освобождено	Freed
СЕРТИФИКАТЫ	CERTIFICATES
Сертификаты	Certificates
Создан ключ	Key created
Список пуст	The list is empty
ЧТО НАСТРОЮ	WHAT WILL BE SET UP
без паролей	no passwords
в firewalld	in firewalld
не выпущен.	not issued.
не найдены)	not found)
ноды по SSH	nodes via SSH
остановлена	stopped
смена порта	port change
список пуст	list is empty
Бэкап базы	Database backup
Запустить?	Launch?
Защита SSH	SSH protection
КОНТЕЙНЕРЫ	CONTAINERS
Команда rw	rw command
НОДА ЗДЕСЬ	LOCAL NODE
Нужен root	Root required
Обновления	Updates
Применить?	Apply?
Сертификат	Certificate
Список нод	Node list
ЧТО ВКЛЮЧУ	WHAT WILL BE ENABLED
актуальная	up to date
в iptables	in iptables
доступ для	access for
доступна v	available v
не найдена	not found
недоступна	unavailable
неизвестно	unknown
нет образа	no image
нода здесь	node here
установлен	installed
Всё сразу	Everything
Дамп базы	Database dump
Добавлена	Added
Журнал ОС	OS journal
Логи ноды	Node logs
НАСТРОЙКИ	SETTINGS
Остановил	Stopped
Отменено.	Cancelled.
Порт ноды	Node port
Применено	Applied
Сеть: BBR	Network: BBR
ЧТО ОЧИЩУ	WHAT WILL BE CLEANED
возвращаю	reverting
выключен)	disabled)
дефолтный	default
дн. назад	days ago
запрещены	denied
контейнер	container
настройка	setup
не найден	not found
порт ноды	node port
последняя	latest
пропускаю	skipping
уже занят	is already in use
Алгоритм	Algorithm
Бэкап БД	DB backup
ДЕЙСТВИЯ	ACTIONS
Запустил	Started
ИСТОЧНИК	SOURCE
Имя ноды	Node name
Источник	Source
Ноды SSH	SSH nodes
ОБНОВИТЬ	UPDATE
Обновляю	Updating
ПОДПИСКА	SUBSCRIPTION
ПРОВЕРКА	CHECK
Подписка	Subscription
Порт 443	Port 443
Сменить?	Change?
актуален	up to date
в списке	in the list
выключен	disabled
забанено	banned
завершён	completed
и т.п.).	etc.).
осталось	left
применён	applied
проблемы	problems
работает	running
свободен	free
только с	only from
Дампы в	Dumps in
Каталог	Directory
Начать?	Start?
Ноды...	Nodes...
Очередь	Queue
ПРАВИЛА	RULES
Порт 80	Port 80
Удалена	Removed
включён	enabled
вручную	manually
дампов)	dumps)
закрыт.	closed.
заменён	replaced
каталог	directory
открыто	opened
порт(ы)	port(s)
почищен	cleaned
секунд.	seconds.
сервера	server
БЭКАПЫ	BACKUPS
Бэкапы	Backups
ВЕРСИИ	VERSIONS
Версия	Version
Готово	Done
Диск /	Disk /
Закрыт	Closed
Образы	Images
Открыт	Opened
Откуда	From
Отмена	Cancel
ПАНЕЛЬ	PANEL
ПРОЧЕЕ	OTHER
Панель	Panel
Пароль	Password
СЕРВЕР	SERVER
СПОСОБ	METHOD
Сервер	Server
Способ	Method
Тюнинг	Tuning
закрыт	closed
занято	used
открыт	open
ошибка	error
пусто)	empty)
слабый	weak
старый	old
Бэкап	Backup
Выбор	Choice
Выход	Exit
ДОМЕН	DOMAIN
Домен	Domain
ИСТЁК	EXPIRED
Ключи	Keys
Назад	Back
Номер	Number
РЕЖИМ	MODE
Режим	Mode
ФАЙЛЫ	FILES
Файлы	Files
в ufw	in ufw
выход	exit
домен	domain
занят	busy
истёк	expired
назад	ago
Авто	Auto
БАЗА	DATABASE
ИТОГ	SUMMARY
Куда	To
Логи	Logs
НОДЫ	NODES
Нода	Node
Ноды	Nodes
ПЛАН	PLAN
Порт	Port
Файл	File
Ядро	Kernel
база	database
есть	present
нода	node
порт	port
тест	test
для	for
дн.	days
код	code
нет	no
МБ	MB
из	of
п	p
Firewall включён	Firewall enabled
Firewall выключен	Firewall disabled
Firewall: открыто	Firewall: opened
Firewall: открыт	Firewall: opened
Firewall: закрыт	Firewall: closed
Firewall: настройка	Firewall: setup
Firewall: открыть порт	Firewall: open port
Firewall: закрыть порт	Firewall: close port
SSH-порт(ы)	SSH port(s)
SSH: смена порта	SSH: port change
SSH: fail2ban	SSH: fail2ban
SSH: выключить пароль	SSH: disable password
SSH: включить пароль	SSH: enable password
SSH теперь на порту	SSH is now on port
fail2ban защищает SSH	fail2ban protects SSH
fail2ban не запустился	fail2ban did not start
fail2ban включён для SSH	fail2ban enabled for SSH
BBR нужен Linux 4.9+, а здесь	BBR requires Linux 4.9+, but here
BBR не включился (ядро без модуля tcp_bbr?)	BBR was not enabled (kernel without tcp_bbr module?)
BBR включён, тюнинг применён. Перезагрузка не нужна.	BBR enabled, tuning applied. No reboot needed.
BBR + fq — быстрее на каналах с потерями и большим пингом	BBR + fq — faster on lossy, high-latency links
TCP Fast Open, MTU probing, без «медленного старта» после простоя	TCP Fast Open, MTU probing, no "slow start" after idle
Docker почищен	Docker cleaned
Docker: логи каждого контейнера не больше 3 × 50 МБ	Docker: each container's logs no more than 3 × 50 MB
logrotate для /var/log/remnanode: каждый день, хранить 7 дней, сжимать	logrotate for /var/log/remnanode: daily, keep 7 days, compress
logrotate и лимит journald настроены	logrotate and journald limit configured
journald: не больше 300 МБ	journald: no more than 300 MB
Language / Язык	Language / Язык
Русский	Russian
Firewall	Firewall
TXT-записи видны	TXT records are visible
DNS вручную	Manual DNS
DNS Cloudflare	DNS Cloudflare
Значение:	Value:
Имя:	Name:
новее, чем на GitHub	is newer than on GitHub
Локальная версия v	Local version v
База	DB
Очистка диска и ограничение роста логов (Docker, journald, logrotate для ноды)	Disk cleanup and log growth limits (Docker, journald, logrotate for the node)
одной кнопкой: SSH, 80, 443, порты Xray, порт ноды только с IP панели	in one click: SSH, 80, 443, Xray ports, node port only from the panel IP
Защита SSH: смена порта с проверкой, fail2ban, вход только по ключу	SSH protection: port change with a check, fail2ban, key-only login
Журнал действий: что, когда и с каким результатом	Action log: what, when and with what result
Перенос панели на другой сервер одним сценарием	Moving the panel to another server in one scenario
Ускорение сети: BBR и тюнинг TCP	Network boost: BBR and TCP tuning
Английский язык интерфейса	English interface language
Firewall одной кнопкой	One-click firewall
Язык:	Language:
проверка видит блокировку IP. Блокировку по SNI/DPI она не покажет — это проверяется реальным подключением.	check detects IP blocking. It won't show SNI/DPI blocking — that needs a real connection test.
Обновление geoip/geosite на нодах (Loyalsoldier или runetfreedom), автообновление раз в неделю	geoip/geosite update on nodes (Loyalsoldier or runetfreedom), weekly auto-update
Новые теги (например geosite:ru-blocked) используй в правилах маршрутизации профиля в панели.	Use new tags (e.g. geosite:ru-blocked) in the routing rules of the profile in the panel.
МБ включён и переживёт перезагрузку (swappiness 10 — используется только при нехватке RAM)	MB enabled and survives reboots (swappiness 10 — used only when RAM runs out)
Подбор SNI для Reality: проверка TLS 1.3, H2, X25519, пинга и поиск соседей в подсети	Reality SNI picker: TLS 1.3, H2, X25519, ping check and neighbor search in the subnet
Нод нет: ни на этом сервере, ни в списке (Ноды → Установка и обновление нод → Добавить ноду в список).	No nodes: neither on this server nor in the list (Nodes → Node install and update → Add a node to the list).
Соседей с TLS 1.3 + H2 не нашлось. Попробуй проверить известные домены вручную.	No neighbors with TLS 1.3 + H2 found. Try checking known domains manually.
Список доменов меняй под себя. Остальной трафик пойдёт как раньше — напрямую.	Adjust the domain list as you like. All other traffic goes directly, as before.
на ноде: SOCKS5 через Cloudflare + готовые настройки для профиля в панели	on a node: SOCKS5 via Cloudflare + ready settings for the panel profile
недоступен ни с одного узла — похоже на блокировку IP (или порт закрыт).	is unreachable from every node — looks like an IP block (or the port is closed).
близко к серверу (в идеале — тот же дата-центр) и не за Cloudflare.	close to the server (ideally the same data center) and not behind Cloudflare.
Время: синхронизация NTP, часовой пояс, проверка расхождения часов	Time: NTP sync, time zone, clock drift check
Статус всех нод на одном экране: CPU, RAM, диск, версия, аптайм	All nodes status on one screen: CPU, RAM, disk, version, uptime
Хороший SNI: TLS 1.3, H2, X25519, без редиректа на другой домен	A good SNI: TLS 1.3, H2, X25519, no redirect to another domain
Проверка IP: доступность из РФ (check-host.net), пинг, скорость	IP check: reachability from Russia (check-host.net), ping, speed
выход в интернет через Cloudflare. Сайты, которые блокируют IP	internet access via Cloudflare. Sites that block hosting IPs
трафик туда направляют правила маршрутизации в панели.	traffic is sent there by routing rules in the panel.
Обновлять автоматически раз в неделю на этом сервере?	Auto-update weekly on this server?
Нод нет (Ноды → Установка и обновление нод → Добавить ноду в список).	No nodes (Nodes → Node install and update → Add a node to the list).
своп здесь создать нельзя, его выдаёт хостер.	swap cannot be created here, the hoster provides it.
Панель → Config Profiles → профиль ноды → в	Panel → Config Profiles → node profile → in
Сейчас у check-host.net нет узлов в РФ.	check-host.net currently has no nodes in Russia.
недоступен — проверка из РФ невозможна	unreachable — check from Russia is not possible
откроются. Ставится как SOCKS5-прокси	will open. Installed as a SOCKS5 proxy
Синхронизировать время на всех нодах	Sync time on all nodes
нет — при 1–2 ГБ RAM рекомендуется	none — recommended with 1–2 GB RAM
с — Xray/Reality может не работать	s — Xray/Reality may not work
ДОБАВЬ В ПРОФИЛЬ КОНФИГА В ПАНЕЛИ	ADD TO THE CONFIG PROFILE IN THE PANEL
блокировка в РФ · пинг · скорость	RU block · ping · speed
возможна частичная блокировка.	partial blocking is possible.
Включить синхронизацию времени	Enable time synchronization
не установился cloudflare-warp	cloudflare-warp failed to install
Синхронизация времени включена	Time synchronization enabled
нет SSH-ключа — Ноды → Установка → 7	no SSH key — Nodes → Install → 7
сертификат не прошёл проверку	certificate failed verification
Мало места на диске: свободно	Low disk space: free
Показать настройки для панели	Show settings for the panel
за Cloudflare — нежелательно	behind Cloudflare — not recommended
Не удалось узнать внешний IP	Could not get the public IP
Жду ответы узлов (10 сек)...	Waiting for node responses (10 s)...
Доступен не со всех узлов РФ	Not reachable from all RU nodes
для VPS с маленькой памятью	for VPS with little memory
Каждый понедельник в 04:17	Every Monday at 04:17
рекомендуется для серверов	recommended for servers
установлен, но не работает	installed but not working
мировой, самый популярный	global, most popular
например Asia/Novosibirsk	e.g. Asia/Novosibirsk
Обновить geoip / geosite	Update geoip / geosite
Не удалось включить swap	Could not enable swap
Создать / изменить swap	Create / resize swap
ИЗ РОССИИ → ЭТОТ СЕРВЕР	FROM RUSSIA → THIS SERVER
сайты в той же подсети	sites in the same subnet
Подбор SNI для Reality	Reality SNI picker
Найти соседей сервера	Find server neighbors
СКОРОСТЬ (Cloudflare)	SPEED (Cloudflare)
доступен из РФ по TCP	reachable from Russia via TCP
Загрузка:	Download:
Отдача:	Upload:
Мбит/с	Mbit/s
Время и часовой пояс	Time and time zone
Сменить часовой пояс	Change time zone
Создаю /swapfile на	Creating /swapfile of
Проверка IP сервера	Server IP check
Проверяю каждого...	Checking each...
нода не установлена	node not installed
нужен Debian/Ubuntu	Debian/Ubuntu required
Яндекс DNS (Москва)	Yandex DNS (Moscow)
с ru-blocked для РФ	with ru-blocked for Russia
Время: часовой пояс	Time: time zone
не синхронизировано	not synchronized
Найдено кандидатов	Candidates found
Все ноды из списка	All nodes from the list
Скачиваю 50 МБ...	Downloading 50 MB...
для ChatGPT и др.	for ChatGPT etc.
Порт для проверки	Port to check
слишком маленький	too small
контрольная сумма	checksum
Размер swap в МБ	Swap size in MB
Проверить домены	Check domains
синхронизировано	synchronized
Страна:	Country:
Хостинг:	Hosting:
Список нод пуст.	Node list is empty.
нет такого пояса	no such time zone
Статус всех нод	All nodes status
выше остальных)	above the others)
Установить WARP	Install WARP
ПИНГ С СЕРВЕРА	PING FROM THE SERVER
Проверить WARP	Check WARP
не подключился	did not connect
Отдаю 20 МБ...	Uploading 20 MB...
Ввести вручную	Enter manually
НА КАКОЙ НОДЕ	ON WHICH NODE
Это контейнер	This is a container
диск · версия	disk · version
если мало RAM	if RAM is low
через пробел	space-separated
ЧАСОВОЙ ПОЯС	TIME ZONE
Часовой пояс	Time zone
Удалить swap	Remove swap
Удалить WARP	Remove WARP
этот сервер	this server
всё отлично	all good
Расхождение	Drift
Проверка IP	IP check
редирект на	redirect to
нет TLS 1.3	no TLS 1.3
Время: ноды	Time: nodes
не скачался	was not downloaded
Этот сервер	This server
Финляндия	Finland
Из РФ порт	From Russia port
Время: NTP	Time: NTP
минута)...	minute)...
нет X25519	no X25519
Опрашиваю	Polling
замечания	notes
установка	installation
Сканирую	Scanning
ПРОВЕРКИ	CHECKS
нет ноды	no node
хостеров	hosters
создание	creation
удаление	removal
удалён.	removed.
на ноде	on a node
потери	loss
адреса	addresses
нет H2	no H2
удалён	removed
не РФ	not RU
далеко	far
здесь	here
Домены	Domains
Время	Time
узел	node
пинг	ping
КУДА	WHERE
Пояс	Zone
ГДЕ	WHERE
мс	ms
WARP на ноде	WARP on node
Swap удалён.	Swap removed.
Swap: создание	Swap: creation
Swap: удаление	Swap: removal
WARP: установка	WARP: installation
WARP: удаление	WARP: removal
Cloudflare для ChatGPT и др.	Cloudflare for ChatGPT etc.
Английский режим: «Статус всех нод» больше не зависает навсегда	English mode: "All nodes status" no longer hangs forever
Смена языка и самообновление больше не теряют цвета и не переводят вывод дважды	Language switch and self-update no longer lose colors or translate output twice
Флаги без значения (--dir, --old…) больше не вешают скрипт	Flags without a value (--dir, --old…) no longer hang the script
Статус нод: данные с ноды не выполняются как код (безопасность)	Node status: data from a node is no longer executed as code (security)
Firewall: пустой IP панели больше не закрывает порт ноды для всех	Firewall: an empty panel IP no longer closes the node port for everyone
SSH: при отмене смены порта новый порт закрывается в firewall	SSH: cancelling a port change closes the new port in the firewall
Перенос: живые файлы БД не копируются, старая панель не оживает после перезагрузки	Move: live DB files are not copied, the old panel won't come back after a reboot
Swap на xfs/btrfs, geo при compose.yaml, WARP без обрыва установки, cron geo без команды rw	Swap on xfs/btrfs, geo with compose.yaml, WARP install no longer aborts, geo cron without the rw command
Очистка: верный размер логов Docker, daemon.json не перезаписывается	Cleanup: correct Docker log size, daemon.json is not overwritten
Английский: «О программе» переводится полностью, исправлен символ & в переводах	English: "About" is fully translated, & in translations fixed
Удаление старых доменов и алиасов: из конфигов, сертификатов и автопродления	Removing old domains and aliases: from configs, certificates and auto-renewal
Исправлено: старый заказ acme.sh после смены домена мог при продлении затереть новый сертификат	Fixed: after a domain change the old acme.sh order could overwrite the new certificate on renewal
Удалить старые домены	Remove old domains
алиасы и ненужные	aliases and unused
Удаление доменов	Domain removal
Удалены домены	Removed domains
СТАРЫЕ ДОМЕНЫ И АЛИАСЫ	OLD DOMAINS AND ALIASES
БУДЕТ УДАЛЕНО	WILL BE REMOVED
Что удалить (номера через пробел)	What to remove (space-separated numbers)
Все сразу	All at once
Лишних доменов нет — в конфигах только домены панели и подписки.	No extra domains — configs contain only the panel and subscription domains.
Ссылки подписки и адреса на этих доменах перестанут открываться.	Subscription links and addresses on these domains will stop opening.
Удалить?	Delete?
удалён из конфигов	removed from configs
не найден в конфигах	not found in configs
больше не используется	is no longer used
Готово. Удалено доменов	Done. Domains removed
A-записи этих доменов у регистратора теперь можно удалить (или не продлевать домен).	The A records of these domains can now be deleted at the registrar (or let the domain expire).
Старое автопродление для	Old auto-renewal for
отключено	disabled
не удаляется	not removable
ничего не выбрано	nothing selected
Без привязки к ссылке: запуск из файла, обновление RemnaPilot из загруженного файла	No link dependency: run from a file, update RemnaPilot from an uploaded file
Сохрани скрипт в файл и запусти его:  sudo bash remnapilot.sh	Save the script to a file and run it:  sudo bash remnapilot.sh
Сохрани скрипт в файл и запусти его оттуда — тогда команда rw установится.	Save the script to a file and run it from there — then the rw command will be installed.
Загрузи новую версию на сервер (scp или SFTP) и укажи путь к файлу.	Upload the new version to the server (scp or SFTP) and enter the file path.
Путь к новому remnapilot.sh	Path to the new remnapilot.sh
Это не RemnaPilot или файл повреждён	This is not RemnaPilot or the file is corrupted
Это та же версия	This is the same version
В файле версия v	The file has version v
она старее текущей v	it is older than the current v
перезапускаю	restarting
RemnaPilot обновлён до v	RemnaPilot updated to v
из загруженного файла	from an uploaded file
Укажи файл:	Specify the file:
Обновление RemnaPilot с GitHub: репозиторий указывается в меню, в файл не вшит	RemnaPilot update from GitHub: the repository is set in the menu, not hardcoded
Подсказка в главном меню, когда вышла новая версия RemnaPilot	Main menu hint when a new RemnaPilot version is out
Укажи репозиторий на GitHub, где лежит remnapilot.sh:	Enter the GitHub repository with remnapilot.sh:
owner/repo — например  user/remnapilot	owner/repo — e.g.  user/remnapilot
берётся файл из последнего релиза, иначе из ветки main	the file from the latest release, otherwise from the main branch
или прямая ссылка https://… на файл	or a direct https://… link to the file
Репозиторий	Repository
непохоже на owner/repo или ссылку	does not look like owner/repo or a link
Найден RemnaPilot v	Found RemnaPilot v
Файл remnapilot.sh по этому адресу не найден (репозиторий закрыт или файла нет). Источник сохранён.	remnapilot.sh not found at this address (private repo or no file). Source saved.
Источник обновлений	Update source
Источник обновлений не задан.	Update source is not set.
источник обновлений не задан	update source not set
Скачиваю с GitHub...	Downloading from GitHub...
Не удалось скачать remnapilot.sh	Could not download remnapilot.sh
У тебя последняя версия	You have the latest version
Источник:	Source:
на GitHub	on GitHub
Обновить с GitHub	Update from GitHub
источник не задан	source not set
Обновить из файла	Update from a file
загруженного на сервер	uploaded to the server
Указать репозиторий GitHub	Set the GitHub repository
GitHub или файл	GitHub or file
Доступен RemnaPilot v	RemnaPilot available v
пункт 6 → 5	item 6 → 5
Обновление RemnaPilot (GitHub)	RemnaPilot update (GitHub)
Обновление RemnaPilot (файл)	RemnaPilot update (file)
Проверяю...	Checking...
Официальный репозиторий github.com/Dubstep2004/RemnaPilot — установка одной командой и обновления из коробки	Official repository github.com/Dubstep2004/RemnaPilot — one-command install and updates out of the box
Запусти от root (sudo -i)	Run as root (sudo -i)
Не удалось скачать RemnaPilot. Сохрани скрипт в файл и запусти:	Could not download RemnaPilot. Save the script to a file and run:
Не удалось скачать RemnaPilot — сохрани скрипт в файл и запусти его оттуда.	Could not download RemnaPilot — save the script to a file and run it from there.
РФ · пинг · скорость	RU · ping · speed
Сворачиваемое меню: на главном экране только разделы, пункты — внутри. Полный список — в «Прочее → Вид меню»	Collapsible menu: only sections on the main screen, items inside. Full list — in "Other → Menu view"
Автотесты в GitHub Actions: релиз не выходит, если тесты упали	Automated tests in GitHub Actions: no release if tests fail
Домены	Domains
Проверки	Checks
Прочее	Other
РАЗДЕЛЫ	SECTIONS
ДОМЕНЫ	DOMAINS
смена · удаление · откат	change · remove · rollback
обновления · сертификаты · логи	updates · certificates · logs
бэкап · восстановление	backup · restore
статус · geo · WARP	status · geo · WARP
firewall · SSH · BBR · swap	firewall · SSH · BBR · swap
IP · SNI для Reality	IP · SNI for Reality
журнал · язык · о программе	log · language · about
Вид меню	Menu view
полный список	full list
разделы	sections
Панель → Обновления → RemnaPilot	Panel → Updates → RemnaPilot
Панель → Обновления	Panel → Updates
Домены → Сменить домены	Domains → Change domains
Панель → Сертификаты	Panel → Certificates
Панель → Пересоздать контейнеры	Panel → Recreate containers
Ноды → Установка и обновление нод → Добавить ноду в список	Nodes → Node install and update → Add a node to the list
Ноды → Установка	Nodes → Install
Прочее → Сменить каталог панели.	Other → Change panel directory.
База → Восстановить из дампа	Database → Restore from dump
перевыпусти:	reissue:
через	via
Панель будет обновляться без тебя. Перед каждым обновлением — бэкап базы, при сбое — уведомление и откат вручную.	The panel will update without you. A DB backup before each update; on failure — a notification and a manual rollback.
Не удалось скачать RemnaPilot. Сохрани скрипт в файл и запусти:	Could not download RemnaPilot. Save the script to a file and run:
Меню снова полным списком, как раньше; разделы — по желанию в «Оформлении»	The menu is a full list again, as before; sections are optional in "Appearance"
Сюда приходят: автобэкапы базы, результаты автообновления, ошибки.	You get here: DB auto-backups, auto-update results, errors.
Панель: ошибка обновления — откати: Панель → Обновления → 6.	Panel: update error — roll back: Panel → Updates → 6.
В .env есть секреты — чат с ботом должен быть только твоим.	.env contains secrets — the chat with the bot must be yours only.
Напиши своему боту любое сообщение (например /start).	Send your bot any message (e.g. /start).
не принял токен (или нет связи с api.telegram.org)	did not accept the token (or no connection to api.telegram.org)
Не нашёл сообщений боту. Напиши ему и нажми Enter	No messages to the bot found. Send it one and press Enter
Сообщение не отправилось — проверь токен и chat	The message was not sent — check the token and chat
В архиве: дамп базы, .env панели и список нод.	The archive has: the DB dump, the panel .env and the node list.
Готово — проверь сообщение в Telegram	Done — check the message in Telegram
бэкап · автобэкап · восстановление	backup · auto-backup · restore
файл больше 49 МБ — не отправлен	file over 49 MB — not sent
Сколько последних бэкапов хранить	How many recent backups to keep
панель и ноду — с бэкапом базы	panel and node — with a DB backup
подсказка в меню и в Telegram	hint in the menu and in Telegram
оформление · Telegram · язык	appearance · Telegram · language
Автобэкап: панель не найдена	Auto-backup: panel not found
Отправить тестовое сообщение	Send a test message
всё сам (ночью, с бэкапом)	everything (at night, with a backup)
Автобэкап базы не удался	DB auto-backup failed
автобэкап базы не удался	DB auto-backup failed
в Telegram не отправился	not sent to Telegram
Обновлять RemnaPilot сам	Update RemnaPilot automatically
Нода: ошибка обновления.	Node: update error.
тема · номера · логотип	theme · numbers · logo
раз в неделю (вс 03:30)	weekly (Sun 03:30)
Уведомления в Telegram	Telegram notifications
непохоже на токен бота	does not look like a bot token
подключён к этому чату	is connected to this chat
Сначала подключи бота.	Connect the bot first.
отправка архива в чат	send the archive to the chat
Сбросить по умолчанию	Reset to defaults
отправлен в Telegram	sent to Telegram
Сделать бэкап сейчас	Back up now
архив приходит в чат	archive is sent to the chat
каждый день в 03:30	daily at 03:30
Подсказки у пунктов	Item hints
Обновлять всё сам	Update everything automatically
Автобэкап вручную	Manual auto-backup
Доступна панель v	Panel available v
Доступна нода v	Node available v
как по расписанию	as scheduled
В Telegram открой	In Telegram open
только проверять	check only
Только проверять	Check only
Проверить сейчас	Check now
Ищу твой чат...	Looking for your chat...
Каждые 12 часов	Every 12 hours
отчёты приходят	reports are sent
каждые 12 часов	every 12 hours
Подключить бота	Connect the bot
бэкап Remnawave	Remnawave backup
Тест RemnaPilot	RemnaPilot test
Сколько хранить	How many to keep
Номера пунктов	Item numbers
Делаю бэкап...	Backing up...
Статус сервера	Server status
Не отправилось	Not sent
Автообновление	Auto-update
получи токен.	get the token.
обновлён до v	updated to v
каждую ночь в	every night at
не подключено	not connected
панель · ноды	panel · nodes
Всё актуально	Everything is up to date
всё актуально	everything is up to date
Без логотипа	No logo
Раз в неделю	Weekly
не подключён	not connected
подключение	connection
Каждый день	Daily
одна строка	one line
Одна строка	One line
Оформление	Appearance
Отправлено	Sent
Токен бота	Bot token
Расписание	Schedule
подключено	connected
панели нет	no panel
РАСПИСАНИЕ	SCHEDULE
Отключить	Disconnect
Автобэкап	Auto-backup
последние	last
отключён.	disconnected.
Выключить	Turn off
Последний	Last
Выключено	Off
Маленький	Small
подключён	connected
выключено	off
выключен	off
Включить?	Enable?
показаны	shown
маленький	small
большой	big
без логотипа	no logo
рамка	box
скрыт	hidden
скрыты	hidden
ЛОГОТИП	LOGO
Логотип	Logo
Большой	Big
Хранить	Keep
Скрыть	Hide
СТАТУС	STATUS
НОМЕРА	NUMBERS
ПРИМЕР	PREVIEW
НАСТРОЙКИ	SETTINGS
Рамка	Box
Океан	Ocean
Когда	When
Закат	Sunset
Моно	Mono
Тема	Theme
ТЕМА	THEME
Неон	Neon
Лёд	Ice
Лес	Forest
Бот	Bot
Режим	Mode
Флаги без значения (--dir, --old…) больше не вешают скрипт	Flags without a value (--dir, --old…) no longer hang the script
RemnaPilot установлен в /usr/local/bin/rw — дальше запускай командой: rw	RemnaPilot installed to /usr/local/bin/rw — from now on run: rw
Оформление: 6 тем, стиль номеров (1, 1), [1], 1., ①), большой/маленький логотип, скрытие подсказок, статус рамкой или строкой	Appearance: 6 themes, number style (1, 1), [1], 1., ①), big/small logo, hide hints, status as a box or a line
Автопроверка обновлений каждую ночь: подсказка в меню, режимы «только проверять», «RemnaPilot сам», «всё сам с бэкапом»	Nightly update check: menu hint, modes "check only", "RemnaPilot itself", "everything with a backup"
Автобэкап по расписанию: архив с базой, .env и списком нод, хранение N копий, отправка в Telegram	Scheduled backup: archive with the database, .env and node list, keeps N copies, sends to Telegram
Уведомления в Telegram: бэкапы, результаты автообновления, ошибки	Telegram notifications: backups, auto-update results, errors
Убран пункт «Указать репозиторий» — обновления всегда из официального репозитория	Removed "Set repository" — updates always come from the official repository
Исправлено: запуск через bash <(curl …) — теперь ставится в /usr/local/bin/rw, работают перевод и cron	Fixed: running via bash <(curl …) now installs to /usr/local/bin/rw, translation and cron work
Исправлено: тесты отказываются запускаться на сервере с живой панелью	Fixed: tests refuse to run on a server with a live panel
Очистка удаляет старые копии .env.bak-*	Cleanup removes old .env.bak-* copies
Меню снова полным списком, как раньше; разделы — по желанию в «Оформлении»	The menu is a full list again, as before; sections are optional in "Appearance"
Исправлено: задачи cron не видели ufw/sshd/iptables (урезанный PATH)	Fixed: cron jobs could not see ufw/sshd/iptables (limited PATH)
Исправлено: если cron не установлен, расписания молча не работали — теперь ставится сам	Fixed: without cron schedules silently did nothing — it is now installed automatically
Исправлено: самообновление перезаписывало работающий файл на месте — теперь через замену файла	Fixed: self-update overwrote the running file in place — now it replaces the file
Журнал cron-задач ограничен 5 МБ	Cron job log is capped at 5 MB
Скрытие подсказок больше не прячет текущие значения в настройках	Hiding hints no longer hides current values in settings
cron не установлен — расписание работать не будет	cron is not installed — schedules will not work
Исправлено: панель, подписка и нода показывались «не установлено», когда в образе нет метки версии — теперь версия берётся из тега, package.json или окружения	Fixed: panel, subscription and node showed "not installed" when the image had no version label — the version now comes from the tag, package.json or environment
Исправлено: из-за этого автообновление не видело новую версию панели	Fixed: because of this auto-update never saw a new panel version
Если версию определить нельзя — пишется «установлено, версия не определяется», а не «не установлено»	If the version cannot be detected it shows "installed, version unknown" instead of "not installed"
установлено, версия не определяется	installed, version unknown
последняя v	latest v
Лицензия: «Все права защищены» — пользоваться можно, распространять и продавать копии — только с разрешения автора	License: "All rights reserved" — free to use, distributing and selling copies only with the author's permission
Защита обновлений: каждый релиз с контрольной суммой SHA-256; подменённый файл не установится ни вручную, ни автоматически	Update protection: every release has a SHA-256 checksum; a tampered file is never installed, manually or automatically
Проверка подлинности: «О программе» и rw --verify показывают, совпадает ли файл с официальным релизом	Authenticity check: "About" and rw --verify show whether the file matches the official release
Удаление RemnaPilot: Прочее → Удалить RemnaPilot или rw --uninstall; панель, ноды и бэкапы остаются	Uninstall RemnaPilot: Other → Remove RemnaPilot or rw --uninstall; panel, nodes and backups stay
Меню: избранное наверху, скрытие ненужных пунктов, быстрые клавиши (d, u, c…) и поиск по слову, компактный режим	Menu: favorites on top, hide unused items, quick keys (d, u, c…) and word search, compact mode
Быстро: d домены · u обновления · c сертификаты · l логи · b бэкап · n ноды · o оформление — или слово для поиска	Quick: d domains · u updates · c certificates · l logs · b backup · n nodes · o appearance — or a word to search
Ничего не найдено:	Nothing found:
НАЙДЕНО	FOUND
ИЗБРАННОЕ	FAVORITES
Отмеченные пункты будут наверху главного меню под номерами 1, 2, 3…	Marked items will be on top of the main menu as 1, 2, 3…
Отмеченные пункты пропадут из меню. Найти их можно поиском.	Marked items disappear from the menu. You can still find them by search.
Номера через пробел — отметить или снять. Enter — готово.	Space-separated numbers — mark or unmark. Enter — done.
«Оформление» скрыть нельзя — иначе не вернуть скрытое.	"Appearance" cannot be hidden — otherwise you could not bring hidden items back.
В избранном не больше 9 пунктов.	No more than 9 favorites.
Избранное	Favorites
Скрытые пункты	Hidden items
Компактный режим	Compact mode
Подсказка о быстрых клавишах	Quick keys hint
пунктов:	items:
скрыто:	hidden:
пусто	empty
включён	on
выключен	off
показана	shown
скрыта	hidden
Удалить RemnaPilot	Remove RemnaPilot
панель и ноды не трогаются	panel and nodes are not touched
Удаление RemnaPilot	Removing RemnaPilot
БУДЕТ УДАЛЕНО	WILL BE REMOVED
ОСТАНЕТСЯ	WILL STAY
команда rw (/usr/local/bin/rw)	the rw command (/usr/local/bin/rw)
файл скрипта	script file
настройки RemnaPilot (/etc/rw): оформление, язык, список нод, Telegram	RemnaPilot settings (/etc/rw): appearance, language, node list, Telegram
задачи по расписанию: автообновление, автобэкап, geo	scheduled jobs: auto-update, auto-backup, geo
журнал действий	action log
панель Remnawave, ноды, база — работают как прежде	Remnawave panel, nodes, database — keep working as before
сертификаты и их автопродление	certificates and their auto-renewal
бэкапы базы в	database backups in
настройки сервера: firewall, SSH, BBR, swap	server settings: firewall, SSH, BBR, swap
Сохранить настройки и список нод в	Save settings and the node list to
, чтобы вернуть после переустановки?	, to restore after reinstalling?
Сохранено:	Saved:
Удалить и файл	Delete the file too:
RemnaPilot удалён. Спасибо, что пользовался!	RemnaPilot removed. Thanks for using it!
Вернуть:	Reinstall:
Настройки после переустановки:	Settings after reinstalling:
Подлинность	Authenticity
официальный релиз	official release
файл изменён — не совпадает с релизом v	file modified — does not match release v
не проверить (нет связи или релиз без суммы)	cannot check (no connection or release without checksum)
© 2026 Dubstep2004 · Все права защищены	© 2026 Dubstep2004 · All rights reserved
Контрольная сумма не совпала с релизом — файл подменён или повреждён. Обновление отменено.	Checksum does not match the release — the file is tampered or corrupted. Update cancelled.
Контрольная сумма не совпала с релизом — файл подменён или повреждён. Установка отменена.	Checksum does not match the release — the file is tampered or corrupted. Installation cancelled.
Подлинность подтверждена: контрольная сумма совпадает с релизом v	Authenticity confirmed: checksum matches release v
У релиза нет контрольной суммы — подлинность не проверить.	The release has no checksum — authenticity cannot be verified.
Всё равно установить?	Install anyway?
Обновление RemnaPilot отменено: контрольная сумма не совпала	RemnaPilot update cancelled: checksum mismatch
RemnaPilot — контрольная сумма обновления не совпала, обновление отменено	RemnaPilot — update checksum mismatch, update cancelled
RemnaPilot: контрольная сумма не совпала — обновление отменено.	RemnaPilot: checksum mismatch — update cancelled.
без контрольной суммы — обнови вручную.	no checksum — update manually.
Подлинный RemnaPilot v	Genuine RemnaPilot v
— файл совпадает с официальным релизом	— the file matches the official release
Файл изменён — не совпадает с официальным релизом v	File modified — does not match the official release v
Не удалось проверить: нет связи с GitHub или у релиза нет контрольной суммы	Could not verify: no connection to GitHub or the release has no checksum
Экран «Что нового» после обновления — изменения новой версии по категориям, с цветными значками; вся история — rw --changelog	"What's new" screen after an update — the new version's changes by category with colored icons; full history — rw --changelog
История изменений разложена по категориям: новое, улучшено, исправлено, безопасность, изменено — в скрипте, README, CHANGELOG и релизах	The changelog is split into categories: new, improved, fixed, security, changed — in the script, README, CHANGELOG and releases
Красивое описание каждого релиза на GitHub: значки, установка, обновление, проверка подлинности, English	Polished notes for every GitHub release: icons, install, update, authenticity check, English
«О программе» показывает изменения последних версий, а не всю историю	"About" shows the latest versions' changes instead of the whole history
Панель, подписка и нода показывались «не установлено», когда в образе нет метки версии — теперь версия берётся из тега, package.json или окружения	Panel, subscription and node showed "not installed" when the image had no version label — the version now comes from the tag, package.json or environment
Из-за этого автообновление не видело новую версию панели	Because of this auto-update never saw a new panel version
Задачи cron не видели ufw/sshd/iptables (урезанный PATH)	Cron jobs could not see ufw/sshd/iptables (limited PATH)
Если cron не установлен, расписания молча не работали — теперь ставится сам	Without cron schedules silently did nothing — it is now installed automatically
Самообновление перезаписывало работающий файл на месте — теперь через замену файла	Self-update overwrote the running file in place — now it replaces the file
Запуск через bash <(curl …) — теперь ставится в /usr/local/bin/rw, работают перевод и cron	Running via bash <(curl …) now installs to /usr/local/bin/rw, translation and cron work
Тесты отказываются запускаться на сервере с живой панелью	Tests refuse to run on a server with a live panel
Старый заказ acme.sh после смены домена мог при продлении затереть новый сертификат	After a domain change the old acme.sh order could overwrite the new certificate on renewal
Вылет на необъявленных переменных (set -u)	Crash on undeclared variables (set -u)
Новое	New
Улучшено	Improved
Исправлено	Fixed
Безопасность	Security
Изменено	Changed
Что нового в	What's new in
Вся история изменений:	Full changelog:
Что нового	What's new
Ты обновился до	You've updated to
Последние изменения	Latest changes
WARP на ноде: SOCKS5 через Cloudflare + готовые настройки для профиля в панели	WARP on a node: SOCKS5 via Cloudflare + ready settings for the panel profile
Swap для VPS с маленькой памятью	Swap for low-memory VPS
Firewall одной кнопкой: SSH, 80, 443, порты Xray, порт ноды только с IP панели	One-click firewall: SSH, 80, 443, Xray ports, node port only from the panel IP
Сертификаты: понятная причина ошибки — порт закрыт у хостера, прокси Cloudflare, DNS, лимит Let's Encrypt	Certificates: clear error reasons — port closed at the hoster, Cloudflare proxy, DNS, Let's Encrypt rate limit
Установка одной командой: curl -sSL …/remnapilot.sh | bash	One-command install: curl -sSL …/remnapilot.sh | bash
«Обновить всё» одной кнопкой: бэкап базы → панель → ноды	"Update all" in one click: DB backup → panel → nodes
Сертификаты: Let's Encrypt по умолчанию (ZeroSSL просил e-mail и не работал с .ru/.рф)	Certificates: Let's Encrypt by default (ZeroSSL required an e-mail and did not work with .ru/.рф)
Traefik: алиас старого домена подписки с правильными скобками	Traefik: old subscription domain alias with correct brackets
Просмотр длинных списков (логи, журнал) больше не падает без терминала — например, при запуске по SSH без tty	Long lists (logs, journal) no longer fail without a terminal — e.g. over SSH without a tty
История изменений RemnaPilot	RemnaPilot changelog
Убраны избранное, скрытые пункты и быстрые клавиши — меню снова простым списком; поиск по слову и компактный режим остались	Removed favorites, hidden items and quick keys — the menu is a plain list again; word search and compact mode remain
Бэкапы в Telegram шифруются паролем (AES-256); пока пароль не задан, архив с секретами в Telegram не уходит. Расшифровать — rw --decrypt	Telegram backups are encrypted with a password (AES-256); until a password is set, the archive with secrets is not sent. Decrypt — rw --decrypt
Токен Telegram-бота больше не виден в списке процессов (ps)	The Telegram bot token is no longer visible in the process list (ps)
Защита от одновременного запуска: автобэкап, автообновление и действия в меню больше не меняют сервер одновременно — второе ждёт первое	Concurrency lock: auto-backup, auto-update and menu actions no longer change the server at the same time — the second waits for the first
Понятная ошибка, если нет Docker Compose v2 (вместо «unknown command»)	A clear error when Docker Compose v2 is missing (instead of "unknown command")
Проверка подлинности не пугает зря: у старых релизов сверяется сам файл, сообщение спокойнее	The authenticity check no longer raises false alarms: for old releases the file itself is compared, calmer message
Поиск по меню находит «Сертификаты» по «серт» и на серверах без UTF-8-локали	Menu search is case-insensitive for Russian words even on servers without a UTF-8 locale
Меню открывается вдвое быстрее: один вызов Docker на экран вместо семи	The menu opens twice as fast: one Docker call per screen instead of seven
Исходники разбиты на модули в src/, remnapilot.sh собирается из них; CI не даст выпустить изменённый скрипт без новой версии	Sources split into modules in src/, remnapilot.sh is built from them; CI won't release a changed script without a new version
Сейчас выполняется:	Now running:
другая копия RemnaPilot	another RemnaPilot instance
Жду, пока закончится…	Waiting for it to finish…
Не дождался — попробуй позже	Gave up waiting — try again later
Нужен Docker Compose v2 — команда «docker compose».	Docker Compose v2 is required — the "docker compose" command.
Сейчас стоит старый docker-compose v1, RemnaPilot с ним не работает.	The old docker-compose v1 is installed; RemnaPilot does not work with it.
Установить:	Install:
(или:	(or:
не совпадает с релизом v	does not match release v
— изменён или не из релиза	— modified or not from a release
Файл не совпадает с официальным релизом v	The file does not match official release v
: он изменён или скачан не из релиза.	: it was modified or not downloaded from a release.
Поставить официальный: Панель → Обновления → RemnaPilot → 1	Install the official one: Panel → Updates → RemnaPilot → 1
Архив для Telegram будет зашифрован паролем (AES-256). Без пароля его не открыть —	The Telegram archive will be encrypted with a password (AES-256). It cannot be opened without it —
даже если чат или аккаунт Telegram взломают.	even if the chat or Telegram account is hacked.
Сохрани пароль в менеджере паролей: если сервер сгорит, без пароля бэкап бесполезен.	Keep the password in a password manager: if the server dies, the backup is useless without it.
Придумать пароль самому	Set my own password
Сгенерировать надёжный	Generate a strong one
Не шифровать	Do not encrypt
архив уйдёт в Telegram как есть	the archive goes to Telegram as is
Пароль (от 10 символов):	Password (10+ characters):
Ещё раз:	Again:
пароли не совпали	passwords do not match
пароль короче 10 символов	password is shorter than 10 characters
Шифрование включено	Encryption enabled
Шифрование включено. Пароль (запиши его сейчас):	Encryption enabled. Password (write it down now):
Шифрование выключено — в архиве секреты панели.	Encryption disabled — the archive contains panel secrets.
Расшифровать архив:	Decrypt the archive:
Шифрование бэкапов:	Backup encryption:
Шифрование бэкапов	Backup encryption
включено	enabled
выключено	disabled
не настроено	not set up
Шифрование	Encryption
В Telegram архив не уходит, пока не задан пароль шифрования — пункт 8.	The archive is not sent to Telegram until an encryption password is set — item 8.
Шифрование для Telegram	Encryption for Telegram
Расшифровано:	Decrypted:
Распаковать:	Unpack:
Пароль бэкапа:	Backup password:
Неверный пароль или файл повреждён	Wrong password or corrupted file
— зашифрован	— encrypted
бэкап сделан	backup done
но в Telegram не отправлен — задай пароль шифрования: rw → База → Автобэкап → Шифрование	but not sent to Telegram — set an encryption password: rw → Database → Auto-backup → Encryption
, 🔒 отправлен в Telegram	, 🔒 sent to Telegram
, не удалось зашифровать	, encryption failed
, в Telegram не отправлен — задай пароль шифрования	, not sent to Telegram — set an encryption password
Укажи файл: rw --decrypt архив.tar.gz.enc	Specify the file: rw --decrypt archive.tar.gz.enc
Самопроверка сервера rw --selftest: Docker, Compose, cron, сеть, порты, DNS, часы, acme.sh — только проверяет, ничего не меняет	Server self-test rw --selftest: Docker, Compose, cron, network, ports, DNS, clock, acme.sh — read-only
Самопроверка	Self-test
Только проверяет — ничего не меняет.	Read-only — changes nothing.
СИСТЕМА	SYSTEM
СЕТЬ	NETWORK
ВРЕМЯ И СЕРТИФИКАТЫ	TIME AND CERTIFICATES
— нужен 4.4+	— 4.4+ required
нет python3 — лимиты логов Docker настроятся упрощённо	no python3 — Docker log limits will be set up in a simplified way
cron работает	cron is running
cron не запущен — расписания включат его сами	cron is not running — schedules will start it
свободно на диске:	free disk space:
мало места на диске:	low disk space:
docker не установлен	docker is not installed
нет Docker Compose v2	no Docker Compose v2
панель:	panel:
панели нет в	no panel in
(для сервера-ноды это нормально)	(normal for a node server)
нода:	node:
доступен	reachable
нет связи с	no connection to
порт	port
занят:	busy:
свободен (сертификат через него выпустится без остановки сервисов)	free (a certificate can be issued without stopping services)
не резолвится	does not resolve
(этот сервер)	(this server)
а сервер	but the server is
(норм, если за Cloudflare)	(OK if behind Cloudflare)
часы точные	clock is accurate
часы спешат/отстают на	clock is off by
с — Reality может не работать	s — Reality may not work
acme.sh установлен	acme.sh installed
acme.sh не установлен — поставится при первом выпуске	acme.sh not installed — will be installed on first issuance
нет socat — поставится при выпуске через порт 80/443	no socat — will be installed when issuing via port 80/443
ок	ok
предупреждений	warnings
ошибок	errors
Исправь ошибки — иначе часть функций не сработает. Вывод можно прислать автору в Issue.	Fix the errors — otherwise some features won't work. You can send this output to the author in an Issue.
Проверить, всё ли готово на сервере: rw --selftest	Check that the server is ready: rw --selftest
Живой статус: рамка статуса сама обновляется, пока меню открыто — упала панель или вышло обновление, и это видно сразу. Интервал и выключение — Прочее → Оформление → Живой статус	Live status: the status box refreshes by itself while the menu is open — a stopped panel or a new update shows up right away. Interval and off switch — Other → Appearance → Live status
Рамка статуса сама обновляется, пока меню открыто	The status box refreshes by itself while the menu is open
ЖИВОЙ СТАТУС	LIVE STATUS
Живой статус	Live status
Каждые 30 с	Every 30 s
Каждые 10 с	Every 10 s
Каждые 3 с	Every 3 s
Каждые 5 с	Every 5 s
каждые 30 с	every 30 s
каждые 10 с	every 10 s
каждые 3 с	every 3 s
каждые 5 с	every 5 s
не выполнен: 30 минут было занято	not run: busy for 30 minutes
не выполнен — 30 минут было занято:	not run — busy for 30 minutes:
другое действие RemnaPilot	another RemnaPilot action
Автобэкап: не удалось собрать архив (нет места на диске?)	Auto-backup: could not build the archive (disk full?)
автобэкап не удался — не собрался архив (проверь место на диске)	auto-backup failed — the archive was not built (check disk space)
⚠ пароль шифрования бэкапов (/etc/rw/backup.pass) — без него архивы из Telegram не открыть; проверь, что он у тебя записан	⚠ backup encryption password (/etc/rw/backup.pass) — Telegram archives can't be opened without it; make sure you have it written down
После первого действия в меню пропадали сообщения об ошибках и часть подсказок (например «Пароль:» при настройке шифрования) — вывод ошибок больше не отключается	After the first menu action, error messages and some prompts (e.g. "Password:" in encryption setup) disappeared — error output is no longer switched off
После обновления RemnaPilot из меню блокировка оставалась занятой, и автобэкап с автообновлением ждали впустую — теперь освобождается	After updating RemnaPilot from the menu the lock stayed held, so auto-backup and auto-update waited in vain — it is released now
Автобэкап: если архив не собрался (нет места на диске), это ошибка с уведомлением, а не «успех»	Auto-backup: if the archive could not be built (disk full), it is an error with a notification, not a "success"
Задача по расписанию, не дождавшаяся очереди за 30 минут, пишет об этом в журнал и в Telegram, а не пропускается молча	A scheduled task that waited 30 minutes for its turn now reports it to the log and Telegram instead of being skipped silently
Удаление RemnaPilot предупреждает о пароле шифрования бэкапов и убирает за собой файлы блокировки	Removing RemnaPilot warns about the backup encryption password and cleans up its lock files
мин	min
сек	s
Готово за	Done in
Обновление панели за	Panel update in
Обновление ноды за	Node update in
Всё обновлено за	Everything updated in
Перенос за	Migration in
за	in
сейчас v	now v
Автопродление настроено (acme.sh cron, способ:	Auto-renewal is set up (acme.sh cron, method:
socat не установился — без него выпуск через порт не работает	socat did not install — issuing via a port does not work without it
или выбери DNS Cloudflare — socat для него не нужен	or choose Cloudflare DNS — it does not need socat
Сертификат не выпущен	Certificate not issued
лимит Let's Encrypt — слишком много попыток для этого домена	Let's Encrypt limit — too many attempts for this domain
подожди час (при лимите на число сертификатов — до недели)	wait an hour (up to a week if it is the certificates-per-domain limit)
домена нет в DNS или он указывает не на этот сервер	the domain is not in DNS or points to another server
добавь у регистратора A-запись на IP сервера:	add an A record pointing to the server IP at your registrar:
и подожди 5–10 минут	and wait 5–10 minutes
выбери другой способ: порт 80 или DNS Cloudflare	choose another method: port 80 or Cloudflare DNS
выбери другой способ: порт 443 или DNS Cloudflare	choose another method: port 443 or Cloudflare DNS
закрыт снаружи	is closed from the outside
Let's Encrypt не достучался до сервера — порт	Let's Encrypt could not reach the server — port
открой этот порт у хостера (firewall / security group)	open this port at your hosting provider (firewall / security group)
или выбери DNS Cloudflare — порты не нужны	or choose Cloudflare DNS — no ports needed
проверку получил не этот сервер — домен смотрит на другой IP или включён прокси Cloudflare	the check reached another server — the domain points to another IP or the Cloudflare proxy is on
через прокси Cloudflare работают только порт 80 и DNS	only port 80 and DNS work through the Cloudflare proxy
проверь A-запись домена	check the domain's A record
или выбери DNS Cloudflare	or choose Cloudflare DNS
неверный токен Cloudflare или у него нет прав Zone → DNS → Edit	wrong Cloudflare token or it lacks Zone → DNS → Edit permission
создай токен: dash.cloudflare.com → My Profile → API Tokens → «Edit zone DNS»	create a token: dash.cloudflare.com → My Profile → API Tokens → "Edit zone DNS"
при следующей попытке спрошу его заново	I'll ask for it again on the next attempt
не найден в DNS — сертификат не выпустится, панель по этому адресу не откроется.	is not in DNS — the certificate won't be issued and the panel won't open at this address.
Устанавливаю acme.sh — он выпускает и продлевает сертификаты Let's Encrypt...	Installing acme.sh — it issues and renews Let's Encrypt certificates...
acme.sh не установился	acme.sh did not install
на этом порту не работает SSH	SSH is not running on this port
проверь порт SSH (по умолчанию 22)	check the SSH port (22 by default)
сервер не отвечает — выключен или порт SSH закрыт firewall	the server does not respond — it is off or the SSH port is blocked by a firewall
проверь, что сервер включён и порт SSH открыт у хостера	make sure the server is on and the SSH port is open at your hosting provider
сервер не принял ключ или пароль	the server rejected the key or password
добавь ключ: ssh-copy-id -p <порт> root@<адрес>	add your key: ssh-copy-id -p <port> root@<address>
проверь, что вход под root разрешён	make sure root login is allowed
сервер не может найти адрес — не работает DNS	the server can't resolve the address — DNS is not working
проверь /etc/resolv.conf или поставь DNS 1.1.1.1	check /etc/resolv.conf or set DNS to 1.1.1.1
нет связи с GitHub (блокировка или сбой сети)	no connection to GitHub (blocked or a network failure)
скачай remnapilot.sh из релиза на компьютер:	download remnapilot.sh from the release on your computer:
скопируй на сервер и запусти: sudo bash remnapilot.sh	copy it to the server and run: sudo bash remnapilot.sh
файла нет по этому адресу	there is no file at this address
проверь адрес или попробуй позже	check the address or try later
неверный токен бота	wrong bot token
возьми токен у @BotFather → /mybots → API Token	get the token from @BotFather → /mybots → API Token
бот не знает этот чат	the bot doesn't know this chat
открой бота в Telegram и нажми Start (/start)	open the bot in Telegram and press Start (/start)
бот заблокирован в Telegram	the bot is blocked in Telegram
открой бота и разблокируй его	open the bot and unblock it
Telegram ограничил частоту сообщений	Telegram rate-limited the messages
подожди минуту	wait a minute
нет связи с api.telegram.org — в РФ он часто заблокирован	no connection to api.telegram.org — it is often blocked in Russia
отправка работает с серверов за границей	sending works from servers outside Russia
или пропиши прокси: export https_proxy=… в /etc/environment	or set a proxy: export https_proxy=… in /etc/environment
Последние строки:	Last lines:
Причина:	Cause:
Что делать:	What to do:
на диске кончилось место	the disk is full
освободи место: Сервер → Очистка диска, потом повтори	free up space: Server → Disk cleanup, then retry
Docker Hub ограничил скачивание (лимит на число загрузок с одного IP)	Docker Hub limited downloads (pull limit per IP)
подожди 1–6 часов и повтори	wait 1–6 hours and retry
или войди в Docker Hub: docker login	or log in to Docker Hub: docker login
такой версии образа нет	this image version does not exist
проверь тег image: в docker-compose.yml	check the image: tag in docker-compose.yml
или выбери версию: Панель → Обновления → Закрепить версию панели	or pick a version: Panel → Updates → Pin panel version
Docker Hub не отвечает с этого сервера (блокировка или сбой сети)	Docker Hub does not respond from this server (blocked or a network failure)
добавь зеркало в /etc/docker/daemon.json:	add a mirror to /etc/docker/daemon.json:
затем: systemctl restart docker — и повтори	then: systemctl restart docker — and retry
освободи порт или смени его в docker-compose.yml	free the port or change it in docker-compose.yml
кто занял:	who holds it:
уже занят:	is already taken:
Docker не запущен	Docker is not running
нет прав на Docker	no permission to use Docker
запусти RemnaPilot под root: sudo rw	run RemnaPilot as root: sudo rw
ошибка в docker-compose.yml	an error in docker-compose.yml
покажет строку с ошибкой: docker compose config	shows the line with the error: docker compose config
бэкап конфига — файлы *.bak-* рядом	config backup — the *.bak-* files next to it
пароль базы в .env не совпадает с паролем в Postgres	the database password in .env does not match the one in Postgres
Панель → Безопасность → 1 — сверит и предложит исправить	Panel → Security → 1 — compares them and offers a fix
панель не достучалась до базы данных	the panel could not reach the database
проверь контейнер базы: docker ps -a	check the database container: docker ps -a
его логи: docker logs --tail 30 remnawave-db	its logs: docker logs --tail 30 remnawave-db
нужный порт занят другой программой	the required port is taken by another program
освободи порт или смени его в .env (APP_PORT, METRICS_PORT)	free the port or change it in .env (APP_PORT, METRICS_PORT)
не хватило памяти	out of memory
добавь swap: Сервер → Swap	add swap: Server → Swap
или возьми сервер с 2 ГБ памяти и больше	or use a server with 2 GB of RAM or more
не прошла миграция базы на новую версию	the database migration to the new version failed
верни прошлую версию: Панель → Обновления → Откатить последнее обновление	go back to the previous version: Panel → Updates → Roll back the last update
(бэкап базы сделан перед обновлением)	(the database was backed up before the update)
в .env не хватает настройки или она неверная — новая версия могла добавить переменные	.env is missing a setting or has a wrong one — the new version may have added variables
сравни .env с .env.sample из документации новой версии: docs.rw	compare .env with .env.sample from the new version's docs: docs.rw
логин или пароль базы в .env не подходят	the database login or password in .env is wrong
в .env указана база, которой нет	.env points to a database that does not exist
проверь DATABASE_URL в	check DATABASE_URL in
контейнер базы не запущен	the database container is not running
запусти панель: cd	start the panel: cd
установщик пакетов занят — обычно это автообновление системы	the package manager is busy — usually it's automatic system updates
подожди 2–5 минут и повтори	wait 2–5 minutes and retry
прошлая установка пакетов прервалась	a previous package installation was interrupted
dpkg --configure -a — и повтори	dpkg --configure -a — then retry
нет связи с репозиторием пакетов	no connection to the package repository
проверь интернет и DNS: ping -c1 deb.debian.org	check the internet and DNS: ping -c1 deb.debian.org
пакета нет в списках системы	the package is not in the system lists
apt update — и повтори	apt update — then retry
сменился ключ сервера — его переустановили или это другой сервер с тем же адресом	the server key changed — it was reinstalled or it is another server at the same address
если сервер переустанавливал ты: ssh-keygen -R <адрес> — и повтори	if you reinstalled it: ssh-keygen -R <address> — then retry
адрес сервера не найден	server address not found
проверь IP или домен	check the IP or domain
— останавливаю на время выпуска, потом запущу обратно	— stopping it while issuing, then I'll start it again
это не контейнер и не сервис — остановить его сам я не могу	it is not a container or a service — I can't stop it myself
выбери порт 443 или DNS Cloudflare — порт 80 для них не нужен	choose port 443 or Cloudflare DNS — they don't need port 80
выбери порт 80 или DNS Cloudflare — порт 443 для них не нужен	choose port 80 or Cloudflare DNS — they don't need port 443
или останови программу сам: kill	or stop the program yourself: kill
останется рабочим — ссылки в приложениях клиентов не сломаются.	will keep working — links in client apps won't break.
Убрать его потом: Домены → Удалить старые домены.	Remove it later: Domains → Remove old domains.
Старый домен подписки останется рабочим — ссылки клиентов не сломаются. Убрать: Домены → Удалить старые домены.	The old subscription domain will keep working — client links won't break. Remove it: Domains → Remove old domains.
Если домен не указывает на этот сервер, панель по новому адресу не откроется,	If the domain does not point to this server, the panel won't open at the new address
пока не поправишь DNS (откатить: Домены → Откатить смену домена).	until you fix DNS (roll back: Domains → Roll back domain change).
Всё равно применить? [y/N]	Apply anyway? [y/N]
Не нашёл текущий домен панели	Could not find the current panel domain
FRONT_END_DOMAIN и PANEL_DOMAIN в .env панели пустые (или там *)	FRONT_END_DOMAIN and PANEL_DOMAIN in the panel .env are empty (or *)
укажи старый домен сам: rw --old старый.домен	specify the old domain yourself: rw --old old.domain
База не восстановлена — ничего не изменилось (всё в одной транзакции), панель работает со старыми данными	Database not restored — nothing changed (single transaction), the panel runs with the old data
дамп повреждён или сделан не для PostgreSQL	the dump is damaged or not a PostgreSQL dump
возьми другой дамп из	take another dump from
дамп сделан более новой версией PostgreSQL	the dump was made by a newer PostgreSQL version
обнови панель до той версии, с которой делался бэкап, и повтори	update the panel to the version the backup was made with, then retry
Бэкап базы не сделан	Database backup not made
Пересоздаю контейнеры, чтобы применить изменения...	Recreating containers to apply the changes...
не обновилась	not updated
Нода не установилась на	Node was not installed on
пользователь не root — ему нужен sudo без пароля	the user is not root — it needs passwordless sudo
на сервере нет ноды в /opt/remnanode	no node in /opt/remnanode on the server
установи её: Ноды → Установка → 2	install it: Nodes → Install → 2
Всего записей:	Total entries:
ошибок:	errors:
все записи	all entries
только ошибки	errors only
за сегодня	today
Показано:	Showing:
последние 20	last 20
поиск	search
Журнал пуст — сюда пишется каждое действие RemnaPilot.	The log is empty — every RemnaPilot action is recorded here.
Листать весь журнал	Browse the whole log
с текущим фильтром	with the current filter
За сегодня	Today
Сбросить фильтр	Reset filter
Удалить все записи? Это нельзя отменить [y/N]	Delete all entries? This cannot be undone [y/N]
Слово (например: сертификат, бэкап, ошибка)	Word (e.g. certificate, backup, error)
запущено	started
не дождался очереди	did not get its turn
Записей нет.	No entries.
Сегодня,	Today,
Вчера,	Yesterday,
— прервано	— interrupted
Firewall выключен. Включить снова: пункт 1	Firewall is off. To turn it back on: item 1
(Enter — для всех)	(Enter — for everyone)
нет apt, dnf или yum	no apt, dnf or yum
ufw не установился	ufw did not install
fail2ban не установился	fail2ban did not install
: там уже есть настройки, а python3 нет — добавь вручную:	: it already has settings and there is no python3 — add manually:
Панель здесь запущена обратно — всё работает как до переноса.	The panel here is running again — everything works as before the migration.
укажи адрес как root@IP	enter the address as root@IP
Ключа на новом сервере ещё нет. Сейчас попрошу пароль root один раз и добавлю ключ.	The new server doesn't have the key yet. I'll ask for the root password once and add the key.
Нет связи с	No connection to
Готовлю новый сервер (Docker)	Preparing the new server (Docker)
Docker не установился на новом сервере	Docker did not install on the new server
поставь вручную: curl -fsSL https://get.docker.com	install it manually: curl -fsSL https://get.docker.com
Останавливаю панель здесь и делаю бэкап	Stopping the panel here and making a backup
Перенос отменён — без свежего бэкапа переносить нельзя, панель запущена обратно	Migration cancelled — can't migrate without a fresh backup, the panel is running again
Копирую файлы (	Copying files (
) и дамп	) and the dump
Файлы не скопировались	Files were not copied
Дамп не скопировался	The dump was not copied
Запускаю базу и восстанавливаю данные на новом сервере	Starting the database and restoring data on the new server
Панель не запустилась на новом сервере	The panel did not start on the new server
Разрешаю новый IP панели на нодах	Allowing the new panel IP on the nodes
Перенос	Migration
файловая система или виртуализация не разрешают swap-файл (так бывает на btrfs и у части хостеров)	the filesystem or virtualization does not allow a swap file (happens on btrfs and with some providers)
попроси swap у хостера или возьми тариф с большим объёмом памяти	ask your provider for swap or choose a plan with more RAM
Swap не включился	Swap was not enabled
нод...	nodes...
Диск	Disk
аптайм	uptime
нет docker-compose ноды	no node docker-compose
не установился cloudflare-warp (нет пакета для	cloudflare-warp did not install (no package for
и в "routing" → "rules" (выше остальных):	and in "routing" → "rules" (above the others):
RemnaPilot: ошибка обновления.	RemnaPilot: update error.
Собираю архив: база, .env, список нод	Building the archive: database, .env, node list
Отправляю в Telegram	Sending to Telegram
Храню последние	Keeping the last
архивов	archives
Автобэкап: не удалось собрать архив	Auto-backup: could not build the archive
Расшифровать архив:  rw --decrypt файл.tar.gz.enc	Decrypt the archive:  rw --decrypt file.tar.gz.enc
Не нашёл сообщений боту. Напиши ему и нажми Enter (или введи chat_id)	No messages to the bot found. Write to it and press Enter (or enter the chat_id)
Сообщение не отправилось	The message was not sent
Бот не подключился	The bot did not connect
Не нашёл чат с ботом	Could not find the chat with the bot
боту ещё никто не написал	nobody has written to the bot yet
открой бота в Telegram, нажми Start и повтори	open the bot in Telegram, press Start and retry
Без бэкапа откатить базу после неудачного обновления не получится.	Without a backup the database can't be rolled back after a failed update.
Продолжить без бэкапа? [y/N]	Continue without a backup? [y/N]
Бэкап базы не сделан — без него не обновляю	Database backup not made — not updating without it
Скачиваю образы и пересоздаю контейнеры	Downloading images and recreating containers
Не обновилось:	Not updated:
старые образы сохранены: Панель → Обновления → Откатить последнее обновление	the old images are kept: Panel → Updates → Roll back the last update
Жду запуска панели	Waiting for the panel to start
Панель не запустилась после обновления	The panel did not start after the update
вернуть прошлую версию: Панель → Обновления → Откатить последнее обновление	go back to the previous version: Panel → Updates → Roll back the last update
Проверяю версию	Checking the version
Панель уже на последней версии	The panel is already on the latest version
Панель обновлена	Panel updated
Скачиваю образ ноды	Downloading the node image
Нода не обновилась	Node not updated
Установил короткую команду	Installed the short command
— дальше запускай просто  rw	— from now on just run  rw
Жду запуска ноды	Waiting for the node to start
Нечего обновлять: панели и нод на этом сервере нет, список нод пуст.	Nothing to update: no panel or node on this server and the node list is empty.
Панель (с бэкапом базы)	Panel (with a database backup)
Нода на этом сервере	Node on this server
Ноды по SSH:	Nodes via SSH:
Всё обновлено	Everything updated
Команда rw — другая версия (	The rw command is a different version (
, а эта	, this one is
). Заменить её этой? [Y/n]	). Replace it with this one? [Y/n]
вернуть	restore
Введи версию (например	Enter a version (e.g.
«latest» — всегда последняя, «2» — последняя 2.x	"latest" — always the newest, "2" — newest 2.x
Нет Docker Compose v2 (команда «docker compose»)	No Docker Compose v2 ("docker compose" command)
стоит старый docker-compose v1 — RemnaPilot с ним не работает	the old docker-compose v1 is installed — RemnaPilot does not work with it
плагин compose не установлен	the compose plugin is not installed
или: curl -fsSL https://get.docker.com	or: curl -fsSL https://get.docker.com
Сейчас v	Now v
Панель не найдена в	Panel not found in
нет файла	no file
если панель в другом месте: Прочее → Сменить каталог панели	if the panel is elsewhere: Other → Change panel directory
если её нет — установи по docs.rw	if there is none — install it per docs.rw
Не установлен Docker	Docker is not installed
установи: curl -fsSL https://get.docker.com	install it: curl -fsSL https://get.docker.com
Не установлен perl	perl is not installed
remnapilot.sh не скачался	remnapilot.sh was not downloaded
Не узнал внешний IP сервера	Could not get the server's public IP
Все команды работают на сервере под root. Без аргументов открывается меню.	All commands run on the server as root. Without arguments the menu opens.
ЗАПУСК	START
открыть меню	open the menu
интерфейс на английском (rw --lang ru — обратно)	English interface (rw --lang ru — back to Russian)
каталог панели, если он не стандартный	panel directory, if it is not the default
сменить домен панели	change the panel domain
показать, что изменится, ничего не меняя	show what would change without changing anything
сменить домен подписки	change the subscription domain
если старый домен не нашёлся сам	if the old domain was not detected
сменить домен без выпуска сертификата	change the domain without issuing a certificate
способ выпуска: порт 80, порт 443, DNS Cloudflare, TXT вручную	issue method: port 80, port 443, Cloudflare DNS, manual TXT
Пример:	Example:
токен	token
сколько дней осталось у каждого сертификата	days left for each certificate
что можно обновить: RemnaPilot, панель, ноду	what can be updated: RemnaPilot, panel, node
обновить панель — с бэкапом базы перед обновлением	update the panel — with a database backup first
панель, ноду на этом сервере и ноды по SSH	the panel, the node on this server and nodes via SSH
обновить RemnaPilot с GitHub (с проверкой подлинности)	update RemnaPilot from GitHub (authenticity-checked)
обновить RemnaPilot из скачанного файла	update RemnaPilot from a downloaded file
бэкап сейчас: база + .env + список нод, отправка в Telegram	backup now: database + .env + node list, sent to Telegram
расшифровать архив из Telegram паролем	decrypt an archive from Telegram with the password
готов ли сервер: Docker, порты, DNS, время, связь (ничего не меняет)	is the server ready: Docker, ports, DNS, time, network (changes nothing)
совпадает ли этот файл с официальным релизом	does this file match the official release
что нового в этой версии	what's new in this version
вся история изменений	full changelog
удалить RemnaPilot (панель и ноды не трогаются)	remove RemnaPilot (panel and nodes are not touched)
версия	version
Журнал действий: /var/log/remnapilot.log · Документация: github.com/Dubstep2004/RemnaPilot	Action log: /var/log/remnapilot.log · Docs: github.com/Dubstep2004/RemnaPilot
docker-compose не найден в	docker-compose not found in
Смена домена подписки	Subscription domain change
Смена домена	Domain change
Флаг	Flag
требует значение (см. --help)	requires a value (see --help)
Обновление geo	Geo update
Установил короткую команду rw	Installed the short command rw
часы точные (	clock is accurate (
сек — Reality может не работать	s — Reality may not work
Пересоздаю контейнеры	Recreating containers
ОБНОВЛЕНИЯ	UPDATES
Справка rw --help: все команды по разделам с примерами, на русском и английском	rw --help: every command by section with examples, in Russian and English
Тесты на настоящей Remnawave в GitHub Actions: установка по docs.rw, смена домена и откат, бэкап и восстановление, обновление и настоящие ошибки Docker. Без них релиз не выходит	Tests on a real Remnawave in GitHub Actions: install per docs.rw, domain change and rollback, backup and restore, update and real Docker errors. No release without them
Понятные ошибки: вместо «не удалось» — причина и что делать. Docker Hub недоступен или упёрся в лимит, нет места, нет такой версии, порт занят, пароль базы не совпадает, apt занят, SSH не пускает, нет связи с GitHub или Telegram	Clear errors: instead of "failed" — the cause and what to do. Docker Hub unreachable or rate-limited, disk full, no such version, port taken, database password mismatch, apt busy, SSH refused, no connection to GitHub or Telegram
Журнал по дням: «Сегодня», «Вчера», значки и длительность действий; фильтры «только ошибки», «за сегодня» и поиск по слову	Log by day: "Today", "Yesterday", icons and action duration; filters "errors only", "today" and word search
Прогресс у долгих операций: обновление, автобэкап и перенос панели показывают шаг 2/4 и сколько всё заняло	Progress for long operations: update, auto-backup and panel migration show step 2/4 and the total time
Полный английский перевод, включая объяснения ошибок и сообщения в Telegram; тесты проверяют, что в EN-режиме не осталось русского	Full English translation, including error explanations and Telegram messages; tests check that no Russian is left in EN mode
Меньше вопросов «да/нет»: подтверждение только перед необратимым или опасным — удаление, восстановление базы, firewall, SSH, перенос. Смена домена спрашивает, только если домен не указывает на сервер; старый домен подписки остаётся рабочим сам	Fewer yes/no questions: confirmation only before irreversible or risky actions — deletion, database restore, firewall, SSH, migration. Domain change asks only if the domain doesn't point to the server; the old subscription domain keeps working automatically
Перед обновлением панели бэкап базы делается всегда; если он не удался, автообновление не обновляет, а в меню спросит	A database backup is always made before a panel update; if it fails, auto-update does not update and the menu asks
Дамп повреждён:	Dump is damaged:
архив обрезан или испорчен — например, скачался не до конца	the archive is truncated or corrupted — for example, it was not downloaded completely
Дамп пустой:	Dump is empty:
Восстановление базы из настоящего сжатого дампа ошибочно отвечало «файл повреждён» — теперь архив проверяется целиком, а обрезанный дамп честно называется обрезанным	Restoring the database from a real compressed dump wrongly said "file is damaged" — the archive is now checked in full, and a truncated dump is reported as truncated
Команды без меню (rw --update, rw домен и другие) всегда завершались с кодом 0 — теперь cron и скрипты видят, что действие не удалось	Commands without the menu (rw --update, rw domain and others) always exited with code 0 — now cron and scripts see when an action failed
Неверный пароль базы распознаётся по сообщению самой панели (Prisma), а не принимается за сбой миграции	A wrong database password is recognized from the panel's own (Prisma) message instead of being taken for a migration failure
Часовой пояс мог ошибочно считаться несуществующим, а UTF-8 — не включаться на системах с большим числом локалей	A valid time zone could be reported as nonexistent, and UTF-8 not enabled on systems with many locales
Предпросмотр смены домена подписки	Subscription domain change preview
Предпросмотр смены домена	Domain change preview
панель не достучалась до Redis (Valkey) — он хранит кэш и очереди	the panel could not reach Redis (Valkey) — it stores the cache and queues
проверь контейнер: docker ps -a	check the container: docker ps -a
его логи: docker logs --tail 30 remnawave-redis	its logs: docker logs --tail 30 remnawave-redis
(отменено)	(cancelled)
, а IP этого сервера	, while this server's IP is
— домен смотрит на другой сервер или за прокси Cloudflare.	— the domain points to another server or is behind the Cloudflare proxy.
Если домен за прокси Cloudflare — всё в порядке, применяй.	If the domain is behind the Cloudflare proxy, it's fine — apply.
Если нет — панель по новому адресу не откроется, пока не поправишь DNS (откатить: Домены → Откатить смену домена).	Otherwise the panel won't open at the new address until you fix DNS (roll back: Domains → Roll back domain change).
Почти любой сбой запуска панели объяснялся как «не прошла миграция» с советом откатиться — строки про миграции есть в каждом запуске. Теперь это только при настоящем сбое миграции	Almost any panel startup failure was explained as "the migration failed" with advice to roll back — every startup mentions migrations. Now only on a real migration failure
Недоступный Redis (Valkey) больше не выдаётся за недоступную базу данных	An unreachable Redis (Valkey) is no longer reported as an unreachable database
Отменённое действие записывалось в журнал как успешное, а команда завершалась с кодом 0 — теперь «отменено» и отдельный код 10	A cancelled action was logged as successful and the command exited with 0 — now it's "cancelled" with its own exit code 10
Справка rw --help на английском снова цветная; сообщение про домен за Cloudflare больше не противоречит вопросу	rw --help in English is colored again; the Cloudflare domain message no longer contradicts the question
Ожидание ввода в меню работает и без perl	Menu input waiting works without perl too
Новые версии Docker пишут про несуществующую версию образа иначе («failed to resolve reference … not found») — RemnaPilot снова называет причину	Newer Docker versions report a nonexistent image version differently ("failed to resolve reference … not found") — RemnaPilot names the cause again
Готово. Теперь открой	Done. Now open
и зарегистрируй администратора.	and register an administrator.
Забыл пароль от панели	Forgot the panel password
сброс суперадмина · Rescue CLI	superadmin reset · Rescue CLI
Панель не запущена	The panel is not running
запусти: cd	start it: cd
Нужен терминал	A terminal is required
Rescue CLI панели работает только в интерактивном окне SSH	the panel's Rescue CLI works only in an interactive SSH session
Пароль администратора панель хранит только в виде хеша — узнать его нельзя, можно только сбросить.	The panel stores the admin password only as a hash — it can't be recovered, only reset.
Сброс удаляет учётную запись суперадмина. Пользователи, ноды, хосты и настройки остаются.	The reset deletes the superadmin account. Users, nodes, hosts and settings stay.
Что будет:	What happens:
1. Откроется Rescue CLI панели — выбери в нём сброс суперадмина (Reset superadmin) и подтверди.	1. The panel's Rescue CLI opens — choose the superadmin reset (Reset superadmin) and confirm.
Если вход по паролю был выключен (только Telegram или OAuth) — там же можно включить его снова.	If password login was turned off (Telegram or OAuth only), you can turn it back on there.
2. Закрой Rescue CLI.	2. Close the Rescue CLI.
3. Сразу открой	3. Right away open
в браузере и зарегистрируй нового администратора.	in a browser and register a new administrator.
Первый, кто откроет панель после сброса, станет администратором — не откладывай шаг 3.	Whoever opens the panel first after the reset becomes the administrator — don't put off step 3.
Сбросить суперадмина? Это нельзя отменить [y/N]	Reset the superadmin? This cannot be undone [y/N]
панель	the panel
База панели не найдена	Panel database not found
контейнер Postgres панели не запущен	the panel's Postgres container is not running
Не прочитал список нод из базы	Could not read the node list from the database
В панели ещё нет нод — сначала добавь ноду в панели (Ноды → +).	There are no nodes in the panel yet — add one in the panel first (Nodes → +).
НОДЫ В ПАНЕЛИ	NODES IN THE PANEL
Нода «	Node "
»: адрес	": address
; хостов с этим адресом:	; hosts with this address:
Новый домен (или IP) ноды	New node domain (or IP)
Адрес	Address
уже занят другой нодой	is already used by another node
в панели у каждой ноды свой адрес	each node in the panel has its own address
не найден в DNS	is not in DNS
, а нода сейчас на	, while the node is now on
Если не поправить DNS, панель потеряет связь с нодой, а клиенты — подключение.	If DNS isn't fixed, the panel will lose the node and clients will lose the connection.
Всё равно сменить? [y/N]	Change anyway? [y/N]
Меняю адрес ноды и хостов	Changing the node and host addresses
Перезапускаю панель, чтобы она подхватила адрес	Restarting the panel so it picks up the address
⚠ Панель долго запускается — проверь: Панель → Логи	⚠ The panel is slow to start — check: Panel → Logs
Смена домена ноды	Node domain change
Смена домена ноды за	Node domain change in
(хостов:	(hosts:
Клиенты получат новый адрес при следующем обновлении подписки.	Clients get the new address on their next subscription update.
Если у хоста свой TLS-сертификат на ноде (не Reality) — выпусти его для	If a host uses its own TLS certificate on the node (not Reality), issue it for
Вернуть как было: База → Восстановить из дампа (бэкап *-node-domain.sql.gz).	To undo: Database → Restore from dump (backup *-node-domain.sql.gz).
Адрес не изменён — база осталась прежней	Address not changed — the database is unchanged
Домен ноды — адрес, который ты укажешь в панели (Ноды → Адрес) и в хостах для клиентов.	The node domain is the address you set in the panel (Nodes → Address) and in hosts for clients.
Домен ноды (Enter — без домена, по IP):	Node domain (Enter — no domain, use the IP):
» — не похоже на домен	" doesn't look like a domain
⚠ Домен ноды	⚠ Node domain
не найден в DNS — добавь A-запись на	is not in DNS — add an A record pointing to
IP ноды	the node IP
указывает на	points to
, а нода на	, while the node is on
— поправь A-запись	— fix the A record
✔ Домен ноды	✔ Node domain
указывает на ноду (	points to the node (
В панели: Ноды → нода → Адрес:	In the panel: Nodes → node → Address:
(и в хостах для клиентов).	(and in the hosts for clients).
Поменять потом: Домены → Сменить домен ноды.	To change it later: Domains → Change node domain.
» — не похоже на домен (пример: panel.example.com)	" doesn't look like a domain (example: panel.example.com)
Панель уже установлена	The panel is already installed
уже есть .env или контейнер remnawave	there is already a .env or a remnawave container
сменить домены: Домены → Сменить домены	change the domains: Domains → Change domains
обновить: Панель → Обновления	update: Panel → Updates
Поставлю Remnawave по официальной инструкции docs.rw: панель, базу, nginx и сертификат Let's Encrypt.	I'll install Remnawave per the official docs.rw guide: the panel, database, nginx and a Let's Encrypt certificate.
Нужно: домен с A-записью на этот сервер и свободные порты 80 и 443.	You need a domain with an A record pointing to this server and free ports 80 and 443.
Домен панели (например panel.example.com)	Panel domain (e.g. panel.example.com)
Ссылки подписки можно отдавать с домена панели или с отдельного домена.	Subscription links can be served from the panel domain or from a separate domain.
Домен подписки (Enter — тот же, что у панели:	Subscription domain (Enter — same as the panel:
Проверяю сервер: Docker, порты	Checking the server: Docker, ports
Устанавливаю Docker (get.docker.com)...	Installing Docker (get.docker.com)...
Docker установлен	Docker installed
Не установлен openssl	openssl is not installed
— для сертификата и nginx он нужен свободным	— it must be free for the certificate and nginx
Продолжить всё равно? [y/N]	Continue anyway? [y/N]
Скачиваю Remnawave и создаю секреты	Downloading Remnawave and creating secrets
Файлы Remnawave не скачались	Remnawave files were not downloaded
✔ Секреты и пароль базы созданы случайно (они в	✔ Secrets and the database password were generated randomly (they're in
/.env, файл доступен только root)	/.env, readable by root only)
Запускаю панель и базу	Starting the panel and database
Панель не запустилась	The panel did not start
✔ Панель и база работают	✔ The panel and database are running
Запускаю nginx (пока с временным сертификатом)	Starting nginx (with a temporary certificate for now)
Временный сертификат не создался	The temporary certificate was not created
nginx не запустился	nginx did not start
Открыл 443/tcp в ufw	Opened 443/tcp in ufw
Открыл 443/tcp в firewalld	Opened 443/tcp in firewalld
Выпускаю сертификат Let's Encrypt	Issuing a Let's Encrypt certificate
⚠ Сертификат Let's Encrypt не выпущен — панель открывается, но браузер предупредит о небезопасном сертификате.	⚠ The Let's Encrypt certificate was not issued — the panel opens, but the browser will warn about an insecure certificate.
выпусти его позже: Панель → Сертификаты → 2	issue it later: Panel → Certificates → 2
Проверяю, что панель открывается	Checking that the panel opens
отвечает (HTTP	responds (HTTP
ответил HTTP	responded HTTP
нет ответа	no response
— проверь логи: Панель → Логи	— check the logs: Panel → Logs
Установка панели	Panel installation
Установка панели за	Panel installation in
Открой панель в браузере и создай администратора — первый вход регистрирует его.	Open the panel in a browser and create an administrator — the first login registers it.
Дальше: Ноды → Установка — поставить ноду; Сервер → Firewall — закрыть лишние порты.	Next: Nodes → Install — set up a node; Server → Firewall — close unneeded ports.
Список правил	Rules list
порт · откуда · для чего	port · from · purpose
ПРАВИЛА FIREWALL	FIREWALL RULES
SSH — вход на сервер	SSH — server login
нода — связь с панелью	node — link to the panel
HTTP — выпуск сертификатов	HTTP — issuing certificates
HTTPS — панель или Xray	HTTPS — panel or Xray
сертификаты (TLS-ALPN)	certificates (TLS-ALPN)
⚠ панель напрямую — лучше закрыть, она работает через nginx	⚠ the panel directly — better close it, it works through nginx
⚠ база данных — закрой, снаружи она не нужна	⚠ database — close it, it's not needed from outside
⚠ Redis — закрой, снаружи он не нужен	⚠ Redis — close it, it's not needed from outside
слушает	listening:
ufw не установлен — правил нет, все порты открыты. Включить: пункт 1 «Настроить одной кнопкой».	ufw is not installed — no rules, all ports are open. Turn it on: item 1 "One-click setup".
Firewall выключен — открыты все порты. Сейчас снаружи слушают:	The firewall is off — all ports are open. Listening from outside right now:
Включить и оставить нужное: пункт 1 «Настроить одной кнопкой».	Turn it on and keep what's needed: item 1 "One-click setup".
Закрыть лишнее: пункт 3 «Закрыть порт».	Close what's not needed: item 3 "Close port".
Откуда	From
Для чего	Purpose
отовсюду	anywhere
запрещено	denied
Нет разрешающих правил — снаружи закрыто всё.	No allow rules — everything is closed from outside.
если её нет — установи: Панель → Установить панель	if there is none — install it: Panel → Install panel
Сброс пароля панели	Panel password reset
Установить панель	Install panel
Remnawave + nginx или Caddy + HTTPS	Remnawave + nginx or Caddy + HTTPS
Сменить домен ноды	Change node domain
адрес в панели и у клиентов	address in the panel and for clients
сброс через Rescue CLI	reset via Rescue CLI
смена · домен ноды · откат	change · node domain · rollback
установка · обновления · пароль	install · updates · password
Установка панели: сертификат не выпущен	Panel installation: certificate not issued
ВЕБ-СЕРВЕР	WEB SERVER
сертификат через acme.sh, как в docs.rw	certificate via acme.sh, as in docs.rw
сам выпускает и продлевает сертификат	issues and renews the certificate itself
Выберите веб-сервер [1]	Choose a web server [1]
Запускаю Caddy	Starting Caddy
Caddy не запустился	Caddy did not start
Жду, пока Caddy выпустит сертификат	Waiting for Caddy to issue the certificate
✔ Сертификат выпущен	✔ Certificate issued
⚠ Caddy пока не выпустил сертификат — обычно домен не указывает на сервер или закрыт порт 80/443.	⚠ Caddy hasn't issued the certificate yet — usually the domain doesn't point to the server or port 80/443 is closed.
проверь A-запись домена и порты у хостера	check the domain's A record and the ports at your hosting provider
логи Caddy: docker logs --tail 30 caddy	Caddy logs: docker logs --tail 30 caddy
Caddy будет пробовать сам — перезапускать ничего не нужно	Caddy keeps trying by itself — no need to restart anything
Открыл	Opened
Установка панели: Панель → Установить панель. Remnawave по docs.rw, секреты и пароль базы создаются сами, домены панели и подписки, на выбор Nginx или Caddy, сертификат Let's Encrypt	Panel installation: Panel → Install panel. Remnawave per docs.rw, secrets and the database password are generated, panel and subscription domains, Nginx or Caddy to choose, a Let's Encrypt certificate
Смена домена ноды: Домены → Сменить домен ноды. Меняет адрес ноды в панели и у клиентов (хосты, SNI) одной транзакцией, с бэкапом базы	Node domain change: Domains → Change node domain. Changes the node address in the panel and for clients (hosts, SNI) in one transaction, with a database backup
Домен при установке ноды: RemnaPilot спросит его и проверит, что он указывает на ноду	Domain when installing a node: RemnaPilot asks for it and checks that it points to the node
Список правил firewall: порт, откуда разрешён и для чего; предупреждает об открытых портах панели, базы и Redis	Firewall rules list: port, allowed from and purpose; warns about open panel, database and Redis ports
Забыл пароль от панели: пункт в разделе «Панель» с пошаговой подсказкой для Rescue CLI	Forgot the panel password: an item in the Panel section with step-by-step Rescue CLI guidance
Автопродление сертификатов открывает порт в firewall только на время продления (теперь и iptables) и останавливает nginx, только если он занимает этот порт — панель не падает при продлении. Старые правила продления обновляются сами	Certificate auto-renewal opens the firewall port only for the renewal (now iptables too) and stops nginx only if it holds that port — the panel stays up during renewal. Old renewal rules are upgraded automatically
Нумерация полного списка меню сдвинулась: добавлены «Сменить домен ноды», «Установить панель» и «Забыл пароль от панели». Поиск по слову работает как раньше	Full menu list numbering shifted: "Change node domain", "Install panel" and "Forgot the panel password" were added. Word search works as before
Убрать ноду из списка	Remove node from the list
сама нода не удаляется	the node itself is not deleted
Удалить ноду	Delete node
контейнер и файлы — здесь или по SSH	container and files — here or via SSH
Удаление ноды	Node deletion
Удаление ноды за	Node deletion in
КАКУЮ НОДУ УДАЛИТЬ	WHICH NODE TO DELETE
Удаляю по одной ноде — выбери номер, а не «все».	I delete one node at a time — pick a number, not "all".
Будет удалено на сервере «	Will be deleted on server "
»: контейнер remnanode, его образ и каталог /opt/remnanode.	": the remnanode container, its image and the /opt/remnanode directory.
Клиенты, подключённые через эту ноду, потеряют связь.	Clients connected through this node will lose the connection.
Удалить ноду «	Delete node "
Удаляю контейнер и файлы ноды	Deleting the node container and files
На сервере «	On server "
» ноды уже нет (/opt/remnanode не найден).	" there is no node anymore (/opt/remnanode not found).
Нода не удалилась	The node was not deleted
Убираю из списка RemnaPilot	Removing from the RemnaPilot list
» удалена.	" deleted.
В панели удали её тоже: Ноды → нода → Удалить — иначе она будет висеть офлайн.	Delete it in the panel too: Nodes → node → Delete — otherwise it will stay offline there.
Правило firewall для порта	The firewall rule for port
осталось — закрыть: Сервер → Firewall → Закрыть порт.	is still there — close it: Server → Firewall → Close port.
— введи УДАЛИТЬ	— type DELETE
УДАЛИТЬ	DELETE
удалить	delete
если она в другом месте: Прочее → Сменить каталог панели	if it's elsewhere: Other → Change panel directory
Каталог панели «	Panel directory "
» удалять опасно	" is dangerous to delete
Будет удалено навсегда:	Will be deleted permanently:
• контейнеры панели, базы, Redis и веб-сервера:	• panel, database, Redis and web server containers:
• база данных: пользователи, ноды, хосты, настройки панели	• database: users, nodes, hosts, panel settings
• каталог	• directory
• сертификаты:	• certificates:
Останется: ноды на других серверах, RemnaPilot, firewall и SSH.	Kept: nodes on other servers, RemnaPilot, firewall and SSH.
Перед удалением сделаю последний бэкап — его можно будет развернуть на новой панели.	Before deleting I'll make a final backup — it can be restored on a new panel.
Удалить панель	Delete panel
Последний бэкап базы и настроек	Final backup of the database and settings
⚠ Бэкап базы не получился	⚠ The database backup failed
Удалить без бэкапа базы? Данные пропадут	Delete without a database backup? The data will be lost
Останавливаю и удаляю контейнеры и данные	Stopping and deleting containers and data
Удаляю сертификаты и их автопродление	Deleting certificates and their auto-renewal
Удаляю каталог панели	Deleting the panel directory
Автобэкап выключен — бэкапить больше нечего	Auto-backup turned off — nothing to back up anymore
Удаление панели	Panel deletion
Удаление панели за	Panel deletion in
✔ Панель удалена.	✔ Panel deleted.
Вернуть на этом или другом сервере: Панель → Установить панель,	To bring it back on this or another server: Panel → Install panel,
затем распакуй архив в	then unpack the archive into
/backups и выбери дамп: База → Восстановить из дампа.	/backups and pick the dump: Database → Restore from dump.
контейнеры, база и каталог панели	containers, database and the panel directory
Бэкап:	Backup:
Обновить RemnaPilot	Update RemnaPilot
доступна v	available v
сейчас v	now v
Обновление RemnaPilot	RemnaPilot update
Удалить панель: Прочее → Удалить панель. Контейнеры, база, сертификаты и каталог панели — с последним бэкапом вне панели и подтверждением словом УДАЛИТЬ	Delete panel: Other → Delete panel. Containers, database, certificates and the panel directory — with a final backup outside the panel and confirmation by typing DELETE
Удалить ноду: Ноды → Установка и обновление нод → Удалить ноду. На этом сервере или по SSH, с подтверждением словом УДАЛИТЬ	Delete node: Nodes → Install and update nodes → Delete node. On this server or via SSH, confirmed by typing DELETE
Обновить RemnaPilot — пункт прямо в главном меню (раздел «Прочее»), рядом видно, вышла ли новая версия	Update RemnaPilot — an item right in the main menu (Other section), showing whether a new version is out
«Удалить ноду из списка» переименован в «Убрать ноду из списка» — чтобы не путать с удалением самой ноды	"Delete node from list" renamed to "Remove node from the list" so it isn't confused with deleting the node itself
Защита → Безопасность → 1	Protection → Security → 1
осталось — закрыть: Защита → Firewall → Закрыть порт.	left open — close: Protection → Firewall → Close port.
Вернуть как было: Панель → Восстановить из дампа (бэкап *-node-domain.sql.gz).	Undo: Panel → Restore from dump (backup *-node-domain.sql.gz).
Дальше: Установка → Установка и обновление нод — поставить ноду; Защита → Firewall — закрыть лишние порты.	Next: Install → Node install and update — install a node; Protection → Firewall — close unneeded ports.
Вернуть на этом или другом сервере: Установка → Только панель,	Restore on this or another server: Install → Panel only,
/backups и выбери дамп: Панель → Восстановить из дампа.	/backups and pick the dump: Panel → Restore from dump.
Веб-сервер не принял новый конфиг — вернул как было	The web server rejected the new config — restored the previous one
не установлена	not installed
Страница подписки — красивая страница для клиентов: ссылки для приложений, QR-код, инструкции.	Subscription page — a nice page for clients: app links, QR code, instructions.
Ставлю по docs.rw рядом с панелью; ссылки подписки клиентов остаются прежними.	Installing per docs.rw next to the panel; clients' subscription links stay the same.
Домен страницы подписки [	Subscription page domain [
Сейчас подписка отдаётся с домена панели (	The subscription is now served from the panel domain (
/api/sub). Странице нужен свой домен.	/api/sub). The page needs its own domain.
Домен страницы подписки (например sub.example.com)	Subscription page domain (e.g. sub.example.com)
Это домен панели	This is the panel domain
страница подписки работает только на своём домене или поддомене	the subscription page works only on its own domain or subdomain
Создаю	Creating
Запускаю страницу подписки	Starting the subscription page
Страница подписки не запустилась	The subscription page did not start
✔ Контейнер	✔ Container
Направляю домен	Pointing domain
на страницу	to the page
Не установлен python3	python3 is not installed
Домен подписки в одном блоке nginx с панелью	The subscription domain is in the same nginx block as the panel
раздели их: Домены → Сменить домены	split them: Domains → Change domains
→ страница подписки (копия конфига:	→ subscription page (config copy:
Сертификат и адрес подписки в панели	Certificate and subscription address in the panel
не выпущен — страница откроется с предупреждением браузера.	was not issued — the page will open with a browser warning.
выпусти позже: Панель → Сертификаты	issue it later: Panel → Certificates
Адрес подписки в панели:	Subscription address in the panel:
(старые ссылки	(old links
/api/sub/… продолжают работать)	/api/sub/… keep working)
Страница подписки	Subscription page
Страница подписки: https://	Subscription page: https://
Оформление (приложения, тексты): в панели → Страница подписки.	Look (apps, texts): in the panel → Subscription page.
Страница подписки не установлена.	The subscription page is not installed.
Уберу страницу подписки. Домен	I'll remove the subscription page. Domain
останется и будет отдавать подписку напрямую из панели — ссылки клиентов не сломаются.	will stay and serve the subscription directly from the panel — clients' links won't break.
✔ Страница подписки убрана; https://	✔ Subscription page removed; https://
/<shortUuid> отдаёт подписку из панели	/<shortUuid> serves the subscription from the panel
Убрать страницу подписки	Remove subscription page
подписка снова отдаётся панелью	the subscription is served by the panel again
Страница подписки: убрать	Subscription page: remove
Нет docker-compose.yml панели в	No panel docker-compose.yml in
Переустановка: свежие образы и контейнеры, база создаётся заново и заполняется из бэкапа.	Reinstall: fresh images and containers, the database is recreated and filled from a backup.
Помогает, когда панель сломалась после обновления, ручных правок или сбоя диска.	Helps when the panel broke after an update, manual edits or a disk failure.
Сохранится: пользователи, ноды, хосты, настройки (из бэкапа), .env, домены, сертификаты, nginx/Caddy.	Kept: users, nodes, hosts, settings (from the backup), .env, domains, certificates, nginx/Caddy.
Бэкап базы и настроек	Backing up the database and settings
Бэкап базы не получился — без него переустанавливать нельзя	The database backup failed — reinstalling without it is not allowed
Бэкап базы пустой	The database backup is empty
Удаляю контейнеры, образы и старую базу	Removing containers, images and the old database
Ставлю свежие образы и запускаю	Pulling fresh images and starting
бэкап на месте:	the backup is kept:
восстановить: Панель → Восстановить из дампа	restore: Panel → Restore from dump
Возвращаю данные из бэкапа	Restoring data from the backup
Данные не вернулись из бэкапа	The data was not restored from the backup
повтори вручную: Панель → Восстановить из дампа →	repeat manually: Panel → Restore from dump →
Запускаю веб-сервер и проверяю	Starting the web server and checking
Панель не запустилась после восстановления	The panel did not start after the restore
Переустановка панели	Panel reinstall
✔ Панель переустановлена, данные на месте	✔ Panel reinstalled, data is in place
Копия .env и compose до переустановки:	Copy of .env and compose before the reinstall:
панель не отвечает на	the panel does not respond at
— она запущена?	— is it running?
только мои IP и секретная ссылка	only my IPs and the secret link
только IP:	only IP:
по секретной ссылке	by secret link
API-токен не подходит или истёк	the API token is invalid or expired
открыт для всех	open to everyone
доступ запрещён	access denied
в этой версии панели нет нужного API — обнови панель	this panel version lacks the needed API — update the panel
✔ Вход в панель закрыт:	✔ Panel login closed:
⚠ Панель всё ещё открывается с этого сервера (HTTP	⚠ The panel still opens from this server (HTTP
) — проверь конфиг:	) — check the config:
✔ По секретной ссылке пускает (HTTP	✔ The secret link lets you in (HTTP
Секретная ссылка: https://	Secret link: https://
Открой её один раз в браузере — дальше панель открывается как обычно (запомнится на год).	Open it once in the browser — after that the panel opens as usual (remembered for a year).
Сохрани ссылку в надёжном месте: без неё и без своих IP войти в панель нельзя.	Keep the link somewhere safe: without it and without your IPs you can't log in to the panel.
Подписка клиентов работает как раньше. Остальные видят «404 Not Found».	Clients' subscriptions work as before. Everyone else sees "404 Not Found".
✔ Вход в панель открыт для всех (HTTP	✔ Panel login is open to everyone (HTTP
Копия конфига до изменения:	Config copy before the change:
Панель будет открываться только с этих IP (через пробел; можно подсеть, например 203.0.113.0/24).	The panel will open only from these IPs (space-separated; a subnet is fine, e.g. 203.0.113.0/24).
Твой IP сейчас:	Your IP now:
Если IP домашнего интернета меняется — включи ещё и секретную ссылку, чтобы не потерять вход.	If your home internet IP changes, also turn on the secret link so you don't lose access.
» — не похоже на IP	" doesn't look like an IP
Старая секретная ссылка перестанет работать (у кого она уже открыта — тоже).	The old secret link will stop working (also for those who already opened it).
Закрыть вход в панель	Close panel login
Посторонние увидят «404 Not Found» вместо страницы входа. Подписка клиентов не трогается.	Strangers will see "404 Not Found" instead of the login page. Clients' subscriptions are not affected.
Только мои IP	Only my IPs
вход только после её открытия	login only after opening it
Показать секретную ссылку	Show secret link
Открыть вход для всех	Open login to everyone
выключить защиту	turn protection off
Вход в панель: только IP	Panel login: only IP
Вход в панель: секретная ссылка	Panel login: secret link
Вход в панель: открыть	Panel login: open
Панель не отвечает	The panel does not respond
проверь: Панель → Настройки и контейнеры	check: Panel → Settings and containers
⚠ Сохранённый API-токен не подходит (	⚠ The saved API token doesn't work (
) — нужен новый.	) — a new one is needed.
RemnaPilot нужен доступ к API панели. Два способа:	RemnaPilot needs access to the panel API. Two ways:
Ограничение попыток входа в	Limiting login attempts in
• вставь API-токен (в панели: Настройки → API-токены → Создать)	• paste an API token (in the panel: Settings → API tokens → Create)
⚠ Не смог подключить каталог логов к nginx — будет только ограничение частоты, без бана	⚠ Couldn't attach the log directory to nginx — only rate limiting, no bans
• или нажми Enter — войду логином и паролем админа и создам токен сам (пароль нигде не сохраняется)	• or press Enter — I'll log in with the admin login and password and create a token myself (the password is not saved)
✔ Не больше 10 попыток входа в минуту с одного IP (лишние получают 429)	✔ At most 10 login attempts per minute from one IP (extra ones get 429)
fail2ban: бан за перебор	fail2ban: ban for brute force
✔ 5 неверных паролей за 10 минут → бан IP на час (повторно — дольше)	✔ 5 wrong passwords in 10 minutes → IP banned for an hour (longer on repeat)
fail2ban не запустил защиту панели	fail2ban did not start the panel protection
Проверяю	Checking
Защита от перебора	Brute-force protection
Разбанить IP: fail2ban-client set remnawave-panel unbanip 1.2.3.4	Unban an IP: fail2ban-client set remnawave-panel unbanip 1.2.3.4
Логин админа панели	Panel admin login
✔ Защита от перебора выключена (забаненные IP разбанены)	✔ Brute-force protection turned off (banned IPs unbanned)
включена	on
IP сейчас · ошибок входа:	IPs now · login errors:
выключена	off
Защита от перебора пароля	Password brute-force protection
Бан IP после 5 неверных паролей к панели (fail2ban) и не больше 10 попыток в минуту (nginx).	IP ban after 5 wrong panel passwords (fail2ban) and at most 10 attempts per minute (nginx).
Защита от перебора: включить	Brute-force protection: enable
Защита от перебора: выключить	Brute-force protection: disable
Список пуст — добавь сервер панели (пункт 2).	The list is empty — add a panel server (item 2).
Токен не создался	The token was not created
создай его в панели: Настройки → API-токены и вставь сюда	create it in the panel: Settings → API tokens and paste it here
Сервер панели (user@IP, по умолчанию root@)	Panel server (user@IP, root@ by default)
Имя [	Name [
✔ Добавлен:	✔ Added:
⚠ Без пароля по SSH не пускает — RemnaPilot нужен вход по ключу.	⚠ SSH doesn't let in without a password — RemnaPilot needs key login.
Скопировать ключ на сервер сейчас (спросит пароль SSH один раз)? [Y/n]	Copy the key to the server now (asks for the SSH password once)? [Y/n]
Убрать из списка	Remove from list
убран из списка (на самом сервере ничего не менялось)	removed from the list (nothing changed on the server itself)
Токен не подошёл	The token didn't work
Ставлю RemnaPilot v	Installing RemnaPilot v
на	on
Не получилось поставить RemnaPilot на	Couldn't install RemnaPilot on
Открыть RemnaPilot на сервере	Open RemnaPilot on server
Открываю меню на	Opening the menu on
— выход из него вернёт сюда.	— exiting it returns here.
✔ Доступ к API сохранён (	✔ API access saved (
, читает только root)	, readable only by root)
: не получилось на	: failed on
сервер(ах)	server(s)
: готово на всех серверах	: done on all servers
Мультипанель	Multi-panel
Другие серверы с панелью Remnawave — управление отсюда по SSH.	Other servers with a Remnawave panel — managed from here over SSH.
Добавить сервер панели	Add panel server
его меню по SSH	its menu over SSH
Бэкап всех панелей	Back up all panels
rw --backup на каждом	rw --backup on each
Обновить все панели	Update all panels
с бэкапом перед обновлением	with a backup before the update
Проверить обновления на всех	Check updates on all
Мультипанель: бэкап	Multi-panel: backup
Мультипанель: обновление	Multi-panel: update
Обновление	Update
Проверка обновлений	Update check
Не нашёл конфиг nginx или Caddy панели	Couldn't find the panel's nginx or Caddy config
в	in
нет конфига с доменом	no config with domain
эта функция работает с nginx или Caddy, которые стоят по инструкции docs.rw (или установлены RemnaPilot)	this works with nginx or Caddy set up per docs.rw (or installed by RemnaPilot)
Нод нет: ни на этом сервере, ни в списке (Установка → Установка и обновление нод → Добавить ноду в список).	No nodes: neither on this server nor in the list (Install → Node install and update → Add node to list).
Нод нет (Установка → Установка и обновление нод → Добавить ноду в список).	No nodes (Install → Node install and update → Add node to list).
Не разобрал профили конфигурации	Couldn't parse the config profiles
Не нашёл docker-сеть remnawave-network	Couldn't find the docker network remnawave-network
панель запущена не по инструкции docs.rw	the panel was not set up per docs.rw
Профиль не обновился	The profile was not updated
Менять нечего — в профилях этого правила нет.	Nothing to change — the profiles don't have this rule.
✔ Обновлено профилей:	✔ Profiles updated:
— панель сама перезапустит Xray на нодах	— the panel will restart Xray on the nodes itself
Включил распознавание трафика (sniffing) у inbound: без него Xray не видит торренты и домены	Turned on traffic sniffing for inbounds: without it Xray can't see torrents and domains
Поставлю ноду на этот сервер и сразу добавлю её в панель. Панель подключится к ней изнутри (через	I'll install a node on this server and add it to the panel right away. The panel will connect to it internally (via
Torrent Blocker недоступен	Torrent Blocker is unavailable
Плагина RemnaPilot нет — выключать нечего.	There is no RemnaPilot plugin — nothing to turn off.
Плагин не создался	The plugin was not created
выбери другой порт	pick another port
Плагин не читается	The plugin can't be read
Плагин не обновился	The plugin was not updated
✔ Torrent Blocker выключен (плагин «RemnaPilot»)	✔ Torrent Blocker turned off (plugin "RemnaPilot")
✔ Torrent Blocker включён в плагине «RemnaPilot»: IP с торрентом блокируется на 1 час	✔ Torrent Blocker turned on in plugin "RemnaPilot": an IP using torrents is blocked for 1 hour
Не получил список нод	Couldn't get the node list
»: плагин подключён	": plugin attached
⚠ У нод	⚠ Nodes
свой плагин — включи Torrent Blocker в нём (панель → Плагины нод).	have their own plugin — enable Torrent Blocker in it (panel → Node plugins).
NET_ADMIN ДЛЯ НОД	NET_ADMIN FOR NODES
Нодам нужно право NET_ADMIN, чтобы блокировать IP (nftables). Добавлю его в docker-compose нод.	Nodes need the NET_ADMIN right to block IPs (nftables). I'll add it to the nodes' docker-compose.
Не получил профили конфигурации	Couldn't get the config profiles
Нод в RemnaPilot нет — добавь NET_ADMIN вручную: cap_add: [NET_ADMIN] в docker-compose ноды.	RemnaPilot has no nodes — add NET_ADMIN manually: cap_add: [NET_ADMIN] in the node's docker-compose.
): NET_ADMIN добавлен, нода перезапущена	): NET_ADMIN added, node restarted
): NET_ADMIN уже есть	): NET_ADMIN already present
): не нашёл docker-compose ноды	): node docker-compose not found
): не получилось	): failed
ядро	kernel
— Torrent Blocker нужен Linux 5.7+	— Torrent Blocker needs Linux 5.7+
вкл	on
выкл	off
В панели нет профиля конфигурации	The panel has no config profile
создай его в панели: Конфиг-профили → +	create it in the panel: Config profiles → +
и запусти этот пункт ещё раз	and run this item again
нет доступа к API	no API access
профилей)	profiles)
Блокировка торрентов	Torrent blocking
Правило Xray	Xray rule
Правило Xray — торрент-трафик не уходит дальше ноды (работает в любой версии).	Xray rule — torrent traffic doesn't go past the node (works in any version).
Torrent Blocker — плагин ноды: ещё и блокирует IP пользователя на час (Remnawave 2.7+).	Torrent Blocker — a node plugin: also blocks the user's IP for an hour (Remnawave 2.7+).
Включить правило Xray	Enable Xray rule
во всех профилях конфигурации	in all config profiles
Выключить правило Xray	Disable Xray rule
Включить Torrent Blocker	Enable Torrent Blocker
плагин + NET_ADMIN нодам	plugin + NET_ADMIN for nodes
Торренты: правило Xray	Torrents: Xray rule
Торренты: правило Xray выкл	Torrents: Xray rule off
Торренты: Torrent Blocker	Torrents: Torrent Blocker
Торренты: Torrent Blocker выкл	Torrents: Torrent Blocker off
ПРОФИЛЬ КОНФИГУРАЦИИ	CONFIG PROFILE
Блокировка рекламы и трекеров	Ad and tracker blocking
Реклама/трекеры	Ads/trackers
Xray на нодах не пускает к рекламным и следящим доменам (список geosite:category-ads-all).	Xray on the nodes blocks ad and tracking domains (list geosite:category-ads-all).
Для всех клиентов сразу, в приложениях ничего настраивать не нужно.	For all clients at once, nothing to set up in the apps.
Включить	Enable
Реклама: блокировка	Ads: blocking
Реклама: блокировка выкл	Ads: blocking off
Профиль [1]	Profile [1]
⚠ В профиле «	⚠ Profile "
» есть inbound на порту 443, а его занимает веб-сервер панели (	" has an inbound on port 443, but the panel web server uses it (
) — этот inbound не запустится. Смени ему порт или используй Selfsteal (Ноды → Selfsteal для Reality).	) — this inbound won't start. Change its port or use Selfsteal (Nodes → Selfsteal for Reality).
Ставлю ноду	Installing the node
…оставь свой…	…keep yours…
…оставь свои…	…keep yours…
Панель не отдала SECRET_KEY	The panel did not return SECRET_KEY
Нода не установилась	The node was not installed
Не получил профили	Couldn't get the profiles
⚠ В профилях нет inbound с Reality — пропиши настройки вручную.	⚠ The profiles have no Reality inbound — set it up manually.
профиль «	profile "
Не менять	Don't change
Куда прописать selfsteal [1]	Where to set selfsteal [1]
— панель перезапустит Xray на нодах	— the panel will restart Xray on the nodes
В хостах для клиентов SNI тоже должен быть	The SNI in client hosts must be
, доступ только из docker-сети	, access only from the docker network
КУДА СТАВИТЬ SELFSTEAL (на сервер с нодой)	WHERE TO INSTALL SELFSTEAL (on a server with a node)
Selfsteal ставится на одну ноду за раз	Selfsteal is installed on one node at a time
Нужен домен ноды с A-записью на её IP и свободный порт 80 (Caddy получает по нему сертификат).	You need a node domain with an A record pointing to its IP and free port 80 (Caddy gets the certificate through it).
Домен ноды (например de.example.com)	Node domain (e.g. de.example.com)
Внутренний порт сайта [9443]	Internal site port [9443]
Ставлю Caddy с сайтом на	Installing Caddy with a site on
На сервере нет Docker	The server has no Docker
сначала поставь ноду: Установка → Установка и обновление нод	install a node first: Install → Node install and update
Caddy нужен порт 80, чтобы получить сертификат	Caddy needs port 80 to get a certificate
освободи порт 80 на ноде	free port 80 on the node
выбери другой внутренний порт	pick another internal port
Открыл 80/tcp в ufw — нужен Caddy для продления сертификата	Opened 80/tcp in ufw — Caddy needs it to renew the certificate
Добавляю ноду в панель	Adding the node to the panel
Проверяю сертификат	Checking the certificate
✔ Сертификат Let's Encrypt выпущен	✔ Let's Encrypt certificate issued
⚠ Сертификат пока не выпущен — обычно A-запись не указывает на ноду или порт 80 закрыт у хостера.	⚠ The certificate is not issued yet — usually the A record doesn't point to the node or port 80 is closed at the host.
Caddy будет пробовать сам; логи: docker logs --tail 30 selfsteal	Caddy will keep trying itself; logs: docker logs --tail 30 selfsteal
Настройки Reality	Reality settings
Пропиши в inbound Reality (панель → Конфиг-профили):	Set in the Reality inbound (panel → Config profiles):
ГДЕ УБРАТЬ SELFSTEAL	WHERE TO REMOVE SELFSTEAL
Не забудь вернуть в inbound Reality прежний target и serverNames.	Don't forget to restore the previous target and serverNames in the Reality inbound.
Reality маскируется под твой собственный сайт на домене ноды, а не под чужой.	Reality disguises itself as your own site on the node domain, not someone else's.
Сайт с настоящим сертификатом, его не заблокировать «за компанию» с чужим SNI.	A site with a real certificate can't be blocked "along with" someone else's SNI.
Установить selfsteal	Install selfsteal
здесь или на ноде по SSH	here or on a node over SSH
Удалить selfsteal	Remove selfsteal
Нода не добавилась в панель	The node was not added to the panel
добавь вручную: панель → Ноды → + , адрес	add it manually: panel → Nodes → + , address
✔ В панели: «	✔ In the panel: "
), профиль «	), profile "
· адресов:	· addresses:
внешнего адреса IPv6 нет	no public IPv6 address
ГДЕ ВЫКЛЮЧИТЬ IPV6	WHERE TO DISABLE IPV6
ГДЕ ВКЛЮЧИТЬ IPV6	WHERE TO ENABLE IPV6
): ты подключён по IPv6 (	): you are connected over IPv6 (
) — выключение оборвёт SSH	) — disabling will cut SSH
подключись по IPv4 и повтори	connect over IPv4 and repeat
Внешний адрес IPv6 вернётся сам через минуту-две (или после перезагрузки).	The public IPv6 address will come back by itself in a minute or two (or after a reboot).
Настройка сохраняется после перезагрузки (	The setting survives reboots (
Жду, пока панель подключится к ноде	Waiting for the panel to connect to the node
Выключи IPv6, если у хостера он кривой: клиенты зависают, сайты определяют не ту страну.	Disable IPv6 if your host's IPv6 is broken: clients hang, sites detect the wrong country.
здесь или на нодах по SSH	here or on nodes over SSH
Включить IPv6	Enable IPv6
IPv6: выключить	IPv6: disable
IPv6: включить	IPv6: enable
✔ Нода онлайн	✔ Node online
⚠ Панель пока не подключилась к ноде:	⚠ The panel hasn't connected to the node yet:
логи ноды: docker logs --tail 30 remnanode	node logs: docker logs --tail 30 remnanode
Нода на сервере панели	Node on the panel server
Хосты для клиентов укажи с публичным адресом сервера (домен или IP), не	Set the client hosts to the server's public address (domain or IP), not
Нода на этом сервере уже стоит (	A node is already installed on this server (
удалить: Установка → Удалить ноду	remove: Install → Delete node
), но в Telegram не отправлен — задай пароль шифрования: rw → Панель → Автобэкап → Шифрование	), but not sent to Telegram — set an encryption password: rw → Panel → Auto-backup → Encryption
если её нет — установи: Установка → Только панель	if there is none, install it: Install → Panel only
Панель и нода на одном сервере	Panel and node on one server
нода рядом с панелью, сразу в панели	node next to the panel, added to it right away
Переустановить панель	Reinstall panel
данные сохранятся	data is kept
другие серверы с панелью	other servers with a panel
fail2ban для входа в панель	fail2ban for panel login
свой сайт для маскировки	your own site for disguise
Установка	Install
панель · нода · страница подписки	panel · node · subscription page
настройки · обновления · база	settings · updates · database
Защита	Protection
вход в панель · пароль · firewall · SSH	panel login · password · firewall · SSH
статус · selfsteal · блокировки	status · selfsteal · blocking
IPv6 · BBR · swap · время	IPv6 · BBR · swap · time
Защита → Безопасность → 1 — сверит и предложит исправить	Protection → Security → 1 — compares them and offers a fix
Панель и нода на одном сервере: Установка → Панель и нода на одном сервере. Нода ставится рядом с панелью и сразу добавляется в неё, порт ноды наружу не открывается	Panel and node on one server: Install → Panel and node on one server. The node is installed next to the panel and added to it right away; the node port is not opened to the outside
Страница подписки: Установка → Страница подписки. remnawave/subscription-page на своём домене, с сертификатом; ссылки клиентов прежние	Subscription page: Install → Subscription page. remnawave/subscription-page on its own domain, with a certificate; clients' links stay the same
Переустановить панель: свежие образы и контейнеры, база заново из бэкапа — пользователи, ноды и настройки сохраняются	Reinstall panel: fresh images and containers, the database recreated from a backup — users, nodes and settings are kept
Закрыть вход в панель: Защита → Закрыть вход в панель. Только свои IP или секретная ссылка, остальным — 404. Подписка клиентов работает	Close panel login: Protection → Close panel login. Only your IPs or a secret link, everyone else gets 404. Clients' subscriptions keep working
Защита от перебора пароля панели: fail2ban банит IP после 5 неверных паролей, nginx пускает не больше 10 попыток в минуту	Panel password brute-force protection: fail2ban bans an IP after 5 wrong passwords, nginx allows at most 10 attempts per minute
Selfsteal для Reality: Ноды → Selfsteal. Свой сайт с сертификатом на домене ноды, RemnaPilot сам пропишет его в inbound Reality	Selfsteal for Reality: Nodes → Selfsteal. Your own site with a certificate on the node domain; RemnaPilot sets it in the Reality inbound itself
Блокировка торрентов: правило Xray во всех профилях или плагин Torrent Blocker (бан IP на час) с NET_ADMIN для нод	Torrent blocking: an Xray rule in all profiles or the Torrent Blocker plugin (IP ban for an hour) with NET_ADMIN for nodes
Блокировка рекламы и трекеров: Xray на нодах не пускает к рекламным доменам (geosite:category-ads-all)	Ad and tracker blocking: Xray on the nodes blocks ad domains (geosite:category-ads-all)
IPv6: Сервер → IPv6 — выключить или включить здесь и на нодах по SSH, с защитой от обрыва SSH по IPv6	IPv6: Server → IPv6 — disable or enable here and on nodes over SSH, with protection against cutting an IPv6 SSH session
Мультипанель: Панель → Мультипанель. Статус других серверов с панелью, их меню по SSH, бэкап и обновление всех сразу	Multi-panel: Panel → Multi-panel. Status of other panel servers, their menu over SSH, backup and update of all at once
Меню разложено по новым разделам: Установка, Домены, Панель, Защита, Ноды, Сервер, Прочее. Номера в полном списке поменялись — поиск по слову работает как раньше	The menu is split into new sections: Install, Domains, Panel, Protection, Nodes, Server, Other. Numbers in the full list changed — word search works as before
Новые ноды ставятся с правом NET_ADMIN — нужно плагинам нод (Torrent Blocker и др.)	New nodes are installed with the NET_ADMIN right — needed by node plugins (Torrent Blocker etc.)
УСТАНОВКА	INSTALL
ЗАЩИТА	PROTECTION
Страница	Page
Контейнер	Container
Переустановить или сменить домен	Reinstall or change domain
Установить страницу подписки	Install subscription page
Вход	Login
сейчас:	now:
Новая секретная ссылка	New secret link
Секретная ссылка	Secret link
Забанено	Banned
Включить заново	Enable again
нет связи по SSH	no SSH connection
плагины нод появились в Remnawave 2.7 — обнови панель и ноды	node plugins appeared in Remnawave 2.7 — update the panel and nodes
установлена	installed
ссылки и QR для клиентов	links and QR for clients
КАКУЮ НОДУ ГОТОВИТЬ	WHICH NODE TO PREPARE
Ноду готовлю по одной	I prepare one node at a time
Нужен домен ноды с A-записью на её IP и свободный порт 80 на время выпуска сертификата.	You need a node domain with an A record pointing to its IP and port 80 free while the certificate is issued.
Домен ноды (например node1.example.com)	Node domain (e.g. node1.example.com)
Сертификат, NET_ADMIN и порт на	Certificate, NET_ADMIN and port on
Нет ноды Remnawave:	No Remnawave node:
certbot нужен порт 80, чтобы получить сертификат	certbot needs port 80 to get a certificate
освободи порт 80 на ноде на минуту и повтори	free port 80 on the node for a minute and repeat
Не нашёл образ remnawave/node в docker-compose	Couldn't find the remnawave/node image in docker-compose
проверь файл:	check the file:
Нода не запустилась с новыми настройками — вернул как было	The node didn't start with the new settings — restored the previous ones
Не получилось подготовить ноду	Couldn't prepare the node
уже есть	already exists
Продление сертификата	Certificate renewal
✔ После продления нода перезапустится сама (certbot, /etc/letsencrypt/renewal-hooks/deploy)	✔ After renewal the node restarts itself (certbot, /etc/letsencrypt/renewal-hooks/deploy)
docker-compose ноды	node docker-compose
✔ NET_ADMIN, /dev/shm и сертификат подключены:	✔ NET_ADMIN, /dev/shm and the certificate attached:
/udp и так открыт. Проверь ещё firewall у хостера.	/udp is open anyway. Also check the host's firewall.
Дальше: в панели создай профиль с inbound Hysteria2 — путь к сертификату	Next: create a profile with a Hysteria2 inbound in the panel — certificate path
/cert.pem и cert.key.	/cert.pem and cert.key.
Создать в панели готовый профиль Hysteria2 для этой ноды? [Y/n]	Create a ready Hysteria2 profile for this node in the panel? [Y/n]
Все	All
Ни одной	None
Номера через пробел [	Numbers separated by spaces [
Создам в панели профиль «	I'll create the profile "
» с правильными настройками: ключи, порты, sniffing, правила.	" in the panel with correct settings: keys, ports, sniffing, rules.
SNI — чужой сайт, под который маскируется Reality (подобрать: Ноды → Подбор SNI для Reality),	SNI — someone else's site Reality disguises itself as (pick one: Nodes → Reality SNI picker),
или домен твоего selfsteal (Ноды → Selfsteal для Reality).	or the domain of your selfsteal (Nodes → Selfsteal for Reality).
Нужен сертификат на ноде (Ноды → Hysteria2 на ноде — выпустит и подключит его).	A certificate is needed on the node (Nodes → Hysteria2 on node — issues and attaches it).
Домен ноды, на который выпущен сертификат	Node domain the certificate was issued for
Reality и XHTTP не могут быть на одном TCP-порту	Reality and XHTTP can't share one TCP port
Ключи и профиль	Keys and profile
Не собрал конфиг профиля	Couldn't build the profile config
Панель не приняла профиль	The panel rejected the profile
✔ Профиль «	✔ Profile "
» создан:	" created:
Доступ пользователей (сквады)	User access (squads)
Не получил сквады	Couldn't get the squads
Пользователи видят inbound, только если он есть в их скваде.	Users see an inbound only if it is in their squad.
В КАКИЕ СКВАДЫ ДОБАВИТЬ	WHICH SQUADS TO ADD TO
✔ Сквад «	✔ Squad "
»: inbound добавлены	": inbounds added
⚠ Сквад не обновился:	⚠ The squad was not updated:
Нода переключится на новый профиль — её прежние подключения перестанут работать.	The node will switch to the new profile — its previous connections will stop working.
КАКИЕ НОДЫ ПЕРЕКЛЮЧИТЬ НА ПРОФИЛЬ	WHICH NODES TO SWITCH TO THE PROFILE
» на профиле «	" on profile "
⚠ Нода не переключилась:	⚠ The node did not switch:
Хосты для клиентов	Client hosts
Хост — адрес, который получат клиенты в подписке (домен или IP ноды).	A host is the address clients get in the subscription (node domain or IP).
Адрес для клиентов	Address for clients
(0 — не создавать хосты)	(0 — don't create hosts)
✔ Хост «	✔ Host "
⚠ Хост	⚠ Host
не создан:	not created:
Профиль	Profile
ПОРТЫ НА НОДАХ	PORTS ON NODES
Должны быть открыты:	Must be open:
(и в firewall у хостера).	(and in the host's firewall).
Открыть их в firewall нод по SSH? [y/N]	Open them in the nodes' firewall over SSH? [y/N]
ГДЕ ОТКРЫТЬ ПОРТЫ	WHERE TO OPEN PORTS
): firewall выключен — порты и так открыты	): firewall is off — the ports are open anyway
Готовые профили Xray	Ready Xray profiles
Профиль создаётся в панели с правильными настройками: ключи Reality, порты, sniffing,	The profile is created in the panel with correct settings: Reality keys, ports, sniffing,
правила. Потом можно сразу переключить на него ноды и создать хосты для клиентов.	rules. Then you can switch nodes to it right away and create hosts for clients.
ШАБЛОНЫ	TEMPLATES
основной, самый быстрый	main, the fastest
запасной, если режут Reality	backup, if Reality gets throttled
TLS с сертификатом на домене ноды	TLS with a certificate on the node domain
UDP, быстрый на плохих сетях	UDP, fast on bad networks
Всё в одном	All in one
НОДА	NODE
Подготовить ноду для Hysteria2 и Trojan	Prepare node for Hysteria2 and Trojan
сертификат · NET_ADMIN · порт UDP	certificate · NET_ADMIN · UDP port
Профиль: VLESS + Reality	Profile: VLESS + Reality
Профиль: VLESS + XHTTP	Profile: VLESS + XHTTP
Профиль: Trojan	Profile: Trojan
Профиль: Hysteria2	Profile: Hysteria2
Профиль: всё в одном	Profile: all in one
сертификат · NET_ADMIN · UDP-порт	certificate · NET_ADMIN · UDP port
профили Xray · Hysteria2 · selfsteal · блокировки	Xray profiles · Hysteria2 · selfsteal · blocking
пользователей:	users:
Hysteria2 на ноде	Hysteria2 on node
Всё в одном: Reality + XHTTP + Hysteria2	All in one: Reality + XHTTP + Hysteria2
Готовые профили Xray: Ноды → Готовые профили Xray. VLESS + Reality, VLESS + XHTTP, Trojan, Hysteria2 и «всё в одном» (Reality + XHTTP + Hysteria2) — ключи, порты и sniffing правильные сразу; RemnaPilot добавит inbound в сквады, переключит ноды и создаст хосты для клиентов	Ready Xray profiles: Nodes → Ready Xray profiles. VLESS + Reality, VLESS + XHTTP, Trojan, Hysteria2 and "all in one" (Reality + XHTTP + Hysteria2) — keys, ports and sniffing are right from the start; RemnaPilot adds inbounds to squads, switches nodes and creates client hosts
Hysteria2 на ноде: Ноды → Hysteria2 на ноде. Сертификат Let's Encrypt (certbot), NET_ADMIN, /dev/shm и сертификат в docker-compose ноды, перезапуск ноды после продления, UDP-порт в firewall — то, что раньше делалось руками по инструкции	Hysteria2 on node: Nodes → Hysteria2 on node. Let's Encrypt certificate (certbot), NET_ADMIN, /dev/shm and the certificate in the node docker-compose, node restart after renewal, the UDP port in the firewall — what used to be done by hand
Меню: в разделе «Ноды» два новых пункта, номера разделов «Сервер» и «Прочее» сдвинулись на 2	Menu: two new items in "Nodes", the numbers in "Server" and "Other" moved by 2
Let's Encrypt · NET_ADMIN · UDP-порт	Let's Encrypt · NET_ADMIN · UDP port
Назад в папки	Back to folders
ПАПКИ	FOLDERS
папки	folders
Главное меню	Main menu
панель, ноды, подписка	panel, nodes, subscription
смена, домен ноды, откат	change, node domain, rollback
обновления, база, логи	updates, database, logs
вход, пароль, firewall	login, password, firewall
профили Xray, Hysteria2	Xray profiles, Hysteria2
IPv6, BBR, swap	IPv6, BBR, swap
оформление, язык	appearance, language
УПРАВЛЕНИЕ	MANAGEMENT
ПЕРЕНОС И СЕРВЕРЫ	MIGRATION AND SERVERS
СОСТОЯНИЕ	STATUS
ПРОТОКОЛЫ	PROTOCOLS
БЛОКИРОВКИ	BLOCKING
ИНСТРУМЕНТЫ	TOOLS
О ПРОГРАММЕ	ABOUT
УДАЛЕНИЕ	REMOVAL
@УПРАВЛЕНИЕ 5 6 7 8 9 @БАЗА 11 32 12 @ПЕРЕНОС_И_СЕРВЕРЫ 23 44	-
@СОСТОЯНИЕ 14 60 24 61 @ПРОТОКОЛЫ 51 52 47 25 @БЛОКИРОВКИ 48 49 @ОБСЛУЖИВАНИЕ 62 63 64 @ИНСТРУМЕНТЫ 15 16	-
@НАСТРОЙКИ 33 34 26 27 28 29 @О_ПРОГРАММЕ 30 40 @УДАЛЕНИЕ 39 35	-
Меню по папкам: на главном экране 7 папок со значками и числом пунктов, внутри — пункты по группам (например, в «Нодах»: состояние, протоколы, блокировки, инструменты). «0» возвращает к папкам	Folder menu: the main screen shows 7 folders with icons and item counts, inside — items in groups (e.g. in "Nodes": status, protocols, blocking, tools). "0" returns to the folders
Папки — вид меню по умолчанию. Полный список одним экраном остался: Прочее → Оформление → Вид меню. Поиск по слову работает в любом виде	Folders are the default menu view. The full one-screen list is still there: Other → Appearance → Menu view. Word search works in any view
Ещё не подходят	Not suitable
за Cloudflare	behind Cloudflare
Куда прописать [1]	Where to set it [1]
недоступен из РФ	unavailable from Russia
⚠ Список недоступных из РФ сайтов не скачался — эту проверку пропускаю.	⚠ The list of sites unavailable from Russia didn't download — skipping this check.
Проверять нечего.	Nothing to check.
Подходящих SNI нет.	No suitable SNI.
✔ Лучший SNI:	✔ Best SNI:
Запасные:	Backups:
ГДЕ ПРОВЕРЯТЬ (там, где будет Reality)	WHERE TO CHECK (where Reality will run)
Проверяю на одном сервере за раз	I check on one server at a time
Ищу сайты-соседей на	Looking for neighbor sites on
: подсеть /24, отсев мусора, проверка каждого (1–3 минуты)...	: /24 subnet, junk filtering, checking each one (1–3 minutes)...
Проверяю доменов:	Checking domains:
Нет openssl или curl:	No openssl or curl:
Не узнал внешний IP:	Couldn't get the public IP:
нет доступа к ifconfig.me	no access to ifconfig.me
), подсеть	), subnet
Сайтов с TLS 1.3 + H2 в подсети:	Sites with TLS 1.3 + H2 in the subnet:
, настоящих после отсева:	, real ones after filtering:
Настоящих соседей нет — проверю готовый список популярных сайтов.	No real neighbors — I'll check the ready list of popular sites.
Прописать SNI в inbound Reality? Номер из списка [1], 0 — нет	Set the SNI in the Reality inbound? Number from the list [1], 0 — no
Хороший SNI: TLS 1.3, H2, X25519, настоящий сертификат, без редиректа на другой домен,	A good SNI: TLS 1.3, H2, X25519, a real certificate, no redirect to another domain,
доступен из РФ, близко к ноде (в идеале — та же подсеть) и не за Cloudflare.	reachable from Russia, close to the node (ideally the same subnet) and not behind Cloudflare.
Проверка идёт на той ноде, где будет Reality.	The check runs on the node where Reality will be.
Найти соседей ноды	Find node neighbors
настоящие сайты в той же подсети	real sites in the same subnet
Проверить готовый список	Check the ready list
популярные сайты для Reality	popular sites for Reality
Проверить свои домены	Check your own domains
Подбор SNI: проверка идёт на самой ноде по SSH — там, где будет Reality, а не на сервере панели	SNI picker: the check runs on the node itself over SSH — where Reality will run, not on the panel server
Подбор SNI: мусор отсеивается — служебные имена, хеши, адреса из IP (nip.io), домены чужих VPN; домен соседа должен указывать в DNS на его IP и иметь настоящий сертификат	SNI picker: junk is filtered out — service names, hashes, IP-based names (nip.io), other people's VPN domains; a neighbor's domain must point to its IP in DNS and have a real certificate
Подбор SNI: проверяются все кандидаты параллельно, сначала ✔ по пингу, потом ⚠ с причиной; неподходящие — одной строкой. Строки не вылезают за край окна	SNI picker: all candidates are checked in parallel, ✔ first by ping, then ⚠ with the reason; unsuitable ones in one line. Lines fit the window
Подбор SNI: итог «лучший SNI и запасные», проверка по списку недоступных из РФ сайтов и готовый список популярных сайтов, если соседей нет	SNI picker: a summary with the best SNI and backups, a check against the list of sites unavailable from Russia, and a ready list of popular sites when there are no neighbors
Подбор SNI: выбранный SNI одной кнопкой прописывается в inbound Reality в панели (serverNames и target)	SNI picker: the chosen SNI is set in the panel's Reality inbound with one button (serverNames and target)
Меню на английском: в главном экране длинное название папки (Protection) больше не сдвигает колонку с числом пунктов	English menu: a long folder name (Protection) no longer shifts the item-count column on the main screen
README: новые скриншоты — меню папками, папка «Ноды», подбор SNI, темы и «Что нового»	README: new screenshots — folder menu, the Nodes folder, SNI picker, themes and What's new
Папка «Установка»: внизу новая группа «Удаление» — «Удалить ноду» и «Удалить панель» рядом с установкой. «Удалить ноду» больше не спрятано в подменю нод	The "Install" folder: a new "Removal" group at the bottom — "Remove node" and "Remove panel" next to installation. "Remove node" is no longer hidden in the nodes submenu
В папке «Прочее» в группе «Удаление» остался только «Удалить RemnaPilot». Номера в полном списке после «Установки» сдвинулись на 2	In the "Other" folder only "Remove RemnaPilot" is left in the "Removal" group. Numbers in the full list after "Install" moved by 2
панель, ноды, удаление	panel, nodes, removal
контейнер, образ и каталог ноды	container, image and node directory
@НАСТРОЙКИ 33 34 26 27 28 29 @О_ПРОГРАММЕ 30 40 @УДАЛЕНИЕ 35	-
✔ Сайт-заглушка:	✔ Placeholder site:
⚠ Сайт-заглушка не записался — осталась простая страница	⚠ The placeholder site wasn't written — the simple page stays
Сменить сайт-заглушку	Change placeholder site
блог, кофейня, IT-студия…	blog, café, IT studio…
Selfsteal: сайт-заглушка	Selfsteal: placeholder site
Документация проекта	Project documentation
«Скоро открытие»	"Coming soon"
Стандартная страница nginx	Default nginx page
САЙТ-ЗАГЛУШКА	PLACEHOLDER SITE
Посетители (и проверяющие) увидят этот сайт. Название и тексты выбираются случайно.	Visitors (and probers) will see this site. The name and texts are picked at random.
ЛИЧНЫЕ САЙТЫ	PERSONAL SITES
БИЗНЕС	BUSINESS
ПРОДУКТЫ	PRODUCTS
ПРОСТЫЕ	SIMPLE
Случайный	Random
Сайт [r]	Site [r]
ГДЕ СМЕНИТЬ САЙТ	WHERE TO CHANGE THE SITE
Блог о путешествиях	Travel blog
Портфолио дизайнера	Designer portfolio
Фотограф	Photographer
Кофейня	Café
IT-студия	IT studio
Лендинг приложения	App landing page
Сервер (user@IP или домен, по умолчанию root@):	Server (user@IP or domain, root@ by default):
IP или домен панели (порт ноды откроется только для него; пусто — пропустить) [	Panel IP or domain (the node port opens only for it; empty — skip) [
» — не IP и не домен	" is neither an IP nor a domain
не найден в DNS — укажи IP панели	not found in DNS — enter the panel IP
Домен ноды [	Node domain [
Сервер панели (user@IP или домен, по умолчанию root@)	Panel server (user@IP or domain, root@ by default)
Новый сервер (user@IP или домен, по умолчанию root@)	New server (user@IP or domain, root@ by default)
Сайты-заглушки для selfsteal: 12 готовых (блог, портфолио, фотограф, подкаст, кофейня, цветочная мастерская, IT-студия, онлайн-школа, лендинг приложения, документация, «скоро открытие», страница nginx) на русском или английском, список по типам, или свой сайт (.html, папка, .zip / .tar.gz). Название и тексты случайные — сайты на разных нодах не совпадают. Сменить — Ноды → Selfsteal → Сменить сайт-заглушку, без перезапуска	Placeholder sites for selfsteal: 12 ready ones (blog, portfolio, photographer, podcast, café, flower studio, IT studio, online school, app landing, documentation, "coming soon", nginx page) in Russian or English, a list grouped by type, or your own site (.html, folder, .zip / .tar.gz). Random name and texts — sites on different nodes don't match. Change it in Nodes → Selfsteal → Change placeholder site, no restart
Обновить RemnaPilot: только с GitHub — пункт сразу проверяет и обновляет, без выбора «из файла» (обновление из файла осталось в команде rw --self-update файл)	Update RemnaPilot: GitHub only — the item checks and updates right away, no "from file" choice (updating from a file is still available as rw --self-update file)
Установка ноды через домен: вместо IP панели можно ввести её домен (RemnaPilot сам найдёт IP для firewall), сервер ноды — доменом, и тогда он же предлагается доменом ноды	Node install by domain: the panel's domain can be entered instead of its IP (RemnaPilot finds the IP for the firewall), the node server can be given by domain, and then it is offered as the node domain
Свой сайт	Your own site
СВОЙ САЙТ	YOUR OWN SITE
файл .html, папка или архив .zip / .tar.gz на этом сервере	an .html file, a folder or a .zip / .tar.gz archive on this server
Свой сайт: один файл .html, папка с index.html или архив .zip / .tar.gz с ним (до 20 МБ).	Your own site: one .html file, a folder with index.html or a .zip / .tar.gz archive with it (up to 20 MB).
Только статические файлы: HTML, CSS, JS, картинки — Caddy отдаёт их как есть.	Static files only: HTML, CSS, JS, images — Caddy serves them as is.
Путь на этом сервере	Path on this server
Нет такого файла или папки:	No such file or folder:
Сайт больше 20 МБ	The site is larger than 20 MB
убери из него лишнее (видео, исходники)	remove what's not needed (videos, sources)
Архив .zip не распаковался	The .zip archive didn't unpack
Архив .tar.gz не распаковался	The .tar.gz archive didn't unpack
Нужен .html, папка или архив .zip / .tar.gz	An .html file, a folder or a .zip / .tar.gz archive is needed
В сайте нет index.html	The site has no index.html
главная страница должна называться index.html	the main page must be named index.html
✔ Свой сайт:	✔ Your own site:
файл(ов)	file(s)
ЯЗЫК САЙТА	SITE LANGUAGE
Английский	English
лучше для ноды за границей	better for a node abroad
Язык [1]	Language [1]
русский	Russian
английский	English
Подкаст	Podcast
Цветочная мастерская	Flower studio
Онлайн-школа	Online school
: не получилось	: failed
Переустановить ноду: Установка → Переустановить ноду. Свежий образ и новый контейнер, docker-compose, SECRET_KEY и порт сохраняются — нода остаётся в панели. Здесь или на нодах по SSH, сразу на нескольких	Reinstall node: Install → Reinstall node. A fresh image and a new container; docker-compose, SECRET_KEY and the port are kept — the node stays in the panel. Here or on nodes over SSH, several at once
Папка «Установка» разложена по группам: Установка, Переустановка (панель и нода), Удаление (нода и панель). Номера в полном списке после «Установки» сдвинулись на 1	The "Install" folder is split into groups: Install, Reinstall (panel and node), Removal (node and panel). Numbers in the full list after "Install" moved by 1
Переустановить ноду	Reinstall node
свежий образ, настройки сохранятся	fresh image, settings are kept
ПЕРЕУСТАНОВКА	REINSTALL
Переустановка ноды	Node reinstall
КАКУЮ НОДУ ПЕРЕУСТАНОВИТЬ	WHICH NODE TO REINSTALL
Переустановка ноды: свежий образ и новый контейнер. docker-compose, SECRET_KEY и порт остаются —	Node reinstall: a fresh image and a new container. docker-compose, SECRET_KEY and the port stay —
нода останется в панели, перенастраивать ничего не нужно. Клиенты отключатся примерно на минуту.	the node stays in the panel, nothing to reconfigure. Clients disconnect for about a minute.
Переустановить? [y/N]	Reinstall? [y/N]
: нода переустановлена (	: node reinstalled (
: ноды нет	: no node
: образ не скачался — нода не тронута	: the image didn't download — the node is untouched
: нода не запустилась после переустановки	: the node didn't start after the reinstall
логи: docker logs --tail 30 remnanode	logs: docker logs --tail 30 remnanode
Оставить	Keep
как сейчас	as it is now
Поставить	Install
Веб-сервер [1]	Web server [1]
Веб-сервер панели установлен не по схеме RemnaPilot — оставляю его как есть.	The panel's web server wasn't set up the RemnaPilot way — leaving it as is.
Меняю веб-сервер:	Changing the web server:
Старый	Old
сохранён:	saved:
вернуть прежний: перенеси	to go back: move
обратно в	back to
и запусти docker compose up -d	and run docker compose up -d
✔ Страница подписки подключена к	✔ Subscription page connected to
✔ Закрытый вход в панель перенесён в	✔ Closed panel login moved to
✔ Защита от перебора пароля перенесена в	✔ Password brute-force protection moved to
⚠ Защиту от перебора включи заново: Защита → Защита от перебора пароля	⚠ Turn brute-force protection on again: Protection → Password brute-force protection
сертификат через certbot, продление само	certificate via certbot, renews itself
Нужен домен ноды с A-записью на её IP и свободный порт 80 (	You need a node domain with an A record pointing to its IP and free port 80 (
получает по нему сертификат).	gets the certificate through it).
Ставлю	Installing
с сайтом на	with a site on
нужен порт 80, чтобы получить сертификат	needs port 80 to get a certificate
Открыл 80/tcp в ufw — нужен	Opened 80/tcp in ufw — needed by
для продления сертификата	to renew the certificate
Сертификат домена уже был (Hysteria2) — продление переключил на nginx (webroot), порт 80 больше не нужен свободным	The domain already had a certificate (Hysteria2) — switched its renewal to nginx (webroot), port 80 no longer needs to be free
сайт пока с временным сертификатом; когда A-запись заработает — запусти установку selfsteal ещё раз	the site has a temporary certificate for now; once the A record works, run the selfsteal install again
Переустановить панель: можно сменить веб-сервер — оставить текущий или поставить другой (Nginx ↔ Caddy). Домены, подписка, страница подписки, закрытый вход и защита от перебора переносятся; старый веб-сервер сохраняется в копии	Reinstall panel: the web server can be changed — keep the current one or install the other (Nginx ↔ Caddy). Domains, subscription, the subscription page, closed login and brute-force protection carry over; the old web server is kept in a copy
Selfsteal на Nginx или Caddy на выбор. Nginx: сертификат через certbot, продление и перезагрузка сами, сайт только на 127.0.0.1	Selfsteal on Nginx or Caddy, your choice. Nginx: a certificate via certbot, renewal and reload on their own, the site only on 127.0.0.1
Selfsteal: после установки сайта-заглушки проверка сертификата всегда показывала «не выпущен»	Selfsteal: after installing a placeholder site the certificate check always said "not issued"
Логин:	Login:
Странице подписки нужен свой домен, не домен панели	The subscription page needs its own domain, not the panel's
Создаю администратора панели	Creating the panel administrator
✔ Администратор создан, логин и пароль — в конце установки и в	✔ Administrator created, login and password are shown at the end and saved in
⚠ Администратора создать не удалось (	⚠ Could not create the administrator (
) — создашь при первом входе в панель	) — you will create it on first panel login
Ставлю страницу подписки	Installing the subscription page
⚠ Страница подписки не встала — поставь потом: Установка → Страница подписки	⚠ The subscription page failed — install it later: Install → Subscription page
Сохранено в	Saved in
(только root). Пароль можно сменить в панели.	(root only). You can change the password in the panel.
создай его: Ноды → Готовые профили Xray	create one: Nodes → Ready Xray profiles
проверь, что порт ноды открыт для IP панели	check that the node port is open for the panel IP
Поставлю ноду на другой сервер по SSH и сразу добавлю её в панель — SECRET_KEY копировать не нужно.	I will install the node on another server over SSH and add it to the panel — no need to copy SECRET_KEY.
Сервер ноды (user@IP или домен, по умолчанию root@)	Node server (user@IP or domain, root@ by default)
Домен ноды	Node domain
без домена — по IP)	no domain — by IP)
Имя ноды в панели [	Node name in the panel [
открыт только для панели (	open only to the panel (
Нода в панели	Node is in the panel
Панели на этом сервере ещё нет — сначала поставлю её, потом ноду.	There is no panel on this server yet — I will install it first, then the node.
⚠ Ноды на этом сервере нет — переустановил только панель.	⚠ No node on this server — reinstalled the panel only.
Панель и страница подписки	Panel and subscription page
Установка ноды	Node installation
Добавление ноды в панель	Adding a node to the panel
Переустановка панели и ноды	Panel and node reinstall
Переустановка страницы подписки	Subscription page reinstall
Установка панели и страницы подписки	Installing panel and subscription page
Только панель	Panel only
Remnawave + Nginx или Caddy + HTTPS	Remnawave + Nginx or Caddy + HTTPS
Панель + нода на одном сервере	Panel + node on one server
нет панели — поставлю и её; нода сразу в панели	no panel — installs it too; node goes straight into the panel
Панель + страница подписки	Panel + subscription page
панель, HTTPS и страница подписки сразу	panel, HTTPS and subscription page at once
без панели, SECRET_KEY из панели	without a panel, SECRET_KEY from the panel
Добавить ноду в панель	Add node to panel
ставлю по SSH и сразу добавляю в панель	install over SSH and add to the panel
Переустановить панель + ноду	Reinstall panel + node
обе на этом сервере, данные сохранятся	both on this server, data is kept
Переустановить страницу подписки	Reinstall subscription page
свежий образ и конфиг	fresh image and config
Новые типы установки: Панель + нода на одном сервере (нет панели — поставит и её) · Панель + страница подписки · Только панель · Нода на этом сервере · Добавить ноду в панель · Страница подписки	New install types: Panel + node on one server (installs the panel too if missing) · Panel + subscription page · Panel only · Node on this server · Add node to panel · Subscription page
Добавить ноду в панель: ставит ноду на другой сервер по SSH (IP или домен), сама берёт SECRET_KEY, добавляет ноду в панель с выбранным профилем и ждёт подключения	Add node to panel: installs the node on another server over SSH (IP or domain), takes SECRET_KEY itself, adds the node to the panel with the chosen profile and waits for it to connect
Администратор панели создаётся при установке сам: случайный логин и пароль показываются в конце и сохраняются в /root/remnawave-admin.txt (только root); API-токен для RemnaPilot — тоже сразу	The panel administrator is created during install: a random login and password are shown at the end and saved in /root/remnawave-admin.txt (root only); the API token for RemnaPilot is created right away too
Переустановка: Панель + нода · Панель · Нода · Страница подписки — в группе «Переустановка»	Reinstall: Panel + node · Panel · Node · Subscription page — in the "Reinstall" group
Подсказки «куда нажать» вели на старые названия пунктов (Установить панель, Установка и обновление нод → Удалить ноду)	"Where to click" hints pointed to old item names (Install panel, Node install and update → Delete node)
Удалить панель: оставались API-токен RemnaPilot и файл с паролем админа от удалённой панели	Delete panel: the RemnaPilot API token and the admin password file of the removed panel were left behind
Заменить на другой или свой сайт: Ноды → Selfsteal для Reality → Сменить сайт-заглушку	Switch to another or your own site: Nodes → Selfsteal for Reality → Change placeholder site
ВЕБ-СЕРВЕР НА НОДЕ (SELFSTEAL)	WEB SERVER ON THE NODE (SELFSTEAL)
Свой сайт на домене ноды с настоящим сертификатом — Reality маскируется под него.	Your own site on the node domain with a real certificate — Reality disguises itself as it.
Сайт-заглушка выбирается случайно; заменить на другой или свой можно потом.	The placeholder site is picked at random; you can switch to another or your own later.
Без веб-сервера	No web server
только нода	node only
с сайтом-заглушкой на ноду	with a placeholder site on the node
Установка ноды: веб-сервер Nginx или Caddy на выбор (selfsteal). Сайт-заглушка ставится случайный — заменить на другой или свой: Ноды → Selfsteal для Reality → Сменить сайт-заглушку	Node install: Nginx or Caddy web server of your choice (selfsteal). A random placeholder site is installed — switch to another or your own: Nodes → Selfsteal for Reality → Change placeholder site
Оставить как есть	Keep as is
со случайным сайтом-заглушкой	with a random placeholder site
Убрать веб-сервер	Remove web server
сайт-заглушка удалится	the placeholder site is removed
⚠ Если Reality смотрит на этот сайт (target 127.0.0.1:…), верни в inbound прежний target и serverNames.	⚠ If Reality points to this site (target 127.0.0.1:…), put the previous target and serverNames back in the inbound.
✔ Веб-сервер с сайтом-заглушкой убран	✔ Web server with the placeholder site removed
⚠ Веб-сервер убрать не получилось	⚠ Could not remove the web server
Переустановка ноды: веб-сервер — оставить, сменить на Nginx или Caddy со случайным сайтом-заглушкой или убрать	Node reinstall: web server — keep, switch to Nginx or Caddy with a random placeholder site, or remove
Веб-сервер панели отдаст случайный сайт на домене ноды на 127.0.0.1:	The panel web server will serve a random site on the node domain on 127.0.0.1:
— Reality будет маскироваться под него.	— Reality will disguise itself as it.
Домен ноды для сайта (Enter — без сайта)	Node domain for the site (Enter — no site)
Это домен панели — для сайта нужен домен ноды	This is the panel domain — the site needs the node domain
Сайт-заглушка уже стоит через веб-сервер панели (	The placeholder site is already served by the panel web server (
убрать его: Ноды → Selfsteal для Reality → Удалить	remove it: Nodes → Selfsteal for Reality → Remove
веб-сервер панели (	panel web server (
Ставлю WARP на ноду	Installing WARP on the node
⚠ WARP не встал:	⚠ WARP failed:
поставить позже: Ноды → WARP на ноде	install later: Nodes → WARP on node
Не нашёл docker-compose веб-сервера панели	Panel web server docker-compose not found
ожидал его рядом с	expected it next to
Ставлю сайт-заглушку на	Installing the placeholder site on
через веб-сервер панели (	via the panel web server (
Не получилось добавить каталог сайта в docker-compose веб-сервера	Could not add the site folder to the web server docker-compose
нет строки «volumes:» в	no "volumes:" line in
Веб-сервер не принял сайт-заглушку — вернул как было	The web server rejected the placeholder site — rolled back
пока не выпущен — сайт работает с временным	not issued yet — the site uses a temporary one
⚠ Caddy пока не выпустил сертификат для	⚠ Caddy has not issued a certificate for
— будет пробовать сам (A-запись должна указывать на этот сервер)	yet — it will keep trying (the A record must point to this server)
"] · порт inbound — не 443 (его занимает веб-сервер панели)	"] · inbound port — not 443 (the panel web server uses it)
✔ Сайт-заглушка	✔ Placeholder site
убран из веб-сервера панели	removed from the panel web server
WARP на ноде — ChatGPT, Gemini, Netflix через Cloudflare? [y/N]	WARP on the node — ChatGPT, Gemini, Netflix via Cloudflare? [y/N]
САЙТ-ЗАГЛУШКА (SELFSTEAL)	PLACEHOLDER SITE (SELFSTEAL)
Панель + нода на одном сервере: сайт-заглушка на домене ноды через веб-сервер панели (Nginx или Caddy) на 127.0.0.1:8443, случайный, Reality смотрит на него	Panel + node on one server: placeholder site on the node domain via the panel web server (Nginx or Caddy) on 127.0.0.1:8443, random, Reality points to it
Установка ноды: WARP одним вопросом (да/нет) — ChatGPT, Gemini, Netflix через Cloudflare	Node install: WARP with one question (yes/no) — ChatGPT, Gemini, Netflix via Cloudflare
сайт-заглушка слушает 127.0.0.1:	the placeholder site listens on 127.0.0.1:
освободи порт и запусти ещё раз	free the port and run again
(снаружи не виден)	(not visible from outside)
нужен он, чтобы получить сертификат	needs it to get a certificate
освободи порт 80 на ноде и запусти ещё раз: Ноды → Selfsteal для Reality → Установить	free port 80 on the node and run again: Nodes → Selfsteal for Reality → Install
панель на этом же сервере — сайт может отдавать её веб-сервер: Установка → Панель + нода на одном сервере	the panel is on this server — its web server can serve the site: Install → Panel + node on one server
Домен ноды для сайта-заглушки (Enter — без сайта)	Node domain for the placeholder site (Enter — no site)
Панель на этом же сервере — сайт-заглушку отдаст её веб-сервер на 127.0.0.1:	The panel is on this server — its web server will serve the placeholder site on 127.0.0.1:
Порт 80 занимает docker-контейнер «	Port 80 is used by docker container «
Порт 80 занимает служба «	Port 80 is used by service «
Порт 80 занимает процесс «	Port 80 is used by process «
» — остановить его сам RemnaPilot не может.	» — RemnaPilot cannot stop it by itself.
Это веб-сервер или контейнер Remnawave — его не трогаю.	This is a Remnawave web server or container — leaving it alone.
Остановить «	Stop «
» и продолжить? Он не будет запускаться сам [y/N]	» and continue? It will not start on its own [y/N]
⚠ Не получилось остановить «	⚠ Could not stop «
» остановлен	» stopped
Вернуть:	Restore:
Порт 80 занят — показываю, кем, и предлагаю остановить его (docker-контейнер или службу) прямо из установки	Port 80 busy — shows what holds it and offers to stop it (docker container or service) right from the install
Установка ноды на сервере с панелью: сайт-заглушку отдаёт веб-сервер панели на 127.0.0.1:8443, а не отдельный Caddy или Nginx на порту 80	Node install on the panel server: the placeholder site is served by the panel web server on 127.0.0.1:8443, not a separate Caddy or Nginx on port 80
Проверка домена ноды при установке показывалась дважды	The node domain check was shown twice during install
Сайт-заглушку уже отдаёт веб-сервер панели — оставляю	The panel web server already serves the placeholder site — keeping it
веб-сервер панели	panel web server
), но снаружи не открывается	), but it is not reachable from outside
, а нода —	, but the node is
, закроется само через	, closes by itself in
DNS: у	DNS:
Selfsteal: проверка снаружи	Selfsteal: outside check
Selfsteal: просмотр сайта	Selfsteal: site preview
Xray не поднял inbound Reality на 443: его нет в профиле ноды или нода не подключена к панели	Xray did not start a Reality inbound on 443: it is missing from the node profile or the node is not connected to the panel
root@сервер, затем в браузере https://	root@server, then in the browser https://
ufw allow 443/tcp; проверь firewall в панели хостера	ufw allow 443/tcp; check the firewall in your hosting panel
», а сайт-заглушка — «	», while the placeholder site is «
Веб-сервер не принял настройку — вернул как было	The web server rejected the setting — rolled back
Выбери одну ноду	Pick one node
Доступно только с	Available only from
Закрыть просмотр	Close preview
Закрыть раньше: Ноды → Selfsteal для Reality → Посмотреть сайт → Закрыть просмотр.	Close earlier: Nodes → Selfsteal for Reality → View site → Close preview.
Закрыть сам через, минут [60] (0 — пока не закрою)	Close automatically after, minutes [60] (0 — until I close it)
Захожу на https://	Opening https://
КАКУЮ НОДУ ПРОВЕРИТЬ	WHICH NODE TO CHECK
НА КАКОЙ НОДЕ ОТКРЫТЬ ПРОСМОТР	WHICH NODE TO OPEN THE PREVIEW ON
На	On
Не получилось закрыть	Could not close
Не получилось открыть просмотр	Could not open the preview
Открою отдельный порт, чтобы посмотреть сайт в браузере. Порт будет доступен только с твоего IP.	I will open a separate port to view the site in a browser. The port will be reachable only from your IP.
Открыть заново (другой порт или IP)	Reopen (another port or IP)
ПРОВЕРКА «СНАРУЖИ»	OUTSIDE CHECK
Порт 443 на ноде никто не слушает	Nothing listens on port 443 on the node
Порт 443 открыт, но сертификат не для	Port 443 is open, but the certificate is not for
Порт для просмотра [8444]	Preview port [8444]
Посмотреть сайт	View site
Посмотреть сайт в браузере: Ноды → Selfsteal для Reality → Посмотреть сайт (порт только для тебя)	View the site in a browser: Nodes → Selfsteal for Reality → View site (port only for you)
Проверить снаружи	Check from outside
Проверяю с этого же сервера по внешнему IP — честнее проверить с другого сервера (через панель).	Checking from this server via its public IP — a check from another server (via the panel) is more reliable.
Просмотр уже открыт: https://	Preview is already open: https://
Сайт не открылся (curl	The site did not open (curl
Сайт отдаёт веб-сервер панели — отдельный порт для него не открываю	The site is served by the panel web server — no separate port for it
Сайт-заглушка слушает только 127.0.0.1:	The placeholder site listens only on 127.0.0.1:
Твой IP	Your IP
больше не открыт	is no longer open
быстро: Ноды → Готовые профили Xray → Reality (SNI	quick: Nodes → Ready Xray profiles → Reality (SNI
добавь A-запись	add an A record
его закрывает firewall на ноде или у хостера	a firewall on the node or at the hoster blocks it
на 443 не Reality с target 127.0.0.1:	port 443 is not Reality with target 127.0.0.1:
нет A-записи	has no A record
отдельный порт, открыт только для твоего IP	separate port, open only for your IP
открывает сайт-заглушку	opens the placeholder site
открывается ли https://домен, как в браузере	does https://domain open, like in a browser
панель → Ноды: нода онлайн?	panel → Nodes: is the node online?
посмотри через SSH-туннель: ssh -L	view it via an SSH tunnel: ssh -L
поставить: Ноды → Selfsteal для Reality → Установить	install: Nodes → Selfsteal for Reality → Install
проверь A-запись (за Cloudflare-прокси Reality не работает — оранжевое облако выключи)	check the A record (Reality does not work behind the Cloudflare proxy — turn off the orange cloud)
проверь inbound Reality на 443 и что нода онлайн	check the Reality inbound on 443 and that the node is online
проверь target в inbound Reality: 127.0.0.1:	check target in the Reality inbound: 127.0.0.1:
профиль ноды: VLESS Reality, порт 443, target 127.0.0.1:	node profile: VLESS Reality, port 443, target 127.0.0.1:
профиль ноды: target 127.0.0.1:	node profile: target 127.0.0.1:
так же, как браузер: через DNS, порт 443 и проверку сертификата.	the way a browser does: via DNS, port 443 and certificate check.
— для всех остальных порт закрыт.	— the port is closed for everyone else.
— или в serverNames нет	— or serverNames lacks
— снаружи его видно лишь через Reality на 443.	— from outside it is visible only through Reality on 443.
— только для	— only for
закроется в	closes at
⚠ Открывается другая страница: «	⚠ A different page opens: «
⚠ После перезагрузки ноды ограничение по IP пропадёт — закрой просмотр, когда посмотришь.	⚠ After a node reboot the IP restriction is lost — close the preview when you are done.
✔ Всё как у браузера: https://	✔ Same as in a browser: https://
✔ Открывается твой сайт-заглушка: «	✔ Your placeholder site opens: «
✔ Открыто: https://	✔ Open: https://
✔ Порт 443 отвечает, сертификат настоящий (браузер не ругается)	✔ Port 443 responds, the certificate is real (no browser warning)
✔ Просмотр закрыт, порт	✔ Preview closed, port
Проверить ещё раз, когда поправишь: Ноды → Selfsteal для Reality → Проверить снаружи	Check again once fixed: Nodes → Selfsteal for Reality → Check from outside
Selfsteal: проверка «сайт открывается снаружи» — как браузер: DNS, порт 443, сертификат и та же страница; при ошибке — что именно поправить. Запускается и сама после установки selfsteal	Selfsteal: "site opens from outside" check — like a browser: DNS, port 443, certificate and the same page; on error — what exactly to fix. Also runs by itself after selfsteal install
Selfsteal: «Посмотреть сайт» — отдельный порт только для твоего IP, закрывается сам через заданное время	Selfsteal: "View site" — a separate port only for your IP, closes by itself after the set time
(для сравнения)	(for comparison)
(код из 2 букв)	(2-letter code)
Страна ноды	Node country
, в панели не меняю. Поменяй A-запись:	, not changing it in the panel. Update the A record:
не определил (	not detected (
: адрес	: address
: бэкап не получился	: backup failed
: не скачал бэкап	: could not download the backup
: после переноса поменяй его A-запись на	: after the move, point its A record to
SSH старого сервера (user@IP; Enter — старый недоступен, поставлю ноду заново)	Old server SSH (user@IP; Enter — old server is down, install the node from scratch)
SSH-порт нового [22]	New server SSH port [22]
SSH-порт старого [22]	Old server SSH port [22]
Xray не слушает ни одного порта	Xray is not listening on any port
Xray стартует, когда панель пришлёт конфиг: нода должна быть онлайн и с профилем	Xray starts when the panel sends a config: the node must be online and have a profile
check-host.net недоступен	check-host.net is unavailable
firewall выключен — порты открыты	firewall is off — ports are open
· онлайн:	· online:
» не подключена	» is not connected
» онлайн	» is online
Адрес в панели	Address in the panel
Адрес ноды — домен	The node address is a domain
БЭКАП КАКОЙ НОДЫ	BACK UP WHICH NODE
Блокировка у части провайдеров или сеть нестабильна — проверь ещё раз через несколько минут.	Blocked by some providers or the network is unstable — check again in a few minutes.
Бэкап нод	Node backup
Бэкап со старого сервера	Backup from the old server
Бэкапов нет	No backups
В бэкап входит: docker-compose и .env ноды (SECRET_KEY, порт), selfsteal с сайтом и сертификатом,	The backup includes: the node docker-compose and .env (SECRET_KEY, port), selfsteal with its site and certificate,
В панели нет нод.	There are no nodes in the panel.
Восстановить на сервер	Restore to a server
Восстановление ноды	Node restore
Выбрать существующий профиль	Pick an existing profile
Диагностика ноды	Node diagnostics
Домен ноды для сайта-заглушки (A-запись на	Node domain for the placeholder site (A record to
Доступна ли нода из РФ	Is the node reachable from Russia
Доступность из РФ	Reachability from Russia
Если нода переехала на новый IP — поменяй адрес в панели или A-запись домена (Ноды → Перенос ноды сделает это сам).	If the node moved to a new IP — change the address in the panel or the domain A record (Nodes → Move node does it for you).
Жду подключения	Waiting for the connection
Из России не подключается, из Европы — да	Does not connect from Russia, but does from Europe
Итог: всё в порядке	Result: all good
Итог: проблем —	Result: problems —
Итог: работает, предупреждений —	Result: working, warnings —
КАКОЙ БЭКАП	WHICH BACKUP
КАКУЮ НОДУ ПЕРЕНЕСТИ	WHICH NODE TO MOVE
Куда: user@IP или домен нового сервера (Enter — этот сервер)	Where to: user@IP or domain of the new server (Enter — this server)
Не подключается ни из России, ни из Европы	Does not connect from Russia or from Europe
Не подключился	Could not connect
Не получилось создать ключ Reality	Could not create a Reality key
Не собрал профиль	Could not build the profile
Не узнал IP нового сервера	Could not resolve the new server IP
Не узнал IP ноды	Could not get the node IP
Новый Reality под сайт-заглушку	New Reality for the placeholder site
Новый сервер (user@IP или домен)	New server (user@IP or domain)
Нода восстановлена	Node restored
Нода на новом сервере	Node on the new server
Нода не запустилась на новом сервере	The node did not start on the new server
Нода перенесена	Node moved
Ноды → Диагностика ноды	Nodes → Node diagnostics
Определить заново страну всех нод, а не только без флага? [y/N]	Detect the country again for all nodes, not only those without a flag? [y/N]
Остановить ноду и selfsteal на старом сервере? Файлы останутся [y/N]	Stop the node and selfsteal on the old server? Files are kept [y/N]
ПРОФИЛЬ ДЛЯ НОДЫ	PROFILE FOR THE NODE
Перенесу ноду на новый сервер: те же настройки, selfsteal и сертификаты, адрес в панели поменяю сам.	I will move the node to a new server: same settings, selfsteal and certificates, and update the address in the panel.
Перенос ноды	Node move
Перенос ноды на другой сервер	Move node to another server
Проверю, открывается ли нода из России: TCP-подключение к порту с узлов check-host.net	I will check whether the node is reachable from Russia: a TCP connection to the port from check-host.net nodes
СТРАНЫ НОД	NODE COUNTRIES
Сервер → Время (включит синхронизацию)	Server → Time (turns on sync)
Сервер → Очистка	Server → Cleanup
Страны нод	Node countries
У check-host.net сейчас нет узлов в России	check-host.net has no nodes in Russia right now
Удалить старые	Delete old ones
Это проверка TCP: блокировку по протоколу (DPI) она не видит — окончательно проверь клиентом из РФ.	This is a TCP check: it does not see protocol-level (DPI) blocking — confirm with a client in Russia.
в нескольких городах РФ и для сравнения — из Европы.	in several Russian cities and, for comparison, from Europe.
в панели нет ноды с адресом	no node in the panel with address
время не синхронизировано (Reality чувствителен к часам)	time is not synced (Reality is sensitive to the clock)
время синхронизировано	time is synced
всё сразу: Xray, сайт, firewall, время	everything at once: Xray, site, firewall, time
диск занят на	disk used:
жду результаты (до 30 сек)…	waiting for results (up to 30 s)…
закрыт или Xray на нём не слушает	is closed or Xray is not listening on it
контейнера remnanode нет	no remnanode container
логи: docker logs --tail 50 remnanode · переустановить: Установка → Переустановить ноду	logs: docker logs --tail 50 remnanode · reinstall: Install → Reinstall node
любая нода · IP и домен · вывод	any node · IP and domain · verdict
на этот или новый сервер по SSH	to this or a new server over SSH
настройки, сайт, адрес в панели	settings, site, address in the panel
нет каталога ноды в бэкапе	no node folder in the backup
нода и selfsteal · восстановление	node and selfsteal · restore
одной ноды или всех	one node or all
оставить по 3 последних на ноду	keep the last 3 per node
открывается (	opens (
открылось,	opened,
открыт в firewall ноды	opened in the node firewall
панель не достучится до ноды — перезапусти: cd /opt/remnanode && docker compose up -d	the panel cannot reach the node — restart it: cd /opt/remnanode && docker compose up -d
бэкапов пока нет	no backups yet
порт 443, ключи, сквады и хост — сам (рекомендуется)	port 443, keys, squads and host — automatically (recommended)
поставь ноду: Установка → Нода на этом сервере	install a node: Install → Node on this server
похоже, IP ноды заблокирован в РФ (ТСПУ)	looks like the node IP is blocked in Russia (TSPU)
проверок)	checks)
проверь, что порт ноды открыт для IP панели, и логи ноды	check that the node port is open for the panel IP, and the node logs
работает, перезапусков:	running, restarts:
сайт-заглушка не отвечает на 127.0.0.1:	the placeholder site does not respond on 127.0.0.1:
свободно памяти:	free memory:
сертификат выпускается через порт 80: проверь A-запись и порт 80, затем Selfsteal → Установить	the certificate is issued via port 80: check the A record and port 80, then Selfsteal → Install
сертификат сайта временный (самоподписанный)	the site certificate is temporary (self-signed)
сертификат сайта ещё	site certificate valid for
сертификат сайта истекает через	site certificate expires in
сертификаты Let's Encrypt (Hysteria2), правила firewall и отметка про WARP. Хранится здесь:	Let's Encrypt certificates (Hysteria2), firewall rules and a WARP flag. Stored here:
смени IP у хостера или перенеси ноду: Ноды → Перенос ноды на другой сервер	change the IP at your hoster or move the node: Nodes → Move node to another server
сначала: Сделать бэкап	first: Make a backup
флаги в панели по IP	flags in the panel by IP
— проверь A-запись	— check the A record
→ сайт 127.0.0.1:	→ site 127.0.0.1:
⚠ Адрес не поменялся:	⚠ The address was not changed:
⚠ Из России — частично:	⚠ From Russia — partially:
⚠ Пока не подключилась	⚠ Not connected yet
⚠ Сайт-заглушка или профиль не получились — выбери профиль для ноды сам	⚠ The placeholder site or profile failed — pick a profile for the node yourself
⚠ Старый сервер не ответил	⚠ The old server did not respond
⚠ Старый сервер не отдал бэкап — поставлю ноду заново	⚠ The old server did not return a backup — installing the node from scratch
✔ Inbound добавлен в сквады (	✔ Inbound added to squads (
✔ Selfsteal восстановлен вместе с сайтом и сертификатом	✔ Selfsteal restored with its site and certificate
✔ В панели:	✔ In the panel:
✔ Из России порт	✔ From Russia port
✔ Менять нечего	✔ Nothing to change
✔ На старом сервере остановлено	✔ Stopped on the old server
✔ Нода запущена (те же compose, SECRET_KEY и порт)	✔ Node started (same compose, SECRET_KEY and port)
✔ Нода онлайн на новом сервере	✔ The node is online on the new server
✔ Нода установлена заново (порт	✔ Node reinstalled from scratch (port
✔ Удалено:	✔ Deleted:
✔ Хост	✔ Host
✔ Хост для клиентов:	✔ Client host:
ОБСЛУЖИВАНИЕ	MAINTENANCE
Сервер → Очистка диска	Server → Disk cleanup
Reality настрою дальше: новый профиль под этот сайт	I will set up Reality next: a new profile for this site
✖ check-host.net недоступен — проверка из РФ невозможна	✖ check-host.net is unavailable — the check from Russia is not possible
Добавить ноду в панель с сайтом-заглушкой: сам создаёт профиль VLESS Reality на 443 (target — сайт, SNI — домен ноды), добавляет его в сквады, создаёт хост для клиентов и открывает 443 — настраивать в панели ничего не нужно	Add node to panel with a placeholder site: creates a VLESS Reality profile on 443 (target — the site, SNI — the node domain), adds it to squads, creates a client host and opens 443 — nothing to set up in the panel
Диагностика ноды: Xray и порты, сайт-заглушка и сертификат, firewall, время, диск, память, WARP, что видит панель и проверка «снаружи» — с подсказкой, что поправить	Node diagnostics: Xray and ports, placeholder site and certificate, firewall, time, disk, memory, WARP, what the panel sees and the outside check — with hints on what to fix
Доступна ли нода из РФ: TCP-проверка IP и домена из городов России и для сравнения из Европы, с выводом — заблокирован IP или закрыт порт	Is the node reachable from Russia: TCP check of IP and domain from Russian cities and, for comparison, Europe, with a verdict — IP blocked or port closed
Страна ноды по IP: флаг при добавлении ноды и «Страны нод» — проставить флаги всем нодам	Node country by IP: flag when adding a node and "Node countries" — set flags for all nodes
Бэкап нод: compose и .env ноды, selfsteal с сайтом и сертификатом, Let's Encrypt, правила firewall, WARP — и восстановление на этот или новый сервер	Node backup: node compose and .env, selfsteal with site and certificate, Let's Encrypt, firewall rules, WARP — and restore to this or a new server
Перенос ноды на другой сервер: бэкап со старого, восстановление на новом, адрес ноды и хостов в панели меняется сам, старый можно остановить	Move node to another server: backup from the old one, restore on the new one, node and host addresses in the panel are updated, the old one can be stopped
Сайты-заглушки стали «живыми»: у каждого 4 страницы (главная и три раздела с настоящими адресами вроде /menu/), меню, кнопки и карточки ведут на страницы сайта, «Написать письмо» — на почту домена ноды	Placeholder sites are now "alive": each has 4 pages (home and three sections with real URLs like /menu/); the menu, buttons and cards lead to site pages, and "Send an email" goes to the node domain mailbox
Кулинарный блог	Cooking blog
Книжный блог	Book blog
Музыкант	Musician
Блог о саде	Gardening blog
Беговой блог	Running blog
Пекарня	Bakery
Ресторан	Restaurant
Гостевой дом	Guesthouse
Барбершоп	Barbershop
Ремонт техники	Device repair
Автосервис	Car service
Юридическое бюро	Law firm
Агентство недвижимости	Real estate agency
Репетитор	Tutor
Студия йоги	Yoga studio
Фитнес-клуб	Fitness club
Стоматология	Dental clinic
Ветклиника	Vet clinic
Архитектурное бюро	Architecture studio
Онлайн-сервис для бизнеса	Online service for business
Инди-игра	Indie game
Магазин керамики	Ceramics shop
Email-рассылка	Email newsletter
Конференция	Conference
Благотворительный фонд	Charity
ЕДА И ОТДЫХ	FOOD & STAYS
УСЛУГИ	SERVICES
ЗДОРОВЬЕ И СПОРТ	HEALTH & SPORT
СТУДИИ И ОБУЧЕНИЕ	STUDIOS & LEARNING
Ещё 25 сайтов-заглушек — теперь их 37: кулинарный, книжный и беговой блоги, музыкант, сад, пекарня, ресторан, гостевой дом, барбершоп, ремонт техники, автосервис, юрист, недвижимость, репетитор, йога, фитнес, стоматология, ветклиника, архитекторы, онлайн-сервис, инди-игра, магазин керамики, рассылка, конференция, фонд. Список разбит на 7 групп	25 more placeholder sites — 37 in total: cooking, book and running blogs, musician, garden, bakery, restaurant, guesthouse, barbershop, device repair, car service, law firm, real estate, tutor, yoga, fitness, dentist, vet, architects, online service, indie game, ceramics shop, newsletter, conference, charity. The list is split into 7 groups
У всех сайтов-заглушек живая иконка рядом с названием: значок в цвете сайта покачивается и мягко пульсирует, при наведении — подмигивает; во вкладке браузера — такой же значок (favicon). Свой для каждого вида сайта	Every placeholder site has a live icon next to its name: a badge in the site colour gently sways and pulses, and wiggles on hover; the browser tab shows the same badge (favicon). Unique for each kind of site
__RP_EN_END__
