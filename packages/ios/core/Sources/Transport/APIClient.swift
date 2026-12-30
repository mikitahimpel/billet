import Foundation
import Wire

/// One closure per backend route, so tests pass fakes.
public struct APIClient: Sendable {
  public var authChallenge: @Sendable () async throws(TransportError) -> AuthChallengeResponse
  /// Signs in with the account key, opening the account the first time the key is seen.
  public var signInAnonymously:
    @Sendable (SignInAnonymouslyRequest) async throws(TransportError) -> SessionResponse
  public var signInWithApple:
    @Sendable (SignInWithAppleRequest) async throws(TransportError) -> SessionResponse
  /// Links the signed-in account to an Apple ID. `.api(.appleIdInUse)` if another account has it.
  public var linkApple:
    @Sendable (SignInWithAppleRequest) async throws(TransportError) -> AccountResponse
  public var account: @Sendable () async throws(TransportError) -> AccountResponse
  /// Deletes the account and everything it owns. The session is gone afterwards.
  public var deleteAccount: @Sendable (DeleteAccountRequest) async throws(TransportError) -> Void
  public var signOut: @Sendable () async throws(TransportError) -> Void
  public var registerPushToken:
    @Sendable (RegisterPushTokenRequest) async throws(TransportError) -> Void
  /// Takes back this device's token of a kind; succeeds whether or not the server had one.
  public var forgetPushToken: @Sendable (PushTokenKind) async throws(TransportError) -> Void
  public var createInvite: @Sendable () async throws(TransportError) -> CreateInviteResponse
  public var claimInvite:
    @Sendable (ClaimInviteRequest) async throws(TransportError) -> ClaimInviteResponse
  public var unpair: @Sendable () async throws(TransportError) -> Void
  /// Unpairs and keeps the two from pairing again. `.api(.notFound)` while unpaired.
  public var blockPartner: @Sendable () async throws(TransportError) -> Void
  /// Reports the partner to the team. `.api(.notFound)` while unpaired.
  public var reportPartner: @Sendable (ReportPartnerRequest) async throws(TransportError) -> Void
  /// A PNG drawing or a JPEG or HEIC photo, sent with the content type its bytes declare.
  public var uploadImage: @Sendable (Data) async throws(TransportError) -> UploadImageResponse
  public var downloadImage: @Sendable (MediaKey) async throws(TransportError) -> Data
  public var sendNote: @Sendable (SendNoteRequest) async throws(TransportError) -> SendNoteResponse
  /// One page of history after `seq`, oldest first.
  public var listNotes: @Sendable (_ after: Int?) async throws(TransportError) -> ListNotesResponse
  /// The test variants the server has given this pair. Empty without a partner.
  public var flags: @Sendable () async throws(TransportError) -> FlagsResponse
  /// Maintenance, the oldest build that may run, and a notice. Needs no session.
  public var status: @Sendable () async throws(TransportError) -> StatusResponse
  /// The server stamps the time.
  public var reportEvents: @Sendable (_ events: [ClientEvent]) async throws(TransportError) -> Void
  /// One page of the pair's activity, newest first, from `before` (the previous page's `next`).
  public var listActivity:
    @Sendable (_ before: String?) async throws(TransportError) -> ActivityResponse
  /// Moves this user's read mark up to a cursor and answers the unread count left.
  public var markActivityRead:
    @Sendable (MarkActivityReadRequest) async throws(TransportError) -> ActivityUnreadResponse
  /// Sets or takes back this user's reaction to one of the partner's photos.
  public var react: @Sendable (ReactRequest) async throws(TransportError) -> ReactResponse
  /// Every reaction change after `rev`, oldest first.
  public var listReactions:
    @Sendable (_ after: Int) async throws(TransportError) -> ListReactionsResponse
  /// Every ink the shop sells and the ones the pair owns.
  public var listInks: @Sendable () async throws(TransportError) -> InksResponse
  /// The balance and the wallet entries after entry id `after` (all when nil), oldest first.
  public var getCoins: @Sendable (_ after: String?) async throws(TransportError) -> CoinsResponse
  /// Buys one ink at its catalog price: `.api(.notEnoughCoins)` when the balance is short,
  /// `.api(.alreadyOwned)` when the pair has it. A retry with the same `id` buys nothing twice.
  public var buyItem: @Sendable (BuyRequest) async throws(TransportError) -> BuyResponse
  /// The caller's pair and both members, the caller first. `.api(.notFound)` while unpaired.
  public var pair: @Sendable () async throws(TransportError) -> PairResponse
  /// What the pair has: balance, inks, room pieces and wishlist.
  public var shop: @Sendable () async throws(TransportError) -> ShopResponse
  /// Buys one offer at the server's price. Repeat the request's `id` on a retry.
  public var placeOrder: @Sendable (OrderRequest) async throws(TransportError) -> OrderResponse
  public var setWish: @Sendable (WishRequest) async throws(TransportError) -> ShopResponse
  /// Stands a piece in the room, moves it or puts it back; the same `id` again answers `duplicate`.
  /// `.api(.layoutRefused)` when it does not fit.
  public var changeLayout: @Sendable (LayoutRequest) async throws(TransportError) -> LayoutResponse
  /// Opens the day's gift, once a day for the pair. The partner's open answers with the first.
  public var openGift: @Sendable (OpenGiftRequest) async throws(TransportError) -> OpenGiftResponse
  /// Collects a complete collection's bonus, once. `.api(.collectionIncomplete)` while a piece is
  /// missing.
  public var claimBonus:
    @Sendable (ClaimBonusRequest) async throws(TransportError) -> ClaimBonusResponse
  /// Pays something the couple did in the app, once per ref and within the day's cap.
  public var earnCoins: @Sendable (EarnRequest) async throws(TransportError) -> EarnResponse
  /// The pair's gifts as the caller may see them. `.api(.notFound)` while unpaired; every change
  /// answers the view after it, and `.api(.invalidRequest)` for a change that is not the caller's.
  public var gifts: @Sendable () async throws(TransportError) -> GiftsResponse
  public var saveGiftWish:
    @Sendable (SaveGiftWishRequest) async throws(TransportError) -> GiftsResponse
  public var deleteGiftWish:
    @Sendable (DeleteGiftWishRequest) async throws(TransportError) -> GiftsResponse
  public var setGiftPlan:
    @Sendable (SetGiftPlanRequest) async throws(TransportError) -> GiftsResponse
  public var markGiftReceived:
    @Sendable (MarkGiftReceivedRequest) async throws(TransportError) -> GiftsResponse
  public var saveLoves: @Sendable (SaveLovesRequest) async throws(TransportError) -> GiftsResponse
  /// The pair's lists. `.api(.notFound)` while unpaired; a change answers the lists after it, and
  /// `.api(.notFound)` when the list or item it names is gone.
  public var lists: @Sendable () async throws(TransportError) -> ListsResponse
  public var changeList: @Sendable (ChangeListRequest) async throws(TransportError) -> ListsResponse
  /// Films and shows on TMDB matching `query`, in `language` (`en`, `pt-BR`). `.api(.unavailable)`
  /// while TMDB is down or asks the server to slow down.
  public var searchTitles:
    @Sendable (_ query: String, _ language: String) async throws(TransportError) ->
      TitleSearchResponse
  /// One film or show, with where to watch it in `country` (ISO 3166-1 alpha-2).
  /// `.api(.notFound)` when TMDB has no such title.
  public var title:
    @Sendable (_ kind: ListMediaKind, _ tmdb: Int, _ country: String, _ language: String)
      async throws(TransportError) -> TitleDetails
  /// Films and shows TMDB recommends for those who liked `seeds` (1 to 5), in `language`.
  public var titleRecommendations:
    @Sendable (_ seeds: [ListMedia], _ language: String) async throws(TransportError) ->
      TitleSearchResponse
  /// The pair's Pick tonight session as this user sees it. `.api(.notFound)` while unpaired.
  public var pickTonight: @Sendable () async throws(TransportError) -> PickTonightResponse
  /// Whom this account blocked, newest first.
  public var listBlocked: @Sendable () async throws(TransportError) -> BlockedResponse
  /// Lets the two pair again. Succeeds whether or not there was a block.
  public var unblock: @Sendable (UserId) async throws(TransportError) -> Void
  /// One Pick tonight swipe; answers the session after it, with the match it made.
  public var swipePickTonight:
    @Sendable (PickSwipeRequest) async throws(TransportError) -> PickTonightResponse
  /// What the pair's cat knows and each partner's last routine. `.api(.notFound)` while unpaired.
  public var school: @Sendable () async throws(TransportError) -> SchoolResponse
  /// One lesson passed; answers the school after it. `.api(.invalidRequest)` for a skipped star.
  public var teachTrick: @Sendable (LessonRequest) async throws(TransportError) -> SchoolResponse
  /// This user's routine; answers the school after it. `.api(.invalidRequest)` for a trick the
  /// cat does not know.
  public var sendRoutine: @Sendable (RoutineRequest) async throws(TransportError) -> SchoolResponse
  /// The pair's story marks as this user sees it. `.api(.notFound)` while unpaired.
  public var story: @Sendable () async throws(TransportError) -> StoryResponse
  /// One story mark; answers the marks after it. `.api(.invalidRequest)` past the limit.
  public var markStory: @Sendable (StoryMarkRequest) async throws(TransportError) -> StoryResponse
  /// The current round of each pair game. `.api(.notFound)` while unpaired.
  public var pairGames: @Sendable () async throws(TransportError) -> PairGamesResponse
  /// One move in a pair game; answers the game's current round after it, which may be another
  /// round than the move's. `.api(.invalidRequest)` past the limit of a round.
  public var movePairGame:
    @Sendable (PairGameMoveRequest) async throws(TransportError) -> PairGameRound
  /// The chest's Plus games with their access for the pair. `.api(.notFound)` while the place is
  /// off for the pair or this build, or while unpaired.
  public var play: @Sendable () async throws(TransportError) -> PlayResponse
  /// Today's Who knows who round as this user sees it. `.api(.notFound)` while unpaired.
  public var guess: @Sendable () async throws(TransportError) -> GuessResponse
  /// Locks one answer of today's round; answers the round after it. `.api(.invalidRequest)` for
  /// another option on a question already answered or a round whose day is over (409), or a
  /// question not in the round (400).
  public var answerGuess:
    @Sendable (GuessAnswerRequest) async throws(TransportError) -> GuessResponse
  /// Every Who knows who question. No session.
  public var guessCatalog: @Sendable () async throws(TransportError) -> GuessCatalogResponse
  /// The pair's draw-guess riddles as this user sees them. `.api(.notFound)` while unpaired.
  public var riddles: @Sendable () async throws(TransportError) -> RiddlesResponse
  /// The same `id` again answers with the first. `.api(.invalidRequest)` for a word that is no
  /// riddle word (400) or while this user's last riddle is open (409).
  public var sendRiddle: @Sendable (SendRiddleRequest) async throws(TransportError) -> Riddle
  /// One try at the partner's riddle `id`, under the try's own `key`. `.api(.notFound)` for no
  /// such riddle; `.api(.invalidRequest)` (409) for the drawer's own or one that has ended.
  public var guessRiddle:
    @Sendable (_ id: RiddleId, _ key: IdempotencyKey, _ guess: String) async throws(TransportError)
      -> GuessRiddleResponse
  /// Mochi's next hint on riddle `id`; `.api(.invalidRequest)` (409) once every hint is used.
  public var hintRiddle: @Sendable (_ id: RiddleId) async throws(TransportError) -> Riddle
  /// Ends riddle `id` without the word, which the answer then carries.
  public var giveUpRiddle: @Sendable (_ id: RiddleId) async throws(TransportError) -> Riddle
  /// Replaces this user's check-in and answers with it as stored, the note trimmed.
  /// `.api(.invalidRequest)` for a note over 80 UTF-16 code units once trimmed.
  public var setMood: @Sendable (SetMoodRequest) async throws(TransportError) -> PartnerCheckIn
  /// Dev server only: whether the caller is paired with their bot partner. `.api(.notFound)` on
  /// any other server, which has no dev tools.
  public var demoPartner: @Sendable () async throws(TransportError) -> DemoPartnerResponse
  /// Dev server only: pairs the unpaired caller with a new bot partner. `.api(.alreadyPaired)`
  /// with a partner.
  public var createDemoPartner: @Sendable () async throws(TransportError) -> PairResponse
  /// Dev server only: unpairs the caller from their bot partner and deletes it.
  public var removeDemoPartner: @Sendable () async throws(TransportError) -> Void
  /// Every date idea. Needs no session.
  public var dateCatalog: @Sendable () async throws(TransportError) -> DateCatalogResponse
  /// The shop's active items. Needs no session.
  public var shopCatalog: @Sendable () async throws(TransportError) -> ShopCatalogResponse
  /// Sets or forgets this user's name, which the partner reads in `pair`. Works unpaired.
  public var setDisplayName: @Sendable (SetDisplayNameRequest) async throws(TransportError) -> Void
  /// Sets the pair's day together. `.api(.notFound)` while unpaired.
  public var setTogetherSince:
    @Sendable (SetTogetherSinceRequest) async throws(TransportError) -> Void
  /// Turns the cat's nudges on or off for this user. `.api(.notFound)` while unpaired.
  public var setCatNudges: @Sendable (SetCatNudgesRequest) async throws(TransportError) -> Void
  /// An install's first launch. Needs no session.
  public var reportInstall: @Sendable (InstallReport) async throws(TransportError) -> Void

  public init(
    authChallenge: @escaping @Sendable () async throws(TransportError) -> AuthChallengeResponse,
    signInWithApple:
      @escaping @Sendable (SignInWithAppleRequest) async throws(TransportError) ->
      SessionResponse,
    signOut: @escaping @Sendable () async throws(TransportError) -> Void,
    registerPushToken:
      @escaping @Sendable (RegisterPushTokenRequest) async throws(TransportError)
      -> Void,
    forgetPushToken: @escaping @Sendable (PushTokenKind) async throws(TransportError) -> Void,
    createInvite: @escaping @Sendable () async throws(TransportError) -> CreateInviteResponse,
    claimInvite:
      @escaping @Sendable (ClaimInviteRequest) async throws(TransportError) ->
      ClaimInviteResponse,
    unpair: @escaping @Sendable () async throws(TransportError) -> Void,
    blockPartner: @escaping @Sendable () async throws(TransportError) -> Void,
    reportPartner:
      @escaping @Sendable (ReportPartnerRequest) async throws(TransportError) -> Void,
    uploadImage: @escaping @Sendable (Data) async throws(TransportError) -> UploadImageResponse,
    downloadImage: @escaping @Sendable (MediaKey) async throws(TransportError) -> Data,
    sendNote:
      @escaping @Sendable (SendNoteRequest) async throws(TransportError) ->
      SendNoteResponse,
    listNotes:
      @escaping @Sendable (_ after: Int?) async throws(TransportError) ->
      ListNotesResponse,
    flags: @escaping @Sendable () async throws(TransportError) -> FlagsResponse,
    status: @escaping @Sendable () async throws(TransportError) -> StatusResponse,
    reportEvents:
      @escaping @Sendable (_ events: [ClientEvent]) async throws(TransportError) -> Void,
    signInAnonymously:
      @escaping @Sendable (SignInAnonymouslyRequest) async throws(TransportError) ->
      SessionResponse = { (_) async throws(TransportError) in throw .network("offline") },
    linkApple:
      @escaping @Sendable (SignInWithAppleRequest) async throws(TransportError) ->
      AccountResponse = { (_) async throws(TransportError) in throw .network("offline") },
    account: @escaping @Sendable () async throws(TransportError) -> AccountResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    deleteAccount:
      @escaping @Sendable (DeleteAccountRequest) async throws(TransportError) -> Void = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    listActivity:
      @escaping @Sendable (_ before: String?) async throws(TransportError) -> ActivityResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    markActivityRead:
      @escaping @Sendable (MarkActivityReadRequest) async throws(TransportError) ->
      ActivityUnreadResponse = { (_) async throws(TransportError) in throw .network("offline") },
    react:
      @escaping @Sendable (ReactRequest) async throws(TransportError) -> ReactResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    listReactions:
      @escaping @Sendable (_ after: Int) async throws(TransportError) -> ListReactionsResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    listInks: @escaping @Sendable () async throws(TransportError) -> InksResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    getCoins:
      @escaping @Sendable (_ after: String?) async throws(TransportError) -> CoinsResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    buyItem: @escaping @Sendable (BuyRequest) async throws(TransportError) -> BuyResponse = {
      (_) async throws(TransportError) in throw .network("offline")
    },
    pair: @escaping @Sendable () async throws(TransportError) -> PairResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    shop: @escaping @Sendable () async throws(TransportError) -> ShopResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    placeOrder:
      @escaping @Sendable (OrderRequest) async throws(TransportError) -> OrderResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    setWish:
      @escaping @Sendable (WishRequest) async throws(TransportError) -> ShopResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    changeLayout:
      @escaping @Sendable (LayoutRequest) async throws(TransportError) -> LayoutResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    openGift:
      @escaping @Sendable (OpenGiftRequest) async throws(TransportError) -> OpenGiftResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    claimBonus:
      @escaping @Sendable (ClaimBonusRequest) async throws(TransportError) -> ClaimBonusResponse =
      { (_) async throws(TransportError) in throw .network("offline") },
    earnCoins:
      @escaping @Sendable (EarnRequest) async throws(TransportError) -> EarnResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    gifts: @escaping @Sendable () async throws(TransportError) -> GiftsResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    saveGiftWish:
      @escaping @Sendable (SaveGiftWishRequest) async throws(TransportError) -> GiftsResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    deleteGiftWish:
      @escaping @Sendable (DeleteGiftWishRequest) async throws(TransportError) -> GiftsResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    setGiftPlan:
      @escaping @Sendable (SetGiftPlanRequest) async throws(TransportError) -> GiftsResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    markGiftReceived:
      @escaping @Sendable (MarkGiftReceivedRequest) async throws(TransportError) ->
      GiftsResponse = { (_) async throws(TransportError) in throw .network("offline") },
    saveLoves:
      @escaping @Sendable (SaveLovesRequest) async throws(TransportError) -> GiftsResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    lists: @escaping @Sendable () async throws(TransportError) -> ListsResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    changeList:
      @escaping @Sendable (ChangeListRequest) async throws(TransportError) -> ListsResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    searchTitles:
      @escaping @Sendable (_ query: String, _ language: String) async throws(TransportError) ->
      TitleSearchResponse = { (_, _) async throws(TransportError) in throw .network("offline") },
    title:
      @escaping @Sendable (
        _ kind: ListMediaKind, _ tmdb: Int, _ country: String, _ language: String
      )
      async throws(TransportError) -> TitleDetails = {
        (_, _, _, _) async throws(TransportError) in throw .network("offline")
      },
    titleRecommendations:
      @escaping @Sendable (_ seeds: [ListMedia], _ language: String) async throws(TransportError)
      -> TitleSearchResponse = { (_, _) async throws(TransportError) in throw .network("offline") },
    pickTonight: @escaping @Sendable () async throws(TransportError) -> PickTonightResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    listBlocked: @escaping @Sendable () async throws(TransportError) -> BlockedResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    unblock: @escaping @Sendable (UserId) async throws(TransportError) -> Void = {
      (_) async throws(TransportError) in throw .network("offline")
    },
    swipePickTonight:
      @escaping @Sendable (PickSwipeRequest) async throws(TransportError) -> PickTonightResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    school: @escaping @Sendable () async throws(TransportError) -> SchoolResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    teachTrick:
      @escaping @Sendable (LessonRequest) async throws(TransportError) -> SchoolResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    sendRoutine:
      @escaping @Sendable (RoutineRequest) async throws(TransportError) -> SchoolResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    story: @escaping @Sendable () async throws(TransportError) -> StoryResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    markStory:
      @escaping @Sendable (StoryMarkRequest) async throws(TransportError) -> StoryResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    pairGames: @escaping @Sendable () async throws(TransportError) -> PairGamesResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    movePairGame:
      @escaping @Sendable (PairGameMoveRequest) async throws(TransportError) -> PairGameRound = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    play: @escaping @Sendable () async throws(TransportError) -> PlayResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    guess: @escaping @Sendable () async throws(TransportError) -> GuessResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    answerGuess:
      @escaping @Sendable (GuessAnswerRequest) async throws(TransportError) -> GuessResponse = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    guessCatalog: @escaping @Sendable () async throws(TransportError) -> GuessCatalogResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    riddles: @escaping @Sendable () async throws(TransportError) -> RiddlesResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    sendRiddle: @escaping @Sendable (SendRiddleRequest) async throws(TransportError) -> Riddle = {
      (_) async throws(TransportError) in throw .network("offline")
    },
    guessRiddle:
      @escaping @Sendable (RiddleId, IdempotencyKey, String) async throws(TransportError)
      -> GuessRiddleResponse = { (_, _, _) async throws(TransportError) in
        throw .network("offline")
      },
    hintRiddle: @escaping @Sendable (RiddleId) async throws(TransportError) -> Riddle = {
      (_) async throws(TransportError) in throw .network("offline")
    },
    giveUpRiddle: @escaping @Sendable (RiddleId) async throws(TransportError) -> Riddle = {
      (_) async throws(TransportError) in throw .network("offline")
    },
    setMood:
      @escaping @Sendable (SetMoodRequest) async throws(TransportError) -> PartnerCheckIn = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    demoPartner:
      @escaping @Sendable () async throws(TransportError) -> DemoPartnerResponse = {
        () async throws(TransportError) in throw .network("offline")
      },
    createDemoPartner: @escaping @Sendable () async throws(TransportError) -> PairResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    removeDemoPartner: @escaping @Sendable () async throws(TransportError) -> Void = {
      () async throws(TransportError) in throw .network("offline")
    },
    dateCatalog: @escaping @Sendable () async throws(TransportError) -> DateCatalogResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    shopCatalog: @escaping @Sendable () async throws(TransportError) -> ShopCatalogResponse = {
      () async throws(TransportError) in throw .network("offline")
    },
    setDisplayName:
      @escaping @Sendable (SetDisplayNameRequest) async throws(TransportError) -> Void = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    setTogetherSince:
      @escaping @Sendable (SetTogetherSinceRequest) async throws(TransportError) -> Void = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    setCatNudges:
      @escaping @Sendable (SetCatNudgesRequest) async throws(TransportError) -> Void = {
        (_) async throws(TransportError) in throw .network("offline")
      },
    reportInstall: @escaping @Sendable (InstallReport) async throws(TransportError) -> Void = {
      (_) async throws(TransportError) in throw .network("offline")
    }
  ) {
    self.authChallenge = authChallenge
    self.signInAnonymously = signInAnonymously
    self.signInWithApple = signInWithApple
    self.linkApple = linkApple
    self.account = account
    self.deleteAccount = deleteAccount
    self.signOut = signOut
    self.registerPushToken = registerPushToken
    self.forgetPushToken = forgetPushToken
    self.createInvite = createInvite
    self.claimInvite = claimInvite
    self.unpair = unpair
    self.blockPartner = blockPartner
    self.reportPartner = reportPartner
    self.uploadImage = uploadImage
    self.downloadImage = downloadImage
    self.sendNote = sendNote
    self.listNotes = listNotes
    self.flags = flags
    self.status = status
    self.reportEvents = reportEvents
    self.listActivity = listActivity
    self.markActivityRead = markActivityRead
    self.react = react
    self.listReactions = listReactions
    self.listInks = listInks
    self.getCoins = getCoins
    self.buyItem = buyItem
    self.pair = pair
    self.shop = shop
    self.placeOrder = placeOrder
    self.setWish = setWish
    self.changeLayout = changeLayout
    self.openGift = openGift
    self.claimBonus = claimBonus
    self.earnCoins = earnCoins
    self.gifts = gifts
    self.saveGiftWish = saveGiftWish
    self.deleteGiftWish = deleteGiftWish
    self.setGiftPlan = setGiftPlan
    self.markGiftReceived = markGiftReceived
    self.saveLoves = saveLoves
    self.lists = lists
    self.changeList = changeList
    self.searchTitles = searchTitles
    self.title = title
    self.titleRecommendations = titleRecommendations
    self.pickTonight = pickTonight
    self.listBlocked = listBlocked
    self.unblock = unblock
    self.swipePickTonight = swipePickTonight
    self.school = school
    self.teachTrick = teachTrick
    self.sendRoutine = sendRoutine
    self.story = story
    self.markStory = markStory
    self.pairGames = pairGames
    self.movePairGame = movePairGame
    self.play = play
    self.guess = guess
    self.answerGuess = answerGuess
    self.guessCatalog = guessCatalog
    self.riddles = riddles
    self.sendRiddle = sendRiddle
    self.guessRiddle = guessRiddle
    self.hintRiddle = hintRiddle
    self.giveUpRiddle = giveUpRiddle
    self.setMood = setMood
    self.demoPartner = demoPartner
    self.createDemoPartner = createDemoPartner
    self.removeDemoPartner = removeDemoPartner
    self.dateCatalog = dateCatalog
    self.shopCatalog = shopCatalog
    self.setDisplayName = setDisplayName
    self.setTogetherSince = setTogetherSince
    self.setCatNudges = setCatNudges
    self.reportInstall = reportInstall
  }
}

extension APIClient {
  /// Every call fails as offline; tests replace the calls they need.
  public static let offline = APIClient(
    authChallenge: { () async throws(TransportError) in throw .network("offline") },
    signInWithApple: { (_) async throws(TransportError) in throw .network("offline") },
    signOut: { () async throws(TransportError) in throw .network("offline") },
    registerPushToken: { (_) async throws(TransportError) in throw .network("offline") },
    forgetPushToken: { (_) async throws(TransportError) in throw .network("offline") },
    createInvite: { () async throws(TransportError) in throw .network("offline") },
    claimInvite: { (_) async throws(TransportError) in throw .network("offline") },
    unpair: { () async throws(TransportError) in throw .network("offline") },
    blockPartner: { () async throws(TransportError) in throw .network("offline") },
    reportPartner: { (_) async throws(TransportError) in throw .network("offline") },
    uploadImage: { (_) async throws(TransportError) in throw .network("offline") },
    downloadImage: { (_) async throws(TransportError) in throw .network("offline") },
    sendNote: { (_) async throws(TransportError) in throw .network("offline") },
    listNotes: { (_) async throws(TransportError) in throw .network("offline") },
    flags: { () async throws(TransportError) in throw .network("offline") },
    status: { () async throws(TransportError) in throw .network("offline") },
    reportEvents: { (_) async throws(TransportError) in throw .network("offline") })
}

extension APIClient {
  /// The MIME type an image's signature declares: JPEG, HEIC, or PNG for anything else, as the
  /// server reads the bytes themselves anyway.
  static func contentType(ofImage data: Data) -> String {
    let bytes = [UInt8](data.prefix(12))
    if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return "image/jpeg" }
    if bytes.count == 12, bytes[4..<8].elementsEqual(Array("ftyp".utf8)) { return "image/heic" }
    return "image/png"
  }
}
