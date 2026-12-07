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
