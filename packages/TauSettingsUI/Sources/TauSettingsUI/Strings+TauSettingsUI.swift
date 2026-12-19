import Foundation
import Localization

enum L {
    enum tau {
        static var appIconBlueprint: String { Localization.translate(key: "Tau.AppIcon.Blueprint", hash: 0xecb912ed42c38a85) }
        static var appIconClassic: String { Localization.translate(key: "Tau.AppIcon.Classic", hash: 0x705335cc994a74ec) }
        static var appIconLiquidGlass: String { Localization.translate(key: "Tau.AppIcon.LiquidGlass", hash: 0xc68e4ef89e0122bf) }
        static var appIconMidnight: String { Localization.translate(key: "Tau.AppIcon.Midnight", hash: 0x19a97a8546ef7e34) }
        static var appIconOG: String { Localization.translate(key: "Tau.AppIcon.OG", hash: 0xade89af2d908693d) }
        static var appIconOcean: String { Localization.translate(key: "Tau.AppIcon.Ocean", hash: 0x799695dd01f55c41) }
        static var appIconPaper: String { Localization.translate(key: "Tau.AppIcon.Paper", hash: 0x354c7ef485e00c73) }
        static var appIconPaperPlane: String { Localization.translate(key: "Tau.AppIcon.PaperPlane", hash: 0x73e2469904fcc0d9) }
        static var appIconPixel: String { Localization.translate(key: "Tau.AppIcon.Pixel", hash: 0xc4b1e7a1bb9094cb) }
        static var appIconSynthwave: String { Localization.translate(key: "Tau.AppIcon.Synthwave", hash: 0x9809e0a4ebf88ee6) }
        static var appIconTauCeti: String { Localization.translate(key: "Tau.AppIcon.TauCeti", hash: 0x665e9b0c72cf7f9b) }
        static var appIconTerminal: String { Localization.translate(key: "Tau.AppIcon.Terminal", hash: 0xfe23d75849f42b8b) }
        static var appIconViolet: String { Localization.translate(key: "Tau.AppIcon.Violet", hash: 0x1e1192efa2c2f7ce) }
        static var chatLockContinue: String { Localization.translate(key: "Tau.ChatLock.Continue", hash: 0xecdce657f03cf2ea) }
        static var chatLockKeychainError: String { Localization.translate(key: "Tau.ChatLock.KeychainError", hash: 0xf357787eb376ea41) }
        static var chatLockLock: String { Localization.translate(key: "Tau.ChatLock.Lock", hash: 0xdddbd484e02ddec3) }
        static var chatLockLockNeedsPasscodeText: String { Localization.translate(key: "Tau.ChatLock.LockNeedsPasscodeText", hash: 0x7b2c67ea1aa6dc20) }
        static var chatLockLockText: String { Localization.translate(key: "Tau.ChatLock.LockText", hash: 0x915ab1963ccc9ca1) }
        static var chatLockLockTitle: String { Localization.translate(key: "Tau.ChatLock.LockTitle", hash: 0xd8fdac27ec4572ce) }
        static var chatLockMinLength: String { Localization.translate(key: "Tau.ChatLock.MinLength", hash: 0x23beabd9b2503a38) }
        static var chatLockMismatch: String { Localization.translate(key: "Tau.ChatLock.Mismatch", hash: 0x348078e6c99d3327) }
        static var chatLockNewPasscodePlaceholder: String { Localization.translate(key: "Tau.ChatLock.NewPasscodePlaceholder", hash: 0xf9fa20f6450ab84a) }
        static var chatLockPasscodePlaceholder: String { Localization.translate(key: "Tau.ChatLock.PasscodePlaceholder", hash: 0x4c69c5aff38e1442) }
        static var chatLockRepeatPasscodePlaceholder: String { Localization.translate(key: "Tau.ChatLock.RepeatPasscodePlaceholder", hash: 0x0ca9a82367f746d4) }
        static var chatLockSave: String { Localization.translate(key: "Tau.ChatLock.Save", hash: 0x98d73b74a7692d6b) }
        static var chatLockSetupText: String { Localization.translate(key: "Tau.ChatLock.SetupText", hash: 0x6e581f3711526f22) }
        static var chatLockSetupTitle: String { Localization.translate(key: "Tau.ChatLock.SetupTitle", hash: 0xb3be4324afa1a778) }
        static func chatLockTooManyAttempts(_ p1: Int) -> String { Localization.translate(key: "Tau.ChatLock.TooManyAttempts", hash: 0xef746cb2e929970e, [p1]) }
        static var chatLockTouchIDCheckbox: String { Localization.translate(key: "Tau.ChatLock.TouchIDCheckbox", hash: 0xd38b92c76c6862f3) }
        static var chatLockVerifyText: String { Localization.translate(key: "Tau.ChatLock.VerifyText", hash: 0x297f93ed0c8982c5) }
        static var chatLockVerifyTitle: String { Localization.translate(key: "Tau.ChatLock.VerifyTitle", hash: 0x1bfcb4bb35bf7b60) }
        static var chatLockWrongPasscode: String { Localization.translate(key: "Tau.ChatLock.WrongPasscode", hash: 0x59d9cd2f6e5d0afa) }
        static var consentBody: String { Localization.translate(key: "Tau.Consent.Body", hash: 0xd2a889ad22b4508a) }
        static var consentDisable: String { Localization.translate(key: "Tau.Consent.Disable", hash: 0x84ed59bc20766918) }
        static var consentEnable: String { Localization.translate(key: "Tau.Consent.Enable", hash: 0x8c9b4db6ceda4f25) }
        static func consentEnableCountdown(_ p1: Int) -> String { Localization.translate(key: "Tau.Consent.EnableCountdown", hash: 0x1d3a24bded88304f, [p1]) }
        static var consentTitle: String { Localization.translate(key: "Tau.Consent.Title", hash: 0x42d65c74d53d3ed5) }
        static var ghostConsume: String { Localization.translate(key: "Tau.Ghost.Consume", hash: 0xe7d26d443e76b66e) }
        static var ghostMenuTitle: String { Localization.translate(key: "Tau.Ghost.MenuTitle", hash: 0xf18447e6838dede2) }
        static var ghostOnline: String { Localization.translate(key: "Tau.Ghost.Online", hash: 0x9d0f7c9d0b29b35a) }
        static var ghostRead: String { Localization.translate(key: "Tau.Ghost.Read", hash: 0xfe4a2ad245260be3) }
        static var ghostReadAfterSend: String { Localization.translate(key: "Tau.Ghost.ReadAfterSend", hash: 0x6b4c2ad75163b5ef) }
        static var ghostStories: String { Localization.translate(key: "Tau.Ghost.Stories", hash: 0x9d3ccb431037dca5) }
        static var ghostTyping: String { Localization.translate(key: "Tau.Ghost.Typing", hash: 0xa927387e64865ee5) }
        static var ghostViews: String { Localization.translate(key: "Tau.Ghost.Views", hash: 0xa9362915fd532c7f) }
        static var mcpEnableAllow: String { Localization.translate(key: "Tau.MCP.Enable.Allow", hash: 0x3ef1d2b4d0fe1f5e) }
        static var mcpEnableHeader: String { Localization.translate(key: "Tau.MCP.Enable.Header", hash: 0xc631f8923cf75b5f) }
        static var mcpEnableInfo: String { Localization.translate(key: "Tau.MCP.Enable.Info", hash: 0x004fee82f07970f3) }
        static var mcpEnableSharedChatsTitle: String { Localization.translate(key: "Tau.MCP.Enable.SharedChatsTitle", hash: 0x6cdb3e771631beee) }
        static var mcpLogClear: String { Localization.translate(key: "Tau.MCPLog.Clear", hash: 0xd436441a95c8b027) }
        static var mcpLogEmpty: String { Localization.translate(key: "Tau.MCPLog.Empty", hash: 0xd5163af36f7434a5) }
        static var mcpLogTitle: String { Localization.translate(key: "Tau.MCPLog.Title", hash: 0x0598fcc21878a9da) }
        static func mcpStatusFailed(_ p1: String) -> String { Localization.translate(key: "Tau.MCP.Status.Failed", hash: 0x4173c7070b8928f9, [p1]) }
        static func mcpStatusFailedPort(_ p1: Int) -> String { Localization.translate(key: "Tau.MCP.Status.FailedPort", hash: 0xde167e5a16864ff9, [p1]) }
        static func mcpStatusListening(_ p1: Int) -> String { Localization.translate(key: "Tau.MCP.Status.Listening", hash: 0xdb50590f4d460efc, [p1]) }
        static var mcpStatusStopped: String { Localization.translate(key: "Tau.MCP.Status.Stopped", hash: 0xbba2386005ba7aef) }
        static var mcpStatusUnavailable: String { Localization.translate(key: "Tau.MCP.Status.Unavailable", hash: 0x0ca72d25f0bb4ee6) }
        static var messageMenuFooter: String { Localization.translate(key: "Tau.MessageMenu.Footer", hash: 0x6352cad9a4ec2931) }
        static var messageMenuHeader: String { Localization.translate(key: "Tau.MessageMenu.Header", hash: 0x3ad9c4f67d37a25b) }
        static var messageMenuItemCopy: String { Localization.translate(key: "Tau.MessageMenu.Item.Copy", hash: 0x0e52b04ff9efdb29) }
        static var messageMenuItemCopyLink: String { Localization.translate(key: "Tau.MessageMenu.Item.CopyLink", hash: 0x97343ad5ac167ded) }
        static var messageMenuItemCopyMedia: String { Localization.translate(key: "Tau.MessageMenu.Item.CopyMedia", hash: 0x898dc01bbedc36ba) }
        static var messageMenuItemDelete: String { Localization.translate(key: "Tau.MessageMenu.Item.Delete", hash: 0xcda7cc4f4b8bb8b7) }
        static var messageMenuItemEdit: String { Localization.translate(key: "Tau.MessageMenu.Item.Edit", hash: 0x8b8a8fe1421dcea7) }
        static var messageMenuItemForward: String { Localization.translate(key: "Tau.MessageMenu.Item.Forward", hash: 0x6c5e73ef3c981ec8) }
        static var messageMenuItemPin: String { Localization.translate(key: "Tau.MessageMenu.Item.Pin", hash: 0xa0b9bb177c8760ce) }
        static var messageMenuItemQuote: String { Localization.translate(key: "Tau.MessageMenu.Item.Quote", hash: 0x987d782429336bae) }
        static var messageMenuItemReply: String { Localization.translate(key: "Tau.MessageMenu.Item.Reply", hash: 0xf9ea3bb7f92b2208) }
        static var messageMenuItemReport: String { Localization.translate(key: "Tau.MessageMenu.Item.Report", hash: 0x7edc1600750bde2a) }
        static var messageMenuItemSaveGif: String { Localization.translate(key: "Tau.MessageMenu.Item.SaveGif", hash: 0xfc9f8e7f1b4daa4b) }
        static var messageMenuItemSaveMedia: String { Localization.translate(key: "Tau.MessageMenu.Item.SaveMedia", hash: 0x2a95d656664394f2) }
        static var messageMenuItemSelect: String { Localization.translate(key: "Tau.MessageMenu.Item.Select", hash: 0x7950796c05575550) }
        static var messageMenuItemShare: String { Localization.translate(key: "Tau.MessageMenu.Item.Share", hash: 0x547fd172ba332bd4) }
        static var messageMenuItemSummarize: String { Localization.translate(key: "Tau.MessageMenu.Item.Summarize", hash: 0x2f1b0bf9b82ec0de) }
        static var messageMenuItemTranslate: String { Localization.translate(key: "Tau.MessageMenu.Item.Translate", hash: 0x226a3f74a2116eac) }
        static var messageMenuTitle: String { Localization.translate(key: "Tau.MessageMenu.Title", hash: 0xd71bd738597d02a0) }
        static var settingsAppIcon: String { Localization.translate(key: "Tau.Settings.AppIcon", hash: 0x93701a0e7f8cc124) }
        static var settingsAppearance: String { Localization.translate(key: "Tau.Settings.Appearance", hash: 0x974bd4154a1fe064) }
        static var settingsAppearanceFooter: String { Localization.translate(key: "Tau.Settings.AppearanceFooter", hash: 0xa3f7c81f30ea35b1) }
        static var settingsBypassProtection: String { Localization.translate(key: "Tau.Settings.BypassProtection", hash: 0x23d552fece58713b) }
        static var settingsChatLock: String { Localization.translate(key: "Tau.Settings.ChatLock", hash: 0x9bf1cfc972eed2ff) }
        static var settingsChatLockChange: String { Localization.translate(key: "Tau.Settings.ChatLockChange", hash: 0xe0f5131e0d41e059) }
        static var settingsChatLockOffFooter: String { Localization.translate(key: "Tau.Settings.ChatLockOffFooter", hash: 0xfde4469e4897bfc8) }
        static func settingsChatLockOnFooter(_ p1: Int) -> String { Localization.translate(key: "Tau.Settings.ChatLockOnFooter", hash: 0x3b2527241795f4a9, [p1]) }
        static var settingsChatLockRemove: String { Localization.translate(key: "Tau.Settings.ChatLockRemove", hash: 0x161085a7e7754ae5) }
        static var settingsChatLockSet: String { Localization.translate(key: "Tau.Settings.ChatLockSet", hash: 0xf8610387fcfdb72e) }
        static var settingsChats: String { Localization.translate(key: "Tau.Settings.Chats", hash: 0xc86df19ac33c1f5a) }
        static var settingsChatsFooter: String { Localization.translate(key: "Tau.Settings.ChatsFooter", hash: 0x44e723fa39953af3) }
        static var settingsDangerous: String { Localization.translate(key: "Tau.Settings.Dangerous", hash: 0xd03211568ebafa8b) }
        static var settingsDangerousOffFooter: String { Localization.translate(key: "Tau.Settings.DangerousOffFooter", hash: 0xc6756335dca6193f) }
        static var settingsDangerousOnFooter: String { Localization.translate(key: "Tau.Settings.DangerousOnFooter", hash: 0xb91120019c91457a) }
        static var settingsDangerousReview: String { Localization.translate(key: "Tau.Settings.DangerousReview", hash: 0xbf404527b211a560) }
        static var settingsDangerousToggle: String { Localization.translate(key: "Tau.Settings.DangerousToggle", hash: 0xd1cf53dcb224631b) }
        static var settingsDebugAllowed: String { Localization.translate(key: "Tau.Settings.DebugAllowed", hash: 0x64bc018fd03c3ff2) }
        static var settingsDebugBlocked: String { Localization.translate(key: "Tau.Settings.DebugBlocked", hash: 0x502d33f53fb9a594) }
        static var settingsDebugCoreDangerous: String { Localization.translate(key: "Tau.Settings.DebugCoreDangerous", hash: 0x41ba4b516e270b1b) }
        static var settingsDebugHeader: String { Localization.translate(key: "Tau.Settings.DebugHeader", hash: 0x946e4a516ada943c) }
        static var settingsFasterTransfers: String { Localization.translate(key: "Tau.Settings.FasterTransfers", hash: 0xca29266b55434c48) }
        static var settingsGhostAll: String { Localization.translate(key: "Tau.Settings.GhostAll", hash: 0x60ef1d2d2b11bb12) }
        static var settingsGhostFooter: String { Localization.translate(key: "Tau.Settings.GhostFooter", hash: 0x1fd876cc2b335cd1) }
        static var settingsGhostHeader: String { Localization.translate(key: "Tau.Settings.GhostHeader", hash: 0xf025238070f38068) }
        static func settingsHeader(_ p1: String) -> String { Localization.translate(key: "Tau.Settings.Header", hash: 0x077572d213f28f97, [p1]) }
        static var settingsHideBlocked: String { Localization.translate(key: "Tau.Settings.HideBlocked", hash: 0xc1dab5a9c5f2deac) }
        static var settingsHideNews: String { Localization.translate(key: "Tau.Settings.HideNews", hash: 0xf4bc7d596f2073cc) }
        static var settingsHideStories: String { Localization.translate(key: "Tau.Settings.HideStories", hash: 0x884318ad6c9c05be) }
        static var settingsHistoryFooter: String { Localization.translate(key: "Tau.Settings.HistoryFooter", hash: 0xb80f8668a9704b12) }
        static var settingsHistoryHeader: String { Localization.translate(key: "Tau.Settings.HistoryHeader", hash: 0x8eb41560fe07fc6c) }
        static var settingsKeepDeleted: String { Localization.translate(key: "Tau.Settings.KeepDeleted", hash: 0xf29185da98544dd2) }
        static var settingsKeepEdits: String { Localization.translate(key: "Tau.Settings.KeepEdits", hash: 0xd8831381551f6f51) }
        static var settingsLastSeenFooter: String { Localization.translate(key: "Tau.Settings.LastSeenFooter", hash: 0xfb70dc019977eb9d) }
        static var settingsLastSeenHeader: String { Localization.translate(key: "Tau.Settings.LastSeenHeader", hash: 0xde20195253e5b4ff) }
        static var settingsLocalTranscription: String { Localization.translate(key: "Tau.Settings.LocalTranscription", hash: 0x911708cb8a003209) }
        static var settingsMCP: String { Localization.translate(key: "Tau.Settings.MCP", hash: 0x9c7ec00e40b1c73c) }
        static var settingsMCPActivity: String { Localization.translate(key: "Tau.Settings.MCPActivity", hash: 0xf38fb898330a78fe) }
        static var settingsMCPAllowAccess: String { Localization.translate(key: "Tau.Settings.MCPAllowAccess", hash: 0xaee209a13efe58e1) }
        static var settingsMCPAllowManaging: String { Localization.translate(key: "Tau.Settings.MCPAllowManaging", hash: 0x894f8b9ee5efd17a) }
        static var settingsMCPAllowSending: String { Localization.translate(key: "Tau.Settings.MCPAllowSending", hash: 0x192076c45e9d1971) }
        static var settingsMCPConfigCopied: String { Localization.translate(key: "Tau.Settings.MCPConfigCopied", hash: 0x32fb622a7254ff1a) }
        static var settingsMCPConfirmActions: String { Localization.translate(key: "Tau.Settings.MCPConfirmActions", hash: 0x6449843eb2fd52a4) }
        static var settingsMCPCopyConfig: String { Localization.translate(key: "Tau.Settings.MCPCopyConfig", hash: 0xe25908c26a11bd23) }
        static var settingsMCPDisabledFooter: String { Localization.translate(key: "Tau.Settings.MCPDisabledFooter", hash: 0x3f422f580af8c129) }
        static func settingsMCPEnabledFooter(_ p1: String, _ p2: Int) -> String { Localization.translate(key: "Tau.Settings.MCPEnabledFooter", hash: 0x3e68ceaf9d2183a4, [p1, p2]) }
        static var settingsMCPForgetTrusted: String { Localization.translate(key: "Tau.Settings.MCPForgetTrusted", hash: 0x6683e9183da34d04) }
        static var settingsMCPOnlySharedChats: String { Localization.translate(key: "Tau.Settings.MCPOnlySharedChats", hash: 0x089a692fc666af14) }
        static var settingsMCPRevokeToken: String { Localization.translate(key: "Tau.Settings.MCPRevokeToken", hash: 0xd14e8df298805f27) }
        static var settingsMCPSharedChats: String { Localization.translate(key: "Tau.Settings.MCPSharedChats", hash: 0x3b369fc9b94954f2) }
        static var settingsMCPTokenRevoked: String { Localization.translate(key: "Tau.Settings.MCPTokenRevoked", hash: 0x8dc9337d61628709) }
        static var settingsMessageMenu: String { Localization.translate(key: "Tau.Settings.MessageMenu", hash: 0x047a3492a93aacc8) }
        static var settingsMessageSeconds: String { Localization.translate(key: "Tau.Settings.MessageSeconds", hash: 0x62b726c274ca6692) }
        static var settingsNetwork: String { Localization.translate(key: "Tau.Settings.Network", hash: 0xd04b6ebb92ade459) }
        static func settingsNetworkFooter(_ p1: Int) -> String { Localization.translate(key: "Tau.Settings.NetworkFooter", hash: 0x39befe8b572fdcc9, [p1]) }
        static var settingsOLEDMode: String { Localization.translate(key: "Tau.Settings.OLEDMode", hash: 0xb626fe3dde067d16) }
        static var settingsPressWhileSwiping: String { Localization.translate(key: "Tau.Settings.PressWhileSwiping", hash: 0x9158694ce0748ad8) }
        static var settingsProfile: String { Localization.translate(key: "Tau.Settings.Profile", hash: 0xd2f80b7224921524) }
        static var settingsProfileFooter: String { Localization.translate(key: "Tau.Settings.ProfileFooter", hash: 0x19f41491ba572877) }
        static var settingsProtectedFooter: String { Localization.translate(key: "Tau.Settings.ProtectedFooter", hash: 0x5cf0846e78a6244c) }
        static var settingsProtectedHeader: String { Localization.translate(key: "Tau.Settings.ProtectedHeader", hash: 0xe5a5d3f7d8553111) }
        static var settingsShowPeerId: String { Localization.translate(key: "Tau.Settings.ShowPeerId", hash: 0x73ff37761a90449d) }
        static var settingsShowSelfDestructing: String { Localization.translate(key: "Tau.Settings.ShowSelfDestructing", hash: 0x2630b36f60b3127a) }
        static var settingsSpeechModel: String { Localization.translate(key: "Tau.Settings.SpeechModel", hash: 0xa95f4c78bd6f1581) }
        static var settingsSpeechModelSystemShort: String { Localization.translate(key: "Tau.Settings.SpeechModelSystemShort", hash: 0xf8f121a585bc9201) }
        static var settingsSwipeOff: String { Localization.translate(key: "Tau.Settings.SwipeOff", hash: 0xa299dcb1e56e4d42) }
        static var settingsThemeEditor: String { Localization.translate(key: "Tau.Settings.ThemeEditor", hash: 0xec6e270144c33336) }
        static var settingsTitle: String { Localization.translate(key: "Tau.Settings.Title", hash: 0x925d73535b5c62fe) }
        static var settingsTrackHiddenLastSeen: String { Localization.translate(key: "Tau.Settings.TrackHiddenLastSeen", hash: 0x3b9a52d140a4da09) }
        static var settingsTranslator: String { Localization.translate(key: "Tau.Settings.Translator", hash: 0xb96bbf147fc4d0c1) }
        static var settingsTranslatorGoogle: String { Localization.translate(key: "Tau.Settings.TranslatorGoogle", hash: 0xfaad19d1ff4ac575) }
        static var settingsTranslatorTelegram: String { Localization.translate(key: "Tau.Settings.TranslatorTelegram", hash: 0xde0171e850e29f18) }
        static var settingsUpdates: String { Localization.translate(key: "Tau.Settings.Updates", hash: 0xa7ddce2c32c128d8) }
        static var settingsUpdatesAuto: String { Localization.translate(key: "Tau.Settings.UpdatesAuto", hash: 0x34208aaf292ce1d1) }
        static var settingsUpdatesCheck: String { Localization.translate(key: "Tau.Settings.UpdatesCheck", hash: 0x9bc0abb3fbf8cf10) }
        static var settingsUpdatesChecking: String { Localization.translate(key: "Tau.Settings.UpdatesChecking", hash: 0xfaa6dd94220e12ac) }
        static func settingsUpdatesFooter(_ p1: String, _ p2: String) -> String { Localization.translate(key: "Tau.Settings.UpdatesFooter", hash: 0x8dc55f052357d701, [p1, p2]) }
        static var settingsUpdatesInstalling: String { Localization.translate(key: "Tau.Settings.UpdatesInstalling", hash: 0x5636b26a33674272) }
        static var settingsViewOnceSecret: String { Localization.translate(key: "Tau.Settings.ViewOnceSecret", hash: 0x9be9344190a648d9) }
        static var settingsViewOnceUnseen: String { Localization.translate(key: "Tau.Settings.ViewOnceUnseen", hash: 0xd8ed4a79392018af) }
        static var speechModelsDeleteModel: String { Localization.translate(key: "Tau.SpeechModels.DeleteModel", hash: 0x859f68cfda746a98) }
        static var speechModelsDownload: String { Localization.translate(key: "Tau.SpeechModels.Download", hash: 0xf27daefab649c59f) }
        static func speechModelsDownloadFailed(_ p1: String) -> String { Localization.translate(key: "Tau.SpeechModels.DownloadFailed", hash: 0x55d85fbe705692a2, [p1]) }
        static var speechModelsDownloaded: String { Localization.translate(key: "Tau.SpeechModels.Downloaded", hash: 0x3d7cf3a6eba6151b) }
        static var speechModelsDownloading: String { Localization.translate(key: "Tau.SpeechModels.Downloading", hash: 0x435c4a605ea0e96f) }
        static var speechModelsFooter: String { Localization.translate(key: "Tau.SpeechModels.Footer", hash: 0x95653de01c6fe930) }
        static var speechModelsHeader: String { Localization.translate(key: "Tau.SpeechModels.Header", hash: 0x82b5282a1dfc8964) }
        static var speechModelsParakeetV3Info: String { Localization.translate(key: "Tau.SpeechModels.ParakeetV3.Info", hash: 0xda0ceb51e79e667d) }
        static var speechModelsParakeetV3Title: String { Localization.translate(key: "Tau.SpeechModels.ParakeetV3.Title", hash: 0x72a650f734113bd3) }
        static var speechModelsRequiresMacOS14: String { Localization.translate(key: "Tau.SpeechModels.RequiresMacOS14", hash: 0x3d8847188ddac917) }
        static var speechModelsSystemInfo: String { Localization.translate(key: "Tau.SpeechModels.System.Info", hash: 0x95077a34814e08d6) }
        static var speechModelsSystemTitle: String { Localization.translate(key: "Tau.SpeechModels.System.Title", hash: 0x2c9530fffd7caa21) }
        static var speechModelsTitle: String { Localization.translate(key: "Tau.SpeechModels.Title", hash: 0xb6a616c22a46b28b) }
        static var speechModelsWhisperLargeV3TurboInfo: String { Localization.translate(key: "Tau.SpeechModels.WhisperLargeV3Turbo.Info", hash: 0x257c5fb924608e89) }
        static var speechModelsWhisperLargeV3TurboTitle: String { Localization.translate(key: "Tau.SpeechModels.WhisperLargeV3Turbo.Title", hash: 0x78eeab8ac723e7ad) }
        static var swipeActionCopy: String { Localization.translate(key: "Tau.SwipeAction.Copy", hash: 0x418f63f6ff569dab) }
        static var swipeActionDelete: String { Localization.translate(key: "Tau.SwipeAction.Delete", hash: 0x3f36ca37abf684e1) }
        static var swipeActionEdit: String { Localization.translate(key: "Tau.SwipeAction.Edit", hash: 0xcdb7e0fbf909a65a) }
        static var swipeActionForward: String { Localization.translate(key: "Tau.SwipeAction.Forward", hash: 0x7ca78780ff1cc652) }
        static var swipeActionPin: String { Localization.translate(key: "Tau.SwipeAction.Pin", hash: 0x35451c1f1ff78798) }
        static var swipeActionReact: String { Localization.translate(key: "Tau.SwipeAction.React", hash: 0xd812054a9b3266c3) }
        static var swipeActionSaveToSaved: String { Localization.translate(key: "Tau.SwipeAction.SaveToSaved", hash: 0x5d43b7cf5ea9b186) }
        static var swipeActionSelect: String { Localization.translate(key: "Tau.SwipeAction.Select", hash: 0x2304f18f77e07eba) }
        static var themeEditorAddPoint: String { Localization.translate(key: "Tau.ThemeEditor.AddPoint", hash: 0xfd9aa80ed826be20) }
        static var themeEditorBubbleCorners: String { Localization.translate(key: "Tau.ThemeEditor.BubbleCorners", hash: 0xb8826f9f12db2f50) }
        static func themeEditorBubbleCornersDefault(_ p1: Int) -> String { Localization.translate(key: "Tau.ThemeEditor.BubbleCornersDefault", hash: 0x0f0d3dba02b63de5, [p1]) }
        static var themeEditorBubbleCornersFooter: String { Localization.translate(key: "Tau.ThemeEditor.BubbleCornersFooter", hash: 0x2ce27bee56450856) }
        static var themeEditorExport: String { Localization.translate(key: "Tau.ThemeEditor.Export", hash: 0x9dc6f63ae60371de) }
        static var themeEditorGradientFooter: String { Localization.translate(key: "Tau.ThemeEditor.GradientFooter", hash: 0xc22b779772b37837) }
        static var themeEditorGradientHeader: String { Localization.translate(key: "Tau.ThemeEditor.GradientHeader", hash: 0x862d704425a390dc) }
        static func themeEditorGradientPoint(_ p1: Int) -> String { Localization.translate(key: "Tau.ThemeEditor.GradientPoint", hash: 0x9a0a811dff6e14c6, [p1]) }
        static var themeEditorGroupChat: String { Localization.translate(key: "Tau.ThemeEditor.Group.Chat", hash: 0xeb10b5db09a2ce18) }
        static var themeEditorGroupGeneral: String { Localization.translate(key: "Tau.ThemeEditor.Group.General", hash: 0xc40afc6b3e175a4a) }
        static var themeEditorGroupIncoming: String { Localization.translate(key: "Tau.ThemeEditor.Group.Incoming", hash: 0x1b781196770d364e) }
        static var themeEditorGroupOther: String { Localization.translate(key: "Tau.ThemeEditor.Group.Other", hash: 0x301cb144a2a2f5fc) }
        static var themeEditorGroupOutgoing: String { Localization.translate(key: "Tau.ThemeEditor.Group.Outgoing", hash: 0xda3b91f8611f7564) }
        static var themeEditorImport: String { Localization.translate(key: "Tau.ThemeEditor.Import", hash: 0x40008856778379fa) }
        static var themeEditorOLEDNotice: String { Localization.translate(key: "Tau.ThemeEditor.OLEDNotice", hash: 0xb235a9344d96e73c) }
        static func themeEditorPaletteFooter(_ p1: String) -> String { Localization.translate(key: "Tau.ThemeEditor.PaletteFooter", hash: 0x2253c50a0f4d2ece, [p1]) }
        static var themeEditorRemoveLastPoint: String { Localization.translate(key: "Tau.ThemeEditor.RemoveLastPoint", hash: 0x9c013cfc40625a17) }
        static func themeEditorReset(_ p1: String) -> String { Localization.translate(key: "Tau.ThemeEditor.Reset", hash: 0xe5ac53242bf27905, [p1]) }
        static var themeEditorTitle: String { Localization.translate(key: "Tau.ThemeEditor.Title", hash: 0x15ea9e86aad184e3) }
        static func updateAvailableText(_ p1: String) -> String { Localization.translate(key: "Tau.Update.AvailableText", hash: 0x59049d80e328121b, [p1]) }
        static func updateAvailableTitle(_ p1: String) -> String { Localization.translate(key: "Tau.Update.AvailableTitle", hash: 0x8a1c635a69561412, [p1]) }
        static var updateCheckFailedText: String { Localization.translate(key: "Tau.Update.CheckFailedText", hash: 0x71ad655238e1ff56) }
        static var updateCheckFailedTitle: String { Localization.translate(key: "Tau.Update.CheckFailedTitle", hash: 0x8c748877f538b971) }
        static var updateInstall: String { Localization.translate(key: "Tau.Update.Install", hash: 0x5cccccb80ca30808) }
        static var updateInstallFailedTitle: String { Localization.translate(key: "Tau.Update.InstallFailedTitle", hash: 0xf5c459e770141f9f) }
        static var updateLater: String { Localization.translate(key: "Tau.Update.Later", hash: 0x458e939253fdfc8c) }
        static var updateManualText: String { Localization.translate(key: "Tau.Update.ManualText", hash: 0xa3a4dc89c5dcbd16) }
        static var updateOK: String { Localization.translate(key: "Tau.Update.OK", hash: 0x3e97285c7ea4035b) }
        static var updateOpenPage: String { Localization.translate(key: "Tau.Update.OpenPage", hash: 0xad1f855cb647aa9e) }
        static var updateReasonDiskImage: String { Localization.translate(key: "Tau.Update.ReasonDiskImage", hash: 0xe5a3b680fc07e0fb) }
        static var updateReasonLocalBuild: String { Localization.translate(key: "Tau.Update.ReasonLocalBuild", hash: 0x5d64eb3934212d31) }
        static var updateReasonNetwork: String { Localization.translate(key: "Tau.Update.ReasonNetwork", hash: 0xbefb9eccb4fd4f87) }
        static var updateReasonNotWritable: String { Localization.translate(key: "Tau.Update.ReasonNotWritable", hash: 0x5f4ac595b073e7ed) }
        static func updateReasonOther(_ p1: String) -> String { Localization.translate(key: "Tau.Update.ReasonOther", hash: 0xc4b7d7d49599bbcf, [p1]) }
        static var updateReasonSharedFolder: String { Localization.translate(key: "Tau.Update.ReasonSharedFolder", hash: 0x90aaf9bdb5b62c01) }
        static var updateReasonSystem: String { Localization.translate(key: "Tau.Update.ReasonSystem", hash: 0x0652f283ab43e862) }
        static var updateReasonTranslocated: String { Localization.translate(key: "Tau.Update.ReasonTranslocated", hash: 0xdaded2b5deeb7f00) }
        static var updateReasonUnsigned: String { Localization.translate(key: "Tau.Update.ReasonUnsigned", hash: 0x0ce6ba46d0c77732) }
        static var updateReasonVerification: String { Localization.translate(key: "Tau.Update.ReasonVerification", hash: 0x0a3eed786d8d7f48) }
        static func updateUpToDateText(_ p1: String) -> String { Localization.translate(key: "Tau.Update.UpToDateText", hash: 0xb71b7f38968ab7ce, [p1]) }
        static var updateUpToDateTitle: String { Localization.translate(key: "Tau.Update.UpToDateTitle", hash: 0x7b067ec7aabbdf6f) }
    }
}
