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
        .frame(minWidth: 200, maxWidth: 280, alignment: .leading)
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
