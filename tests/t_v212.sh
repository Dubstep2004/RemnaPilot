# v2.12: удаление в папке «Установка», обновление только с GitHub, сайты-заглушки для selfsteal
source "$(dirname "$0")/lib.sh"
F=$(funcs)
run() { bash -c 'source "'"$F"'"; C_WARN= C_ACC= C0= C_MUT= C_OK= C_ERR= CB= C_LINE=; '"$1" 2>&1 | nocolor; }

o=$(run 'echo "${MENU_SECTIONS[0]}"')
out_has "«Установка»: группа «Удаление» — нода и панель" "@УДАЛЕНИЕ 53 39" "$o"
o=$(run 'echo "${MENU_SECTIONS[6]}"')
check "в «Прочем» из удаления только RemnaPilot" 'grep -q "@УДАЛЕНИЕ 35\"\?$" <<< "$o" && ! grep -qw 39 <<< "${o##*@УДАЛЕНИЕ}"'
o=$(run 'item_info 53'); out_has "пункт «Удалить ноду»" "Удалить ноду" "$o"

o=$(run 'rp_remote_version() { echo 9.9; }; self_update_online() { echo ONLINE; }; run_action() { shift; "$@"; }; self_update_menu')
out_has "обновление сразу с GitHub" "ONLINE" "$o"
check "…без пункта «из файла»" '! grep -q "из файла" <<< "$o"'

for k in blog portfolio photo podcast cafe flowers studio school app docs soon nginx; do for lg in en ru; do
  h=$(run "SS_LANG=$lg ss_html $k node.example.com")
  check "сайт «$k» ($lg): HTML без форм и полей пароля" 'grep -q "</html>" <<< "$h" && ! grep -qiE "<form|<input|password" <<< "$h"'
done; done
h=$(run 'SS_LANG=ru ss_html cafe x.example.com'); check "русская версия на русском" 'grep -q "Свежеобжаренный кофе" <<< "$h" && grep -q "lang=\"ru\"" <<< "$h"'
h=$(run 'SS_LANG=en ss_html cafe x.example.com'); check "английская — на английском" 'grep -q "Freshly roasted coffee" <<< "$h" && python3 -c "import sys,re; sys.exit(1 if re.search(\"[А-Яа-яЁё]\", sys.stdin.read()) else 0)" <<< "$h"'
a=$(for i in 1 2 3 4 5 6 7 8; do run 'ss_html cafe x.example.com' | grep -o "<title>[^<]*"; done | sort -u | wc -l)
check "названия выбираются случайно (разные сайты у разных нод)" '[ "$a" -ge 2 ]'
o=$(printf '5\n2\n' | run 'ss_pick_kind && echo "KIND=$SS_KIND LANG=$SS_LANG"'); out_has "выбор из списка: 5 — кофейня, 2 — русский" "KIND=cafe LANG=ru" "$o"
o2=$(printf '1\n\n' | run 'ss_pick_kind && echo "LANG=$SS_LANG"'); out_has "язык по умолчанию — английский" "LANG=en" "$o2"
o2=$(printf '12\n' | run 'ss_pick_kind && echo "KIND=$SS_KIND LANG=$SS_LANG"'); out_has "nginx — без вопроса о языке" "KIND=nginx LANG=en" "$o2"
out_has "список разбит по типам" "ЛИЧНЫЕ САЙТЫ" "$o"
o=$(printf '\n\n' | run 'ss_pick_kind && echo "KIND=$SS_KIND"')
check "Enter — случайный настоящий сайт (не «скоро» и не nginx)" 'grep -qE "KIND=(blog|portfolio|photo|podcast|cafe|flowers|studio|school|app|docs)$" <<< "$o"'
o=$(printf '0\n' | run 'ss_pick_kind; echo "rc=$?"'); out_has "0 — отмена" "rc=1" "$o"
s=$(run 'SS_DIR="'"$T"'/ss"; ss_site_script node.example.com studio')
check "скрипт записи сайта без ошибок" 'bash -n <<< "$s"'
o=$(bash <<< "$s"); out_has "сайт записан" "RP:SITE_OK" "$o"
check "…это IT-студия" 'grep -q "software development" "$T/ss/html/index.html"'
# свой сайт: .html, .zip с папкой внутри, папка без index.html
echo '<html><body>MY OWN SITE</body></html>' > "$T/my.html"
o=$(printf '13\n%s\n' "$T/my.html" | run 'ss_pick_kind && echo "KIND=$SS_KIND" && SS_DIR="'"$T"'/ss2" && bash <<< "$(ss_site_script n.example.com custom)"')
out_has "свой сайт из .html" "KIND=custom" "$o"; out_has "…записан" "RP:SITE_OK" "$o"
check "…это мой index.html" 'grep -q "MY OWN SITE" "$T/ss2/html/index.html"'
mkdir -p "$T/zs/site/css"; echo '<html>ZIPPED</html>' > "$T/zs/site/index.html"; echo 'body{}' > "$T/zs/site/css/a.css"
(cd "$T/zs" && python3 -c 'import zipfile,os; z=zipfile.ZipFile("s.zip","w"); [z.write(os.path.join(r,f)) for r,_,fs in os.walk("site") for f in fs]')
o=$(printf '13\n%s\n' "$T/zs/s.zip" | run 'ss_pick_kind && SS_DIR="'"$T"'/ss3" && bash <<< "$(ss_site_script n.example.com custom)"')
check "свой сайт из .zip (папка внутри архива, с css)" 'grep -q ZIPPED "$T/ss3/html/index.html" && [ -f "$T/ss3/html/css/a.css" ]'
mkdir -p "$T/noidx"; echo x > "$T/noidx/a.html"
o=$(printf '13\n%s\n' "$T/noidx" | run 'ss_pick_kind; echo "rc=$?"'); out_has "без index.html — понятная ошибка" "В сайте нет index.html" "$o"
o=$(SS_DIR="$T/ss3"; run 'SS_DIR="'"$T"'/ss3"; bash <<< "$(SS_LANG=en ss_site_script n.example.com soon)"'); check "смена на шаблон убирает файлы своего сайта" '[ ! -e "$T/ss3/html/css/a.css" ] && grep -q "check back soon" "$T/ss3/html/index.html"'

# установка через домен: домен панели → IP для firewall, сервер ноды доменом → он же домен ноды
o=$(printf '2222\nAAAAAAAAAAAAAAAAAAAAAAAAAAAA\npanel.example.com\n\n' | run 'ip_of() { echo 198.51.100.7; }; NP_DOMAIN_DEF=node1.example.com; ask_node_params; echo "PANEL=$NP_PANEL DOM=$NP_DOMAIN"')
out_has "домен панели превращён в IP" "PANEL=198.51.100.7" "$o"
out_has "домен ноды по умолчанию — домен сервера" "DOM=node1.example.com" "$o"
o=$(printf '2222\nAAAAAAAAAAAAAAAAAAAAAAAAAAAA\nnope.invalid\n' | run 'ip_of() { :; }; ask_node_params; echo "rc=$?"')
out_has "домен панели не находится — понятная ошибка" "не найден в DNS" "$o"
# v2.13: переустановка ноды
o=$(run 'echo "${MENU_SECTIONS[0]}"'); out_has "«Установка»: группа «Переустановка» — панель и нода" "@ПЕРЕУСТАНОВКА 58 43 54 59" "$o"
mkdir -p "$T/rn"; printf 'services:\n  remnanode:\n    image: remnawave/node:latest\n' > "$T/rn/docker-compose.yml"
printf '#!/bin/sh\necho "docker $*" >> "%s/dcalls"\ncase "$*" in inspect*) echo running;; esac\nexit 0\n' "$T" > "$T/bin/docker" 2>/dev/null || { mkdir -p "$T/bin"; printf '#!/bin/sh\necho "docker $*" >> "%s/dcalls"\ncase "$*" in inspect*) echo running;; esac\nexit 0\n' "$T" > "$T/bin/docker"; }
chmod +x "$T/bin/docker"
s=$(run 'node_reinstall_script' | sed "s|for x in /opt/remnanode|for x in $T/rn|")
check "скрипт переустановки ноды без ошибок" 'bash -n <<< "$s"'
o=$(PATH="$T/bin:$PATH" bash <<< "$s" 2>&1); out_has "нода переустановлена" "RP:REINSTALLED $T/rn" "$o"
check "порядок: сначала скачать образ, потом пересоздать" '[ "$(grep -n "compose -f docker-compose.yml pull" "$T/dcalls" | cut -d: -f1)" -lt "$(grep -n "down --rmi all" "$T/dcalls" | cut -d: -f1)" ]'
check "compose сохранён в копию" '[ -f "$T/rn/docker-compose.yml.bak-reinstall" ]'
finish
