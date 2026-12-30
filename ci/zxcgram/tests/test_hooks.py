import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
CORE = 'submodules/TelegramCore/Sources/'
UI = 'submodules/TelegramUI/'

# Calls into zxcgram from Telegram's files, with how many there must be at least. A merge with upstream can drop one
# without a build error. A new hook is added here.
HOOKS = {
    'Telegram/NotificationService/Sources/NotificationService.swift': {'zxcKeepDeletedMessages(': 1},
    # Ghost mode
    CORE + 'Account/Account.swift': {'zxcGhostOnlinePresence(': 1},
    CORE + 'State/AccountViewTracker.swift': {'ZXCGhost.shared.current': 1},
    CORE + 'State/Core/SyncCoreReadStateExecutors.swift': {'zxcGhostReadPush(': 2, 'zxcGhostLimited(': 1, 'zxcGhostReadSent(': 2},
    CORE + 'State/ManagedLocalInputActivities.swift': {'ZXCGhost.shared.current': 1},
    CORE + 'State/ManagedSecretChatOutgoingOperations.swift': {'zxcGhostDidSend(': 1},
    CORE + 'State/ManagedSynchronizeViewStoriesOperations.swift': {'ZXCGhost.shared.current': 1},
    CORE + 'State/PendingMessageManager.swift': {'zxcGhostDidSend(': 2},
    CORE + 'State/PendingThreadReads.swift': {'zxcGhostReadPush(': 1, 'zxcGhostReadSent(': 1},
    CORE + 'State/SynchronizePeerReadState.swift': {'zxcGhostReadPush(': 1, 'zxcGhostLimited(': 1, 'zxcGhostReadSent(': 1},
    CORE + 'TelegramEngine/Messages/ApplyMaxReadIndexInteractively.swift': {'zxcGhostReleaseRead(': 4, 'zxcGhostReleaseWithheldReads(': 1},
    CORE + 'TelegramEngine/Messages/MarkMessageContentAsConsumedInteractively.swift': {'zxcGhostHidesPlayback(': 1},
    CORE + 'TelegramEngine/Messages/ReplyThreadHistory.swift': {'ZXCGhost.shared.current': 1},
    CORE + 'TelegramEngine/Messages/Stories.swift': {'ZXCGhost.shared.current': 1},
    CORE + 'TelegramEngine/Messages/StoryListContext.swift': {'zxcGhostStoryReadMark(': 2},
    'submodules/ChatListUI/Sources/ChatContextMenus.swift': {'zxcGhostChatMenuItem(': 1, 'zxcHideChatMenuItem(': 1, 'zxcSendWithheldReads(': 2},
    'submodules/ChatListUI/Sources/ChatListController.swift': {'zxcGhostNavigationButton(': 1},
    UI + 'Components/ChatList/ChatListV2Screen/Sources/ChatListV2HeaderModel.swift': {'zxcGhostNavigationButton(': 1},
    # Deleted messages, edit history
    CORE + 'Account/AccountManager.swift': {'ZXCDeletedMessageAttribute.self': 1, 'ZXCEditHistoryAttribute.self': 1},
    CORE + 'State/HistoryViewStateValidation.swift': {'zxcRecordingEdit(': 3, 'zxcKeepDeletedMessages(': 3},
    CORE + 'State/ServerMessageMerge.swift': {'zxcRecordingEdit(': 1},
    CORE + 'State/StoredMessageConfirmation.swift': {'zxcKeepDeletedMessages(': 1},
    CORE + 'State/Sync/StateReplay+Messages.swift': {'zxcKeepDeletedMessages(': 2},
    CORE + 'SyncCore/SyncCore_StandaloneAccountTransaction.swift': {'zxcKeepEditHistory(': 1},
    CORE + 'TelegramEngine/Messages/DeleteMessagesInteractively.swift': {'zxcIsKeptDeletedMessage(': 1},
    UI + 'Components/Chat/ChatMessageDateAndStatusNode/Sources/StringForMessageTimestampStatus.swift': {'ZXCDeletedMessageAttribute': 1},
    UI + 'Sources/ChatInterfaceStateContextMenus.swift': {'ZXCDeletedMessageAttribute': 2, 'zxcEditHistoryController(': 1, 'zxcOwnTimedMedia(': 1},
    # Own media with a timer
    UI + 'Sources/ChatCameraFlow.swift': {'zxcSavesOwnTimedMedia(': 2, 'zxcSaveOwnMedia(': 1, 'ownMediaFiles(': 1, 'hasTimedMedia(': 1},
    UI + 'Sources/Chat/ChatControllerMediaRecording.swift': {'zxcSaveSentRoundVideo(': 1},
    UI + 'Components/LegacyCamera/Sources/LegacyCamera.swift': {'storeTimedAssets: ZXCOwnMediaSettings.shared.savesTimed(': 1},
    'submodules/MediaPickerUI/Sources/MediaPickerScreen.swift': {'zxcSavesOwnTimedMedia(': 1, 'zxcSaveOwnMedia(': 1, 'hasTimedMedia(': 1},
    UI + 'Components/ChatMediaSend/Sources/ChatMediaSendRender.swift': {'global.savesTimedMedia': 2},
    # Hidden chats
    'submodules/ChatListUI/Sources/ChatListSearchListPaneNode.swift': {'ZXCHiddenChats.shared.ids': 1, 'ZXCHiddenChats.shared.isHidden': 1},
    'submodules/ChatListUI/Sources/Node/ChatListNode.swift': {'ZXCHiddenChats.shared.signal': 1},
    'submodules/ChatListUI/Sources/Node/ChatListNodeEntries.swift': {'ZXCHiddenChats.shared.ids': 1},
    UI + 'Components/ChatList/ChatListV2Screen/Sources/ChatListV2PageData.swift': {'ZXCHiddenChats.shared.signal': 1},
    UI + 'Sources/ApplicationContext.swift': {'ZXCHiddenChats.shared.isHidden': 1, 'ZXCSpotify.shared.start': 1},
    UI + 'Sources/NavigateToChatController.swift': {'zxcUnlocking(': 3},
}


def missing_calls(text, calls):
    code = re.sub(r'(?m)(^|\s)//.*$', '', text)
    return [call for call, count in calls.items() if code.count(call) < count]


class HookTests(unittest.TestCase):
    def test_every_hook_is_in_place(self):
        for name, calls in HOOKS.items():
            with self.subTest(name):
                self.assertEqual(missing_calls((ROOT / name).read_text(encoding='utf-8'), calls), [])

    def test_notices_one_removed_or_commented_out_call(self):
        for name, calls in HOOKS.items():
            text = (ROOT / name).read_text(encoding='utf-8')
            for call in calls:
                first_call = r'(?m)^(?!\s*//)(.*)' + re.escape(call)
                removed = re.sub(first_call, r'\1', text, count=1)
                commented_out = re.sub(first_call, lambda match: '// ' + match.group(0), text, count=1)
                with self.subTest(name, call=call):
                    self.assertIn(call, missing_calls(removed, calls))
                    self.assertIn(call, missing_calls(commented_out, calls))


if __name__ == '__main__':
    unittest.main()
