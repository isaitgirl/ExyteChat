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

    @Test func aNewPlayerIsNormalAndHasNoAudioToChange() async {
        let player = RecordingPlayer()
        await player.cycleSpeed()
        try? await Task.sleep(nanoseconds: 100_000_000)
        #expect(await MainActor.run { player.speed } == 1)
    }

    // each audio has its own speed: the choice does not reach the others, and it is still there on the way back
    @Test func theSpeedBelongsToOneAudio() async throws {
        let first = try makeWav(seconds: 4), second = try makeWav(seconds: 4)
        defer { [first, second].forEach { try? FileManager.default.removeItem(at: $0) } }
        let player = RecordingPlayer()
        await player.togglePlay(Recording(duration: 4, url: first))
        await player.cycleSpeed()
        await player.cycleSpeed()
        #expect(await player.currentRate == 2)
        #expect(await publishedSpeed(player, until: 2) == 2)

        await player.togglePlay(Recording(duration: 4, url: second))
        #expect(await player.currentRate == 1)
        #expect(await publishedSpeed(player, until: 1) == 1)

        await player.togglePlay(Recording(duration: 4, url: first))
        #expect(await player.currentRate == 2)
        #expect(await publishedSpeed(player, until: 2) == 2)
        await player.pause()

        // only in memory: another player (another chat, or the app opened again) starts at 1x
        let other = RecordingPlayer()
        await other.togglePlay(Recording(duration: 4, url: first))
        #expect(await other.currentRate == 1)
        await other.pause()
    }

    @Test func threeCyclesGoBackToNormal() async throws {
        let url = try makeWav(seconds: 4)
        defer { try? FileManager.default.removeItem(at: url) }
        let player = RecordingPlayer()
        await player.togglePlay(Recording(duration: 4, url: url))
        for expected: Float in [1.5, 2, 1] {
            await player.cycleSpeed()
            #expect(await player.currentRate == expected)
        }
        await player.pause()
    }

    @Test func changingTheSpeedWhilePausedDoesNotStartThePlayback() async throws {
        let url = try makeWav(seconds: 4)
        defer { try? FileManager.default.removeItem(at: url) }
        let player = RecordingPlayer()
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
        let url = try makeWav(seconds: 1.5)
        defer { try? FileManager.default.removeItem(at: url) }
        let player = RecordingPlayer()
        let recording = Recording(duration: 1.5, waveformSamples: [0.5], url: url)
        await player.togglePlay(recording)
        await player.cycleSpeed()
        await player.cycleSpeed()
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
        let url = try makeWav(seconds: 4)
        defer { try? FileManager.default.removeItem(at: url) }
        let player = RecordingPlayer()
        let recording = Recording(duration: 4, waveformSamples: [0.5], url: url)
        await player.togglePlay(recording)
        await player.cycleSpeed()
        #expect(await player.currentRate == 1.5)
        await player.pause()
    }

    // MARK: - the line of the audio (AudioTimeline)

    @Test func touchOnTheLineBecomesProgress() {
        // the center of the 12 pt dot goes from 6 to 206 on a line of 212
        #expect(AudioTimeline.progress(at: 6, width: 212) == 0)
        #expect(AudioTimeline.progress(at: 106, width: 212) == 0.5)
        #expect(AudioTimeline.progress(at: 206, width: 212) == 1)
        #expect(AudioTimeline.progress(at: -50, width: 212) == 0)
        #expect(AudioTimeline.progress(at: 900, width: 212) == 1)
        #expect(AudioTimeline.progress(at: 5, width: 0) == 0)
    }

    @Test func progressOfTheLineIsAlwaysValid() {
        #expect(AudioTimeline.clamped(.nan) == 0)
        #expect(AudioTimeline.clamped(.infinity) == 0)
        #expect(AudioTimeline.clamped(-0.1) == 0)
        #expect(AudioTimeline.clamped(1.2) == 1)
        #expect(AudioTimeline.clamped(0.4) == 0.4)
    }

    @Test func goalTimePrefersTheLengthOfTheFile() {
        #expect(RecordingPlayer.goalTime(progress: 0.5, itemDuration: 10, recordingDuration: 0) == 5)
        #expect(RecordingPlayer.goalTime(progress: 0.5, itemDuration: .nan, recordingDuration: 8) == 4)
        #expect(RecordingPlayer.goalTime(progress: 0.5, itemDuration: nil, recordingDuration: 8) == 4)
        #expect(RecordingPlayer.goalTime(progress: 1, itemDuration: 10, recordingDuration: 10) == 9.75)
        #expect(RecordingPlayer.goalTime(progress: 1, itemDuration: 0.1, recordingDuration: 0) == 0)
    }

    @Test func seekKeepsTheSpeedAndShowsTheNewPlace() async throws {
        let url = try makeWav(seconds: 20)
        defer { try? FileManager.default.removeItem(at: url) }
        let player = RecordingPlayer()
        let recording = Recording(duration: 20, url: url)
        await player.play(recording)
        await player.cycleSpeed()
        try await Task.sleep(nanoseconds: 500_000_000)
        await player.seek(with: recording, to: 0.5)
        try await Task.sleep(nanoseconds: 500_000_000)
        let progress = await MainActor.run { player.progress }
        #expect(progress >= 0.5 && progress < 0.7)
        #expect(await player.currentRate == 1.5)
        await player.pause()
    }
}
