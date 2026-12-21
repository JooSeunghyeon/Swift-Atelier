import Foundation

/// Isolated subprocess probe for misaligned `load` vs `loadUnaligned`.
/// Invoked by tests/demo via `Foundation.Process` so traps do not kill the runner.
@main
struct BinaryAlignmentProbe {
    static func main() {
        let mode = CommandLine.arguments.dropFirst().first ?? "load"
        // tag(1) + BE length 256 at offset 1 + BE sequence 42 at offset 5 + empty payload
        let bytes: [UInt8] = [
            0x01,
            0x00, 0x00, 0x01, 0x00,
            0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x2A
        ]
        switch mode {
        case "load":
            bytes.withUnsafeBytes { raw in
                let value = raw.load(fromByteOffset: 1, as: UInt32.self)
                print("LOAD_OK host=\(value)")
            }
            exit(0)
        case "loadUnaligned":
            bytes.withUnsafeBytes { raw in
                let host = raw.loadUnaligned(fromByteOffset: 1, as: UInt32.self)
                let network = UInt32(bigEndian: host)
                print("LOAD_UNALIGNED_OK host=\(host) network=\(network)")
            }
            exit(0)
        default:
            FileHandle.standardError.write(
                Data("usage: BinaryAlignmentProbe load|loadUnaligned\n".utf8)
            )
            exit(2)
        }
    }
}
