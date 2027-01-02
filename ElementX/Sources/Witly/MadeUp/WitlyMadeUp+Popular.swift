//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Invented popular memes and GIFs in different shapes, as KLIPY would send them. Nothing here comes from KLIPY, and its real servers are never asked.
extension WitlyMadeUp {
    /// Two pages of what is popular, and one each for the search "karaoke" and for "Haha". Anything else finds nothing.
    static let popularAnswers: [String: WitlyMadeUpAnswer] = {
        var answers: [String: WitlyMadeUpAnswer] = [
            "GET /klipy": #"{"enabled": true, "api_key": "made-up", "content_filter": "high"}"#
        ]
        for kind in WitlyKlipyKind.allCases {
            let titles = kind == .gif ? popularGIFs : popularMemes
            let path = "/api/v1/made-up/\(kind.rawValue)"
            answers["GET \(path)/trending?page=1&content_filter=high"] = popularPage(titles, of: kind, hasMore: true)
            answers["GET \(path)/trending?page=2&content_filter=high"] = popularPage(titles.reversed(), of: kind)
            answers["GET \(path)/search"] = popularPage([], of: kind)
            answers["GET \(path)/search?q=karaoke&page=1&content_filter=high"] = popularPage(Array(titles.prefix(4)), of: kind)
            answers["GET \(path)/search?q=Haha&page=1&content_filter=high"] = popularPage(Array(titles.suffix(4)), of: kind)
            for title in titles {
                answers["POST \(path)/share/\(title.slug)"] = #"{"result": true}"#
                answers["POST \(path)/report/\(title.slug)"] = #"{"result": true}"#
                answers["GET /made-up/\(title.slug)"] = .init(file: kind == .gif ? movingPicture(of: title) : stillPicture(of: title))
            }
        }
        return answers
    }()
    
    private struct Popular {
        let slug: String
        let emoji: String
        let title: String
        var size = CGSize(width: 400, height: 300)
    }
    
    private static let popularMemes = [
        Popular(slug: "one-song", emoji: "🎤", title: "Just one song"),
        Popular(slug: "plot-twist", emoji: "🍋", title: "Plot twist", size: .init(width: 300, height: 400)),
        Popular(slug: "six-am", emoji: "🌅", title: "Me at 6 am", size: .init(width: 360, height: 360)),
        Popular(slug: "one-last-episode", emoji: "🌙", title: "One last episode", size: .init(width: 480, height: 270)),
        Popular(slug: "nailed-it", emoji: "⚽️", title: "Nailed it", size: .init(width: 270, height: 480)),
        Popular(slug: "out-of-office", emoji: "⛵️", title: "My out of office"),
        Popular(slug: "play-it-again", emoji: "🎶", title: "Play it again", size: .init(width: 300, height: 360)),
        Popular(slug: "see-you-there", emoji: "🪩", title: "See you there")
    ]
    
    private static let popularGIFs = [
        Popular(slug: "on-repeat", emoji: "🎶", title: "On repeat"),
        Popular(slug: "goal", emoji: "⚽️", title: "Goal!", size: .init(width: 300, height: 400)),
        Popular(slug: "lemon-drop", emoji: "🍋", title: "Lemon drop", size: .init(width: 360, height: 360)),
        Popular(slug: "encore", emoji: "🎤", title: "Encore", size: .init(width: 480, height: 270)),
        Popular(slug: "good-morning", emoji: "🌅", title: "Good morning", size: .init(width: 270, height: 480)),
        Popular(slug: "lights-out", emoji: "🌙", title: "Lights out"),
        Popular(slug: "sailing-away", emoji: "⛵️", title: "Sailing away", size: .init(width: 300, height: 360)),
        Popular(slug: "friday-night", emoji: "🪩", title: "Friday night")
    ]
    
    private static func popularPage(_ results: [Popular], of kind: WitlyKlipyKind, hasMore: Bool = false) -> WitlyMadeUpAnswer {
        let items = results.map { result in
            let file: [String: Any] = ["url": "https://static.klipy.com/made-up/\(result.slug)", "width": Int(result.size.width),
                                       "height": Int(result.size.height), "size": 40000]
            return ["slug": result.slug, "title": result.title, "type": kind == .gif ? "gif" : "static-meme",
                    "file": ["md": [kind == .gif ? "gif" : "png": file]]] as [String: Any]
        }
        return .init(json(["result": true, "data": ["data": items, "has_next": hasMore] as [String: Any]] as [String: Any]))
    }
    
    /// With words in the picture itself, as memes have them.
    private static func stillPicture(of meme: Popular) -> Data {
        renderer(for: meme).pngData { context in
            draw(meme, turnedBy: 0, in: context)
            let words = NSAttributedString(string: meme.title.uppercased(), attributes: [.font: UIFont.systemFont(ofSize: meme.size.width * 0.085, weight: .black),
                                                                                         .foregroundColor: UIColor.white])
            words.draw(at: CGPoint(x: (meme.size.width - words.size().width) / 2, y: meme.size.height - 55))
        }
    }
    
    /// The emoji sways.
    private static func movingPicture(of popular: Popular) -> Data {
        let turns: [CGFloat] = [-0.25, 0, 0.25, 0]
        return gif(turns.map { turn in renderer(for: popular).image { draw(popular, turnedBy: turn, in: $0) } })
    }
    
    /// A GIF of these pictures. Kingfisher's `data(format: .GIF)` can't make one: it only gives back what a picture was loaded from,
    /// and nil for one that was drawn.
    static func gif(_ frames: [UIImage]) -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, frames.count, nil) else { fatalError("No GIF can be made") }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for frame in frames {
            guard let picture = frame.cgImage else { fatalError("A frame has no picture") }
            CGImageDestinationAddImage(destination, picture, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.25]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { fatalError("The GIF wasn't made") }
        return data as Data
    }
    
    private static func renderer(for popular: Popular) -> UIGraphicsImageRenderer {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: popular.size, format: format)
    }
    
    private static func draw(_ popular: Popular, turnedBy angle: CGFloat, in context: UIGraphicsImageRendererContext) {
        UIColor.systemIndigo.setFill()
        context.fill(CGRect(origin: .zero, size: popular.size))
        context.cgContext.translateBy(x: popular.size.width / 2, y: popular.size.height * 0.45)
        context.cgContext.rotate(by: angle)
        let picture = NSAttributedString(string: popular.emoji, attributes: [.font: UIFont.systemFont(ofSize: 150)])
        picture.draw(at: CGPoint(x: -picture.size().width / 2, y: -picture.size().height / 2))
        context.cgContext.rotate(by: -angle)
        context.cgContext.translateBy(x: -popular.size.width / 2, y: -popular.size.height * 0.45)
    }
}
#endif
