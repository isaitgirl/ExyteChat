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
    // isaCloud: the speed is remembered between chats under this key (only for the player of the chat messages)
    static let speedDefaultsKey = "isaCloud.chat.audioPlaybackSpeed"

    // isaCloud: the speed after the given one; an unknown speed goes back to 1x
    static func nextSpeed(after speed: Double) -> Double {
        guard let index = speeds.firstIndex(of: speed) else { return 1 }
        return speeds[(index + 1) % speeds.count]
    }

    // isaCloud: the speed saved in the defaults; a missing or unknown value is 1x
    static func storedSpeed(in defaults: UserDefaults) -> Double {
        guard let value = defaults.object(forKey: speedDefaultsKey) as? Double, speeds.contains(value) else { return 1 }
        return value
    }

    @MainActor @Published var playing = false
    @MainActor @Published var currentURL: URL? = nil
    @MainActor @Published var duration: Double = 0.0
    @MainActor @Published var secondsLeft: Double = 0.0
    @MainActor @Published var progress: Double = 0.0
    // isaCloud: the speed shown on the button; the real value is kept by the actor (speedValue)
    @MainActor @Published var speed: Double = 1

    @MainActor let didPlayTillEnd = PassthroughSubject<Void, Never>()

    // isaCloud: true from the moment the audio reached its end until it plays again; the progress is not updated meanwhile
    @MainActor private var playbackEnded = false

    private var recording: Recording? {
        didSet {
            let newRecording = recording
            internalPlaying = false
            Task { @MainActor in
                self.progress = 0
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

    // isaCloud: the real speed of the player; without remembersSpeed it is always 1x and the defaults are not touched
    private let remembersSpeed: Bool
    private let defaults: UserDefaults
    private var speedValue: Double

    init(remembersSpeed: Bool = false, defaults: UserDefaults = .standard) {
        self.remembersSpeed = remembersSpeed
        self.defaults = defaults
        self.speedValue = remembersSpeed ? Self.storedSpeed(in: defaults) : 1
        let initialSpeed = speedValue
        Task { @MainActor [weak self] in
            self?.speed = initialSpeed
        }
        try? audioSession.setCategory(.playback)
        try? audioSession.overrideOutputAudioPort(.speaker)
    }

    // isaCloud: the button of the audio message goes to the next speed; while playing the change is immediate,
    // while paused only the default rate changes (a rate other than 0 would start the audio)
    func cycleSpeed() {
        speedValue = Self.nextSpeed(after: speedValue)
        if remembersSpeed {
            defaults.set(speedValue, forKey: Self.speedDefaultsKey)
        }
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

    func seek(with recording: Recording, to progress: Double) {
        let goalTime = recording.duration * progress
        if self.recording == nil {
            setupPlayer(for: recording)
            Task {
                try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                await player?.seek(to: CMTime(seconds: goalTime, preferredTimescale: 10))
                if !internalPlaying { play() }
            }
            return
        }
        player?.seek(to: CMTime(seconds: goalTime, preferredTimescale: 10))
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
        // isaCloud: another chat may have changed the speed meanwhile, so it is read again on every start
        if remembersSpeed {
            speedValue = Self.storedSpeed(in: defaults)
        }
        player?.defaultRate = Float(speedValue)
        player?.play()
        internalPlaying = true
        let newSpeed = speedValue
        Task { @MainActor in
            self.speed = newSpeed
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
