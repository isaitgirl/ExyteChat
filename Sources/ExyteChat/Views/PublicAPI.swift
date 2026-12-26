//
//  PublicAPI.swift
//  Chat
//
//  Created by Alisa Mylnikova on 12.02.2026.
//

import SwiftUI
import ExyteMediaPicker

public extension ChatView {

    // MARK: - Simple view builders
    // please use init to pass message builders, etc.

    func mainHeaderBuilder<V: View>(_ builder: @escaping ()->V) -> ChatView {
        var view = self
        view.mainHeaderBuilder = {
            AnyView(builder())
        }
        return view
    }

    func dateHeaderBuilder<V: View>(_ builder: @escaping (Date)->V) -> ChatView {
        var view = self
        view.dateHeaderBuilder = { date in
            AnyView(builder(date))
        }
        return view
    }

    @available(*, deprecated, message: "use dateHeaderBuilder instead")
    func headerBuilder<V: View>(_ builder: @escaping (Date)->V) -> ChatView {
        var view = self
        view.dateHeaderBuilder = { date in
            AnyView(builder(date))
        }
        return view
    }

    func betweenListAndInputViewBuilder<V: View>(_ builder: @escaping ()->V) -> ChatView {
        var view = self
        view.betweenListAndInputViewBuilder = {
            AnyView(builder())
        }
        return view
    }

    // MARK: - Customizations

    func isListAboveInputView(_ isAbove: Bool) -> ChatView {
        var view = self
        view.chatCustomizationParameters.isListAboveInputView = isAbove
        return view
    }

    func showScrollToBottomButton(_ show: Bool) -> ChatView {
        var view = self
        view.chatCustomizationParameters.showScrollToBottomButton = show
        return view
    }

    func showNetworkConnectionProblem(_ show: Bool) -> ChatView {
        var view = self
        view.chatCustomizationParameters.showNetworkConnectionProblem = show
        return view
    }

    func showDateHeaders(_ showDateHeaders: Bool) -> ChatView {
        var view = self
        view.chatCustomizationParameters.showDateHeaders = showDateHeaders
        return view
    }

    func isScrollEnabled(_ isScrollEnabled: Bool) -> ChatView {
        var view = self
        view.chatCustomizationParameters.isScrollEnabled = isScrollEnabled
        return view
    }

    func autoFocusTextInputOnChatOpen(_ autoFocus: Bool) -> ChatView {
        var view = self
        view.chatCustomizationParameters.autoFocusTextInputOnChatOpen = autoFocus
        return view
    }

    func showMessageMenuOnLongPress(_ show: Bool) -> ChatView {
        var view = self
        view.chatCustomizationParameters.showMessageMenuOnLongPress = show
        return view
    }

    /// Shows a "New messages" divider between the last read and first unread message.
    /// Relies on `Message.Status.readBy` to find the boundary. Default is false.
    func showLastReadIndicator(_ show: Bool) -> ChatView {
        var view = self
        view.chatCustomizationParameters.showLastReadIndicator = show
        return view
    }

    /// Controls whether the share button is shown in the fullscreen attachment viewer
    /// - Default is true
    func showShareAttachmentButton(_ show: Bool) -> ChatView {
        var view = self
        view.chatCustomizationParameters.showShareAttachmentButton = show
        return view
    }

    /// isaCloud: the fullscreen attachment viewer shows only the tapped attachment, without counter and thumbnails;
    /// close and share stay on top of the media, and tapping the media does nothing
    /// - Default is false
    func fullscreenSingleAttachment(_ enabled: Bool) -> ChatView {
        var view = self
        view.chatCustomizationParameters.fullscreenSingleAttachment = enabled
        return view
    }

    /// Sets the keyboard dismiss mode for the chat list
    /// - Parameter mode: The keyboard dismiss mode (.interactive, .onDrag, or .none)
    /// - Default is .none
    func keyboardDismissMode(_ mode: UIScrollView.KeyboardDismissMode) -> ChatView {
        var view = self
        view.chatCustomizationParameters.keyboardDismissMode = mode
        return view
    }

    /// Sets the general duration of various message menu animations
    ///
    /// This value is more akin to 'how snappy' the message menu feels
    /// - Note: Good values are between 0.15 - 0.5 (defaults to 0.3)
    /// - Important: This value is clamped between 0.1 and 1.0
    func messageMenuAnimationDuration(_ duration: Double) -> ChatView {
        var view = self
        view.chatCustomizationParameters.messageMenuAnimationDuration = max(0.1, min(1.0, duration))
        return view
    }

    func contentInsets(top: CGFloat = 0, bottom: CGFloat = 0, left: CGFloat = 0, right: CGFloat = 0) -> ChatView {
        var view = self
        if type == .conversation {
            // NOTE: top and bottom are vice versa - because chat is an upside down UITableView
            view.chatCustomizationParameters.contentInsets = UIEdgeInsets(top: bottom, left: left, bottom: top, right: right)
        } else {
            view.chatCustomizationParameters.contentInsets = UIEdgeInsets(top: top, left: left, bottom: bottom, right: right)
        }
        return view
    }

    /// receive scrolling offset updates
    func onContentOffsetChange(_ closure: @escaping (CGFloat) -> Void) -> ChatView {
        var view = self
        view.chatCustomizationParameters.onContentOffsetChange = closure
        return view
    }

    /// scroll to message by id
    func scrollTo(_ scrollToParams: ScrollToParams?) -> ChatView {
        var view = self
        view.chatCustomizationParameters.scrollToParams = scrollToParams
        return view
    }

    // isaCloud: hides the list (with its scroll to bottom button) while the app settles a jump to a message; the input bar and the
    // header stay as they are. The list is only faded out and does not take taps, so it keeps its place and its scroll position.
    func listHidden(_ hidden: Bool) -> ChatView {
        var view = self
        view.chatCustomizationParameters.isListHidden = hidden
        return view
    }

    /// UITableView's will display cell delegate calls this closure
    func onWillDisplayCell(_ closure: @escaping (Message) -> Void) -> ChatView {
        var view = self
        view.chatCustomizationParameters.onWillDisplayCell = closure
        return view
    }

    /// awaitable updates helper similar in usage to `tableView.performBatchUpdates`
    func updateTransaction(_ binding: Binding<TableUpdateTransaction?>) -> ChatView {
        var view = self
        view.chatCustomizationParameters.onTransactionReady = { binding.wrappedValue = $0 }
        return view
    }

    /// when user scrolls up to `pageSize`-th meassage, call the handler function, so user can load more messages
    /// NOTE: doesn't work well with `isScrollEnabled` false
    func enableLoadMore(offset: Int = 0, _ handler: @escaping ()->()) -> ChatView {
        var view = self
        view.chatCustomizationParameters.olderMessagesPaginationHandler = PaginationHandler(offset: offset, handleClosure: handler)
        return view
    }

    /// called when the oldest message appears (if offset is non zero, paginationHandler's offset-th message)
    /// for conversation type chat it's the top-most one
    func enableLoadMoreOlderMessages<V: View>(
        triggerType: PaginationHandler.TriggerType = .pixels(0),
        hasMoreToLoad: Bool = true,
        handleClosure: @escaping () async -> (),
        loadingIndicatorBuilder: @escaping ()->V = { DefaultActivityIndicator() }
    ) -> ChatView {
        var view = self
        view.chatCustomizationParameters.olderMessagesPaginationHandler = PaginationHandler(triggerType: triggerType, hasMoreToLoad: hasMoreToLoad, handleClosure: handleClosure, loadingIndicatorBuilder: loadingIndicatorBuilder)
        return view
    }

    /// called when the newest message appears (if offset is non zero, paginationHandler's offset-th message from the end)
    /// for conversation type chat it's the bottom-most one
    func enableLoadMoreNewerMessages<V: View>(
        triggerType: PaginationHandler.TriggerType = .pixels(0),
        hasMoreToLoad: Bool = true,
        handleClosure: @escaping () async -> (),
        loadingIndicatorBuilder: @escaping ()->V = { DefaultActivityIndicator() }
    ) -> ChatView {
        var view = self
        view.chatCustomizationParameters.newerMessagesPaginationHandler = PaginationHandler(triggerType: triggerType, hasMoreToLoad: hasMoreToLoad, handleClosure: handleClosure, loadingIndicatorBuilder: loadingIndicatorBuilder)
        return view
    }

    /// Called as this device's own active live location share progresses: `.updated` on every fresh
    /// coordinate fix, `.ended` when it stops (duration elapsed, the user tapped Stop Sharing, or a newer
    /// live share superseded it - only one can broadcast at a time). ExyteChat tracks the device's location
    /// internally; this is only how you find out about it, so you can mirror the change into your own
    /// message store/backend and propagate it to other participants.
    func onLiveLocationBroadcast(_ closure: @escaping (LiveLocationBroadcastEvent) -> Void) -> ChatView {
        var view = self
        view.chatCustomizationParameters.onLiveLocationBroadcast = closure
        return view
    }

    func localization(_ localization: ChatLocalization) -> ChatView {
        var view = self
        view.chatCustomizationParameters.localization = localization
        return view
    }

    /// Adds a "Delete" button to the default message menu with a confirmation alert. Red-styled, appears at the bottom of the menu.
    /// Use `activeFor` to restrict which messages show it (e.g. only the current user's own messages).
    /// If you define your own `MessageMenuAction` enum with a `.delete` case marked `isDestructive()`, use that instead.
    func deleteMenuActionClosure(activeFor: ((Message) -> Bool)? = nil, _ closure: @escaping (Message) -> Void) -> ChatView {
        var view = self
        view.deleteMenuActionClosure = closure
        view.deleteMenuActionActiveFor = activeFor
        return view
    }

    /// Sets a delegate for handling and configuring message reactions
    func messageReactionDelegate(_ reactionDelegate: ReactionDelegate) -> ChatView {
        var view = self
        view.chatCustomizationParameters.reactionDelegate = reactionDelegate
        return view
    }

    /// Constructs, and applies, a ReactionDelegate for you based on the provided closures
    func onMessageReaction(
        didReactTo: @escaping (Message, DraftReaction) -> Void,
        canReactTo: ((Message) -> Bool)? = nil,
        availableReactionsFor: ((Message) -> [ReactionType]?)? = nil,
        allowEmojiSearchFor: ((Message) -> Bool)? = nil,
        shouldShowOverviewFor: ((Message) -> Bool)? = nil
    ) -> ChatView {
        var view = self
        view.chatCustomizationParameters.reactionDelegate = DefaultReactionConfiguration(
            didReact: didReactTo,
            canReact: canReactTo,
            reactions: availableReactionsFor,
            allowEmojiSearch: allowEmojiSearchFor,
            shouldShowOverview: shouldShowOverviewFor
        )
        return view
    }

    func swipeActions(edge: HorizontalEdge = .trailing, performsFirstActionWithFullSwipe: Bool = true, items: [SwipeAction]) -> ChatView {
        var view = self
        switch edge {
        case .leading:
            view.chatCustomizationParameters.listSwipeActions = .init(
                leading: .init(performsFirstActionWithFullSwipe: performsFirstActionWithFullSwipe, actions: items),
                trailing: view.chatCustomizationParameters.listSwipeActions.trailing
            )
        case .trailing:
            view.chatCustomizationParameters.listSwipeActions = .init(
                leading: view.chatCustomizationParameters.listSwipeActions.leading,
                trailing: .init(performsFirstActionWithFullSwipe: performsFirstActionWithFullSwipe, actions: items)
            )
        }
        return view
    }

    /// isaCloud: pulling a message bubble to the right replies to it. The bubble follows the finger, gives a tap when it
    /// goes past the point where letting go replies, and bounces back when released; then the text field gets the focus.
    /// - Parameters:
    ///   - activeFor: the messages that can be replied to this way
    ///   - onReply: called when the bubble is let go past that point
    func onSwipeToReply(activeFor: @escaping (Message) -> Bool = { _ in true }, onReply: @escaping (Message) -> Void) -> ChatView {
        var view = self
        view.chatCustomizationParameters.swipeToReply = onReply
        view.chatCustomizationParameters.swipeToReplyActiveFor = activeFor
        return view
    }

    /// isaCloud: a tap on the first quote of a message (the block of the message it replies to) calls `action` with that message.
    /// The tap is a simple tap on that block only: the long press of the menu, the swipe to reply and the links keep working.
    /// - Default is nil: nothing happens on a tap, as before
    /// - isLinked: isaCloud: whether the quote of a message points to the message it quotes. When it says false, a small info icon is drawn
    ///   at the top of the quote. Nil: every quote counts as linked, no icon.
    /// - unlinkedHint: isaCloud: the text of a small balloon over an unlinked quote, shown by a tap on it instead of calling `action`.
    ///   Nil: the tap on an unlinked quote calls `action` too.
    func onQuoteTap(isLinked: ((Message) -> Bool)? = nil, unlinkedHint: String? = nil, _ action: @escaping (Message) -> Void) -> ChatView {
        var view = self
        view.messageCustomizationParameters.quoteTapClosure = action
        view.messageCustomizationParameters.quoteIsLinkedClosure = isLinked
        view.messageCustomizationParameters.quoteUnlinkedHint = unlinkedHint
        return view
    }

    /// isaCloud: a tap on the action button of the transcription of an audio message (see Message.audioTranscription) calls `action` with that message.
    /// - Default is nil: no action, and the button does not show
    func onAudioTranscriptionAction(_ action: @escaping (Message) -> Void) -> ChatView {
        var view = self
        view.messageCustomizationParameters.audioTranscriptionActionClosure = action
        return view
    }

    // MARK: - Built-in message view

    func showMessageTimeView(_ show: Bool) -> ChatView {
        var view = self
        view.messageCustomizationParameters.showTimeView = show
        return view
    }

    /// isaCloud: shows the reactions of a message in the footer of its bubble, as capsules (emoji and count together),
    /// instead of round bubbles over the corner of the bubble
    /// - Default is false
    func reactionsBelowBubble(_ enabled: Bool) -> ChatView {
        var view = self
        view.messageCustomizationParameters.reactionsBelowBubble = enabled
        return view
    }

    /// isaCloud: puts the time (and the lock) of a text message always on its own line under the text, as under the media,
    /// instead of beside the last line when it fits
    /// - Default is false
    func timeAlwaysBelowText(_ enabled: Bool) -> ChatView {
        var view = self
        view.messageCustomizationParameters.timeAlwaysBelowText = enabled
        return view
    }

    func showUsername(_ show: Bool) -> ChatView {
        var view = self
        view.messageCustomizationParameters.showUsername = show
        return view
    }

    func messageLinkPreviewLimit(_ limit: Int) -> ChatView {
        var view = self
        view.messageCustomizationParameters.linkPreviewLimit = limit
        return view
    }

    func linkPreviewsEnabled(_ enabled: Bool) -> ChatView {
        messageLinkPreviewLimit(enabled ? self.messageCustomizationParameters.linkPreviewLimit : 0)
    }

    func shouldShowPreviewForLink(_ shouldShowPreviewForLink: @escaping (URL) -> Bool) -> ChatView {
        var view = self
        view.messageCustomizationParameters.shouldShowPreviewForLink = shouldShowPreviewForLink
        return view
    }

    func setMessageFont(_ font: UIFont) -> ChatView {
        var view = self
        view.messageCustomizationParameters.font = font
        return view
    }

    // isaCloud: the font of the time under the messages (the library's default is 10 pt scaled by the system size)
    func setMessageTimeFont(_ font: UIFont) -> ChatView {
        var view = self
        view.messageCustomizationParameters.timeFont = font
        return view
    }

    func checkFileSizeClosure(_ closure: @escaping (File) -> Void) -> ChatView {
        var view = self
        view.messageCustomizationParameters.checkFileSizeClosure = closure
        return view
    }

    func downloadFileClosure(_ closure: @escaping (File) -> Void) -> ChatView {
        var view = self
        view.messageCustomizationParameters.downloadFileClosure = closure
        return view
    }

    func filePreviewHardlinksDirectory(_ directoryPath: String) -> ChatView {
        var view = self
        view.messageCustomizationParameters.filePreviewHardlinksDirectory = directoryPath
        return view
    }

    func showAvatar(_ show: Bool) -> ChatView {
        var view = self
        view.messageCustomizationParameters.showAvatar = show
        return view
    }

    func avatarSize(avatarSize: CGFloat) -> ChatView {
        var view = self
        view.messageCustomizationParameters.avatarSize = avatarSize
        return view
    }

    func tapAvatarClosure(_ closure: @escaping TapAvatarClosure) -> ChatView {
        var view = self
        view.messageCustomizationParameters.tapAvatarClosure = closure
        return view
    }

    func avatarBuilder<V: View>(_ builder: @escaping (User)->V) -> ChatView {
        var view = self
        view.messageCustomizationParameters.avatarBuilder = { user in
            AnyView(builder(user))
        }
        return view
    }

    // MARK: - Built-in input view

    /// binding to current text in the default input text field
    func inputViewText(_ binding: Binding<String>) -> ChatView {
        var view = self
        view.inputViewCustomizationParameters.externalInputText = binding.wrappedValue
        view.inputViewCustomizationParameters.onInputTextChange = { binding.wrappedValue = $0 }
        return view
    }

    func setAvailableInputs(_ types: [AvailableInputType]) -> ChatView {
        var view = self
        var types = types
#if targetEnvironment(macCatalyst)
        types.removeAll { $0 == .media }
#endif
        view.inputViewCustomizationParameters.availableInputs = types
        return view
    }

    func setRecorderSettings(_ settings: RecorderSettings) -> ChatView {
        var view = self
        view.inputViewCustomizationParameters.recorderSettings = settings
        return view
    }

    func audioRecordingMode(_ mode: AudioRecordingMode) -> ChatView {
        var view = self
        view.inputViewCustomizationParameters.audioRecordingMode = mode
        return view
    }

    // MARK: - Media picker

    func setMediaPickerLiveCameraStyle(_ style: MediaPickerLiveCameraStyle) -> ChatView {
        var view = self
        view.inputViewCustomizationParameters.mediaPickerParameters.liveCameraStyle = style
        return view
    }

    func assetsPickerLimit(assetsPickerLimit: Int) -> ChatView {
        var view = self
        view.inputViewCustomizationParameters.mediaPickerParameters.selectionParameters.selectionLimit = assetsPickerLimit
        return view
    }

    func setMediaPickerSelectionParameters(_ params: MediaPickerSelectionParameters) -> ChatView {
        var view = self
        view.inputViewCustomizationParameters.mediaPickerParameters.selectionParameters = params
        return view
    }

    func orientationHandler(orientationHandler: @escaping MediaPickerOrientationHandler) -> ChatView {
        var view = self
        view.inputViewCustomizationParameters.mediaPickerParameters.orientationHandler = orientationHandler
        return view
    }

    func setMediaPickerParameters(_ params: MediaPickerParameters) -> ChatView {
        var view = self
        view.inputViewCustomizationParameters.mediaPickerParameters = params
        return view
    }

    /// Choose which photo/video picker backend is presented when the user taps to attach media.
    /// - `.custom` (default): ExyteChat's fully customizable built-in media picker.
    /// - `.system`: Apple's native PhotosPicker.
    ///
    /// Camera capture always uses the ExyteMediaPicker regardless of this setting.
    func photoPickerBackend(_ backend: PhotoPickerBackend) -> ChatView {
        var view = self
        view.inputViewCustomizationParameters.photoPickerBackend = backend
        return view
    }
}
