import Foundation

struct School: Identifiable, Hashable {
    let id: String
    let name: String
    let region: String
    let tagline: String
    let inputHint: String
}

struct Book: Identifiable, Hashable {
    let id: String
    let title: String
    let layer: String          // 卜书 / 静心 / 哲学
    let author: String
    let intro: String
    let chapters: [Chapter]
}

struct Chapter: Identifiable, Hashable {
    let id: String
    let title: String
    let original: String       // 公版原文示例
    let plain: String          // 白话解读（自写）
}

struct Course: Identifiable, Hashable {
    let id: String
    let name: String
    let category: String       // 中国功法 / 瑜伽 / 呼吸冥想
    let minutes: Int
    let intro: String
    let steps: [String]
}

struct PersonaCard: Identifiable, Hashable {
    let id: String
    let title: String
    let line: String
}

struct BirthProfile: Codable {
    var useLunar: Bool = true
    var year: Int = 1998
    var month: Int = 4
    var day: Int = 8
    var isLeapMonth: Bool = false
    var hourBranch: String = "未时"
    var birthplace: String = ""
}
