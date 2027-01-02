# Notes for App Review

There is no account and nothing to sign into. Every feature is reachable from
a fresh install.

How to try it:

1. On first launch tap Get started, leave "Everyday" (Llama 3.2 1B, 663 MB)
   chosen and tap Download. It needs Wi-Fi by default; a toggle in Settings
   allows cellular. The download is
   locked to one published version, and the weights are verified against the
   publisher's checksums.
2. Tap Start when it is full. Type anything. Replies stream in
   under a second on a recent iPhone.
3. Turn on airplane mode and send another message. Nothing changes: no
   network is used after the download.
4. The first screen lists helpers. Roadside and Outdoors answer from
   guides built into the app and show which passage they used under each reply.
   They also show a button that calls the emergency number for the device's
   region. It opens the phone's own call prompt; please do not complete the call.
5. The chip icon at the top right opens "This iPhone": live readings and the
   models. The gear there opens Settings, with the speed test and "How Lantern
   works".

Optional features that need a larger download:

- Photos: under This iPhone, get "Sees photos, small" (SmolVLM 500M) or
  "Sees photos" (Qwen2-VL 2B), then use the plus button beside the text box.
- Natural voices: under Settings, Reading voice, 315 MB. Replies can then be read
  aloud on the device. Apple's built-in voices work without a download.

Reporting and contact: hold any answer and choose the
report option to email it to the developer. Settings has the privacy policy,
support page and contact address.

Camera and photo library permissions are requested only when a photo
is added, to attach a picture for the on-device model. Pictures never
leave the device.

Microphone permission is requested only when the microphone button in the text
box is tapped. Speech becomes text on the device through SpeechAnalyzer
(DictationTranscriber); audio is not stored or sent. SFSpeechRecognizer is not
used, so there is no speech recognition permission.

The models are open weights published by their authors (Meta, Alibaba,
Microsoft, HuggingFace) and converted for Apple silicon by the
MLX community. The app downloads them from huggingface.co over HTTPS. The
optional natural voices (Settings, Reading voice) come from there too. The
only other network use is the system fetching Apple's speech model, if it is
missing, the first time someone speaks. Lantern does not run in the iOS Simulator because
the inference library needs a physical GPU; please review on a device.

Why the app reads the device's heat and free storage: running a model works the
chip hard, so the app reads the system's heat level to write more slowly as the
device warms, and shows it under "This iPhone". It checks free storage before a
model download, to make sure it fits, and shows that too. Neither reading leaves
the device.

The app gives no first aid or medical advice. When a message looks like someone
is hurt or in danger, the app itself answers with the emergency number and the
model is not used. To see it, type "My dad has chest pain". Allergies and calls
for help are not translated either.

The app collects no data, has no analytics and no tracking SDKs. Chats are
stored on the device for seven days and then deleted.

Contact for review questions: rabiat.dev@gmail.com
