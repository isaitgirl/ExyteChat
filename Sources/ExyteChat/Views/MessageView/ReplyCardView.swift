//
//  ReplyCardView.swift
//
//  isaCloud: the card of a reply. The first quote of a reply (a linked one, see MessageTextView) is drawn as a card above the reply
//  text, inside the balloon: a bar, the author, up to three lines of the quoted text and, when the app gives one, a small thumbnail.
//  A tap on the whole card calls the action of the quote (the app jumps to the original message). A quote with no link to a
//  message keeps the old way of drawing (see MessageTextView).
//

import SwiftUI
import UIKit

struct ReplyCardView: View {

    @Environment(\.chatTheme) private var theme
    @Environment(\.chatLocalization) private var localization

    let author: String?
    let text: AttributedString
    let preview: UIImage?
    let userType: UserType
    let font: UIFont
    let onTap: (() -> Void)?

    private var isOwn: Bool {
        userType == .current
    }

    // the background is a dark tint on my balloon and a light tint on the balloon of the others
    private var backgroundColor: Color {
        isOwn ? Color.black.opacity(0.18) : theme.colors.messageText(userType).opacity(0.08)
    }

    // the bar and the author take my balloon's color on the balloon of the others (as the Android app does)
    private var accentColor: Color {
        isOwn ? theme.colors.messageMyText : theme.colors.messageMyBG
    }

    private var quoteTextColor: Color {
        isOwn ? theme.colors.messageMyText : theme.colors.messageText(userType).opacity(0.7)
    }

    // one step smaller than the text of the balloon
    private var quoteUIFont: UIFont {
        UIFont(descriptor: font.fontDescriptor, size: font.pointSize - 2)
    }

    private var accessibilityLabel: String {
        let quotedText = String(text.characters)
        if let author, !author.isEmpty {
            return String(format: localization.replyCardLabelFormat, author, quotedText)
        }
        return String(format: localization.replyCardLabelNoAuthorFormat, quotedText)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(accentColor)
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 2) {
                if let author, !author.isEmpty {
                    Text(author)
                        .font(Font(quoteUIFont as CTFont))
                        .bold()
                        .foregroundStyle(accentColor)
                        .lineLimit(1)
                }
                Text(text)
                    .font(Font(quoteUIFont as CTFont))
                    .foregroundStyle(quoteTextColor)
                    .lineLimit(3)
            }

            if let preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 42, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(8)
        // fills the width it is given; ReplyStackLayout gives it 200 to 280 points for the quote and the whole balloon width otherwise
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(backgroundColor))
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .applyIf(onTap != nil) {
            $0.onTapGesture {
                onTap?()
            }
        }
        // isaCloud: the card is one element for VoiceOver, with the author and the quoted text in its label
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(onTap != nil ? .isButton : [])
    }
}

/// isaCloud: stacks the reply card (the first subview) and the views under it, from top to bottom, with 8 points between them. The card
/// is as wide as its quote needs, from 200 to 280 points, and the whole stack is as wide as the widest of them (never more than the
/// width offered), so the card fills the balloon. The other views are measured with the width offered.
struct ReplyStackLayout: Layout {
    static let spacing: CGFloat = 8
    static let minCardWidth: CGFloat = 200
    static let maxCardWidth: CGFloat = 280

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let card = subviews.first else {
            return .zero
        }
        let limit = proposal.width ?? .greatestFiniteMagnitude
        let cardIdeal = card.sizeThatFits(.unspecified).width
        var width = min(max(cardIdeal, Self.minCardWidth), Self.maxCardWidth, limit)
        for view in subviews.dropFirst() {
            width = max(width, view.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).width)
        }
        width = min(width, limit)

        var height: CGFloat = 0
        for view in subviews {
            height += view.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        height += Self.spacing * CGFloat(max(subviews.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for view in subviews {
            let height = view.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
            view.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
            y += height + Self.spacing
        }
    }
}
