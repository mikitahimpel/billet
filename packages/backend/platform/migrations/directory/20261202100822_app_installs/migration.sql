CREATE TABLE `app_installs` (
	`install_id` text PRIMARY KEY,
	`day` text NOT NULL,
	`at` integer NOT NULL,
	`referrer` text NOT NULL,
	`campaign` text,
	`storefront` text,
	`app_version` text NOT NULL,
	`os` text NOT NULL
);
--> statement-breakpoint
CREATE INDEX `app_installs_day_index` ON `app_installs` (`day`);