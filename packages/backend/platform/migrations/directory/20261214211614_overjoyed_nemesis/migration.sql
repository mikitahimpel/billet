-- Pairs joined between the migration that made pair_history and this one, before their events go.
INSERT OR IGNORE INTO `pair_history` (`user_id`, `pair_id`, `joined_at`)
SELECT `user_id`, `pair_id`, MIN(`first_at`) FROM `pair_events` WHERE `pair_id` != '' GROUP BY `user_id`, `pair_id`;--> statement-breakpoint
DROP INDEX IF EXISTS `event_details_day_index`;--> statement-breakpoint
DROP INDEX IF EXISTS `pair_events_day_index`;--> statement-breakpoint
DROP INDEX IF EXISTS `reported_events_user_at_index`;--> statement-breakpoint
DROP TABLE `analytics_backfill`;--> statement-breakpoint
DROP TABLE `event_details`;--> statement-breakpoint
DROP TABLE `pair_events`;--> statement-breakpoint
DROP TABLE `reported_events`;