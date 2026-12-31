import Foundation
import Speech
import AVFoundation

/// 语音：录音（AVAudioEngine）+ 系统识别（SFSpeechRecognizer）+ 朗读（AVSpeechSynthesizer）
final class SpeechRecognizer: NSObject, ObservableObject {
    private var audioEngine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?

    @Published var isRecording = false
    @Published var transcript = ""

    func requestPermission(_ done: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { st in
            DispatchQueue.main.async { done(st == .authorized) }
        }
    }

    func start(locale: Locale = Locale(identifier: "zh-CN")) {
        recognizer = SFSpeechRecognizer(locale: locale)
        guard let rec = recognizer, rec.isAvailable else { return }
        let engine = AVAudioEngine()
        request = SFSpeechAudioBufferRecognitionRequest()
        guard let req = request else { return }
        req.shouldReportPartialResults = true
        let input = engine.inputNode
        let fmt = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: fmt) { buf, _ in
            req.append(buf)
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement, options: .duckOthers)
            try AVAudioSession.sharedInstance().setActive(true)
            engine.prepare()
            try engine.start()
        } catch { return }

        audioEngine = engine
        isRecording = true
        transcript = ""
        task = rec.recognitionTask(with: req) { [weak self] result, _ in
            guard let self else { return }
            if let r = result {
                DispatchQueue.main.async { self.transcript = r.bestTranscription.formattedString }
            }
        }
    }

    func stop() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        audioEngine = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false)
    }
}

/// TTS 朗读
final class Speaker: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    @Published var isSpeaking = false

    override init() {
        super.init()
        synth.delegate = self
    }

    func speak(_ text: String, rate: Float = 0.5) {
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        u.rate = rate
        synth.speak(u)
        isSpeaking = true
    }

    func stop() { synth.stopSpeaking(at: .immediate); isSpeaking = false }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.isSpeaking = false }
    }
}
