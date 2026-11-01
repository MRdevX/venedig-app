import Foundation
import Testing
import VenedigModel
@testable import VenedigCore

@Suite struct ModelTests {
    @Test func byteParseReadsToolSizes() {
        #expect(ByteParse.bytes("466.2MB") == 466_200_000)
        #expect(ByteParse.bytes("69.3MB") == 69_300_000)
        #expect(ByteParse.bytes("1.5GB") == 1_500_000_000)
        #expect(ByteParse.bytes("12 KB") == 12_000)
        #expect(ByteParse.bytes("0B") == 0)
        #expect(ByteParse.bytes("lots") == nil)
    }
}
