import Foundation

public enum FrameCodecError: Error, Equatable, LocalizedError, Sendable {
    case frameTooLarge(size: Int, maxSize: Int)

    public var errorDescription: String? {
        switch self {
        case .frameTooLarge(let size, let max):
            return "USB frame size (\(size) bytes) exceeds maximum (\(max) bytes)."
        }
    }
}

/// 4-byte big-endian length-prefixed frame codec used over the direct USB TCP tunnel.
public struct LengthPrefixedFrameDecoder: Sendable {
    private var buffer = Data()

    public init() {}

    public static func encodeFrame(_ payload: Data) throws -> Data {
        guard payload.count <= PocketPointerProtocol.maxFrameSizeBytes else {
            throw FrameCodecError.frameTooLarge(
                size: payload.count,
                maxSize: PocketPointerProtocol.maxFrameSizeBytes
            )
        }
        var length = UInt32(payload.count).bigEndian
        var frame = Data(capacity: 4 + payload.count)
        withUnsafeBytes(of: &length) { frame.append(contentsOf: $0) }
        frame.append(payload)
        return frame
    }

    public static func encodeMessage(_ message: WireMessage) throws -> Data {
        let payload = try MessageCodec.encode(message)
        return try encodeFrame(payload)
    }

    /// Appends incoming stream bytes and extracts all complete payload frames.
    public mutating func append(_ chunk: Data) throws -> [Data] {
        buffer.append(chunk)
        var frames: [Data] = []

        while buffer.count >= 4 {
            let length = buffer.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            let frameLength = Int(length)

            guard frameLength <= PocketPointerProtocol.maxFrameSizeBytes else {
                buffer.removeAll()
                throw FrameCodecError.frameTooLarge(
                    size: frameLength,
                    maxSize: PocketPointerProtocol.maxFrameSizeBytes
                )
            }

            guard buffer.count >= 4 + frameLength else {
                break
            }

            let start = buffer.startIndex + 4
            let end = start + frameLength
            frames.append(Data(buffer[start..<end]))
            buffer.removeSubrange(buffer.startIndex..<end)
        }

        return frames
    }

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: false)
    }
}
