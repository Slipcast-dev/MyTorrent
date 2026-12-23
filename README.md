<p align="center">
  <img src="assets/banner.svg" alt="MyTorrent for iPadOS Banner" width="100%" />
</p>

<p align="center">
  <a href="https://github.com/Slipcast-dev/MyTorrent/stargazers">
    <img src="https://img.shields.io/github/stars/Slipcast-dev/MyTorrent?style=for-the-badge&logo=github&color=f59e0b&label=Stars" alt="GitHub Stars" />
  </a>
  <a href="https://github.com/Slipcast-dev/MyTorrent/releases">
    <img src="https://img.shields.io/github/downloads/Slipcast-dev/MyTorrent/total?style=for-the-badge&logo=icloud&color=3b82f6&label=Downloads" alt="Total Downloads" />
  </a>
  <a href="https://github.com/Slipcast-dev/MyTorrent/releases/latest">
    <img src="https://img.shields.io/github/v/release/Slipcast-dev/MyTorrent?style=for-the-badge&color=10b981&label=Release" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/iPadOS-17.0%2B-0ea5e9?style=for-the-badge&logo=apple&logoColor=white" alt="iPadOS 17.0+" />
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/Slipcast-dev/MyTorrent?style=for-the-badge&color=6366f1" alt="MIT License" />
  </a>
</p>

<p align="center">
  <b>Минималистичный нативный BitTorrent-клиент для iPad</b><br/>
  Написан на <b>SwiftUI</b> с высокопроизводительным Rust-ядром <b>librqbit</b>. Без рекламы, без трекеров, всё на одном горизонтальном экране iPad.
</p>

---

## Возможности

- **Горизонтальный одноэкранный интерфейс iPad** — фильтры (`Все / Загрузки / Готово / Пауза`), поиск, список торрентов, правый инспектор и строка статуса помещаются целиком на одном экране.
- **Magnet-ссылки и `.torrent`-файлы** — вставка из буфера обмена, выбор `.torrent` из «Файлов», перехват `magnet://` и `.torrent` из Safari.
- **Выборочная загрузка файлов** — отмечайте нужные файлы прямо в инспекторе торрента.
- **Очередь и точные лимиты скорости**:
  - Выбор количества одновременных скачиваний (`1 / 2 / 3 / 5 / ∞`).
  - Лимит загрузки: `Откл` → `256 KB/s` → `512 KB/s` → `1 MB/s` → `2 MB/s` → `4 MB/s` → `8 MB/s` → `10 MB/s` → `20 MB/s` → `Без лимита`.
  - Лимит раздачи: `Откл` → `32 KB/s` → `64 KB/s` → `128 KB/s` → `256 KB/s` → `512 KB/s` → `1 MB/s` → `2 MB/s` → `4 MB/s` → `8 MB/s` → `10 MB/s`.
- **Гибкий контроль сети** — `Только Wi-Fi`, `Только сотовая` или `Wi-Fi + Сотовая`.
- **Интеграция с приложением «Файлы»** — настраиваемые папки для готовых загрузок (`MyTorrent / Downloads`) и недокачанных файлов (`MyTorrent / Incomplete`).
- **Надёжное восстановление (`fastresume`)** — прогресс сохраняется на диск автоматически; загрузки продолжаются с того же места после закрытия приложения или перезагрузки iPad.
- **Темы и локализация** — `Светлая / Тёмная / Система` и мгновенное переключение `Русский / English` без перезапуска.
- **Уведомления и автономность** — локальные уведомления о завершении/ошибках, опция «Не выключать экран при загрузке» и «Останавливать раздачу после 100%».

---

## Установка на iPad (v1.0.0)

Скачайте **`MyTorrent.ipa`** со страницы [**Releases**](https://github.com/Slipcast-dev/MyTorrent/releases/latest).

> [!NOTE]
> Apple не допускает BitTorrent-клиенты в App Store, поэтому установка выполняется через сайдлоадинг (**Sideloadly** или **Xcode**). С бесплатным Apple ID подпись нужно обновлять каждые 7 дней (Sideloadly умеет делать это автоматически по Wi-Fi).

### Установка на macOS (через Sideloadly — рекомендуется)

1. Скачайте и установите [**Sideloadly**](https://sideloadly.io) для macOS.
2. Подключите iPad к Mac по кабелю (разблокируйте iPad и нажмите **Доверять**).
3. Откройте **Sideloadly**, выберите ваш iPad в поле **iDevice**.
4. Перетащите файл `MyTorrent.ipa` в окно Sideloadly, введите ваш Apple ID и нажмите **Start**.
5. На iPad откройте **Настройки → Основные → VPN и управление устройством** → выберите свой Apple ID → нажмите **Доверять**.
6. Включите режим разработчика (если не включён): **Настройки → Конфиденциальность и безопасность → Режим разработчика**.

### Установка на Windows (через Sideloadly)

1. Установите **iTunes** и **iCloud** напрямую с сайта Apple (**не** из Microsoft Store — ссылки есть на [sideloadly.io](https://sideloadly.io)).
2. Скачайте и установите [**Sideloadly**](https://sideloadly.io) для Windows.
3. Подключите iPad к ПК по кабелю, разблокируйте экран и нажмите **Доверять этому компьютеру**.
4. Откройте **Sideloadly**, выберите iPad в поле **iDevice**, перетащите `MyTorrent.ipa`, введите ваш Apple ID и нажмите **Start**.
5. На iPad перейдите в **Настройки → Основные → VPN и управление устройством** → нажмите **Доверять** для вашего профиля и включите **Режим разработчика** (*Настройки → Конфиденциальность и безопасность*).

### Установка через Xcode (macOS)

1. Склонируйте репозиторий и соберите Rust-ядро (см. ниже).
2. Откройте `MyTorrent.xcodeproj` в Xcode 15.2+.
3. В **Signing & Capabilities** выберите свой **Team** (Apple ID) и укажите уникальный **Bundle Identifier**.
4. Подключите iPad и нажмите **Run (`⌘R`)**.

---

## Сборка из исходников

Требования: **macOS**, **Xcode 15.2+**, **Rust (`rustup`)** с таргетами `aarch64-apple-ios` и `aarch64-apple-ios-sim`.

```bash
# 1. Добавить iOS-таргеты для Rust
rustup target add aarch64-apple-ios aarch64-apple-ios-sim

# 2. Собрать универсальный MyTorrentCore.xcframework (librqbit)
./Scripts/build_core.sh

# 3. Собрать приложение
xcodebuild -project MyTorrent.xcodeproj -target MyTorrent -sdk iphoneos -configuration Release CODE_SIGNING_ALLOWED=NO build
```

---

## Архитектура

- `CoreRust/` — Rust-крейт `mytorrent_core` поверх `librqbit 9.1.0` (`rust-tls`, C-ABI `mytorrent_core.h`).
- `MyTorrent/Core/` — `TorrentEngine`, `AppSettings`, `StorageManager`, `NetworkMonitor`, `NotificationManager`, `Localization`.
- `MyTorrent/UI/` — `MainHorizontalView`, `TorrentRowView`, `TorrentInspectorView`, `AddTorrentSheet`, `SettingsSheetView`, `BrandLogoView`.
- `Scripts/build_core.sh` — автоматическая кросс-компиляция и упаковка `MyTorrentCore.xcframework`.

---

## Отказ от ответственности

MyTorrent предназначен исключительно для загрузки легального контента (свободного ПО, дистрибутивов Linux, открытых медиа-архивов и личных файлов). Авторы не несут ответственности за действия пользователей.

## Лицензия

Проект распространяется под лицензией [MIT](LICENSE).
