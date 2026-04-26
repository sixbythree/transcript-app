//
//  ContentView.swift
//  TranscriptApp
//
//  Created by Sammy Oge on 4/25/26.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var deepgram = DeepgramService()

    var body: some View {
        VStack(spacing: 24) {
            Text("Transcript")
                .font(.largeTitle.bold())
                .frame(maxWidth: .infinity, alignment: .leading)

            ScrollView {
                Text(deepgram.transcript.isEmpty ? "Tap Start to begin transcribing..." : deepgram.transcript)
                    .font(.body)
                    .foregroundStyle(deepgram.transcript.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .frame(maxHeight: .infinity)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))

            Button {
                deepgram.isListening ? deepgram.stop() : deepgram.start()
            } label: {
                Label(
                    deepgram.isListening ? "Stop" : "Start",
                    systemImage: deepgram.isListening ? "mic.fill" : "mic"
                )
                .font(.title2.bold())
                .padding(.horizontal, 40)
                .padding(.vertical, 16)
                .background(deepgram.isListening ? Color.red : Color.blue)
                .foregroundStyle(.white)
                .clipShape(Capsule())
            }
            .padding(.bottom, 16)
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
