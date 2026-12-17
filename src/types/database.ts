// Types mirror the existing profile plus the classroom schema migration.
// Table types describe data shapes; database grants/RLS control actual access.
type Relationship = { foreignKeyName: string; columns: string[]; isOneToOne: boolean; referencedRelation: string; referencedColumns: string[] };
type Table<Row, Insert, Relations extends Relationship[] = []> = {
  Row: Row;
  Insert: Insert;
  Update: Partial<Insert>;
  Relationships: Relations;
};

export type Quiz = {
  id: string; library_id: string; archived: boolean; owner_id: string; title: string; version: number;
  locked_at: string | null; created_at: string; updated_at: string;
};
export type Question = { id: string; quiz_id: string; prompt: string; position: number };
export type AnswerChoice = { id: string; question_id: string; label: string; position: number };
export type ClassroomSession = {
  id: string; quiz_id: string; join_code: string; status: "lobby" | "live" | "ended";
  current_question_id: string | null; revision: number;
  scoring_mode: "flat" | "speed"; question_closed_at: string | null;
  timed: boolean; question_started_at: string | null; question_deadline: string | null;
  created_at: string; started_at: string | null; ended_at: string | null;
};
export type Participant = {
  id: string; session_id: string; auth_user_id: string | null; nickname: string; joined_at: string;
};
export type ClassroomResponse = {
  id: string; session_id: string; quiz_id: string; participant_id: string;
  question_id: string; choice_id: string; submitted_at: string;
};

export type LeaderboardEntry = { participant_id: string; nickname: string; points: number; rank: number };
export type AnswerCount = { choice_id: string; label: string; position: number; count: number };
export type HostRoundSnapshot = {
  session: ClassroomSession; server_now: string; round_closed: boolean; correct_label: string | null;
  close_reason: "all_answered" | "time_up" | null;
  answer_counts: AnswerCount[];
  participant_count: number; answer_count: number; leaderboard: LeaderboardEntry[];
};

export type StudentSnapshot = {
  session: ClassroomSession; participant: Participant; question: Question | null;
  choices: AnswerChoice[]; response: ClassroomResponse | null;
  server_now: string; round_closed: boolean; correct_choice_id: string | null;
  awarded_points: number | null; total_points: number;
  leaderboard: LeaderboardEntry[]; close_reason: "all_answered" | "time_up" | null;
};

export type Database = {
  public: {
    Tables: {
      users: {
        Row: { id: string; email: string; name: string };
        Insert: { id: string; email: string; name: string };
        Update: Partial<{ id: string; email: string; name: string }>;
        Relationships: [];
      };
      classroom_quizzes: Table<Quiz, Pick<Quiz, "owner_id" | "title"> & Partial<Omit<Quiz, "owner_id" | "title">>>;
      classroom_questions: Table<Question, Omit<Question, "id"> & { id?: string }>;
      classroom_answer_choices: Table<AnswerChoice, Omit<AnswerChoice, "id"> & { id?: string }>;
      classroom_sessions: Table<ClassroomSession, Pick<ClassroomSession, "quiz_id" | "join_code"> & Partial<Omit<ClassroomSession, "quiz_id" | "join_code">>, [{
        foreignKeyName: "classroom_sessions_quiz_id_fkey"; columns: ["quiz_id"]; isOneToOne: false;
        referencedRelation: "classroom_quizzes"; referencedColumns: ["id"];
      }]>;
      classroom_participants: Table<Participant, Pick<Participant, "session_id" | "nickname"> & Partial<Omit<Participant, "session_id" | "nickname">>>;
      classroom_responses: Table<ClassroomResponse, Omit<ClassroomResponse, "id" | "submitted_at"> & { id?: string; submitted_at?: string }>;
    };
    Views: { [_ in never]: never };
    Functions: {
      classroom_quiz_answer_key: { Args: { target_quiz: string }; Returns: Record<string, string> };
      classroom_host_round: { Args: { target_session: string }; Returns: HostRoundSnapshot | null };
      classroom_student_snapshot: { Args: { target_session: string }; Returns: StudentSnapshot | null };
      classroom_submit_vote: { Args: { target_session: string; target_question: string; selected_choice: string }; Returns: string };
      classroom_join_session: { Args: { session_code: string; student_nickname: string }; Returns: string };
      classroom_create_session: { Args: { target_quiz: string; session_code: string; expected_quiz_version: number }; Returns: string };
      classroom_start_session: { Args: { target_session: string; expected_revision: number }; Returns: number };
      classroom_advance_session: { Args: { target_session: string; expected_revision: number }; Returns: number };
      classroom_end_session: { Args: { target_session: string; expected_revision: number }; Returns: number };
      classroom_copy_quiz: { Args: { target_quiz: string }; Returns: string };
      classroom_save_quiz: {
        Args: {
          quiz_payload: { title: string; questions: { prompt: string; choices: string[]; correctIndex?: number | null }[] };
          target_quiz: string | null; expected_version: number | null;
        };
        Returns: { id: string; version: number; library_id: string };
      };
    };
    Enums: { [_ in never]: never };
    CompositeTypes: { [_ in never]: never };
  };
};
