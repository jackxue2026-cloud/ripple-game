import Foundation

/// 9 级水滴的颜色（0xRRGGBB）和名字。
enum Palette {
    static let colors: [UInt32] = [
        0x7FD8FF, 0x6EE7B7, 0xFFE066, 0xFFA94D,
        0xFF6B8B, 0xC084FC, 0x5B8CFF, 0xFFFFFF, 0xFFD6F5,
    ]
    static let names = ["露", "叶", "光", "橙", "莓", "紫", "海", "月", "虹"]
    static let background: [UInt32] = [0x13606C, 0x0D4552, 0x072A33]
    static let accent: UInt32 = 0xFFD166
    static let warn: UInt32 = 0xFF6B8B
}
