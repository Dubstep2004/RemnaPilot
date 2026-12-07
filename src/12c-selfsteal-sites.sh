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
