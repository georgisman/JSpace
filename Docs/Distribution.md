# JSpace для Apple Silicon

## Локальная проверка

Запускай из корня проекта на Mac с Apple Silicon. Для новых SDK нужен полный Xcode. Скрипт автоматически выбирает /Applications/Xcode.app, если DEVELOPER_DIR не задан.

```sh
bash Tests/test.sh
bash build.sh
bash Packaging/dmg.sh build/JSpace.app build/JSpace-local.dmg
bash Tests/dmg.sh build/JSpace.app build/JSpace-local.dmg
```

По умолчанию используется подпись ad hoc. Последняя проверка подключает образ только для чтения, копирует пакет во временную папку, проверяет архитектуру, подпись, совпадение файлов и отключает образ. Она не устанавливает программу и не меняет настройки безопасности.

В старом образе makehybrid записывал координаты значков Finder внутрь .app. При копировании появлялись атрибуты com.apple.FinderInfo, и строгая проверка подписи завершалась ошибкой. Packaging/layout.py исправляет только эти координаты при создании нового каталога HFS+. Описание структуры каталога приведено в [Apple TN1150](https://developer.apple.com/library/archive/technotes/tn/tn1150.html).

## Сборка для распространения

Понадобятся действующий сертификат Developer ID Application с закрытым ключом и сохранённый профиль notarytool в связке ключей. Имя сертификата и имя профиля передаются через переменные окружения. Не помещай сертификаты, пароли или ключи в репозиторий.

```sh
export APP_SIGN_IDENTITY='Developer ID Application: NAME (TEAMID)'
export NOTARY_PROFILE='jspace-notary'
bash Packaging/release.sh
```

Скрипт собирает arm64 с Hardened Runtime и доверенной меткой времени, проверяет тип сертификата, отправляет архив приложения в Apple, прикрепляет подтверждение к .app, заново создаёт ZIP и собирает DMG. Затем подписывает и отправляет DMG в Apple, прикрепляет подтверждение к образу и выполняет проверки Gatekeeper и установленной копии. Готовые файлы появляются в build/release. Скрипт не публикует релиз на GitHub.

Перед публикацией скачай итоговый образ на чистый Mac и проверь первый запуск копии в «Программах» с включённым Gatekeeper. Локальный тест не воспроизводит все условия загрузки браузером. См. [требования к сертификатам Apple](https://developer.apple.com/documentation/security/resolving-common-notarization-issues) и [порядок нотариального заверения](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow).
