# exteraGram Desktop

[English](README.md) | **Русский**

Форк [`tdesktop`](https://github.com/telegramdesktop/tdesktop), в котором старый интерфейс на `QWidget`/`QPainter` заменён на встроенный **Flutter Desktop**. Объединяет дизайн и возможности [**exteraGram**](https://github.com/exteraSquad/exteraGram), а также анти-удаление/историю правок и Ghost Mode из [**AyuGram**](https://github.com/AyuGram/AyuGramDesktop).

> **Статус платформ:** сборка под Linux (`flutter_linux_gtk`) уже работает. Порт под Windows (`flutter_windows`) в плане ниже.

## Отличия от upstream `tdesktop`

### Flutter Desktop UI и мост
- Внутрипроцессный мост C-ABI / `dart:ffi` (`crl::on_main` и `Dart_PostCObject_DL`, без фонового демона).
- Пайплайн внешних текстур (`FlPixelBufferTexture` на Linux, абстракция под Windows) с viewport-гейтингом и ограниченными LRU-кэшами.
- Безрамочное окно с CSD-хромом, пружинные 120Hz-переходы, векторные SVG-иконки, Apple и кастомные эмодзи.
- Режимы производительности (`Ultra` / `Balanced` / `Режим картошки`) с автоопределением железа, сжатием атласа эмодзи, отключением блюра/тикеров и автопаузой при сворачивании.

### exteraGram
- Оформление, темы и расширенные настройки в духе мобильного клиента.
- Встроенный inline-конвертер (валюты, единицы измерения, часовые пояса, математика).
- Переработанные экраны профиля, Telegram Stars, коллекционных NFT-подарков и Gram/TON-кошелька.
- Многовкладочные Mini Apps на WebKitGTK с нижней полкой свёрнутых окон и JS-мостом.
- Доработки форумов (счётчики непрочитанных топиков, полоса последних топиков, раздельные уведомления: in-app в фокусе и системные при расфокусе).

### AyuGram
- Перехват удалений и правок в локальную базу SQLite WAL (`ayu_store.db`).
- Маркеры удалённых/изменённых сообщений прямо в ленте Flutter.
- Браузер локального архива с экспортом в JSON, HTML и TXT.
- Переключатели Ghost Mode, включая `Read on Server`.

## Структура репозитория

```text
Telegram/SourceFiles/
  flutter_bridge/         # C-ABI / dart:ffi мост, текстуры, WebView-хост, ayu_store
    secret_chats/         # MTProto E2E движок + зашифрованное SQLite-хранилище
  core/, window/, ...     # Минимальные хуки в upstream tdesktop (-new-ui режим)
flutter_ui/lib/
  bridge/                 # FFI-биндинги + фоновый изолят разбора JSON
  models/, state/, theme/ # Модели, ChatStore/контроллеры, палитры, пружины
  widgets/                # Модульные Flutter-экраны, редакторы, пикеры и модалки
```

## Сборка

Полная инструкция, зависимости и флаги запуска вынесены в **[BUILDING.md](BUILDING.md)**.

- **Linux:** поддерживается (`flutter_linux_gtk` + `webkit2gtk-4.1`).
- **Windows:** в разработке (заглушки хоста подготовлены, интеграция `flutter_windows` впереди).

## TODO

### Windows
- Нативный Win32-хост (`flutter_host_windows.cpp`: безрамочное окно, трей, DPI, протокол `tg://`).
- Внешние текстуры (`flutter_textures_windows.cpp`), Mini Apps на WebView2 и Windows Toast-уведомления.

### Функции
- Запись видео-кружков с веб-камеры.
- Поддержка WebAuthn Passkeys на Linux GTK и Windows.
- Загрузка CDN-медиа в секретных чатах.
- Опциональное шифрование локальных баз через SQLCipher.

### Поддержка и чистка
- Разбиение оставшихся крупных Dart/C++ файлов на небольшие модули.
- Перевод оставшихся прямых слушателей `ChatStore` на узкие `ValueNotifier`-ы.
- Удаление старого Qt-fallback после полного покрытия `-new-ui`.

## Благодарности и лицензия

- Основано на [`tdesktop`](https://github.com/telegramdesktop/tdesktop).
- Идеи и функционал вдохновлены [**exteraGram**](https://github.com/exteraSquad/exteraGram) и [**AyuGram**](https://github.com/AyuGram/AyuGramDesktop).
- Лицензия **GNU GPLv3** с исключением **OpenSSL**. Подробности — в [LICENSE](LICENSE) и [LEGAL](LEGAL).
