import Testing
@testable import Masks

@Test(arguments: [1024, 2048, 4096])
func largeRegion(size: Int) throws {
    var mask = FillMask(size, size)
    mask.pixels = Array(repeating: 255, count: size * size)
    try mask.connected(to: size * size / 2, gap: 0)
    #expect(mask.pixels.allSatisfy { $0 == 255 })
}

@Test(arguments: [2, 4, 8])
func bayer(size: Int) {
    var thresholds = Set<Double>()
    for y in 0..<size {
        for x in 0..<size {
            let value = FillMask.bayer(x, y, size: size)
            thresholds.insert(value)
            #expect(value == FillMask.bayer(x + size, y + size, size: size))
        }
    }
    #expect(thresholds.count == size * size)
    #expect(thresholds.filter { $0 < 0.5 }.count == size * size / 2)
}

@Test func gapClosing() throws {
    var mask = FillMask(15, 15)
    for i in mask.pixels.indices where i % 15 != 7 { mask.pixels[i] = 255 }
    var closed = mask
    try closed.connected(to: 0, gap: 0)
    #expect(closed.pixels[14] == 0)
    mask.pixels[112] = 255
    var open = mask
    try open.connected(to: 0, gap: 0)
    #expect(open.pixels[14] == 255)
    try mask.connected(to: 0, gap: 1)
    #expect(mask.pixels[14] == 0)
    #expect(mask.pixels[7] == 0)
    #expect(mask.pixels[6] == 255)
}

@Test func holesAndEdges() throws {
    var mask = FillMask(9, 9)
    mask.pixels = Array(repeating: 255, count: 81)
    mask.pixels[40] = 0
    let d = try mask.distances(inside: true)
    #expect(d[0] == 3 && d[39] == 3 && d[40] == 0 && d[30] == 4)
    try mask.adjust(by: -1, feather: 0)
    #expect(mask.pixels[39] == 0 && mask.pixels[38] == 255)
    try mask.adjust(by: 1, feather: 0)
    #expect(mask.pixels[39] == 255 && mask.pixels[40] == 0)
    try mask.adjust(by: 0, feather: 2)
    #expect(mask.pixels[39] == 85)
}

@Test func antialiasPreservesCanvasEdges() throws {
    var mask = FillMask(16, 16, value: 255)
    try mask.smoothBoundary()
    #expect(mask.pixels.allSatisfy { $0 == 255 })
    mask.pixels[1] = 0
    mask.pixels[16] = 0
    try mask.smoothBoundary()
    #expect(mask.pixels[0] == 191)
    #expect(mask.pixels[1] == 0)
}

@Test func alphaAndTolerance() throws {
    let source: [UInt8] = [0,0,0,0, 128,0,0,128, 127,0,0,127, 255,0,0,255, 0,0,0,0]
    var mask = FillMask(5, 1)
    try mask.select(source, matching: [0,0,0,0], tolerance: 0, silhouette: false)
    #expect(mask.pixels == [255, 0, 0, 0, 255])
    try mask.connected(to: 0, gap: 0)
    #expect(mask.pixels == [255, 0, 0, 0, 0])
    try mask.select(source, matching: [128,0,0,128], tolerance: 1, silhouette: false)
    #expect(mask.pixels == [0, 255, 255, 0, 0])
    try mask.select(source, matching: [0,0,0,0], tolerance: 255, silhouette: true)
    #expect(mask.pixels == [0, 255, 255, 255, 0])
    try mask.select(source, matching: [0,0,0,0], tolerance: 255, silhouette: false)
    #expect(mask.pixels == [255, 255, 255, 255, 255])
}

@Test func mirrorIsIdempotent() throws {
    var mask = FillMask(3, 2)
    mask.pixels = [64, 128, 32, 0, 0, 0]
    try mask.mirror(vertical: false)
    #expect(mask.pixels == [64, 128, 64, 0, 0, 0])
    try mask.mirror(vertical: true)
    try mask.mirror(vertical: true)
    #expect(mask.pixels == [64, 128, 64, 64, 128, 64])
}

@Test func noDiagonalLeak() throws {
    var mask = FillMask(3, 3)
    mask.pixels = [255, 0, 255, 0, 255, 0, 255, 0, 255]
    try mask.connected(to: 4, gap: 0)
    #expect(mask.pixels.filter { $0 == 255 }.count == 1)
}

@Test func bucketCoversOnlyMatchingInnerEdge() throws {
    var mask = FillMask(7, 1)
    mask.pixels = [0, 0, 0, 255, 0, 0, 0]
    let rgba: [UInt8] = [
        0,0,0,0, 0,0,0,255, 0,0,0,83, 0,0,0,0, 90,0,0,90, 255,0,0,255, 0,0,0,0
    ]
    try mask.coverInkEdge(rgba, red: 0, green: 0, blue: 0)
    #expect(mask.pixels == [0, 0, 255, 255, 0, 0, 0])
}
