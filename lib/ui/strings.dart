import 'package:flutter/widgets.dart';

const _ru = <String, String>{
  "Music services":"Музыкальные сервисы",
  "Local music":"Моя музыка",
  "On this computer":"На этом компьютере",
  "Your music, in one place.":"Ваша музыка в одном месте.",
  "The last selected source opens at startup.":"При запуске откроется последний выбранный источник.",
  "Add folder":"Добавить папку",
  "Add a music folder to get started.":"Добавьте папку с музыкой.",
  "Files will stay on disk.":"Файлы останутся на диске.",
  "Could not read folders":"Не удалось прочитать папки",
  "Playlist transfer":"Перенос плейлистов",
  "Import playlist":"Импорт плейлиста",
  "Export playlist":"Экспорт плейлиста",
  "Matched":"Найдено",
  "Not found":"Не найдено",
  "Duplicates":"Повторы",
  "Playlist exported":"Плейлист экспортирован",
  "Could not import playlist":"Не удалось импортировать плейлист",
  "Could not export playlist":"Не удалось экспортировать плейлист",
  "Like tracks to see them here.":"Здесь появятся понравившиеся треки.",
  "Import M3U, CSV or JSON into the current library. Only matching tracks are added.":"Импорт M3U, CSV или JSON. Добавятся только треки, найденные в текущей медиатеке.",
  "Includes file paths or public links. Audio is not copied.":"Содержит пути к файлам или публичные ссылки. Аудио не копируется.",
  "Home": "Главная",
  "Start on Home": "Открывать главную при запуске",
  "Manual playlist": "Обычный плейлист",
  "Latest 50 likes": "Последние 50 лайков",
  "On repeat": "На повторе",
  "Not played for 30 days": "Не слушал больше месяца",
  "10 minutes or longer": "От 10 минут",
  "Artist contains": "По имени исполнителя",
  "Unplayed likes": "Ещё не слушал",
  "Could not save collection": "Ошибка сохранения медиатеки",
  "Could not open collection. Local changes are paused.":
      "Не удалось открыть медиатеку. Сохранение изменений приостановлено.",
  "Library is loading": "Медиатека загружается",
  "New playlist": "Новый плейлист",
  "Edit playlist": "Изменить плейлист",
  "Required": "Обязательное поле",
  "Name": "Название",
  "Rule": "Правило",
  "Folder": "Папка",
  "Description": "Описание",
  "Saved on this computer": "На этом компьютере",
  "Save": "Сохранить",
  "Add to playlist": "Добавить в плейлист",
  "Already in playlist": "Уже в плейлисте",
  "Added to playlist": "Добавлено в плейлист",
  "Open": "Открыть",
  "Reorder tracks": "Изменить порядок",
  "Playlist cover": "Обложка плейлиста",
  "Drag to reorder or select a playlist cover": "Перетащите треки за маркер справа или выберите обложку плейлиста",
  "View artist": "Открыть исполнителя",
  "Select all": "Выбрать всё",
  "Remove from playlist": "Убрать из плейлиста",
  "Select tracks": "Выбрать треки",
  "Back": "Назад",
  "Could not load SoundCloud": "Не удалось загрузить данные SoundCloud",
  "Continue listening": "Продолжить прослушивание",
  "Your music": "Ваша музыка",
  "My playlists": "Мои плейлисты",
  "Smart mixes": "Умные подборки",
  "Pinned": "Закреплено",
  "Made for you": "Для вас",
  "Play or like tracks to get recommendations": "Включите трек или поставьте лайк для подбора музыки",
  "Recently played": "Недавно слушали",
  "Artists": "Исполнители",
  "Recent searches": "История поиска",
  "History": "История",
  "Nothing played yet": "История пока пуста",
  "Pause history": "Не записывать",
  "Resume history": "Записывать",
  "Clear history": "Очистить историю",
  "Forget plays and searches on this computer?": "Удалить историю прослушиваний и поиска на этом компьютере?",
  "Add tracks from the track menu": "Добавьте треки через контекстное меню",
  "Choose tracks": "Выбрать из медиатеки",
  "Removed from playlist": "Убрано из плейлиста",
  "Tracks": "Треки",
  "Load more": "Показать ещё",
  "Filter tracks": "Поиск по трекам",
  "Unpin": "Открепить",
  "Pin": "Закрепить",
  "New folder": "Новая папка",
  "All": "Все",
  "Rename folder": "Переименовать папку",
  "Remove folder": "Удалить папку",
  "Keep playlists outside this folder?": "Переместить плейлисты из папки в общий список?",
  "Delete playlist": "Удалить плейлист",
  "Remove the local playlist?": "Удалить локальный плейлист?",
  "Create smart playlist": "Создать умный плейлист",
  "Updated automatically": "Обновляются автоматически",
  "My profile": "Мой профиль",
  "Save current": "Запомнить настройки",
  "Load saved": "Применить сохранённые",
  "Profile saved": "Профиль сохранён на этом компьютере",
  "Appearance": "Оформление",
  "Glass & background": "Стекло и фон",
  "Motion": "Анимации",
  "Accessibility": "Доступность",
  "Profiles": "Профили",
  "Settings": "Настройки",
  "Copied": "Скопировано",
  "Imported": "Настройки применены",
  "Invalid profile": "В буфере нет корректного профиля scglow",
  "Transfer failed": "Не удалось перенести настройки",
  "Accent": "Акцентный цвет",
  "Background": "Цвет фона",
  "Apply": "Применить",
  "Live preview": "Предпросмотр",
  "Reset": "Сбросить",
  "Language": "Язык",
  "Presets": "Готовые темы",
  "Glass opacity offset": "Изменение плотности стекла",
  "Menu blur": "Размытие меню",
  "Border intensity": "Яркость границ",
  "On": "Вкл.",
  "Off": "Выкл.",
  "Transition speed": "Скорость переходов",
  "Pulse intensity": "Сила пульсации",
  "High contrast": "Высокий контраст",
  "Keyboard shortcuts": "Горячие клавиши",
  "Transfer settings": "Перенос настроек",
  "Export JSON": "Сохранить JSON",
  "Copy JSON": "Копировать JSON",
  "Paste JSON": "Вставить JSON",
  "Profile help": "Как перенести профиль",
  "Defaults": "По умолчанию",
  "Reset all settings": "Сбросить все настройки",
  "Restored": "Настройки восстановлены",
  "Search settings": "Поиск настроек",
  "Saved automatically": "Сохраняется автоматически",
  "Undo changes": "Отменить изменения",
  "Done": "Готово",
  "A personal SoundCloud client for the desktop.":
      "Ваш SoundCloud на компьютере.",
  "A track is playing. Playback will stop while the update is installed.":
      "Во время установки обновления музыка остановится.",
  "Account": "Аккаунт",
  "Add to Likes": "В избранное",
  "Add to queue": "Добавить в очередь",
  "Artist": "Исполнитель",
  "Cancel closes that window and returns to the SoundCloud sign-in here.":
      "Отмена закроет окно и вернёт вас к входу в SoundCloud.",
  "Cancel": "Отмена",
  "Check for updates": "Проверить обновления",
  "Check the network, then try again.":
      "Проверьте подключение и повторите попытку.",
  "Check": "Проверить",
  "Checking…": "Проверка…",
  "Clear search": "Очистить поиск",
  "Clear": "Очистить",
  "Close to tray": "Свернуть в трей",
  "Close": "Закрыть",
  "Comments": "Комментарии",
  "Copy link": "Копировать ссылку",
  "Could not copy link": "Не удалось скопировать ссылку",
  "Could not open SoundCloud.": "Не удалось открыть SoundCloud.",
  "Date liked": "По дате",
  "Downloading…": "Загрузка…",
  "Duration": "Длительность",
  "Empty playlist": "Плейлист пуст",
  "Finish signing in in Microsoft Edge": "Завершите вход в Microsoft Edge",
  "Finishing sign-in…": "Завершаем вход…",
  "Focus mode": "Режим фокуса",
  "Hide lyrics": "Скрыть текст",
  "Installing…": "Установка…",
  "It may have been removed.": "Возможно, он был удалён.",
  "Jump to current": "К текущему треку",
  "Large": "Крупный",
  "Less motion": "Меньше движения",
  "Light": "Светлая",
  "Like tracks on SoundCloud — they will appear here.":
      "Отметьте треки в SoundCloud, и они появятся здесь.",
  "Like": "Нравится",
  "Liked": "В избранном",
  "Likes": "Лайки",
  "Link copied": "Ссылка скопирована",
  "Loading comments…": "Загружаем комментарии…",
  "Loading…": "Загрузка…",
  "Log out?": "Выйти из аккаунта?",
  "Log out…": "Выйти…",
  "Log out": "Выйти",
  "Lyrics unavailable": "Текст недоступен",
  "Lyrics": "Текст песни",
  "Synced": "Синхронизация",
  "Plain text": "Без синхронизации",
  "Maximize": "Развернуть",
  "Medium": "Средний",
  "Microsoft Edge could not be started for Google sign-in.":
      "Не удалось открыть Microsoft Edge для входа через Google.",
  "Minimize": "Свернуть",
  "Mute": "Выключить звук",
  "Next up": "Далее",
  "Next": "Далее",
  "Night": "Тёмная",
  "No comments yet.": "Пока нет комментариев.",
  "No connection": "Нет подключения",
  "No likes yet": "Пока нет лайков",
  "No playlists yet": "Пока нет плейлистов",
  "No related tracks.": "Похожих треков нет.",
  "No results": "Ничего не найдено",
  "Nothing on this computer was lost.": "Ваши данные на компьютере сохранены.",
  "Nothing playable here": "Нет доступных треков",
  "Nothing playing": "Ничего не играет",
  "Nothing related.": "Похожих треков нет.",
  "Nothing up next.": "Очередь пуста.",
  "Now playing": "Сейчас играет",
  "Off automatically if Windows\nreduce animations is on.":
      "Учитывает настройки анимации\nв Windows.",
  "Open in SoundCloud": "Открыть в SoundCloud",
  "Open track page": "Открыть трек",
  "Opening Microsoft Edge…": "Открываем Microsoft Edge…",
  "Opens a SoundCloud window to sign in. The token stays on this computer.":
      "Откроется окно SoundCloud. Ключ входа останется на компьютере.",
  "Pause": "Пауза",
  "Play all": "Слушать всё",
  "Play next": "Слушать далее",
  "Play something from Likes or a playlist.":
      "Включите трек из лайков или плейлиста.",
  "Play": "Слушать",
  "Playback problem": "Ошибка воспроизведения",
  "Playing a different track": "Играет другой трек",
  "Playlist not found": "Плейлист не найден",
  "Playlists you make or like on SoundCloud will appear here.":
      "Здесь появятся ваши и понравившиеся плейлисты SoundCloud.",
  "Playlists": "Плейлисты",
  "Preview": "Фрагмент",
  "Previous": "Назад",
  "Pulse to beat": "Пульсация в такт",
  "Queue cleared": "Очередь очищена",
  "Queue is empty": "Очередь пуста",
  "Queue": "Очередь",
  "Read only": "Только чтение",
  "Refresh": "Обновить",
  "Related": "Похожие",
  "Remove from Likes": "Убрать из избранного",
  "Repeat all": "Повторять всё",
  "Repeat off": "Повтор выключен",
  "Repeat one": "Повторять трек",
  "Restore": "Восстановить",
  "Retry": "Повторить",
  "Search library": "Поиск",
  "Search results": "Результаты",
  "Session expired": "Сеанс истёк",
  "Show lyrics": "Показать текст",
  "Shuffle off": "Перемешивание выключено",
  "Shuffle on": "Перемешивание включено",
  "Shuffle": "Случайно",
  "Sign in again to keep playing. Your likes on this computer are still here.":
      "Войдите снова, чтобы слушать музыку. Ваши лайки сохранены.",
  "Sign in again": "Войти снова",
  "Sign in with SoundCloud": "Войти через SoundCloud",
  "Sign-in in Edge did not finish. Try again or use another option.":
      "Вход через Edge не завершён. Повторите или выберите другой способ.",
  "Small": "Мелкий",
  "Something went wrong": "Произошла ошибка",
  "Sort": "Сортировка",
  "SoundCloud changed something": "Изменения в SoundCloud",
  "System": "Система",
  "The sign-in profile is still in use": "Профиль входа ещё используется",
  "The usual sign-in path is unavailable. Nothing on this computer was lost.":
      "Вход временно недоступен. Ваши данные сохранены.",
  "Theme": "Тема",
  "There are no tracks in this playlist.": "В этом плейлисте пока нет треков.",
  "Tint from cover": "Цвета обложки",
  "Title": "Название",
  "Transparent background": "Прозрачный фон",
  "UI scale": "Масштаб",
  "Unavailable": "Недоступно",
  "Undo": "Отменить",
  "Unlike": "Убрать лайк",
  "Unmute": "Включить звук",
  "Up next was cleared.": "Следующие треки удалены из очереди.",
  "Up next": "Далее",
  "Update now?": "Обновить сейчас?",
  "Update": "Обновить",
  "Updates": "Обновления",
  "Working…": "Обработка…",
  "You have the latest version": "Установлена последняя версия",
  "Go+ only": "Только Go+",
  "Removed": "Удалено",
  "Couldn't confirm sign-in": "Не удалось подтвердить вход",
  "Couldn't load this track": "Трек не загрузился",
  "Related tracks aren't available right now.":
      "Похожие треки временно недоступны.",
  "Comments aren't available right now.": "Комментарии временно недоступны.",
  "You'll need to sign in with SoundCloud again. Local likes stay on this computer.": "При следующем запуске войдите в SoundCloud снова. Лайки останутся на компьютере.",
  "A Microsoft Edge window opened by scglow has not released the sign-in data yet. Close it, then press Retry.":
      "Закройте окно Microsoft Edge, открытое scglow, и нажмите «Повторить».",
  "Google sign-in opened in a Microsoft Edge window. Sign in there, then close that Edge window. scglow continues when it closes.": "Войдите через Google в окне Microsoft Edge и закройте его, чтобы продолжить.",
  "Couldn't check for updates.": "Не удалось проверить обновления.",
  "Couldn't check for updates. Check your connection and try again.":
      "Проверьте подключение и попробуйте снова.",
  "Couldn't check for updates. The request timed out.":
      "Сервер обновлений не ответил вовремя.",
  "Couldn't download the update.": "Не удалось загрузить обновление.",
  "Couldn't install the update.": "Не удалось установить обновление.",
  "Couldn't prepare the update folder.":
      "Не удалось подготовить папку обновлений.",
  "Couldn't start the installer.": "Не удалось запустить установщик.",
  "No releases found.": "Релизов пока нет.",
  "Couldn't read the latest version.":
      "Не удалось определить последнюю версию.",
  "Couldn't read the release information.":
      "Не удалось прочитать сведения о версии.",
  "A newer version is out, but no Windows package was attached.":
      "Для новой версии отсутствует пакет Windows.",
  "A newer version is out, but it has no SHA-256 checksum.":
      "У новой версии отсутствует контрольная сумма SHA-256.",
};

extension ScStrings on BuildContext {
  String tr(String source) {
    final ru = Localizations.maybeLocaleOf(this)?.languageCode == 'ru';
    if (source == 'Shortcut list') {
      return ru
          ? 'Ctrl + ,    Настройки\nCtrl + F    Поиск\nAlt + ← / →    Назад и вперёд\nПробел    Пауза или воспроизведение\n← / →    Перемотка на 5 секунд\nEsc    Закрыть панель'
          : 'Ctrl + ,    Settings\nCtrl + F    Search\nAlt + ← / →    Back and forward\nSpace    Play or pause\n← / →    Seek 5 seconds\nEsc    Close panel';
    }
    if (source == 'Profile description') {
      return ru
          ? 'Файл сохраняется в «Документы». Для импорта скопируйте текст JSON и нажмите «Вставить JSON». Профиль содержит только настройки интерфейса.'
          : 'Exports go to Documents. To import, copy the JSON text and choose Paste JSON. Only interface preferences are included.';
    }
    if (!ru) return source;
    if (source.startsWith('Version ')) {
      return source
          .replaceFirst('Version ', 'Версия ')
          .replaceFirst(' is available', ' доступна')
          .replaceFirst(' available', ' доступна');
    }
    if (source.startsWith('Current version ')) {
      return source.replaceFirst('Current version ', 'Текущая версия ');
    }
    if (source.startsWith('Downloading ')) {
      return source.replaceFirst('Downloading ', 'Загрузка ');
    }
    if (source.startsWith('Play ') && !_ru.containsKey(source)) {
      return source.replaceFirst('Play ', 'Слушать ');
    }
    if (source.startsWith('SoundCloud changed something')) {
      return source.replaceFirst(
        'SoundCloud changed something',
        'Изменения в SoundCloud',
      );
    }
    if (source.startsWith('Nothing in your library matches “')) {
      return source.replaceFirst(
        'Nothing in your library matches',
        'В библиотеке нет совпадений для',
      );
    }
    if (RegExp(r'^\d+ tracks$').hasMatch(source)) {
      return 'Треков · ${source.split(' ').first}';
    }
    return _ru[source] ?? source;
  }
}
