import SwiftUI

/// How Lantern works, in plain words, using this phone's own numbers. The
/// promise of the app is that nothing is hidden, so nothing here is either.
struct TransparencyView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("Does anything leave this \(Platform.product)?")
                        .font(Theme.Face.lead.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("No message does. Turn on airplane mode and nothing changes. The internet is used for downloads: a model to write with, the natural voices if you want them and, if this \(Platform.device) does not have it yet, Apple's speech model the first time you speak.")
                        .font(Theme.Face.text)
                        .lineSpacing(4)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.bottom, Theme.Space.xl)
                Answer(title: "Where do answers come from?", text: "A language model is a very large table of numbers that learned patterns of language from text. Lantern downloads one of these once, about the size of a few hundred photos, and keeps it on this \(Platform.device). When you ask something, the \(Platform.device)'s own chip runs the numbers. No message is sent anywhere. You can turn on airplane mode and nothing changes.")
                Answer(title: "What happens when I speak?", text: "Apple's speech model on this \(Platform.device) turns your voice into text, which lands in the text box for you to check and send. The sound is not recorded, kept or sent anywhere, by Lantern or by Apple. The microphone is on only while its button is orange, and turns itself off after a few quiet seconds.")
                Answer(title: "What happens when it reads aloud or shares?", text: "Reading aloud happens on this \(Platform.device), with Apple's voices or the natural ones you downloaded. Sharing sends an answer only when you choose to, and only to where you choose. Web links in a reply are shown as plain words and do not open, because a model often makes them up.")
                Answer(title: "Why this \(Platform.product) can run this much", text: memoryStory)
                Answer(title: "What Apple provides, and what Lantern adds", text: platformStory)
                Answer(title: "Why some models are a tight fit", text: "Every model needs its own weight in memory plus room to remember the conversation. Lantern adds those up before you download and says how it fits. \"Fits easily\" means comfortable. \"A tight fit\" means it will work but may be cut short when memory runs low. \"Will not run here\" means the \(Platform.device) would shut it down, so it is not offered.")
                Answer(title: "What tokens a second means", text: "How many word pieces the model writes each second. A token is roughly three quarters of a word. The number under a held message also says how long you waited for the first one. Both change with the length of the conversation and with how warm the \(Platform.device) is.")
                Answer(title: "Why long chats get summarized", text: "The model can only pay attention to a limited stretch of text at once, a few thousand tokens on this \(Platform.device). When a chat gets close to that, Lantern asks the model to write a short summary of the older messages and continues from the summary. You keep the full conversation on screen; the model keeps the gist.")
                Answer(title: "Where first aid gets its facts", text: "First aid, roadside and outdoors do not rely on the model's memory. Each question is matched against short guide pages built into the app. The first answer is the matching page, word for word. The model writes the follow-ups from it, so those can be wrong. Every answer names its page, so you can read it yourself. The pages are general guidance, not medical advice. If nothing matches, it says so and tells you to call for help. The emergency number on the red button comes from the region set on this \(Platform.device), because there may be no signal to look one up.")
                Answer(title: "Allergy and emergency phrases", text: "Asked how to say you have an allergy, or how to call for help, in Spanish, French, Italian, German, Portuguese, Japanese, Chinese or Korean, Lantern answers with a phrase built into the app. The model does not write it. If it sees that you asked for one it does not have, it says so. The phrases are not a substitute for medical advice, so carry a written card from your doctor for a serious allergy. Other translations are written by the model, are marked that way, and can be wrong.")
                Answer(title: "What is kept, and for how long", text: "Chats are kept on this \(Platform.device) for \(ConversationStore.retentionDays) days after their last message, then deleted. Model files stay until you delete them. Benchmark and diagnostic files are written to \(Platform.filesPlace), where you can read or delete them. Anything you write in About you stays here too, and is added to the model's instructions so replies can use it; delete it any time. Chats, pictures and About you are kept out of iCloud and computer backups, and nothing is sent to anyone.")
                Answer(title: "Why it gets warm and uses battery", text: "Writing a reply is hard work for the graphics chip. It is the same work a server would do, only here on a chip that draws a few watts instead of a few hundred. Lantern does not let it run flat out: it writes well ahead of your reading and rests the chip between words, and it slows down further as the \(Platform.device) warms up or in Low Power Mode. A long session will still warm it. The speed test runs at full speed, so its numbers are higher.")
                Answer(title: "How savings are worked out", text: "Replies and words are simply counted. The water and energy lines are estimates, so their assumptions are here. Water: a data center uses water to keep its servers cool, and Google measured about 0.26 milliliters for a typical text prompt in 2025; older studies that also count the water used to make the electricity put it at 10 to 50 milliliters, so the lower figure is used. A phone or Mac needs no cooling water. The water used by power stations is left out on both sides. Energy: a reply from a data center is taken as 0.3 watt-hours, the lower and more recent of published figures for a chat query, and this \(Platform.device) is taken as drawing \(Int(Platform.wattsWhileGenerating)) watts for the seconds it spent writing, which is typical for its chip under full load. Lantern rests the chip between words, so it really draws less than that. The network between you and the data center, and the servers kept running for you while idle, are not counted, so the real saving is larger. A phone charge is about 15 watt-hours.")
                Answer(title: "Who made the models", text: "Lantern did not train them. Llama is from Meta: Built with Llama. Qwen is from Alibaba, Phi from Microsoft and SmolVLM from Hugging Face. The drawing model is SD-Turbo: Powered by Stability AI. The natural voices are Kokoro, by hexgrad. The MLX community prepared the writing models for Apple chips. Each comes under its maker's own license, on its page at huggingface.co.")
                Answer(title: "What it is not good at", text: "It knows nothing after its training, so it cannot tell you the weather or the news. It can be confidently wrong, and small models are wrong more often. Treat it as a fast, private writing and explaining partner, and check anything that matters.")
                Hairline()
            }
            .padding(.horizontal, Theme.Space.page)
            .padding(.vertical, Theme.Space.s)
            .readableColumn()
        }
        .softEdges()
        .ground()
        .navigationTitle("How Lantern works")
    }

    private var memoryStory: String {
        let total = app.device.physicalMemory.byteText
        let available = app.device.availableMemory.byteText
        let tierLine: String
        if app.guidesOnly { return "\(DeviceCapability.chipReason) The graphics part of older chips lacks steps the models are built on, and without it one short reply takes over a minute. The guides and phrases need no model, so they work here." }
        switch app.device.tier {
        case .unsupported: tierLine = "That is not enough for any model in the catalog to run with room to spare."
        case .compact: tierLine = "That is enough for the smallest models here, the ones about a billion numbers in size."
        case .standard: tierLine = "That is comfortable for the smallest models here and tight for the 3 billion size."
        case .pro: tierLine = "That is comfortable for everything here up to 3 billion numbers, and tight for the largest."
        }
        #if os(macOS)
        return "This Mac has \(total) of memory, shared between the processor and the graphics chip, which is why a Mac can hold larger models than a phone. macOS recommends that the graphics chip keep up to about \(available) of it in use at once, and your other apps need some too. \(tierLine) The free amount moves as other apps open and close, which is why Lantern checks it live rather than once."
        #else
        return "This iPhone has \(total) of memory. iOS never lets one app take all of it, because the camera, your messages and the rest of the phone need to keep working. Right now Lantern is allowed about \(available). \(tierLine) The limit moves as other apps open and close, which is why Lantern checks it live rather than once."
        #endif
    }

    private var platformStory: String {
        let gpu = app.device.gpuName.replacingOccurrences(of: " GPU", with: "")
        let apple: String
        switch app.appleStatus {
        case .available:
            apple = "This device also has Apple Intelligence, which includes a built-in model of about 3 billion parameters that the system keeps loaded and shares between apps. Lantern can answer with it too, and uses it to write the summaries that keep long chats going. It is a strong general model, but its numbers are Apple's to manage: you cannot see its memory or choose its size."
        case .notEligible:
            apple = "Apple Intelligence is not on this device, so there is no built-in model to borrow. Everything here runs on the model Lantern downloads."
        case .notEnabled:
            apple = "Apple Intelligence is turned off on this device. Turned on, it adds a built-in model Lantern could answer with and use for summaries."
        case .notReady:
            apple = "Apple Intelligence is still preparing its model on this device. Once ready, Lantern can answer with it and use it for summaries."
        case .unsupportedOS:
            apple = "This version of the system has no built-in language model. Everything here runs on the model Lantern downloads."
        }
        let storage = app.device.freeDisk.byteText
        return "The chip is a \(gpu), with a graphics part in the \(app.device.gpuFamily) family. That part runs the model's arithmetic; the Neural Engine on the same chip is used by the system for its own features. \(apple) What Lantern adds is a model you choose and can inspect: with \(storage) free, there is room for every model in the catalog; the largest weighs about 4.5 GB. More memory unlocks larger models, more storage lets you keep more of them, and a newer graphics family makes each one faster."
    }
}

/// A question that opens in place.
private struct Answer: View {
    let title: String
    let text: String
    @State private var open = false

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            DisclosureGroup(isExpanded: $open.animation(Theme.Motion.settle)) {
                Text(text)
                    .font(Theme.Face.text)
                    .lineSpacing(4)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Theme.Space.s)
            } label: {
                Text(title)
                    .font(Theme.Face.text.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
            }
            .tint(Theme.muted)
            .padding(.vertical, 14)
        }
    }
}
