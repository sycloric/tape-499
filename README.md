# TAPE 499 / ПЛЁНКА 499

**RINOX STUDIO** · хоррор от первого лица · Godot 4.8 · Windows / Linux · RU / EN · бета v0.2

![Главное меню](docs/screenshots/menu.png)

[Русский](#русский) · [English](#english)

---

## Русский

### Что за игра

Хоррор в духе «бесконечных комнат». Ты идёшь из комнаты в комнату через двери с номерами от 000 до 499. По пути решаешь головоломки, обыскиваешь тумбочки, покупаешь вещи в лавке и прячешься в шкафах от монстров. Каждые 100 дверей меняется зона: офисы, склад, отель, больница, глубина. Игра сохраняется сама каждые 10 дверей и в каждой лавке.

Подробное описание всего, что есть в игре (монстры, боссы, головоломки, предметы, настройки графики), лежит в [docs/GUIDE_RU.md](docs/GUIDE_RU.md).

### Скачать и запустить

Готовые сборки лежат в разделе **[Releases](../../releases)**.

- **Windows:** скачай архив для Windows (`...-windows.zip`), распакуй и запусти `Liminal.exe`. Нужна видеокарта с Vulkan, без него игра сама переключится на OpenGL.
- **Linux:** скачай архив для Linux (`...-linux.zip`), распакуй, выполни `chmod +x Liminal.x86_64` и запусти.

### Управление

| Клавиша | Действие |
|---|---|
| WASD | Ходьба |
| Shift | Бег (тратит выносливость) |
| Ctrl или C | Присесть |
| Пробел | Прыжок |
| E | Дверь, рычаг, ящик, взять предмет, спрятаться в шкаф и выйти |
| ЛКМ | Применить выбранный предмет |
| Tab или I | Инвентарь |
| 1-6, колесо мыши | Ячейка хотбара (1 всегда фонарик) |
| F | Фонарик |
| V | VHS-эффект |
| Esc | Пауза и настройки |
| F11 | Полный экран |
| F3 | Счётчик FPS |

### Онлайн через Radmin VPN

До 4 игроков в комнате, до 24 на сервере. Своего сервера в интернете нет: его запускает один из игроков у себя и сам на нём играет.

1. Все ставят [Radmin VPN](https://www.radmin-vpn.com/ru/) и заходят в одну сеть.
2. Один игрок: главное меню → **Онлайн** → ник → порт (по умолчанию `7777`) → **Запустить сервер**. В лобби виден адрес для друзей вида `26.x.x.x:7777`.
3. Друзья: **Онлайн** → ник → IP и порт сервера → **Подключиться**.
4. В лобби создайте комнату или войдите в чужую. Комнат может быть несколько, забеги идут одновременно.
5. Лидер комнаты зовёт игроков и начинает забег. После старта новые игроки не войдут.

Погибшего напарника можно вернуть за монеты в лавке Отто.

Выделенный сервер без игры: `Liminal.exe --headless -- --server --port=7777`.

Если друзья не могут подключиться: хосту нужно разрешить игру в брандмауэре Windows. Кнопка **Команда для брандмауэра** на экране «Онлайн» копирует готовую команду для командной строки от имени администратора. У всех игроков должна быть одна и та же сборка.

### Как собрать из исходников

1. Установи [Godot 4.8](https://godotengine.org/download/) (stable, обычная версия, не .NET) и шаблоны экспорта для этой версии.
2. Склонируй репозиторий: `git clone https://github.com/sycloric/tape-499.git`
3. В Godot нажми **Import** и выбери `project.godot`. Первый запуск импортирует все ресурсы, это займёт пару минут.
4. Запуск: F5. Сборка: **Project → Export**, пресеты Windows и Linux уже настроены (кладут файлы в `../build/`).

Из командной строки:

```
godot --headless --import
godot --headless --export-release "Windows Desktop" ../build/windows/Liminal.exe
godot --headless --export-release "Linux" ../build/linux/Liminal.x86_64
```

### Авторы и лицензии ресурсов

Звуки, шрифты, музыка и модели перечислены с источниками в [CREDITS.md](CREDITS.md), [CREDITS_AUDIO.md](CREDITS_AUDIO.md), [CREDITS_MONSTERS.md](CREDITS_MONSTERS.md) и [CREDITS_PUZZLES.md](CREDITS_PUZZLES.md), тексты лицензий в папке [licenses/](licenses/).

---

## English

### About

A first-person horror game in the "endless rooms" genre. You walk from room to room through numbered doors 000 to 499, solve puzzles, search nightstands, buy items in the shop and hide in wardrobes from monsters. Every 100 doors the zone changes: offices, warehouse, hotel, hospital, the depths. The game saves automatically every 10 doors and in every shop.

A full description of everything in the game (in Russian) is in [docs/GUIDE_RU.md](docs/GUIDE_RU.md).

### Download and play

Ready-to-play builds are in **[Releases](../../releases)**.

- **Windows:** download the Windows archive (`...-windows.zip`), unzip and run `Liminal.exe`. Needs a Vulkan GPU; without Vulkan the game falls back to OpenGL.
- **Linux:** download the Linux archive (`...-linux.zip`), unzip, run `chmod +x Liminal.x86_64` and start it.

### Controls

| Key | Action |
|---|---|
| WASD | Move |
| Shift | Sprint (uses stamina) |
| Ctrl or C | Crouch |
| Space | Jump |
| E | Door, lever, drawer, pick up, hide in / leave a wardrobe |
| LMB | Use the selected item |
| Tab or I | Inventory |
| 1-6, mouse wheel | Hotbar slot (1 is always the flashlight) |
| F | Flashlight |
| V | VHS effect |
| Esc | Pause and settings |
| F11 | Fullscreen |
| F3 | FPS counter |

### Online co-op over Radmin VPN

Up to 4 players per room, up to 24 per server. There is no internet server: one of the players runs it on their PC and plays on it too.

1. Everyone installs [Radmin VPN](https://www.radmin-vpn.com/) and joins the same network.
2. One player: main menu → **Online** → nickname → port (default `7777`) → **Start server**. The lobby shows the address for friends, like `26.x.x.x:7777`.
3. Friends: **Online** → nickname → server IP and port → **Connect**.
4. In the lobby, create a room or join one. A server can have several rooms with runs going at the same time.
5. The room leader invites players and starts the run. Nobody can join after the start.

A dead teammate can be brought back for coins at Otto's shop.

Dedicated server without playing: `Liminal.exe --headless -- --server --port=7777`.

If friends cannot connect, the host has to allow the game in Windows Firewall. The **Copy firewall command** button on the Online screen copies a ready command for an administrator Command Prompt. Everyone needs the same game build.

### Building from source

1. Install [Godot 4.8](https://godotengine.org/download/) (stable, standard build, not .NET) and the export templates for it.
2. Clone: `git clone https://github.com/sycloric/tape-499.git`
3. In Godot press **Import** and pick `project.godot`. The first launch imports all assets, which takes a couple of minutes.
4. Run with F5. Build with **Project → Export**; Windows and Linux presets are set up (output goes to `../build/`).

From the command line:

```
godot --headless --import
godot --headless --export-release "Windows Desktop" ../build/windows/Liminal.exe
godot --headless --export-release "Linux" ../build/linux/Liminal.x86_64
```

### Credits and asset licenses

Sounds, fonts, music and models are listed with their sources in [CREDITS.md](CREDITS.md), [CREDITS_AUDIO.md](CREDITS_AUDIO.md), [CREDITS_MONSTERS.md](CREDITS_MONSTERS.md) and [CREDITS_PUZZLES.md](CREDITS_PUZZLES.md); license texts are in [licenses/](licenses/).

---

© RINOX STUDIO
