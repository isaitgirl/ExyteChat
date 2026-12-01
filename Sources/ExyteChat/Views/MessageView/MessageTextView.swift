//
//  SwiftUIView.swift
//  
//
//  Created by Alex.M on 07.07.2022.
//

import SwiftUI
import UIKit

@MainActor
struct MessageTextView: View {

    @Environment(\.chatTheme) private var theme

    /// Large enough to show the domain and icon, if needed, for most pages.
    private static let minLinkPreviewWidth: CGFloat = 140

    let attributedText: AttributedString
    let userType: UserType
    let params: MessageCustomizationParameters
    // isaCloud: a thumbnail drawn inside the first quote of the text, above the quoted lines (see Message.quotePreview). Nil by default.
    var quotePreview: UIImage? = nil
    // isaCloud: the author of the first quote, when the quote text has no "Name:" of its own (see Message.quoteAuthor). Nil by default.
    var quoteAuthor: String? = nil
    // isaCloud: the action of a tap on the first quote of the text (see MessageCustomizationParameters.quoteTapClosure). Nil by default: no tap gesture.
    var onQuoteTap: (() -> Void)? = nil
    // isaCloud: true when the first quote is not linked to the message it quotes: a small info icon is drawn at its top. False by default.
    var quoteIsUnlinked: Bool = false
    // isaCloud: the text of the balloon a tap on an unlinked first quote shows over it (see onQuoteTap's unlinkedHint). Nil: the tap calls onQuoteTap.
    var unlinkedQuoteHint: String? = nil
    @State private var showUnlinkedHint = false

    /// the links that get a preview: with a reply card, only the links of the reply count (a link inside the quote gets no preview)
    private func previewLinks(inReply reply: Bool) -> [URL] {
        let source = reply ? attributedText.textAfterLeadingQuote : attributedText
        return Array(source.urls.filter(params.shouldShowPreviewForLink).prefix(params.linkPreviewLimit))
    }

    /// isaCloud: the reply card of this text, when it is a reply: the app gives a tap action (so the quote is linked to the message
    /// it quotes) and the text starts with a quote. Nil for every other text, which keeps the old drawing.
    private var replyCard: (author: String?, text: AttributedString, rest: [TextNode])? {
        guard onQuoteTap != nil, !quoteIsUnlinked, attributedText.containsQuote else {
            return nil
        }
        let nodes = attributedText.textTree
        guard let first = nodes.first, case .quote = first else {
            return nil
        }
        let quote = attributedText.firstQuoteAuthorAndText
        return (quote.author ?? quoteAuthor, quote.text, Array(nodes.dropFirst()))
    }

    private func linkPreviewsView(_ urls: [URL]) -> some View {
        VStack(alignment: userType == .current ? .trailing : .leading) {
            // We use .enumerated(), and \.offset as the id, so that a message with duplicate links will show a preview for each.
            ForEach(Array(urls.enumerated()), id: \.offset) { _, url in
                LinkPreviewView(url: url)
            }
        }
        .frame(minWidth: Self.minLinkPreviewWidth)
    }

    var body: some View {
        if !attributedText.characters.isEmpty {
            let reply = replyCard
            let urls = previewLinks(inReply: reply != nil)
            Group {
                if let reply {
                    // isaCloud: a reply: its first quote is a card, the text of the reply comes under it, then the link previews
                    ReplyStackLayout {
                        ReplyCardView(
                            author: reply.author,
                            text: reply.text,
                            preview: quotePreview,
                            userType: userType,
                            font: params.font,
                            onTap: onQuoteTap
                        )
                        if !reply.rest.isEmpty {
                            nodesView(reply.rest)
                        }
                        if !urls.isEmpty {
                            linkPreviewsView(urls)
                        }
                    }
                } else {
                    VStack(alignment: .leading) {
                        if attributedText.containsQuote {
                            // isaCloud: a text with quotes is drawn as a tree of text and quotes, nested quotes inside their quote
                            // (see AttributedString+Quote.swift)
                            nodesView(attributedText.textTree, preview: quotePreview, onFirstQuoteTap: onQuoteTap, firstQuoteIsUnlinked: quoteIsUnlinked)
                        } else {
                            Text(attributedText)
                                .foregroundStyle(theme.colors.messageText(userType))
                        }

                        if !urls.isEmpty {
                            linkPreviewsView(urls)
                        }
                    }
                }
            }
            .font(Font(params.font as CTFont))
        }
    }
}

extension MessageTextView {

    /// isaCloud: the text and quotes of a message, one under the other.
    private func nodesView(_ nodes: [TextNode], preview: UIImage? = nil, onFirstQuoteTap: (() -> Void)? = nil, firstQuoteIsUnlinked: Bool = false) -> AnyView {
        // isaCloud: the preview goes to the first quote only (the one a reply made from a photo starts with)
        let firstQuoteIndex = nodes.firstIndex { node in
            if case .quote = node { return true }
            return false
        }
        return AnyView(
            VStack(alignment: .leading) {
                ForEach(Array(nodes.enumerated()), id: \.offset) { index, node in
                    switch node {
                    case .text(let text):
                        Text(text)
                            .foregroundStyle(theme.colors.messageText(userType))
                    case .quote(let children):
                        // isaCloud: the tap goes to the first quote of the text only (top level: nested quotes get none)
                        quoteView(children, preview: index == firstQuoteIndex ? preview : nil, onTap: index == firstQuoteIndex ? onFirstQuoteTap : nil,
                                  isUnlinked: index == firstQuoteIndex && firstQuoteIsUnlinked)
                    }
                }
            }
        )
    }

    /// isaCloud: a quote: its content with ONE bar on the left, as tall as the whole quote, however many lines it takes and
    /// however many quotes are nested in it (they have their own bar inside this one). A preview, when given, is drawn below the content, inside the bar.
    // isaCloud: with a tap action, the whole block of the quote (and only it) takes a simple tap; links inside the text keep their own taps
    // isaCloud: an unlinked quote (no link to the message it quotes) has a small info icon at its top right, in the color of the bar
    private func quoteView(_ children: [TextNode], preview: UIImage? = nil, onTap: (() -> Void)? = nil, isUnlinked: Bool = false) -> some View {
        let color = theme.colors.messageText(userType)
        return HStack(alignment: .top, spacing: 8) {
            // the bar takes the height of the content beside it, because of the fixedSize below
            RoundedRectangle(cornerRadius: 1.5)
                .fill(color.opacity(0.6))
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 4) {
                // isaCloud: the author and the label of the quote (its first lines) come above the thumbnail
                nodesView(children)
                if let preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 200, maxHeight: 80, alignment: .leading)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            if isUnlinked {
                Image(systemName: "info.circle")
                    .font(.caption2)
                    .foregroundStyle(color.opacity(0.6))
                    .accessibilityHidden(true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .applyIf(onTap != nil) {
            $0.contentShape(Rectangle())
                .onTapGesture {
                    // isaCloud: an unlinked quote explains itself in a small balloon over it, which goes away by itself after a few seconds
                    if isUnlinked, unlinkedQuoteHint != nil {
                        showUnlinkedHint = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                            showUnlinkedHint = false
                        }
                    } else {
                        onTap?()
                    }
                }
        }
        .applyIf(isUnlinked && unlinkedQuoteHint != nil) {
            $0.popover(isPresented: $showUnlinkedHint) {
                Text(unlinkedQuoteHint ?? "")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 260)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .presentationCompactAdaptation(.popover)
            }
        }
    }
}

struct MessageTextView_Previews: PreviewProvider {
    static var previews: some View {
        MessageTextView(
            attributedText: .init("Look at [this website](https://example.org)"), // no markdown
            userType: .other,
            params: MessageCustomizationParameters(
                shouldShowPreviewForLink: { _ in true }
            ))
        MessageTextView(
            attributedText: "Look at [this website](https://example.org)",
            userType: .other,
            params: MessageCustomizationParameters(
                shouldShowPreviewForLink: { _ in true }
            )
        )
        MessageTextView(
            attributedText: "[@Dan](mention://user/123456789) look at [this website](https://example.org)!",
            userType: .other,
            params: MessageCustomizationParameters(
                shouldShowPreviewForLink: { $0.scheme != "mention" }
            ))
    }
}
