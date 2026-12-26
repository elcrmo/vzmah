import AudioToolbox
import AVFoundation
import UIKit

/// Sound and vibration for keys and swipes. iOS lets a keyboard use both only with Full Access.
final class Feedback {
    enum Event { case letter, delete, other, swipe }

    var hasFullAccess: () -> Bool = { true }
    private let options = Settings.shared
    private var players: [String: [AVAudioPlayer]] = [:]
    private var generators: [UIImpactFeedbackGenerator.FeedbackStyle: UIImpactFeedbackGenerator] = [:]
    private var isAudioReady = false

    /// A finger is coming down: get ready, so that the first one is not late.
    func prepare() {
        guard hasFullAccess(), let style = options.haptic.style else { return }
        generator(style).prepare()
    }

    func play(_ event: Event) {
        guard hasFullAccess() else { return }
        vibrate(event)
        sound(event)
    }

    private func vibrate(_ event: Event) {
        let wanted = event == .swipe ? options.vibratesOnSwipes : options.vibratesOnKeys
        guard wanted, let style = options.haptic.style else { return }
        let strength = CGFloat(options.hapticStrength) / 100
        let generator = generator(style)
        generator.impactOccurred(intensity: strength)
        if options.haptic == .double {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) { generator.impactOccurred(intensity: strength * 0.7) }
        }
    }

    private func generator(_ style: UIImpactFeedbackGenerator.FeedbackStyle) -> UIImpactFeedbackGenerator {
        if let ready = generators[style] { return ready }
        let made = UIImpactFeedbackGenerator(style: style)
        generators[style] = made
        return made
    }

    private func sound(_ event: Event) {
        let kind = options.sound
        guard kind != .off, event != .swipe || options.soundsOnSwipes else { return }
        let name: String
        switch event {
        case .letter: name = "letter"
        case .delete: name = "delete"
        case .other, .swipe: name = "other"
        }
        guard kind != .system else {
            // The sounds of Apple's own keyboard; their volume is the phone's.
            AudioServicesPlaySystemSound(name == "letter" ? 1104 : name == "delete" ? 1155 : 1156)
            return
        }
        prepareAudio()
        let key = "\(kind.rawValue)-\(name)"
        if players[key] == nil {
            guard let url = Bundle.main.url(forResource: key, withExtension: "wav") else { return }
            // Several of each, because fast typing starts the next one before the last has ended.
            players[key] = (0 ..< 3).compactMap { _ in try? AVAudioPlayer(contentsOf: url) }
            players[key]?.forEach { $0.prepareToPlay() }
        }
        guard let pool = players[key], let player = pool.first(where: { !$0.isPlaying }) ?? pool.first else { return }
        player.volume = options.soundVolume / 100
        player.currentTime = 0
        player.play()
    }

    /// Quiet with the ring switch off, and mixed in with other sound such as music.
    private func prepareAudio() {
        guard !isAudioReady else { return }
        isAudioReady = true
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }
}
