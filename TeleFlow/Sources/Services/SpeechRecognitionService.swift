import Foundation
import Speech
import Observation

@Observable
final class SpeechRecognitionService {
    enum State: Equatable {
        case idle
        case requesting
        case listening
        case paused
        case error(String)

        static func == (lhs: State, rhs: State) -> Bool {
            switch (lhs, rhs) {
            case (.idle, .idle), (.requesting, .requesting),
                 (.listening, .listening), (.paused, .paused):
                return true
            case (.error(let a), .error(let b)):
                return a == b
            default:
                return false
            }
        }
    }

    private(set) var state: State = .idle
    private(set) var recognizedText: String = ""
    /// 当前识别到的文字在原始脚本中匹配到的位置（字符索引）
    private(set) var matchedPosition: Int = 0

    private var audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let speechRecognizer: SFSpeechRecognizer?

    private var scriptContent: String = ""

    init() {
        speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-Hans-CN"))
    }

    var isAvailable: Bool {
        speechRecognizer?.isAvailable ?? false
    }

    func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    func setScript(_ content: String) {
        scriptContent = content
        matchedPosition = 0
        rebuildCleanIndex()
    }

    func start() async {
        guard let speechRecognizer, speechRecognizer.isAvailable else {
            state = .error("语音识别不可用")
            return
        }

        state = .requesting

        let authorized = await requestAuthorization()
        guard authorized else {
            state = .error("未获得语音识别权限")
            return
        }

        do {
            try await startRecording()
            state = .listening
        } catch {
            state = .error("启动录音失败: \(error.localizedDescription)")
        }
    }

    func stop() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil
        state = .idle
    }

    func pause() {
        audioEngine.pause()
        state = .paused
    }

    func resume() {
        try? audioEngine.start()
        state = .listening
    }

    // MARK: - Private

    private func startRecording() async throws {
        recognitionTask?.cancel()
        recognitionTask = nil

        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = false

        if #available(iOS 18.0, *) {
            // use default
        } else {
            request.requiresOnDeviceRecognition = speechRecognizer?.supportsOnDeviceRecognition ?? false
        }

        recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }

        audioEngine.prepare()
        try audioEngine.start()

        guard let speechRecognizer else { return }

        recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }

            if let result {
                let text = result.bestTranscription.formattedString
                self.recognizedText = text
                self.updateMatchPosition(with: text)
            }

            if error != nil || (result?.isFinal ?? false) {
                self.audioEngine.stop()
                inputNode.removeTap(onBus: 0)
                self.recognitionRequest = nil
                self.recognitionTask = nil
                if self.state == .listening {
                    self.state = .idle
                }
            }
        }
    }

    private func updateMatchPosition(with recognizedText: String) {
        let cleanRecognized = stripPunctuation(recognizedText)
        guard cleanRecognized.count >= 2 else { return }

        let searchLen = min(8, cleanRecognized.count)
        let searchKey = String(cleanRecognized.suffix(searchLen))

        if cleanScriptChars.isEmpty {
            rebuildCleanIndex()
        }

        let currentCleanIdx = cleanIndexMap.firstIndex(where: { $0 >= matchedPosition }) ?? 0
        let searchStart = max(0, currentCleanIdx - 5)
        let cleanStr = String(cleanScriptChars)

        guard searchStart < cleanStr.count else { return }
        let startIdx = cleanStr.index(cleanStr.startIndex, offsetBy: searchStart)

        if let range = cleanStr.range(of: searchKey, range: startIdx..<cleanStr.endIndex) {
            let endOffset = cleanStr.distance(from: cleanStr.startIndex, to: range.upperBound)
            if endOffset > 0 && endOffset <= cleanIndexMap.count {
                let originalPos = cleanIndexMap[endOffset - 1] + 1
                if originalPos > matchedPosition {
                    matchedPosition = originalPos
                }
            }
        }
    }

    private var cleanScriptChars: [Character] = []
    private var cleanIndexMap: [Int] = []

    private func rebuildCleanIndex() {
        cleanScriptChars = []
        cleanIndexMap = []
        for (i, ch) in scriptContent.enumerated() {
            if !ch.isWhitespace && !ch.isPunctuation {
                cleanScriptChars.append(ch)
                cleanIndexMap.append(i)
            }
        }
    }

    private func stripPunctuation(_ text: String) -> String {
        String(text.filter { !$0.isWhitespace && !$0.isPunctuation })
    }
}
