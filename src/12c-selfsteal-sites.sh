# ---------- сайты-заглушки для selfsteal ----------
# Выдуманные сайты без форм входа и чужих брендов. Название и тексты выбираются случайно
# из небольших наборов, чтобы у разных нод сайты не были одинаковыми.
SS_KINDS="blog portfolio photo cafe studio app docs soon nginx"

ss_kind_name() {
  case "$1" in
    blog) echo "Блог о путешествиях";; portfolio) echo "Портфолио дизайнера";; photo) echo "Фотограф";;
    cafe) echo "Кофейня";; studio) echo "IT-студия";; app) echo "Лендинг приложения";;
    docs) echo "Документация проекта";; soon) echo "«Скоро открытие»";; nginx) echo "Стандартная страница nginx";;
  esac
}

ss_pick() { local a=("$@"); echo "${a[RANDOM % ${#a[@]}]}"; }

ss_page() { # заголовок, акцентный цвет, тело → HTML-страница
  cat <<EOF
<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>$1</title>
<style>
*{box-sizing:border-box}body{margin:0;font:16px/1.65 -apple-system,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;color:#24292f;background:#fbfaf8}
a{color:$2;text-decoration:none}header,main,footer{max-width:960px;margin:0 auto;padding:0 24px}
header{display:flex;justify-content:space-between;align-items:center;padding-top:28px;padding-bottom:28px}
header b{font-size:20px}nav a{margin-left:22px;color:#57606a}
.hero{padding:56px 0 40px}.hero h1{font-size:44px;line-height:1.15;margin:0 0 14px}.hero p{font-size:19px;color:#57606a;max-width:620px;margin:0}
.btn{display:inline-block;margin-top:26px;padding:12px 22px;border-radius:8px;background:$2;color:#fff}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:22px;padding:20px 0 56px}
.card{background:#fff;border:1px solid #e6e2dc;border-radius:12px;padding:22px}.card h3{margin:0 0 8px}.card p{margin:0;color:#57606a}
.ph{height:150px;border-radius:8px;margin-bottom:14px}.muted{color:#8c959f;font-size:14px}
footer{border-top:1px solid #e6e2dc;padding-top:22px;padding-bottom:40px;color:#8c959f;font-size:14px}
</style></head><body>
$3
</body></html>
EOF
}

ss_html() { # вид, домен → index.html
  local k="$1" d="$2" y n c t
  y=$(date +%Y)
  case "$k" in
    blog)
      n=$(ss_pick "Slow Miles" "Notes from the Road" "Far & Near" "Window Seat Diaries" "Backroads Journal")
      c=$(ss_pick "#b4562e" "#2f6f62" "#6d4c9f")
      ss_page "$n" "$c" "<header><b>$n</b><nav><a href=\"#\">Stories</a><a href=\"#\">Maps</a><a href=\"#\">About</a></nav></header>
<main><section class=\"hero\"><h1>Small towns, long trains and good coffee.</h1><p>A personal travel journal: honest notes, slow routes and the places that are worth a second visit.</p></section>
<section class=\"grid\">
<div class=\"card\"><div class=\"ph\" style=\"background:linear-gradient(135deg,#f3d9b1,#c98b5a)\"></div><h3>Three days in the mountains</h3><p>What to pack, where to sleep and the trail we would walk again.</p><p class=\"muted\">8 min read</p></div>
<div class=\"card\"><div class=\"ph\" style=\"background:linear-gradient(135deg,#b9d8e8,#5f8fae)\"></div><h3>The night train, explained</h3><p>Booking, cabins and why it beats flying on short trips.</p><p class=\"muted\">6 min read</p></div>
<div class=\"card\"><div class=\"ph\" style=\"background:linear-gradient(135deg,#d9e6c3,#7f9d5a)\"></div><h3>A week by the sea in October</h3><p>Quiet beaches, closed cafés and the best sunsets of the year.</p><p class=\"muted\">5 min read</p></div>
</section></main><footer>© $y $n</footer>" ;;
    portfolio)
      n=$(ss_pick "Atelier North" "Studio Fold" "Paper Lantern Design" "Kestrel Studio" "Linework")
      c=$(ss_pick "#1f6feb" "#c2410c" "#0f766e")
      ss_page "$n — design" "$c" "<header><b>$n</b><nav><a href=\"#\">Work</a><a href=\"#\">Process</a><a href=\"#\">Contact</a></nav></header>
<main><section class=\"hero\"><h1>Product and brand design for small teams.</h1><p>Interfaces, identities and design systems — from the first sketch to the shipped product.</p></section>
<section class=\"grid\">
<div class=\"card\"><div class=\"ph\" style=\"background:linear-gradient(135deg,#e0e7ff,#818cf8)\"></div><h3>Banking app redesign</h3><p>Fewer screens, clearer numbers, calmer colours.</p></div>
<div class=\"card\"><div class=\"ph\" style=\"background:linear-gradient(135deg,#fde68a,#f59e0b)\"></div><h3>Bakery identity</h3><p>Logo, packaging and a hand-drawn type set.</p></div>
<div class=\"card\"><div class=\"ph\" style=\"background:linear-gradient(135deg,#ccfbf1,#14b8a6)\"></div><h3>Design system</h3><p>Components and guidelines for a growing SaaS team.</p></div>
</section></main><footer>© $y $n · Available for new projects</footer>" ;;
    photo)
      n=$(ss_pick "Lumen Photography" "Silver Hour" "Frame & Field" "Northlight Photo" "Quiet Frames")
      c=$(ss_pick "#111827" "#7c2d12" "#1e3a8a")
      ss_page "$n" "$c" "<header><b>$n</b><nav><a href=\"#\">Portraits</a><a href=\"#\">Weddings</a><a href=\"#\">Landscapes</a></nav></header>
<main><section class=\"hero\"><h1>Light, people and places.</h1><p>Portrait, wedding and landscape photography. Natural light, no heavy retouching.</p></section>
<section class=\"grid\">
<div class=\"card\"><div class=\"ph\" style=\"background:linear-gradient(160deg,#fcd5ce,#9d6b53)\"></div><h3>Portraits</h3><p>Studio and outdoor sessions.</p></div>
<div class=\"card\"><div class=\"ph\" style=\"background:linear-gradient(160deg,#e5e5e5,#6b7280)\"></div><h3>Weddings</h3><p>The whole day, quietly documented.</p></div>
<div class=\"card\"><div class=\"ph\" style=\"background:linear-gradient(160deg,#bfdbfe,#1e40af)\"></div><h3>Landscapes</h3><p>Prints and licensing.</p></div>
</section></main><footer>© $y $n · All photos are protected by copyright</footer>" ;;
    cafe)
      n=$(ss_pick "Copper Kettle" "The Little Roastery" "Brew & Bloom" "Morning Grain" "Corner Cup")
      c=$(ss_pick "#8b4513" "#9a3412" "#3f6212")
      ss_page "$n — coffee & bakery" "$c" "<header><b>☕ $n</b><nav><a href=\"#\">Menu</a><a href=\"#\">Hours</a><a href=\"#\">Find us</a></nav></header>
<main><section class=\"hero\"><h1>Freshly roasted coffee and bread baked every morning.</h1><p>A small neighbourhood café. Come for breakfast, stay for the second cup.</p></section>
<section class=\"grid\">
<div class=\"card\"><h3>Coffee</h3><p>Espresso · Flat white · Filter of the day · Cold brew</p></div>
<div class=\"card\"><h3>Bakery</h3><p>Sourdough · Croissants · Cardamom buns · Seasonal tarts</p></div>
<div class=\"card\"><h3>Hours</h3><p>Mon–Fri 7:30–19:00<br>Sat–Sun 9:00–18:00</p></div>
</section></main><footer>© $y $n</footer>" ;;
    studio)
      n=$(ss_pick "Brightline Labs" "Northwind Dev" "Pixel Harbor" "Cobalt Works" "Softgrain")
      c=$(ss_pick "#6d28d9" "#0369a1" "#047857")
      ss_page "$n — software development" "$c" "<header><b>$n</b><nav><a href=\"#\">Services</a><a href=\"#\">Cases</a><a href=\"#\">Team</a></nav></header>
<main><section class=\"hero\"><h1>We build web and mobile products.</h1><p>A small engineering team: discovery, design, development and support. Reliable releases, no surprises.</p></section>
<section class=\"grid\">
<div class=\"card\"><h3>Web applications</h3><p>Dashboards, portals and internal tools.</p></div>
<div class=\"card\"><h3>Mobile apps</h3><p>iOS and Android, one codebase.</p></div>
<div class=\"card\"><h3>Support</h3><p>Monitoring, updates and improvements after launch.</p></div>
</section></main><footer>© $y $n</footer>" ;;
    app)
      n=$(ss_pick "Tasko" "Calmly" "Notebloom" "Habitly" "Focusly")
      c=$(ss_pick "#2563eb" "#db2777" "#16a34a")
      ss_page "$n — a calm way to plan your day" "$c" "<header><b>$n</b><nav><a href=\"#\">Features</a><a href=\"#\">Pricing</a><a href=\"#\">FAQ</a></nav></header>
<main><section class=\"hero\"><h1>Plan less. Do more.</h1><p>$n keeps your tasks, notes and habits in one quiet place. No ads, no noise.</p><span class=\"btn\">Coming soon to iOS and Android</span></section>
<section class=\"grid\">
<div class=\"card\"><h3>Today view</h3><p>Only what matters for today.</p></div>
<div class=\"card\"><h3>Works offline</h3><p>Your data stays on your device.</p></div>
<div class=\"card\"><h3>Gentle reminders</h3><p>Nudges, not alarms.</p></div>
</section></main><footer>© $y $n</footer>" ;;
    docs)
      n=$(ss_pick "Fluxkit" "Tinyqueue" "Gridwork" "Lumen CLI" "Parcel Lite")
      c=$(ss_pick "#0969da" "#8250df" "#1a7f37")
      ss_page "$n documentation" "$c" "<header><b>$n <span class=\"muted\">docs</span></b><nav><a href=\"#\">Guide</a><a href=\"#\">API</a><a href=\"#\">Changelog</a></nav></header>
<main><section class=\"hero\"><h1>Getting started</h1><p>$n is a small open-source toolkit. This guide covers installation, configuration and the first steps.</p></section>
<section class=\"grid\">
<div class=\"card\"><h3>1. Install</h3><p><code>npm install $(echo "$n" | tr 'A-Z ' 'a-z-')</code></p></div>
<div class=\"card\"><h3>2. Configure</h3><p>Create a config file and set your defaults.</p></div>
<div class=\"card\"><h3>3. Run</h3><p>Start the dev server and open the dashboard.</p></div>
</section></main><footer>© $y $n contributors · MIT License</footer>" ;;
    soon)
      ss_page "$d" "#111" "<main style=\"min-height:100vh;display:grid;place-items:center;text-align:center\"><div><h1 style=\"font-weight:600\">$d</h1><p class=\"muted\" style=\"font-size:17px\">We are working on something new. Please check back soon.</p></div></main>" ;;
    nginx)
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
      ;;
  esac
}

ss_pick_kind() { # → SS_KIND; список отсортирован по типу сайта
  local c i=0 k ks=()
  section "САЙТ-ЗАГЛУШКА"
  echo "  Посетители (и проверяющие) увидят этот сайт. Название и тексты выбираются случайно."
  section "ЛИЧНЫЕ САЙТЫ"; for k in blog portfolio photo; do ks+=("$k"); i=$((i+1)); item "$i" "$(ss_kind_name "$k")"; done
  section "БИЗНЕС";       for k in cafe studio;          do ks+=("$k"); i=$((i+1)); item "$i" "$(ss_kind_name "$k")"; done
  section "ПРОДУКТЫ";     for k in app docs;             do ks+=("$k"); i=$((i+1)); item "$i" "$(ss_kind_name "$k")"; done
  section "ПРОСТЫЕ";      for k in soon nginx;           do ks+=("$k"); i=$((i+1)); item "$i" "$(ss_kind_name "$k")"; done
  hr; item r "Случайный"; item 0 "Отмена"
  ask "Сайт [r]"; read -r c; c="${c:-r}"
  [[ "$c" == 0 ]] && return 1
  if [[ "$c" == r || "$c" == к ]]; then SS_KIND="${ks[RANDOM % 7]}"; return 0; fi   # случайный — из «настоящих» сайтов
  [[ "$c" =~ ^[0-9]+$ ]] && (( c >= 1 && c <= ${#ks[@]} )) || return 1
  SS_KIND="${ks[$((c-1))]}"
}

ss_site_script() { # домен, вид → записать index.html selfsteal (Caddy отдаёт файл сразу, без перезапуска)
  local b; b=$(ss_html "$2" "$1" | base64 -w0)
  cat <<EOF
mkdir -p $SS_DIR/html && printf '%s' '$b' | base64 -d > $SS_DIR/html/index.html && echo "RP:SITE_OK"
EOF
}

selfsteal_site_change() {
  PT_LOCAL=1 pick_targets "ГДЕ СМЕНИТЬ САЙТ" || { echo "  Отменено."; return $RP_CANCEL; }
  local t dom out
  ss_pick_kind || { echo "  Отменено."; return $RP_CANCEL; }
  for t in "${TARGETS[@]}"; do
    dom=$(run_on "$t" "grep -m1 -oE '^https://[^ ]+' $SS_DIR/Caddyfile 2>/dev/null | sed 's|https://||'" 2>/dev/null </dev/null)
    [[ -n "$dom" ]] || { yel "⚠ $(target_name "$t"): selfsteal не установлен"; continue; }
    out=$(run_on "$t" "$(ss_site_script "$dom" "$SS_KIND")" 2>&1 </dev/null)
    local tn kn; tn=$(target_name "$t"); kn=$(ss_kind_name "$SS_KIND")
    [[ "$out" == *RP:SITE_OK* ]] && green "✔ $tn: https://$dom — $kn" || { yel "⚠ $(target_name "$t"): не получилось"; why_first "$out" ssh; }
  done
}
