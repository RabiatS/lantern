import CoreGraphics
import Foundation
import Hub
import MLX
import Observation
import StableDiffusion

/// The picture maker: Stability's SD-Turbo, a distilled Stable Diffusion 2.1
/// that draws a 512 by 512 picture in a few steps instead of fifty. Same
/// architecture as SD 2.1 base, which is what the MLX library implements, and
/// unlike 2.1 base its repository is open, so Lantern can download it for
/// anyone. Half-precision files, 2.6 GB.
nonisolated enum PictureModel {
    static let repo = "stabilityai/sd-turbo"
    static let revision = "b261bac6fd2cf515557d5d0707481eafa0485ec2"
    static let displayName = "SD-Turbo"

    /// The MLX library resolves files by the SD 2.1 base preset's id and file
    /// names, so the turbo files are stored under those names.
    static let presetId = "stabilityai/stable-diffusion-2-1-base"

    typealias File = FileBundle.File

    static let bundle = FileBundle(repo: repo, revision: revision, folder: "models/\(presetId)", files: files)

    static let files: [File] = [
        File(source: "unet/config.json", target: "unet/config.json", size: 1867, sha256: "ca09d494527ebe13343006e22b4468d45bf12aa34e76cf03639b6dbba1fb5c6d"),
        File(source: "unet/diffusion_pytorch_model.fp16.safetensors", target: "unet/diffusion_pytorch_model.safetensors",
             size: 1_731_904_736, sha256: "40ec400881e27d1376c7c95c5bd495f407b33756e80eb6365e301c33a07af6e5"),
        File(source: "text_encoder/config.json", target: "text_encoder/config.json", size: 618, sha256: "9f6935d3d41bf8ce49b1d7ed912b29e770649d1aa3f3972215284f9397cd97d2"),
        File(source: "text_encoder/model.fp16.safetensors", target: "text_encoder/model.safetensors",
             size: 680_820_392, sha256: "bc1827c465450322616f06dea41596eac7d493f4e95904dcb51f0fc745c4e13f"),
        File(source: "vae/config.json", target: "vae/config.json", size: 655, sha256: "699a58ef7ecf3bffa201a507a3eaa3eed7efabab457ac547bf82df798b52a9be"),
        File(source: "vae/diffusion_pytorch_model.fp16.safetensors", target: "vae/diffusion_pytorch_model.safetensors",
             size: 167_335_342, sha256: "3e4c08995484ee61270175e9e7a072b66a6e4eeb5f0c266667fe1f45b90daf9a"),
        File(source: "scheduler/scheduler_config.json", target: "scheduler/scheduler_config.json", size: 553, sha256: "5599066c725fc2747a201fa3165ad7c8c3de3be629ce325451752e8f94c0d1ae"),
        File(source: "tokenizer/vocab.json", target: "tokenizer/vocab.json", size: 1_059_962, sha256: "e089ad92ba36837a0d31433e555c8f45fe601ab5c221d4f607ded32d9f7a4349"),
        File(source: "tokenizer/merges.txt", target: "tokenizer/merges.txt", size: 524_619, sha256: "9fd691f7c8039210e0fced15865466c65820d09b63988b0174bfe25de299051a"),
    ]

    static var totalBytes: Int64 { files.reduce(0) { $0 + $1.size } }

    /// Working set while drawing: the three networks in half precision plus the
    /// activations of a 512 pixel image. Quantising the UNet on 6 GB phones
    /// brings it under their ceiling with little to spare.
    static func estimatedPeakBytes(tier: DeviceTier) -> Int64 {
        let unet: Int64 = tier >= .pro ? 1_732_000_000 : 520_000_000
        return unet + 681_000_000 + 335_000_000 + 1_100_000_000
    }

    static func verdict(report: DeviceReport) -> Verdict {
        guard report.hasMetal else { return .no("This device has no Metal GPU.") }
        if !report.hasAppleGPU { return .no(DeviceCapability.chipReason) }
        if report.isSimulator { return .no("MLX does not run in the iOS Simulator. Use a real iPhone.") }
        if report.tier < .standard { return .no("Drawing pictures needs a \(Platform.product) with 6 GB of memory or more.") }
        let need = estimatedPeakBytes(tier: report.tier)
        if report.freeDisk < DeviceCapability.requiredDiskBytes(for: totalBytes) {
            return .caution(String(format: "Needs about %.1f GB free on disk.", Double(DeviceCapability.requiredDiskBytes(for: totalBytes)) / Double(1 << 30)))
        }
        if report.availableMemory > 0, report.availableMemory < need {
            return .caution(String(format: "About %.1f GB short right now. Close other apps and try again.", Double(need - report.availableMemory) / Double(1 << 30)))
        }
        if report.tier < .pro {
            return .caution("Runs with a compressed model and unloads after each picture. Expect about a minute per picture.")
        }
        return .go
    }
}

nonisolated enum PictureEvent: Sendable {
    case step(Int, of: Int)
    case decoding
    case done(CGImage, seconds: Double)
}

/// Draws pictures. Holds the networks while the phone can afford to; on 6 GB
/// phones it lets them go after each picture and reloads next time.
actor PictureMaker {
    private var generator: (any TextToImageGenerator)?
    private var keepLoaded = true

    func unload() {
        generator = nil
        if generatorWasLoaded { Memory.clearCache() }
        generatorWasLoaded = false
    }
    private var generatorWasLoaded = false

    /// Draw one picture. Four steps at 512 by 512, which is what SD-Turbo was
    /// trained for; classifier-free guidance is off, as it must be for turbo.
    func make(prompt: String, root: URL, tier: DeviceTier) -> AsyncThrowingStream<PictureEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let started = ContinuousClock.now
                await ScreenGate.shared.begin()
                defer { ScreenGate.shared.end() }
                do {
                    // An error inside MLX is a picture that failed, not a closed app.
                    let problem = EngineProblem()
                    let image = try withErrorHandler({ problem.note($0) }) {
                        let generator = try self.loadedGenerator(root: root, tier: tier)
                        try problem.check()
                        let steps = 4
                        var parameters = EvaluateParameters(cfgWeight: 0, steps: steps, seed: UInt64.random(in: 0 ... UInt64.max), prompt: prompt)
                        parameters.latentSize = [64, 64]
                        var latents: MLXArray?
                        var index = 0
                        for xt in generator.generateLatents(parameters: parameters) {
                            try Task.checkCancellation()
                            eval(xt)
                            try problem.check()
                            ScreenGate.shared.pause()
                            latents = xt
                            index += 1
                            continuation.yield(.step(index, of: steps))
                        }
                        try problem.check()
                        guard let latents else { throw EngineError.noModelLoaded }
                        continuation.yield(.decoding)
                        let decoded = generator.decode(xt: latents)
                        let raster = (decoded[0] * 255).asType(.uint8)
                        eval(raster)
                        try problem.check()
                        return Image(raster).asCGImage()
                    }
                    if !self.keepLoaded { self.unload() }
                    Memory.clearCache()
                    let parts = (ContinuousClock.now - started).components
                    continuation.yield(.done(image, seconds: Double(parts.seconds) + Double(parts.attoseconds) / 1e18))
                    continuation.finish()
                } catch {
                    // Whatever loaded badly must not be used for the next one.
                    if !self.keepLoaded || !(error is CancellationError) { self.unload() }
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func loadedGenerator(root: URL, tier: DeviceTier) throws -> any TextToImageGenerator {
        if let generator { return generator }
        keepLoaded = tier >= .pro
        let hub = HubApi(downloadBase: root)
        let load = LoadConfiguration(float16: true, quantize: tier < .pro)
        guard let generator = try StableDiffusionConfiguration.presetStableDiffusion21Base
            .textToImageGenerator(hub: hub, configuration: load) else {
            throw EngineError.noModelLoaded
        }
        generator.ensureLoaded()
        generatorWasLoaded = true
        self.generator = generator
        return generator
    }
}
