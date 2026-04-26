import Foundation
import AVFoundation
import Combine

class DeepgramService: NSObject, ObservableObject {
    @Published var transcript = ""
    @Published var isListening = false

    private let audioEngine = AVAudioEngine()
    private var webSocketTask: URLSessionWebSocketTask?

    func start() {
        requestMicPermission {
            self.setupAudioSession()
            self.connectWebSocket()
            self.startAudio()
            DispatchQueue.main.async { self.isListening = true }
        }
    }

    func stop() {
        audioEngine.inputNode.removeTap(onBus: 0)
        audioEngine.stop()
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        isListening = false
    }

    private func requestMicPermission(completion: @escaping () -> Void) {
        AVAudioApplication.requestRecordPermission { granted in
            guard granted else { return }
            completion()
        }
    }

    private func setupAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try? session.setActive(true)
    }

    private func connectWebSocket() {
        let url = URL(string: "wss://api.deepgram.com/v1/listen?encoding=linear16&sample_rate=16000&channels=1&model=nova-2")!
        var request = URLRequest(url: url)
        request.setValue("Token \(Config.deepgramApiKey)", forHTTPHeaderField: "Authorization")

        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        webSocketTask = session.webSocketTask(with: request)
        webSocketTask?.resume()
        receiveLoop()
    }

    private func receiveLoop() {
        webSocketTask?.receive { [weak self] result in
            guard let self else { return }
            if case .success(.string(let text)) = result {
                self.handleResponse(text)
            }
            self.receiveLoop()
        }
    }

    private func handleResponse(_ json: String) {
        guard
            let data = json.data(using: .utf8),
            let response = try? JSONDecoder().decode(DeepgramResponse.self, from: data),
            response.isFinal,
            let text = response.channel.alternatives.first?.transcript,
            !text.isEmpty
        else { return }

        DispatchQueue.main.async {
            self.transcript += text + " "
        }
    }

    private func startAudio() {
        let inputNode = audioEngine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!

        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else { return }

        inputNode.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            guard let self else { return }

            let ratio = targetFormat.sampleRate / inputFormat.sampleRate
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio)
            guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

            var consumed = false
            var error: NSError?
            converter.convert(to: output, error: &error) { _, status in
                if consumed { status.pointee = .noDataNow; return nil }
                status.pointee = .haveData
                consumed = true
                return buffer
            }

            guard error == nil, let channelData = output.int16ChannelData else { return }
            let data = Data(bytes: channelData[0], count: Int(output.frameLength) * MemoryLayout<Int16>.size)
            self.webSocketTask?.send(.data(data)) { _ in }
        }

        try? audioEngine.start()
    }
}

extension DeepgramService: URLSessionWebSocketDelegate {}

private struct DeepgramResponse: Decodable {
    let isFinal: Bool
    let channel: Channel

    struct Channel: Decodable {
        let alternatives: [Alternative]
    }

    struct Alternative: Decodable {
        let transcript: String
    }

    enum CodingKeys: String, CodingKey {
        case isFinal = "is_final"
        case channel
    }
}
