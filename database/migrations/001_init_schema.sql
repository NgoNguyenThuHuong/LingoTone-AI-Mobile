-- LingoTone AI Mobile — PostgreSQL 16 Initial Schema (001_init_schema.sql)
-- Derived from Web reference models/migrations without copying any user data.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. Migration tracking
CREATE TABLE IF NOT EXISTS schema_migrations (
    version TEXT PRIMARY KEY,
    applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. Users (mapped from ApplicationUser / AspNetUsers)
CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email TEXT NOT NULL UNIQUE,
    display_name TEXT NOT NULL,
    password_hash TEXT,
    auth_provider TEXT NOT NULL DEFAULT 'local' CHECK (auth_provider IN ('local', 'google')),
    google_sub TEXT UNIQUE,
    xp INTEGER NOT NULL DEFAULT 0 CHECK (xp >= 0),
    level INTEGER NOT NULL DEFAULT 1 CHECK (level >= 1),
    streak INTEGER NOT NULL DEFAULT 0 CHECK (streak >= 0),
    last_login_date TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. Refresh tokens for JWT rotation & revocation
CREATE TABLE IF NOT EXISTS refresh_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash TEXT NOT NULL UNIQUE,
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user_id ON refresh_tokens(user_id);

-- 4. Lessons (HSK 1-6)
CREATE TABLE IF NOT EXISTS lessons (
    id SERIAL PRIMARY KEY,
    title TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    order_index INTEGER NOT NULL DEFAULT 0,
    hsk_level INTEGER NOT NULL CHECK (hsk_level BETWEEN 1 AND 6),
    image_url TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_lessons_hsk_order ON lessons(hsk_level, order_index);

-- 5. Vocabularies
CREATE TABLE IF NOT EXISTS vocabularies (
    id SERIAL PRIMARY KEY,
    lesson_id INTEGER NOT NULL REFERENCES lessons(id) ON DELETE CASCADE,
    chinese TEXT NOT NULL,
    pinyin TEXT NOT NULL DEFAULT '',
    vietnamese TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS idx_vocabularies_lesson_id ON vocabularies(lesson_id);

-- 6. HSK Dictionary Words
CREATE TABLE IF NOT EXISTS hsk_words (
    id SERIAL PRIMARY KEY,
    hanzi TEXT NOT NULL,
    pinyin TEXT NOT NULL DEFAULT '',
    meaning_english TEXT NOT NULL DEFAULT '',
    meaning_vietnamese TEXT NOT NULL DEFAULT '',
    hsk_level INTEGER NOT NULL CHECK (hsk_level BETWEEN 1 AND 6),
    radical TEXT NOT NULL DEFAULT '',
    stroke_count INTEGER NOT NULL DEFAULT 0 CHECK (stroke_count >= 0),
    example_chinese TEXT NOT NULL DEFAULT '',
    example_pinyin TEXT NOT NULL DEFAULT '',
    example_vietnamese TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS idx_hsk_words_hanzi ON hsk_words(hanzi);
CREATE INDEX IF NOT EXISTS idx_hsk_words_level ON hsk_words(hsk_level);

-- 7. Chinese Characters (Hanzi detail & Han-Viet)
CREATE TABLE IF NOT EXISTS chinese_characters (
    id SERIAL PRIMARY KEY,
    character TEXT NOT NULL UNIQUE,
    pinyin TEXT NOT NULL DEFAULT '',
    han_viet TEXT NOT NULL DEFAULT '',
    meaning TEXT NOT NULL DEFAULT '',
    radical TEXT NOT NULL DEFAULT '',
    stroke_count INTEGER NOT NULL DEFAULT 0 CHECK (stroke_count >= 0),
    hsk_level INTEGER NOT NULL DEFAULT 1 CHECK (hsk_level BETWEEN 1 AND 6)
);

-- 8. Grammar Points
CREATE TABLE IF NOT EXISTS grammar_points (
    id SERIAL PRIMARY KEY,
    lesson_id INTEGER NOT NULL REFERENCES lessons(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    pattern TEXT NOT NULL DEFAULT '',
    explanation TEXT NOT NULL DEFAULT '',
    example TEXT NOT NULL DEFAULT '',
    example_pinyin TEXT NOT NULL DEFAULT '',
    example_meaning TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS idx_grammar_points_lesson_id ON grammar_points(lesson_id);

-- 9. Dialogues & Dialogue Lines
CREATE TABLE IF NOT EXISTS dialogues (
    id SERIAL PRIMARY KEY,
    lesson_id INTEGER NOT NULL REFERENCES lessons(id) ON DELETE CASCADE,
    title TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_dialogues_lesson_id ON dialogues(lesson_id);

CREATE TABLE IF NOT EXISTS dialogue_lines (
    id SERIAL PRIMARY KEY,
    dialogue_id INTEGER NOT NULL REFERENCES dialogues(id) ON DELETE CASCADE,
    line_order INTEGER NOT NULL DEFAULT 0,
    speaker TEXT NOT NULL DEFAULT '',
    hanzi TEXT NOT NULL DEFAULT '',
    pinyin TEXT NOT NULL DEFAULT '',
    meaning_vi TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS idx_dialogue_lines_dialogue_id ON dialogue_lines(dialogue_id, line_order);

-- 10. Roleplay Scenarios
CREATE TABLE IF NOT EXISTS roleplay_scenarios (
    id SERIAL PRIMARY KEY,
    title TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    hsk_level INTEGER NOT NULL DEFAULT 1 CHECK (hsk_level BETWEEN 1 AND 6),
    context TEXT NOT NULL DEFAULT '',
    expected_dialogue TEXT NOT NULL DEFAULT ''
);

-- 11. Quiz Questions, Results & Attempts
CREATE TABLE IF NOT EXISTS quiz_questions (
    id SERIAL PRIMARY KEY,
    lesson_id INTEGER NOT NULL REFERENCES lessons(id) ON DELETE CASCADE,
    question TEXT NOT NULL,
    option_a TEXT NOT NULL,
    option_b TEXT NOT NULL,
    option_c TEXT NOT NULL,
    option_d TEXT NOT NULL,
    correct_answer CHAR(1) NOT NULL CHECK (correct_answer IN ('A', 'B', 'C', 'D')),
    xp_reward INTEGER NOT NULL DEFAULT 20 CHECK (xp_reward >= 0),
    explanation TEXT NOT NULL DEFAULT '',
    question_type TEXT NOT NULL DEFAULT 'multiple_choice',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_quiz_questions_lesson_id ON quiz_questions(lesson_id);

CREATE TABLE IF NOT EXISTS quiz_results (
    id SERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    lesson_id INTEGER NOT NULL REFERENCES lessons(id) ON DELETE CASCADE,
    correct_answers INTEGER NOT NULL CHECK (correct_answers >= 0),
    total_questions INTEGER NOT NULL CHECK (total_questions > 0),
    max_combo INTEGER NOT NULL DEFAULT 0 CHECK (max_combo >= 0),
    xp_gained INTEGER NOT NULL DEFAULT 0 CHECK (xp_gained >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_quiz_results_user_created ON quiz_results(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_quiz_results_created_xp ON quiz_results(created_at DESC, xp_gained DESC);

CREATE TABLE IF NOT EXISTS user_quiz_attempts (
    id SERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    quiz_question_id INTEGER NOT NULL REFERENCES quiz_questions(id) ON DELETE CASCADE,
    is_correct BOOLEAN NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_user_quiz_attempts_user_id ON user_quiz_attempts(user_id);

-- 12. SRS Cards & Reviews
CREATE TABLE IF NOT EXISTS srs_cards (
    id SERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    word TEXT NOT NULL,
    pinyin TEXT NOT NULL DEFAULT '',
    meaning TEXT NOT NULL DEFAULT '',
    srs_level INTEGER NOT NULL DEFAULT 0 CHECK (srs_level >= 0),
    next_review_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_srs_cards_user_due ON srs_cards(user_id, next_review_at);

CREATE TABLE IF NOT EXISTS user_srs_reviews (
    id SERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    srs_card_id INTEGER NOT NULL REFERENCES srs_cards(id) ON DELETE CASCADE,
    rating SMALLINT NOT NULL CHECK (rating BETWEEN 0 AND 3),
    reviewed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_user_srs_reviews_user_id ON user_srs_reviews(user_id, reviewed_at DESC);

-- 13. User Progress & Learned Words
CREATE TABLE IF NOT EXISTS user_progresses (
    id SERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    lesson_id INTEGER NOT NULL REFERENCES lessons(id) ON DELETE CASCADE,
    is_completed BOOLEAN NOT NULL DEFAULT FALSE,
    completed_at TIMESTAMPTZ,
    xp_earned INTEGER NOT NULL DEFAULT 0 CHECK (xp_earned >= 0),
    completion_percent DOUBLE PRECISION NOT NULL DEFAULT 0 CHECK (completion_percent BETWEEN 0 AND 100),
    last_study_date TIMESTAMPTZ,
    UNIQUE (user_id, lesson_id)
);
CREATE INDEX IF NOT EXISTS idx_user_progresses_user_id ON user_progresses(user_id);

CREATE TABLE IF NOT EXISTS user_learned_words (
    id SERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    word TEXT NOT NULL,
    learned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, word)
);
CREATE INDEX IF NOT EXISTS idx_user_learned_words_user_id ON user_learned_words(user_id);

-- 14. Daily Missions & Daily Logins
CREATE TABLE IF NOT EXISTS daily_mission_claims (
    id SERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    mission_key TEXT NOT NULL,
    claim_date DATE NOT NULL DEFAULT (NOW() AT TIME ZONE 'UTC')::DATE,
    xp_awarded INTEGER NOT NULL DEFAULT 0 CHECK (xp_awarded >= 0),
    claimed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, mission_key, claim_date)
);

CREATE TABLE IF NOT EXISTS user_daily_logins (
    id SERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    login_date DATE NOT NULL DEFAULT (NOW() AT TIME ZONE 'UTC')::DATE,
    UNIQUE (user_id, login_date)
);

-- 15. Achievements
CREATE TABLE IF NOT EXISTS achievements (
    id SERIAL PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    description TEXT NOT NULL DEFAULT '',
    required_xp INTEGER NOT NULL CHECK (required_xp >= 0),
    icon_url TEXT
);

CREATE TABLE IF NOT EXISTS user_achievements (
    id SERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    achievement_id INTEGER NOT NULL REFERENCES achievements(id) ON DELETE CASCADE,
    unlocked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, achievement_id)
);
