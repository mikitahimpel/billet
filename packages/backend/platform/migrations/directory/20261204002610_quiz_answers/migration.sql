CREATE TABLE `quiz_answers` (
	`user_id` text NOT NULL,
	`pack` text NOT NULL,
	`version` integer NOT NULL,
	`pair_id` text,
	`answers` text NOT NULL,
	`answered_at` integer NOT NULL,
	CONSTRAINT `quiz_answers_pk` PRIMARY KEY(`user_id`, `pack`),
	CONSTRAINT `fk_quiz_answers_user_id_users_id_fk` FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON DELETE CASCADE
);
