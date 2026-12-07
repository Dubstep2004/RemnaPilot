#!/usr/bin/env bash
# v2.19: «живые» сайты-заглушки — несколько страниц, рабочие ссылки и кнопки
source "$(dirname "$0")/lib.sh"
F=$(funcs)
run() { bash -c 'source "'"$F"'"; '"$1" 2>&1 | nocolor; }
for k in blog portfolio photo podcast cafe flowers studio school app docs recipes books music garden running bakery restaurant hotel barber repair autoservice lawyer realty tutor yoga fitness dental vet architect saas game shop newsletter conference charity; do for lg in ru en; do
  d="$T/$k-$lg"; run "SS_LANG=$lg ss_site $k node.example.com $d" >/dev/null
  r=$(D="$d" LG="$lg" python3 - <<'PY'
import re,os,glob
d=os.environ["D"]; bad=[]; pages=glob.glob(d+"/**/index.html",recursive=True)
if len(pages)<4: bad.append("страниц %d"%len(pages))
for f in pages:
    h=open(f).read()
    if "</html>" not in h: bad.append("обрезана "+f)
    for href in re.findall(r'href="([^"]+)"',h):
        if href.startswith("/"):
            if not os.path.exists(d+href+("index.html" if href.endswith("/") else "")): bad.append("битая ссылка "+href)
        elif not href.startswith("mailto:"): bad.append("ссылка "+href)
    if re.search(r'<form|<input|password|href="#"',h,re.I): bad.append("форма/пустая ссылка "+f)
    if os.environ["LG"]=="en" and re.search("[А-Яа-яЁё]",h): bad.append("кириллица "+f)
print("; ".join(sorted(set(bad))) or "OK")
PY
)
  check "сайт «$k» ($lg): 4 страницы, все ссылки и кнопки ведут на страницы или почту" '[[ "$r" == OK ]]' || echo "      $r"
done; done
d="$T/cafe-ru"
check "кнопки на главной: раздел и контакты" 'grep -q "class=\"btn\" href=\"/menu/\"" "$d/index.html" && grep -q "class=\"btn ghost\" href=\"/find-us/\"" "$d/index.html"'
check "карточки на главной — ссылки" 'grep -q "<a class=\"card\" href=\"/menu/\"" "$d/index.html"'
check "текущий раздел подсвечен" 'grep -q "class=\"on\" href=\"/hours/\"" "$d/hours/index.html"'
check "почта на домене ноды" 'grep -q "mailto:hello@node.example.com" "$d/find-us/index.html"'
for k in soon nginx; do run "ss_site $k n.example.com $T/$k" >/dev/null; check "«$k» — одна страница" '[[ -s "$T/$k/index.html" && $(find "$T/$k" -name index.html | wc -l) == 1 ]]'; done
check "«скоро открытие» — с иконкой" '[[ -s "$T/soon/favicon.svg" ]]'
for k in blog portfolio photo podcast cafe flowers studio school app docs recipes books music garden running bakery restaurant hotel barber repair autoservice lawyer realty tutor yoga fitness dental vet architect saas game shop newsletter conference charity; do
  e=$(run "ss_kind_emoji $k"); f="$T/$k-en/favicon.svg"
  check "иконка «$k»: $e во вкладке и в шапке" '[[ "$e" != "✦" ]] && grep -q "<svg" "$f" && grep -qF "$e" "$f" && grep -q "rel=\"icon\" href=\"/favicon.svg\"" "$T/$k-en/index.html" && grep -qF "<span class=\"ico\">$e</span>" "$T/$k-en/${k:+index.html}"'
done
u=$(for k in blog portfolio photo podcast cafe flowers studio school app docs recipes books music garden running bakery restaurant hotel barber repair autoservice lawyer realty tutor yoga fitness dental vet architect saas game shop newsletter conference charity; do bash -c "source $F; ss_kind_emoji $k"; done | LC_ALL=C sort -u | wc -l)
check "у каждого вида сайта своя иконка ($u из 35)" '[[ "$u" == 35 ]]'
h=$(run 'SS_LANG=en ss_html cafe x.example.com'); check "ss_html отдаёт главную (совместимость)" 'grep -q "Freshly roasted coffee" <<< "$h"'
s=$(run 'SS_DIR=/opt/selfsteal; ss_site_script n.example.com cafe'); check "на ноду уходит весь сайт архивом" 'grep -q "tar -xzf - -C /opt/selfsteal/html" <<< "$s" && [[ $(sed -n "s/.*printf .%s. .\([A-Za-z0-9+\/=]*\). | base64.*/\1/p" <<< "$s" | base64 -d | tar -tzf - | grep -c index.html) -ge 4 ]]'
o=$(printf '0\n' | run 'ss_pick_kind'); n=$(grep -cE "^ +[1-9][0-9]* " <<< "$o")
check "в списке 37 готовых сайтов и «свой» ($n)" '[[ "$n" == 38 ]]'
for g in "ЛИЧНЫЕ САЙТЫ" "ЕДА И ОТДЫХ" "УСЛУГИ" "ЗДОРОВЬЕ И СПОРТ" "СТУДИИ И ОБУЧЕНИЕ" "ПРОДУКТЫ" "ПРОСТЫЕ"; do out_has "группа «$g»" "$g" "$o"; done
o=$(printf '22\n2\n' | run 'ss_pick_kind && echo "KIND=$SS_KIND"'); out_has "22 — фитнес-клуб" "KIND=fitness" "$o"
o=$(run 'for k in recipes bakery barber yoga architect saas charity; do echo "$k=$(ss_kind_name $k)"; done'); check "у новых сайтов есть названия в списке" '! grep -q "=$" <<< "$o"'
a=$(for i in 1 2 3 4 5 6; do run 'SS_LANG=en ss_html hotel x.example.com' | grep -o "<title>[^<]*"; done | sort -u | wc -l)
check "у новых сайтов названия тоже случайные" '[ "$a" -ge 2 ]'
o=$(run 'SS_LANG=en ss_site saas x.example.com '"$T"'/saas; cat '"$T"'/saas/index.html'); check "{N} заменяется названием" '! grep -q "{N}" <<< "$o" && grep -qE "<h1>(Ledgerly|Clientbase|Shiftly|Orderdesk) — " <<< "$o"'
h=$(cat "$T/cafe-en/index.html"); check "иконка живая: покачивание, пульс, реакция на наведение" 'grep -q "animation:bob" <<< "$h" && grep -q "animation:ring" <<< "$h" && grep -q "@keyframes wiggle" <<< "$h"'
check "…и не двигается, если в системе отключена анимация" 'grep -q "prefers-reduced-motion:reduce" <<< "$h"'
check "favicon анимирован и это правильный SVG" 'grep -q "<animateTransform" "$T/cafe-en/favicon.svg" && python3 -c "import xml.dom.minidom,sys; xml.dom.minidom.parse(sys.argv[1])" "$T/cafe-en/favicon.svg"'
finish
