//
//  AudioSpeedTests.swift
//
//  isaCloud: the playback speed of an audio message (1x, 1.5x and 2x), see RecordingPlayer.
//

import Testing
import Foundation
import AVFoundation
@testable import ExyteChat

// one at a time: a player that starts pauses all the others (chatAudioIsPlaying)
@Suite(.serialized) struct AudioSpeedTests {

    private func makeDefaults() -> (defaults: UserDefaults, suite: String) {
        let suite = "AudioSpeedTests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    private func storedSpeed(_ defaults: UserDefaults) -> Double? {
        defaults.object(forKey: RecordingPlayer.speedDefaultsKey) as? Double
    }

    // the speed is published to the main actor by a Task: poll it for a short time
    private func publishedSpeed(_ player: RecordingPlayer, until expected: Double) async -> Double {
        for _ in 0..<50 {
            let value = await MainActor.run { player.speed }
            if value == expected {
                break
            }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return await MainActor.run { player.speed }
    }

    // a silent mono WAV file of the given length, in a temporary folder
    private func makeWav(seconds: Double) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AudioSpeedTests-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let frames = AVAudioFrameCount(seconds * 16_000)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames))
        buffer.frameLength = frames
        if let channel = buffer.floatChannelData?[0] {
            for index in 0..<Int(frames) {
                channel[index] = 0
            }
        }
        try file.write(from: buffer)
        return url
    }

    @Test func nextSpeedCyclesThroughTheSpeeds() {
        #expect(RecordingPlayer.nextSpeed(after: 1) == 1.5)
        #expect(RecordingPlayer.nextSpeed(after: 1.5) == 2)
        #expect(RecordingPlayer.nextSpeed(after: 2) == 1)
    }

    @Test func unknownSpeedGoesBackToNormal() {
        #expect(RecordingPlayer.nextSpeed(after: 3) == 1)
        #expect(RecordingPlayer.nextSpeed(after: 0) == 1)
    }

    @Test func defaultSpeedIsNormal() async {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let player = RecordingPlayer(remembersSpeed: true, defaults: defaults)
        #expect(await publishedSpeed(player, until: 1) == 1)
    }

    @Test func rememberedSpeedIsReadByANewPlayer() async {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(2.0, forKey: RecordingPlayer.speedDefaultsKey)
        let player = RecordingPlayer(remembersSpeed: true, defaults: defaults)
        #expect(await publishedSpeed(player, until: 2) == 2)
    }

    @Test func invalidRememberedSpeedIsNormal() async {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        // 3 is not a speed of the button and "abc" is not a number: both act as 1x, so the next one is 1.5x
        defaults.set(3.0, forKey: RecordingPlayer.speedDefaultsKey)
        let numberPlayer = RecordingPlayer(remembersSpeed: true, defaults: defaults)
        await numberPlayer.cycleSpeed()
        #expect(storedSpeed(defaults) == 1.5)

        defaults.set("abc", forKey: RecordingPlayer.speedDefaultsKey)
        let textPlayer = RecordingPlayer(remembersSpeed: true, defaults: defaults)
        await textPlayer.cycleSpeed()
        #expect(storedSpeed(defaults) == 1.5)
    }

    @Test func playerWithoutTheOptionNeitherReadsNorWritesTheSpeed() async {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(2.0, forKey: RecordingPlayer.speedDefaultsKey)
        let player = RecordingPlayer(defaults: defaults)
        // the stored 2x is not read: the first change goes from 1x to 1.5x
        await player.cycleSpeed()
        #expect(await publishedSpeed(player, until: 1.5) == 1.5)
        // and the stored value is not written
        #expect(storedSpeed(defaults) == 2)
    }

    @Test func threeCyclesGoBackToNormal() async {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let player = RecordingPlayer(remembersSpeed: true, defaults: defaults)
        await player.cycleSpeed()
        #expect(storedSpeed(defaults) == 1.5)
        await player.cycleSpeed()
        #expect(storedSpeed(defaults) == 2)
        await player.cycleSpeed()
        #expect(storedSpeed(defaults) == 1)
        #expect(await publishedSpeed(player, until: 1) == 1)
    }

    @Test func changingTheSpeedWhilePausedDoesNotStartThePlayback() async throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let url = try makeWav(seconds: 4)
        defer { try? FileManager.default.removeItem(at: url) }
        let player = RecordingPlayer(remembersSpeed: true, defaults: defaults)
        let recording = Recording(duration: 4, waveformSamples: [0.5], url: url)
        await player.togglePlay(recording)
        await player.pause()
        await player.cycleSpeed()
        #expect(await player.currentRate == 0)
        // and the audio goes on with the speed chosen while it was paused
        await player.togglePlay(recording)
        #expect(await player.currentRate == 1.5)
        await player.pause()
    }

    // the balloon goes back to the start at the end, stays there, and the audio can be played again with the same speed
    @Test func theEndResetsTheProgressAndTheAudioPlaysAgain() async throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(2.0, forKey: RecordingPlayer.speedDefaultsKey)
        let url = try makeWav(seconds: 1.5)
        defer { try? FileManager.default.removeItem(at: url) }
        let player = RecordingPlayer(remembersSpeed: true, defaults: defaults)
        let recording = Recording(duration: 1.5, waveformSamples: [0.5], url: url)
        #expect(await reaches(player) { $0.speed == 2 })
        await player.togglePlay(recording)
        #expect(await reaches(player) { $0.playing && $0.progress > 0 })
        #expect(await reaches(player) { !$0.playing && $0.progress == 0 })
        try await Task.sleep(nanoseconds: 400_000_000)
        #expect(await MainActor.run { player.progress } == 0)
        await player.togglePlay(recording)
        #expect(await player.currentRate == 2)
        #expect(await reaches(player) { $0.playing && $0.progress > 0 })
        await player.pause()
        // paused in the middle: the place is kept
        #expect(await reaches(player) { !$0.playing && $0.progress > 0 })
    }

    private func reaches(_ player: RecordingPlayer, _ condition: @MainActor @Sendable (RecordingPlayer) -> Bool) async -> Bool {
        for _ in 0..<250 {
            if await condition(player) { return true }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return false
    }

    @Test func changingTheSpeedWhilePlayingChangesTheRate() async throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let url = try makeWav(seconds: 4)
        defer { try? FileManager.default.removeItem(at: url) }
        let player = RecordingPlayer(remembersSpeed: true, defaults: defaults)
        let recording = Recording(duration: 4, waveformSamples: [0.5], url: url)
        await player.togglePlay(recording)
        await player.cycleSpeed()
        #expect(await player.currentRate == 1.5)
        await player.pause()
    }
}
