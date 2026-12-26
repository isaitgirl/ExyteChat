//
//  AudioTranscriptionTests.swift
//
//  isaCloud: the transcription of an audio message (see Message.audioTranscription). It is not part of == and hash, like quotePreview.
//

import Testing
import Foundation
@testable import ExyteChat

struct AudioTranscriptionTests {

    private let ana = User(id: "ana", name: "Ana", isCurrentUser: true)

    @Test func transcriptionIsNilByDefault() {
        let message = Message(id: "1", user: ana, createdAt: Date(), attributedText: AttributedString("oi"))
        #expect(message.audioTranscription == nil)
    }

    @Test func initKeepsEveryField() {
        let transcription = AudioTranscription(label: "Transcrição no aparelho", text: "bom dia", isTranscript: true, actionTitle: "Transcrever")
        #expect(transcription.label == "Transcrição no aparelho")
        #expect(transcription.text == "bom dia")
        #expect(transcription.isTranscript)
        #expect(transcription.actionTitle == "Transcrever")
    }

    @Test func initDefaultsAreEmpty() {
        let transcription = AudioTranscription()
        #expect(transcription.label == nil)
        #expect(transcription.text == nil)
        #expect(transcription.isTranscript == false)
        #expect(transcription.actionTitle == nil)
    }

    @Test func equalityDoesNotChangeWithTheTranscription() {
        let date = Date(timeIntervalSince1970: 1_000)
        let first = Message(id: "1", user: ana, createdAt: date, attributedText: AttributedString("áudio"))
        let second = Message(id: "1", user: ana, createdAt: date, attributedText: AttributedString("áudio"))
        second.audioTranscription = AudioTranscription(text: "texto", actionTitle: "Transcrever")
        #expect(first == second)
    }

    @Test func hashDoesNotChangeWithTheTranscription() {
        let date = Date(timeIntervalSince1970: 1_000)
        let first = Message(id: "1", user: ana, createdAt: date, attributedText: AttributedString("áudio"))
        let second = Message(id: "1", user: ana, createdAt: date, attributedText: AttributedString("áudio"))
        second.audioTranscription = AudioTranscription(text: "texto", actionTitle: "Transcrever")
        #expect(first.hashValue == second.hashValue)
    }
}
