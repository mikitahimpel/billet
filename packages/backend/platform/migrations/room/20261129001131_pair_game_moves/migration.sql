CREATE TABLE `pair_game_moves` (
	`game` text NOT NULL,
	`round` text NOT NULL,
	`n` integer NOT NULL,
	`id` text NOT NULL,
	`member` text NOT NULL,
	`kind` text NOT NULL,
	`args` text NOT NULL,
	`at` integer NOT NULL,
	CONSTRAINT `pair_game_moves_pk` PRIMARY KEY(`game`, `round`, `n`)
);
--> statement-breakpoint
CREATE UNIQUE INDEX `pair_game_move_id` ON `pair_game_moves` (`game`,`member`,`id`);