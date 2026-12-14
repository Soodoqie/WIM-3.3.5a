# Changelog

## v3.20.2-335a (2026-12-14)

### Upstream Sync (WIM 3.20.2 + `alpha` PlayerCache)
- **ShortcutBar (`229faddb`):** Extended the Say / Yell / Emote (`S`/`Y`/`E`) output toggle button to classic (`schema_version = 1`) skins in addition to `WIM Modern`.
- **Questie Link Compatibility (`763601a9`):** Added `WIM.utils.compat.Questie_OnHyperlinkClick` and wired it into `chat_display`'s `OnHyperlinkClick` handler so Shift-clicking `questie:<questId>` links inside WIM windows relinks them into the active chat/WIM edit box (with 3.3.5a nil guards for Questie backports).
- **PlayerCache (`87a8b76d`, `d6edb58d` from upstream `alpha`):** Added `Modules/PlayerCache.lua` and moved the Lua blob serializer into `WIM.utils.table.serialize` / `deserializeBlob`. Caches friendly player class, level, race, and guild from `GameTooltip` (`OnTooltipSetUnit`), chat GUIDs (`CHAT_MSG_SAY`/`YELL`/`CHANNEL`/`WHISPER`), and `/who` results (`WHO_LIST_UPDATE`) with 1h/7d TTLs, persisting per-realm in `WIM3_Cache` on `PLAYER_LOGOUT`. Adapted for WoW 3.3.5a (`WIM.utils.compat.NewTicker`, `Ambiguate`, `IsPlayerGUID`, `pcall(GetPlayerInfoByGUID)`, `GetNumWhoResults`/`GetWhoInfo`, dual-word names, and safe `WhisperEngine` prefill/live-update).
- **Chat History Recording Fix (3.3.5a):** Fixed `HistoryChat` so enabled channels (Guild, Officer, Party, Raid, Battleground, Say/Yell/Emote, World & Custom channels) are recorded directly from `CHAT_MSG_*` events even when WIM popup chat windows (`ChatEngine`) are disabled, with deduplication when both are enabled, immediate stop on uncheck, proper `channelNumber` color lookup (`msg.event == "CHANNEL"`), `CHAT_MSG_YELL` formatting support, and live History Viewer list refresh for newly created chat conversations.
- **RSA-1024 Signed Version Protection (`WIM_VER`):** Added standalone [VersionCheck.lua](Modules/VersionCheck.lua) with pure Lua 5.1 SHA-256 + RSA-1024 Montgomery signature verification (`WOWPRIME-VER-V1`), 5-layer anti-spoof/anti-spam/anti-CPU-DoS guard, TOC/Lua self-integrity verification, SavedVariables auto-heal, update prompt with "Skip this version", copyable release link dialog, and `/wim ver` / `/wim version` / `/wim update` commands.
- **Skin Inheritance & Double `VARIABLES_LOADED` Fix (3.3.5a):** Fixed `Modules/Menu.lua:1138: loop in gettable` when `VARIABLES_LOADED` fires more than once on WoW 3.3.5a / custom clients or when a skin is re-registered — `WIM:VARIABLES_LOADED()` now unregisters and guards against re-entry, `RegisterPrematureSkins()` drains `prematureRegisters`, `RegisterSkin()` never links `"WIM Modern"` to itself, and `linkSkinTable()` checks for `__index` cycles using `rawget`.
- Updated build hash (`a8aea08`) and version metadata to `3.20.2-335a`.

## v3.20.1-335a (2026-12-08)

### WoW 3.3.5a Port & Compatibility
- Full backport of WIM 3.20.1 to WoW 3.3.5a (`Interface: 30300`, Lua 5.1) with Battle.net/BattleTag hooks removed and all Retail PNG assets converted to 32-bit TGA.
- Zero-taint `hooksecurefunc` integration (`SendChatMessage`, `ChatFrame_OpenChat`, `FCF_Tab_OnClick`) safe for `/cast` macros and combat.
- Dedicated `Compat335` layer bypassing partial custom-client `NineSliceUtil` implementations.
- ElvUI & `ElvUI_AddOnSkins` compatibility guards (`LeftChatPanel`/`RightChatPanel` Enter-focus hooks, Modern backdrop overlay protection, LDB DataText, square minimap support).

### Retail Modern UI Polish
- Pixel-accurate portrait layering (`chrome` -> `portraitHost` -> `borderHost` -> `backdropHost`) and bright-gold rim centering for both `WIM Modern` (`59x59` at `25.0, -22.0`) and `WIM Modern - Compact` (`37.5x37.5` at `13.25, -17.25`), plus centered `blank` speech bubble icon.
- Native Retail Modern Metal `WIM3_OptionsFrame` (`WIMModernSkinStandardFrame`, `RedButton-Exit2x`, `DIALOG` + `SetToplevel(true)` Z-order fix), custom dark 3-slice dropdowns with octagonal `dropdown_menu_bg.tga` popups, dark chamfered buttons, gold-checked checkboxes, and gold-filled sliders.
- Shared 9-slice chamfered dark input capsule across Message Windows, Options search, History Viewer search, and Filter Editor.
- Retail minimalist in-well scrollbar (12x10 chevrons + live thumb) and opaque backing on the minimap conversation menu.

### W2W Typing & Localization
- Embedded bidirectional W2W typing indicator supporting both WIM 3.3.7 Protocol v1 (`!TYPING:1`/`0`, `!SERVICES:Typing`) and Protocol v2 (`!3:`/`!4:`), with glowing green W2W status orb, `"<Name> печатает..."` strip, `/wim w2wtest`, and `/wim w2wdebug`.
- Complete `ruRU` linguistic review (700 keys, 0 missing, 0 duplicates, fixed Latin `c` in `Рыцарь смерти`, proper pluralization, natural WoW ruRU terminology, UTF-8 safe truncation, Cyrillic font preview).
- Added Port Info & Feedback card in WIM Options with copyable GitHub Bug Report, Telegram (`@sodooqie`), and GitHub Releases links.
