import AVFoundation
import SwiftUI
import os

/// Plays the sounds from memory. The audio hardware runs while someone needs it,
/// because starting it takes longer than a move.
///
/// It can be sent between threads because everything is used on `queue` only.
nonisolated final class SoundEngine: SoundPlayer, @unchecked Sendable {
  private struct Audio {
    let engine = AVAudioEngine()
    /// Take turns, so that a sound can ring while the next one starts.
    let voices = (0..<4).map { _ in AVAudioPlayerNode() }
    var buffers: [Sound: AVAudioPCMBuffer] = [:]
  }

  private static let log = Logger(subsystem: "Chess", category: "sound")

  private let queue = DispatchQueue(label: "Chess.sound", qos: .userInteractive)
  private var audio: Audio?
  private var nextVoice = 0
  private var users: Set<UUID> = []

  init() {
    let center = NotificationCenter.default
    // The hardware changed, for example to headphones, which stops the engine.
    center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) {
      [weak self] _ in self?.recover()
    }
    // Nothing made before this can be used again.
    center.addObserver(
      forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil
    ) { [weak self] _ in self?.recover(startingOver: true) }
  }

  func prepare(for user: UUID) {
    queue.async { [self] in
      users.insert(user)
      _ = ready()
    }
  }

  func rest(_ user: UUID) {
    queue.async { [self] in
      users.remove(user)
      if users.isEmpty { audio?.engine.stop() }
    }
  }

  func play(_ sound: Sound, volume: Float, after delay: Duration) {
    let time = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: delay / .seconds(1))
    Self.log.debug("\(sound.rawValue) at \(volume) in \(delay / .milliseconds(1)) ms")
    queue.async { [self] in
      guard let audio = ready(), let buffer = audio.buffers[sound] else { return }
      let voice = audio.voices[nextVoice]
      nextVoice = (nextVoice + 1) % audio.voices.count
      voice.stop()
      voice.volume = volume
      voice.scheduleBuffer(buffer)
      voice.play(at: time > mach_absolute_time() ? AVAudioTime(hostTime: time) : nil)
    }
  }

  private func recover(startingOver: Bool = false) {
    queue.async { [self] in
      if startingOver { audio = nil }
      if !users.isEmpty { _ = ready() }
    }
  }

  /// The audio with its engine running, or nil if there can be no sound now.
  private func ready() -> Audio? {
    do {
      let audio = try self.audio ?? load()
      self.audio = audio
      if !audio.engine.isRunning {
        // Silent with the switch of the phone, and together with other music.
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.ambient)
        try session.setActive(true)
        try audio.engine.start()
      }
      return audio
    } catch {
      Self.log.error("There is no sound: \(error)")
      return nil
    }
  }

  private func load() throws -> Audio {
    var audio = Audio()
    for sound in Sound.allCases { audio.buffers[sound] = try Self.buffer(sound) }
    let format = audio.buffers[.move]?.format
    for voice in audio.voices {
      audio.engine.attach(voice)
      audio.engine.connect(voice, to: audio.engine.mainMixerNode, format: format)
    }
    audio.engine.prepare()
    return audio
  }

  static func buffer(_ sound: Sound) throws -> AVAudioPCMBuffer {
    guard let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "wav") else {
      throw CocoaError(.fileNoSuchFile)
    }
    let file = try AVAudioFile(forReading: url)
    guard
      let buffer = AVAudioPCMBuffer(
        pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
    else { throw CocoaError(.fileReadCorruptFile) }
    try file.read(into: buffer)
    return buffer
  }
}

/// Keeps the sounds ready while a view is on the screen.
struct SoundsReady: ViewModifier {
  @Environment(AppStore.self) private var store
  @Environment(\.scenePhase) private var scenePhase
  @State private var user = UUID()
  @State private var isVisible = false

  func body(content: Content) -> some View {
    content
      .onAppear {
        isVisible = true
        update()
      }
      .onDisappear {
        isVisible = false
        update()
      }
      .onChange(of: scenePhase) { update() }
      .onChange(of: store.playsSounds) { update() }
  }

  private func update() {
    if isVisible, scenePhase != .background, store.playsSounds {
      store.sounds.prepare(for: user)
    } else {
      store.sounds.rest(user)
    }
  }
}
