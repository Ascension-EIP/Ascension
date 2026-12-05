ALTER TABLE climbing_sessions ADD COLUMN description TEXT;

CREATE TABLE climbing_session_participants (
    session_id UUID NOT NULL REFERENCES climbing_sessions(id) ON DELETE CASCADE,
    user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (session_id, user_id)
);

CREATE INDEX idx_climbing_session_participants_user_id ON climbing_session_participants(user_id);
