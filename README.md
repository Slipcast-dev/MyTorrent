<p align="center">
  <img src="assets/banner.svg" alt="MyTorrent for iPhone & iPad Banner" width="100%" />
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
  <img src="https://img.shields.io/badge/iOS%20%26%20iPadOS-17.0%2B-0ea5e9?style=for-the-badge&logo=apple&logoColor=white" alt="iOS & iPadOS 17.0+" />
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/Slipcast-dev/MyTorrent?style=for-the-badge&color=6366f1" alt="MIT License" />
  </a>
</p>

<p align="center">
  <b>Минималистичный универсальный BitTorrent-клиент для iPhone и iPad</b><br/>
  Написан на <b>SwiftUI</b> с высокопроизводительным Rust-ядром <b>librqbit</b>. Один универсальный <code>MyTorrent.ipa</code> для iPhone и iPad — без рекламы и трекеров.
</p>

---

## Возможности (v2.1.1)

- **Универсальный адаптивный интерфейс (iPhone + iPad)**:
  - **iPad**: строго горизонтальный одноэкранный интерфейс — фильтры, поиск, список торрентов, правый инспектор и статус-бар помещаются на одном экране.
  - **iPhone**: компактный мобильный интерфейс — карточки торрентов, нижние шторки деталей/добавления и удобные прокручиваемые настройки.
- **Magnet-ссылки и `.torrent`-файлы** — автоподстановка из буфера обмена, выбор `.torrent` из «Файлов», перехват `magnet:?` и `.torrent` из Safari.
- **Выборочная загрузка файлов** — отмечайте нужные файлы прямо в инспекторе торрента.
- **Очередь и точные лимиты скорости**:
  - Выбор количества одновременных скачиваний (`1 / 2 / 3 / 5 / ∞`).
  - Лимит загрузки: `Откл` → `256 KB/s` → `512 KB/s` → `1 MB/s` → `2 MB/s` → `4 MB/s` → `8 MB/s` → `10 MB/s` → `20 MB/s` → `Без лимита`.
  - Лимит раздачи: `Откл` → `32 KB/s` → `64 KB/s` → `128 KB/s` → `256 KB/s` → `512 KB/s` → `1 MB/s` → `2 MB/s` → `4 MB/s` → `8 MB/s` → `10 MB/s`.
- **Гибкий контроль сети** — `Только Wi-Fi`, `Только сотовая` или `Wi-Fi + Сотовая`. Rust привязывается к разрешённому интерфейсу. При его отсутствии доступны локальные операции, а получение magnet-метаданных приостановлено.
- **Интеграция с приложением «Файлы»** — новые торренты хранятся в отдельных каталогах `MyTorrent-<UUID>` внутри `Incomplete`. Готовый каталог копируется в `Downloads`; рабочий каталог нужен ядру для раздачи и восстановления. Копия может занять дополнительное место на диске.
- **Обновление с 2.1** — загрузки из общей папки сохраняют прежние пути и запускаются по одной на папку. Для них можно убрать запись из списка и вручную удалить нужные файлы через «Файлы».
- **Надёжное восстановление (`fastresume`)** — прогресс сохраняется на диск автоматически; загрузки продолжаются с того же места после закрытия приложения или перезагрузки устройства.
- **Темы и локализация** — `Светлая / Тёмная / Система` и мгновенное переключение `Русский / English` без перезапуска.
- **Уведомления и автономность** — локальные уведомления о завершении/ошибках, опция «Не выключать экран при загрузке» и «Останавливать раздачу после 100%».

---

## Установка на iPhone и iPad (v2.1.1)

Скачайте универсальный **`MyTorrent.ipa`** со страницы [**Releases**](https://github.com/Slipcast-dev/MyTorrent/releases/latest).

> [!NOTE]
> Apple не допускает BitTorrent-клиенты в App Store, поэтому установка выполняется через сайдлоадинг (**Sideloadly** или **Xcode**). С бесплатным Apple ID подпись нужно обновлять каждые 7 дней (Sideloadly умеет делать это автоматически по Wi-Fi).

### Установка на macOS (через Sideloadly — рекомендуется)

1. Скачайте и установите [**Sideloadly**](https://sideloadly.io) для macOS.
2. Подключите iPhone или iPad к Mac по кабелю (разблокируйте экран и нажмите **Доверять**).
3. Откройте **Sideloadly**, выберите ваше устройство в поле **iDevice**.
4. Перетащите `MyTorrent.ipa` в окно Sideloadly, введите ваш Apple ID и нажмите **Start**.
5. На iPhone/iPad откройте **Настройки → Основные → VPN и управление устройством** → выберите свой Apple ID → нажмите **Доверять**.
6. Включите режим разработчика (если не включён): **Настройки → Конфиденциальность и безопасность → Режим разработчика**.

### Установка на Windows (через Sideloadly)

1. Установите **iTunes** и **iCloud** напрямую с сайта Apple (**не** из Microsoft Store — ссылки есть на [sideloadly.io](https://sideloadly.io)).
2. Скачайте и установите [**Sideloadly**](https://sideloadly.io) для Windows.
3. Подключите iPhone или iPad к ПК по кабелю, разблокируйте экран и нажмите **Доверять этому компьютеру**.
4. Откройте **Sideloadly**, выберите устройство в поле **iDevice**, перетащите `MyTorrent.ipa`, введите Apple ID и нажмите **Start**.
5. На устройстве перейдите в **Настройки → Основные → VPN и управление устройством** → нажмите **Доверять** и включите **Режим разработчика** (*Настройки → Конфиденциальность и безопасность*).

### Установка через Xcode (macOS)

1. Склонируйте репозиторий и соберите Rust-ядро (см. ниже).
2. Откройте `MyTorrent.xcodeproj` в Xcode 16+.
3. В **Signing & Capabilities** выберите свой **Team** (Apple ID) и укажите уникальный **Bundle Identifier**.
4. Подключите iPhone или iPad и нажмите **Run (`⌘R`)**.

---

## Сборка из исходников

Требования для сборки: **macOS на Apple Silicon**, **Xcode 16+**, **Rust 1.101.0** через `rustup` с таргетами `aarch64-apple-ios` и `aarch64-apple-ios-sim`.

```bash
rustup toolchain install 1.101.0 --profile minimal --component rustfmt \
  --target aarch64-apple-ios --target aarch64-apple-ios-sim
rustup override set 1.101.0

cargo test --manifest-path CoreRust/Cargo.toml --locked
./Scripts/build_ipa.sh
```

`Scripts/build_ipa.sh` создаёт `MyTorrent.ipa` в корне и выводит SHA-256. Для установки через Sideloadly архив нужно подписать своим Apple ID. GitHub Actions запускает Clippy и тесты Rust, собирает iOS Simulator и упаковывает тот же IPA для устройства.

---

## Архитектура

- `CoreRust/` — Rust-крейт `mytorrent_core` поверх `librqbit 9.1.0` (`rust-tls`, C-ABI `mytorrent_core.h`).
- `MyTorrent/Core/` — `TorrentEngine`, `AppSettings`, `StorageManager`, `NetworkMonitor`, `NotificationManager`, `Localization`.
- `MyTorrent/UI/` — `MainHorizontalView` (iPad), `MainMobileView` (iPhone), `TorrentRowView`, `TorrentInspectorView`, `AddTorrentSheet`, `SettingsSheetView`, `BrandLogoView`.
- `Scripts/build_core.sh` — кросс-компиляция и упаковка `MyTorrentCore.xcframework` с версиями из `Cargo.lock`.
- [Документация разработчика](Документация/Хэнд-офф.md) — команды проверки и публикации, устройство локального хранилища.

---

## Отказ от ответственности

MyTorrent предназначен исключительно для загрузки легального контента (свободного ПО, дистрибутивов Linux, открытых медиа-архивов и личных файлов). Авторы не несут ответственности за действия пользователей.

## Лицензия

Проект распространяется под лицензией [MIT](LICENSE).
