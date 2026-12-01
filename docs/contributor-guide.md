# Инструкция для переводчиков

## 1. Определите целевое приложение

Если нужно понять, какое приложение сейчас открыто на автомобиле:

```bash
adb shell dumpsys window | grep -E 'mCurrentFocus|mFocusedApp'
```

Если `grep` недоступен, можно выполнить просто:

```bash
adb shell dumpsys window
```

и найти нужный пакет вручную.

## 2. Найдите путь к APK на автомобиле

Зная package name, выполните:

```bash
adb shell pm path com.qinggan.app.setting
```

Пример результата:

```text
package:/system/priv-app/Setting/Setting.apk
```

## 3. Скачайте APK с автомобиля

После того как получили путь, скачайте APK:

```bash
adb pull /system/priv-app/Setting/Setting.apk ./Setting.apk
```

Штатные APK не должны попадать в публичный репозиторий.

## 4. Извлеките строки из APK

Подойдут любые привычные Android-инструменты, например:

- `apktool`
- Android Studio / JADX / другие декомпиляторы ресурсов

Пример с `apktool`:

```bash
apktool d Setting.apk -o Setting_src
```

После этого ищите строки в:

```text
Setting_src/res/values*/strings.xml
```

## 5. Найдите нужный overlay-проект

Overlay-проекты лежат в [`source code`](../source%20code).

Ориентируйтесь по package name:

- `com.qinggan.app.setting` -> `ruvoyahoverlaysetting`
- `com.qinggan.app.launcher` -> `ruvoyahoverlaylauncher`
- `com.qinggan.app.vehicle` -> `ruvoyahoverlayvehicle`
- `com.qinggan.app.vehiclesetting` -> `ruvoyahoverlayvehiclesetting`
- `com.qinggan.app.hiboard` -> `ruvoyahoverlayhiboard`
- `com.qinggan.bluetoothphone` -> `ruvoyahoverlaybluetoothphone`
- `com.qinggan.dvr` -> `ruvoyahoverlaydvr`
- `com.arcsoft.sentryService` -> `ruvoyahoverlaysentry` (попапы режима «Сторож»)
- `com.qinggan.app.factorytest` -> `ruvoyahoverlayfactorytest` (заводская диагностика, английский)
- `com.baidu.universalparking` -> `ruvoyahoverlayparking` (APA/HAVP/RPA)

Остальные добавленные приложения и границы текущего покрытия перечислены в [аудите 7.3.1](firmware-7.3.1-audit.md).

## 6. Куда добавлять перевод

Редактируйте только канонический файл приложения:

- `translations/<app>/strings.xml`

Обычно:

- в `translations/<app>/strings.xml` лежат сами переводы
- в `overlays.xml` задаётся соответствие штатным строкам приложения

Если нужной строки ещё нет, добавьте её в `translations/<app>/strings.xml` и при необходимости привяжите в `source code/<project>/app/src/main/res/xml/overlays.xml`.

В некоторых приложениях есть `translations/<app>/imported.xml`: это генерируемые переводы из штатной русской локализации
и точных совпадений с существующими ручными переводами. Не правьте этот файл вручную.
Чтобы изменить импортированный перевод, добавьте строку или массив с тем же именем в `strings.xml`.
Ручной перевод всегда перекрывает импортированный.
Отдельное исключение безопасности — генерируемый `kept-original.xml`:
он сохраняет штатные голосовые предупреждения по списку `stock-speech-policy.json`
и имеет приоритет над обоими слоями переводов. Его ссылки разворачиваются в исходные
литералы, чтобы перевод экранной строки не изменил связанное озвучивание.
Файлы `kept-original-en.xml` и аналогичные сохраняют отличия штатной речи между локалями,
если такие отличия есть; например, предупреждение о предстоящем или текущем движении сиденья.
Не переводите эти фразы до проверки поддержки русского языка штатным TTS.

Не редактируйте вручную:

- `source code/<project>/app/src/main/res/values/strings.xml`
- `source code/<project>/app/src/main/res/values-en/strings.xml`
- `source code/<project>/app/src/main/res/values-zh/strings.xml`
- `source code/<project>/app/src/main/res/values-zh-rCN/strings.xml`

Эти файлы генерируются скриптами перед сборкой из `translations/<app>/strings.xml`.

## 7. Правило по длине строки

- Новый текст по возможности должен быть не длиннее английского или китайского оригинала.
- Если русский вариант длиннее, вы обязаны проверить его на реальном автомобиле до отправки PR.
- В PR обязательно укажите, что длинные строки были проверены на автомобиле.

Это важно, потому что слишком длинный текст может обрезаться, наезжать на соседние элементы или ломать layout.

## 8. Локальная сборка

Для локальной проверки на автомобиле используйте один пользовательский entrypoint:

```powershell
.\scripts\build-overlay.ps1 -App setting
```

Этот скрипт:

- берёт `translations/setting/strings.xml`
- автоматически раскладывает его в четыре папки `values*`, включая `values-zh-rCN` для ресурсов 7.3.1
- собирает нужный overlay APK

Каждый overlay-проект по-прежнему собирается отдельно. Пример результата для `setting`:

```powershell
.\scripts\build-overlay.ps1 -App setting
```

Или на macOS/Linux:

```bash
pwsh ./scripts/build-overlay.ps1 -App setting
```

Готовый APK окажется в:

```text
source code/ruvoyahoverlaysetting/app/build/outputs/apk/debug/
```

## 9. Preview в рамках PR

- Создайте свой fork репозитория.
- Внесите изменения в своём fork и откройте PR в основной репозиторий.
- В комментарии к PR напишите `/build`.
- После завершения workflow дождитесь ответного комментария в PR со ссылкой на ZIP-артефакт.
- Установите пакет на автомобиль и проверьте результат.
- После проверки отметьте checklist в PR.

## 10. Что писать в PR

Минимум:

- для какого штатного приложения сделан перевод
- какие строки добавлены или изменены
- есть ли строки длиннее оригинала
- были ли длинные строки проверены на автомобиле
- собран ли preview-пакет командой `/build` и проверен ли он на автомобиле

## 11. Чего делать не нужно

- не коммитьте штатные APK из автомобиля
- не коммитьте `build/`, `.gradle/`, `local.properties`
- не создавайте релизные архивы внутри репозитория

## 12. Аудит ресурсов прошивки

Для сравнения декодированных через apktool приложений с каноническими переводами:

```powershell
.\scripts\audit-firmware.ps1 -DecodedRoot C:\Firmware\decoded -OutputPath C:\Firmware\audit.json
```

В `decoded` должна находиться отдельная папка каждого приложения с `AndroidManifest.xml` и `res/values*/`.
Скрипт сопоставляет пакеты по манифестам overlay, учитывает строки, строковые массивы и plurals во всех конфигурациях.
При сравнении учитываются оба слоя: `imported.xml` и ручной `strings.xml`.
Отчёт показывает отсутствующие и устаревшие ключи, в том числе ресурсы без overlay-проекта.
Присутствие ключа не подтверждает корректность перевода, его активацию или проверку экрана на автомобиле.
Среди отсутствующих ресурсов могут быть технические значения и стандартные библиотечные надписи; их нужно разбирать вручную.

Декодированные приложения и JSON-отчёт храните вне репозитория.

## 13. Импорт точных совпадений

Обычная сборка и CI не требуют штатной прошивки или Python: готовые `imported.xml` хранятся в репозитории.
Для повторной генерации на машине переводчика нужен Python 3.9+ и локально декодированные приложения:

```powershell
python .\scripts\import-firmware-translations.py --decoded-root C:\Firmware\decoded --report C:\Firmware\import-report.json --write --validate
```

Скрипт не изменяет ручные файлы `strings.xml` и не использует сетевые сервисы.
Он проверяет существование ключей, подстановки формата, ссылки между переводами и количество/порядок элементов массивов.
Неоднозначные совпадения не выбираются автоматически.
Для приложений с перемешанными интерфейсными ресурсами и голосовыми командами
`resource-import-policy.json` дополнительно ограничивает импорт перечнем UI-ключей.
Для словарей признаков распознавания речи и управляющих аннотаций импорт запрещён:
замена их текста не добавит движку поддержку русского языка и может сломать существующее управление.

Общие подписи компонентов берутся из явно указанных источников в `translations/shared-label-sources.json`.
Словарь `translations/vehicle-config-labels.json` используется только для подписей массивов конфигурации автомобиля,
не для числовых значений, команд или идентификаторов.

После генерации просмотрите изменения и отчёт, соберите overlay и проверьте его на автомобиле.

Перед упаковкой проверьте готовые APK (не только исходные манифесты):

```powershell
.\scripts\verify-overlay-apks.ps1 -Aapt2Path "$env:ANDROID_HOME\build-tools\34.0.0\aapt2.exe" -ApkSignerPath "$env:ANDROID_HOME\build-tools\34.0.0\apksigner.bat" -ReportPath C:\Firmware\overlay-verification.json
```

Проверка отклоняет прикладные классы, нативные библиотеки, неожиданные компоненты и разрешения,
несовпадение пакета/цели и недействительную подпись. Допускаются только автоматически
созданные Gradle классы `R` с ресурсными идентификаторами; обязательно `hasCode=false`.
Это структурная проверка, не полный аудит байткода и не доказательство активации RRO на автомобиле.
