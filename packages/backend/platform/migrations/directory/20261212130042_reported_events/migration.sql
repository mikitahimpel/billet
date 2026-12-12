CREATE TABLE `reported_events` (
	`user_id` text NOT NULL,
	`event_id` text NOT NULL,
	`at` integer NOT NULL,
	CONSTRAINT `reported_events_pk` PRIMARY KEY(`user_id`, `event_id`)
);
--> statement-breakpoint
CREATE INDEX `reported_events_user_at_index` ON `reported_events` (`user_id`,`at`);