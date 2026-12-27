import Foundation
import MLXLMCommon
import MLXVLM
import Testing
@testable import Lantern

/// SmolVLM 500M closed the app on its first photo: the library fed it pictures
/// of the wrong size.
struct SmallVisionTests {
    /// What the model on Hugging Face really says.
    private let settings: [String: Any] = [
        "image_mean": [0.5, 0.5, 0.5], "image_std": [0.5, 0.5, 0.5], "max_image_size": ["longest_edge": 512],
        "size": ["longest_edge": 2048], "processor_class": "Idefics3Processor",
    ]
    private let model: [String: Any] = ["scale_factor": 4, "vision_config": ["image_size": 512, "patch_size": 16]]

    @Test func theModelsOwnSettingsAreCompletedAndRead() throws {
        let data = try SmallVisionProcessor.complete(JSONSerialization.data(withJSONObject: settings))
        let read = try JSONDecoder().decode(SmolVLMProcessorConfiguration.self, from: data)
        #expect(read.maxImageSize.longestEdge == 512)
        #expect(read.size.longestEdge == SmallVisionProcessor.longestSide)
        #expect(read.imageSequenceLength == 64)
    }

    @Test func otherShapesAreRefusedBeforeAPhotoIsSent() throws {
        #expect(SmallVisionProcessor.fits(model: model, settings: settings))
        // SmolVLM 2.2B: smaller pictures, more tokens for each.
        #expect(!SmallVisionProcessor.fits(model: ["scale_factor": 3, "vision_config": ["image_size": 384, "patch_size": 14]], settings: settings))
        #expect(!SmallVisionProcessor.fits(model: ["scale_factor": 0, "vision_config": ["image_size": 512, "patch_size": 0]], settings: settings))
        #expect(!SmallVisionProcessor.fits(model: model, settings: [:]))
        #expect(throws: (any Error).self) { try SmallVisionProcessor.complete(Data(#"{"max_image_size":{"longest_edge":384}}"#.utf8)) }
    }

    @Test func onlyTheLatestPhotoIsSent() {
        let photo = UserInput.Image.url(URL(filePath: "/a.jpg"))
        let sent = SmallVisionProcessor.onePicture([.user("one", images: [photo]), .assistant("a cat"), .user("what is <image>?", images: [photo]), .user("and now?")])
        #expect(sent.map(\.images.count) == [0, 0, 1, 0])
        #expect(sent[2].content == "what is image?")
    }
}
