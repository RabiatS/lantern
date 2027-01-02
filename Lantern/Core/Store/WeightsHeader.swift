import Foundation

/// Reads the list of tensors at the front of a weights file and checks that it
/// describes the file it is in. The size of a download is what the memory sum
/// is made from, so a small file that unfolds into a large model is refused.
nonisolated enum WeightsHeader {
    static func check(_ url: URL) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let size = Int(try handle.seekToEnd())
        try handle.seek(toOffset: 0)
        guard let front = try handle.read(upToCount: 8), front.count == 8 else { throw ModelStoreError.badWeights }
        let length = front.reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        guard length > 0, length <= 100 << 20, Int(length) <= size - 8,
              let header = try handle.read(upToCount: Int(length)), header.count == Int(length) else { throw ModelStoreError.badWeights }
        try check(header: header, dataSize: size - 8 - Int(length))
    }

    /// Every tensor must take the bytes its shape needs, and no two may share any.
    static func check(header: Data, dataSize: Int) throws {
        guard let tensors = try? JSONSerialization.jsonObject(with: header) as? [String: Any] else { throw ModelStoreError.badWeights }
        // A key given twice is read one way here and maybe another by the loader.
        let count = tensors.keys.count { $0 != "__metadata__" }
        let text = String(decoding: header, as: UTF8.self)
        guard !text.contains("\\u00"), ["shape", "dtype", "data_offsets"].allSatisfy({ text.components(separatedBy: "\"\($0)\"").count == count + 1 }) else { throw ModelStoreError.badWeights }
        var spans: [(Int, Int)] = []
        for (name, value) in tensors where name != "__metadata__" {
            guard let tensor = value as? [String: Any], let type = tensor["dtype"] as? String, let width = widths[type],
                  let shape = tensor["shape"] as? [Int], let offsets = tensor["data_offsets"] as? [Int], offsets.count == 2,
                  offsets[0] >= 0, offsets[1] >= offsets[0], offsets[1] <= dataSize else { throw ModelStoreError.badWeights }
            var bytes = width
            for side in shape {
                let (product, overflow) = bytes.multipliedReportingOverflow(by: side)
                guard side >= 0, !overflow else { throw ModelStoreError.badWeights }
                bytes = product
            }
            guard bytes == offsets[1] - offsets[0] else { throw ModelStoreError.badWeights }
            spans.append((offsets[0], offsets[1]))
        }
        var end = 0
        for span in spans.sorted(by: { $0 < $1 }) where span.1 > span.0 {
            guard span.0 >= end else { throw ModelStoreError.badWeights }
            end = span.1
        }
    }

    private static let widths = [
        "BOOL": 1, "U8": 1, "I8": 1, "F8_E4M3": 1, "F8_E5M2": 1, "U16": 2, "I16": 2, "F16": 2, "BF16": 2,
        "U32": 4, "I32": 4, "F32": 4, "U64": 8, "I64": 8, "F64": 8, "C64": 8,
    ]
}
