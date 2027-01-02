import SwiftUI
import UIKit

/// The green microphone, which turns into a stop button while it listens.
struct VoiceButton: View {
    let voice: VoicePlanningModel
    var size: CGFloat = 56
    let onStart: () -> Void

    @Environment(TrailTheme.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isListening = voice.state == .listening
        Button { if isListening { voice.stop() } else { onStart() } } label: {
            Image(systemName: isListening ? "stop.fill" : "mic.fill")
                .font(.system(size: size * 0.4, weight: .semibold))
                .symbolEffect(.pulse, isActive: isListening && !reduceMotion)
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(isListening ? theme.change : theme.selection, in: Circle())
        }
        .buttonStyle(PressableStyle(scale: 0.92))
        .disabled(voice.state.isCapturing && !isListening)
        .accessibilityLabel(isListening ? "Stop" : (voice.state == .completed ? "Record again" : "Use voice"))
        .accessibilityHint(isListening ? "Stops microphone capture and keeps the transcript for review." : "Plans by voice.")
        .accessibilityIdentifier("composer.voice")
    }
}

/// One line to write or speak in. The microphone turns into an arrow as soon as there are words.
struct SpokenField: View {
    @Bindable var voice: VoicePlanningModel
    let placeholder: String
    let sendLabel: String
    /// "editor" gives "editor.words" and "editor.say".
    let identifier: String
    var isBusy = false
    @FocusState.Binding var isWriting: Bool
    let onSend: () -> Void
    @Environment(TrailTheme.self) private var theme

    private var canSend: Bool { !voice.state.isCapturing && !voice.trimmedPrompt.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                TextField(placeholder, text: $voice.prompt, axis: .vertical)
                    .lineLimit(1...3)
                    .font(.body)
                    .foregroundStyle(theme.ink)
                    .focused($isWriting)
                    .submitLabel(.send)
                    .onSubmit(onSend)
                    .disabled(isBusy || voice.state.isCapturing)
                    .padding(.leading, 18)
                    .padding(.vertical, 12)
                    .accessibilityIdentifier(identifier + ".words")
                if canSend {
                    Button(action: onSend) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(theme.selection, in: Circle())
                    }
                    .buttonStyle(PressableStyle(scale: 0.92))
                    .disabled(isBusy)
                    .accessibilityLabel(sendLabel)
                    .accessibilityIdentifier(identifier + ".say")
                } else {
                    VoiceButton(voice: voice, size: 46) { isWriting = false; Task { await voice.start() } }
                        .disabled(isBusy)
                }
            }
            .padding(5)
            .background(theme.inset, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            // A second press or a line break sends, like in Messages.
            .onChange(of: voice.prompt) { _, words in
                guard words.contains("\n") else { return }
                voice.prompt = words.replacingOccurrences(of: "\n", with: "")
                onSend()
            }
            if voice.state != .idle, voice.state != .completed { VoiceStatusRow(voice: voice) }
        }
    }
}

/// What the microphone is doing, and what to do when it can't.
struct VoiceStatusRow: View {
    @Bindable var voice: VoicePlanningModel

    @Environment(TrailTheme.self) private var theme
    @Environment(AppLanguageController.self) private var languageController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    private func text(_ english: String, _ german: String) -> String { languageController.language == .german ? german : english }

    var body: some View {
        switch voice.state {
        case .idle:
            HStack {
                languageMenu
                Spacer(minLength: 0)
            }
        case .completed:
            HStack {
                languageMenu
                Spacer(minLength: 0)
                Button(text("Undo recording", "Aufnahme verwerfen"), systemImage: "arrow.uturn.backward") { voice.cancelRecording() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.meadowText)
                    .frame(minHeight: 44)
                    .accessibilityHint(text("Restores the text from before recording.", "Stellt den Text vor der Aufnahme wieder her."))
            }
        case .requestingPermission, .preparing:
            row {
                ProgressView()
                Text(voice.state == .preparing ? "Preparing microphone…" : "Waiting for microphone access…")
                Spacer(minLength: 0)
                Button("Cancel") { voice.cancelRecording() }.fontWeight(.bold)
            }
        case .listening:
            row {
                Image(systemName: "waveform")
                    .foregroundStyle(theme.change)
                    .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                Text("Listening…").fontWeight(.bold)
                Spacer(minLength: 0)
                Button("Cancel") { voice.cancelRecording() }
                    .accessibilityHint("Stops listening and restores the text from before recording.")
                Button("Stop") { voice.stop() }
                    .fontWeight(.bold)
                    .accessibilityHint("Stops microphone capture and keeps the transcript for review.")
            }
        case .stopping:
            row {
                ProgressView()
                Text("Finishing transcription…")
                Spacer(minLength: 0)
            }
        case .permissionDenied:
            VStack(alignment: .leading, spacing: 4) {
                Label(LocalizedStringKey(permissionMessage), systemImage: "mic.slash.fill")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .fontWeight(.bold)
                .foregroundStyle(theme.meadowText)
                .frame(minHeight: 44)
            }
            .modifier(StatusBox())
        case let .unavailable(message), let .failed(message):
            VStack(alignment: .leading, spacing: 4) {
                Label(LocalizedStringKey(message), systemImage: "exclamationmark.triangle.fill")
                Button("Try again") { Task { await voice.retry() } }
                    .fontWeight(.bold)
                    .foregroundStyle(theme.meadowText)
                    .frame(minHeight: 44)
            }
            .modifier(StatusBox())
        }
    }

    private func row(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 12) { content() }
            .frame(minHeight: 36)
            .modifier(StatusBox())
    }

    private var languageMenu: some View {
        Menu {
            Picker("Voice language", selection: $voice.language) {
                ForEach(VoicePlanningLanguage.allCases) { language in
                    Text(language.displayName).tag(language)
                }
            }
        } label: {
            Label(voice.language.displayName, systemImage: "waveform")
                .font(.subheadline)
                .foregroundStyle(theme.inkSecondary)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel("Voice language")
        .accessibilityValue(voice.language.displayName)
        .accessibilityHint("Chooses the language used for speech recognition.")
        .accessibilityIdentifier("composer.voiceLanguage")
    }

    private var permissionMessage: String {
        guard case let .permissionDenied(reason) = voice.state else { return "" }
        return switch reason {
        case .microphone: "Wanderful needs microphone access to turn your route request into text."
        case .speechRecognition: "Wanderful needs speech recognition access to transcribe your route request."
        case .microphoneRestricted: "Microphone access is restricted on this device."
        case .speechRecognitionRestricted: "Speech recognition is restricted on this device."
        case .microphoneUnavailable: "A microphone is not currently available on this device."
        case .speechRecognitionUnavailable: "Speech recognition is not currently available on this device."
        }
    }

    private struct StatusBox: ViewModifier {
        @Environment(TrailTheme.self) private var theme
        func body(content: Content) -> some View {
            content
                .font(.subheadline)
                .foregroundStyle(theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.inset, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}
