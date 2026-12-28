/// The two rooms a mouse can be hidden in.
public enum MischiefRoom: String, CaseIterable, Sendable {
  case living
  case bedroom

  public var title: String {
    switch self {
    case .living: "Living room"
    case .bedroom: "Bedroom"
    }
  }
}

/// The places the toy mouse can be hidden. The raw values are the ids on the wire, unique across the rooms. The Living
/// room's match the cat's own spot names; the Bedroom's are its own pieces of furniture. A build that does not know an
/// id leaves that hide out.
public enum MischiefSpot: String, CaseIterable, Codable, Hashable, Sendable {
  case home
  case tree
  case sill
  case ball
  case basket
  case bowl
  case sofa
  case windowSeat
  case post
  case catBed
  case crate
  case bed
  case nightstand
  case dresser
  case bedroomCatBed
  case rug
  case bowls
  case slippers
  case books

  public var room: MischiefRoom {
    switch self {
    case .home, .tree, .sill, .ball, .basket, .bowl, .sofa, .windowSeat, .post, .catBed, .crate:
      .living
    case .bed, .nightstand, .dresser, .bedroomCatBed, .rug, .bowls, .slippers, .books:
      .bedroom
    }
  }

  /// A chip's name.
  public var title: String {
    switch self {
    case .home: "Bed"
    case .tree: "Cat tree"
    case .sill: "Windowsill"
    case .ball: "Ball"
    case .basket: "Basket"
    case .bowl: "Bowl"
    case .sofa: "Sofa"
    case .windowSeat: "Window seat"
    case .post: "Scratching post"
    case .catBed: "Cat bed"
    case .crate: "Crate"
    case .bed: "Big bed"
    case .nightstand: "Nightstand"
    case .dresser: "Dresser"
    case .bedroomCatBed: "Cat bed"
    case .rug: "Rug"
    case .bowls: "Bowls"
    case .slippers: "Slippers"
    case .books: "Books"
    }
  }

  /// After "hid the mouse".
  public var phrase: String {
    switch self {
    case .home: "by the bed"
    case .tree: "up the cat tree"
    case .sill: "on the windowsill"
    case .ball: "by the ball"
    case .basket: "in the basket"
    case .bowl: "by the food bowl"
    case .sofa: "on the sofa"
    case .windowSeat: "in the window seat"
    case .post: "by the scratching post"
    case .catBed: "in the cat bed"
    case .crate: "in the crate"
    case .bed: "under the big bed"
    case .nightstand: "by the nightstand"
    case .dresser: "behind the dresser"
    case .bedroomCatBed: "in the cat bed"
    case .rug: "under the rug"
    case .bowls: "by the bowls"
    case .slippers: "in a slipper"
    case .books: "behind the books"
    }
  }

  public var symbol: String {
    switch self {
    case .home: "bed.double.fill"
    case .tree: "tree.fill"
    case .sill: "window.shade.open"
    case .ball: "soccerball"
    case .basket: "basket.fill"
    case .bowl: "fork.knife"
    case .sofa: "sofa.fill"
    case .windowSeat: "chair.lounge.fill"
    case .post: "pawprint.fill"
    case .catBed: "moon.zzz.fill"
    case .crate: "shippingbox.fill"
    case .bed: "bed.double.fill"
    case .nightstand: "lamp.table.fill"
    case .dresser: "cabinet.fill"
    case .bedroomCatBed: "moon.zzz.fill"
    case .rug: "square.dashed"
    case .bowls: "fork.knife"
    case .slippers: "shoe.fill"
    case .books: "books.vertical.fill"
    }
  }
}
