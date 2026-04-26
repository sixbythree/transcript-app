# Swift Code — Plain English Breakdown

A file-by-file walkthrough of every line in this project and what it actually means.

---

## Config.swift

```swift
enum Config {
    static let deepgramApiKey = "your-key-here"
}
```

**What this is:** A container for app-wide constants. `enum` is used here not because it's a list of cases (like you'd normally use an enum for) but because it's a convenient Swift pattern for grouping constants — you can't accidentally create an instance of it.

`static let` means the value belongs to `Config` itself, not to any specific instance. So anywhere in the app you can write `Config.deepgramApiKey` and get your key.

---

## TranscriptAppApp.swift

```swift
@main
struct TranscriptAppApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

**What this is:** The entry point of the app — the first thing that runs when someone opens it.

- `@main` tells Swift "this is where the app starts"
- `WindowGroup` is the iOS container for your app's window
- `ContentView()` is the first screen that gets shown — think of this as saying "when the app opens, show ContentView"

---

## ContentView.swift

```swift
import SwiftUI
```
Loads the SwiftUI framework — Apple's toolkit for building UI. Without this, none of the visual stuff (Text, Button, VStack, etc.) would be available.

---

```swift
struct ContentView: View {
```
Defines a screen. In SwiftUI, every piece of UI is a `View`. `struct` is like a blueprint — it describes what the screen looks like and how it behaves.

---

```swift
@StateObject private var deepgram = DeepgramService()
```
Creates one instance of `DeepgramService` and connects it to this screen. 

- `@StateObject` means SwiftUI is watching this object — whenever something inside it changes (like the transcript text), the screen automatically redraws to show the new value
- `private` means only this file can access it
- Think of `DeepgramService()` as hiring someone to handle all the audio/transcription work. `deepgram` is their name in this file.

---

```swift
var body: some View {
```
Every SwiftUI View has a `body` — it's where you describe what the screen looks like. Whatever you put inside here becomes the UI.

---

```swift
VStack(spacing: 24) {
```
A vertical stack — stacks its children top to bottom with 24 points of space between each one. Think of it as a column layout.

---

```swift
Text("Transcript")
    .font(.largeTitle.bold())
    .frame(maxWidth: .infinity, alignment: .leading)
```
Displays the word "Transcript" as a large bold title, stretched to full width and aligned to the left.

In SwiftUI, `.font()`, `.frame()`, `.alignment()` etc. are called **modifiers** — they chain off a view to change how it looks or behaves.

---

```swift
ScrollView {
    Text(deepgram.transcript.isEmpty ? "Tap Start to begin transcribing..." : deepgram.transcript)
        .foregroundStyle(deepgram.transcript.isEmpty ? .secondary : .primary)
```
A scrollable area containing the transcript text.

The `?` syntax is a **ternary operator** — a compact if/else:
```
condition ? value if true : value if false
```
So `deepgram.transcript.isEmpty ? "Tap Start..." : deepgram.transcript` means:
- If the transcript is empty → show the placeholder text in grey
- If there's transcript text → show it in the normal color

---

```swift
Button {
    deepgram.isListening ? deepgram.stop() : deepgram.start()
} label: {
    Label(
        deepgram.isListening ? "Stop" : "Start",
        systemImage: deepgram.isListening ? "mic.fill" : "mic"
    )
```
A button that toggles between Start and Stop.

- The first block `{ ... }` is what happens when tapped — calls `stop()` or `start()` on the deepgram service
- `label:` is what the button looks like — a `Label` combines text and an icon
- `systemImage:` refers to Apple's built-in icon library (SF Symbols). `"mic"` is an outline mic, `"mic.fill"` is a filled mic

---

```swift
.background(deepgram.isListening ? Color.red : Color.blue)
.foregroundStyle(.white)
.clipShape(Capsule())
```
- Background is red when listening, blue when not
- Text/icon color is white
- `clipShape(Capsule())` rounds the button into a pill shape

---

## DeepgramService.swift

This file does all the real work — mic access, audio conversion, WebSocket connection, and parsing the transcription response.

---

```swift
import Foundation
import AVFoundation
import Combine
```
Three frameworks:
- `Foundation` — base Swift utilities (URLs, Data, JSON, etc.)
- `AVFoundation` — Apple's audio/video framework. Gives us `AVAudioEngine`, `AVAudioSession`, etc.
- `Combine` — Apple's framework for reactive programming. Needed here so `@Published` works (which is what lets the UI update automatically when values change)

---

```swift
class DeepgramService: NSObject, ObservableObject {
```
Defines the service as a `class` (not a `struct`). Classes are **reference types** — when you pass a class around, everyone shares the same instance. That matters here because `ContentView` needs to hold onto the same `DeepgramService` that's doing the work.

- `NSObject` — required base class for anything that needs to interact with older Apple frameworks (like `URLSession` delegates)
- `ObservableObject` — tells SwiftUI "this object can be watched." When `@Published` values change, SwiftUI redraws any views connected to it

---

```swift
@Published var transcript = ""
@Published var isListening = false
```
`@Published` means: "when this value changes, notify anyone watching." Since `ContentView` is watching via `@StateObject`, the UI updates automatically whenever `transcript` or `isListening` changes. No manual refresh needed.

---

```swift
private let audioEngine = AVAudioEngine()
private var webSocketTask: URLSessionWebSocketTask?
```
Two tools this service needs:
- `audioEngine` — Apple's audio pipeline. Handles mic input and audio processing
- `webSocketTask` — the live connection to Deepgram's API. The `?` means it's **optional** — it can be `nil` (empty/nonexistent) until we create it

---

```swift
func start() {
    requestMicPermission {
        self.setupAudioSession()
        self.connectWebSocket()
        self.startAudio()
        DispatchQueue.main.async { self.isListening = true }
    }
}
```
The public `start()` function. It first asks for mic permission, and only if granted does it run the three setup steps inside the `{ }` block.

`DispatchQueue.main.async` means: run this on the main thread. UI updates in Swift must always happen on the main thread — trying to update `isListening` from a background thread would cause a crash or weird behavior.

---

```swift
func stop() {
    audioEngine.inputNode.removeTap(onBus: 0)
    audioEngine.stop()
    webSocketTask?.cancel(with: .normalClosure, reason: nil)
    webSocketTask = nil
    isListening = false
}
```
Tears everything down cleanly:
1. Removes the audio tap (stops capturing mic input)
2. Stops the audio engine
3. Closes the WebSocket connection gracefully (`.normalClosure` = "we're done, no error")
4. Sets `webSocketTask` to `nil` so it can be garbage collected
5. Updates `isListening` to false so the button resets

The `?` in `webSocketTask?.cancel(...)` is **optional chaining** — if `webSocketTask` is nil, it skips the call instead of crashing.

---

```swift
private func requestMicPermission(completion: @escaping () -> Void) {
    AVAudioApplication.requestRecordPermission { granted in
        guard granted else { return }
        completion()
    }
}
```
Asks iOS for microphone access. The `completion` parameter is a **closure** — a block of code passed in to run later (in this case, after the user taps Allow).

- `@escaping` means the closure will be called after the function returns (it "escapes" the function scope)
- `guard granted else { return }` — if the user denied mic access, stop here and do nothing
- `completion()` — if they allowed it, run whatever was passed in (which is the rest of `start()`)

---

```swift
private func setupAudioSession() {
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.record, mode: .measurement, options: .duckOthers)
    try? session.setActive(true)
}
```
Configures the iPhone's audio system for recording:
- `.record` — tells iOS this app needs mic input
- `.measurement` — optimizes for accuracy (less processing, more raw audio)
- `.duckOthers` — lowers the volume of other audio (music, etc.) while recording
- `try?` — this call can fail, but if it does we just ignore the error (for MVP this is fine)

---

```swift
private func connectWebSocket() {
    let url = URL(string: "wss://api.deepgram.com/v1/listen?encoding=linear16&sample_rate=16000&channels=1&model=nova-2")!
    var request = URLRequest(url: url)
    request.setValue("Token \(Config.deepgramApiKey)", forHTTPHeaderField: "Authorization")

    let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    webSocketTask = session.webSocketTask(with: request)
    webSocketTask?.resume()
    receiveLoop()
}
```
Opens a WebSocket connection to Deepgram.

- `wss://` — secure WebSocket (like `https` but for WebSockets, which are persistent two-way connections)
- The URL parameters tell Deepgram: send us audio encoded as 16-bit integers, at 16,000 samples/second, 1 channel (mono), using the nova-2 model
- `\(Config.deepgramApiKey)` — string interpolation, inserts the API key into the string
- `delegate: self` — this class will handle WebSocket events (connection, disconnection, errors)
- `.resume()` — starts the connection (WebSocket tasks don't start automatically)
- `receiveLoop()` — kicks off listening for messages back from Deepgram

---

```swift
private func receiveLoop() {
    webSocketTask?.receive { [weak self] result in
        guard let self else { return }
        if case .success(.string(let text)) = result {
            self.handleResponse(text)
        }
        self.receiveLoop()
    }
}
```
Listens for the next message from Deepgram, then immediately calls itself again — creating an ongoing loop that keeps listening as long as the connection is open.

- `[weak self]` — prevents a **retain cycle**. If `DeepgramService` held a strong reference to this closure and the closure held a strong reference back to `DeepgramService`, neither would ever get freed from memory. `weak` breaks that cycle.
- `guard let self else { return }` — if the service was deallocated while waiting, stop the loop
- `if case .success(.string(let text))` — pattern matching. The result is either `.success` or `.failure`, and the success can contain `.string` or `.data`. We only care about string messages (which is what Deepgram sends back as JSON)

---

```swift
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
```
Parses the JSON string Deepgram sends back and extracts the transcript text.

The `guard` block checks a chain of conditions — if any fail, it exits early:
1. Convert the JSON string to raw bytes (`Data`)
2. Decode those bytes into a `DeepgramResponse` struct
3. Only continue if this is a **final** result (Deepgram sends partial results as you speak, then a final one when you pause — we only want finals)
4. Get the transcript text from the first alternative
5. Make sure the text isn't empty

If all checks pass, append the text to `transcript` on the main thread.

---

```swift
private func startAudio() {
    let inputNode = audioEngine.inputNode
    let inputFormat = inputNode.outputFormat(forBus: 0)
    let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
```
Sets up the audio pipeline.

- `inputNode` — the microphone input of the audio engine
- `inputFormat` — the iPhone's native audio format (usually 48,000 samples/sec, stereo, 32-bit float)
- `targetFormat` — the format Deepgram needs (16,000 samples/sec, mono, 16-bit integers)

These are different, so we need a converter between them.

---

```swift
    guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else { return }
```
Creates a converter that transforms audio from the iPhone's native format into Deepgram's required format. If it can't be created (rare), we bail out.

---

```swift
    inputNode.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
```
Installs a **tap** on the mic — every time the audio engine fills a buffer (chunk of audio), this closure is called with that audio data. `bufferSize: 4096` means roughly 85ms of audio per chunk at 48kHz.

---

```swift
        let ratio = targetFormat.sampleRate / inputFormat.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio)
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }
```
Calculates how large the converted buffer needs to be. Since we're going from 48kHz → 16kHz, the ratio is ~0.33, so the output buffer is about a third the size of the input.

---

```swift
        var consumed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if consumed { status.pointee = .noDataNow; return nil }
            status.pointee = .haveData
            consumed = true
            return buffer
        }
```
Runs the conversion. The closure inside is a **provider** — the converter calls it to ask "give me more input audio." We give it the buffer once (`consumed = false` → `true`), then on the next call tell it there's no more data for this chunk.

`&error` passes the error variable **by reference** so the converter can write into it if something goes wrong.

---

```swift
        guard error == nil, let channelData = output.int16ChannelData else { return }
        let data = Data(bytes: channelData[0], count: Int(output.frameLength) * MemoryLayout<Int16>.size)
        self.webSocketTask?.send(.data(data)) { _ in }
```
If conversion succeeded, pack the audio samples into a `Data` object and send it over the WebSocket to Deepgram.

- `channelData[0]` — the first (and only) channel, since we converted to mono
- `MemoryLayout<Int16>.size` — the size of one audio sample in bytes (2 bytes for a 16-bit integer)
- `.send(.data(data))` — sends raw binary data over the WebSocket

---

```swift
extension DeepgramService: URLSessionWebSocketDelegate {}
```
Declares that `DeepgramService` conforms to `URLSessionWebSocketDelegate` — the protocol that handles WebSocket lifecycle events (connect, disconnect, error). The `{}` is empty because we don't need to handle those events for the MVP.

An **extension** in Swift adds functionality to an existing type without modifying the original definition.

---

```swift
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
```
A blueprint that mirrors the JSON Deepgram sends back, so Swift can decode it automatically.

Deepgram sends JSON that looks like:
```json
{
  "is_final": true,
  "channel": {
    "alternatives": [
      { "transcript": "hello world" }
    ]
  }
}
```

Each `struct` maps to a level of that JSON. `Decodable` tells Swift "you can build this from JSON."

`CodingKeys` handles the name mismatch — Deepgram uses `is_final` (snake_case) but Swift convention is `isFinal` (camelCase). The enum maps one to the other.

`private` means this struct is only visible inside `DeepgramService.swift` — it's an implementation detail, nothing outside needs to know about it.
