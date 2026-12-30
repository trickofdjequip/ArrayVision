# ArrayVision

Нативное iOS-приложение для просмотра проектов акустических систем из **d&b ArrayCalc** (`.dbpr`) и **L-Acoustics Soundvision** (`.xmlp` / `.xmls`).

Приложение показывает 3D-геометрию, а также отдельную вкладку с координатами и углами громкоговорителей.

**Версия 1.1.5.**

## Возможности

- **3D-вид** (SceneKit): зал, балконы, поверхности, боксы, массивы и отдельные кабинеты.
- Вращение/зум камеры, предустановки Overview, Front, Top, Side, Full scene, фокус на массиве.
- Ортогональные виды Top / Front / Side и перспективный Overview — как в 3D Scene Soundvision.
- **Долгое нажатие на View** открывает быстрое меню из трёх видов: Overview, Top, Front. Обычное нажатие — полная панель настроек.
- Панель **View**: камера, слои (зал, сетка, легенда) и направления.
- **Направления каждой колонки** — отдельная стрелка от каждого кабинета; можно отключать целиком или по группам (PA, FF, OF, SUBS / системы ArrayCalc).
- Легенда групп и подпись выбранного массива.
- Нажатие на громкоговоритель — подсветка, подпись и карточка с углами, риггингом и таблицей кабинетов.
- **Вкладка Sources**: группы, модели, количество, координаты, углы Pan/Tilt/Roll, сплей, задержки, уровни. Поиск.
- **Сплей d&b** виден сразу: `Σ сплей` в шапке массива и колонка Splay в таблице; если `SplayAngle` пустой, он считается по разнице вертикальных углов.
- **Линки кабинетов**: в таблице слева рисуются скобки для кабинетов на одном канале усиления. У ArrayCalc это `DeviceId/AmplifierChannel/Linked`, у Soundvision — `amplification/units`. В шапке массива показывается количество цепочек.
- **Таблица кабинетов**: по умолчанию компактная — `# / Модель / Сплей` (у ArrayCalc также `Верт.`), кнопка **Details** раскрывает X/Y/Z, `Horiz.`, `Vert.`, `Roll`, задержку и уровень, кнопка **Summary** возвращает компактный вид. Детальный режим доступен и для ArrayCalc, и для Soundvision (у Soundvision X/Y/Z показываются в родных осях Soundvision).
- **Карточка источника** переработана: блок «Rigging & frame» (рама и бар) сразу под названием/типом, чипы `Horiz.`/`Vert.`/`Roll`, таблица кабинетов и `Bottom elevation` внизу; координаты X/Y/Z и столбец «Cumul.» убраны из основной карточки. Вторичные rigging-элементы показываются строкой «Also: …».
- **Кнопка Data** в 3D открывает вкладку Sources, сбрасывает поиск, раскрывает нужный массив, включает детальный режим и прокручивает к нему.
- **Bottom elevation**: в карточке источника и на вкладке Sources показывается нижняя отметка массива — у ArrayCalc из `HeightLowestEdge`, у Soundvision по мешам рендера Soundvision.
- **Рама и подвес**: у Soundvision — рама, pin hole A/B, pickup holes на планке (`motor_positions`; оба номера по возрастанию: K2 — 1…21, Kara — 0…16), количество K2-BAR, положение/инверсия; у ArrayCalc — `FlyingFrame`, угол, пикеты F/R/S и вес. Разбираются все rigging-элементы кластера (второй M-BUMP между секциями, KARA-PULLBACK, L2 R1014+R1048 как L2-BUMP + L2-BAR и другие). Рамы и бары L-Acoustics и d&b рисуются в 3D: П-образные бамперы с боковыми лапами, бары (K2-BAR, M-BAR/M-BARi, L2-BAR, RIGBAR, LIFT-бары и др.), `_Inv`-варианты (бампер остаётся на массиве, вперёд смещается бар), A-образные рамы d&b и Q-рама-«лестница».
- **Размеры и силуэты кабинетов L-Acoustics** берутся из официальных спецификаций, CAD-чертежей и мешей Soundvision; A-серия (A10/A10i/A15/A15i Focus/Wide, смешанные массивы), ARCS и Q1-клин посажены по данным SoundVision/ArrayCalc.
- **Вкладка Venue**: объекты геометрии (включая все поверхности сцены Soundvision), размеры, количество треугольников, метаданные проекта и предупреждения чтения.
- Импорт из «Файлов», AirDrop, «Открыть в…»; файлы, положенные в `Documents/Inbox`, импортируются при запуске.
- Всё локально: без аккаунтов и аналитики. Сеть используется только для проверки обновлений по кнопке.

## Скриншоты

| 3D View | Sources and amplifier chains |
| --- | --- |
| ![3D View](docs/3d-soundvision.png) | ![Sources](docs/arraycalc-chains.png) |

## Поддерживаемые форматы

### Soundvision `.xmlp` / `.xmls`

Файл — XML, зашифрованный AES-256-CBC. Приложение расшифровывает его тем же способом, что и Soundvision, и разбирает:

- `scene` → `surface`, `balcony`, `revolution`, группы;
- `physical_configuration` → группы → кластеры → кабинеты;
- позицию и ориентацию кластера, межэлементные углы, модели.

Особенности:

- Soundvision хранит **позицию кластера** и **углы кабинетов**, но не координаты каждого кабинета. В 3D позиции кабинетов рассчитываются приблизительно по высоте корпуса и углам сплея; в данных это явно отмечено.
- Рама/отверстие Soundvision берутся из модели rigging-элемента, например `K2-BUMP_HoleA_1xK2-BAR_Inv`: рама `K2-BUMP`, pin hole `A`, положение `1×K2-BAR`.
- Разбираются все rigging-элементы кластера, а не только первый: второй M-BUMP между секциями, KARA-PULLBACK, L2 R1014+R1048 (как L2-BUMP + L2-BAR), бары и `_Inv`-варианты.
- Pickup holes на планке Soundvision берутся из `motor_positions`: два мотора — два номера отверстий (например `0 20` или `9 0`), показываются по возрастанию.
- Линки Soundvision берутся из `physical_configuration/amplification/units`: `source uid` указывает на кластер, `indices` — на кабинеты одного канала.
- Координаты в списке показываются в системе Soundvision: `X = -internalX`, `Y = internalZ`, `Z = internalY` (Z — высота).
- В 3D-виде ось Y направлена вверх; геометрия зала пересчитывается из внутренней системы.
- **`enabled=0` в Soundvision не означает «скрыто»**: многие видимые поверхности зала имеют `enabled=0`. Поверхности сцены показываются из всех групп сцены независимо от `visible` (исключаются только `disabled`) — так отображается зал, импортированный из CAD, включая слои с `visible=0`. Для `balcony` и `revolution` флаг `visible` по-прежнему учитывается.

### ArrayCalc `.dbpr`

Файл — база SQLite. Читаются таблицы:

- `ProjectInformation`, `SourceGroups`, `SourceGroupsAdditionalData`;
- `Cabinets`, `CabinetsAdditionalData`, `Devices`, `AmplifierChannels`;
- `FlyingFrames` — рама, угол, отверстия/пикеты;
- `VenueObjects`, `VenueObjectPoints`.

Координаты кабинетов берутся напрямую (`OriginX/Y/Z`), углы — `HorizontalAngle`, `VerticalAngle`, `RotationAngle`, `SplayAngle`. Если `SplayAngle` пустой, сплей считается по разнице вертикальных углов соседних кабинетов. Цепочки усиления строятся по `DeviceId` + `AmplifierChannel` (и `Linked`). Рама/пикеты — из `FlyingFrames`.

Система координат ArrayCalc: `X` — глубина, `Y` — поперечная ось, `Z` — высота. В 3D: `(x, y, z) = (Y, Z, X)`, ось Y вверх.

## Сборка

Требования: Xcode 16+, iOS 17+, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

Готовый `ArrayVision.xcodeproj` уже лежит в папке — можно открыть сразу. XcodeGen нужен только после изменения `project.yml`.

```bash
brew install xcodegen
cd ArrayVision
xcodegen generate
open ArrayVision.xcodeproj
```

В Xcode выберите свою команду разработчика (Signing & Capabilities) и запустите на устройстве или симуляторе.

Проверка компиляции без подписи:

```bash
xcodebuild -project ArrayVision.xcodeproj \
  -scheme ArrayVision \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

## Готовая сборка 1.1.5

Готовый неподписанный IPA `ArrayVision-1.1.5-unsigned.ipa` публикуется в разделе **Releases** репозитория. В git он не хранится, чтобы не раздувать историю. Описание релиза и SHA-256 — в [`RELEASE_NOTES.md`](RELEASE_NOTES.md).

- IPA не содержит подписи и профиля — при установке Sideloadly подписывает его вашим Apple ID.
- С бесплатным Apple ID приложение работает 7 дней; затем нужно переподписать/переустановить IPA. Данные при переустановке поверх сохраняются.
- Для iPhone автообновление в Sideloadly бесплатное; для установки на Mac (Apple Silicon) оно доступно только через Patreon.
- Уже импортированные проекты с сохранённым исходным файлом обновляются автоматически при открытии; если исходник не сохранён, приложение попросит импортировать его заново.

## Установка через Sideloadly

Sideloadly — сторонняя утилита для подписи и установки IPA на iPhone/iPad без jailbreak. Понадобятся Mac или Windows, кабель и бесплатный Apple ID.

**Системные требования:** iPhone или iPad с iOS 17.0+, arm64; macOS 10.15+ или Windows 10/11; USB-кабель; Sideloadly 0.80+; интернет для входа в Apple ID. Для сборки из исходников — macOS, Xcode 16+, XcodeGen и iOS 17 SDK. IPA собран для реальных устройств, не для симулятора.

1. Скачайте IPA из **Releases** и установите [Sideloadly](https://sideloadly.io/).
2. Подключите iPhone кабелем, разблокируйте и нажмите **Trust**.
3. Перетащите IPA в Sideloadly. В поле **iDevice** выберите iPhone, а не «Apple Silicon».
4. Введите свой Apple ID и пароль (данные вводятся только в Sideloadly и уходят в Apple).
5. Нажмите **Start** и дождитесь окончания установки.
6. На iPhone откройте **Настройки → Основные → VPN и управление устройством**, выберите свой Apple ID и нажмите **Доверять**.
7. Если включён **Developer Mode** (iOS 16+), разрешите его в **Настройки → Конфиденциальность и безопасность → Режим разработчика**.

Чекбокс **AutoRefresh** слева от кнопки Start включает автоматическую переподпись. Для iPhone он бесплатный.

### Юридические замечания

- Проект **некоммерческий**. Установка, подпись, запуск и использование приложения, а также любые изменения на устройстве выполняются **на страх и риск пользователя**. Автор не несёт ответственности за ущерб, потерю данных, ограничения аккаунта или иные последствия.
- Установка собственного или свободно распространяемого IPA на собственное устройство через Sideloadly — это не jailbreak и не взлом; приложение подписывается вашим Apple ID.
- Соблюдайте условия Apple Developer Program и лицензию Apple: не используйте чужие сертификаты, профили и Apple ID, не обходите ограничения Apple.
- ArrayVision не содержит и не распространяет проекты, пресеты, ПО или товарные знаки d&b audiotechnik и L-Acoustics. Демонстрационные файлы не входят в поставку.
- Проект не связан с Apple, Sideloadly, d&b audiotechnik и L-Acoustics. Автор не несёт ответственности за использование приложения и возможные ограничения аккаунта.
- Это не юридическая консультация; проверяйте требования Apple и законодательство своей страны.

## Лицензия

Проект распространяется по лицензии **MIT**. Можно свободно использовать, изменять, собирать и распространять приложение и его исходники, в том числе в виде IPA, при сохранении уведомления об авторских правах. Полный текст — в файле [`LICENSE`](LICENSE).

## Структура

```
ArrayVision/
├── project.yml                     # XcodeGen-конфигурация
├── docs/                           # скриншоты
├── Tools/ParseCheck/               # CLI-проверка парсеров
├── ArrayVisionUITests/             # UI smoke-тесты
└── ArrayVision/
    ├── App/ArrayVisionApp.swift
    ├── Core/
    │   ├── Models.swift            # проекты, массивы, геометрия
    │   ├── Crypto.swift            # AES-256-CBC для .xmlp
    │   ├── XMLNode.swift           # SAX → DOM, ошибки
    │   ├── SoundvisionParser.swift
    │   ├── ArrayCalcParser.swift   # SQLite3
    │   ├── SpeakerBoxDatabase.swift
    │   ├── RiggingFrameDatabase.swift     # рамы и бары
    │   ├── SoundVisionMeshDatabase.swift  # меши кабинетов SoundVision
    │   ├── CSVExport.swift
    │   ├── UpdateChecker.swift
    │   └── ProjectStore.swift
    ├── UI/
    │   ├── Theme.swift
    │   ├── ProjectListView.swift
    │   ├── ProjectDetailView.swift
    │   ├── Scene3DTab.swift
    │   ├── Scene3DView.swift       # SceneKit-сцена и камера
    │   ├── SpeakerBoxGeometry.swift        # геометрия корпусов и рам
    │   ├── SpeakerListView.swift
    │   ├── VenueListView.swift
    │   └── AboutView.swift
    ├── PrivacyInfo.xcprivacy
    └── Assets.xcassets
```

## Проверка парсеров

Парсеры проверены на проектах Soundvision 2026.1 и ArrayCalc 12.8.3.

Ядро (`Core/*.swift`) не зависит от SwiftUI и может быть скомпилировано отдельным CLI на macOS:

```bash
swiftc -O -o /tmp/avtest Core/*.swift main.swift -framework Foundation -lsqlite3
```

или:

```bash
./Tools/parsecheck.sh project.xmlp project.dbpr
```

UI smoke-тесты открывают проекты, переключают вкладки, раскрывают массив, проверяют выбор громкоговорителя в 3D, панель View, направления по группам, цепочки усиления, раму/отверстия и переключение светлой/тёмной темы:

```bash
xcodebuild test -project ArrayVision.xcodeproj -scheme ArrayVision \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

Если демонстрационные проекты не установлены в симуляторе, тесты пропускаются (`XCTSkip`), а не падают.

## Ограничения

- 3D-вид — схематичный: корпуса строятся по официальным размерам, упрощённому силуэту и мешам Soundvision, точные CAD-меши и мелкие отверстия не встраиваются.
- Стрелки направлений схематичные: показывают углы наведения, но не дальность или уровень покрытия.
- Рамы и бары — упрощённые боксы и балки по размерам Soundvision/ArrayCalc DXF; расхождения по рамам Y/Q/KSL и глубине V у d&b оценочные.
- Круги/эллипсы ArrayCalc (`VenueObjectsCircular` / `VenueObjectsEllipsoidal`) пока не строятся — приложение показывает предупреждение.
- Soundvision: координаты кабинетов внутри массива рассчитываются приблизительно.
- Расшифровка `.xmlp` проверена на Soundvision 2026.1; в новых версиях формат или ключ могут измениться.
- Нет расчёта SPL, карт покрытия и задержек — это просмотрщик геометрии и данных.

## Планы по доработкам

- Проверить все модели громкоговорителей L-Acoustics и d&b.
- Проверять и верифицировать 3D-модели.
- Добавить английский язык чуть позже.

## Дисклеймер

ArrayVision — независимый проект. Не связан с d&b audiotechnik, L-Acoustics и их продуктами. Используйте приложение для собственных проектов. Все данные остаются на устройстве.
