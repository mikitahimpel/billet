import { Effect, Layer, Schema } from "effect";
import { NoteId } from "@billet/contracts-domain/ids";
import { questionCatalog } from "@billet/backend-guess/question-catalog";
import { NoteIdSource } from "@billet/backend-pair-room/note-id-source";
import { EconomyTap } from "@billet/backend-pair-room/economy";
import { GiftsRoom } from "@billet/backend-pair-room/gifts";
import { GuessDeck, GuessRoom } from "@billet/backend-pair-room/guess";
import { PickTonightRoom } from "@billet/backend-pair-room/pick-tonight";
import { RiddleRoom } from "@billet/backend-pair-room/riddle";
import { SchoolRoom } from "@billet/backend-pair-room/school";
import { StoryRoom } from "@billet/backend-pair-room/story";
import { PairGamesRoom } from "@billet/backend-pair-room/pair-games";
import { PlayRoom } from "@billet/backend-pair-room/play";
import { RoomService } from "@billet/backend-pair-room/room-service";
import { SqliteGiftsStore } from "./pair-room-gifts-store.ts";
import { SqliteGuessStore } from "./pair-room-guess-store.ts";
import { SqliteSchoolStore } from "./pair-room-school-store.ts";
import { SqliteStoryStore } from "./pair-room-story-store.ts";
import { SqlitePairGamesStore } from "./pair-room-pair-games-store.ts";
import { SqlitePickTonightStore } from "./pair-room-pick-tonight-store.ts";
import { SqlitePlayFreeStore } from "./pair-room-play-store.ts";
import { SqliteRiddleStore } from "./pair-room-riddle-store.ts";
import { RoomDb, SqliteRoomStore } from "./pair-room-sqlite-store.ts";

const decodeNoteId = Schema.decodeSync(NoteId);

const RandomNoteIds = Layer.succeed(NoteIdSource, {
  next: Effect.sync(() => decodeNoteId(crypto.randomUUID())),
});

const CatalogDeck = Layer.succeed(GuessDeck, {
  questions: questionCatalog.questions.map((question) => question.id),
});

/**
 * Needs `RoomDb`. Who knows who and draw-guess commit through `RoomService`, sharing its lock.
 */
export const PairRoomLive = (
  economy: Layer.Layer<EconomyTap>,
): Layer.Layer<
  | RoomService
  | GiftsRoom
  | PickTonightRoom
  | StoryRoom
  | SchoolRoom
  | PairGamesRoom
  | PlayRoom
  | GuessRoom
  | RiddleRoom,
  never,
  RoomDb
> =>
  Layer.mergeAll(
    GiftsRoom.layer,
    PickTonightRoom.layer,
    StoryRoom.layer,
    SchoolRoom.layer,
    PairGamesRoom.layer,
    PlayRoom.layer,
    GuessRoom.layer,
    RiddleRoom.layer,
  ).pipe(
    Layer.provideMerge(RoomService.layer),
    Layer.provide(
      Layer.mergeAll(
        economy,
        SqliteRoomStore,
        SqliteGiftsStore,
        SqlitePickTonightStore,
        SqliteStoryStore,
        SqliteSchoolStore,
        SqlitePairGamesStore,
        SqlitePlayFreeStore,
        SqliteGuessStore,
        SqliteRiddleStore,
        RandomNoteIds,
        CatalogDeck,
      ),
    ),
  );
