#!/bin/bash
# Скриншоты для README: настоящий RemnaPilot в демо-окружении (заглушка docker, пример домена).
# Запуск: bash tools/screens.sh  → assets/*.png. Нужны: script (util-linux), python3, node + playwright.
set -u
cd "$(dirname "$0")/.."
python3 tools/build.py >/dev/null
T=$(mktemp -d); OUT=assets; mkdir -p "$OUT" "$T/bin" "$T/p/nginx" "$T/cap"
SAVE=$(mktemp -d); [ -d /etc/rw ] && cp -a /etc/rw "$SAVE/rw"
trap 'rm -rf /etc/rw; [ -d "$SAVE/rw" ] && cp -a "$SAVE/rw" /etc/rw; rm -rf "$T" "$SAVE"' EXIT

printf 'FRONT_END_DOMAIN=panel.example.com\nSUB_PUBLIC_DOMAIN=sub.example.com\n' > "$T/p/.env"
touch "$T/p/docker-compose.yml"
openssl req -x509 -nodes -newkey rsa:2048 -days 74 -subj /CN=panel.example.com \
  -keyout "$T/p/nginx/privkey.key" -out "$T/p/nginx/fullchain.pem" >/dev/null 2>&1
cat > "$T/bin/docker" <<'D'
#!/bin/bash
case "$*" in
  "ps -a --no-trunc --format"*) printf 'a1|remnawave|Up 6 days (healthy)|remnawave/backend:latest\na2|remnawave-db|Up 6 days (healthy)|postgres:17\na3|remnawave-redis|Up 6 days|valkey/valkey:8\na4|remnawave-nginx|Up 6 days|nginx:1.30\n' ;;
  ps*) printf 'remnawave\tremnawave/backend:latest\n' ;;
  inspect*) echo 2.6.3 ;;
  "compose version"*) echo "Docker Compose version v2.39.0" ;;
esac; exit 0
D
for t in ufw sshd timedatectl fail2ban-client systemctl journalctl acme.sh ssh; do printf '#!/bin/sh\nexit 0\n' > "$T/bin/$t"; done
printf '#!/bin/sh\nexit 7\n' > "$T/bin/curl"; chmod +x "$T/bin"/*
rm -rf /etc/rw; mkdir -p /etc/rw
printf 'de-1 root@203.0.113.10 22\nnl-1 root@203.0.113.20 22\nfi-1 root@203.0.113.30 22\n' > /etc/rw/nodes.list
touch /etc/rw/.rw-nocmd "$HOME/.rw-nocmd"; echo "$(sed -n 's/^RP_VERSION="\(.*\)"/\1/p' src/00-header.sh)" > /etc/rw/.seen_version

cap() { # файл, язык, ввод… — снять экран меню
  local f=$1 lang=$2; shift 2
  printf '%s\n' "$@" | PATH="$T/bin:$PATH" TERM=xterm-256color COLUMNS=${COLS:-72} LINES=60 RP_NO_LIVE=1 RP_LANG=$lang \
    timeout 30 script -qc "stty cols ${COLS:-72} rows 60; bash remnapilot.sh --dir '$T/p'" /dev/null > "$T/cap/$f.raw" 2>&1
}
cut_at() { # файл, текст — обрезать снимок до последнего вхождения (последний экран)
  python3 - "$T/cap/$1.raw" "$2" <<'PY'
import sys; p, mark = sys.argv[1], sys.argv[2]; s = open(p, encoding='utf-8', errors='replace').read()
i = s.rfind(mark); j = s.rfind('\x1b[H', 0, i); j = max(j, s.rfind('\x1b[2J', 0, i))
s = s[j:] if j >= 0 else s
k = s.find('❯')
if k >= 0:
    e = [x for x in (s.find('\n', k), s.find('\x1b[H', k)) if x > 0]; k = min(e) if e else -1
open(p, 'w').write(s[:k] if k > 0 else s)
PY
}
shot() { # png, ширина_окна, [файл заголовок]...
  local png=$1 w=$2; shift 2
  local args=(); while (( $# )); do args+=("$T/cap/$1.raw" "$2"); shift 2; done
  python3 tools/ansi2html.py "$T/page.html" "$w" "${args[@]}"
  PAGE="$T/page.html" PNG="$OUT/$png" node -e '
    const {chromium}=require("playwright");(async()=>{const b=await chromium.launch();
    const p=await b.newPage({viewport:{width:600,height:400},deviceScaleFactor:2});
    await p.goto("file://"+process.env.PAGE); await p.waitForTimeout(300);
    const r=await p.evaluate(()=>{let w=0,h=0;document.querySelectorAll(".w").forEach(e=>{const q=e.getBoundingClientRect();w=Math.max(w,q.right);h=Math.max(h,q.bottom)});return [w+28,h+28]});
    await p.setViewportSize({width:Math.ceil(r[0]),height:Math.ceil(r[1])});
    await p.screenshot({path:process.env.PNG}); await b.close();})()'
  echo "  $OUT/$png"
}

# 1. Главное меню — папки
rm -f /etc/rw/menu_mode /etc/rw/ui.conf
cap menu-ru ru 0;  cut_at menu-ru "ПАПКИ"
cap menu-en en 0;  cut_at menu-en "FOLDERS"
shot menu-ru.png 640 menu-ru "root@server: ~ — rw"
shot menu-en.png 640 menu-en "root@server: ~ — rw"
# 2. Внутри папки «Ноды»
cap folder-ru ru 5 0 0; cut_at folder-ru "Главное меню ›"
shot folder-ru.png 600 folder-ru "root@server: ~ — rw › Ноды"
# 3. Темы
args=()
for th in ocean sunset forest neon ice mono; do
  printf 'THEME=%s\nNUMS=%s\n' "$th" "$(case $th in forest) echo paren;; neon) echo circle;; ice) echo bracket;; *) echo plain;; esac)" > /etc/rw/ui.conf
  COLS=64 cap "th-$th" ru 0; cut_at "th-$th" "ПАПКИ"
  python3 - "$T/cap/th-$th.raw" <<'PY'
import sys,re; p=sys.argv[1]; s=open(p).read(); L=s.split('\n')
keep=[]; seen=0
for l in L:
    t=re.sub(r'\x1b\[[0-9;]*m','',l)
    if '╭' in t: seen=-1
    if seen==-1:
        if '╰' in t: seen=0
        continue
    keep.append(l)
    if re.search(r'Защита|Ноды', t): break
open(p,'w').write('\n'.join(keep))
PY
  args+=("th-$th" "$(case $th in ocean) echo "Океан · Ocean";; sunset) echo "Закат · Sunset";; forest) echo "Лес · Forest";; neon) echo "Неон · Neon";; ice) echo "Лёд · Ice";; mono) echo "Моно · Mono";; esac)")
done
rm -f /etc/rw/ui.conf
python3 tools/ansi2html.py "$T/page.html" 520 $(for ((i=0;i<${#args[@]};i+=2)); do printf '%s %s\n' "$T/cap/${args[i]}.raw" "${args[i+1]// /_}"; done) && sed -i 's/_·_/ · /g' "$T/page.html"
sed -i 's/body{margin:0;background:#0d1117;padding:28px;display:flex;flex-wrap:wrap;/body{margin:0;background:#0d1117;padding:28px;display:grid;grid-template-columns:repeat(3,520px);/' "$T/page.html"
PAGE="$T/page.html" PNG="$OUT/themes.png" node -e '
  const {chromium}=require("playwright");(async()=>{const b=await chromium.launch();
  const p=await b.newPage({viewport:{width:1700,height:400},deviceScaleFactor:2});
  await p.goto("file://"+process.env.PAGE); await p.waitForTimeout(300);
  const r=await p.evaluate(()=>{let w=0,h=0;document.querySelectorAll(".w").forEach(e=>{const q=e.getBoundingClientRect();w=Math.max(w,q.right);h=Math.max(h,q.bottom)});return [w+28,h+28]});
  await p.setViewportSize({width:Math.ceil(r[0]),height:Math.ceil(r[1])}); await p.screenshot({path:process.env.PNG}); await b.close();})()'
echo "  $OUT/themes.png"
# 4. «Что нового»
PATH="$T/bin:$PATH" TERM=xterm-256color RP_LANG=ru COLUMNS=66 script -qc "stty cols 66 rows 60; bash -c 'source <(awk \"/^# ---------- старт/{exit} {print}\" remnapilot.sh); apply_ui; whats_new 2.10'" /dev/null < /dev/null > "$T/cap/whats-new.raw" 2>&1
python3 - "$T/cap/whats-new.raw" <<'PY'
import sys,re; p=sys.argv[1]; s=open(p).read(); i=s.find('Enter'); 
if i>0: s=s[:s.rfind('\n',0,i)]
open(p,'w').write(s)
PY
shot whats-new.png 620 whats-new "root@server: ~ — rw · после обновления"
# 5. Подбор SNI — пример результата (демо-данные)
R=$'R\twww.samsung.com\t3\t\t\nR\tdl.google.com\t5\t\t\nR\twww.nvidia.com\t9\t\t\nR\tcdn.example-shop.de\t2\t\tredirect:shop.example.de\nR\twww.asus.com\t14\t\tcloudflare\nR\tmirror.hoster.net\t4\tnoh2\t\nR\tstatic.site.org\t6\tbadcert\t'
PATH="$T/bin:$PATH" TERM=xterm-256color script -qc "stty cols 72 rows 40; bash -c 'source <(awk \"/^# ---------- старт/{exit} {print}\" remnapilot.sh); apply_ui; sni_ru_list(){ :; }; screen \"Подбор SNI для Reality\"; echo; info \"IP: 203.0.113.10 (de-1), подсеть 203.0.113.0/24\"; info \"Сайтов с TLS 1.3 + H2 в подсети: 41, настоящих после отсева: 7\"; echo; sni_show \"\$0\" 2>/dev/null | grep -v \"Список недоступных\"' '$R'" /dev/null < /dev/null > "$T/cap/sni.raw" 2>&1
shot sni.png 600 sni "root@server: ~ — rw › Подбор SNI"
