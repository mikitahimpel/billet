CREATE TABLE `tier_themes` (
	`id` text PRIMARY KEY,
	`pair_id` text NOT NULL,
	`title` text NOT NULL,
	`emoji` text NOT NULL,
	`cards` text NOT NULL,
	`made_by` text NOT NULL,
	`made_at` integer NOT NULL,
	`version` integer NOT NULL
);
--> statement-breakpoint
ALTER TABLE `tier_games` ADD `together` text;--> statement-breakpoint
ALTER TABLE `tier_games` ADD `together_version` integer DEFAULT 0 NOT NULL;--> statement-breakpoint
ALTER TABLE `tier_games` ADD `together_by` text;--> statement-breakpoint
ALTER TABLE `tier_games` ADD `together_at` integer;