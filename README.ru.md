<div align="center">

<a href="https://github.com/oviron/taugram"><img src="https://raw.githubusercontent.com/oviron/oviron/main/brand/banner-taugram.jpg" alt="Taugram: Telegram для macOS с режимом призрака" width="100%"></a>

[English](README.md) · **Русский**

<p>
  <a href="https://github.com/oviron/taugram/releases/latest"><img src="https://img.shields.io/github/v/release/oviron/taugram?style=flat-square&color=5CB3FF" alt="Последний релиз"></a>
  <a href="https://github.com/oviron/taugram/actions/workflows/check.yml"><img src="https://img.shields.io/github/actions/workflow/status/oviron/taugram/check.yml?branch=master&style=flat-square&label=checks" alt="Состояние проверок"></a>
  <img src="https://img.shields.io/badge/macOS_11%2B-Apple_Silicon-162B3D?style=flat-square" alt="macOS 11 и новее, Apple Silicon">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--2.0-2B6CB0?style=flat-square" alt="Лицензия GPL-2.0"></a>
</p>

</div>

# Taugram

Taugram - форк [Telegram для macOS](https://github.com/macosswift/telegram) в духе AyuGram и exteraGram. Он умеет всё, что умеет официальное приложение, и добавляет свой экран настроек: **Настройки → Taugram**.

Taugram не связан с Telegram.

## Об этом форке

**Статус:** поддерживаемый форк [kidzyaka/taugram](https://github.com/kidzyaka/taugram), пересобирается на каждый стабильный релиз Telegram для macOS. Готовые сборки работают на Mac с Apple Silicon и macOS 11 или новее; сборки для Intel нет.

Чем отличается от kidzyaka/taugram:

- Релизы собираются **без Dictator** - встроенного ИИ-агента Telegram (`LocalAgent` и `AIAssistantUI`). Их источник - ветка [`no-dictator`](https://github.com/oviron/taugram/tree/no-dictator); в `master` Dictator остаётся. Сборки с Dictator ищите в исходном проекте.
- Готовые сборки, которые обновляются сами из релизов этого репозитория.
- Исправления, которых ещё нет в исходном проекте. По релизам они перечислены в [CHANGELOG.md](CHANGELOG.md) (на английском).

### Установка

1. Скачайте `Taugram-<версия>-<сборка>-arm64-no-dictator.dmg` из [последнего релиза](https://github.com/oviron/taugram/releases/latest), откройте и перетащите `Taugram.app` в `/Applications`.
2. Сборки подписаны собственным сертификатом форка и не нотаризованы Apple, поэтому macOS блокирует первый запуск. Снимите карантин:
   ```bash
   xattr -dr com.apple.quarantine /Applications/Taugram.app
   ```

<details>
<summary>По желанию: проверить загрузку</summary>

До открытия DMG скачайте в ту же папку `SHA256SUMS` и `SHA256SUMS.sig` из того же релиза. Команды проверяют подпись Ed25519 открытым ключом форка, тем же, что встроен в приложение, а затем контрольную сумму. OpenSSL из macOS такую подпись не поддерживает, поэтому сначала поставьте другой: `brew install openssl`.

```bash
cd ~/Downloads
printf -- '-----BEGIN PUBLIC KEY-----\nMCowBQYDK2VwAyEA4aR8GHDObX5D4gQrHCd+0w8qsWkuxlWs/xImpf9iRV8=\n-----END PUBLIC KEY-----\n' > taugram.pem
base64 -d -i SHA256SUMS.sig -o SHA256SUMS.bin
"$(brew --prefix openssl)/bin/openssl" pkeyutl -verify -pubin -inkey taugram.pem -rawin -in SHA256SUMS -sigfile SHA256SUMS.bin &&
  shasum -a 256 --ignore-missing -c SHA256SUMS
```

Ожидаемый вывод: `Signature Verified Successfully` и `OK` рядом с именем DMG.

</details>

### Обновление и удаление

Релизные сборки раз в сутки проверяют этот репозиторий и предлагают установить новую версию. Перед заменой приложения они сверяют подпись файла `SHA256SUMS`, контрольную сумму и подпись кода. Отключить ежедневную проверку или запустить её вручную можно в **Настройки → Taugram → Обновления**. Приложение должно лежать в `/Applications` или другой папке, куда у вас есть право записи.

Чтобы удалить Taugram, завершите его сеанс на другом устройстве в **Настройки → Устройства** или выйдите из аккаунта в самом Taugram, затем удалите `Taugram.app`. Локальные данные остаются в `~/Library/Application Support/com.kidzyaka.taugram`, пока вы не удалите эту папку. У сборок нет идентификатора команды Apple, поэтому ключ базы и данные код-пароля лежат в этой папке в файлах, доступных только вашей учётной записи, а не в Связке ключей.

О проблемах этих сборок пишите в [issues этого репозитория](https://github.com/oviron/taugram/issues).

## Возможности

### Повседневные

Доступны всегда.

| Возможность | Что делает |
|---|---|
| **Режим OLED** | Чёрный фон без размытия. Тема закреплена, пока режим включён, потом возвращается прежняя. |
| **Редактор цветов** | Меняет любой цвет текущей темы, результат сразу виден во всём приложении. Импорт и экспорт файлов `.palette`. |
| **Иконки приложения** | Classic, Ocean, Midnight, Synthwave, Terminal и другие, без Telegram Premium. |
| **Замок на чаты** | Прячет выбранные чаты за код-паролем, при желании с Touch ID для каждого чата. Закрытые чаты не показывают текст ни в списке, ни в уведомлениях. |
| **ID и дата-центр** | В профиле видны ID в формате Bot API и дата-центр. Нажмите на ID, чтобы скопировать его. |
| **Секунды во времени сообщений** | Время сообщений показывается с секундами. |
| **Скрыть истории** | Убирает истории из списка чатов. |
| **Скрыть новости** | Убирает вкладку News, панель News в каналах, фоновую загрузку новостей и действия ИИ с ними, возвращает вкладку «Контакты». |

Замок на чаты защищает интерфейс, а не диск. Локальная база зашифрована, только когда включён код-пароль приложения.

### Опасные

Скрыты, пока вы не примете риск. См. [Риски](#риски).

| Возможность | Что делает |
|---|---|
| **Режим призрака** | Не отправляет отметки о прочтении, статус «в сети» и «печатает». Истории, голосовые и упоминания не помечаются просмотренными, просмотры в каналах не засчитываются. У каждой части свой переключатель; ⌥⌘G переключает все. По умолчанию отправка сообщения или реакция всё же отмечает чат прочитанным до этого места; чтобы этого не было, выключите **Отмечать прочитанным при отправке или реакции**. |
| **Удалённые сообщения** | Сообщения, удалённые другими, остаются в чате с пометкой и временем удаления. |
| **История правок** | Хранит до 50 прежних версий изменённого сообщения. Открывается из меню сообщения. |
| **Защищённый контент** | Копирование и сохранение из чатов, где это запрещено. Вместо пересылки защищённого сообщения отправляется копия. |
| **Самоуничтожающиеся медиа** | Просмотр таких фото и видео на Mac, в том числе без уведомления отправителя. Для секретных чатов отдельный переключатель. |

### В работе

- MCP-сервер, чтобы ИИ-агенты могли читать ваши чаты и отправлять сообщения. Он локальный; и сервер, и отправка по умолчанию выключены. Если разрешить отправку, каждое сообщение нужно подтверждать, пока вы не отключите подтверждения или не отметите чат доверенным.
- Отметка для создателя Taugram и участников.

Полный план - [docs/taugram/ROADMAP.md](docs/taugram/ROADMAP.md).

## Риски

Опасные функции нарушают [условия использования API Telegram](https://core.telegram.org/api/terms). Telegram может ограничить или заблокировать аккаунт, который ими пользуется. Вы пользуетесь ими на свой риск.

Taugram спрашивает об этом один раз, при первом запуске. Кнопка включения неактивна 10 секунд, закрыть окно без выбора нельзя. Если отказаться, опасные функции останутся скрытыми.

Изменить решение можно в **Настройки → Taugram → Опасные функции**. Этот же переключатель разом выключает их все.

## Приватность

- У Taugram нет своих серверов.
- Taugram не добавляет аналитику и отчёты о сбоях. Ключи AppCenter и Firebase официального приложения удалены.
- Сборки из исходников сами не обновляются: заберите изменения и пересоберите. Релизные сборки этого форка проверяют его релизы на GitHub, см. [Обновление и удаление](#обновление-и-удаление).

## Работа с кодом

- [docs/START_HERE.md](docs/START_HERE.md) объясняет архитектуру: интерфейс написан на Loom, декларативном языке и движке (`packages/Loom`), а почти каждая функция живёт в Swift-пакете внутри `packages/`.
- [docs/HOW_TO.md](docs/HOW_TO.md) - пошаговые рецепты: добавить экран, настройку, строку, XPC-сервис; починить сбой по отчёту; перенести функцию из telegram-ios.
- `tools/tgdocs/tgdocs` ищет по всему этому из терминала: `tgdocs search "<слова>"`, `tgdocs module <Package>`, `tgdocs where "<текст интерфейса, id экрана или тип>"`. Правила для агентов и людей - в [AGENTS.md](AGENTS.md).

## Сборка

Требования, подробности и решение проблем - в [INSTALL.md](INSTALL.md) (на английском).

1. Установите Xcode 16 или новее, Homebrew и Rust (rustup). Для Xcode 27 сначала прочитайте [XCODE27.md](XCODE27.md).
2. Клонируйте с сабмодулями. Из ветки `no-dictator` собираются релизы; для сборки с Dictator берите `master`:
   ```bash
   git clone --recurse-submodules --branch no-dictator https://github.com/oviron/taugram.git
   cd taugram
   ```
3. Получите свои `api_id` и `api_hash` на [my.telegram.org/apps](https://my.telegram.org/apps). В репозитории их нет, без них приложение останавливается при запуске. Скопируйте шаблон и заполните его:
   ```bash
   cp Telegram-Mac/secrets.xcconfig.example Telegram-Mac/secrets.xcconfig
   ```
4. Один раз подготовьте машину и соберите нативные библиотеки:
   ```bash
   sh scripts/setup_build_env.sh --build
   ```
5. Откройте `Telegram-Mac.xcworkspace` в Xcode, выберите свою команду для подписи и соберите схему `Telegram`.

## Как устроен форк

Отличий от исходного кода намеренно немного, чтобы его обновления было легко вливать.

- Собственный код Taugram - в `packages/TauSettings` и `packages/TauSettingsUI`.
- Изменения TelegramCore и Postbox хранятся патчем [scripts/telegram-ios-taugram.patch](scripts/telegram-ios-taugram.patch). Сабмодуль `telegram-ios` всегда указывает на коммит исходного проекта.
- Каждая правка в файлах ядра помечена `// Taugram`.

Правила работы в репозитории - в [AGENTS.md](AGENTS.md).

## Участие

Об ошибках самого Taugram и идеях пишите в [GitHub Issues kidzyaka/taugram](https://github.com/kidzyaka/taugram/issues). Не сообщайте об ошибках Taugram в Telegram.

Пулл-реквесты - по [CONTRIBUTING.md](CONTRIBUTING.md).

## Связанные проекты

- [regram](https://github.com/oviron/regram): Telegram для Windows 11 с режимом призрака, форк Unigram
- [AyuGramDesktop](https://github.com/oviron/AyuGramDesktop): сборки AyuGram на свежем Telegram Desktop для Windows и macOS
- [NagramXF-personal](https://github.com/oviron/NagramXF-personal): Nagram XF для Android с исправлениями, которые ещё ждут принятия в исходный проект

## Лицензия

Taugram распространяется по GNU General Public License версии 2.0, см. [LICENSE](LICENSE).

Основа - [Telegram для macOS](https://github.com/macosswift/telegram) команды Telegram.
