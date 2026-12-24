CREATE TABLE `analytics_backfill` (
	`source` text PRIMARY KEY,
	`through` text NOT NULL,
	`cursor` text NOT NULL,
	`sent` integer NOT NULL,
	`done_at` integer
);
--> statement-breakpoint
CREATE TABLE `pair_history` (
	`user_id` text NOT NULL,
	`pair_id` text NOT NULL,
	`joined_at` integer NOT NULL,
	CONSTRAINT `pair_history_pk` PRIMARY KEY(`user_id`, `pair_id`)
);
--> statement-breakpoint
ALTER TABLE `users` ADD `analytics_id` text;
--> statement-breakpoint
-- Every pair a person was in so far: the current members, and the pairs their counted events name.
INSERT OR IGNORE INTO `pair_history` (`user_id`, `pair_id`, `joined_at`)
SELECT `user_id`, `pair_id`, `created_at` FROM `pair_members`;
--> statement-breakpoint
INSERT OR IGNORE INTO `pair_history` (`user_id`, `pair_id`, `joined_at`)
SELECT `user_id`, `pair_id`, MIN(`first_at`) FROM `pair_events` WHERE `pair_id` != '' GROUP BY `user_id`, `pair_id`;
