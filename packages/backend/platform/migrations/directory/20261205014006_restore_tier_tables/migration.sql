CREATE TABLE `tier_games` (
	`id` text PRIMARY KEY,
	`pair_id` text NOT NULL,
	`theme` text NOT NULL,
	`started_by` text NOT NULL,
	`started_at` integer NOT NULL,
	`opened_at` integer,
	`free` integer NOT NULL,
	`guess_cards` text NOT NULL
);
--> statement-breakpoint
CREATE TABLE `tier_lists` (
	`game_id` text NOT NULL,
	`user_id` text NOT NULL,
	`ranking` text NOT NULL,
	`guesses` text NOT NULL,
	`ranked_at` integer NOT NULL,
	CONSTRAINT `tier_lists_pk` PRIMARY KEY(`game_id`, `user_id`),
	CONSTRAINT `fk_tier_lists_game_id_tier_games_id_fk` FOREIGN KEY (`game_id`) REFERENCES `tier_games`(`id`) ON DELETE CASCADE,
	CONSTRAINT `fk_tier_lists_user_id_users_id_fk` FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON DELETE CASCADE
);
