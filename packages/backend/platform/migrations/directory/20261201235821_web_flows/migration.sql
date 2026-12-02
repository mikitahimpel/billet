CREATE TABLE `flow_changes` (
	`id` integer PRIMARY KEY AUTOINCREMENT,
	`flow` text NOT NULL,
	`at` integer NOT NULL,
	`by` text NOT NULL,
	`action` text NOT NULL,
	`before` text,
	`after` text
);
--> statement-breakpoint
CREATE TABLE `flow_checkouts` (
	`reference_hash` text PRIMARY KEY,
	`flow` text NOT NULL,
	`version` integer NOT NULL,
	`step` text NOT NULL,
	`run_hash` text NOT NULL,
	`offer` text NOT NULL,
	`product_id` text NOT NULL,
	`adult` integer NOT NULL,
	`provider` text NOT NULL,
	`status` text NOT NULL,
	`subscription_id` text,
	`periods` text NOT NULL,
	`auto_renew` integer NOT NULL,
	`expires_at` integer,
	`user_id` text,
	`claimed_at` integer,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL
);
--> statement-breakpoint
CREATE TABLE `flow_claim_codes` (
	`code_hash` text PRIMARY KEY,
	`reference_hash` text NOT NULL,
	`created_at` integer NOT NULL,
	`expires_at` integer NOT NULL
);
--> statement-breakpoint
CREATE TABLE `flow_option_days` (
	`flow` text NOT NULL,
	`version` integer NOT NULL,
	`step` text NOT NULL,
	`option` text NOT NULL,
	`day` text NOT NULL,
	`count` integer NOT NULL,
	CONSTRAINT `flow_option_days_pk` PRIMARY KEY(`flow`, `version`, `step`, `option`, `day`)
);
--> statement-breakpoint
CREATE TABLE `flow_partner_links` (
	`token_hash` text PRIMARY KEY,
	`run_hash` text NOT NULL,
	`flow` text NOT NULL,
	`version` integer NOT NULL,
	`created_at` integer NOT NULL,
	`expires_at` integer NOT NULL
);
--> statement-breakpoint
CREATE TABLE `flow_runs` (
	`run_hash` text PRIMARY KEY,
	`flow` text NOT NULL,
	`version` integer NOT NULL,
	`role` text NOT NULL,
	`first_run_hash` text,
	`age_band` text NOT NULL,
	`answers` text NOT NULL,
	`created_at` integer NOT NULL,
	`expires_at` integer NOT NULL
);
--> statement-breakpoint
CREATE TABLE `flow_step_days` (
	`flow` text NOT NULL,
	`version` integer NOT NULL,
	`step` text NOT NULL,
	`event` text NOT NULL,
	`day` text NOT NULL,
	`count` integer NOT NULL,
	CONSTRAINT `flow_step_days_pk` PRIMARY KEY(`flow`, `version`, `step`, `event`, `day`)
);
--> statement-breakpoint
CREATE TABLE `flow_versions` (
	`flow` text NOT NULL,
	`version` integer NOT NULL,
	`status` text NOT NULL,
	`definition` text NOT NULL,
	`saved_at` integer NOT NULL,
	`saved_by` text NOT NULL,
	CONSTRAINT `flow_versions_pk` PRIMARY KEY(`flow`, `version`)
);
--> statement-breakpoint
CREATE TABLE `flows` (
	`slug` text PRIMARY KEY,
	`title` text NOT NULL,
	`live` text,
	`revision` integer NOT NULL,
	`created_at` integer NOT NULL,
	`created_by` text NOT NULL,
	`updated_at` integer NOT NULL,
	`updated_by` text NOT NULL
);
--> statement-breakpoint
CREATE INDEX `flow_changes_flow_index` ON `flow_changes` (`flow`,`id`);--> statement-breakpoint
CREATE INDEX `flow_checkouts_run_index` ON `flow_checkouts` (`run_hash`);--> statement-breakpoint
CREATE INDEX `flow_claim_codes_reference_index` ON `flow_claim_codes` (`reference_hash`);--> statement-breakpoint
CREATE INDEX `flow_claim_codes_expires_index` ON `flow_claim_codes` (`expires_at`);--> statement-breakpoint
CREATE INDEX `flow_partner_links_run_index` ON `flow_partner_links` (`run_hash`);--> statement-breakpoint
CREATE INDEX `flow_partner_links_expires_index` ON `flow_partner_links` (`expires_at`);--> statement-breakpoint
CREATE INDEX `flow_runs_first_run_index` ON `flow_runs` (`first_run_hash`);--> statement-breakpoint
CREATE INDEX `flow_runs_expires_index` ON `flow_runs` (`expires_at`);