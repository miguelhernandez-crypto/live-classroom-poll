// Existing shared profile table. Add classroom tables/RPCs alongside their migrations.
// The website foundation does not query or modify this table.
export type Database = {
  public: {
    Tables: {
      users: {
        Row: { id: string; email: string; name: string };
        Insert: { id: string; email: string; name: string };
        Update: Partial<{ id: string; email: string; name: string }>;
        Relationships: [];
      };
    };
    Views: { [_ in never]: never };
    Functions: { [_ in never]: never };
    Enums: { [_ in never]: never };
    CompositeTypes: { [_ in never]: never };
  };
};
