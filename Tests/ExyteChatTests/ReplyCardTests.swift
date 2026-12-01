//
//  ReplyCardTests.swift
//
//  isaCloud: the author and the text of the first quote, for the reply card (see AttributedString+Quote.swift).
//

import Testing
import Foundation
@testable import ExyteChat

struct ReplyCardTests {

    private func quoted(_ text: String, depth: Int = 1) -> AttributedString {
        var result = AttributedString(text)
        result.quoteDepth = depth
        return result
    }

    @Test func authorIsTakenFromTheFirstLine() {
        var message = quoted("Ana: oi, tudo bem?")
        message.append(AttributedString("\nsim"))
        let parts = message.firstQuoteAuthorAndText
        #expect(parts.author == "Ana")
        #expect(String(parts.text.characters) == "oi, tudo bem?")
    }

    @Test func noAuthorWhenTheColonIsInsideAWord() {
        var message = quoted("https://exemplo.org/x")
        message.append(AttributedString("\nresposta"))
        let parts = message.firstQuoteAuthorAndText
        #expect(parts.author == nil)
        #expect(String(parts.text.characters) == "https://exemplo.org/x")
    }

    @Test func nestedQuotesAreFlattenedInOrder() {
        var message = quoted("Ana: primeira", depth: 1)
        message.append(quoted("Bia: segunda", depth: 2))
        message.append(AttributedString("\nresposta"))
        let parts = message.firstQuoteAuthorAndText
        #expect(parts.author == "Ana")
        #expect(String(parts.text.characters) == "primeira\nBia: segunda")
    }

    @Test func textAfterLeadingQuoteIsTheReply() {
        var message = quoted("Ana: oi")
        message.append(AttributedString("\nresposta com https://exemplo.org"))
        #expect(String(message.textAfterLeadingQuote.characters) == "resposta com https://exemplo.org")
    }
}
