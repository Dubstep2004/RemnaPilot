# ---------- содержимое сайтов-заглушек (то, что видят посетители сайта, а не интерфейс RemnaPilot) ----------
# Не переводится словарём: русская версия сайта пишется в L "русский" "english".
ss_pick() { local a=("$@"); echo "${a[RANDOM % ${#a[@]}]}"; }
L() { [[ "$SS_LANG" == ru ]] && printf '%s' "$1" || printf '%s' "$2"; }   # текст сайта: русский | английский

ss_page() { # заголовок, акцентный цвет, тело → HTML-страница
  cat <<EOF
<!doctype html>
<html lang="$SS_LANG"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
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

ss_nav() { local o="<nav>" x; for x in "$@"; do o+="<a href=\"#\">$x</a>"; done; echo "$o</nav>"; }
ss_card() { # заголовок, текст, [градиент], [подпись]
  echo "<div class=\"card\">${3:+<div class=\"ph\" style=\"background:linear-gradient(135deg,$3)\"></div>}<h3>$1</h3><p>$2</p>${4:+<p class=\"muted\">$4</p>}</div>"
}
ss_body() { # название, навигация, заголовок, подзаголовок, карточки, подвал, [кнопка]
  echo "<header><b>$1</b>$2</header>
<main><section class=\"hero\"><h1>$3</h1><p>$4</p>${7:+<span class=\"btn\">$7</span>}</section>
<section class=\"grid\">
$5
</section></main><footer>© $(date +%Y) $6</footer>"
}

ss_html() { # вид, домен → index.html (язык — SS_LANG: ru | en)
  local k="$1" d="$2" n c
  case "$k" in
    blog)
      n=$(L "$(ss_pick "Медленные километры" "Заметки с дороги" "Дальше и ближе" "У окна в поезде" "Просёлки")" "$(ss_pick "Slow Miles" "Notes from the Road" "Far & Near" "Window Seat Diaries" "Backroads Journal")")
      c=$(ss_pick "#b4562e" "#2f6f62" "#6d4c9f")
      ss_page "$n" "$c" "$(ss_body "$n" "$(ss_nav "$(L Истории Stories)" "$(L Карты Maps)" "$(L "Об авторе" About)")" \
        "$(L "Маленькие города, долгие поезда и хороший кофе." "Small towns, long trains and good coffee.")" \
        "$(L "Личный дневник путешествий: честные заметки, неспешные маршруты и места, куда хочется вернуться." "A personal travel journal: honest notes, slow routes and the places that are worth a second visit.")" \
        "$(ss_card "$(L "Три дня в горах" "Three days in the mountains")" "$(L "Что взять, где ночевать и какую тропу пройти ещё раз." "What to pack, where to sleep and the trail we would walk again.")" "#f3d9b1,#c98b5a" "$(L "8 минут" "8 min read")")
$(ss_card "$(L "Ночной поезд: как это устроено" "The night train, explained")" "$(L "Билеты, купе и почему это лучше самолёта на коротких поездках." "Booking, cabins and why it beats flying on short trips.")" "#b9d8e8,#5f8fae" "$(L "6 минут" "6 min read")")
$(ss_card "$(L "Неделя у моря в октябре" "A week by the sea in October")" "$(L "Тихие пляжи, закрытые кафе и лучшие закаты года." "Quiet beaches, closed cafés and the best sunsets of the year.")" "#d9e6c3,#7f9d5a" "$(L "5 минут" "5 min read")")" "$n")" ;;
    portfolio)
      n=$(ss_pick "Atelier North" "Studio Fold" "Paper Lantern" "Kestrel Studio" "Linework")
      c=$(ss_pick "#1f6feb" "#c2410c" "#0f766e")
      ss_page "$n — design" "$c" "$(ss_body "$n" "$(ss_nav "$(L Работы Work)" "$(L Процесс Process)" "$(L Контакты Contact)")" \
        "$(L "Дизайн продуктов и брендов для небольших команд." "Product and brand design for small teams.")" \
        "$(L "Интерфейсы, айдентика и дизайн-системы — от первого эскиза до готового продукта." "Interfaces, identities and design systems — from the first sketch to the shipped product.")" \
        "$(ss_card "$(L "Редизайн банковского приложения" "Banking app redesign")" "$(L "Меньше экранов, понятнее цифры, спокойнее цвета." "Fewer screens, clearer numbers, calmer colours.")" "#e0e7ff,#818cf8")
$(ss_card "$(L "Айдентика пекарни" "Bakery identity")" "$(L "Логотип, упаковка и рисованный шрифт." "Logo, packaging and a hand-drawn type set.")" "#fde68a,#f59e0b")
$(ss_card "$(L "Дизайн-система" "Design system")" "$(L "Компоненты и правила для растущей команды." "Components and guidelines for a growing SaaS team.")" "#ccfbf1,#14b8a6")" "$n · $(L "Открыты для новых проектов" "Available for new projects")")" ;;
    photo)
      n=$(L "$(ss_pick "Мягкий свет" "Серебряный час" "Кадр и поле" "Северный свет" "Тихие кадры")" "$(ss_pick "Lumen Photography" "Silver Hour" "Frame & Field" "Northlight Photo" "Quiet Frames")")
      c=$(ss_pick "#111827" "#7c2d12" "#1e3a8a")
      ss_page "$n" "$c" "$(ss_body "$n" "$(ss_nav "$(L Портреты Portraits)" "$(L Свадьбы Weddings)" "$(L Пейзажи Landscapes)")" \
        "$(L "Свет, люди и места." "Light, people and places.")" \
        "$(L "Портретная, свадебная и пейзажная съёмка. Естественный свет, без тяжёлой ретуши." "Portrait, wedding and landscape photography. Natural light, no heavy retouching.")" \
        "$(ss_card "$(L Портреты Portraits)" "$(L "В студии и на улице." "Studio and outdoor sessions.")" "#fcd5ce,#9d6b53")
$(ss_card "$(L Свадьбы Weddings)" "$(L "Весь день — спокойно и незаметно." "The whole day, quietly documented.")" "#e5e5e5,#6b7280")
$(ss_card "$(L Пейзажи Landscapes)" "$(L "Печать и лицензии." "Prints and licensing.")" "#bfdbfe,#1e40af")" "$n")" ;;
    podcast)
      n=$(L "$(ss_pick "Разговоры на кухне" "Вечерний эфир" "Длинные мысли" "Два стула")" "$(ss_pick "Kitchen Talks" "Late Signal" "Long Thoughts" "Two Chairs")")
      c=$(ss_pick "#be123c" "#7e22ce" "#0e7490")
      ss_page "$n — podcast" "$c" "$(ss_body "🎙 $n" "$(ss_nav "$(L Выпуски Episodes)" "$(L Гости Guests)" "$(L "О подкасте" About)")" \
        "$(L "Неспешные разговоры о работе, книгах и городах." "Slow conversations about work, books and cities.")" \
        "$(L "Новый выпуск каждую неделю. Слушайте в любом подкаст-приложении." "A new episode every week. Listen in any podcast app.")" \
        "$(ss_card "$(L "Выпуск 42. Как уйти в отпуск по-настоящему" "Episode 42. Taking a real holiday")" "$(L "О выгорании, планах и праве ничего не делать." "On burnout, plans and the right to do nothing.")" "" "$(L "58 минут" "58 min")")
$(ss_card "$(L "Выпуск 41. Книги, которые мы перечитываем" "Episode 41. Books we reread")" "$(L "Пять книг и почему к ним возвращаешься." "Five books and why we keep coming back.")" "" "$(L "1 час 4 минуты" "1 h 4 min")")
$(ss_card "$(L "Выпуск 40. Город без машины" "Episode 40. A city without a car")" "$(L "Велосипед, трамвай и пешком." "Bikes, trams and walking.")" "" "$(L "47 минут" "47 min")")" "$n")" ;;
    cafe)
      n=$(L "$(ss_pick "Медный чайник" "Маленькая обжарка" "Утреннее зерно" "Кофе на углу" "Тёплый хлеб")" "$(ss_pick "Copper Kettle" "The Little Roastery" "Brew & Bloom" "Morning Grain" "Corner Cup")")
      c=$(ss_pick "#8b4513" "#9a3412" "#3f6212")
      ss_page "$n" "$c" "$(ss_body "☕ $n" "$(ss_nav "$(L Меню Menu)" "$(L "Часы работы" Hours)" "$(L "Как найти" "Find us")")" \
        "$(L "Свежеобжаренный кофе и хлеб из печи каждое утро." "Freshly roasted coffee and bread baked every morning.")" \
        "$(L "Небольшое кафе по соседству. Приходите на завтрак, оставайтесь на вторую чашку." "A small neighbourhood café. Come for breakfast, stay for the second cup.")" \
        "$(ss_card "$(L Кофе Coffee)" "$(L "Эспрессо · Флэт уайт · Фильтр дня · Колд брю" "Espresso · Flat white · Filter of the day · Cold brew")")
$(ss_card "$(L Выпечка Bakery)" "$(L "Хлеб на закваске · Круассаны · Булочки с кардамоном · Сезонные тарты" "Sourdough · Croissants · Cardamom buns · Seasonal tarts")")
$(ss_card "$(L "Часы работы" Hours)" "$(L "Пн–Пт 7:30–19:00<br>Сб–Вс 9:00–18:00" "Mon–Fri 7:30–19:00<br>Sat–Sun 9:00–18:00")")" "$n")" ;;
    flowers)
      n=$(L "$(ss_pick "Полевые цветы" "Пион и мята" "Зелёная комната" "Букет недели")" "$(ss_pick "Wild Stems" "Peony & Mint" "The Green Room" "Bloom Weekly")")
      c=$(ss_pick "#be185d" "#15803d" "#a16207")
      ss_page "$n" "$c" "$(ss_body "🌿 $n" "$(ss_nav "$(L Букеты Bouquets)" "$(L Мероприятия Events)" "$(L Контакты Contact)")" \
        "$(L "Сезонные букеты и живые растения." "Seasonal bouquets and living plants.")" \
        "$(L "Небольшая цветочная мастерская: собираем букеты из того, что цветёт прямо сейчас." "A small flower studio: we arrange bouquets from whatever is in bloom right now.")" \
        "$(ss_card "$(L "Букет недели" "Bouquet of the week")" "$(L "Каждую пятницу — новый состав." "A new mix every Friday.")" "#fbcfe8,#db2777")
$(ss_card "$(L "Свадьбы и праздники" "Weddings and events")" "$(L "Оформление залов и столов." "Venue and table decoration.")" "#dcfce7,#16a34a")
$(ss_card "$(L "Растения в горшках" "Potted plants")" "$(L "Для дома и офиса, с советами по уходу." "For home and office, with care tips.")" "#fef3c7,#ca8a04")" "$n")" ;;
    studio)
      n=$(ss_pick "Brightline Labs" "Northwind Dev" "Pixel Harbor" "Cobalt Works" "Softgrain")
      c=$(ss_pick "#6d28d9" "#0369a1" "#047857")
      ss_page "$n — $(L "разработка" "software development")" "$c" "$(ss_body "$n" "$(ss_nav "$(L Услуги Services)" "$(L Проекты Cases)" "$(L Команда Team)")" \
        "$(L "Делаем веб- и мобильные продукты." "We build web and mobile products.")" \
        "$(L "Небольшая команда инженеров: исследование, дизайн, разработка и поддержка. Надёжные релизы без сюрпризов." "A small engineering team: discovery, design, development and support. Reliable releases, no surprises.")" \
        "$(ss_card "$(L "Веб-приложения" "Web applications")" "$(L "Личные кабинеты, панели и внутренние сервисы." "Dashboards, portals and internal tools.")")
$(ss_card "$(L "Мобильные приложения" "Mobile apps")" "$(L "iOS и Android из одного кода." "iOS and Android, one codebase.")")
$(ss_card "$(L Поддержка Support)" "$(L "Мониторинг, обновления и доработки после запуска." "Monitoring, updates and improvements after launch.")")" "$n")" ;;
    school)
      n=$(L "$(ss_pick "Школа «Шаг»" "Курсы «Основа»" "Учебная мастерская" "Открытый класс")" "$(ss_pick "Stepwise School" "Groundwork Courses" "Open Class" "The Study Room")")
      c=$(ss_pick "#4338ca" "#0f766e" "#b45309")
      ss_page "$n" "$c" "$(ss_body "$n" "$(ss_nav "$(L Курсы Courses)" "$(L Преподаватели Teachers)" "$(L Расписание Schedule)")" \
        "$(L "Онлайн-курсы для тех, кто учится после работы." "Online courses for people who study after work.")" \
        "$(L "Короткие уроки, практика каждую неделю и живые разборы с преподавателем." "Short lessons, weekly practice and live reviews with a teacher.")" \
        "$(ss_card "$(L "Английский для работы" "English for work")" "$(L "Письма, созвоны и презентации." "Emails, calls and presentations.")" "#e0e7ff,#6366f1" "$(L "8 недель" "8 weeks")")
$(ss_card "$(L "Основы программирования" "Programming basics")" "$(L "Python с нуля до первого проекта." "Python from zero to a first project.")" "#ccfbf1,#0d9488" "$(L "10 недель" "10 weeks")")
$(ss_card "$(L "Рисунок и композиция" "Drawing and composition")" "$(L "Скетчинг и цвет для начинающих." "Sketching and colour for beginners.")" "#fef3c7,#d97706" "$(L "6 недель" "6 weeks")")" "$n" "$(L "Набор на весну открыт" "Spring enrolment is open")")" ;;
    app)
      n=$(ss_pick "Tasko" "Calmly" "Notebloom" "Habitly" "Focusly")
      c=$(ss_pick "#2563eb" "#db2777" "#16a34a")
      ss_page "$n — $(L "спокойное планирование дня" "a calm way to plan your day")" "$c" "$(ss_body "$n" "$(ss_nav "$(L Возможности Features)" "$(L Цены Pricing)" "$(L Вопросы FAQ)")" \
        "$(L "Планируй меньше. Успевай больше." "Plan less. Do more.")" \
        "$(L "$n хранит задачи, заметки и привычки в одном тихом месте. Без рекламы и шума." "$n keeps your tasks, notes and habits in one quiet place. No ads, no noise.")" \
        "$(ss_card "$(L "Только сегодня" "Today view")" "$(L "Только то, что важно сегодня." "Only what matters for today.")")
$(ss_card "$(L "Работает без интернета" "Works offline")" "$(L "Данные остаются на твоём устройстве." "Your data stays on your device.")")
$(ss_card "$(L "Мягкие напоминания" "Gentle reminders")" "$(L "Подсказки, а не будильники." "Nudges, not alarms.")")" "$n" "$(L "Скоро в iOS и Android" "Coming soon to iOS and Android")")" ;;
    docs)
      n=$(ss_pick "Fluxkit" "Tinyqueue" "Gridwork" "Lumen CLI" "Parcel Lite")
      c=$(ss_pick "#0969da" "#8250df" "#1a7f37")
      ss_page "$n — $(L "документация" "documentation")" "$c" "$(ss_body "$n <span class=\"muted\">docs</span>" "$(ss_nav "$(L Руководство Guide)" API "$(L "Что нового" Changelog)")" \
        "$(L "Быстрый старт" "Getting started")" \
        "$(L "$n — небольшой набор инструментов с открытым кодом. Здесь — установка, настройка и первые шаги." "$n is a small open-source toolkit. This guide covers installation, configuration and the first steps.")" \
        "$(ss_card "$(L "1. Установка" "1. Install")" "<code>npm install $(echo "$n" | tr 'A-Z ' 'a-z-')</code>")
$(ss_card "$(L "2. Настройка" "2. Configure")" "$(L "Создай файл настроек и задай значения по умолчанию." "Create a config file and set your defaults.")")
$(ss_card "$(L "3. Запуск" "3. Run")" "$(L "Запусти сервер разработки и открой панель." "Start the dev server and open the dashboard.")")" "$n contributors · MIT License")" ;;
    soon)
      ss_page "$d" "#111" "<main style=\"min-height:100vh;display:grid;place-items:center;text-align:center\"><div><h1 style=\"font-weight:600\">$d</h1><p class=\"muted\" style=\"font-size:17px\">$(L "Мы готовим что-то новое. Загляните чуть позже." "We are working on something new. Please check back soon.")</p></div></main>" ;;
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

