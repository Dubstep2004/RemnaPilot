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

for k in blog portfolio photo cafe studio app docs soon nginx; do
  h=$(run "ss_html $k node.example.com")
  check "сайт «$k»: HTML без форм и полей пароля" 'grep -q "</html>" <<< "$h" && ! grep -qiE "<form|<input|password" <<< "$h"'
done
a=$(for i in 1 2 3 4 5 6 7 8; do run 'ss_html cafe x.example.com' | grep -o "<title>[^<]*"; done | sort -u | wc -l)
check "названия выбираются случайно (разные сайты у разных нод)" '[ "$a" -ge 2 ]'
o=$(printf '4\n' | run 'ss_pick_kind && echo "KIND=$SS_KIND"'); out_has "выбор из списка: 4 — кофейня" "KIND=cafe" "$o"
out_has "список разбит по типам" "ЛИЧНЫЕ САЙТЫ" "$o"
o=$(printf '\n' | run 'ss_pick_kind && echo "KIND=$SS_KIND"')
check "Enter — случайный настоящий сайт (не «скоро» и не nginx)" 'grep -qE "KIND=(blog|portfolio|photo|cafe|studio|app|docs)$" <<< "$o"'
o=$(printf '0\n' | run 'ss_pick_kind; echo "rc=$?"'); out_has "0 — отмена" "rc=1" "$o"
s=$(run 'SS_DIR="'"$T"'/ss"; ss_site_script node.example.com studio')
check "скрипт записи сайта без ошибок" 'bash -n <<< "$s"'
o=$(bash <<< "$s"); out_has "сайт записан" "RP:SITE_OK" "$o"
check "…это IT-студия" 'grep -q "software development" "$T/ss/html/index.html"'
# установка через домен: домен панели → IP для firewall, сервер ноды доменом → он же домен ноды
o=$(printf '2222\nAAAAAAAAAAAAAAAAAAAAAAAAAAAA\npanel.example.com\n\n' | run 'ip_of() { echo 198.51.100.7; }; NP_DOMAIN_DEF=node1.example.com; ask_node_params; echo "PANEL=$NP_PANEL DOM=$NP_DOMAIN"')
out_has "домен панели превращён в IP" "PANEL=198.51.100.7" "$o"
out_has "домен ноды по умолчанию — домен сервера" "DOM=node1.example.com" "$o"
o=$(printf '2222\nAAAAAAAAAAAAAAAAAAAAAAAAAAAA\nnope.invalid\n' | run 'ip_of() { :; }; ask_node_params; echo "rc=$?"')
out_has "домен панели не находится — понятная ошибка" "не найден в DNS" "$o"
finish
