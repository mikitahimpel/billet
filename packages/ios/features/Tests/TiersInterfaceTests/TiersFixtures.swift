import Foundation

@testable import TiersInterface

/// Games and homes as the server sends them, decoded the way the app decodes them.
enum TiersFixtures {
  static let cards = ["pizza", "ramen", "tacos", "salad"]

  static func decode<Value: Decodable>(_ type: Value.Type, _ json: String) -> Value {
    // A fixture that doesn't decode is a broken test, not a case to handle.
    try! JSONDecoder().decode(type, from: Data(json.utf8))
  }

  static func gameJSON(
    mine: String = "null", partner: String = "none", state: String = "ranking",
    result: String = "null", startedBy: String = "me"
  ) -> String {
    let cardList = cards.map {
      #"{"id":"\#($0)","word":"\#($0.capitalized)","picture":{"kind":"emoji","emoji":"🍕"}}"#
    }
    .joined(separator: ",")
    return """
      {"id":"game-1","theme":{"ref":"dinners","title":"Dinners","emoji":"🍽️","cards":[\(cardList)]},
      "startedBy":"\(startedBy)","startedAt":1,"openedAt":null,"state":"\(state)","free":true,
      "guessCards":["pizza","ramen","tacos"],"mine":\(mine),"partner":"\(partner)","result":\(result)}
      """
  }

  static func game(
    mine: String = "null", partner: String = "none", state: String = "ranking",
    result: String = "null", startedBy: String = "me"
  ) -> TierGame {
    decode(
      TierGame.self,
      gameJSON(mine: mine, partner: partner, state: state, result: result, startedBy: startedBy))
  }

  static let rankedMine =
    #"{"ranking":{"pizza":"s","ramen":"a","tacos":"b","salad":"d"},"guesses":[]}"#

  static let openResult = """
    {"partner":{"pizza":"s","ramen":"c","tacos":"b","salad":"a"},"sameRow":["pizza","tacos"],
    "furthest":["salad","ramen"],"myGuesses":[{"card":"pizza","guessed":"s","actual":"s","right":true}],
    "partnerGuesses":[]}
    """

  static func home(
    current: String = "null", past: String = "[]", newGame: String = "free",
    paired: Bool = true, plus: String = "offered"
  ) -> TiersHome {
    decode(
      TiersHome.self,
      """
      {"packs":[
        {"id":"starter","title":"Starter themes","access":"starter",
         "themes":[{"slug":"dinners","title":"Dinners","emoji":"🍽️","cards":12}]},
        {"id":"more","title":"More themes","access":"plus",
         "themes":[{"slug":"gifts","title":"Gifts","emoji":"🎁","cards":12}]}],
       "current":\(current),"past":\(past),"paired":\(paired),"plus":"\(plus)",
       "newGame":"\(newGame)"}
      """)
  }

  static let pastDinners =
    #"[{"id":"game-0","title":"Dinners","emoji":"🍽️","openedAt":1700000000000,"sameRow":5,"cards":12}]"#
}
