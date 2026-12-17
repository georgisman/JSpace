# JSpace

Native disk space analyzer for macOS · Анализатор дисков для macOS

**macOS 14+ · 0.2.0-beta.1 · by Nesmeyanov**

[English](#english) · [Русский](#русский) · [Screenshots / Скриншоты](#screenshots)

![JSpace disk usage dashboard / Обзор занятого места](Docs/Overview.jpg)

## English

JSpace scans internal and external drives locally. Find large files, folders and app caches, track changes and reveal items in Finder.

**Beta.** No public binary yet. The default build is signed ad hoc and lacks Apple notarization.

### Build and run

Install Xcode Command Line Tools with Swift and the macOS 14 SDK or later. Run the tests and build the app from the repository root.

```sh
bash Tests/test.sh
bash build.sh
bash Packaging/dmg.sh build/JSpace.app build/JSpace-0.2.0-beta.1.dmg
open build/JSpace.app
```

### First scan

1. Start with standard access. To include protected folders, add JSpace in **System Settings → Privacy & Security → Full Disk Access**. Relaunch if prompted.
2. Select a drive and click **Scan**, or press **⌘O** to pick a folder. Sort folders by size or open **App caches**.
3. Click the Finder button beside an item. Inspect it in Finder before deciding whether to delete it. Press **⌘R** to rescan.

Open Settings (**⌘,**) to choose English or Russian and a **Light**, **Dark** or **System** theme.

### Reading the results

- **Disk usage.** Shared APFS blocks, snapshots and restricted folders can cause totals to differ from macOS. Disk details include the file system and S.M.A.R.T. status when available.
- **Large files.** Browse up to 1,000 files across all types or 1,000 per selected type. The folder browser has no such limit.
- **Caches.** Totals include system and user caches, Camera Raw and Lightroom previews. Prefer each app’s own cleanup tools.
- **Speed test.** The optional test writes and reads a 64 MiB temporary file on writable local volumes with at least 2 GB free. Folder scans skip it.

### History and updates

History (**⌘5**) stores local totals for up to 120 completed scans per volume across up to 16 volumes. It excludes names, paths and folder scans.

JSpace checks [GitHub Releases](https://github.com/georgisman/JSpace/releases) once a day by default. Checks send no scan data. Disable them in Settings at any time. Installation is manual.

## Русский

JSpace анализирует встроенный и внешние диски прямо на Mac. Найдите крупные файлы, папки и кэши приложений, сравните результаты сканирований и откройте нужный объект в Finder.

**Бета-версия.** Публичной сборки пока нет. По умолчанию приложение получает подпись ad hoc без нотариального заверения Apple.

### Сборка и запуск

Установите Xcode Command Line Tools со Swift и SDK macOS 14 или новее. Выполните команды из корня репозитория.

```sh
bash Tests/test.sh
bash build.sh
bash Packaging/dmg.sh build/JSpace.app build/JSpace-0.2.0-beta.1.dmg
open build/JSpace.app
```

### Первое сканирование

1. При первом запуске можно оставить обычные права. Для проверки защищённых каталогов добавьте JSpace в **Системные настройки → Конфиденциальность и безопасность → Полный доступ к диску**. Если macOS попросит, перезапустите приложение.
2. Выберите диск и нажмите **Сканировать**. Для выбора отдельной папки нажмите **⌘O**. Отсортируйте папки по размеру или откройте **Кэши приложений**.
3. Нажмите кнопку Finder рядом с файлом или папкой. При необходимости удалите его в Finder и обновите результаты сочетанием **⌘R**.

В настройках (**⌘,**) доступны русский и английский языки, светлая и тёмная темы и режим **Как в macOS**.

### Как читать результаты

- **Занятое место.** Из-за общих блоков APFS, снимков и ограничений доступа итог может отличаться от данных macOS. В сведениях о диске указаны файловая система и статус S.M.A.R.T., если он доступен.
- **Крупные файлы.** Список показывает до 1 000 крупнейших файлов для всех типов или для выбранной категории. В режиме «По папкам» такого ограничения нет.
- **Кэши.** Системные и пользовательские кэши, включая Camera Raw и превью Lightroom, уже входят в итог. По возможности очищайте кэши через настройки самого приложения.
- **Замер скорости.** Если замер включён, JSpace записывает и читает 64 МиБ во временном файле. Нужен локальный диск с правом записи и минимум 2 ГБ свободного места. Для отдельных папок замер пропускается.

### История и обновления

В истории (**⌘5**) на Mac хранятся итоги сканирований для 16 томов, до 120 замеров на каждый. Имена файлов, пути и результаты проверки отдельных папок в историю не попадают.

JSpace проверяет [GitHub Releases](https://github.com/georgisman/JSpace/releases) раз в сутки без передачи данных сканирования. Автопроверку можно отключить в настройках. Обновления устанавливаются вручную.

## Screenshots

![Start screen / Стартовый экран](Docs/Home.jpg)

![Scan in progress / Сканирование диска](Docs/Flight.jpg)

*Screenshots use sample data. Speed figures are for illustration only.*

*На скриншотах показаны демонстрационные данные. Значения скорости приведены для примера.*
