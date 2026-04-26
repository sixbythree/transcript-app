# Transcript App — Spec

### Overview

Transcript App provides real-time subtitles for group conversations in loud music environments. Each member of a group joins a shared session. Their phone transcribes their own voice and broadcasts the transcript text to everyone in the session — so the group sees a live, shared feed of who is saying what, without picking up ambient noise.

---

### Stack

| Layer | Technology |
|---|---|
| Mobile client | Swift / SwiftUI (iOS) |
| Audio capture | AVAudioEngine |
| Speech-to-text | Deepgram (free tier, WebSocket streaming) |
| Group session | Node.js relay server (ws or Socket.io) |
| Future cross-platform | Flutter (if Android support is needed) |

---

### How It Works

1. User opens the app and creates or joins a room via a short room code
2. App captures microphone audio via `AVAudioEngine` and streams PCM audio to Deepgram over WebSocket
3. Deepgram returns transcript text in real-time
4. App sends that transcript text (not audio) to the Node.js relay server
5. Relay server broadcasts the transcript to all other members in the room
6. All members see a live feed of transcripts labeled by speaker

Ambient noise is excluded by design — only the person holding the phone gets transcribed.

---

### MVP Scope

**In scope:**
- Create a room (generates a short code)
- Join a room by entering a code
- Real-time transcription of the local microphone via Deepgram
- Live shared transcript feed showing all group members
- Speaker label per entry (device name or user-set nickname)
- Anonymous sessions — no login required

**Out of scope for MVP:**
- Message history or persistence
- User accounts or authentication
- Noise suppression controls
- Android support

---

### Milestones

**Milestone 1 — Solo transcription**
Single-screen Swift app. Tap to start, `AVAudioEngine` streams audio to Deepgram, transcript text appears on screen in real-time. No backend, no group session. Goal: prove the audio → STT → UI loop works.

**Milestone 2 — Group session**
Add room creation and joining. Build the Node.js relay server. Two devices in the same room see each other's transcripts live in a shared feed.

**Milestone 3 — Polish**
Speaker labels, basic UI design, mic permission handling, real-world testing in a loud environment.

---

### Key Constraints

- iOS only for now (requires Xcode, physical iPhone for real-world audio testing)
- Deepgram free tier: $200 credit (~45,000 minutes) — sufficient for development and early testing
- Backend only relays text, never audio — keeps server costs minimal and latency low
