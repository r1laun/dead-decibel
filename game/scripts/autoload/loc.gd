extends Node

const LocExtra := preload("res://scripts/autoload/loc_extra.gd")
const SUPPORTED_LANGS := ["en", "ru", "tr", "es", "pt", "ar", "id"]
const NATIVE_NAMES := {"en":"English", "ru":"Русский", "tr":"Türkçe", "es":"Español", "pt":"Português", "ar":"العربية", "id":"Bahasa Indonesia"}

signal language_changed(lang: String)

var current_lang: String = "en"

const STRINGS: Dictionary = {
	"RESCUE_DISTANCE": {"ru": "%d м", "en": "%d m", "ar": "%d م", "id": "%d m"},
	"LOBBY_NICK_DEFAULT": {"ru": "Имя по умолчанию: ", "en": "Default name: ", "ar": "الاسم المقترح ", "id": "Nama bawaan "},
	"LOBBY_TITLE": {"ru": "Кооператив", "en": "Co-op", "ar": "لعب تعاوني", "id": "Main bersama"},
	"LOBBY_REFRESH": {"ru": "Обновить", "en": "Refresh", "ar": "تحديث", "id": "Segarkan"},
	"LOBBY_LOOPBACK": {"ru": "127.0.0.1", "en": "127.0.0.1", "ar": "127.0.0.1", "id": "127.0.0.1"},
	"LOBBY_LOCAL": {"ru": "Локально (Wi-Fi)", "en": "Local (Wi-Fi)", "ar": "محلي (Wi-Fi)", "id": "Lokal (Wi-Fi)"},
	"LOBBY_ONLINE": {"ru": "Онлайн", "en": "Online", "ar": "عبر الإنترنت", "id": "Online"},
	"LOBBY_CALLSIGN": {"ru": "ИМЯ", "en": "NAME", "ar": "الاسم", "id": "NAMA"},
	"LOBBY_CODE": {"ru": "КОД ЛОББИ", "en": "LOBBY CODE", "ar": "رمز الغرفة", "id": "KODE LOBI"},
	"LOBBY_INVITE": {"ru": "ПРИГЛАШЕНИЕ", "en": "INVITE", "ar": "الدعوة", "id": "UNDANGAN"},
	"LOBBY_CODE_SERVER": {"ru": "КОД ЛОББИ ИЛИ СЕРВЕР", "en": "LOBBY CODE OR SERVER", "ar": "رمز الغرفة أو الخادم", "id": "KODE LOBI ATAU SERVER"},
	"LOBBY_EXAMPLE": {"ru": "ABCD или wss://…", "en": "ABCD or wss://…", "ar": "ABCD أو wss://…", "id": "ABCD atau wss://…"},
	"LOBBY_PASTE": {"ru": "Вставьте приглашение", "en": "Paste an invitation", "ar": "ألصق الدعوة", "id": "Tempel undangan"},
	"LOBBY_JOIN": {"ru": "Войти", "en": "Join", "ar": "انضمام", "id": "Gabung"},
	"LOBBY_PASTE_HELP": {"ru": "Вставьте приглашение ведущего (wss://…#КОД) или адрес WSS-сервера, чтобы создать комнату.", "en": "Paste a host’s invite (wss://…#CODE) or a WSS server address to create a room.", "ar": "ألصق دعوة المضيف (wss://…#CODE) أو عنوان خادم WSS لإنشاء غرفة.", "id": "Tempel undangan (wss://…#CODE) atau alamat server WSS untuk membuat lobi."},
	"LOBBY_LOCAL_HELP": {"ru": "Для игры рядом без сервера переключитесь на «Локально (Wi-Fi)».", "en": "To play together without a server, switch to Local (Wi-Fi).", "ar": "للعب دون خادم اختر الشبكة المحلية (Wi-Fi).", "id": "Pilih Lokal (Wi-Fi) untuk bermain tanpa server."},
	"LOBBY_CREATE": {"ru": "Создать лобби", "en": "Create lobby", "ar": "إنشاء غرفة", "id": "Buat lobi"},
	"LOBBY_PC_HELP": {"ru": "Два окна на одном компьютере. Во втором окне выберите лобби слева.", "en": "Two windows on one computer. Select a lobby in the second window.", "ar": "افتح نافذتين على الجهاز نفسه واختر الغرفة في النافذة الثانية.", "id": "Dua jendela di satu komputer. Pilih lobi di jendela kedua."},
	"LOBBY_WIFI_HELP": {"ru": "Создайте лобби или выберите комнату слева. Работает между телефонами и ПК в одной сети Wi-Fi / точке доступа.", "en": "Create a lobby or choose one on the left. Works between phones and PCs on the same Wi-Fi or hotspot.", "ar": "أنشئ غرفة أو اختر غرفة على اليسار. استخدم شبكة Wi-Fi أو نقطة اتصال مشتركة بين الأجهزة.", "id": "Buat atau pilih lobi di kiri. Ponsel dan PC harus memakai Wi-Fi atau hotspot yang sama."},
	"LOBBY_ONLINE_HELP": {"ru": "Онлайн-сервер подключён. Создайте лобби, выберите открытую комнату слева или введите 4-буквенный код друга.", "en": "Online server ready. Create a lobby, pick an open room on the left, or enter a friend's 4-letter code.", "ar": "الخادم جاهز. أنشئ غرفة أو اختر غرفة على اليسار أو أدخل رمز صديقك من 4 أحرف.", "id": "Server siap. Buat lobi, pilih lobi terbuka di kiri, atau ketik kode 4 huruf dari teman."},
	"LOBBY_PUBLIC": {"ru": "Доступ   /   Открытое", "en": "Access   /   Public", "ar": "الدخول   /   عام", "id": "Akses   /   Publik"},
	"LOBBY_PRIVATE": {"ru": "Доступ   /   По коду", "en": "Access   /   By code", "ar": "الدخول   /   برمز", "id": "Akses   /   Dengan kode"},
	"LOBBY_TEAM": {"ru": "ОТРЯД", "en": "SQUAD", "ar": "الفريق", "id": "TIM"},
	"LOBBY_ROOMS": {"ru": "ОТКРЫТЫЕ ЛОББИ", "en": "OPEN LOBBIES", "ar": "الغرف المفتوحة", "id": "LOBI TERBUKA"},
	"LOBBY_QUICK_HELP": {"ru": "Открытых лобби пока нет.\nНачните открытый матч сразу, игроки смогут зайти по ходу игры.", "en": "No open lobbies yet.\nStart a public match now, players can join mid-game.", "ar": "لا توجد غرف مفتوحة.\nابدأ مباراة عامة لينضم الآخرون أثناء اللعب.", "id": "Belum ada lobi terbuka.\nMulai sesi publik agar pemain lain bisa bergabung saat permainan berlangsung."},
	"LOBBY_QUICK": {"ru": "Быстрый старт (открытый матч)", "en": "Quick Start (Public Match)", "ar": "بدء سريع (مباراة عامة)", "id": "Mulai cepat (publik)"},
	"LOBBY_EMPTY": {"ru": "Открытых лобби пока нет", "en": "No open lobbies yet", "ar": "لا توجد غرف مفتوحة", "id": "Belum ada lobi terbuka"},
	"LOBBY_NO_SERVER": {"ru": "Сервер не выбран", "en": "No server selected", "ar": "لم يتم اختيار خادم", "id": "Server belum dipilih"},
	"LOBBY_CONNECTING": {"ru": "Подключение…", "en": "Connecting…", "ar": "جارٍ الاتصال…", "id": "Menghubungkan…"},
	"LOBBY_STARTING": {"ru": "Запускаем сервер… Закройте панель для отмены.", "en": "Starting server… Close this panel to cancel.", "ar": "جارٍ تشغيل الخادم… أغلق اللوحة للإلغاء.", "id": "Menyalakan server… Tutup panel untuk membatalkan."},
	"LOBBY_NOT_FOUND": {"ru": "Лобби не найдено. Проверьте код.", "en": "Lobby not found. Check the code.", "ar": "الغرفة غير موجودة. تحقق من الرمز.", "id": "Lobi tidak ditemukan. Periksa kode."},
	"LOBBY_FULL": {"ru": "В лобби нет мест.", "en": "Lobby full.", "ar": "الغرفة ممتلئة.", "id": "Lobi penuh."},
	"LOBBY_BAD_CODE": {"ru": "Введите код из 4 символов.", "en": "Enter a 4-character code.", "ar": "أدخل رمزًا من 4 محارف.", "id": "Masukkan kode 4 karakter."},
	"LOBBY_NEED_INVITE": {"ru": "Вставьте полное приглашение с адресом и кодом.", "en": "Paste the full invite including the address and code.", "ar": "ألصق الدعوة كاملة مع العنوان والرمز.", "id": "Tempel undangan lengkap beserta alamat dan kode."},
	"LOBBY_WIFI_ERROR": {"ru": "Подключитесь к общей сети Wi-Fi или включите точку доступа.", "en": "Connect to a shared Wi-Fi network or enable a hotspot.", "ar": "اتصل بشبكة Wi-Fi مشتركة أو فعّل نقطة الاتصال.", "id": "Hubungkan ke Wi-Fi yang sama atau aktifkan hotspot."},
	"LOBBY_PORT_ERROR": {"ru": "Не удалось открыть локальный порт для лобби.", "en": "Could not open a local port for the lobby.", "ar": "تعذر فتح منفذ محلي للغرفة.", "id": "Port lokal untuk lobi tidak dapat dibuka."},
	"LOBBY_TUNNEL_ERROR": {"ru": "Нет связи с Cloudflare. Проверьте интернет и установку cloudflared.", "en": "Check your connection and cloudflared installation.", "ar": "تحقق من الاتصال وتثبيت cloudflared.", "id": "Periksa koneksi dan instalasi cloudflared."},
	"LOBBY_HELPER_ERROR": {"ru": "Для запуска сервера нужен Node.js и папка relay.", "en": "Hosting requires Node.js and the relay folder.", "ar": "تحتاج إلى Node.js ومجلد relay لتشغيل الخادم.", "id": "Host memerlukan Node.js dan folder relay."},
	"LOBBY_UNAVAILABLE": {"ru": "Сервер недоступен. Проверьте адрес или запустите игру через Играть.command.", "en": "Server unavailable. Check the address or use the game launcher.", "ar": "الخادم غير متاح. تحقق من العنوان أو استخدم مشغّل اللعبة.", "id": "Server tidak tersedia. Periksa alamat atau gunakan peluncur gim."},
	"LOBBY_DISCOVERY_ERROR": {"ru": "Автопоиск недоступен. Вставьте приглашение.", "en": "Discovery unavailable. Paste an invite.", "ar": "تعذر البحث التلقائي. ألصق دعوة.", "id": "Pencarian otomatis gagal. Tempel undangan."},
	"LOBBY_SERVER": {"ru": "Сервер  ·  ", "en": "Server  ·  ", "ar": "الخادم  ·  ", "id": "Server  ·  "},
	"LOBBY_WAIT": {"ru": "Запускаем сервер  ·  %d с из 100. Закройте панель для отмены.", "en": "Starting server  ·  %d of 100 s. Close this panel to cancel.", "ar": "تشغيل الخادم  ·  %d من 100 ث. أغلق اللوحة للإلغاء.", "id": "Menyalakan server  ·  %d dari 100 dtk. Tutup panel untuk membatalkan."},
	"LOADING": {"ru": "ЗАГРУЗКА НИИ-07…", "en": "LOADING NII-07…", "ar": "جارٍ تحميل NII-07…", "id": "MEMUAT NII-07…"},
	"RECORD": {"ru": "ПОБЕГОВ: %d · ЛУЧШЕЕ: %s", "en": "ESCAPES: %d · BEST: %s", "ar": "مرات النجاة %d · الأفضل %s", "id": "LOLOS %d · TERBAIK %s"},
	"ESCAPES": {"ru": "ПОБЕГОВ: %d", "en": "ESCAPES: %d", "ar": "مرات النجاة %d", "id": "LOLOS %d"},
	"MIC_ACCESS": {"ru": "Разрешите микрофон в настройках приложения", "en": "Allow microphone access in app settings", "ar": "اسمح باستخدام الميكروفون في إعدادات التطبيق", "id": "Izinkan mikrofon di pengaturan aplikasi"},
	"MIC_CHECK": {"ru": "Нет сигнала. Проверьте доступ к микрофону", "en": "No signal. Check microphone access", "ar": "لا إشارة. تحقق من إذن الميكروفون", "id": "Tidak ada sinyal. Periksa izin mikrofon"},
	"MIC_RETRY": {"ru": "Микрофон недоступен. Повторяем…", "en": "Mic unavailable. Retrying…", "ar": "الميكروفون غير متاح. نحاول مجددًا…", "id": "Mikrofon tidak tersedia. Mencoba lagi…"},
	"MIC_DENIED": {"ru": "Нет доступа · настройки Android", "en": "Denied · check app permissions", "ar": "تحقق من أذونات التطبيق", "id": "Periksa izin aplikasi"},
	"MIC_HOLD": {"ru": "По кнопке", "en": "PTT", "ar": "بالضغط", "id": "Tekan"},
	"MIC_AUTOMATIC": {"ru": "Авто", "en": "Auto", "ar": "تلقائي", "id": "Otomatis"},
	"MIC_NO_SIGNAL": {"ru": "Нет сигнала", "en": "No signal", "ar": "لا إشارة", "id": "Tanpa sinyal"},
	"RETRYING": {"ru": "Повторяем…", "en": "Retrying…", "ar": "إعادة المحاولة…", "id": "Mencoba lagi…"},
	"MIC_STARTING": {"ru": "Подключение…", "en": "Starting…", "ar": "جارٍ الاتصال…", "id": "Memulai…"},
	"SECTOR_DEFAULT": {"ru": "НИИ-07 / КАРАНТИННЫЙ ЭТАЖ", "en": "NII-07 / QUARANTINE FLOOR", "ar": "طابق الحجر الصحي / NII-07", "id": "NII-07 / KARANTINA"},
	"KEY_MOVE": {"ru": "Движение", "en": "Move", "ar": "تحرّك", "id": "Gerak"},
	"KEY_SPRINT": {"ru": "Бег", "en": "Sprint", "ar": "ركض", "id": "Lari"},
	"KEY_INTERACT": {"ru": "Действие", "en": "Interact", "ar": "تفاعل", "id": "Aksi"},
	"KEY_LIGHT": {"ru": "Фонарь", "en": "Flashlight", "ar": "مصباح", "id": "Senter"},
	"KEY_CELL": {"ru": "Смена батареи", "en": "Swap battery", "ar": "تغيير البطارية", "id": "Ganti baterai"},
	"KEY_CROUCH": {"ru": "Присед", "en": "Crouch", "ar": "انحناء", "id": "Jongkok"},
	"KEY_COOLING": {"ru": "Отключить охлаждение", "en": "Stop cooling", "ar": "إيقاف التبريد", "id": "Matikan kipas"},
	"KEY_THROW": {"ru": "Бросить", "en": "Throw / drop", "ar": "رمي", "id": "Lempar"},
	"KEY_USE": {"ru": "Применить", "en": "Use item", "ar": "استخدام", "id": "Gunakan"},
	"KEY_DOSSIER": {"ru": "Досье", "en": "Dossier", "ar": "الملف", "id": "Berkas"},
	"KEY_CHAT": {"ru": "Чат", "en": "Chat", "ar": "دردشة", "id": "Obrolan"},
	"SECTOR_B_04": {"ru": "Б-04 / Палата пробуждения", "en": "B-04 / Awakening Ward", "ar": "جناح الإفاقة / B-04", "id": "B-04 / Ruang pemulihan"},
	"SECTOR_B_05": {"ru": "Б-05 / Столовая персонала", "en": "B-05 / Staff Canteen", "ar": "مقصف الموظفين / B-05", "id": "B-05 / Kantin staf"},
	"SECTOR_P_01": {"ru": "П-01 / Приёмный отсек", "en": "P-01 / South Triage", "ar": "الفرز الجنوبي / P-01", "id": "P-01 / Triase selatan"},
	"SECTOR_S_04": {"ru": "С-04 / Склад химзащиты", "en": "S-04 / Hazmat Warehouse", "ar": "مخزن المواد الخطرة / S-04", "id": "S-04 / Gudang bahan berbahaya"},
	"SECTOR_K_03": {"ru": "К-03 / Криоархив", "en": "K-03 / Cryo-Archive", "ar": "أرشيف التجميد / K-03", "id": "K-03 / Arsip kriogenik"},
	"SECTOR_A_00": {"ru": "Ш-00 / Северный шлюз", "en": "A-00 / Evacuation Airlock", "ar": "بوابة الإخلاء / A-00", "id": "A-00 / Gerbang evakuasi"},
	"SECTOR_E_380": {"ru": "Э-380 / Подстанция", "en": "E-380 / Power Substation", "ar": "محطة الكهرباء / E-380", "id": "E-380 / Gardu listrik"},
	"SECTOR_X_01": {"ru": "Х-01 / Операционная", "en": "X-01 / Operating Theater", "ar": "غرفة العمليات / X-01", "id": "X-01 / Ruang operasi"},
	"SECTOR_M_02": {"ru": "М-02 / Патологоанатомия", "en": "M-02 / Autopsy Morgue", "ar": "غرفة التشريح / M-02", "id": "M-02 / Ruang autopsi"},
	"SECTOR_G_01": {"ru": "О-01 / Пост охраны", "en": "G-01 / Security Command", "ar": "مركز الأمن / G-01", "id": "G-01 / Pos keamanan"},
	"SECTOR_D_02": {"ru": "Д-02 / Санпропускник", "en": "D-02 / Decontamination", "ar": "إزالة التلوث / D-02", "id": "D-02 / Dekontaminasi"},
	"SECTOR_C_07": {"ru": "Ц-07 / Биолаборатория", "en": "C-07 / Bio-Containment Lab", "ar": "مختبر الاحتواء / C-07", "id": "C-07 / Lab biologi"},
	"SECTOR_C_08": {"ru": "Ц-08 / Архив наблюдений", "en": "C-08 / Observation Archive", "ar": "أرشيف المراقبة / C-08", "id": "C-08 / Arsip pengamatan"},
	"SECTOR_R_N": {"ru": "Г-С / Северная галерея", "en": "R-N / North Ring Gallery", "ar": "الممر الشمالي / R-N", "id": "R-N / Lorong utara"},
	"SECTOR_R_S": {"ru": "Г-Ю / Южная галерея", "en": "R-S / South Ring Gallery", "ar": "الممر الجنوبي / R-S", "id": "R-S / Lorong selatan"},
	"SECTOR_R_W": {"ru": "Г-З / Западная галерея", "en": "R-W / West Ring Gallery", "ar": "الممر الغربي / R-W", "id": "R-W / Lorong barat"},
	"SECTOR_R_E": {"ru": "Г-В / Восточная галерея", "en": "R-E / East Ring Gallery", "ar": "الممر الشرقي / R-E", "id": "R-E / Lorong timur"},
	"ROOM_CODE": {"ru": "Код лобби", "en": "Room code", "tr": "Oda kodu", "es": "Código", "pt": "Código"},
	"CODE_COPIED": {"ru": "Код скопирован", "en": "Code copied", "tr": "Kod kopyalandı", "es": "Código copiado", "pt": "Código copiado"},
	"COPY_ROOM_INVITE": {"ru": "Копировать приглашение", "en": "Copy invite", "tr": "Daveti kopyala", "es": "Copiar invitación", "pt": "Copiar convite"},
	"INVITE_COPIED": {"ru": "Приглашение скопировано", "en": "Invite copied", "tr": "Davet kopyalandı", "es": "Invitación copiada", "pt": "Convite copiado"},
	"INVITE_FRIENDS": {"ru": "Пригласить друзей", "en": "Invite friends", "tr": "Arkadaşlarını davet et", "es": "Invitar amigos", "pt": "Convidar amigos"},
	"BEGIN_MISSION": {"ru": "Начать вылазку", "en": "Start mission", "tr": "Göreve başla", "es": "Iniciar misión", "pt": "Iniciar missão"},
	"HOLD_FOR_VOICE": {"ru": "Удерживайте, чтобы говорить", "en": "Hold to talk", "tr": "Konuşmak için basılı tut", "es": "Mantén pulsado para hablar", "pt": "Segure para falar"},
	"TOUCH_FIELD_1": {"ru": "Слева двигайтесь, справа осматривайтесь. Присядьте, чтобы идти тише.", "en": "Move on the left, look on the right. Crouch to walk quietly.", "tr": "Soldan yürü, sağdan bak. Sessizce yürümek için çömel.", "es": "Muévete a la izquierda y mira a la derecha. Agáchate para hacer menos ruido.", "pt": "Ande com o controle esquerdo e olhe com o direito. Agache-se para fazer menos barulho."},
	"TOUCH_FIELD_2": {"ru": "Включите фонарь. Дважды коснитесь справа, чтобы обыскать ящик.", "en": "Turn on the flashlight. Double-tap on the right to search a drawer.", "tr": "Feneri aç. Çekmeceyi aramak için sağa iki kez dokun.", "es": "Enciende la linterna. Toca dos veces a la derecha para abrir el cajón.", "pt": "Ligue a lanterna. Toque duas vezes à direita para abrir a gaveta."},
	"TOUCH_FIELD_3": {"ru": "Зажмите кнопку вентилятора, чтобы затихнуть. Отпустите до перегрева.", "en": "Hold the fan button to go quiet. Watch your heat.", "tr": "Sessizlik için fan tuşunu basılı tut. Isıya dikkat et.", "es": "Mantén pulsado el ventilador para no hacer ruido. Vigila el calor.", "pt": "Segure o botão do ventilador para fazer silêncio. Cuidado com o calor."},
	"TOUCH_FIELD_4": {"ru": "Нажмите «Досье». Снимите четыре блокировки северного шлюза.", "en": "Tap Dossier. Clear all four seals on the north airlock.", "tr": "Dosyaya dokun. Kuzey kapısındaki dört kilidi aç.", "es": "Toca el expediente. Quita los cuatro seguros de la esclusa norte.", "pt": "Toque no dossiê. Abra as quatro travas da eclusa norte."},
	"BRIEFING_TIP": {"ru": "Пригласите друзей по коду или начните вылазку.", "en": "Invite friends by code or start the mission.", "tr": "Kodla arkadaşlarını davet et veya göreve başla.", "es": "Invita a tus amigos con el código o inicia la misión.", "pt": "Convide amigos com o código ou inicie a missão."},
	"BRIEFING_WAIT": {"ru": "Ждём начала вылазки.", "en": "Waiting for the host to start.", "tr": "Ev sahibi bekleniyor.", "es": "Esperando al anfitrión.", "pt": "Aguardando o anfitrião."},
	"VISOR_LEAK": {"ru": "Повреждён визор · нужна аптечка", "en": "Visor cracked · use a medkit", "tr": "Vizör çatladı · ilk yardım kullan", "es": "Visor roto · usa un botiquín", "pt": "Visor rachado · use um kit médico"},
	"STRIP": {"ru": "Лента  %s", "en": "Tape  %s", "tr": "Şerit  %s", "es": "Cinta  %s", "pt": "Fita  %s"},
	"CONTACTS": {"ru": "Порядок цифр  2 → 4 → 1 → 3", "en": "Digit order  2 → 4 → 1 → 3", "tr": "Rakam sırası  2 → 4 → 1 → 3", "es": "Orden de cifras  2 → 4 → 1 → 3", "pt": "Ordem dos dígitos  2 → 4 → 1 → 3"},
	"CIRCUIT": {"ru": "Баланс цепи", "en": "Balance the circuit", "tr": "Devreyi dengele", "es": "Equilibra el circuito", "pt": "Equilibre o circuito"},
	"CIPHER_NOTE": {"ru": "Перфолента сейфа", "en": "Safe punch tape", "tr": "Kasa şeridi", "es": "Cinta de la caja fuerte", "pt": "Fita do cofre"},
	"SEARCH_DESK": {"ru": "Обыскать стол", "en": "Search desk", "tr": "Masayı ara", "es": "Registrar la mesa", "pt": "Vasculhar a mesa"},
	"CLOSE_RELAY": {"ru": "Замкните реле у шлюза", "en": "Close the airlock relay", "tr": "Geçit rölesini kapat", "es": "Cierra el relé de la esclusa", "pt": "Feche o relé da eclusa"},
	"SEND_TO_GATE": {"ru": "Попросите напарника замкнуть реле у северного шлюза.", "en": "Ask a teammate to close the relay at the north airlock.", "tr": "Bir arkadaşın kuzey kapısındaki röleyi kapatsın.", "es": "Pide a un compañero que cierre el relé de la esclusa norte.", "pt": "Peça a um colega que feche o relé da eclusa norte."},
	"TEAM_RELAY": {"ru": "Генератор готов. Замкните реле у северного шлюза.", "en": "Generator ready. Close the relay at the north airlock.", "tr": "Jeneratör hazır. Kuzey kapısındaki röleyi kapat.", "es": "Generador listo. Cierra el relé de la esclusa norte.", "pt": "Gerador pronto. Feche o relé da eclusa norte."},
	"REGROUP": {"ru": "Соберите отряд у шлюза", "en": "Regroup at the airlock", "tr": "Geçitte toplanın", "es": "Reuníos en la esclusa", "pt": "Reúnam-se na eclusa"},
	"SUIT_CHOICE": {"ru": "Сменить модель", "en": "Change model", "tr": "Model değiştir", "es": "Cambiar modelo", "pt": "Trocar modelo"},
	"CREW": {"ru": "Отряд", "en": "Squad", "tr": "Ekip", "es": "Equipo", "pt": "Equipe"},
	"HEADSET_TIP": {"ru": "Лучше играть в наушниках с микрофоном. Монстр слышит ваш голос.", "en": "Wear headphones with a mic. The monster can hear your voice.", "tr": "Mikrofonlu kulaklık kullanın. Canavar sesinizi duyabilir.", "es": "Usa auriculares con micrófono. El monstruo puede oír tu voz.", "pt": "Use fones com microfone. O monstro pode ouvir sua voz."},
	"ENTER_BUNKER": {"ru": "Продолжить", "en": "Continue", "tr": "Devam", "es": "Continuar", "pt": "Continuar"},
	"FIELD_1": {"ru": "Пройдите пару шагов. Присядьте, чтобы двигаться тише.", "en": "Take a few steps. Crouch to move quietly.", "tr": "Birkaç adım at. Sessizce yürümek için çömel.", "es": "Da unos pasos. Agáchate para hacer menos ruido.", "pt": "Dê alguns passos. Agache-se para fazer menos barulho."},
	"FIELD_2": {"ru": "Включите фонарь. Обыщите ящики и подберите инструмент.", "en": "Turn on the flashlight. Search drawers and pick up a tool.", "tr": "Feneri aç. Çekmeceleri ara ve bir alet al.", "es": "Enciende la linterna. Busca una herramienta en los cajones.", "pt": "Ligue a lanterna. Procure uma ferramenta nas gavetas."},
	"FIELD_3": {"ru": "Отключите вентилятор или спрячьтесь в шкафу. Следите за нагревом.", "en": "Stop the fan or hide in a locker. Watch your heat.", "tr": "Fanı durdur ya da dolaba saklan. Isıya dikkat et.", "es": "Apaga el ventilador o escóndete en una taquilla. Vigila el calor.", "pt": "Desligue o ventilador ou entre no armário. Cuidado com o calor."},
	"FIELD_4": {"ru": "Откройте досье. Снимите четыре блокировки и доберитесь до шлюза.", "en": "Check the dossier. Clear four seals and reach the airlock.", "tr": "Dosyaya bak. Dört kilidi aç ve hava kilidine git.", "es": "Consulta el expediente. Quita los cuatro seguros y llega a la esclusa.", "pt": "Leia o dossiê. Abra as quatro travas e alcance a eclusa."},
	"GAME_TITLE": {
		"ru": "МЁРТВЫЙ ДЕЦИБЕЛ",
		"en": "DEAD DECIBEL"
	},
	"GAME_SUBTITLE": {
		"ru": "Бункер НИИ-07, карантинный этаж\nБез таймеров",
		"en": "Bunker NII-07, Quarantine Floor\nNo timers"
	},
	"MENU_PLAY_SOLO": {
		"ru": "Одиночная игра",
		"en": "Solo"
	},
	"MENU_PLAY_COOP": {
		"ru": "Кооператив (1–4)",
		"en": "Co-op (1–4)"
	},
	"MENU_SETTINGS": {
		"ru": "Настройки",
		"en": "Settings"
	},
	"MENU_HOW_TO_PLAY": {
		"ru": "Как играть",
		"en": "How to play"
	},
	"MENU_QUIT": {
		"ru": "Выход",
		"en": "Quit"
	},
	"MENU_BACK": {
		"ru": "Назад",
		"en": "Back"
	},
	"DIFF_TITLE": {
		"ru": "Сложность",
		"en": "Difficulty"
	},
	"DIFF_PRACTICE": {
		"ru": "Разведка: Слухача-07 нет, все 14 отсеков открыты",
		"en": "Practice: no Listener-07, walk all 14 rooms safely"
	},
	"DIFF_NORMAL": {
		"ru": "Обычный: без таймера, из изолятора можно выбраться",
		"en": "Normal: no time limit, break out of the cage if caught"
	},
	"DIFF_NIGHTMARE": {
		"ru": "Кошмар: слышит дальше, ломает двери, старт с ранением",
		"en": "Nightmare: sharper hearing, breaks down doors, start wounded"
	},
	"START_GAME_BTN": {
		"ru": "Играть",
		"en": "Play"
	},
	"COOP_TITLE": {
		"ru": "Кооператив (до 4 игроков)",
		"en": "Co-op (up to 4 players)"
	},
	"COOP_NAME_LABEL": {
		"ru": "Имя:",
		"en": "Name:"
	},
	"COOP_SERVER_LABEL": {
		"ru": "Сервер (WebSocket):",
		"en": "Server (WebSocket):"
	},
	"COOP_CREATE_BTN": {
		"ru": "Создать комнату",
		"en": "Create room"
	},
	"COOP_JOIN_BTN": {
		"ru": "Войти по коду",
		"en": "Join by code"
	},
	"COOP_COPY_CODE": {
		"ru": "Копировать код",
		"en": "Copy code"
	},
	"COOP_REFRESH_PUBLIC": {
		"ru": "Открытые комнаты",
		"en": "Open rooms"
	},
	"COOP_ROOM_STATUS_NONE": {
		"ru": "Вы не в комнате. Создайте свою или введите код из 4 букв.",
		"en": "Not in a room. Create one or enter a 4-letter code."
	},
	"COOP_ROOM_STATUS_ACTIVE": {
		"ru": "Комната %s  ·  Игроков: %d/4  ·  %s",
		"en": "Room %s  ·  %d/4 players  ·  %s"
	},
	"ROLE_HOST": {
		"ru": "Хост",
		"en": "Host"
	},
	"ROLE_CLIENT": {
		"ru": "Игрок",
		"en": "Player"
	},
	"COOP_START_MATCH": {
		"ru": "Начать игру",
		"en": "Start game"
	},
	"COOP_WAITING_HOST": {
		"ru": "Ждём запуска от хоста...",
		"en": "Waiting for host to start..."
	},
	"SETTINGS_TITLE": {
		"ru": "Настройки",
		"en": "Settings"
	},
	"SET_SENS": {
		"ru": "Чувствительность камеры",
		"en": "Look sensitivity"
	},
	"SET_VOL": {
		"ru": "Общая громкость",
		"en": "Master volume"
	},
	"VOICE_SETTINGS": {
		"ru": "Настройки голоса",
		"en": "Voice settings"
	},
	"MIC_SENSITIVITY": {
		"ru": "Чувствительность микрофона",
		"en": "Microphone sensitivity"
	},
	"TEAM_VOLUME": {
		"ru": "Громкость голосов команды",
		"en": "Team voice volume"
	},
	"SET_MIC": {
		"ru": "Микрофон",
		"en": "Microphone"
	},
	"MIC_AUTO": {
		"ru": "Всегда (монстр слышит)",
		"en": "Always on (monster hears you)"
	},
	"MIC_PTT": {
		"ru": "По кнопке [V]",
		"en": "Push-to-talk [V]"
	},
	"MIC_OFF": {
		"ru": "Выкл",
		"en": "Off"
	},
	"SET_LANG": {
		"ru": "Язык: Русский",
		"en": "Language: English"
	},
	"SET_GYRO": {
		"ru": "Гироскоп (телефон)",
		"en": "Gyroscope (mobile)"
	},
	"SET_HAPTICS": {
		"ru": "Вибрация",
		"en": "Vibration"
	},
	"SET_REDUCE_MOTION": {
		"ru": "Меньше тряски",
		"en": "Reduce motion"
	},
	"ON": {
		"ru": "Вкл",
		"en": "On"
	},
	"OFF": {
		"ru": "Выкл",
		"en": "Off"
	},
	"HOW_TITLE": {
		"ru": "Как играть",
		"en": "How to play"
	},
	"HOW_BODY": {
		"ru": "1. Сенсорное управление (телефон / планшет):\n- Левый стик: плавная ходьба в любом направлении.\n- Правая часть экрана: ведите пальцем для обзора, два тапа для действия (взять предмет, открыть дверь, шкаф, сейф, генератор, клетку). Можно нажать и прямо на подсказку по центру.\n- Кнопки справа под большой палец: бег (отдельная кнопка), присед, отключение охлаждения (удерживайте), фонарь, микрофон и сброс/бросок предмета.\n\n2. Клавиатура и геймпад:\n- Клавиатура: WASD идти, Shift бежать, C / Ctrl присесть, E / ЛКМ действие, F фонарь, R сменить батарею, ПКМ / G / Q применить или бросить, Пробел отключить охлаждение, Tab / J досье, 1-5 / Колесо слоты, V рация.\n- Геймпад: левый стик идти, правый обзор, A/X действие, B присед, Y фонарь, LB/RB слоты, вниз бросить, вверх батарея, LT отключить охлаждение, L3 бег, View досье.\n\n3. Выход через северный шлюз:\n- Таймера нет. Снимите 4 замка со шлюза: доски (монтировка), кабель (болторез), энергоблок (предохранитель), замок (мастер-ключ из сейфа).\n- Слухач-07 слеп, но прощупывает комнаты сонаром у дверей и проверяет шкафы. При звуке сонара или шагах у шкафа отключите охлаждение. За 6 секунд ядро перегреется, и клапан выдаст вас шипением. Битое стекло и коляски обходите в приседе.\n- Решётки вентиляции откручиваются отвёрткой без шума. Сирены на стенах отвлекают монстра. В кооперативе говорите в микрофон: напарники слышат вас с эффектом расстояния. После второго попадания с повреждённым визором робот отключается навсегда, а инструменты падают на пол.",
		"en": "1. Touch controls (phone / tablet):\n- Left stick: smooth walking in any direction.\n- Right side of screen: drag to look around, double-tap to interact (take items, open doors, lockers, the safe, generator, or cage). You can also tap the center prompt.\n- Right thumb buttons: dedicated Sprint button, Crouch, Stop cooling (press and hold), Flashlight, Microphone, and Drop/Throw (active when holding an item).\n\n2. PC & Gamepad:\n- Keyboard: WASD move, Shift sprint, C / Ctrl crouch, E / Left Click interact, F flashlight, R swap battery, Right Click / G / Q use or drop, Space stop cooling, Tab / J dossier, 1-5 / Wheel slots, V push-to-talk.\n- Gamepad: Left Stick move, Right Stick look, A/X interact, B crouch, Y flashlight, LB/RB slots, D-Pad Down drop, D-Pad Up swap battery, LT stop cooling, L3 sprint, View dossier.\n\n3. Escaping NII-07:\n- Clear 4 locks on the North Airlock with no time limit: planks (crowbar), cable (bolt cutters), power unit (fuse), and padlock (master key inside the safe).\n- Listener-07 is blind. It clicks at doorways to scan rooms and checks lockers. Stop cooling when it scans or listens nearby, and crouch past broken glass and wheelchairs.\n- Use a screwdriver to open vents quietly, trigger intercom sirens to draw it away, and use your mic in co-op for 3D proximity voice chat. A second catch while damaged permanently shuts down your unit and drops key tools for surviving teammates."
	},
	# --- HUD, DOSSIER & INSTRUMENT READOUTS ---
	"OBJ_HEADER": {
		"ru": "Замки шлюза: %d/4",
		"en": "Airlock locks: %d/4"
	},
	"OBJ_PLANKS": {
		"ru": "Доски (монтировка)",
		"en": "Planks (crowbar)"
	},
	"OBJ_CABLE": {
		"ru": "Силовой кабель (болторез)",
		"en": "Power cable (bolt cutters)"
	},
	"OBJ_POWER": {
		"ru": "Энергоблок (предохранитель)",
		"en": "Power unit (fuse)"
	},
	"OBJ_PADLOCK": {
		"ru": "Замок (ключ из сейфа)",
		"en": "Padlock (master key in safe)"
	},
	"OBJ_OPEN_EXIT": {
		"ru": "Все замки сняты. Откройте северный шлюз.",
		"en": "All locks cleared. Open the north gate."
	},
	"DOSSIER_BTN": {
		"ru": "Досье [%d/4]",
		"en": "Dossier [%d/4]"
	},
	"DOSSIER_HINT_KEY": {
		"ru": "Нажмите «Досье» снова, чтобы скрыть",
		"en": "Tap Dossier again to hide"
	},
	"RADAR_RECON": {
		"ru": "РАЗВЕДКА",
		"en": "RECON"
	},
	"RADAR_COOP": {
		"ru": "КАНАЛ %s",
		"en": "CH %s"
	},
	"ACOUSTIC_TAG": {
		"ru": "ШУМ",
		"en": "NOISE"
	},
	"ACOUSTIC_HOLD": {
		"ru": "ТИХО",
		"en": "QUIET"
	},
	"VITALS_HEALTHY": {
		"ru": "В норме",
		"en": "Stable"
	},
	"VITALS_WOUNDED": {
		"ru": "Ранен",
		"en": "Wounded"
	},
	"VITALS_CAGED": {
		"ru": "В клетке",
		"en": "Caged"
	},
	"POSTURE_STAND": {
		"ru": "Стоя",
		"en": "Standing"
	},
	"POSTURE_CROUCH": {
		"ru": "Присев",
		"en": "Crouching"
	},
	"POSTURE_HIDDEN": {
		"ru": "В укрытии",
		"en": "Hidden"
	},
	"POSTURE_SPRINT": {
		"ru": "Бег",
		"en": "Sprinting"
	},
	"POSTURE_DOWNED": {
		"ru": "Ранен",
		"en": "Downed"
	},
	"STATUS_ECHOLOCATE": {
		"ru": "Сонар Слухача-07. Замрите и отключите кулеры.",
		"en": "Sonar pulse. Freeze and stop cooling."
	},
	"STATUS_SNIFFING": {
		"ru": "Он у двери шкафа. Отключите кулеры.",
		"en": "It's right outside. Stop cooling."
	},
	"STATUS_STUNNED": {
		"ru": "Слухач-07 оглушён",
		"en": "Listener-07 stunned"
	},
	"STATUS_ALERT": {
		"ru": "Слухач-07 идёт на шум",
		"en": "Listener-07 heard a noise"
	},
	"STATUS_CHASE": {
		"ru": "Погоня. Скройтесь из виду.",
		"en": "Run. Break sight and hide."
	},
	"STATUS_HIDING": {
		"ru": "В шкафу. Не шумите.",
		"en": "In locker. Stay quiet."
	},
	"STATUS_DOWNED": {
		"ru": "Вы ранены. Ползите в укрытие или ждите помощи (%d с)",
		"en": "Downed. Crawl to cover or wait for help (%ds)"
	},
	"STATUS_ALLY_DOWN": {
		"ru": "%s ранен. Нужна помощь!",
		"en": "%s is down. Help them up!"
	},
	# --- ITEMS ---
	"ITEM_crowbar": {
		"ru": "Монтировка",
		"en": "Crowbar"
	},
	"ITEM_cutters": {
		"ru": "Болторез",
		"en": "Bolt cutters"
	},
	"ITEM_fuse": {
		"ru": "Предохранитель",
		"en": "Power fuse"
	},
	"ITEM_key": {
		"ru": "Мастер-ключ",
		"en": "Master key"
	},
	"ITEM_code_note": {
		"ru": "Код сейфа: %s",
		"en": "Safe code: %s"
	},
	"ITEM_bottle": {
		"ru": "Стеклянная бутылка",
		"en": "Glass bottle"
	},
	"ITEM_syringe": {
		"ru": "Адреналин",
		"en": "Adrenaline shot"
	},
	"ITEM_battery": {
		"ru": "Батарея",
		"en": "Battery"
	},
	"ITEM_flare": {
		"ru": "Фальшфейер",
		"en": "Stun flare"
	},
	"ITEM_medkit": {
		"ru": "Ремкомплект",
		"en": "Repair toolbox"
	},
	"ITEM_screwdriver": {
		"ru": "Отвёртка",
		"en": "Screwdriver"
	},
	# --- INTERACTION PROMPTS ---
	"PROMPT_TAKE": {
		"ru": "Взять: %s",
		"en": "Take: %s"
	},
	"PROMPT_INV_FULL": {
		"ru": "Нет места. Выбросьте предмет.",
		"en": "Hands full. Drop something first."
	},
	"PROMPT_DOOR_OPEN": {
		"ru": "Открыть дверь",
		"en": "Open door"
	},
	"PROMPT_DOOR_CLOSE": {
		"ru": "Закрыть дверь",
		"en": "Close door"
	},
	"PROMPT_HIDE_LOCKER": {
		"ru": "Спрятаться в шкафу",
		"en": "Hide in locker"
	},
	"PROMPT_EXIT_LOCKER": {
		"ru": "Выйти из шкафа",
		"en": "Leave locker"
	},
	"PROMPT_SEARCH_DRAWER": {
		"ru": "Обыскать ящик",
		"en": "Search drawer"
	},
	"PROMPT_VENT_UNSCREW": {
		"ru": "Открутить решётку (тихо)",
		"en": "Unscrew vent (quiet)"
	},
	"PROMPT_VENT_FORCE": {
		"ru": "Выломать решётку (шумно)",
		"en": "Rip open vent (loud)"
	},
	"PROMPT_PA_LURE": {
		"ru": "Включить сирену в другом крыле",
		"en": "Sound distant siren"
	},
	"PROMPT_PA_COOLDOWN": {
		"ru": "Сирена на паузе (%d с)",
		"en": "Intercom recharging (%ds)"
	},
	"PROMPT_CAGE_UNLOCK": {
		"ru": "Открыть засов",
		"en": "Open cage latch"
	},
	"PROMPT_SELF_REVIVE": {
		"ru": "Вколоть адреналин",
		"en": "Use adrenaline to get up"
	},
	"PROMPT_SAFE_ENTER": {
		"ru": "Открыть сейф",
		"en": "Enter safe code"
	},
	"PROMPT_SAFE_OPENED": {
		"ru": "Сейф открыт",
		"en": "Safe open"
	},
	"PROMPT_GEN_NEED_FUSE": {
		"ru": "Нет питания. Нужен предохранитель.",
		"en": "No power. Needs a fuse."
	},
	"PROMPT_GEN_INSERT": {
		"ru": "Вставить предохранитель",
		"en": "Insert fuse"
	},
	"PROMPT_GEN_ONLINE": {
		"ru": "Питание подано",
		"en": "Power on"
	},
	"PROMPT_EXIT_PRY": {
		"ru": "Оторвать доски",
		"en": "Pry off planks"
	},
	"PROMPT_EXIT_CUT": {
		"ru": "Перекусить кабель",
		"en": "Cut power cable"
	},
	"PROMPT_EXIT_UNLOCK": {
		"ru": "Открыть замок",
		"en": "Unlock padlock"
	},
	"PROMPT_EXIT_ESCAPE": {
		"ru": "Открыть шлюз и выйти",
		"en": "Open airlock and escape"
	},
	"PROMPT_EXIT_LOCKED": {
		"ru": "Шлюз закрыт (осталось: %d)",
		"en": "Airlock locked (%d left)"
	},
	"PROMPT_REVIVE_ALLY": {
		"ru": "Поднять: %s",
		"en": "Help %s up"
	},
	# --- MODALS & ENDINGS ---
	"SAFE_MODAL_TITLE": {
		"ru": "Кодовый замок",
		"en": "Safe keypad"
	},
	"SAFE_KNOWN_CODE": {
		"ru": "Код: %s",
		"en": "Code: %s"
	},
	"SAFE_NO_NOTE": {
		"ru": "Код неизвестен. Ищите в столах и шкафах.",
		"en": "Code unknown. Search desks and cabinets."
	},
	"PAUSE_TITLE": {
		"ru": "Пауза",
		"en": "Paused"
	},
	"PAUSE_RESUME": {
		"ru": "Продолжить",
		"en": "Resume"
	},
	"PAUSE_RESTART": {
		"ru": "Начать заново",
		"en": "Restart"
	},
	"PAUSE_MAIN_MENU": {
		"ru": "В меню",
		"en": "Main menu"
	},
	"CAGE_TRANSITION_TITLE": {
		"ru": "Клетка в Хирургии",
		"en": "Surgery holding cage"
	},
	"CAGE_TRANSITION_SUB": {
		"ru": "Слухач-07 запер вас в клетке. Визор барахлит, но вещи при вас. Откройте засов, когда шаги стихнут, и найдите ремкомплект.",
		"en": "Listener-07 dragged you into the Surgery cage. Your visor is glitching, but your gear is still on you. Open the latch once it leaves and find a repair toolbox."
	},
	"VICTORY_TITLE": {
		"ru": "Вы выбрались",
		"en": "You escaped"
	},
	"VICTORY_STATS": {
		"ru": "Северный шлюз открыт  ·  Время: %s",
		"en": "North airlock cleared  ·  Time: %s"
	},
	"GAMEOVER_TITLE": {
		"ru": "Вы не выбрались",
		"en": "You didn't make it"
	},
	"GAMEOVER_SUB": {
		"ru": "Вы погибли в НИИ-07.",
		"en": "You died inside NII-07."
	},
	"TOAST_SYRINGE_USED": {
		"ru": "Адреналин: 10 секунд бега без шума",
		"en": "Adrenaline shot: silent sprint for 10s"
	},
	"TOAST_MEDKIT_USED": {
		"ru": "Корпус и визор починены",
		"en": "Chassis and visor repaired"
	},
	"TOAST_FLARE_USED": {
		"ru": "Фальшфейер пошёл. Он оглушит Слухача-07.",
		"en": "Flare out. It will stun Listener-07."
	},
	"TOAST_BATTERY_USED": {
		"ru": "Батарея заменена",
		"en": "Fresh battery loaded"
	},
	"TOAST_CODE_FOUND": {
		"ru": "Код сейфа записан: %s",
		"en": "Safe code saved: %s"
	},
	"TOAST_PA_TRIGGERED": {
		"ru": "Сирена орёт в секторе «%s». Слухач-07 идёт туда.",
		"en": "Siren active in %s. Monster heading there."
	},
	"TOAST_OVERHEAT": {
		"ru": "Перегрев! Сброс пара выдал вашу позицию.",
		"en": "Overheat! The pressure valve gave you away."
	},
	"TOAST_MP_SYNC": {
		"ru": "Подключено к игре хоста",
		"en": "Connected to host"
	},
	"COOP_RELAY_HINT": {
		"ru": "Через интернет: wss:// адрес хоста. По одной Wi-Fi сети: ws://IP-хоста:8787",
		"en": "Online: host's wss:// address. Same Wi-Fi: ws://HOST-IP:8787"
	},
	"COOP_STATUS_CONNECTING": {
		"ru": "Подключаемся к серверу...",
		"en": "Connecting..."
	},
	"COOP_STATUS_CONNECTED": {
		"ru": "Связь есть. Создайте комнату или введите код.",
		"en": "Connected. Create a room or enter a code."
	},
	"COOP_ERR_NOT_FOUND": {
		"ru": "Комната не найдена. Проверьте код из 4 букв.",
		"en": "Room not found. Check the 4-letter code."
	},
	"COOP_ERR_FULL": {
		"ru": "Комната заполнена (4/4)",
		"en": "Room full (4/4)"
	},
	"COOP_ERR_UNREACHABLE": {
		"ru": "Сервер не отвечает. Проверьте, запущен ли он.",
		"en": "Can't reach server. Make sure it's running."
	},
	"COOP_ERR_GENERIC": {
		"ru": "Ошибка сервера: %s",
		"en": "Server error: %s"
	},
	# --- FIELD ORIENTATION TUTORIAL ---
	"TUT_HEADER": {
		"ru": "Подсказки",
		"en": "Basics"
	},
	"TUT_SKIP": {
		"ru": "Пропустить",
		"en": "Skip"
	},
	"TUT_NEXT": {
		"ru": "Дальше",
		"en": "Next"
	},
	"TUT_DONE": {
		"ru": "Понятно",
		"en": "Got it"
	},
	"TUT_STEP_1": {
		"ru": "Ходите на WASD, приседайте на C. Бег слышно далеко по коридорам.",
		"en": "Move with WASD and press C to crouch. Running echoes down the halls."
	},
	"TUT_STEP_2": {
		"ru": "Включите фонарь на F и подберите инструмент на E впереди, в палате Б-04.",
		"en": "Press F for your flashlight and E to grab the tool ahead in Ward B-04."
	},
	"TUT_STEP_3": {
		"ru": "Зажмите Пробел, LT или кнопку вентилятора, чтобы заглушить кулеры. Отпустите до 100%, иначе шипение выдаст вас.",
		"en": "Hold Space, LT or the fan button to silence cooling. Release before 100% or the pressure valve will give you away."
	},
	"TUT_STEP_4": {
		"ru": "Откройте досье на Tab. Снимите 4 замка с Северного шлюза, таймера нет.",
		"en": "Press Tab to open your Dossier. Clear all 4 North Airlock locks to get out."
	},
	"TUT_STEP_1_TOUCH": {
		"ru": "Левый стик отвечает за шаг. Для бега нажимайте отдельную кнопку бега справа, для тишины кнопку приседа.",
		"en": "Use the left stick to walk. Tap the Sprint button on the right to run, or Crouch to stay quiet."
	},
	"TUT_STEP_2_TOUCH": {
		"ru": "Нажмите фонарь справа и дважды коснитесь правой части экрана, чтобы взять инструмент в палате Б-04.",
		"en": "Tap Flashlight on the right, then double-tap the right side of the screen to grab the tool in Ward B-04."
	},
	"TUT_STEP_3_TOUCH": {
		"ru": "Удерживайте кнопку лёгких справа, когда Слухач-07 проверяет комнату или шкаф.",
		"en": "Hold the Lungs button when Listener-07 scans the room or checks your locker."
	},
	"TUT_STEP_4_TOUCH": {
		"ru": "Нажмите «Досье» вверху слева. Снимите 4 замка с Северного шлюза, таймера нет.",
		"en": "Tap Dossier at top-left. Clear all 4 North Airlock locks to get out."
	},
	"SET_REPLAY_TUTORIAL": {
		"ru": "Повторить обучение",
		"en": "Replay tutorial"
	},
	"PROMPT_DOUBLETAP_HINT": {
		"ru": "Два тапа по экрану: взять / открыть / использовать (%d/3)",
		"en": "Double-tap screen: take / open / use (%d/3)"
	},
	"COOP_NAME_GATE_TITLE": {
		"ru": "Имя игрока",
		"en": "Player name"
	},
	"COOP_NAME_GATE_SUB": {
		"ru": "Введите позывной перед входом в кооп. Если оставить поле пустым, игра выдаст случайное смешное имя на английском.",
		"en": "Enter your name before joining co-op. Leave blank to get a random funny English name."
	},
	"COOP_NAME_GATE_REROLL": {
		"ru": "Случайное",
		"en": "Random"
	},
	"COOP_NAME_GATE_ENTER": {
		"ru": "Войти в кооп",
		"en": "Enter co-op"
	},
	"STATUS_SPECTATING": {
		"ru": "ВЫ ВЫБЫЛИ · НАБЛЮДЕНИЕ: %s",
		"en": "ELIMINATED · SPECTATING: %s"
	},
	"SPECTATE_NEXT_BTN": {
		"ru": "Другой напарник",
		"en": "Next teammate"
	},
	"TOAST_ELIMINATED": {
		"ru": "Критическая поломка. Инструменты сброшены на пол.",
		"en": "Critical shutdown. Key tools dropped on the floor."
	},
	"TOAST_ALLY_ELIMINATED": {
		"ru": "%s выбыл из игры",
		"en": "%s was eliminated"
	},
	"GAMEOVER_SQUAD_SUB": {
		"ru": "Весь отряд выбыл в НИИ-07.",
		"en": "The entire squad was lost in NII-07."
	},
	"PAUSE_INVITE_BTN": {
		"ru": "Позвать друга (код: %s)",
		"en": "Invite friend (code: %s)"
	},
	"TOAST_INVITE_SHARED": {
		"ru": "Код %s и ссылка на игру готовы к отправке",
		"en": "Code %s and Play Store link ready to share"
	},
	"TOAST_INVITE_CODE_ONLY": {
		"ru": "Код комнаты %s скопирован",
		"en": "Room code %s copied"
	},
	"START_GOAL_TOAST": {
		"ru": "Цель: снимите 4 замка с северного шлюза. Слухач-07 слышит шаги, стекло и микрофон.",
		"en": "Goal: clear 4 locks on the North Airlock. Listener-07 hears footsteps, glass, and your mic."
	},
	"END_SHARE_BTN": {
		"ru": "Поделиться результатом",
		"en": "Share result"
	},
	"END_PEAK_NOISE": {
		"ru": "Пик шума: %d дБ",
		"en": "Peak noise: %d dB"
	},
	"TOAST_RESULT_SHARED": {
		"ru": "Результат готов к отправке",
		"en": "Result ready to share"
	},
	"TOAST_RESULT_COPIED": {
		"ru": "Результат скопирован в буфер",
		"en": "Result copied to clipboard"
	},
	"RATE_GAME_BTN": {
		"ru": "Оценить игру",
		"en": "Rate the game"
	},
	"TOAST_RATE_OPENED": {
		"ru": "Спасибо! Открываем Google Play",
		"en": "Thanks! Opening Google Play"
	},
	"PAUSE_TAB_GENERAL": {
		"ru": "Общие настройки",
		"en": "General"
	},
	"PAUSE_TAB_MIC": {
		"ru": "Настройки микрофона",
		"en": "Microphone"
	},
	"CHAT_PLACEHOLDER": {
		"ru": "Сообщение...",
		"en": "Message..."
	},
	"COOP_CALLSIGN_PH": {
		"ru": "Введите имя (мин. 3)",
		"en": "Enter name (min. 3)"
	},
	"COOP_CALLSIGN_MIN": {
		"ru": "Минимум 3 символа",
		"en": "At least 3 characters"
	},
	"COOP_SKIN_LABEL": {
		"ru": "Скин",
		"en": "Skin"
	},
	"COOP_GATE_START": {
		"ru": "Начать",
		"en": "Start"
	},
	"COOP_QUICK_START": {
		"ru": "Быстрый старт",
		"en": "Quick Start"
	},
	"COOP_JOIN_GAME": {
		"ru": "Присоединиться к игре",
		"en": "Join Game"
	},
	"COOP_CREATE_LOBBY": {
		"ru": "Создать лобби",
		"en": "Create Lobby"
	},
	"COOP_PRIVATE_CODE": {
		"ru": "Код лобби",
		"en": "Lobby code"
	},
	"COOP_OPEN": {
		"ru": "Открытое",
		"en": "Open"
	},
	"COOP_CLOSED": {
		"ru": "Закрытое",
		"en": "Closed"
	},
	"COOP_CODE_AUTO": {
		"ru": "АВТО (4 симв.)",
		"en": "AUTO (4 chars)"
	},
	"COOP_CREATE_GAME": {
		"ru": "Создать игру",
		"en": "Create Game"
	}
}


func _ready() -> void:
	current_lang = "en"


func set_language(lang: String) -> void:
	if lang in SUPPORTED_LANGS:
		current_lang = lang
		language_changed.emit(current_lang)


func toggle_language() -> void:
	var idx := SUPPORTED_LANGS.find(current_lang)
	if idx < 0:
		idx = 0
	set_language(SUPPORTED_LANGS[(idx + 1) % SUPPORTED_LANGS.size()])


func t(key: String) -> String:
	return translate_for(key, current_lang)


func translate_for(key: String, lang: String) -> String:
	if lang in LocExtra.TRANSLATIONS:
		var extra: Dictionary = LocExtra.TRANSLATIONS[lang]
		if extra.has(key):
			return str(extra[key])
	if STRINGS.has(key):
		var entry: Dictionary = STRINGS[key]
		if entry.has(lang):
			return entry[lang]
		return entry.get("en", key)
	return key
