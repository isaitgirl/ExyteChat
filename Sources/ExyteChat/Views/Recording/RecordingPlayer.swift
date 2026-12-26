//
//  RecordingPlayer.swift
//
//
//  Created by Alexandra Afonasova on 21.06.2022.
//

@preconcurrency import Combine
@preconcurrency import Foundation
@preconcurrency import AVFoundation

final actor RecordingPlayer: ObservableObject {

    // isaCloud: the playback speeds of an audio message, in the order the button cycles through them
    static let speeds: [Double] = [1, 1.5, 2]

    // isaCloud: the speed after the given one; an unknown speed goes back to 1x
    static func nextSpeed(after speed: Double) -> Double {
        guard let index = speeds.firstIndex(of: speed) else { return 1 }
        return speeds[(index + 1) % speeds.count]
    }

    @MainActor @Published var playing = false
    @MainActor @Published var currentURL: URL? = nil
    @MainActor @Published var duration: Double = 0.0
    @MainActor @Published var secondsLeft: Double = 0.0
    @MainActor @Published var progress: Double = 0.0
    // isaCloud: the speed of the current audio, shown on the button; the real value is kept by the actor (speedValue)
    @MainActor @Published var speed: Double = 1

    @MainActor let didPlayTillEnd = PassthroughSubject<Void, Never>()

    // isaCloud: true from the moment the audio reached its end until it plays again; the progress is not updated meanwhile
    @MainActor private var playbackEnded = false

    private var recording: Recording? {
        didSet {
            let newRecording = recording
            internalPlaying = false
            // isaCloud: together with the audio, so its button never shows the speed of the previous one
            let newSpeed = speedValue
            Task { @MainActor in
                self.progress = 0
                self.speed = newSpeed
                if let r = newRecording {
                    self.currentURL = r.url
                    self.duration = r.duration
                    self.secondsLeft = r.duration
                } else {
                    self.currentURL = nil
                    self.duration = 0
                    self.secondsLeft = 0
                }
            }
        }
    }

    private var internalPlaying = false {
        didSet {
            Task { @MainActor in
                self.playing = await internalPlaying
            }
        }
    }

    private let audioSession = AVAudioSession()
    private var player: AVPlayer?
    private var timeObserver: Any?

    // isaCloud: the speed chosen for each audio, only in memory: it is not shared with the other audios, and leaving the chat
    // forgets it. An audio that is not here plays at 1x
    private var chosenSpeeds: [URL: Double] = [:]
    private var speedValue: Double {
        recording?.url.flatMap { chosenSpeeds[$0] } ?? 1
    }

    init() {
        try? audioSession.setCategory(.playback)
        try? audioSession.overrideOutputAudioPort(.speaker)
    }

    // isaCloud: the button of the audio message goes to the next speed; while playing the change is immediate,
    // while paused only the default rate changes (a rate other than 0 would start the audio)
    func cycleSpeed() {
        guard let url = recording?.url else { return }
        chosenSpeeds[url] = Self.nextSpeed(after: speedValue)
        player?.defaultRate = Float(speedValue)
        if internalPlaying {
            player?.rate = Float(speedValue)
        }
        let newSpeed = speedValue
        Task { @MainActor in
            self.speed = newSpeed
        }
    }

    // isaCloud: for the tests, the rate of the player (0 when paused or without audio)
    var currentRate: Float {
        player?.rate ?? 0
    }

    func play(_ recording: Recording) {
        setupPlayer(for: recording)
        play()
    }

    func pause() {
        player?.pause()
        internalPlaying = false
    }

    func togglePlay(_ recording: Recording) {
        if self.recording?.url != recording.url {
            setupPlayer(for: recording)
        }
        internalPlaying ? pause() : play()
    }

    // isaCloud: the time to seek to. The length of the file wins over the one of the message, which may be missing (0), and
    // the goal stays a little before the end: starting the player at the very end would never tell that the audio ended
    static func goalTime(progress: Double, itemDuration: Double?, recordingDuration: Double) -> Double {
        var total = recordingDuration
        if let itemDuration, itemDuration.isFinite, itemDuration > 0 {
            total = itemDuration
        }
        return min(max(total * progress, 0), max(total - 0.25, 0))
    }

    func seek(with recording: Recording, to progress: Double) async {
        // isaCloud: the player may still have another audio, whose length must not be used
        let isCurrent = self.recording?.url == recording.url
        let goalTime = Self.goalTime(
            progress: progress,
            itemDuration: isCurrent ? player?.currentItem?.duration.seconds : nil,
            recordingDuration: recording.duration
        )
        if !isCurrent {
            setupPlayer(for: recording)
            Task {
                try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                await player?.seek(to: CMTime(seconds: goalTime, preferredTimescale: 10))
                if !internalPlaying { play() }
            }
            return
        }
        // isaCloud: wait for the seek and show the new place at once, so the dot does not go back for a moment
        await player?.seek(to: CMTime(seconds: goalTime, preferredTimescale: 600))
        await MainActor.run {
            self.progress = progress
        }
        if !internalPlaying {
            play()
        }
    }

    func seek(to progress: Double) {
        if let recording {
            let goalTime = recording.duration * progress
            player?.seek(to: CMTime(seconds: goalTime, preferredTimescale: 10))
            if !internalPlaying { play() }
        }
    }

    func reset() {
        if internalPlaying { pause() }
        recording = nil
    }

    private func play() {
        try? audioSession.setActive(true)
        player?.defaultRate = Float(speedValue)
        player?.play()
        internalPlaying = true
        Task { @MainActor in
            self.playbackEnded = false
        }
        NotificationCenter.default.post(name: .chatAudioIsPlaying, object: self)
    }

    private func setupPlayer(for recording: Recording) {
        guard let url = recording.url else { return }
        self.recording = recording

        NotificationCenter.default.removeObserver(self)
        timeObserver = nil
        player?.replaceCurrentItem(with: nil)
        player = nil

        let audioAsset = AVURLAsset(url: url, options: recording.mimeType != nil ? [AVURLAssetOverrideMIMETypeKey: recording.mimeType] : [:])
        let playerItem = AVPlayerItem(asset: audioAsset)
        // isaCloud: the time-domain algorithm keeps the voice natural at 1.5x and 2x
        playerItem.audioTimePitchAlgorithm = .timeDomain
        player = AVPlayer(playerItem: playerItem)
        
        NotificationCenter.default.addObserver(forName: .chatAudioIsPlaying, object: nil, queue: nil) { notification in
            if let sender = notification.object as? RecordingPlayer {
                Task { [weak self] in
                    let senderURL = await sender.recording?.url
                    let selfURL = await self?.recording?.url
                    if senderURL == selfURL {
                        return
                    }
                    await self?.pause()
                }
            }
        }

        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: playerItem,
            queue: nil
        ) { _ in
            Task { [weak self] in
                await self?.setPlayingState(false)
                await self?.player?.seek(to: .zero)
                await self?.showEndedState()
                await self?.didPlayTillEnd.send()
            }
        }

        timeObserver = player?.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.2, preferredTimescale: 10),
            queue: .main
        ) { time in
            Task { [weak self] in
                guard let self, let item = await self.player?.currentItem, !item.duration.seconds.isNaN else {
                    return
                }
                await MainActor.run {
                     self.updateProgress(item.duration, time)
                }
            }
        }
    }

    private func setPlayingState(_ isPlaying: Bool) {
        self.internalPlaying = isPlaying
    }

    // isaCloud: the balloon goes back to the start (full duration, empty bar) when the audio ends
    private func showEndedState() async {
        // it may have been started again while the player was going back to the start
        guard !internalPlaying else { return }
        await MainActor.run {
            self.playbackEnded = true
            self.progress = 0
            self.secondsLeft = self.duration
        }
    }

    @MainActor
    private func updateProgress(_ itemDuration: CMTime, _ time: CMTime) {
        // isaCloud: a late update of the periodic observer must not move the bar back after the end
        guard !playbackEnded else { return }
        duration = itemDuration.seconds
        progress = time.seconds / itemDuration.seconds
        secondsLeft = (itemDuration.seconds - time.seconds).rounded()
    }
}
