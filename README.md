<div align="center">

<a href="https://github.com/Soodoqie/WIM-3.3.5a/releases/latest"><img src=".github/assets/banner-live.svg" alt="WIM 3.3.5a — Animated Drain Gothic Banner" width="100%" /></a>

<br/>

<p>
  <a href="https://github.com/Soodoqie/WIM-3.3.5a/releases/latest"><img src=".github/assets/btn-download.svg" height="42" alt="Скачать ZIP v3.20.2-335a" /></a>
  <a href="#features"><img src=".github/assets/btn-features.svg" height="42" alt="Возможности" /></a>
  <a href="#modules"><img src=".github/assets/btn-modules.svg" height="42" alt="Модули и UI" /></a>
  <a href="CHANGELOG.md"><img src=".github/assets/btn-changelog.svg" height="42" alt="Changelog" /></a>
  <a href="https://t.me/sodooqie"><img src=".github/assets/btn-tg.svg" height="42" alt="Telegram @sodooqie" /></a>
</p>

<p>
  <a href="https://github.com/Soodoqie/WIM-3.3.5a/releases/latest"><img src="https://img.shields.io/github/v/release/Soodoqie/WIM-3.3.5a?style=flat-square&color=d4d4d8&labelColor=09090b&label=release" alt="Release" /></a>
  <a href="https://github.com/Soodoqie/WIM-3.3.5a/releases/latest"><img src="https://img.shields.io/github/downloads/Soodoqie/WIM-3.3.5a/total?style=flat-square&color=27272a&labelColor=09090b&label=downloads" alt="Downloads" /></a>
  <a href="https://github.com/Soodoqie/WIM-3.3.5a/actions"><img src="https://img.shields.io/github/actions/workflow/status/Soodoqie/WIM-3.3.5a/release.yml?style=flat-square&color=27272a&labelColor=09090b&label=release+ci" alt="CI" /></a>
  <img src="https://img.shields.io/badge/wow-3.3.5a%20prime-27272a?style=flat-square&labelColor=09090b" alt="WoW 3.3.5a Prime" />
</p>

<img src=".github/assets/terminal-live.svg" alt="WIM 3.3.5a live runtime terminal" width="100%" />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/divider-live-dark.svg" />
  <img src=".github/assets/divider-live-light.svg" alt="" width="520" />
</picture>

</div>

**WIM (WoW Instant Messenger)** — бэкпорт актуального [**WIM 3.20.2**](https://github.com/Legacy-of-Sylvanaar/wow-instant-messenger) (плюс модуль **`PlayerCache`** из ветки `alpha`) на клиент **WoW 3.3.5a / WoW Prime (`Interface: 30300`, Lua 5.1)**. Сохраняет современный интерфейс **WIM Modern** и **WIM Modern - Compact**, двусторонний индикатор набора **W2W**, автономную запись истории всех каналов чата, криптозащиту версий **RSA-1024**, чистую локализацию `ruRU` и полную совместимость с **ElvUI** без combat taint.

<a id="features"></a>

### `// 01. FEATURES`

<table>
<tr>
<td width="50%" valign="top">

#### `†` Интерфейс WIM Modern &amp; Compact
- **Металлическая 9-slice рамка** (`UIFrameMetal2x.tga`), золотое портретное кольцо без зазоров, кнопка `RedButton-Exit2x` и тёмная капсула ввода с золотой подсветкой фокуса.
- **Единый стиль Modern Metal** для окна настроек (`WIM3_OptionsFrame`), просмотра истории (`History Viewer`), редактора фильтров и восьмиугольного меню у мини-карты.
- **Переключатель вывода `S` / `Y` / `E`** (`ShortcutBar`) теперь доступен не только в *WIM Modern*, но и в классических скинах (`schema_version = 1`).

</td>
<td width="50%" valign="top">

#### `†` Индикатор W2W и умный `Enter`
- **Двусторонний W2W (v1 + v2):** совместим со старым WIM 3.3.7 (`!TYPING:1`/`0`) и новым протоколом (`!3:`/`!4:`) — зелёный индикатор у портрета, иконка набора и строка `«<Имя> печатает...»`.
- **Умный фокус `Enter` без taint:** активное окно шёпота принимает ввод по `Enter`, `/` открывает обычный чат, клик по чату или **ElvUI** возвращает фокус обратно.
- **Только `hooksecurefunc`:** никаких перезаписей глобальных функций Blizzard — безопасно в бою и для макросов `/cast`.

</td>
</tr>
<tr>
<td width="50%" valign="top">

#### `†` PlayerCache (`alpha`) и полная история чата
- **Кэш профилей игроков (`PlayerCache`):** автоматически собирает класс, уровень, расу и гильдию из `GameTooltip`, чат-GUID и `/who` с TTL `1h` / `7d`, сохраняя их в `WIM3_Cache` — окна шёпота мгновенно получают данные собеседника.
- **Автономная запись истории каналов:** Гильдия, Офицер, Группа, Рейд, Поле боя, Речь/Крик/Эмоции, Мировой и свои каналы пишутся напрямую из `CHAT_MSG_*`, даже если всплывающие окна чата WIM отключены.
- **Живое обновление `History Viewer`:** корректные цвета каналов (`CHANNEL`), мгновенная остановка при снятии галочки и обновление списка без сброса просмотра.

</td>
<td width="50%" valign="top">

#### `†` Защита версий RSA-1024, ElvUI и `ruRU`
- **Криптоподпись билда (`WIM_VER`):** чистый Lua 5.1 SHA-256 + RSA-1024 Montgomery (`WOWPRIME-VER-V1`), 5-уровневая защита от спуфинга/DoS, проверка целостности локальной сборки и окно обновления с кнопкой пропуска.
- **Совместимость с 3.3.5a, ElvUI и Questie:** защита `WIM Modern` от чужих `backdrop` в `ElvUI_AddOnSkins`, перехват кликов по панелям ElvUI, LDB DataText, `LibSharedMedia-3.0` и перелинковка квестов `questie:<id>` по Shift-клику.
- **Вычитанная `ruRU` (`700` ключей):** правильные склонения, UTF-8 усечение, исправленная латинская `c` в «Рыцарь смерти» и без дублей.

</td>
</tr>
</table>

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/divider-live-dark.svg" />
  <img src=".github/assets/divider-live-light.svg" alt="" width="460" />
</picture>
</div>

<a id="modules"></a>

### `// 02. MODULES & UI`

| Модуль / подсистема | Назначение |
| --- | --- |
| **WIM Modern / Compact** | Современные скины Retail, портированные в 32-битный `.tga`, с нативным `Compat335`-слоем без Battle.net / `C_*` зависимостей. |
| **W2W Typing (`v1` + `v2`)** | Индикация набора текста в реальном времени с поддержкой старых и новых клиентов WIM + диагностика `/wim w2wtest` и `/wim w2wdebug`. |
| **PlayerCache (`alpha`)** | Адаптированный под 3.3.5a кэш игроков (поддержка двухсловных имён, фильтрация NPC/врагов, chunked-сериализатор Lua 5.1 в `WIM3_Cache`). |
| **History &amp; HistoryChat** | Запись шёпота и всех 14 событий чата с дедупликацией, поиском и экспортом в *Вид чата*, *Вид текста*, *BBCode* и *HTML*. |
| **VersionCheck (`RSA-1024`)** | Автономная проверка версий по общему мастер-ключу линейки WoW Prime ([**AttuneParser**](https://github.com/Soodoqie/AttuneParser) · [**TalorianTP**](https://github.com/Soodoqie/TalorianTP)) с авто-восстановлением `SavedVariables`. |
| **ElvUI &amp; Questie Bridge** | Защита скина от `ElvUI_AddOnSkins`, поддержка квадратной миникарты, `LeftChatPanel`/`RightChatPanel` и безопасный `Questie_OnHyperlinkClick`. |

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/divider-live-dark.svg" />
  <img src=".github/assets/divider-live-light.svg" alt="" width="460" />
</picture>
</div>

<a id="install"></a>

### `// 03. INSTALL & COMMANDS`

1. Скачайте свежий **`WIM-v*.zip`** со страницы [**Releases**](https://github.com/Soodoqie/WIM-3.3.5a/releases/latest).
2. Распакуйте папку `WIM` в `Interface\AddOns\` (итоговый путь: `Interface\AddOns\WIM\WIM.toc`).
3. **Перезапустите клиент WoW** при первой установке или обновлении с новыми модулями (при минорном обновлении существующих файлов достаточно `/reload`).

<details>
<summary><strong><code>›</code> Список слэш-команд (/wim)</strong></summary>

<br/>

| Команда | Действие |
| --- | --- |
| `/wim` | Открыть окно настроек WIM |
| `/wim ver` / `/wim version` | Проверить версию, криптоподпись `[RSA OK]` и наличие обновлений |
| `/wim update` | Открыть окно с копируемыми ссылками на GitHub Releases и Telegram |
| `/wim history` | Открыть просмотр истории сообщений (`History Viewer`) |
| `/wim toggle all\|whisper\|chat` | Показать / скрыть окна WIM |
| `/wim w2wtest` | Локальный тест индикатора набора текста W2W |
| `/wim w2wdebug` | Включить / выключить отладку W2W-пакетов |

</details>

<details>
<summary><strong><code>›</code> Архитектура Zero-Taint, RSA-1024 и проверка качества</strong></summary>

<br/>

- Интеграция с чатом строится строго через `hooksecurefunc` (`SendChatMessage`, `ChatFrame_OpenChat`, `FCF_Tab_OnClick`) — **0 taint** для боевых фреймов и макросов `/cast`.
- Подпись релиза `WIM.VERSION_SIG` верифицируется прямо в клиенте (чистый Lua 5.1 SHA-256 + 64-limb Montgomery RSA-1024, протокол `WOWPRIME-VER-V1`), с жёсткими лимитами частоты, кешем проверок и защитой от поддельных пакетов в `GUILD`/`PARTY`/`RAID`/`BATTLEGROUND`.
- Сериализация кэша (`WIM.utils.table.serialize` / `deserializeBlob`) разбивает большие таблицы на чанки, избегая лимитов констант Lua 5.1 при загрузке `SavedVariables`.
- Перед релизом прогоняется полный аудит: `71` Lua-файл, `7` XML-манифестов, криптоверификация подписи и `79/79` runtime-проверок в Lupa (Lua 5.1).

</details>

<details>
<summary><strong><code>›</code> Авторы и благодарности</strong></summary>

<br/>

- Оригинальный WIM: **Pazza**, **Sylvanaar**, **MysticalOS**, **Humfras**, **Avraelore** ([Legacy-of-Sylvanaar/wow-instant-messenger](https://github.com/Legacy-of-Sylvanaar/wow-instant-messenger)).
- Порт на WoW 3.3.5a, Modern Metal UI, `PlayerCache`, W2W, защита версий RSA-1024 и локализация `ruRU`: **Soodoqie** ([t.me/sodooqie](https://t.me/sodooqie)).

</details>

<div align="center">

<br/>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/divider-live-dark.svg" />
  <img src=".github/assets/divider-live-light.svg" alt="" width="380" />
</picture>

<br/>

<sub>† <a href="https://github.com/Soodoqie/WIM-3.3.5a/releases/latest"><strong>Latest ZIP</strong></a> · <a href="CHANGELOG.md">Changelog</a> · <a href="https://github.com/Soodoqie/WIM-3.3.5a/issues/new?template=bug_report.yml">Bug Report</a> · <a href="https://t.me/sodooqie">t.me/sodooqie</a> · <a href="https://github.com/Soodoqie"><code>./soodoesqai.sh</code></a> †</sub>

</div>
