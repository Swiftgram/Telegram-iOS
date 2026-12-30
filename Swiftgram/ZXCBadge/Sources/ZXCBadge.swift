import Foundation
import UIKit
import TelegramCore
import EmojiStatusComponent

/// The author of zxcgram. The badge is part of the app: only zxcgram draws it.
private let authorId = EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(5511325059))

/// A white check on a red star, or nil for everybody but the author.
public func zxcBadge(_ peerId: EnginePeer.Id, size: EmojiStatusComponent.SizeType) -> EmojiStatusComponent.Content? {
    guard peerId == authorId else {
        return nil
    }
    return zxcBadgeContent(size: size)
}

/// The badge itself, for a place that already knows the peer is the author.
public func zxcBadgeContent(size: EmojiStatusComponent.SizeType) -> EmojiStatusComponent.Content {
    return .verified(fillColor: UIColor(red: 0.88, green: 0.07, blue: 0.15, alpha: 1.0), foregroundColor: .white, sizeType: size)
}
