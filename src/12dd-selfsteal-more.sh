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
  SC="${cs[RANDOM % ${#cs[@]}]}"; [[ -n "$em" ]] && SL="$em $SN"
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
