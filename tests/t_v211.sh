# v2.11: подбор SNI — отсев мусора, отметки, сортировка, итог, список недоступных из РФ
source "$(dirname "$0")/lib.sh"
F=$(funcs)
run() { bash -c 'source "'"$F"'"; C_WARN= C_ACC= C0= C_MUT= C_OK= C_ERR= CB= C_LINE=; '"$1" 2>&1 | nocolor; }

o=$(run 'sni_probe_script neighbors ""'); check "скрипт поиска соседей без синтаксических ошибок" 'bash -n <<< "$o"'
o=$(run 'sni_probe_script list "a.com b.com"'); check "скрипт проверки списка без ошибок" 'bash -n <<< "$o"'

junk=$(run 'printf "%s\n" 1143297eea0f0056ba520fd11ca548 invalid2.invalid 48.102.136.90.nip.io de-hysteria.tropika.space connect2.sever482.win bulgaria.moboplusip.ir vpn.shop.com localhost cdnjs.cloudflare.com shop.kanyetickets.com www.samsung.com dns.quad9.net | grep -vE "$SNI_JUNK"')
check "мусор отсеян: хеши, .invalid, nip.io, чужие VPN, .ir" '[ "$(echo $junk)" = "cdnjs.cloudflare.com shop.kanyetickets.com www.samsung.com dns.quad9.net" ]' || echo "      осталось: $(echo $junk)"

printf 'domain:blocked.org\nfull:exact.net\ndomain:other.com\n' > "$T/ru.txt"
o=$(run 'sni_ru_blocked "'"$T"'/ru.txt" www.blocked.org exact.net sub.exact.net good.com')
check "недоступные из РФ: поддомен и точное имя" '[ "$(echo $o)" = "www.blocked.org exact.net" ]'

R=$'R\tslow.com\t95\t\tfar\nR\tbest.com\t4\t\t\nR\tgood.com\t12\t\t\nR\tbad.com\t5\tnotls13,noh2\t\nR\tcf.com\t8\t\tcloudflare\nR\tru.org\t3\t\t\nR\tbad2.com\t7\tbadcert\t'
o=$(bash -c 'source "'"$F"'"; C_WARN= C_ACC= C0= C_MUT= C_OK= C_ERR= CB= C_LINE=; sni_ru_list() { echo "'"$T"'/ru2.txt"; }; printf "domain:ru.org\n" > "'"$T"'/ru2.txt"; COLUMNS=80 sni_show "$1"; echo "GOOD=${SNI_GOOD[*]}"' _ "$R" 2>&1 | nocolor)
out_has "сначала ✔ по пингу" " 1 ✔ best.com" "$o"
out_has "…затем второй ✔" " 2 ✔ good.com" "$o"
out_has "⚠ с причиной (Cloudflare)" "⚠ cf.com" "$o"
out_has "недоступный из РФ помечен" "недоступен из РФ" "$o"
check "«всё отлично» только у ✔" '! grep "⚠" <<< "$o" | grep -q "всё отлично"'
out_has "неподходящие скрыты одной строкой" "Ещё не подходят: 2" "$o"
check "неподходящих нет в таблице" '! grep -q "bad.com\|bad2.com" <<< "$(grep -v "Ещё не подходят" <<< "$o")"'
out_has "итог: лучший SNI" "Лучший SNI: best.com (4 мс)" "$o"
out_has "итог: запасные" "Запасные: good.com, ru.org" "$o"
out_has "порядок для выбора номера" "GOOD=best.com good.com ru.org cf.com slow.com" "$o"
check "строки не длиннее 80 знаков" 'python3 -c "import sys; assert max(len(l) for l in sys.stdin.read().splitlines()) <= 80" <<< "$o"'
check "заголовок над колонками" 'python3 -c "
import sys; L=sys.stdin.read().splitlines(); h=[l for l in L if \"замечания\" in l][0]; r=[l for l in L if \"best.com\" in l][0]
assert h.index(\"замечания\")==r.index(\"всё отлично\"), (h,r)" <<< "$o"'
finish
