# План реализации: Content Protection и Disappearing Media

Составлено 31.12.2026 по коду `0dd881dd10`. Этап 1 написан 31.12.2026 на ветке `stage-4-content-rules`, Swift-тесты ещё не запускались.

**Цель:** перейти от исследования к исправлениям, не ослабляя ни одной защиты Telegram.

**Основа:** [architecture.md](architecture.md) (пять слоёв), [tasks.md](tasks.md) (номера задач),
[experiments.md](experiments.md) (номера опытов). Номера этапов те же, что в architecture.md.

## Общие ограничения

- Код zxcgram не разрешает то, что запретил Telegram.
- Не делаем: снятие чужой защиты, скрытое сохранение одноразовых медиа, подавление уведомлений отправителю.
- Правки в файлах Telegram короткие, с меткой `// MARK: zxcgram`. Логика лежит в `Swiftgram/ZXC*`.
- Код с Postbox собирается внутри `TelegramCore` через `filegroup`. `AllowedImporters.txt` не растёт.
- Один этап = одна ветка `stage-*` от `main`. В конце чек-лист для iPhone и остановка.
- Отправка на GitHub, сборка, коммит и слияние только после отдельного «да».

## 1. Независимость от stage-3-winter

**Все этапы можно начинать от `main`, не дожидаясь `stage-3-winter`.** Ни один не использует её код. Пересекаются только
общие файлы:

| Общий файл | Этапы | Как избежать конфликта |
|---|---|---|
| `.github/workflows/zxcgram-checks.yml` | 1, 2, 4 | Пути по алфавиту до `ZXCDeletedMessages`, шаги в самом конце файла |
| `docs/DECISIONS.md` | каждый | Свой раздел ставить после «Spotify», не рядом с «Last seen» |
| `SimpleSettings.swift`, `SGSettingsController.swift`, строки `en`/`ru` | только 7 | Делать после решения о `stage-3-winter` или слить вручную |

Проверка перед каждой веткой: `git merge-tree` с `stage-3-winter`. Файлы `ChatContextMenus.swift`, `ChatListController.swift`,
`ChatListV2Screen.swift`, `ApplicationContext.swift` этот план не трогает.

| Этап | От `main` | Нужно до начала | Сборка IPA |
|---|---|---|---|
| 0. Опыты | да | ничего | нет |
| 1. Правила доступа | да | ничего | нет |
| 2. Правила медиа | да | ничего | нет |
| 3. Ошибки проверок и утечки текста | да | этап 1; К1 провести **до** установки сборки | да |
| 4. Ошибки включения защиты и отказы | да | для К-07 ничего, для К-06 желателен К2 | да |
| 5. Личные чаты | да | этап 1; К1 задаёт срочность | да |
| 6. Экран | да | К3, М6 | да |
| 7. Журнал `ZXCMediaEvents` | да, но общие файлы настроек | этап 2; М2, М4, М5, М7 | да |
| 8а. Временные файлы | да | ничего | да |
| 8б. Кеш после истечения | да | этап 2; М1 | да |

Сразу, ничего не дожидаясь: **0, 1, 2, 4 (часть К-07), 8а**.

## 2. Что добавила эта проверка

| № | Находка | Где | Статус |
|---|---|---|---|
| К-13 | Подпись перевода и проверка фактов дают копировать и отправить текст без проверки запрета | `ChatMessageTransferBubbleContentNode.swift:1730`, `ChatMessageFactCheckBubbleContentNode.swift:158` | Подтверждено в коде |
| К-14 | Уведомление передаёт iOS отправителя и текст (`INInteraction.donate`), признак запрета не читается | `NotificationService.swift:753` | Подтверждено в коде. Обычное поведение Telegram, нужно решение |
| М-06 | Временная копия звука для расшифровки не удаляется до перезапуска | `LocalMessageTranscription.swift:371`, `:376` | Подтверждено в коде. Одноразовым расшифровка не предлагается |
| М-07 | Истечение может прийти с сервера готовой заглушкой. Удаления старого файла на этом пути я не видел | `StoreMessage_Telegram.swift:582`, `:616` | Место замены уточнить на этапе 8б |

Проверено, запрет учтён: обычный текст (`ChatMessageTextBubbleContentNode.swift:1727`), сложный текст, подарки, виджеты и
расшифровка голосового (`ChatMessageInteractiveFileNode.swift:2222`), история правок.

## 3. Этапы

### Этап 0. Опыты

Код не меняется. На установленном IPA 7: К1 и М1 первыми, затем К3 с М6, К4, К2, остальные. Результаты в журнал
experiments.md. **К1 использует пункт JSON, который этап 3 уберёт у защищённых сообщений**, поэтому он идёт до этапа 3.

**Готово, когда:** у каждого проведённого опыта записаны дата, версия и вывод.

### Этап 1. Правила доступа (ветка `stage-4-content-rules`)

**Файлы:** создать `Swiftgram/ZXCContentAccess/{BUILD,CLAUDE.md}`, `Sources/ContentFacts.swift`,
`Sources/ContentAccess.swift`, `Sources/AutosaveRule.swift`, `ci/zxcgram/tests/ContentAccessTests.swift`,
`ci/zxcgram/tests/test_hooks.py`. Изменить `zxcgram-checks.yml`.

**Методы:**

```swift
public enum ContentAction: CaseIterable { case copy, forward, save, autosave, share, capture }
public enum ContentReason { case message, group, channel, peer, me, secretChat, timer, paid }
public enum ContentDecision: Equatable { case allowed, denied(ContentReason), unknown }

public struct ContentFacts: Equatable {
    public var message, group, channel: Bool       // flags of the message and of its chat
    public var peer, me: Bool?                     // nil: the private chat's data is not loaded
    public var secretChat, timer, paid, verificationCodes: Bool
}

public func contentDecision(_ action: ContentAction, facts: ContentFacts) -> ContentDecision
public func allowsAutosave(facts: ContentFacts) -> Bool   // only `.allowed` of `.autosave`
```

**Изменения:** только новые файлы, приложение их ещё не использует. `secretChat` запрещает `forward`, `autosave`
и `capture`, но не `copy`, `save`, `share`: так сейчас в Telegram. Перед написанием теста каждую строку таблицы сверить с разделом 4
документа A.

**Что изменено при реализации:**

- Сверка показала: из секретного чата Telegram разрешает сохранить и отправить вручную (меню `:1553`, галерея `:913`).
  Прежняя строка плана запрещала это, то есть отняла бы существующую возможность.
- `verificationCodes` только запрещает снимок. Исключение для копирования остаётся в строках Telegram: в модуле ни один
  признак не должен разрешать.
- Добавлены `ContentReason.verificationCodes`, `ContentReason.origin` (`me`, `owner`, `telegram`) и `contentDenials`.

**Тесты:**

- `everyReasonRefusesItsActions`: каждый признак отдельно, для каждого действия.
- `addingAReasonNeverAllows`: полный перебор, добавление признака никогда не разрешает.
- `unknownIsNeverAllowed`, `autosaveNeedsACertainYes`: `peer == nil` или `me == nil` даёт `unknown`, `allowsAutosave` возвращает `false`.
- `originsAreSeparate`, `ownSwitchLiftsOnlyItsOwnLimit`: свой запрет отделён от чужого и от правил Telegram.
- `chatTypes`: личный чат, группа, канал и супергруппа, секретный чат.
- `test_hooks.py`: список «файл → вызов» для существующих правок `MARK: zxcgram`. Удаление вызова из копии файла ломает тест.

**Риски:** таблица строже или мягче Telegram. Закрывается сверкой с документом A.

**Готово, когда:** тест крючков прошёл локально, тесты правил прошли в `zxcgram checks`. На iPhone проверять нечего.

### Этап 2. Правила медиа (ветка `stage-5-media-rules`)

**Файлы:** создать `Swiftgram/ZXCMediaEvents/{BUILD,CLAUDE.md}`, `Sources/MediaLifecycle.swift`,
`Sources/CacheCleanupRule.swift`, `ci/zxcgram/tests/MediaLifecycleTests.swift`. Изменить `zxcgram-checks.yml`.

**Методы:**

```swift
public enum MediaState: Equatable { case waiting, opened(at: Int32), expired(at: Int32) }
public enum MediaEvent { case openedHere(at: Int32), openedElsewhere(at: Int32), expired(at: Int32) }
public func nextState(_ state: MediaState, _ event: MediaEvent) -> MediaState

public enum CleanupDecision: Equatable { case remove, postpone, keep }
public func cleanupDecision(isExpired: Bool, isInUse: Bool, otherReferences: Int) -> CleanupDecision
```

**Изменения:** только новые файлы.

**Тесты:**

- `stateOnlyMovesForward`: после `expired` любое событие ничего не меняет.
- `secondOpeningKeepsTheFirstTime`: повторное открытие не меняет время.
- `expiryWithoutOpening`: `waiting` → `expired`, это путь М-07.
- `usedFileIsPostponed`: `isInUse` даёт `postpone`.
- `sharedFileIsKept`: `otherReferences > 0` даёт `keep`, даже если медиа истекло.
- `liveMediaIsNeverRemoved`: `isExpired == false` всегда `keep`.

**Риски:** модель разойдётся с настоящим циклом. Закрывается опытами М2, М5, М7 до этапа 7.

**Готово, когда:** тесты прошли в `zxcgram checks`.

### Этап 3. Ошибки проверок и утечки текста (ветка `stage-6-content-fixes`)

Задачи К-01…К-05, К-13, О-01.

| Файл | Метод | Изменение |
|---|---|---|
| `Swiftgram/ZXCContentAccess/TelegramCore/ZXCContentFacts.swift` (новый) | `public func zxcContentFacts(message: Message?, peer: Peer?, cachedData: CachedPeerData?) -> ContentFacts` | Собирает признаки |
| `submodules/TelegramCore/BUILD`, `submodules/TelegramUI/BUILD` | | Зависимость и `filegroup`, как у `ZXCGhost` |
| `StoreDownloadedMedia.swift:60` | `DownloadedMediaStoreContext.start` | В той же транзакции взять сообщение по `MessageReference.id`. Проверить `allowsAutosave` **до** выбора своего правила чата (`:83`). Закрывает К-01, К-02, К-03 |
| `StoreDownloadedMedia.swift:305` | `runTasks` | Рядом с `containsSecretMedia` проверить `item.message.isCopyProtected()`: дальше медиа идёт без ссылки на сообщение |
| `ChatControllerOpenPollContextMenu.swift:116`, `ChatControllerOpenTodoContextMenu.swift:148` | меню пункта | «Копировать» только без запрета. Условие уже есть рядом: `presentationInterfaceState.copyProtectionEnabled \|\| message.isCopyProtected()` |
| `ChatMessageTransferBubbleContentNode.swift:1730`, `ChatMessageFactCheckBubbleContentNode.swift:158` | создание `TextSelectionNode` | `enableCopy`, `enableShare` и `canCopy` по `associatedData.isCopyProtectionEnabled` и `isCopyProtected()` |
| `ChatInterfaceStateContextMenus.swift:1626` | меню сообщения | Не добавлять JSON для защищённых сообщений и медиа с таймером |
| `SGShowMessageJson.swift:36-39` | `showMessageJson` | После показа удалить копию: `removeCachedResources([fileResource.id])`. Просмотр держит свою ссылку (`TempBox.file`), она снимается в `deinit` |

**Тесты:** правила из этапа 1 с признаками автосохранения (группа, своё правило чата, признак сообщения). `test_hooks.py`
получает все строки таблицы. `PostboxImportCheck.py`. Сборка IPA.

**На iPhone, на своих чатах:** фото из группы и канала с запретом не попадает в «Фото», в том числе со своим правилом.
Из чата без запрета по-прежнему попадает. В опросе и списке нет «Копировать» при запрете и есть без него. JSON
открывается у обычного сообщения и закрывается без ошибок. Код входа копируется.

**Риски:**

- Данные личного чата ещё не загружены: правило ответит «неизвестно», и фото не сохранится. Проверить автосохранение в
  чате, который давно не открывали. Если пропуски частые, вернуться к правилу вместе.
- JSON у защищённых сообщений исчезнет. Это убирает существующую возможность, поэтому нужно ваше согласие (раздел 5).

**Готово, когда:** сборка прошла, все пункты для iPhone подтверждены, обычные чаты работают как раньше.

### Этап 4. Ошибки включения защиты и отказы (ветка `stage-7-content-errors`)

**К-07, начинать можно сразу.** Сейчас `CopyProtection.swift:19` превращает любую ошибку в пустое завершение, и экран
ведёт себя так, будто запрет включён.

| Файл | Метод | Изменение |
|---|---|---|
| `CopyProtection.swift:7` | `CopyProtectionResult` | Новый вариант `failed` |
| `CopyProtection.swift:12` | `_internal_toggleMessageCopyProtection` | Ошибка запроса и ненайденный чат дают `.single(.failed)`. Запись в базе не меняется |
| `Swiftgram/ZXCContentUI/Sources/RestrictionReason.swift` (новый) | `public func zxcPresentCopyProtectionFailure(context: AccountContext, enabled: Bool)` | Предупреждение поверх текущего экрана |
| `ProfileChatSettingsHandler.swift:115`, `:146` | `apply` | Подписаться на результат |
| `PeerInfoScreenPerformButtonAction.swift:826`, `:852` | `action` | То же для старого профиля |
| `submodules/TelegramUI/Sources/ChatController.swift:3050`, `:3060` | ответ на запрос «разрешить» | То же |
| `ChannelVisibilityController.swift:1951`, `:2064` | сохранение группы и канала | То же |

Экран профиля сразу уходит в чат, поэтому предупреждение показывается через `sharedContext.mainWindow`, а не через
закрывающийся экран. Текст: «Не удалось включить защиту. Сообщения в этом чате пока можно копировать и пересылать.» и
отдельный для выключения. Для двух новых строк понадобятся файлы строк `en` и `ru`, то есть небольшое пересечение с
`stage-3-winter`: добавлять рядом со строками «ZXC.Edits», а не в конец.

**К-06, после К2.**

| Файл | Метод | Изменение |
|---|---|---|
| `Swiftgram/ZXCContentAccess/Sources/ForwardFailure.swift` (новый) | `public func isForwardRestricted(errorCode: String) -> Bool` | Предполагаемый код `CHAT_FORWARDS_RESTRICTED`. В нашем коде его нет, подтвердить по К2 |
| `PendingMessageManager.swift:78`, `:104` | `PendingMessageFailureReason`, `sendMessageReasonForError` | Причина `contentProtected` |
| `ChatControllerLoadDisplayNode.swift:5345` | разбор причин | Текст существующей строки `Conversation.CopyProtectionForwardingDisabled…`. Менять вместе с перечислением: `default` там нет |
| `ShareScreenSendCoordinator.swift:376` | итог отправки | Та же причина вместо «этому собеседнику нельзя» |

**Тесты:** `forwardFailureReasons`: известный код, неизвестный код, пустая строка. `test_hooks.py`: у
`toggleMessageCopyProtection` не осталось вызова без обработки результата (8 мест).

**На iPhone:** в авиарежиме Telegram ждёт сеть и не считает это отказом, поэтому так ошибку не вызвать. Проверяется
обычное включение и выключение в личном чате, группе и канале. Сам отказ проверяется только в коде: это ограничение
останется записанным.

**Риски:** предупреждение не покажется, если окно занято другим. Двойное предупреждение при сохранении группы.

**Готово, когда:** успешный путь подтверждён на iPhone, все 8 мест обрабатывают результат, неизвестная ошибка ведёт себя
как раньше.

### Этап 5. Единые права во всех типах чатов (ветка `stage-8-private-chats`)

Задачи К-08, К-09, К-10, К-12. `Message.isCopyProtected()` (`MessageUtils.swift:562`) знает о сообщении, группе и канале,
но не о личном чате. Саму функцию не меняем: у неё нет доступа к данным чата.

| Файл | Место | Изменение |
|---|---|---|
| `ChatInterfaceStateContextMenus.swift:2984` | `chatAvailableMessageActionsImpl` | Учесть `copyProtectionMap` и `myCopyProtectionMap`: они уже загружены в этой функции (`:2743-2744`) |
| `ChatListSearchContainerNode.swift:1300` | меню в поиске | Брать `.forward` из результата этой функции |
| `ShareScreen.swift:413`, `ShareScreenSendCoordinator.swift:280` | копирование и отправка | Передать признак чата при открытии |
| `PeerMessagesMediaPlaylist.swift:75`, `SharedMediaPlayer.swift:252` | плеер | Признак чата. Образец: `OverlayAudioPlayerControllerNode.swift:561` |
| `GiftViewScreen.swift:3589` | текст подарка | То же |
| `GalleryController.swift:931` | источник `.custom` | Вместо `false` прочитать данные чата, как в `:905` |
| `ChatExternalFileGalleryItem.swift:331` | `actionButtonPressed` | Проверка перед «Поделиться» |

**Тесты:** таблица этапа 1 для `peer` и `me`. Крючки для каждой строки.

**На iPhone:** одна и та же проверка (меню, поиск, галерея, «Поделиться», плеер) в пяти чатах: личный с запретом
собеседника, личный со своим запретом, группа, супергруппа, канал. И в личном чате без запрета, где всё доступно.

**Риски:** лишний запрет, если данные чата устарели. Больше всего файлов Telegram из всех этапов, поэтому при К1 «сервер
сам ставит признак» этап уходит в конец.

**Готово, когда:** таблица «пять чатов × пять мест» заполнена на iPhone без расхождений.

### Этап 6. Экран (ветка `stage-9-screen-protection`)

Задачи К-11, М-03. Точный объём после К3 и М6.

| Файл | Метод | Изменение |
|---|---|---|
| `UIKitUtils.m:299` (`UIKitRuntimeUtils`) | рядом с `setLayerDisableScreenshots` | Функция «защита доступна», чтобы отказ не был молчаливым |
| `Swiftgram/ZXCContentUI/Sources/RecordingWarning.swift` (новый) | предупреждение | Общий текст с голосовым: `Chat_PlayOnceMesasge_DisableScreenCapture` |
| `SecretMediaPreviewController.swift:421` | `viewDidAppear` | При активной записи не показывать медиа, как `openViewOnceMediaMessage` (`ChatControllerOpenViewOnceMediaMessage.swift:124`) |

Уведомление отправителю о снимке остаётся как есть. Если медиа не показано из-за записи, отметка об открытии не ставится.

**Тесты:** крючки. **На iPhone:** запись до открытия, запись после открытия, фото, видео, голосовое, обычное фото.

**Риски:** проверка срабатывает при AirPlay. Внутренности iOS меняются.

**Готово, когда:** К3 и М6 повторены на новой сборке и результат соответствует описанию.

### Этап 7. Журнал `ZXCMediaEvents` (ветка `stage-10-media-events`)

| Файл | Метод | Изменение |
|---|---|---|
| `Swiftgram/ZXCMediaEvents/TelegramCore/ZXCMediaEventAttribute.swift` (новый) | `ZXCMediaEventAttribute`, `zxcRecordMediaEvent(message:attributes:event:)`, `zxcKeepMediaEvent(previous:updated:)` | Вид медиа, время открытия, время истечения, подтверждено ли. Без файла, миниатюры и подписи |
| `MarkMessageContentAsConsumedInteractively.swift:6` | открытие здесь | Запись **после** решения призрака `zxcHidesPlayback` |
| `MarkMessageContentAsConsumedInteractively.swift:178` | открытие на другом устройстве | Запись |
| `ManagedAutoremoveMessageOperations.swift:78` | истечение | Запись в ветке, где сообщение остаётся |
| `ManagedSynchronizeConsumeMessageContentsOperations.swift:134`, `:151` | окончательный отказ | Состояние «не подтверждено» (М-04) |
| `AccountManager.swift:173` | `declareEncodable` | Регистрация |
| `SyncCore_StandaloneAccountTransaction.swift:125` | `mergeMessageAttributes` | `zxcKeepMediaEvent` рядом с `zxcKeepEditHistory` |
| `Swiftgram/ZXCContentUI/Sources/MediaEventRow.swift` (новый) | строка меню | Показ события |
| `SimpleSettings.swift`, `SGSettingsController.swift`, строки | `zxcMediaEvents` | Выключено по умолчанию |

**Совместимость:**

| Модуль | Правило | Проверка |
|---|---|---|
| ZXCGhost | Журнал не влияет на отправку отметки. Медиа с таймером сообщается всегда | Отправитель видит «просмотрено» с призраком и без |
| ZXCDeletedMessages | Сообщение с таймером не сохраняется после удаления, событие уходит с ним | Удалить у отправителя: у получателя ничего не осталось |
| ZXCEditHistory | Два атрибута переживают обновление сообщения независимо | Изменить подпись: обычная история на месте, у медиа с таймером её нет |

**Тесты:** правила этапа 2. Кодирование и чтение события, неизвестное поле. Поддельный ответ 400 (М3) на уровне правила.

**Риски:** откат на старую сборку, лишний личный след, время при сбитых часах (М4).

**Готово, когда:** таблица совместимости подтверждена, при выключенном журнале новых записей нет, откат на прошлую
сборку проверен.

### Этап 8. Очистка файлов

**8а. Временные файлы (ветка `stage-11-temp-files`), можно начинать сразу.** Задача М-06.

| Файл | Метод | Изменение |
|---|---|---|
| `LocalMessageTranscription.swift:371`, `:376` | `work` | Держать `TempBoxFile`, а не только путь. Освобождать в `Run.disposeAll()`: он вызывается и при успехе, и при отмене |

Риск: удалить файл, пока его читает декодер. Освобождать после завершения чтения на `decodeQueue`. Проверка на iPhone:
расшифровка голосового и видеосообщения, отмена на середине, повтор.

**8б. Кеш после истечения (ветка `stage-12-expired-cache`), после М1.** Задачи М-01, М-02, М-07.

| Файл | Метод | Изменение |
|---|---|---|
| `Swiftgram/ZXCMediaEvents/TelegramCore/ZXCExpiredMediaCleanup.swift` (новый) | `zxcScheduleExpiredMediaCleanup(transaction:message:)`, `zxcRunExpiredMediaCleanup(postbox:)` | Список номеров файлов в настройках базы, проверка ссылок `StorageBox.get(ids:)`, удаление `removeCachedResourcesWithResult(_:force:)` с `force: false` |
| `ManagedAutoremoveMessageOperations.swift:78` | обе ветки | Собрать номера `addMessageMediaResourceIdsToRemove` **до** замены или удаления |
| `MarkMessageContentAsConsumedInteractively.swift:178` | одноразовое | То же |
| Место замены медиа заглушкой с сервера | М-07 | Найти при реализации |
| Запуск аккаунта | | Повторить отложенное |

`DeleteMessages.swift` не меняем: через него идут все удаления, а нам нужны только истёкшие.

**Тесты:** правила этапа 2. **На iPhone:** видео 20-30 МБ с таймером, размер чата до и через минуту после закрытия.
Голосовое доигрывает до конца. То же видео без таймера в другом чате остаётся. Закрыть приложение во время просмотра,
открыть снова: файл дочищен. Сохранённые удалённые сообщения целы.

**Риски:** прерванный просмотр, общий файл двух сообщений, неполные записи `StorageBox`. Поэтому без `force`.

**Готово, когда:** опыт М1 повторён и размер уменьшается, остальные пункты не пострадали.

## 4. Порядок и сборки

1. **Этап 0** (вы, на IPA 7) и **этапы 1 и 2** (код и тесты). Сборка IPA не нужна.
2. **Этап 3**, затем **К-07** из этапа 4. Две ветки, две сборки.
3. **Этап 8а**, затем **5** или **6** по результатам К1 и К3.
4. **Этап 8б** по результату М1.
5. **Этап 7** последним: он единственный добавляет настройку и пишет новые данные.

Каждая сборка IPA занимает около 1 ч 45 мин в GitHub Actions. Тесты Swift тоже идут только там: на этом компьютере нет
`swiftc`. Локально проверяются Python-тесты, крючки, импорты и строки.

## 5. Что нужно решить

| Вопрос | Когда | Предложение |
|---|---|---|
| Убрать JSON у защищённых сообщений и медиа с таймером? | до этапа 3 | Да |
| Передавать ли iOS текст уведомлений из защищённых чатов (К-14)? | не срочно | Пока не менять: это поведение Telegram, правка может ухудшить уведомления |

## 6. На что смотреть при проверке

1. Чат без запрета: копирование, сохранение и пересылка не должны пострадать ни на одном этапе.
2. Чат, который давно не открывали: данные о запрете ещё не загружены.
3. Запрет включили, пока меню или «Поделиться» уже открыты.
4. Группа, которую Telegram превратил в супергруппу.
5. Закрытие приложения между открытием медиа и его истечением.
