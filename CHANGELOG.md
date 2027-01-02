# Changelog

Notable changes to iris, newest first. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html). Each release's section becomes the text of its GitHub release.

## [Unreleased]

## [1.6.10] - 2027-01-02

### Оформление

- Обновили внешний вид приложения: основной интерфейс перевели на гротескный шрифт (моноширинный остался для цифр, таймкодов и счётчиков), смягчили углы у кнопок, карточек, постеров и контролов плеера, а аватарки стали круглыми.
- Сделали поверхности и разделители спокойнее в обеих темах: диалоги, шторки и меню теперь открываются в тоне текущей темы без яркой инверсии в темноте.
- Зелёный акцент остался только для живых статусов и прогресса, без длинных зелёных подписей и цветных рамок у кнопок.

### Исправления

- На главном экране каталога подборки больше не прыгают после загрузки, а кнопки «Перемешать» и «Другое» не переносятся на вторую строку при длинных названиях.
- В плеере до загрузки длительности серии вместо `0:00` показывается `--:--`.
- Уведомление об отмеченной серии в плеере больше не остаётся на экране после перехода на следующую серию.
- Упростили шапку на странице друга и поправили обрезку строк при прокрутке списков в профиле.

## [1.6.9] - 2027-01-01

### Каталог и поиск нового аниме

- Главный экран каталога теперь открывается с подборками вместо общей ленты: вверху «В этом сезоне» и «Прошлый сезон» с уже вышедшими сериями, ниже «Случайная подборка» с кнопкой «Перемешать» и «Скоро выйдут». После входа в Шикимори добавляются «Из запланированного» (только аниме, у которых уже вышли серии), «У друзей» с их недавними просмотрами и оценками под обложками, а также «Похожее на …» по вашим просмотренным с кнопкой «Другое».
- На ПК ряды можно листать стрелками по краям или колёсиком мыши с зажатым `Shift`, а страницу обновлять по `F5` или `Ctrl+R`.
- Нажатие на заголовок подборки со стрелкой, кнопку «Весь каталог» внизу или применение фильтров открывает привычную сетку каталога с нужными настройками, а кнопка «Назад» возвращает к подборкам.
- В фильтрах каталога появились оценка (6+, 7+, 8+), «Не в списке», «ТВ до 13 серий» и выбор первоисточника (оригинал, манга, ранобэ, визуальная новелла, игра).
- На странице аниме под разделом «Связанные» появился ряд «Похожее».

## [1.6.8] - 2027-01-01

### Плеер и онлайн-источники

- На iOS в режиме «Картинка в картинке» видео больше не дублируется на экране плеера: вместо него показываются название серии и кнопки «Вернуть плеер» и «Назад», а при сбое воспроизведения — экран ошибки. Вход и выход из этого режима стали плавнее и больше не сбрасывают буфер видео, так что серия не уходит в повторную буферизацию.
- Ускорили переход от выбора озвучки к списку серий и запуск онлайн-видео: списки серий не перезагружаются лишний раз при открытии, а сами видео стабильнее стартуют на медленном соединении.
- Переключение качества в онлайн-плеере стало быстрее — плеер больше не запрашивает список потоков заново для текущей серии. Если у серии есть несколько видеосерверов (например, Aksor и Kodik), в настройках плеера можно выбрать сервер вручную, а при сбое или зависании загрузки плеер сам переключится на запасной. Если смена качества или сервера не сработала, прежний выбор сохранится с уведомлением.
- Ошибки поиска, загрузки серий и воспроизведения теперь объясняют конкретную причину: нет подключения или проблема с VPN, видеосервер не отвечает, доступ ограничен, нет доступного видео или формат не поддерживается. Если онлайн-серия грузится дольше 10 секунд, плеер предупредит о медленном ответе сервера (а если у серии есть запасной сервер — напомнит, что его можно сменить в настройках).
- На экранах ошибок плеера и в разделе «Настройки → О приложении» появилась кнопка «Скопировать логи» — она копирует в буфер обмена последние события сети и плеера, чтобы проще было найти причину сбоя.

### Исправления

- На iOS перемотка на ±10 секунд в окне «Картинки в картинке» больше не ставит видео на паузу.
- Если аппаратный декодер не может вывести редкий формат видео (например, 10-битные серии на iOS, дававшие синий экран со звуком), плеер автоматически переключается на программное декодирование для этой серии, а на следующей снова использует аппаратное.
- Вернули выдачу AnimeJoy в онлайн-источниках после того, как сайт сменил домен ссылок на Шикимори.
- Починили воспроизведение в плеере Alloha на AnimeJoy и в 1080p через Aksor на YummyAnime.

## [1.6.7] - 2026-12-01

### Продолжить просмотр и навигация

- Кнопка «Продолжить» из истории, боковой панели и раздела «Недавно смотрели» теперь открывает плеер сразу, без лишнего перехода через список серий — серии запускаются быстрее, а на ПК после выхода из плеера вы возвращаетесь ровно туда, откуда пришли. Если серию не удастся открыть, прямо в плеере появится кнопка «Выбрать серию». «Смотреть дальше» после досмотренной серии по-прежнему открывает список серий.
- В боковой панели на ПК появились до трёх мини-обложек недавних аниме с полоской прогресса — они становятся цветными при наведении, по клику сразу продолжают просмотр, а по правому клику дают открыть страницу аниме или убрать запись. Кнопка под ними открывает всю историю, а в невысоком окне обложки сами сворачиваются в одну иконку.
- На телефоне нижняя панель теперь всегда остаётся на экране, кроме плеера: вкладки запоминают открытые страницы (включая настройки в профиле), а повторное нажатие на активную вкладку возвращает в начало.
- Подсказки на боковой панели на ПК теперь открываются справа в стиле приложения и сразу переключаются при движении курсора.

### Исправления

- На ПК при прокрутке левой колонки на странице аниме до конца прокрутка снова переходит на правую колонку — теперь и с тачпада, а не только с колёсика мыши.

## [1.6.6] - 2026-11-29

### Навигация на ПК

- Заменили верхнюю панель на узкую боковую панель слева с логотипом, разделами, настройками и кнопкой «Продолжить просмотр» — она остаётся под рукой на всех экранах, кроме плеера.
- Каждый раздел теперь запоминает открытые страницы при переключении вкладок, а повторный клик по активному разделу возвращает в начало.
- Добавили возврат назад по боковой кнопке мыши, `Alt+←` и `Esc` — по одному шагу назад (меню, поиск, открытые страницы), при этом `Esc` не закрывает плеер.

### Оформление

- Перевели тёмную тему на чисто чёрный фон для OLED-экранов и сделали разделители спокойнее.
- Перерисовали пиксельные иконки интерфейса и плеера — они стали чётче и аккуратнее.

## [1.6.5] - 2026-11-29

### Плеер

- Добавили точную перемотку: если потянуть палец вверх от полосы времени, скорость перемотки снижается до `0.5×` или `0.25×` (на ПК то же самое работает с зажатым `Shift`). Текущая глава теперь выделяется при наведении и перемотке, а на телефоне переходы между главами и смена скорости сопровождаются вибрацией.
- В расширенных настройках плеера появилось сглаживание градиентов, а выбор декодера стал компактным меню.
- Освежили контролы плеера: переключатели и ползунок громкости стали квадратными, при перетаскивании громкости над ползунком показываются проценты, а панели настроек и шторка серий получили одинаковый размытый фон.

### Исправления

- На ПК страница аниме стабильнее работает при быстром переключении между описанием, источниками и сериями, а при сужении окна с открытыми озвучками или сериями больше не пропадает название релиза и не съезжают отступы.
- Общий прогресс онлайн-загрузок на карточке аниме больше не показывает 100% раньше времени, а подсветка постеров и верхний край прокрутки у списков больше не залипают.

## [1.6.4] - 2026-11-26

### Загрузки

- На широких экранах слева вернулась компактная полка постеров с рамкой выбора, живым индикатором загрузки в углу и подсказкой со сводкой при наведении. Пропало дублирование названия аниме, убраны лишние разделители, добавлено плавное растворение списков при прокрутке, а ширина колонки серий адаптируется под экран.
- Причина ошибки и отсутствие пиров теперь отображаются прямо в строке серии, а дублирующий пункт «Состояние загрузки» убран из меню.
- Общий прогресс аниме в галерее и на полке постеров теперь учитывает все серии в очереди, а не только текущую.
- Кнопки паузы, продолжения и повтора в загрузках и очереди теперь дают лёгкий тактильный отклик на телефонах, а полоса прогресса в строке плавно скрывается при входе в режим выбора.

### Аниме и интерфейс

- На ПК выбор озвучек и серий открывается прямо на странице аниме рядом с закреплённой обложкой, с единой геометрией колонок и плавными переходами без моргания постера.
- Выровнены курсоры и подсветка рамок постеров при наведении, добавлено плавное растворение списков у верхнего края при прокрутке.
- Анимации интерфейса и плеера точнее учитывают системную настройку уменьшения движения и не сбрасываются при обновлении экранов.
- Вычитаны русская и английская локализации: поправлены склонения серий (например, «21 серия»), сокращены формулировки ошибок и выровнены подписи по всему приложению.

## [1.6.3] - 2026-11-24

### Обновления

- На iOS заработала проверка обновлений: при выходе новой версии появляется верхняя плашка и пункт проверки в разделе «Настройки → О приложении». Нажатие открывает шторку «Что нового» со списком изменений и кнопкой скачивания напрямую на файл `.ipa` в браузере (portable-версия на Windows теперь также показывает шторку «Что нового» перед переходом на скачивание).

### Плеер и серии

- В списке серий релиза, карточке «Продолжить / Следующая» и шторке серий в плеере появились метки «Филлер» и «Рекап», а также названия серий из Tenrai (MyAnimeList) для релизов без собственных названий. Собственные названия релиза сохраняются в приоритете.
- Обновлён экран выбора серий на ПК: слева закреплена колонка с обложкой, названием аниме, сводкой релиза и кнопкой «Продолжить / Следующая», справа — табличный список или сетка комфортной ширины. Выбор серий для скачивания поддерживает правый клик, диапазон по `Shift+Click` и выделение всех доступных серий по `Ctrl+A`.
- В настройках («Оформление → Список серий») появился выбор вида серий: «Авто» (список при наличии названий, иначе сетка), «Список» или «Сетка».

## [1.6.2] - 2026-11-23

### Источники и загрузки

- У релиза теперь один экран для просмотра и скачивания. Видно, какие серии вы посмотрели и какие уже скачались. Плеер открывает скачанную серию с устройства и сохраняет переход к следующей.
- Долгое нажатие на серию открывает выбор для скачивания. В меню «Выбрать» можно отметить следующие пять серий или непросмотренные. У релиза с одним файлом просмотр и скачивание собраны на одной карточке.
- Обновлён раздел «Загрузки»: на широких экранах и планшетах открывается двухколоночный вид с читаемым списком тайтлов слева, а на узких — сетка обложек с размером и полосой прогресса. У серий вместо пунктиров — чистые разделители, размер, скорость, прогресс и кнопка меню `⋯`, а в очереди поправлены карточки, выравнивание ошибок и быстрый переход к «Файлам» при нехватке места.

## [1.6.1] - 2026-11-22

### Настройки

- Названия аниме теперь по умолчанию подстраиваются под язык интерфейса (русские или английские; если перевода нет, остаётся ромадзи), а совпадающие подзаголовки больше не дублируются. В разделе «Оформление» можно задать свой вариант — по языку, русские, ромадзи или английские: он применяется в каталоге, на страницах аниме, в списках, в плеере, на системной панели, в «Продолжить просмотр» и в загрузках.

### Источники и плеер

- Исправлена ошибка запуска и скачивания старых серий из Kodik, которые доступны только до 480p: Iris больше не пытается открыть несуществующий поток 720p в режиме «Авто» и сразу выбирает рабочее качество.

### Интерфейс

- Выровнена подсветка при наведении на иконку настроек в верхней панели, кнопки действий в настройках и кнопку «Сбросить» в фильтрах каталога — теперь она симметрично окружает иконку и текст.

## [1.6.0] - 2026-11-21

### Настройки

- Появились настройки: на телефоне они открываются из профиля, а на ПК — окном поверх текущей вкладки по кнопке в верхней панели или `Ctrl+,`.
- В настройках можно подключить аккаунт AnimeJoy для онлайн-релизов со входом и управлять аккаунтом Шикимори: кнопка выхода переехала туда из шапки профиля, а вход со вкладки «Профиль» остался на месте.
- Тему и язык интерфейса теперь можно выбрать отдельно от системных, а для торрентов — задать предпочитаемый язык озвучки и субтитров.
- В разделе «О приложении» отображается текущая версия Iris и можно вручную проверить обновления.

### Интерфейс

- У кнопок во время выполнения и статусов загрузки появилась единая пиксельная анимация без многоточий, при открытии списка серий или файлов остался только индикатор загрузки, а при добавлении файла в очередь — квадратный индикатор.
- Обновлены плашка и окно обновлений: статусы скачивания, проверки и установки стали нагляднее и совпадают с разделом «О приложении», а ошибки показываются прямо у кнопок и не сбрасывают прокрутку списка изменений.
- На Android и iOS Iris теперь отвечает короткой вибрацией на смену вкладок, фильтров и настроек, выбор и открытие меню долгим нажатием, подтверждения и ошибки. В плеере вибрация сопровождает перемотку двойным касанием, изменение масштаба двумя пальцами и удержание для ускорения до 2×.
- В навигации появились тихие зелёные индикаторы: у вкладки «Загрузки» — пока идёт скачивание в фоне, и у иконки настроек — если обновление скрыли кнопкой «Позже» (в разделе «О приложении» его сразу можно открыть или проверить, не вышла ли версия новее).
- На Windows заголовок окна теперь следует теме Iris (светлой, тёмной или системной) и остаётся тёмным, пока открыт плеер, а положение, размер, развёрнутое состояние окна и позиция «картинки в картинке» сохраняются между запусками.

### Загрузки

- Онлайн-загрузки больше не сохраняют страницу ошибки вместо видео и не завершаются на неполном HLS-плейлисте — Iris повторяет попытку и при необходимости обновляет ссылку.

### Плеер

- В офлайн-плеере переход к следующей серии и список серий теперь ограничены выбранным аниме, даже если один торрент-сборник привязан к нескольким сезонам.
- Звук в плеере теперь плавно затухает и возвращается при паузе и продолжении, без резкого щелчка; при сворачивании без «картинки в картинке» и отключении наушников пауза срабатывает мгновенно.
- На Android, iOS и Windows можно поставить видео на паузу и продолжить просмотр кнопкой на наушниках или клавиатуре, а с системной панели — перемотать видео или открыть следующую серию, если она есть. Название аниме и серия видны на этой панели, а на телефоне ещё и на экране блокировки. При отключении наушников на Android и iOS Iris ставит видео на паузу.
- Панель «Аудио и субтитры» больше не закрывается после первого выбора — озвучку и субтитры можно переключить за один раз.
- Масштаб кадра («Вписать в экран» / «Заполнить экран») появился в настройках плеера, а на ПК переключается клавишей `Z`.
- Выход из «картинки в картинке» на Windows больше не сбрасывает таймер плашки «Продолжаем с…» и предложений пропуска.
- Выбор серий и шторка в плеере теперь строят список и сетку лениво, быстрее открываясь на длинных тайтлах, и сразу открываются на нужной серии.

### Каталог и поиск

- Каталог и поиск с фильтром по личному списку обновляются, когда смена статуса добавляет аниме в выборку или убирает его из неё; изменение оценки или числа серий при этом не сбрасывает прокрутку.
- При подгрузке следующих страниц тайтлы на границе больше не дублируются.
- В «Продолжить просмотр» разные аниме из одного торрента отображаются отдельными строками со своей историей, а скрытие одной из них больше не убирает остальные.
- В поиске выбор недавнего запроса сразу скрывает экранную клавиатуру.
- В таблице торрентов на широких экранах шапка остаётся на месте при прокрутке и сортирует список по клику на колонку; добавлена сортировка по размеру.
- На странице аниме на ПК прокрутка колёсиком над левой панелью плавно переходит на основную колонку, когда панель доходит до края.

### Шикимори и профиль

- Ссылки на персонажей в описаниях теперь открывают их страницы прямо в Iris.
- Оценка или смена статуса больше не сбрасывают и не перезаписывают просмотренные серии, если плеер в этот момент впервые добавляет аниме в список Шикимори.

## [1.5.1] - 2026-11-19

### Загрузки

- В очереди и при выборе серий стали заметнее номера, качество и статусы, а загрузки с ошибками теперь поднимаются наверх.
- В окне «Освободить место» проще отличить временные файлы от скачанных серий; если память закончилась, его можно открыть прямо из меню проблемной загрузки.
- Скачанные серии и онлайн-загрузки остаются доступны, даже если не запустился торрент-движок.
- На Windows теперь открывается только одно окно Iris, чтобы не повредить общую очередь.
- Дробные номера серий (вроде 12.5) отображаются целиком и идут по порядку, а файлы без номера вынесены в конец списка.
- Онлайн-загрузки стали стабильнее: для HLS выбирается ближайшее доступное качество в пределах лимита, пустые фрагменты скачиваются повторно, а плейлисты с отдельной аудиодорожкой больше не сохраняются без звука.
- При возобновлении MP4 проверяется целостность файла, прогресс больше не показывает 100% раньше времени, а после паузы следующая серия запускается только после остановки текущей.
- Офлайн-видео, очередь загрузок и установщики обновлений исключены из резервных копий Android и iOS.
- **Важно:** незавершённые HLS-загрузки со старым журналом один раз начнутся заново.

### Аниме, персонажи и профиль

- Обновлены страницы аниме и персонажей: на широком экране обложка или портрет с основными сведениями закреплены слева при прокрутке, а статус в списке и история просмотра находятся быстрее.
- В профиле Шикимори и на страницах друзей оценка переехала к названию, а прогресс просмотра и время следующей серии собраны в одну строку.
- Переключение между списком аниме и друзьями открывает начало вкладки, а категории меняются плавно, без моргания.
- Ручные правки числа просмотренных серий больше не перезаписываются при синхронизации с плеером и не теряются во время первой загрузки профиля.

### Источники и плеер

- Онлайн-озвучки оформлены отдельными карточками, а характеристики торрентов аккуратно переносятся на узких экранах.
- Качество видео отмечено плашками вроде «1080p» или «до 1080p» (один раз для релиза или у каждой серии, если оно отличается).
- Обновлены список серий, меню аудиодорожек и настройки субтитров: у текстовых субтитров (включая Alloha) починен полупрозрачный и плотный фон, а уведомления не перекрывают кнопки при крупном шрифте.
- Быстрое переоткрытие онлайн-плеера больше не ломает смену качества и обновление ссылок.
- В форме добавления своей раздачи можно повторить неудачное сохранение на месте, закрытие формы во время записи не закрывает экран источников, а при выборе слишком большого или нечитаемого файла вместо `.torrent` показывается понятная ошибка.

### Каталог и интерфейс

- Обновлены поиск, фильтры и оформление списков (убраны лишние стрелки в заголовках, поправлены разделители и запись больших чисел вроде «1180 серий»), а переходы и анимации по всему приложению стали плавнее.
- Удаление тайтла из «Продолжить просмотр» скрывает его целиком без возврата старой раздачи и не стирает сохранённые позиции просмотра.
- Исправлены подгрузка каталога после ошибки, навигация с клавиатуры (Tab, Enter, Page Down) и мгновенное обновление статуса и счётчика серий в «Моём списке».

### Под капотом

- При выходе из аккаунта отменяются отложенные запросы.
- При закрытии торрент-плеера завершается диагностическое HTTP-соединение, а при уходе со страницы источников отменяется поиск AnimeJoy.

## [1.5.0] - 2026-11-13

### Загрузки

- Очередь загрузок теперь открывается на отдельном экране. Серии можно переставлять вручную и отменять перемещение. Новый порядок учитывается и во время подготовки загрузки.
- Чтобы выбрать сразу несколько серий для скачивания, достаточно удержать одну из них. Отметить можно только доступные для скачивания серии. Из загрузок можно вернуться к тому же источнику за остальными.
- Несколько скачанных серий или целую озвучку теперь можно удалить за одно подтверждение. Если какие-то файлы не удалились, они останутся выбранными — не придётся отмечать их заново.
- Кнопка «Файлы» позволяет выбрать скачанное для удаления и очистить временные файлы просмотра. Из очереди через «Файлы» можно открыть экран скачанных серий выбранного аниме и вернуться в библиотеку.
- Если в начале скачивания онлайн-серии происходит краткий сбой, Iris повторяет попытку. Исправили скачивание некоторых серий, которые раньше можно было только смотреть.
- Экранный диктор теперь различает разные релизы одной серии в очереди и только один раз сообщает о завершении загрузки или ошибке.

### Каталог и поиск

- Выбранные фильтры теперь собраны в одну прокручиваемую строку. Снять фильтр можно нажатием в любом месте его плашки.
- Меню фильтров стало компактнее и показывает количество найденных аниме. Для 50 и более результатов отображается «50+». Во время загрузки вместо числа появляется пиксельный шум, а подпись «Показать» остаётся на месте.
- При открытии поиска сразу видны недавние запросы. Удаление запросов и фильтров сопровождается пиксельным растворением. История и результаты сменяются тем же переходом.
- На узких экранах поиск стал удобнее: поправили расположение элементов, подписи кнопок и контраст выбранных фильтров. Когда строка поиска пуста, по центру появляются иконка и подсказка.
- Кнопка «Продолжить просмотр» больше не смещается: на компьютере она отображается с подписью, а на телефоне — только с иконкой. В её меню появился переход на страницу аниме.

### Плеер

- Настройки субтитров скрываются, если нет отдельной дорожки, а выбор аудио — если дорожка всего одна. При подключении внешних субтитров меню обновляется автоматически.
- Убрали кнопки перемотки на 10 секунд.
- Обновили уведомления и подсказки во время просмотра.
- Яркость на низких значениях теперь регулируется точнее.
- После окончания серии и перемотки назад снова можно выбирать аудиодорожки и настраивать субтитры. Плеер учитывает последнее выбранное качество, даже если одновременно меняется декодер.

### Интерфейс

- Обновили шрифты: теперь в интерфейсе используются Medeo Mono и Medeo Sans, а в заголовках категорий каталога — Medeo Pixel Grid.
- Привели меню и диалоги к единому стилю. Надписи на кнопках теперь набраны шрифтом Medeo Mono.
- Уменьшили заголовки категорий каталога. Выровняли постеры относительно строки поиска, а год выпуска и оценку — по высоте в ряду.
- Серии без названий на экране выбора теперь отображаются сеткой.

### Шикимори и профиль

- Обновили экран входа в Шикимори.
- Изменение статуса или оценки больше не сбрасывает серии, которые плеер отметил во время сохранения.
- Исправили ошибку, из-за которой после выхода или входа в другой аккаунт иногда возвращался предыдущий.
- При выходе из Шикимори фильтры «Мой список» теперь сбрасываются, даже если каталог ещё загружается.
- Список в профиле теперь подгружается автоматически, даже если ещё не заполнил всю высоту окна.

## [1.4.12] - 2026-11-02

### Изменено

- Улучшена загрузка некоторых видео на AnimeJoy.

## [1.4.11] - 2026-11-01

### Изменено

- Для Iris теперь нужен Android 9 или новее.
- Обновлён движок воспроизведения mpv/FFmpeg на Android, iOS и Windows. В новых сборках FFmpeg исправлены ошибки при продолжении HLS-видео с сохранённой позиции.

### Исправлено

- При подключении к Alloha Dart больше не добавляет свою строку к браузерному User-Agent. Страница плеера, WebSocket, видео и субтитры используют один и тот же User-Agent.
- В сообщении о старте серии для Alloha исправлены время отправки и начальное значение субтитров.
- В журнале Alloha теперь видны причина отказа сессии и HTTP-коды ошибок видео и субтитров.

### Известные ограничения

- Alloha иногда завершает сессию с кодом 4005 или отклоняет запрос субтитров с ошибкой 403.

## [1.4.10] - 2026-10-31

### Исправлено

- Исправлена загрузка некоторых серий AnimeJoy через Alloha, когда сервер субтитров отклонял запрос приложения.

## [1.4.9] - 2026-10-31

### Добавлено

- В AnimeJoy появились Alloha и Kodik для просмотра с субтитрами. Если для одного перевода доступны несколько плееров, сначала используются «Наш плеер» и AllVideo, затем Alloha и только после него Kodik.
- Когда в Alloha доступны нужные дорожки, приложение выбирает японскую озвучку и русские субтитры. При скачивании серии субтитры сохраняются рядом с видео.

### Исправлено

- При переключении серий запоздалое открытие больше не подменяет уже выбранную серию.
- AnimeJoy находит аниме, которые раньше могли не появляться в источниках: приложение не распознавало некоторые ссылки на Shikimori.

### Известные ограничения

- Сервер субтитров Alloha иногда возвращает ошибку 403.

## [1.4.8] - 2026-10-29

### Added

- Picture in picture is available from the player controls on iOS 15 and later, with play/pause, seeking, subtitles and return to the player. Playback in this mode has not yet been tested on an iPhone.

### Changed

- Continue watching opens from a button beside the catalog filters: a compact popup on desktop and a bottom sheet on phones, with covers, playback times and the existing resume and remove actions. During search, a Close icon replaces this button to cancel search without an additional text button.

### Fixed

- Player notices and episode offers share a common height and baseline during playback. Notices still rise above the title when paused, and offers fade in on first appearance.
- Windows picture-in-picture separates Close in the upper-right corner from Return to player in the lower-right corner.
- Resuming an HLS download no longer creates a damaged video when its playlist changes or saved data is missing. Older partial downloads that cannot be verified restart safely.
- Interrupted MP4 downloads no longer appear complete when the video server reports a different or unknown file size.
- Late replies from cancelled or closed online episode pickers and playback requests no longer replace the current episode list or break the next episode.
- Sign-in no longer succeeds after its session expires, and delayed account replies leave a newer session intact.
- Requests retried after signing out no longer send the previous account's token.
- A secure-storage failure during sign-in now shows an error instead of leaving the profile loading indefinitely, even if cleanup also fails.
- Player controls auto-hide again after entering or leaving picture in picture with the mouse on Windows.
- Catalog and search results prefetch after layout and window resizing, filling wide windows without waiting for a scroll. Failed pages wait for an explicit retry.

## [1.4.7] - 2026-10-18

### Added

- Watched-episode marks are saved on the device before sending to Shikimori and retried silently after network failures, app restarts and returning to Iris. Each account keeps its own queue; confirmed resets and new rewatches on Shikimori cancel older pending marks.
- Windows releases include a per-user installer alongside the portable ZIP. Installed copies download and verify updates inside Iris, show release notes in a scrollable dialog, and save playback progress and the download queue before Restart and update.

### Fixed

- AnimeJoy searches include later result pages, so older titles such as the first Sword Art Online season are no longer missed. A failed later page does not hide a matching release already found.
- AnimeJoy reads episodes nested under player and episode-range tabs, keeping the site's translation groups separate.
- AnimeJoy article parts of the same anime and translation appear as one ordered episode list. Unnamed parts stay separate from named translations, and saved links reopen the selected variant.

## [1.4.6] - 2026-10-17

### Fixed

- A cancelled online episode can no longer replace the current episode when its delayed response arrives. Changing quality or renewing a stream keeps the selected episode.
- Pausing or deleting an online download no longer waits for a slow provider's metadata or video link. The queue can continue immediately, and delayed responses cannot restart the cancelled task.

## [1.4.5] - 2026-10-17

### Added

- Android updates download inside Iris, with release notes, progress, cancellation and retry. Verified APKs open in Android's system installer, including the install-source permission flow, and remain available after restarting the app.
- Releases include an unsigned iOS IPA, built on macOS without Apple signing credentials. Sign the IPA before installing it on an iPhone or iPad.

### Fixed

- The online sources list no longer replays its transition as other providers answer or finish searching.
- AnimeJoy shows the known maximum quality from its playlist links without extra player requests. Unknown qualities remain hidden.
- Downloads keep their files available when an iOS update or restore changes the app's data-container path. Existing records resolve their relative paths against the current app directory, preserving completed files and resumable progress.

## [1.4.4] - 2026-10-16

### Added

- AnimeJoy online sources, matched by Shikimori ID, with its own player and AllVideo in the existing player and offline downloads. The two mirrors share one episode list; embedded ads and other players are ignored.
- Picture in picture on Windows: the player becomes a small, borderless, resizable window above other apps, with play/pause and a way back to the previous window. It stays inside the monitor's work area when moved. Closing picture in picture returns to the previous window and pauses playback.

### Changed

- Empty Downloads shows a centred explanation of offline viewing and an Open catalog button on phones and desktop. The redundant zero-title counter and divider are removed; storage remains available in More.

### Fixed

- Local playback no longer shows a constant zero download speed or torrent peer count. Decoder and memory details remain available in Technical details.

## [1.4.3] - 2026-10-16

### Changed

- A downloaded title keeps its name available while scrolling: phones show a compact cover and title after the full header scrolls away; Windows keeps the selected title above its episodes.
- Episode rows show the saved playback position and total duration. Release headings show the source and known video quality, with differing qualities beside the corresponding episodes.
- The title menu opens the anime page. Download status keeps live transfer details and failure guidance; completed episodes keep their playback and delete actions.

## [1.4.2] - 2026-10-15

### Changed

- Downloads uses a cover gallery on Android and iOS, and a selectable poster rail beside episodes on Windows. In narrow desktop windows, covers move above the episode list.
- Phone gallery cards align their title and episode-count areas, with small status badges and a separate large-text layout. Completed titles omit the badge; failures remain visible alongside active downloads.
- Episode rows keep an even height. Active downloads show a percentage beside Pause when their size is known; Information holds live sizes, speed, time left, selected quality and failure guidance. Watch marks and resume positions stay visible in the list.
- Storage and cache controls move into the library's More menu. Older downloads gain covers in the background without delaying the local list.

### Fixed

- Long resume positions stay within download rows on very narrow screens with large text; their full value remains in Information.

## [1.4.1] - 2026-10-14

### Added

- Downloads is an offline title library: open an anime to see its releases and episodes, watch progress and selected download quality, or delete all its downloads with confirmation. The picker can queue the remaining episodes together and play a completed one.
- Desktop player: hold Space to play at 2× until you let go; a tap still plays or pauses.

### Changed

- Downloads uses the existing row animations: added titles and episodes develop in, removed ones dissolve and close their space. Reading the initial list and updating progress do not replay that animation.
- On a phone, pinching to fill the screen zooms the video smoothly instead of snapping, and subtitles stay whole while it does.

### Fixed

- Simultaneous cancellation of metadata pickers releases their shared torrent instead of leaving it unowned.
- Opening a download carries the already-known Shikimori episode count into the player without a network request.
- The player does not offer a Shikimori mark after the session ends while its account listener is still catching up.
- An account response arriving after session expiration cannot sign the app back in during startup restore.
- An anime moved into the profile's shown status while another page loads appears after a quiet refresh.
- Canceling a torrent picker while another picker awaits the same metadata no longer removes their shared torrent.
- Download quality choices visibly disable while a batch is added instead of appearing to accept ignored taps.
- Tapping another episode while Download remaining is adding files cannot overtake the batch's episode order.
- Local online playback keeps episode numbers and titles, including specials, so episode order and Shikimori watch marks match streaming.
- The delete-all icon in Downloads has a wider lid separated from the bin, so it is easier to recognise at button size.
- Empty Downloads points to an anime's sources instead of the removed Torrents section.
- Continue and Play next use downloaded episodes of the selected release before preparing a network source; an unfinished episode missing locally falls back to that original source.
- A downloaded episode opens with the other completed episodes of the same release, so Next and the episode drawer keep playing local files.
- Bottom navigation labels keep a gap between them on narrow phones with large text.
- Continue watching shows one entry per anime even after changing torrent or dub, keeping the latest useful progress.
- Changing accounts no longer lets a late Shikimori list response replace the current account's status or episode count, including signing back into the same account. The player clears pending mark and undo notices when the session ends.
- Scrolling a profile list no longer skips titles after several entries leave that status, including changes made while another page loads.
- Android: closing the app clears a download notification even after the system has stopped its foreground service.
- AniLibria: an unavailable release no longer hides an error loading another when neither has an episode to play; the source search offers Retry.
- Android: a downloaded episode opened soon after the app starts no longer crashes the app. The player asked mpv for its state before mpv was ready, which first showed with downloads, since a file on disk opens at once.

## [1.4.0] - 2026-10-13

### Changed

- The download picker stays open: tap each episode to queue it, and its row shows the download filling up, then a check. It no longer jumps to the Downloads tab after the first one, so a season for the road is a tap per episode.
- A file whose chapters are only numbered ("Chapter 01", "Chapter 02"…, as disc rips usually come) shows the opening and ending from AniSkip on the timeline when AniSkip knows them, instead of the numbered chapters.

### Fixed

- Skip opening, "+85 s" and Next episode appear once the video has actually started, and their few seconds on screen pass only while it plays: not before the picture moves, not while paused or loading. Resting the pointer on one fills its bar back up smoothly instead of jumping.
- With the system's animations turned off, the player's offers and notices stayed less than half a second, too short to tap "Mark episode on Shikimori?". They last their full time again.
- The Shikimori mark notice shown right after the resume notice no longer stays on screen until tapped.
- A file whose chapters name only the ending (or only the opening) still offers Skip opening from AniSkip, and an ending chapter counts even when the chapters are read before the file's length.
- After Try Again or a change of quality, the offers wait for the picture again instead of counting down behind the loading spinner.
- On a phone, leaving the app without picture in picture (iOS, older Android, or picture in picture turned off) pauses the video instead of playing and streaming on unseen.
- Stepping 10 s while an episode is still starting no longer throws away the resume position.
- On desktop, the arrow keys and other player keys no longer seek or change the volume while the episodes drawer is open.
- Episodes 480, 720, 1080 and so on of long series (One Piece, Detective Conan) are recognised in file names, so watching them marks the Shikimori list.
- Scrolling further down a list in the profile no longer skips an anime after another one left that list on another screen.
- Changing a title's status or score while its removal from the list is still on its way no longer leaves the page and Shikimori disagreeing. A change that seemed to fail but reached Shikimori shows as saved after a moment, and switching accounts while a change is saved no longer leaves the next one stuck.
- A Shikimori session revoked on the site no longer fails the first page of the catalog; it loads as for a guest.
- A Shikimori "try again later" with a long wait fails at once rather than leaving a spinner turning for that long.
- A short network drop no longer fails every queued online episode one after another; the download waits for the network for a couple of minutes.
- If downloads could not start when the app opened, they start again on the next use instead of failing until the app restarts.
- The downloads list is no longer emptied when the file that keeps it cannot be read for a moment; a damaged one is kept aside.
- Online downloads in mp4 no longer flood the Downloads tab with progress updates.
- Android: the download notification no longer stays behind with nothing downloading, nor after the app is closed; closing the app ends the download, which goes on at the next launch.
- Rows added to a list no longer replay their opening animation when another row comes or goes above them.
- The source tabs (Online, Torrents, Mine) wrap onto a second line in very large text instead of running off a narrow screen.
- A downloads list that cannot be saved (a full disk) no longer stalls the queue with a torrent fetching every file instead of the chosen one. The list is saved again later.
- Android: the app no longer crashes when a download's progress updates after the system stopped the download service, and queued downloads keep the service from one to the next while the app is in the background.
- When undoing an episode mark fails, the player says so and its Retry tries the undo again. It said the mark had failed, and Retry marked the episode once more.
- An online release that fails to load no longer hides the other releases of the same anime from that site.
- Leaving a torrent within a moment of opening it no longer leaves it downloading in the background until the next launch.
- A torrent removed from a title's Mine tab while out of sight no longer comes back as a row that still opens it.
- Ctrl+4 on a desktop no longer raises an error: there are three sections, on Ctrl+1 to Ctrl+3.
- The app opens even when the torrent engine fails to start or the downloads list cannot be read. It stayed on a blank screen; now only torrents and downloads report the problem.
- An episode downloaded as one mp4 file carries on after a dropped connection, as segmented episodes do. It failed at once and had to be retried by hand.
- Signing out while the Shikimori session was being renewed could sign you back in once the renewal came back, then on the next launch too.
- A title's page and its sources page show the episodes the player just marked in your Shikimori list. They kept the count from when they opened, so the next "+" on the page could lower it.
- From the second episode on, and after a quality change, the player waits for the new file's first frame again. It counted the first file's frame, so "Start over" was ignored, the 45-second startup timeout never fired and the loading label went early.
- Closing a paused torrent video on Windows no longer hangs for five seconds before the stream is let go.

## [1.3.0] - 2026-10-12

### Added

- Your own torrents are added to an anime from its sources page, as a magnet link or a `.torrent` file, and show on its Mine tab. What plays from them is known to be that anime: Shikimori marks, AniSkip and Continue watching work as for found torrents.

### Removed

- The Torrents tab. Torrents saved there without an anime are not kept.

## [1.2.1] - 2026-10-12

### Fixed

- The halftone cover on a title's page keeps the same detail at any size. On phones it was much coarser than on a desktop.
- The time above the player's timeline no longer breaks onto a second line on Android, where it was measured in the wrong font.
- Watching the last episode of an anime that was planned, on hold, dropped or not in the Shikimori list marks it completed. It stayed as watching, as with a film watched straight from its page.

## [1.2.0] - 2026-10-12

### Added

- The player's timeline is divided into parts: by the file's chapters, or around the opening, ending and recap from AniSkip. Seeking shows the part's name next to the time.
- Picture in picture on Android: from the player's button, or by itself when leaving the app while a video plays. The small window has a play/pause button; closing it pauses.

### Changed

- The update notice sits at the top of the tab pages. On phones it was above the bottom tabs.
- Android debug builds install as a separate app, "iris dev", so a local build never replaces a release or its data.

### Fixed

- Japanese names on character pages are shown in the bundled Noto Sans CJK font on every platform.

## [1.1.1] - 2026-10-12

### Changed

- Android releases come as one APK per processor type (arm64-v8a, armeabi-v7a, x86_64) plus a universal APK. The arm64 APK is about half the size of the previous single APK. The app offers the update for its own processor.

## [1.1.0] - 2026-10-12

First published release.

### Added

- Catalog: popular titles from Shikimori, search, and filters by type, status, genre, season, rating and episode length.
- Title pages: details, description, dubs, related titles, characters and character pages, and Shikimori friends who have the title.
- Online sources (AniLibria, yummy_anime) and torrents from Nyaa, plus user-added magnet links.
- Player: the app's own full-screen controls, audio and subtitle tracks, subtitle styling, playback speed, decoder choice, opening skip, next-episode prompt and resume. Torrents stream without a full download.
- Downloads of torrent files and online episodes, resumed after a pause, an error or a restart.
- Shikimori sign-in: list status, score and episodes, and episodes marked as watched from the list.
- Update notice on Android and Windows when a newer release is published.
- App icon.

[Unreleased]: https://github.com/kstkarus/iris/compare/v1.6.10...HEAD
[1.6.10]: https://github.com/kstkarus/iris/compare/v1.6.9...v1.6.10
[1.6.9]: https://github.com/kstkarus/iris/compare/v1.6.8...v1.6.9
[1.6.8]: https://github.com/kstkarus/iris/compare/v1.6.7...v1.6.8
[1.6.7]: https://github.com/kstkarus/iris/compare/v1.6.6...v1.6.7
[1.6.6]: https://github.com/kstkarus/iris/compare/v1.6.5...v1.6.6
[1.6.5]: https://github.com/kstkarus/iris/compare/v1.6.4...v1.6.5
[1.6.4]: https://github.com/kstkarus/iris/compare/v1.6.3...v1.6.4
[1.6.3]: https://github.com/kstkarus/iris/compare/v1.6.2...v1.6.3
[1.6.2]: https://github.com/kstkarus/iris/compare/v1.6.1...v1.6.2
[1.6.1]: https://github.com/kstkarus/iris/compare/v1.6.0...v1.6.1
[1.6.0]: https://github.com/kstkarus/iris/compare/v1.5.1...v1.6.0
[1.5.1]: https://github.com/kstkarus/iris/compare/v1.5.0...v1.5.1
[1.5.0]: https://github.com/kstkarus/iris/compare/v1.4.12...v1.5.0
[1.4.12]: https://github.com/kstkarus/iris/compare/v1.4.11...v1.4.12
[1.4.11]: https://github.com/kstkarus/iris/compare/v1.4.10...v1.4.11
[1.4.10]: https://github.com/kstkarus/iris/compare/v1.4.9...v1.4.10
[1.4.9]: https://github.com/kstkarus/iris/compare/v1.4.8...v1.4.9
[1.4.8]: https://github.com/kstkarus/iris/compare/v1.4.7...v1.4.8
[1.4.7]: https://github.com/kstkarus/iris/compare/v1.4.6...v1.4.7
[1.4.6]: https://github.com/kstkarus/iris/compare/v1.4.5...v1.4.6
[1.4.5]: https://github.com/kstkarus/iris/compare/v1.4.4...v1.4.5
[1.4.4]: https://github.com/kstkarus/iris/compare/v1.4.3...v1.4.4
[1.4.3]: https://github.com/kstkarus/iris/compare/v1.4.2...v1.4.3
[1.4.2]: https://github.com/kstkarus/iris/compare/v1.4.1...v1.4.2
[1.4.1]: https://github.com/kstkarus/iris/compare/v1.4.0...v1.4.1
[1.4.0]: https://github.com/kstkarus/iris/compare/v1.3.0...v1.4.0
[1.3.0]: https://github.com/kstkarus/iris/compare/v1.2.1...v1.3.0
[1.2.1]: https://github.com/kstkarus/iris/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/kstkarus/iris/compare/v1.1.1...v1.2.0
[1.1.1]: https://github.com/kstkarus/iris/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/kstkarus/iris/releases/tag/v1.1.0
