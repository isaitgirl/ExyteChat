//
//  ReactionDetailsSheet.swift
//  isaCloud: new file (reactions grouped by emoji / who reacted with what / react from the sheet)
//  Chat
//

import Combine
import SwiftUI

/// Passes on the changes of a message (the app changes it in place when a reaction arrives), so the sheet shows them.
private final class ObservedMessage: ObservableObject {
    private var subscription: AnyCancellable?

    func observe(_ message: Message?) {
        subscription = message?.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.objectWillChange.send() }
        }
    }
}

/// A sheet that lists who reacted to a message, in the format of WhatsApp: a strip on top with a "+" (to pick any emoji)
/// and one chip per emoji with its count, then one line per person. Tapping a chip reacts with its emoji, and the
/// current user takes back their own reactions. Shown when the reactions of a message are tapped.
struct ReactionDetailsSheet: View {

    @Environment(\.chatTheme) private var theme

    /// nil when the message is not there anymore
    let message: Message?
    let localization: ChatLocalization

    /// the current user, for the avatar of their line once they have reacted
    var currentUser: User? = nil
    /// whether the current user can react to this message; the "+" and the actions of the chips are hidden otherwise
    var canReact: Bool = false
    /// adds or removes the reaction of the current user with this emoji
    var onReact: (String) -> Void = { _ in }

    /// the system emoji keyboard is up, to pick an emoji to react with
    @State private var pickingEmoji = false

    @StateObject private var observedMessage = ObservedMessage()

    private let avatarSize: CGFloat = 40
    private let nameWidth: CGFloat = 92
    /// the height of the "+" and of the emoji chips, so they line up
    private let chipHeight: CGFloat = 34

    private var reactions: [Reaction] {
        message?.reactions ?? []
    }

    /// one chip per emoji, in the order of the sheet
    private var groups: [ReactionGroup] {
        ReactionGroup.sheetOrder(of: reactions)
    }

    private var totalCount: Int {
        groups.reduce(0) { $0 + $1.count }
    }

    /// everybody who reacted, the current user first
    private var people: [PersonReactions] {
        PersonReactions.people(of: reactions)
    }

    /// the reactions of the current user, nil while they have not reacted
    private var myPerson: PersonReactions? {
        people.first { $0.user.isCurrentUser }
    }

    /// the others, in alphabetical order
    private var otherPeople: [PersonReactions] {
        people.filter { !$0.user.isCurrentUser }
    }

    private var title: String {
        totalCount == 1
            ? localization.reactionsTitleOneText
            : String(format: localization.reactionsTitleFormat, totalCount)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.headline)
                .padding(.top, 24)
                .padding(.bottom, 12)

            if canReact || !groups.isEmpty {
                reactionStrip
                    .padding(.bottom, 8)
            }

            List {
                // the line of the current user is the first one, and it only exists once they have reacted
                if let myPerson {
                    myRow(myPerson)
                }
                ForEach(otherPeople) { person in
                    row(for: person)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(theme.colors.mainBG)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear { observedMessage.observe(message) }
        .onChange(of: message?.id) { _, _ in observedMessage.observe(message) }
    }

    // MARK: - strip

    /// The strip on top: the "+" first (only where the user can react), then one chip per emoji. It scrolls sideways.
    private var reactionStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if canReact {
                    addButton
                }
                ForEach(groups) { group in
                    reactionChip(group)
                }
            }
            .padding(.horizontal, 16)
            // the "+" is the only thing that opens the emoji keyboard, so the field that brings it up stays here
            .background(EmojiKeyboardField(isActive: $pickingEmoji) { emoji in
                onReact(emoji)
            })
        }
        .scrollIndicators(.hidden)
    }

    /// A filled circle with a white "+": opens the emoji keyboard to pick any emoji.
    private var addButton: some View {
        Button {
            pickingEmoji = true
        } label: {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: chipHeight, height: chipHeight)
                .background(Circle().fill(theme.colors.reactionAddButtonBG))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(localization.addReactionText))
    }

    /// The chip of an emoji with its count. Reacting with it adds the reaction of the current user, or takes it back
    /// when it is theirs already. The chip of a reaction of the current user is highlighted.
    @ViewBuilder
    private func reactionChip(_ group: ReactionGroup) -> some View {
        if canReact {
            Button {
                onReact(group.emoji)
            } label: {
                chipLabel(group)
            }
            .buttonStyle(.plain)
        } else {
            chipLabel(group)
        }
    }

    private func chipLabel(_ group: ReactionGroup) -> some View {
        let mine = group.containsCurrentUser
        return Text("\(group.emoji) \(group.count)")
            .font(.body)
            .foregroundStyle(theme.colors.mainText)
            .padding(.horizontal, 12)
            .frame(height: chipHeight)
            .background(Capsule().fill(mine ? theme.colors.reactionAddButtonBG.opacity(0.2) : theme.colors.mainText.opacity(0.08)))
            .overlay(Capsule().stroke(theme.colors.reactionAddButtonBG, lineWidth: mine ? 1 : 0))
    }

    // MARK: - list

    private func name(of user: User) -> String {
        user.isCurrentUser ? localization.reactionsYouText : user.name
    }

    private func row(for person: PersonReactions) -> some View {
        HStack(alignment: .top, spacing: 10) {
            avatar(for: person.user)
            Text(name(of: person.user))
                .foregroundStyle(theme.colors.mainText)
                .lineLimit(1)
                .frame(width: nameWidth, alignment: .leading)
                .frame(minHeight: avatarSize)
            emojiFlow(person.emojis)
        }
        .listRowBackground(Color.clear)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(name(of: person.user)): \(person.emojis.joined(separator: ", "))"))
    }

    /// The line of the current user: their avatar and their emojis, like the other lines. Their reactions are taken
    /// back by the chips of the strip on top, not here.
    private func myRow(_ mine: PersonReactions) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if let currentUser {
                avatar(for: currentUser)
            } else {
                letterAvatar(localization.reactionsYouText)
            }
            Text(localization.reactionsYouText)
                .foregroundStyle(theme.colors.mainText)
                .lineLimit(1)
                .frame(width: nameWidth, alignment: .leading)
                .frame(minHeight: avatarSize)
            emojiFlow(mine.emojis)
        }
        .listRowBackground(Color.clear)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(localization.reactionsYouText): \(mine.emojis.joined(separator: ", "))"))
    }

    /// The emojis of a person: on the right when they fit, breaking the line when they do not.
    private func emojiFlow(_ emojis: [String]) -> some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(emojis.enumerated()), id: \.offset) { _, emoji in
                Text(emoji)
                    .font(.title2)
                    .padding(4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder
    private func avatar(for user: User) -> some View {
        if user.avatarURL != nil || user.avatarImage != nil {
            AvatarImageView(user: user, avatarSize: avatarSize, avatarCacheKey: user.avatarCacheKey)
        } else {
            letterAvatar(user.name)
        }
    }

    /// the first letter on a circle, for who has no picture (AvatarNameView has no background of its own)
    private func letterAvatar(_ name: String) -> some View {
        AvatarNameView(name: name, avatarSize: avatarSize)
            .foregroundStyle(theme.colors.mainText)
            .background(Circle().fill(theme.colors.mainText.opacity(0.15)))
    }
}

#if swift(>=6.0)
    #Preview("Strip with the emojis and the people, the current user reacted") {
        let john = User(id: "john", name: "John", avatarURL: nil, isCurrentUser: true)
        let stan = User(id: "stan", name: "Stan", avatarURL: nil, isCurrentUser: false)
        let sally = User(id: "sally", name: "Sally", avatarURL: nil, isCurrentUser: false)

        ReactionDetailsSheet(
            message: .init(
                id: UUID().uuidString,
                user: stan,
                status: .read,
                text: "An example message",
                reactions: [
                    Reaction(user: john, createdAt: .now.addingTimeInterval(-60), type: .emoji("🔥"), status: .sent),
                    Reaction(user: john, createdAt: .now.addingTimeInterval(-60), type: .emoji("❤️"), status: .sent),
                    Reaction(user: stan, createdAt: .now.addingTimeInterval(-40), type: .emoji("🥳"), status: .sent),
                    Reaction(user: sally, createdAt: .now.addingTimeInterval(-30), type: .emoji("🥳"), status: .sent),
                    Reaction(user: sally, createdAt: .now.addingTimeInterval(-30), type: .emoji("🧠"), status: .sent),
                    Reaction(user: sally, createdAt: .now.addingTimeInterval(-30), type: .emoji("👏"), status: .sent),
                    Reaction(user: sally, createdAt: .now.addingTimeInterval(-30), type: .emoji("🎉"), status: .sent),
                    Reaction(user: sally, createdAt: .now.addingTimeInterval(-30), type: .emoji("😮"), status: .sent),
                    Reaction(user: sally, createdAt: .now.addingTimeInterval(-30), type: .emoji("😢"), status: .sent),
                ]
            ),
            localization: .defaultLocalization,
            currentUser: john,
            canReact: true
        )
    }

    #Preview("The current user has not reacted") {
        let john = User(id: "john", name: "John", avatarURL: nil, isCurrentUser: true)
        let sally = User(id: "sally", name: "Sally", avatarURL: nil, isCurrentUser: false)

        ReactionDetailsSheet(
            message: .init(
                id: UUID().uuidString,
                user: sally,
                status: .read,
                text: "An example message",
                reactions: [
                    Reaction(user: sally, createdAt: .now.addingTimeInterval(-30), type: .emoji("❤️"), status: .sent),
                ]
            ),
            localization: .defaultLocalization,
            currentUser: john,
            canReact: true
        )
    }
#endif

/// Places its subviews left to right and breaks the line when they do not fit, as many lines as needed. Every line
/// is aligned to the right, as the emojis were when they fitted in one line.
private struct FlowLayout: Layout {
    var spacing: CGFloat

    private func lines(_ subviews: Subviews, width: CGFloat) -> [[Subviews.Element]] {
        var lines: [[Subviews.Element]] = [[]]
        var used: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if used > 0, used + spacing + size.width > width {
                lines.append([])
                used = 0
            }
            lines[lines.count - 1].append(subview)
            used += (used > 0 ? spacing : 0) + size.width
        }
        return lines
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = lines(subviews, width: width)
        var height: CGFloat = 0
        var widest: CGFloat = 0
        for row in rows {
            let sizes = row.map { $0.sizeThatFits(.unspecified) }
            height += (sizes.map(\.height).max() ?? 0)
            widest = max(widest, sizes.map(\.width).reduce(0, +) + spacing * CGFloat(max(row.count - 1, 0)))
        }
        height += spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in lines(subviews, width: bounds.width) {
            let sizes = row.map { $0.sizeThatFits(.unspecified) }
            let rowWidth = sizes.map(\.width).reduce(0, +) + spacing * CGFloat(max(row.count - 1, 0))
            var x = bounds.maxX - rowWidth
            let rowHeight = sizes.map(\.height).max() ?? 0
            for (subview, size) in zip(row, sizes) {
                subview.place(at: CGPoint(x: x, y: y + (rowHeight - size.height) / 2), anchor: .topLeading, proposal: .unspecified)
                x += size.width + spacing
            }
            y += rowHeight + spacing
        }
    }
}
